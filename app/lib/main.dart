// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'audio_handler.dart';
import 'gamepad.dart';
import 'pcm_tap.dart';
import 'player_service.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final state = AppState(await getApplicationSupportDirectory());
  final player = PlayerService();
  await state.init();
  PcmTap.cleanUp();
  player.equalizer
    ..restore(state.equalizer)
    ..addListener(() => state.saveEqualizer(player.equalizer.toJson()));
  if (isDesktop) {
    await player.setVolume(state.volume);
    player.player.stream.volume.listen(state.saveVolume);
  }
  runApp(YukiApp(state: state, player: player));
  if (Platform.isAndroid) await startAudioHandler(player);
}

class YukiApp extends StatefulWidget {
  const YukiApp({super.key, required this.state, required this.player});

  final AppState state;
  final PlayerService player;

  @override
  State<YukiApp> createState() => _YukiAppState();
}

class _YukiAppState extends State<YukiApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () {
      // Sur ordinateur, réduire la fenêtre ne coupe pas la lecture.
      // La musique, elle, continue en arrière-plan.
      final music = widget.player.current?.isMusic ?? false;
      if (Platform.isAndroid && !music) widget.player.player.pause();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Yuki Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3F7CAC),
          brightness: Brightness.dark,
        ),
        // Visible de loin, pour la télécommande.
        focusColor: const Color(0x553F7CAC),
      ),
      home: Shell(state: widget.state, player: widget.player),
    );
  }
}
