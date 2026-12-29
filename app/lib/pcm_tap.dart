// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'navidrome.dart';
import 'xtream.dart';

/// Décode un titre dans un fichier temporaire, pour en lire l'onde à la
/// position de lecture : le lecteur principal ne donne pas accès au son.
class PcmTap {
  PcmTap(this.song);

  static const sampleRate = 22050;
  static const maxDuration = Duration(minutes: 30);
  static const _prefix = 'yuki_visualizer_';

  final Channel song;
  Player? _player;
  File? _file;
  RandomAccessFile? _reader;
  bool _closed = false;
  bool failed = false;

  Future<void> start() async {
    try {
      final directory = await getTemporaryDirectory();
      await directory.create(recursive: true);
      final client = song.reporter;
      // Version allégée, si Navidrome sait convertir ; sinon l'original.
      final urls = [
        if (client is NavidromeClient) client.analysisUrl(song),
        song.url,
      ];
      for (final url in urls) {
        if (_closed) return;
        if (await _decode(url, directory)) return;
      }
      failed = true;
    } catch (_) {
      failed = true;
    }
  }

  /// Renvoie true dès que du son est disponible.
  Future<bool> _decode(String url, Directory directory) async {
    await _release();
    if (_closed) return true;
    final file = File('${directory.path}${Platform.pathSeparator}$_prefix'
        '${DateTime.now().microsecondsSinceEpoch}.pcm');
    final player = Player();
    _player = player;
    _file = file;
    final platform = player.platform;
    if (platform is! NativePlayer) return false;
    for (final MapEntry(:key, :value) in {
      'ao': 'pcm',
      'ao-pcm-file': file.path,
      'ao-pcm-waveheader': 'no',
      'audio-format': 's16',
      'audio-channels': 'mono',
      'audio-samplerate': '$sampleRate',
    }.entries) {
      await platform.setProperty(key, value);
    }
    var error = false;
    final subscription = player.stream.error.listen((_) => error = true);
    try {
      await player.open(Media(url, httpHeaders: {
        'User-Agent': defaultUserAgent,
        ...song.headers,
      }));
      for (var i = 0; i < 100 && !_closed && !error; i++) {
        if (await file.exists() && await file.length() > 0) {
          if (_closed) return true;
          _reader = await file.open();
          // Fermé pendant l'ouverture : close() n'a pas pu voir le lecteur.
          if (_closed) await _release();
          return true;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return _closed;
    } finally {
      await subscription.cancel();
    }
  }

  /// [count] échantillons autour de [position], ou null s'ils manquent encore.
  Float64List? read(Duration position, int count) {
    final reader = _reader;
    if (reader == null) return null;
    final center = position.inMicroseconds * sampleRate ~/ 1000000;
    final first = center - count ~/ 2;
    if (first < 0) return null;
    try {
      reader.setPositionSync(first * 2);
      final bytes = reader.readSync(count * 2);
      if (bytes.length < count * 2) return null;
      final data = ByteData.sublistView(bytes);
      final samples = Float64List(count);
      for (var i = 0; i < count; i++) {
        samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
      }
      return samples;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _release() async {
    final reader = _reader;
    final player = _player;
    final file = _file;
    _reader = null;
    _player = null;
    _file = null;
    try {
      await reader?.close();
      await player?.dispose();
      if (file != null && await file.exists()) await file.delete();
    } catch (_) {
      // Un fichier resté là sera supprimé au prochain lancement.
    }
  }

  Future<void> close() {
    _closed = true;
    return _release();
  }

  /// Supprime les fichiers laissés par un arrêt brutal.
  static Future<void> cleanUp() async {
    try {
      final directory = await getTemporaryDirectory();
      await for (final entry in directory.list()) {
        final name = entry.path.split(Platform.pathSeparator).last;
        if (entry is File && name.startsWith(_prefix)) await entry.delete();
      }
    } catch (_) {
      // Sans conséquence.
    }
  }
}
