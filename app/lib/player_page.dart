// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'player_service.dart';

/// Vidéo avec le titre et l'erreur éventuelle.
class PlayerView extends StatelessWidget {
  const PlayerView({super.key, required this.player, this.onExpand});

  final PlayerService player;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final channel = player.current;
        if (channel == null) {
          return const Center(child: Text('Choisissez une chaîne.'));
        }
        return Column(children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              Video(controller: player.controller),
              if (player.error != null)
                Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(player.error!, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ]),
          ),
          if (onExpand != null)
            ListTile(
              title: Text(channel.title, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: 'Agrandir',
                  onPressed: onExpand,
                  icon: const Icon(Icons.open_in_full),
                ),
                IconButton(
                  tooltip: 'Arrêter',
                  onPressed: player.stop,
                  icon: const Icon(Icons.stop),
                ),
              ]),
            ),
        ]);
      },
    );
  }
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.player});

  final PlayerService player;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  /// Télécommande : haut/bas change de chaîne, OK met en pause.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.channelUp ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.arrowUp) {
      widget.player.step(-1);
    } else if (key == LogicalKeyboardKey.channelDown ||
        key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.arrowDown) {
      widget.player.step(1);
    } else if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      widget.player.player.playOrPause();
    } else if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return Focus(
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          toolbarHeight: 48,
          title: ListenableBuilder(
            listenable: player,
            builder: (_, __) => Text(player.current?.title ?? ''),
          ),
          actions: [
            IconButton(
              tooltip: 'Précédent',
              onPressed: () => player.step(-1),
              icon: const Icon(Icons.skip_previous),
            ),
            IconButton(
              tooltip: 'Suivant',
              onPressed: () => player.step(1),
              icon: const Icon(Icons.skip_next),
            ),
          ],
        ),
        body: SafeArea(
          // Prend le focus pour que la télécommande agisse sur la lecture.
          child: Focus(autofocus: true, child: PlayerView(player: player)),
        ),
      ),
    );
  }
}
