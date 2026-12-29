// Copyright (c) 2026 contributeurs RATEL
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ratel/app_state.dart';
import 'package:ratel/jellyfin.dart';
import 'package:ratel/models.dart';
import 'package:ratel/navidrome.dart';
import 'package:ratel/welcome_page.dart';
import 'package:ratel/xtream.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  final requests = <http.Request>[];

  /// Imite les deux serveurs, en http seulement.
  final server = MockClient((request) async {
    requests.add(request);
    if (request.url.isScheme('https')) throw http.ClientException('TLS');
    final query = request.url.queryParameters;
    switch (request.url.path) {
      case '/System/Info/Public':
        return _json({'Version': '12.0.0'});
      case '/Users/AuthenticateByName':
        final body = jsonDecode(request.body) as Map;
        if (body['Pw'] != 'secret') return http.Response('', 401);
        return _json({
          'AccessToken': 'jeton',
          'User': {'Id': 'u1', 'Name': 'Alice'},
        });
      case '/Items':
        return _json({
          'Items': [
            {
              'Id': 'e2',
              'Name': 'Début',
              'Type': 'Episode',
              'MediaType': 'Video',
              'SeriesName': 'Série',
              'SeriesId': 's1',
              'ParentIndexNumber': 1,
              'IndexNumber': 2,
              'RunTimeTicks': 600000000,
              'UserData': {'PlaybackPositionTicks': 300000000},
            },
            {'Id': 'x', 'Type': 'Episode', 'LocationType': 'Virtual'},
          ],
        });
      case '/Sessions/Playing/Stopped':
        return http.Response('', 204);
    }
    Map<String, dynamic> subsonic(Map<String, dynamic> data) => {
          'subsonic-response': {'status': 'ok', ...data},
        };
    final expected =
        md5.convert(utf8.encode('secret${query['s']}')).toString();
    if (request.url.path.startsWith('/rest/') && query['t'] != expected) {
      return _json({
        'subsonic-response': {
          'status': 'failed',
          'error': {'code': query['u'] == null ? 10 : 40},
        },
      });
    }
    switch (request.url.path) {
      case '/rest/ping.view':
      case '/rest/scrobble.view':
        return _json(subsonic({}));
      case '/rest/getAlbum.view':
        return _json(subsonic({
          'album': {
            'song': [
              {'id': 'a1', 'title': 'Titre', 'artist': 'Bob', 'duration': 100},
            ],
          },
        }));
    }
    return http.Response('', 404);
  });

  setUp(requests.clear);

  test('Jellyfin : connexion, lecture et reprise', () async {
    final account = await JellyfinClient.login(
        server, '127.0.0.1:8096/web/index.html', 'alice', 'secret');
    expect(account.url, 'http://127.0.0.1:8096');
    expect(jsonEncode(account.toJson()), isNot(contains('secret')));

    final client = JellyfinClient(account, server);
    final items = await client.search('x');
    expect(requests.last.headers['Authorization'], contains('Token="jeton"'));
    expect(items.single.name, 'S01E02 Début');
    expect(items.single.progress, 0.5);

    final channel = client.toChannel(items.single);
    expect(channel.start, const Duration(seconds: 30));
    expect(channel.url, contains('/Videos/e2/stream?static=true'));
    await client.stopped(channel, const Duration(seconds: 45));
    expect(
      (jsonDecode(requests.last.body) as Map)['PositionTicks'],
      450000000,
    );
  });

  test('Navidrome : connexion, titres et écoute', () async {
    final account = await NavidromeClient.login(
        server, 'http://127.0.0.1:4533/app/', 'bob', 'secret');
    expect(account.url, 'http://127.0.0.1:4533');
    expect(jsonEncode(account.toJson()), isNot(contains('secret')));

    final client = NavidromeClient(account, server);
    final songs = await client.songs(
      const MusicEntry(id: '1', type: MusicType.album, name: 'Album'),
    );
    expect(songs.single.isMusic, isTrue);
    expect(songs.single.url, contains('/rest/stream.view?'));

    requests.clear();
    await client.stopped(songs.single, const Duration(seconds: 10));
    expect(requests, isEmpty);
    await client.stopped(songs.single, const Duration(seconds: 60));
    expect(requests.single.url.queryParameters['submission'], 'true');
  });

  test('Mauvais mot de passe signalé', () {
    final refused = throwsA(isA<SourceException>()
        .having((e) => e.message, 'message', contains('refusé')));
    expect(JellyfinClient.login(server, '127.0.0.1', 'a', 'faux'), refused);
    expect(NavidromeClient.login(server, '127.0.0.1', 'a', 'faux'), refused);
  });

  test('Comptes conservés au redémarrage, anciens réglages lus', () async {
    final directory = await Directory.systemTemp.createTemp('ratel');
    addTearDown(() => directory.delete(recursive: true));
    // Réglages écrits par la version 0.1.
    await File('${directory.path}/settings.json').writeAsString(jsonEncode({
      'sources': [
        {
          'id': '1',
          'name': 'IPTV',
          'type': 'xtream',
          'url': 'http://127.0.0.1',
          'username': 'u',
          'password': 'p',
        },
      ],
      'favorites': <String>[],
      'active': '1',
    }));
    final first = AppState(directory, client: server);
    await first.init();
    expect(first.error, isNull);
    await first.login(SourceType.navidrome, '127.0.0.1', 'bob', 'secret');

    final second = AppState(directory, client: server);
    await second.init();
    expect(second.active?.name, 'IPTV');
    expect(second.navidrome?.account.username, 'bob');
    expect(second.jellyfin, isNull);
  });

  test('Réglages de Yuki Player repris', () async {
    final root = await Directory.systemTemp.createTemp('ratel');
    addTearDown(() => root.delete(recursive: true));
    final old = await Directory('${root.path}/fr.soafone.yuki_player').create();
    await File('${old.path}/settings.json').writeAsString('{"volume": 40}');
    final current = Directory('${root.path}/fr.soafone.ratel');
    await importOldSettings(current);
    final copy = File('${current.path}/settings.json');
    expect(await copy.readAsString(), contains('40'));
    // Un second lancement ne remplace pas les nouveaux réglages.
    await copy.writeAsString('{}');
    await importOldSettings(current);
    expect(await copy.readAsString(), '{}');
  });

  testWidgets('Accueil : choix du service', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Service? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WelcomePage(
          accounts: const {Service.jellyfin: 'Connecté : Alice'},
          onSelect: (s) => selected = s,
        ),
      ),
    ));
    expect(find.textContaining('Connecté : Alice'), findsOneWidget);
    expect(find.textContaining('À connecter'), findsNWidgets(2));
    await tester.tap(find.text('Navidrome'));
    expect(selected, Service.navidrome);
  });
}
