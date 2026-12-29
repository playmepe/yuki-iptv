// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'equalizer_panel.dart';
import 'gamepad.dart';
import 'models.dart';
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
        if (channel == null || channel.isMusic) {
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
                EqualizerButton(equalizer: player.equalizer),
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
  /// Télécommande : OK met en pause ; haut/bas change de chaîne en direct,
  /// gauche/droite avance ou recule dans un film.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final live = widget.player.current?.kind == MediaKind.live;
    if (key == LogicalKeyboardKey.channelUp ||
        key == LogicalKeyboardKey.pageUp ||
        live && key == LogicalKeyboardKey.arrowUp) {
      widget.player.step(-1);
    } else if (key == LogicalKeyboardKey.channelDown ||
        key == LogicalKeyboardKey.pageDown ||
        live && key == LogicalKeyboardKey.arrowDown) {
      widget.player.step(1);
    } else if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      widget.player.player.playOrPause();
    } else if (!live && key == LogicalKeyboardKey.arrowLeft) {
      widget.player.seekBy(const Duration(seconds: -10));
    } else if (!live && key == LogicalKeyboardKey.arrowRight) {
      widget.player.seekBy(const Duration(seconds: 10));
    } else if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Manette, quand la vidéo est sélectionnée.
  bool _onPad(PadCommand command) {
    final player = widget.player;
    final live = player.current?.kind == MediaKind.live;
    switch (command) {
      case PadCommand.activate:
        player.player.playOrPause();
      case PadCommand.up when live:
        player.step(-1);
      case PadCommand.down when live:
        player.step(1);
      case PadCommand.left when !live:
        player.seekBy(const Duration(seconds: -10));
      case PadCommand.right when !live:
        player.seekBy(const Duration(seconds: 10));
      default:
        return false;
    }
    return true;
  }

  void _showTracks() {
    final player = widget.player.player;
    String name(String id, String? title, String? language) {
      if (id == 'auto') return 'Automatique';
      if (id == 'no') return 'Aucun';
      final parts = [title, language].whereType<String>().toList();
      return parts.isEmpty ? 'Piste $id' : parts.join(' · ');
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(title: Text('Audio')),
          for (final AudioTrack t in player.state.tracks.audio)
            ListTile(
              selected: t == player.state.track.audio,
              title: Text(name(t.id, t.title, t.language)),
              onTap: () {
                player.setAudioTrack(t);
                Navigator.of(context).pop();
              },
            ),
          const Divider(),
          const ListTile(title: Text('Sous-titres')),
          for (final SubtitleTrack t in player.state.tracks.subtitle)
            ListTile(
              selected: t == player.state.track.subtitle,
              title: Text(name(t.id, t.title, t.language)),
              onTap: () {
                player.setSubtitleTrack(t);
                Navigator.of(context).pop();
              },
            ),
        ]),
      ),
    );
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
            EqualizerButton(equalizer: player.equalizer),
            IconButton(
              tooltip: 'Audio et sous-titres',
              onPressed: _showTracks,
              icon: const Icon(Icons.subtitles_outlined),
            ),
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
          child: PadHandler(
            onCommand: _onPad,
            child: Focus(autofocus: true, child: PlayerView(player: player)),
          ),
        ),
      ),
    );
  }
}
