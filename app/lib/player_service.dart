// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'equalizer.dart';
import 'models.dart';
import 'xtream.dart';

class PlayerService extends ChangeNotifier {
  PlayerService() {
    controller = VideoController(player);
    equalizer.addListener(_scheduleEqualizer);
    _subscriptions = [
      player.stream.error.listen((_) {
        error = 'Lecture impossible : flux indisponible ou format non géré.';
        notifyListeners();
      }),
      player.stream.position.listen((position) {
        if (position > Duration.zero && error != null) {
          error = null;
          notifyListeners();
        }
        if (position > Duration.zero) _position = position;
        if (position > const Duration(seconds: 10)) _retries = 0;
      }),
      player.stream.completed.listen((completed) {
        if (completed) _onCompleted();
      }),
    ];
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      final channel = _reported;
      if (channel == null) return;
      _report(channel.reporter?.progress(
        channel,
        _position,
        !player.state.playing,
      ));
    });
  }

  final Player player = Player(
    configuration: const PlayerConfiguration(
      title: 'Yuki Player',
      protocolWhitelist: [
        'udp', 'rtp', 'rtsp', 'rtmp', 'rtmps', 'tcp', 'tls', 'data', 'file', //
        'http', 'https', 'crypto', 'httpproxy', 'hls',
      ],
    ),
  );
  late final VideoController controller;
  late final List<StreamSubscription<dynamic>> _subscriptions;

  late final Timer _timer;

  final equalizer = Equalizer();
  Timer? _equalizerTimer;

  /// Regroupe les changements pendant qu'un curseur bouge.
  void _scheduleEqualizer() {
    if (_equalizerTimer?.isActive ?? false) return;
    _equalizerTimer = Timer(const Duration(milliseconds: 120), () async {
      final platform = player.platform;
      if (platform is! NativePlayer) return;
      await platform.setProperty(
        'replaygain-fallback',
        equalizer.headroom.toStringAsFixed(1),
      );
      await platform.setProperty('af', equalizer.filter);
    });
  }

  Channel? current;

  /// Élément dont le serveur attend encore l'arrêt.
  Channel? _reported;
  Duration _position = Duration.zero;
  List<Channel> _queue = const [];
  String? error;
  int _retries = 0;

  Future<void> play(Channel channel, List<Channel> queue) async {
    _queue = queue;
    _retries = 0;
    await _open(channel);
  }

  Future<void> _open(Channel channel) async {
    _finish();
    current = channel;
    error = null;
    _position = channel.start;
    notifyListeners();
    await player.open(Media(
      channel.url,
      start: channel.start > Duration.zero ? channel.start : null,
      httpHeaders: {
        'User-Agent': defaultUserAgent,
        ...channel.headers,
      },
    ));
    if (!identical(channel, current) || channel.reporter == null) return;
    _reported = channel;
    _report(channel.reporter?.started(channel, channel.start));
  }

  void _finish() {
    final channel = _reported;
    _reported = null;
    if (channel != null) {
      _report(channel.reporter?.stopped(channel, _position));
    }
  }

  /// Un serveur injoignable ne doit pas gêner la lecture.
  void _report(Future<void>? request) {
    request?.catchError((Object _) {});
  }

  Future<void> _onCompleted() async {
    final channel = current;
    if (channel == null) return;
    if (channel.kind == MediaKind.live) return _reconnect();
    // Sans lecture réelle, on n'enchaîne pas : toute la liste défilerait.
    final played = _position > const Duration(seconds: 1);
    _finish();
    if (channel.autoNext && played) await step(1, wrap: false);
  }

  double _audible = 100;

  /// Volume de 0 à 100.
  Future<void> setVolume(double volume) =>
      player.setVolume(volume.clamp(0.0, 100.0));

  Future<void> changeVolume(double offset) =>
      setVolume(player.state.volume + offset);

  Future<void> toggleMute() async {
    final volume = player.state.volume;
    if (volume > 0) _audible = volume;
    await setVolume(volume > 0 ? 0 : _audible);
  }

  Future<void> seekBy(Duration offset) async {
    final target = player.state.position + offset;
    await player.seek(target < Duration.zero ? Duration.zero : target);
  }

  /// Un direct ne se termine pas : c'est une coupure, on relance trois fois.
  Future<void> _reconnect() async {
    final channel = current;
    if (channel == null || channel.kind != MediaKind.live) return;
    if (_retries >= 3) return;
    _retries++;
    await Future<void>.delayed(Duration(seconds: 2 * _retries));
    if (identical(channel, current)) await _open(channel);
  }

  Future<void> step(int offset, {bool wrap = true}) async {
    final channel = current;
    if (channel == null) return;
    final playable = [
      for (final c in _queue)
        if (!c.isSeries) c,
    ];
    final index = playable.indexWhere((c) => c.key == channel.key);
    if (index < 0) return;
    if (!wrap && index + offset >= playable.length) return;
    _retries = 0;
    await _open(playable[(index + offset) % playable.length]);
  }

  Future<void> stop() async {
    _finish();
    current = null;
    error = null;
    notifyListeners();
    await player.stop();
  }

  @override
  void dispose() {
    _timer.cancel();
    _equalizerTimer?.cancel();
    equalizer.dispose();
    for (final s in _subscriptions) {
      s.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
