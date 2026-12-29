// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'player_service.dart';

/// Réglage du son, affiché sur ordinateur.
class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.player, this.width = 140});

  final PlayerService player;
  final double width;

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
        stream: player.player.stream.volume,
        initialData: player.player.state.volume,
        builder: (context, snapshot) {
          final volume = (snapshot.data ?? 100).clamp(0.0, 100.0);
          return Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: volume == 0 ? 'Rétablir le son' : 'Couper le son',
              onPressed: player.toggleMute,
              icon: Icon(volume == 0
                  ? Icons.volume_off
                  : volume < 50
                      ? Icons.volume_down
                      : Icons.volume_up),
            ),
            SizedBox(
              width: width,
              child: Slider(
                max: 100,
                value: volume,
                label: '${volume.round()} %',
                divisions: 20,
                onChanged: player.setVolume,
              ),
            ),
          ]);
        },
      );
}
