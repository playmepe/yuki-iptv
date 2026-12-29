// Copyright (c) 2026 contributeurs RATEL
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'equalizer.dart';
import 'gamepad.dart';

bool _open = false;

/// Affiche l'égaliseur par-dessus l'écran, sans masquer ni couper la lecture.
Future<void> showEqualizer(BuildContext context, Equalizer equalizer) async {
  if (_open) return;
  _open = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer l’égaliseur',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (_, animation, __, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: child,
      ),
      pageBuilder: (_, __, ___) => SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: EqualizerPanel(equalizer: equalizer),
        ),
      ),
    );
  } finally {
    _open = false;
  }
}

class EqualizerButton extends StatelessWidget {
  const EqualizerButton({super.key, required this.equalizer});

  final Equalizer equalizer;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: equalizer,
        builder: (context, _) => IconButton(
          tooltip: 'Égaliseur',
          isSelected: equalizer.enabled,
          onPressed: () => showEqualizer(context, equalizer),
          icon: const Icon(Icons.equalizer),
        ),
      );
}

class EqualizerPanel extends StatelessWidget {
  const EqualizerPanel({super.key, required this.equalizer});

  final Equalizer equalizer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Les petits écrans en paysage gardent des curseurs utilisables.
    final height =
        (MediaQuery.sizeOf(context).height * 0.35).clamp(110.0, 220.0);
    return Padding(
      padding: const EdgeInsets.all(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Material(
          color: colors.surface.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: ListenableBuilder(
            listenable: equalizer,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        'Égaliseur',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Switch(
                      value: equalizer.enabled,
                      onChanged: equalizer.setEnabled,
                    ),
                    IconButton(
                      tooltip: 'Fermer',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ]),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final name in Equalizer.presets.keys)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(name),
                            selected: equalizer.preset == name,
                            onSelected: (_) => equalizer.setPreset(name),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                  child: SizedBox(
                    height: height,
                    child: CustomPaint(
                      painter: _CurvePainter(
                        equalizer,
                        colors.primary
                            .withValues(alpha: equalizer.enabled ? 0.7 : 0.25),
                      ),
                      child: Row(children: [
                        for (var i = 0; i < Equalizer.frequencies.length; i++)
                          Expanded(
                            child: _Band(
                              equalizer: equalizer,
                              band: i,
                              autofocus: i == 0,
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hauteur réservée au gain en haut et à la fréquence en bas.
const _label = 20.0;

double _gainToY(double gain, double height) =>
    _label +
    (height - 2 * _label) *
        (1 - (gain / Equalizer.maxGain).clamp(-1.0, 1.0)) /
        2;

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.equalizer, this.color) : gains = equalizer.gains;

  final Equalizer equalizer;
  final List<double> gains;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final zero = _gainToY(0, size.height);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()..color = color.withValues(alpha: 0.25),
    );
    // Les bandes sont espacées d'une octave, centrées dans leur colonne.
    final column = size.width / Equalizer.frequencies.length;
    final path = Path();
    for (var x = 0.0; x <= size.width; x += 3) {
      final frequency =
          min(31.25 * pow(2, x / column - 0.5).toDouble(), 23000.0);
      final y = _gainToY(equalizer.response(frequency), size.height);
      x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.gains != gains || old.color != color;
}

/// Curseur vertical : doigt, souris, flèches, télécommande ou manette.
class _Band extends StatefulWidget {
  const _Band({
    required this.equalizer,
    required this.band,
    required this.autofocus,
  });

  final Equalizer equalizer;
  final int band;
  final bool autofocus;

  @override
  State<_Band> createState() => _BandState();
}

class _BandState extends State<_Band> {
  bool _focused = false;

  double get _gain => widget.equalizer.gains[widget.band];

  void _change(double offset) =>
      widget.equalizer.setGain(widget.band, _gain + offset);

  void _drag(double y, double height) {
    final ratio = (y - _label) / (height - 2 * _label);
    widget.equalizer.setGain(
      widget.band,
      Equalizer.maxGain * (1 - 2 * ratio),
    );
  }

  bool _onPad(PadCommand command) {
    if (command == PadCommand.up) {
      _change(1);
    } else if (command == PadCommand.down) {
      _change(-1);
    } else if (command == PadCommand.activate) {
      widget.equalizer.setGain(widget.band, 0);
    } else {
      return false;
    }
    return true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final command = key == LogicalKeyboardKey.arrowUp
        ? PadCommand.up
        : key == LogicalKeyboardKey.arrowDown
            ? PadCommand.down
            : key == LogicalKeyboardKey.select ||
                    key == LogicalKeyboardKey.enter
                ? PadCommand.activate
                : null;
    if (command == null) return KeyEventResult.ignored;
    _onPad(command);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final frequency = Equalizer.frequencies[widget.band];
    final name =
        frequency < 1000 ? '$frequency' : '${frequency ~/ 1000}k';
    final gain = _gain;
    final value = gain == gain.roundToDouble()
        ? gain.toStringAsFixed(0)
        : gain.toStringAsFixed(1);
    // Annoncées par les lecteurs d'écran.
    String announce(double gain) =>
        '${gain.clamp(-Equalizer.maxGain, Equalizer.maxGain)} décibels';
    final small = Theme.of(context).textTheme.labelSmall;
    return PadHandler(
      onCommand: _onPad,
      child: Focus(
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        onFocusChange: (value) => setState(() => _focused = value),
        child: Semantics(
          slider: true,
          label: '$frequency hertz',
          value: announce(gain),
          increasedValue: announce(gain + 1),
          decreasedValue: announce(gain - 1),
          onIncrease: () => _change(1),
          onDecrease: () => _change(-1),
          child: LayoutBuilder(
            builder: (_, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) =>
                  _drag(d.localPosition.dy, constraints.maxHeight),
              onDoubleTap: () => widget.equalizer.setGain(widget.band, 0),
              onVerticalDragUpdate: (d) =>
                  _drag(d.localPosition.dy, constraints.maxHeight),
              child: ExcludeSemantics(
                child: Stack(children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BandPainter(
                        gain,
                        widget.equalizer.enabled
                            ? colors.primary
                            : colors.outline,
                        _focused ? colors.onSurface : null,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Text(gain > 0 ? '+$value' : value, style: small),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Text(name, style: small),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.gain, this.color, this.focusColor);

  final double gain;
  final Color color;
  final Color? focusColor;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final line = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(x, _label + 2),
      Offset(x, size.height - _label - 2),
      line,
    );
    final y = _gainToY(gain, size.height);
    canvas.drawLine(
      Offset(x, _gainToY(0, size.height)),
      Offset(x, y),
      line..color = color,
    );
    canvas.drawCircle(Offset(x, y), 8, Paint()..color = color);
    final focus = focusColor;
    if (focus != null) {
      canvas.drawCircle(
        Offset(x, y),
        11,
        Paint()
          ..color = focus
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.gain != gain || old.color != color || old.focusColor != focusColor;
}
