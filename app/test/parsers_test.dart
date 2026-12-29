// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yuki_player/models.dart';
import 'package:yuki_player/parsers.dart';
import 'package:yuki_player/xtream.dart';

void main() {
  // m3u_expected.json a été produit par le parseur Python d'origine.
  final expected = jsonDecode(
    File('test/m3u_expected.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  for (final entry in expected.entries) {
    test('M3U identique au parseur Python : ${entry.key}', () {
      final playlist =
          parseM3u(File('../tests/m3u/${entry.key}').readAsStringSync());
      final result = [
        for (final c in playlist.channels)
          {
            'title': c.title,
            'tvg-name': c.tvgName,
            'tvg-ID': c.tvgId,
            'tvg-logo': c.logo,
            'tvg-group': c.group.isEmpty ? 'All channels' : c.group,
            'tvg-url': c.tvgUrl,
            'catchup': c.catchup,
            'catchup-source': c.catchupSource,
            'catchup-days': c.catchupDays,
            'useragent': c.userAgent,
            'referer': c.referer,
            'url': c.url,
          },
      ];
      final want = entry.value as Map<String, dynamic>;
      expect(result, want['channels']);
      expect(playlist.epgUrls, want['epg']);
    });
  }

  test('XSPF', () {
    final playlist = parsePlaylist('''
<?xml version="1.0" encoding="UTF-8"?>
<playlist version="1" xmlns="http://xspf.org/ns/0/"><trackList>
<track><title>Une</title><album>Infos</album><location>http://127.0.0.1/1</location></track>
</trackList></playlist>''');
    expect(playlist.channels.single.title, 'Une');
    expect(playlist.channels.single.group, 'Infos');
  });

  test('Contenu invalide refusé', () {
    expect(() => parsePlaylist('pas une playlist'), throwsFormatException);
  });

  test('Épisodes regroupés en série', () {
    final result = groupSeries([
      Channel(title: 'Chaîne', url: 'http://127.0.0.1/0'),
      Channel(title: 'Exemple S01 E01', url: 'http://127.0.0.1/1'),
      Channel(title: 'Exemple S01 E02', url: 'http://127.0.0.1/2'),
    ]);
    expect(result.length, 2);
    expect(result.last.title, 'Exemple');
    expect(result.last.episodes.length, 2);
  });

  group('Xtream', () {
    final source = Source(
      id: '1',
      name: 'Test',
      type: SourceType.xtream,
      url: '127.0.0.1:8080/',
      username: 'demo',
      password: 'a/b',
    );
    XtreamClient client({int auth = 1}) => XtreamClient(
          source,
          MockClient((request) async {
            final body = switch (request.url.queryParameters['action']) {
              null => {
                  'user_info': {'auth': auth},
                },
              'get_live_categories' => [
                  {'category_id': '1', 'category_name': 'Infos'},
                ],
              'get_live_streams' => [
                  {'name': 'Une', 'stream_id': 5, 'category_id': '1'},
                ],
              'get_series' => [
                  {'name': 'Série', 'series_id': 7, 'cover': null},
                ],
              'get_series_info' => {
                  'episodes': {
                    '1': [
                      {
                        'id': '9',
                        'season': 1,
                        'episode_num': 2,
                        'title': 'Début',
                        'container_extension': 'mkv',
                      },
                    ],
                  },
                },
              _ => <dynamic>[],
            };
            return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
          }),
        );

    test('chaînes et séries', () async {
      final channels = (await client().load()).channels;
      expect(channels.first.url, 'http://127.0.0.1:8080/live/demo/a%2Fb/5.ts');
      expect(channels.first.group, 'Infos');
      final episodes = await client().episodes(channels.last);
      expect(episodes.single.title, 'S01E02 Début');
      expect(
        episodes.single.url,
        'http://127.0.0.1:8080/series/demo/a%2Fb/9.mkv',
      );
    });

    test('identifiants refusés', () {
      expect(client(auth: 0).load(), throwsA(isA<SourceException>()));
    });
  });

  test('Cache aller-retour', () {
    final playlist = Playlist(
      [Channel(title: 'A', url: 'http://127.0.0.1/a', referer: 'r')],
      epgUrls: ['e'],
    );
    final copy = Playlist.fromJson(
      jsonDecode(jsonEncode(playlist.toJson())) as Map<String, dynamic>,
    );
    expect(copy.channels.single.referer, 'r');
    expect(copy.epgUrls, ['e']);
  });
}
