// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'models.dart';
import 'player_page.dart';
import 'player_service.dart';

class SeriesPage extends StatefulWidget {
  const SeriesPage({
    super.key,
    required this.state,
    required this.player,
    required this.series,
  });

  final AppState state;
  final PlayerService player;
  final Channel series;

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  late final Future<List<Channel>> _episodes =
      widget.state.episodes(widget.series);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.series.title)),
      body: SafeArea(
        child: FutureBuilder<List<Channel>>(
          future: _episodes,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text(describeError(snapshot.error!)));
            }
            final episodes = snapshot.data;
            if (episodes == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (episodes.isEmpty) {
              return const Center(child: Text('Aucun épisode'));
            }
            return ListView.builder(
              itemCount: episodes.length,
              itemBuilder: (context, index) => ListTile(
                autofocus: index == 0,
                leading: const Icon(Icons.play_arrow),
                title: Text(episodes[index].title),
                onTap: () {
                  widget.player.play(episodes[index], episodes);
                  Navigator.of(context, rootNavigator: true)
                      .push(MaterialPageRoute<void>(
                    builder: (_) => PlayerPage(player: widget.player),
                  ));
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
