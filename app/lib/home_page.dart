// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'gamepad.dart';
import 'models.dart';
import 'player_page.dart';
import 'player_service.dart';
import 'series_page.dart';
import 'sources_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state, required this.player});

  final AppState state;
  final PlayerService player;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// null : favoris.
  MediaKind? _kind = MediaKind.live;
  String? _group;
  String _query = '';

  AppState get state => widget.state;
  PlayerService get player => widget.player;

  List<Channel> get _inSection => [
        for (final c in state.playlist?.channels ?? const <Channel>[])
          if (_kind == null ? state.isFavorite(c) : c.kind == _kind) c,
      ];

  void _openSources() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SourcesPage(state: state),
    ));
  }

  void _openPlayer() {
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      builder: (_) => PlayerPage(player: player),
    ));
  }

  void _activate(Channel channel, List<Channel> visible, bool wide) {
    if (channel.isSeries) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            SeriesPage(state: state, player: player, series: channel),
      ));
      return;
    }
    final alreadyPlaying = player.current?.key == channel.key;
    if (!alreadyPlaying || player.error != null) player.play(channel, visible);
    // Sur grand écran, un second appui agrandit la vidéo.
    if (!wide || alreadyPlaying) _openPlayer();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([state, player]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;
          return Scaffold(
            appBar: AppBar(
              title: Text(state.active?.name ?? 'Xtream et playlists'),
              actions: [
                IconButton(
                  tooltip: 'Actualiser',
                  onPressed: state.active == null || state.loading
                      ? null
                      : state.refresh,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Sources',
                  onPressed: _openSources,
                  icon: const Icon(Icons.playlist_add),
                ),
              ],
            ),
            body: SafeArea(
              child: wide
                  ? Row(children: [
                      SizedBox(width: 380, child: _browser(true)),
                      Expanded(
                        child: PlayerView(
                          player: player,
                          onExpand: _openPlayer,
                        ),
                      ),
                    ])
                  : _browser(false),
            ),
          );
        },
      ),
    );
  }

  Widget _browser(bool wide) {
    if (state.sources.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Connectez un compte Xtream ou une playlist M3U.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              autofocus: true,
              onPressed: () => showAddSource(context, state),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter une source'),
            ),
          ],
        ),
      );
    }

    final section = _inSection;
    final groups = {
      for (final c in section)
        if (c.group.isNotEmpty) c.group,
    }.toList();
    final group = groups.contains(_group) ? _group : null;
    final query = _query.toLowerCase();
    final visible = [
      for (final c in section)
        if ((group == null || c.group == group) &&
            (query.isEmpty || c.title.toLowerCase().contains(query)))
          c,
    ];

    return Column(children: [
      if (state.loading) const LinearProgressIndicator(),
      if (state.error != null)
        ListTile(
          leading: const Icon(Icons.error_outline),
          title: Text(state.error!),
        ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          for (final (kind, label) in const [
            (MediaKind.live, 'Direct'),
            (MediaKind.movie, 'Films'),
            (MediaKind.series, 'Séries'),
            (null, 'Favoris'),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: _kind == kind,
                onSelected: (_) => setState(() {
                  _kind = kind;
                  _group = null;
                }),
              ),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher',
            isDense: true,
          ),
          onChanged: (value) => setState(() => _query = value.trim()),
        ),
      ),
      if (groups.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButton<String?>(
            isExpanded: true,
            value: group,
            items: [
              const DropdownMenuItem<String?>(
                child: Text('Tous les groupes'),
              ),
              for (final g in groups)
                DropdownMenuItem<String?>(
                  value: g,
                  child: Text(g, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _group = value),
          ),
        ),
      Expanded(
        child: visible.isEmpty
            ? Center(
                child: Text(
                  state.loading ? 'Chargement…' : 'Aucun résultat',
                ),
              )
            : ListView.builder(
                itemCount: visible.length,
                itemExtent: 60,
                itemBuilder: (context, index) {
                  final channel = visible[index];
                  return PadHandler(
                    onCommand: (command) {
                      if (command != PadCommand.favorite) return false;
                      state.toggleFavorite(channel);
                      return true;
                    },
                    child: ListTile(
                    selected: player.current?.key == channel.key,
                    leading: ChannelLogo(channel: channel),
                    title: Text(
                      channel.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: channel.group.isEmpty
                        ? null
                        : Text(
                            channel.group,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    trailing: IconButton(
                      tooltip: 'Favori',
                      onPressed: () => state.toggleFavorite(channel),
                      icon: Icon(
                        state.isFavorite(channel)
                            ? Icons.star
                            : Icons.star_border,
                      ),
                    ),
                    onTap: () => _activate(channel, visible, wide),
                    onLongPress: () => state.toggleFavorite(channel),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

class ChannelLogo extends StatelessWidget {
  const ChannelLogo({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(switch (channel.kind) {
      MediaKind.live => Icons.live_tv,
      MediaKind.movie => Icons.movie_outlined,
      MediaKind.series => Icons.video_library_outlined,
      MediaKind.music => Icons.music_note,
    });
    return SizedBox(
      width: 44,
      height: 40,
      child: channel.logo.startsWith('http')
          ? Image.network(
              channel.logo,
              fit: BoxFit.contain,
              cacheWidth: 132,
              errorBuilder: (_, __, ___) => fallback,
            )
          : fallback,
    );
  }
}
