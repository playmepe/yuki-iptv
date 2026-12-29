// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yuki_player/gamepad.dart';
import 'package:yuki_player/models.dart';
import 'package:yuki_player/navidrome.dart';
import 'package:yuki_player/xtream.dart';

NormalizedGamepadEvent _event(
  double value, {
  GamepadButton? button,
  GamepadAxis? axis,
}) =>
    NormalizedGamepadEvent(
      gamepadId: '0',
      timestamp: 0,
      value: value,
      button: button,
      axis: axis,
      rawEvent: GamepadEvent(
        gamepadId: '0',
        timestamp: 0,
        type: button == null ? KeyType.analog : KeyType.button,
        key: '',
        value: value,
      ),
    );

void main() {
  group('Navidrome', () {
    final requests = <Uri>[];
    var refuse = false;
    late NavidromeClient client;

    setUp(() {
      requests.clear();
      refuse = false;
      client = NavidromeClient(
        Source(
          id: 'navidrome',
          name: 'bob',
          type: SourceType.navidrome,
          url: 'http://127.0.0.1',
          username: 'bob',
          password: 't',
          extra: 's',
        ),
        MockClient((request) async {
          requests.add(request.url);
          final data = refuse
              ? {
                  'status': 'failed',
                  'error': {'code': 50},
                }
              : {
                  'status': 'ok',
                  'playlist': {
                    'id': 'p1',
                    'entry': [
                      {'id': 'a', 'title': 'A', 'starred': '2026-01-01'},
                      {'id': 'b', 'title': 'B'},
                    ],
                  },
                  'playlists': {
                    'playlist': [
                      {'id': '1', 'name': 'À moi', 'owner': 'bob'},
                      {'id': '2', 'name': 'Autre', 'owner': 'eve'},
                      {
                        'id': '3',
                        'name': 'Auto',
                        'owner': 'bob',
                        'readonly': true,
                      },
                    ],
                  },
                };
          return http.Response.bytes(
            utf8.encode(jsonEncode({'subsonic-response': data})),
            200,
          );
        }),
      );
    });

    const playlist =
        MusicEntry(id: 'p1', type: MusicType.playlist, name: 'Test');

    test('favoris lus, modifiés et rétablis en cas de refus', () async {
      await client.songs(playlist);
      expect(client.isStarred('a'), isTrue);
      expect(client.isStarred('b'), isFalse);

      await client.toggleStar('b');
      expect(requests.last.path, '/rest/star.view');
      expect(requests.last.queryParameters['id'], 'b');
      expect(client.isStarred('b'), isTrue);

      await client.toggleStar('x', MusicType.album);
      expect(requests.last.queryParameters['albumId'], 'x');

      refuse = true;
      await expectLater(
        client.toggleStar('a'),
        throwsA(isA<SourceException>()),
      );
      expect(client.isStarred('a'), isTrue);
    });

    test('playlist créée avec tous ses titres, par lots', () async {
      final ids = [for (var i = 0; i < 120; i++) '$i'];
      await client.createPlaylist('Été', ids);
      expect(requests.first.queryParameters['name'], 'Été');
      final added = [
        for (final r in requests.skip(1))
          ...r.queryParametersAll['songIdToAdd']!,
      ];
      expect(requests.length, 4);
      expect(added, ids);
    });

    test('titre retiré seulement si sa position est la bonne', () async {
      await client.removeFromPlaylist(playlist, 1, 'b');
      expect(requests.last.queryParameters['songIndexToRemove'], '1');
      requests.clear();
      await expectLater(
        client.removeFromPlaylist(playlist, 0, 'b'),
        throwsA(isA<SourceException>()),
      );
      expect(requests.single.path, '/rest/getPlaylist.view');
    });

    test('seules mes playlists ordinaires sont modifiables', () async {
      final lists = await client.playlists();
      expect([for (final p in lists) p.editable], [true, false, false]);
    });
  });

  testWidgets('Manette : déplacement, validation et raccourcis',
      (tester) async {
    final events = StreamController<NormalizedGamepadEvent>();
    addTearDown(events.close);
    final pressed = <String>[];
    final commands = <PadCommand>[];
    var favorites = 0;
    await tester.pumpWidget(MaterialApp(
      home: GamepadNavigator(
        events: events.stream,
        onCommand: commands.add,
        child: Scaffold(
          body: Column(children: [
            TextButton(
              autofocus: true,
              onPressed: () => pressed.add('haut'),
              child: const Text('haut'),
            ),
            PadHandler(
              onCommand: (command) {
                if (command != PadCommand.favorite) return false;
                favorites++;
                return true;
              },
              child: TextButton(
                onPressed: () => pressed.add('bas'),
                child: const Text('bas'),
              ),
            ),
          ]),
        ),
      ),
    ));
    await tester.pump();

    Future<void> tap(GamepadButton button) async {
      events
        ..add(_event(1, button: button))
        ..add(_event(0, button: button));
      await tester.pump();
      await tester.pump();
    }

    await tap(GamepadButton.a);
    await tap(GamepadButton.y);
    expect(commands, [PadCommand.favorite]);

    // Stick gauche vers le bas, puis relâché.
    events
      ..add(_event(-0.9, axis: GamepadAxis.leftStickY))
      ..add(_event(0, axis: GamepadAxis.leftStickY));
    await tester.pump();
    await tester.pump();
    await tap(GamepadButton.a);
    expect(pressed, ['haut', 'bas']);

    await tap(GamepadButton.y);
    expect(favorites, 1);
    await tap(GamepadButton.rightBumper);
    expect(commands.last, PadCommand.nextService);

    // Maintenu, le volume se répète jusqu'au relâchement.
    commands.clear();
    events.add(_event(1, axis: GamepadAxis.rightStickY));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 410));
    await tester.pump(const Duration(milliseconds: 250));
    events.add(_event(0, axis: GamepadAxis.rightStickY));
    await tester.pump();
    final count = commands.length;
    expect(count, greaterThanOrEqualTo(3));
    await tester.pump(const Duration(seconds: 1));
    expect(commands.length, count);
  });
}
