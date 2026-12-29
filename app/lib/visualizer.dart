// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'equalizer_panel.dart';
import 'models.dart';
import 'pcm_tap.dart';
import 'player_service.dart';
import 'spectrum.dart';

enum VisualizerStyle { bars, wave, circle }

/// Image animée par la musique. Un appui change de style.
class Visualizer extends StatefulWidget {
  const Visualizer({super.key, required this.player});

  final PlayerService player;

  @override
  State<Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<Visualizer>
    with SingleTickerProviderStateMixin {
  /// Gardé d'une ouverture à l'autre.
  static VisualizerStyle _style = VisualizerStyle.bars;

  late final Ticker _ticker;
  late final StreamSubscription<Duration> _positions;
  final _frame = VisualizerFrame();
  final _sinceUpdate = Stopwatch()..start();
  Duration _position = Duration.zero;
  Duration _last = Duration.zero;
  PcmTap? _tap;
  Channel? _song;
  String? _message = 'Analyse du titre…';

  @override
  void initState() {
    super.initState();
    _position = widget.player.player.state.position;
    _positions = widget.player.player.stream.position.listen((position) {
      _position = position;
      _sinceUpdate.reset();
    });
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _positions.cancel();
    _tap?.close();
    _frame.dispose();
    super.dispose();
  }

  void _setMessage(String? message) {
    if (message != _message) setState(() => _message = message);
  }

  /// Suit le titre en cours. Appelé à chaque image : rien n'est téléchargé
  /// quand l'écran est éteint.
  void _follow() {
    final song = widget.player.current;
    if (identical(song, _song)) return;
    _song = song;
    _tap?.close();
    _tap = null;
    if (song == null || !song.isMusic) return;
    if (song.duration > PcmTap.maxDuration) {
      return _setMessage('Indisponible au-delà de 30 minutes');
    }
    _setMessage('Analyse du titre…');
    _tap = PcmTap(song)..start();
  }

  void _onTick(Duration now) {
    final elapsed = now - _last;
    _last = now;
    _follow();
    final tap = _tap;
    final playing = widget.player.player.state.playing &&
        !widget.player.player.state.buffering;
    Float64List? samples;
    if (tap != null && playing) {
      // mpv ne donne la position que quelques fois par seconde.
      final offset = _sinceUpdate.elapsed;
      samples = tap.read(
        _position + (offset < const Duration(seconds: 1) ? offset : Duration.zero),
        Spectrum.size,
      );
    }
    if (samples != null) {
      _setMessage(null);
    } else if (tap != null && tap.failed) {
      _setMessage('Visualiseur indisponible pour ce titre');
    }
    _frame.update(samples, elapsed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Visualiseur, changer de style',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => setState(() {
            _style = VisualizerStyle
                .values[(_style.index + 1) % VisualizerStyle.values.length];
          }),
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: VisualizerPainter(
                  _frame,
                  _style,
                  colors.primary,
                  colors.tertiary,
                ),
              ),
            ),
            if (_message != null) Center(child: Text(_message!)),
          ]),
        ),
      ),
    );
  }
}

class VisualizerFrame extends ChangeNotifier {
  final spectrum = Spectrum(sampleRate: PcmTap.sampleRate);
  final wave = Float64List(256);

  void update(Float64List? samples, Duration elapsed) {
    spectrum.update(samples, elapsed);
    for (var i = 0; i < wave.length; i++) {
      wave[i] = samples == null
          ? wave[i] * 0.85
          : samples[i * samples.length ~/ wave.length];
    }
    notifyListeners();
  }
}

class VisualizerPainter extends CustomPainter {
  VisualizerPainter(this.frame, this.style, this.first, this.second)
      : super(repaint: frame);

  final VisualizerFrame frame;
  final VisualizerStyle style;
  final Color first;
  final Color second;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (style) {
      case VisualizerStyle.bars:
        _bars(canvas, size);
      case VisualizerStyle.wave:
        _wave(canvas, size);
      case VisualizerStyle.circle:
        _circle(canvas, size);
    }
  }

  void _bars(Canvas canvas, Size size) {
    final bands = frame.spectrum.bands;
    final step = size.width / bands.length;
    // Le reflet occupe le quart inférieur.
    final base = size.height * 0.75;
    for (var i = 0; i < bands.length; i++) {
      final height = max(2.0, bands[i] * base * 0.95);
      final color = Color.lerp(first, second, i / bands.length)!;
      final left = i * step + step * 0.15;
      final width = step * 0.7;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, base - height, width, height),
          Radius.circular(width / 3),
        ),
        Paint()..color = color,
      );
      canvas.drawRect(
        Rect.fromLTWH(left, base + 3, width, height * 0.28),
        Paint()..color = color.withValues(alpha: 0.2),
      );
    }
  }

  void _wave(Canvas canvas, Size size) {
    final wave = frame.wave;
    final path = Path();
    for (var i = 0; i < wave.length; i++) {
      final x = size.width * i / (wave.length - 1);
      final y = size.height * (0.5 - wave[i] * 0.45);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        path,
        paint
          ..strokeWidth = 9
          ..color = second.withValues(alpha: 0.2),
      )
      ..drawPath(
        path,
        paint
          ..strokeWidth = 2.5
          ..color = first,
      );
  }

  void _circle(Canvas canvas, Size size) {
    final bands = frame.spectrum.bands;
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    var bass = 0.0;
    for (var i = 0; i < 8; i++) {
      bass += bands[i] / 8;
    }
    // Le disque bat avec les basses.
    final radius = outer * (0.38 + bass * 0.1);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = max(2, outer / 45);
    // Symétrie gauche-droite, graves en bas.
    for (var i = 0; i < bands.length * 2; i++) {
      final band = i < bands.length ? i : bands.length * 2 - 1 - i;
      final angle = pi / 2 + 2 * pi * (i + 0.5) / (bands.length * 2);
      final direction = Offset(cos(angle), sin(angle));
      final length = outer * 0.5 * bands[band] + 1;
      canvas.drawLine(
        center + direction * (radius + 4),
        center + direction * (radius + 4 + length),
        paint..color = Color.lerp(first, second, band / bands.length)!,
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = first.withValues(alpha: 0.12 + bass * 0.25),
    );
  }

  @override
  bool shouldRepaint(VisualizerPainter old) =>
      old.style != style || old.first != first || old.second != second;
}

/// Visualiseur en plein écran.
class VisualizerPage extends StatefulWidget {
  const VisualizerPage({super.key, required this.player});

  final PlayerService player;

  @override
  State<VisualizerPage> createState() => _VisualizerPageState();
}

class _VisualizerPageState extends State<VisualizerPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(children: [
            Row(children: [
              const BackButton(),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.player,
                  builder: (_, __) {
                    final song = widget.player.current;
                    return Text(
                      song == null
                          ? ''
                          : [song.title, song.group]
                              .where((s) => s.isNotEmpty)
                              .join(' · '),
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
              ),
              EqualizerButton(equalizer: widget.player.equalizer),
            ]),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Visualizer(player: widget.player),
              ),
            ),
          ]),
        ),
      );
}
