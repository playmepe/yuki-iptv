// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'jellyfin.dart';
import 'media_widgets.dart';
import 'player_page.dart';
import 'player_service.dart';

IconData _icon(JellyfinItem item) => switch (item.type) {
      'Movie' => Icons.movie_outlined,
      'MusicAlbum' || 'Audio' => Icons.album_outlined,
      _ => item.isFolder ? Icons.folder_outlined : Icons.play_circle_outline,
    };

void _open(
  BuildContext context,
  JellyfinClient client,
  PlayerService player,
  JellyfinItem item,
  List<JellyfinItem> siblings,
) {
  if (!item.isPlayable) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          _FolderPage(client: client, player: player, folder: item),
    ));
    return;
  }
  final queue = [
    for (final s in siblings)
      if (s.isPlayable) client.toChannel(s),
  ];
  player.play(client.toChannel(item), queue);
  if (item.isAudio) return;
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    builder: (_) => PlayerPage(player: player),
  ));
}

class _ItemCard extends StatelessWidget {
  const _ItemCard(this.client, this.player, this.items, this.index);

  final JellyfinClient client;
  final PlayerService player;
  final List<JellyfinItem> items;
  final int index;

  @override
  Widget build(BuildContext context) {
    final item = items[index];
    return MediaCard(
      title: item.name,
      subtitle: item.subtitle,
      cover: client.image(item),
      icon: _icon(item),
      progress: item.progress,
      done: item.played,
      onTap: () => _open(context, client, player, item, items),
    );
  }
}

class JellyfinPage extends StatefulWidget {
  const JellyfinPage({
    super.key,
    required this.client,
    required this.player,
    required this.onLogout,
  });

  final JellyfinClient client;
  final PlayerService player;
  final VoidCallback onLogout;

  @override
  State<JellyfinPage> createState() => _JellyfinPageState();
}

class _JellyfinPageState extends State<JellyfinPage> {
  late Future<List<List<JellyfinItem>>> _home = _load();
  String _query = '';

  JellyfinClient get client => widget.client;

  Future<List<List<JellyfinItem>>> _load() => Future.wait([
        client.views(),
        client.resume(),
        client.nextUp(),
      ]);

  void _refresh() => setState(() {
        _home = _load();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jellyfin'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Column(children: [
        SearchField(onSubmit: (value) => setState(() => _query = value)),
        Expanded(
          child: _query.isEmpty
              ? _buildHome()
              : PagedGrid<JellyfinItem>(
                  key: ValueKey(_query),
                  load: (_) => client.search(_query),
                  itemBuilder: (_, items, index) =>
                      _ItemCard(client, widget.player, items, index),
                ),
        ),
      ]),
    );
  }

  Widget _buildHome() => FutureBuilder<List<List<JellyfinItem>>>(
        future: _home,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorRetry(
              message: describeError(snapshot.error!),
              onRetry: _refresh,
            );
          }
          final [views, resume, nextUp] = snapshot.data!;
          return ListView(children: [
            _row('Bibliothèques', views, 170),
            _row('Reprendre', resume, 260),
            _row('À suivre', nextUp, 260),
          ]);
        },
      );

  Widget _row(String title, List<JellyfinItem> items, double height) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      SizedBox(
        height: height,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          itemCount: items.length,
          itemBuilder: (_, index) => SizedBox(
            width: 170,
            child: _ItemCard(client, widget.player, items, index),
          ),
        ),
      ),
    ]);
  }
}

class _FolderPage extends StatelessWidget {
  const _FolderPage({
    required this.client,
    required this.player,
    required this.folder,
  });

  final JellyfinClient client;
  final PlayerService player;
  final JellyfinItem folder;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(folder.name)),
        body: PagedGrid<JellyfinItem>(
          pageSize: JellyfinClient.pageSize,
          load: (offset) => client.children(folder, offset),
          itemBuilder: (_, items, index) =>
              _ItemCard(client, player, items, index),
        ),
      );
}
