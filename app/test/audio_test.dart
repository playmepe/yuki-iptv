// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuki_player/equalizer.dart';
import 'package:yuki_player/equalizer_panel.dart';
import 'package:yuki_player/spectrum.dart';
import 'package:yuki_player/visualizer.dart';

Float64List _sine(double frequency, int rate) => Float64List.fromList([
      for (var i = 0; i < Spectrum.size; i++)
        0.5 * sin(2 * pi * frequency * i / rate),
    ]);

void main() {
  test('Égaliseur : filtre, réponse et marge', () {
    final equalizer = Equalizer();
    expect(equalizer.filter, '');
    equalizer.setGain(5, 6.2);
    expect(equalizer.enabled, isTrue);
    expect(
      equalizer.filter,
      'format=format=floatp:srate=48000,'
      'lavfi=[equalizer=f=1000:width_type=o:width=1:g=6.0]',
    );
    expect(equalizer.response(1000), closeTo(6, 0.01));
    expect(equalizer.response(60), closeTo(0, 0.2));
    expect(equalizer.headroom, closeTo(-6, 0.1));

    // Des bandes voisines s'additionnent : la marge en tient compte.
    equalizer.setPreset('Basses');
    expect(equalizer.preset, 'Basses');
    expect(equalizer.headroom, lessThan(-7));

    final copy = Equalizer()..restore(equalizer.toJson());
    expect(copy.filter, equalizer.filter);
    equalizer.setEnabled(false);
    expect(equalizer.filter, '');
    expect(equalizer.headroom, 0);
    copy.restore({'gains': 'invalide'});
    expect(copy.preset, 'Basses');
  });

  test('Spectre : la bonne barre monte, puis retombe', () {
    const rate = 22050;
    for (final frequency in [120.0, 1000.0, 5000.0]) {
      final spectrum = Spectrum(sampleRate: rate)
        ..update(_sine(frequency, rate), Duration.zero);
      final top = spectrum.bands.indexed
          .reduce((a, b) => b.$2 > a.$2 ? b : a)
          .$1;
      expect(spectrum.edge(top - 1), lessThan(frequency));
      expect(spectrum.edge(top + 2), greaterThan(frequency));
      spectrum.update(null, const Duration(seconds: 1));
      expect(spectrum.bands.every((b) => b == 0), isTrue);
    }
  });

  testWidgets('Égaliseur en surimpression sur un petit téléphone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final equalizer = Equalizer();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(actions: [EqualizerButton(equalizer: equalizer)]),
        body: const Text('lecture'),
      ),
    ));
    await tester.tap(find.byTooltip('Égaliseur'));
    await tester.pumpAndSettle();
    expect(find.text('lecture'), findsOneWidget);
    expect(find.text('16k'), findsOneWidget);

    // Télécommande ou clavier : la première bande est sélectionnée.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(equalizer.gains.take(3), [1, -1, 0]);

    await tester.ensureVisible(find.text('Rock'));
    await tester.pump();
    await tester.tap(find.text('Rock'));
    await tester.pump();
    expect(equalizer.preset, 'Rock');

    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('16k'), findsNothing);
  });

  testWidgets('Visualiseur : les trois styles se dessinent', (tester) async {
    final frame = VisualizerFrame()
      ..update(_sine(1000, 22050), Duration.zero);
    for (final style in VisualizerStyle.values) {
      await tester.pumpWidget(CustomPaint(
        size: const Size(300, 200),
        painter: VisualizerPainter(frame, style, Colors.blue, Colors.pink),
      ));
      expect(tester.takeException(), isNull);
    }
  });
}
