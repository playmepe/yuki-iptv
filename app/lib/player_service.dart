// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'models.dart';
import 'xtream.dart';

class PlayerService extends ChangeNotifier {
  PlayerService() {
    controller = VideoController(player);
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
        if (position > const Duration(seconds: 10)) _retries = 0;
      }),
      player.stream.completed.listen((completed) {
        if (completed) _reconnect();
      }),
    ];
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

  Channel? current;
  List<Channel> _queue = const [];
  String? error;
  int _retries = 0;

  Future<void> play(Channel channel, List<Channel> queue) async {
    _queue = queue;
    _retries = 0;
    await _open(channel);
  }

  Future<void> _open(Channel channel) async {
    current = channel;
    error = null;
    notifyListeners();
    await player.open(Media(channel.url, httpHeaders: {
      'User-Agent': defaultUserAgent,
      ...channel.headers,
    }));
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

  Future<void> step(int offset) async {
    final channel = current;
    if (channel == null) return;
    final playable = [
      for (final c in _queue)
        if (!c.isSeries) c,
    ];
    final index = playable.indexWhere((c) => c.key == channel.key);
    if (index < 0) return;
    _retries = 0;
    await _open(playable[(index + offset) % playable.length]);
  }

  Future<void> stop() async {
    current = null;
    error = null;
    notifyListeners();
    await player.stop();
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
