// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter/foundation.dart';

/// Égaliseur à dix bandes, appliqué par les filtres de mpv.
class Equalizer extends ChangeNotifier {
  static const frequencies = [
    31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000, //
  ];
  static const maxGain = 12.0;

  static const presets = <String, List<double>>{
    'Plat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    'Basses': [7, 6, 5, 3, 1, 0, 0, 0, 0, 0],
    'Voix': [-4, -3, -1, 1, 3, 4, 4, 3, 1, 0],
    'Rock': [5, 4, 3, 1, -1, -1, 1, 3, 4, 5],
    'Pop': [-1, 0, 2, 3, 4, 3, 1, 0, -1, -1],
    'Électro': [6, 5, 2, 0, -2, 1, 1, 2, 5, 6],
    'Jazz': [3, 2, 1, 2, -1, -1, 0, 1, 3, 4],
    'Classique': [4, 3, 2, 1, 0, 0, 0, 2, 3, 4],
    'Aigus': [0, 0, 0, 0, 0, 1, 3, 5, 6, 7],
  };

  bool _enabled = false;
  List<double> _gains = List.filled(frequencies.length, 0);

  bool get enabled => _enabled;
  List<double> get gains => List.unmodifiable(_gains);

  String? get preset {
    for (final entry in presets.entries) {
      if (listEquals(entry.value, _gains)) return entry.key;
    }
    return null;
  }

  void setEnabled(bool value) {
    if (value == _enabled) return;
    _enabled = value;
    notifyListeners();
  }

  /// Régler une bande active l'égaliseur.
  void setGain(int band, double gain) {
    // Demi-décibels : assez fin, et évite de recharger le filtre pour rien.
    final value = (gain.clamp(-maxGain, maxGain) * 2).round() / 2;
    if (_enabled && _gains[band] == value) return;
    _gains = [..._gains]..[band] = value;
    _enabled = true;
    notifyListeners();
  }

  void setPreset(String name) {
    _gains = [...presets[name]!];
    _enabled = true;
    notifyListeners();
  }

  /// Gain total en décibels à une fréquence donnée.
  double response(double frequency) {
    var total = 0.0;
    for (var i = 0; i < _gains.length; i++) {
      if (_gains[i] == 0) continue;
      total += _peak(frequency, frequencies[i].toDouble(), _gains[i]);
    }
    return total;
  }

  /// Réponse du filtre « equalizer » de FFmpeg, largeur d'une octave.
  static double _peak(double frequency, double center, double gain) {
    const rate = 48000;
    final a = pow(10, gain / 40).toDouble();
    final w0 = 2 * pi * center / rate;
    final x = ln2 / 2 * w0 / sin(w0);
    final alpha = sin(w0) * (exp(x) - exp(-x)) / 2;
    final w = 2 * pi * frequency / rate;

    double power(double k) {
      final b0 = 1 + alpha * k, b1 = -2 * cos(w0), b2 = 1 - alpha * k;
      final real = b0 + b1 * cos(w) + b2 * cos(2 * w);
      final imaginary = b1 * sin(w) + b2 * sin(2 * w);
      return real * real + imaginary * imaginary;
    }

    return 10 * log(power(a) / power(1 / a)) / ln10;
  }

  bool get _active => _enabled && _gains.any((g) => g != 0);

  /// Valeur de la propriété « af » de mpv.
  String get filter {
    if (!_active) return '';
    final bands = [
      for (var i = 0; i < _gains.length; i++)
        if (_gains[i] != 0)
          'equalizer=f=${frequencies[i]}:width_type=o:width=1:g=${_gains[i]}',
    ];
    // 48 kHz : la bande de 16 kHz n'existe pas dans un flux à 22 kHz.
    return 'format=format=floatp:srate=48000,lavfi=[${bands.join(',')}]';
  }

  /// Atténuation en décibels évitant la saturation des bandes amplifiées.
  double get headroom {
    if (!_active) return 0;
    var peak = 0.0;
    for (var f = 20.0; f < 20000; f *= 1.1) {
      peak = max(peak, response(f));
    }
    return -peak;
  }

  Map<String, dynamic> toJson() => {'enabled': _enabled, 'gains': _gains};

  void restore(Map<String, dynamic>? json) {
    final gains = json?['gains'];
    if (gains is! List || gains.length != frequencies.length) return;
    _gains = [
      for (final g in gains)
        (g as num).toDouble().clamp(-maxGain, maxGain).toDouble(),
    ];
    _enabled = json?['enabled'] == true;
    notifyListeners();
  }
}
