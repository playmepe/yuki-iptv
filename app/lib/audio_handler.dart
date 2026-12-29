// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import 'player_service.dart';

/// Garde la musique active en arrière-plan et affiche la notification Android.
Future<void> startAudioHandler(PlayerService player) async {
  try {
    await AudioService.init(
      builder: () => _YukiAudioHandler(player),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'fr.soafone.yuki_player.audio',
        androidNotificationChannelName: 'Lecture de musique',
      ),
    );
  } catch (e) {
    // La lecture reste possible au premier plan.
    debugPrint('Lecture en arrière-plan indisponible : ${e.runtimeType}');
  }
}

class _YukiAudioHandler extends BaseAudioHandler with SeekHandler {
  _YukiAudioHandler(this._service) {
    _service.addListener(_update);
    final stream = _service.player.stream;
    stream.playing.listen((_) => _update());
    stream.duration.listen((_) => _update());
    stream.buffering.listen((_) => _update());
    _update();
  }

  final PlayerService _service;

  void _update() {
    final channel = _service.current;
    if (channel == null || !channel.isMusic) {
      if (playbackState.value.processingState != AudioProcessingState.idle) {
        playbackState.add(PlaybackState());
      }
      return;
    }
    final state = _service.player.state;
    final item = MediaItem(
      id: channel.mediaId,
      title: channel.title,
      artist: channel.group,
      album: channel.album,
      duration:
          state.duration > Duration.zero ? state.duration : channel.duration,
      artUri: channel.logo.isEmpty ? null : Uri.tryParse(channel.logo),
    );
    final previous = mediaItem.value;
    if (previous?.id != item.id || previous?.duration != item.duration) {
      mediaItem.add(item);
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        state.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: state.buffering
          ? AudioProcessingState.buffering
          : AudioProcessingState.ready,
      playing: state.playing,
      updatePosition: state.position,
    ));
  }

  @override
  Future<void> play() => _service.player.play();

  @override
  Future<void> pause() => _service.player.pause();

  @override
  Future<void> stop() async {
    await _service.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _service.player.seek(position);
    _update();
  }

  @override
  Future<void> skipToNext() => _service.step(1);

  @override
  Future<void> skipToPrevious() => _service.step(-1);
}
