// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';
import 'dart:typed_data';

/// Transforme des échantillons en hauteurs de barres, de 0 à 1.
class Spectrum {
  Spectrum({required this.sampleRate, this.bandCount = 48})
      : bands = Float64List(bandCount) {
    for (var i = 0; i < size; i++) {
      _window[i] = 0.5 - 0.5 * cos(2 * pi * i / (size - 1));
    }
  }

  static const size = 2048;
  static const _low = 40.0;

  final int sampleRate;
  final int bandCount;
  final Float64List bands;
  final _window = Float64List(size);
  final _real = Float64List(size);
  final _imaginary = Float64List(size);

  double get _high => sampleRate * 0.45;

  /// Limite basse de la bande [index], en hertz.
  double edge(int index) =>
      _low * pow(_high / _low, index / bandCount).toDouble();

  /// [samples] : [size] valeurs entre -1 et 1, ou null pour laisser retomber.
  void update(Float64List? samples, Duration elapsed) {
    final fall = elapsed.inMicroseconds / 1e6 * 1.6;
    if (samples != null) {
      for (var i = 0; i < size; i++) {
        _real[i] = samples[i] * _window[i];
        _imaginary[i] = 0;
      }
      _transform(_real, _imaginary);
    }
    for (var band = 0; band < bandCount; band++) {
      var level = 0.0;
      if (samples != null) {
        final from = (edge(band) * size / sampleRate).round();
        final to = max(from + 1, (edge(band + 1) * size / sampleRate).round());
        var power = 0.0;
        for (var i = from; i < to && i < size ~/ 2; i++) {
          power = max(
            power,
            _real[i] * _real[i] + _imaginary[i] * _imaginary[i],
          );
        }
        // Un sinus au maximum vaut 0 dB.
        final decibels = 10 * log(power * 16 / (size * size) + 1e-12) / ln10;
        // Les aigus sont naturellement plus faibles : on les relève.
        final tilt = 2.5 * log(edge(band) / 100) / ln2;
        level = ((decibels + tilt + 62) / 55).clamp(0.0, 1.0);
      }
      bands[band] = max(level, bands[band] - fall).clamp(0.0, 1.0);
    }
  }

  static void _transform(Float64List real, Float64List imaginary) {
    final n = real.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final r = real[i], im = imaginary[i];
        real[i] = real[j];
        imaginary[i] = imaginary[j];
        real[j] = r;
        imaginary[j] = im;
      }
    }
    for (var length = 2; length <= n; length <<= 1) {
      final half = length >> 1;
      for (var k = 0; k < half; k++) {
        final angle = -2 * pi * k / length;
        final wr = cos(angle), wi = sin(angle);
        for (var i = k; i < n; i += length) {
          final j = i + half;
          final r = real[j] * wr - imaginary[j] * wi;
          final im = real[j] * wi + imaginary[j] * wr;
          real[j] = real[i] - r;
          imaginary[j] = imaginary[i] - im;
          real[i] += r;
          imaginary[i] += im;
        }
      }
    }
  }
}
