// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'media_widgets.dart';
import 'models.dart';
import 'navidrome.dart';
import 'player_service.dart';

enum _Section {
  recent('Récents'),
  all('Albums'),
  favorites('Favoris'),
  artists('Artistes'),
  playlists('Playlists');

  const _Section(this.label);
  final String label;
}

void _openEntry(
  BuildContext context,
  NavidromeClient client,
  PlayerService player,
  MusicEntry entry,
) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => entry.type == MusicType.artist
        ? Scaffold(
            appBar: AppBar(title: Text(entry.name)),
            body: _EntryGrid(
              client: client,
              player: player,
              load: (_) => client.artistAlbums(entry.id),
            ),
          )
        : _SongsPage(client: client, player: player, entry: entry),
  ));
}

class _EntryGrid extends StatelessWidget {
  const _EntryGrid({
    super.key,
    required this.client,
    required this.player,
    required this.load,
    this.pageSize,
  });

  final NavidromeClient client;
  final PlayerService player;
  final Future<List<MusicEntry>> Function(int offset) load;
  final int? pageSize;

  @override
  Widget build(BuildContext context) => PagedGrid<MusicEntry>(
        load: load,
        pageSize: pageSize,
        aspectRatio: 0.76,
        itemBuilder: (context, items, index) {
          final entry = items[index];
          return MediaCard(
            title: entry.name,
            subtitle: entry.subtitle,
            cover: entry.cover,
            icon: switch (entry.type) {
              MusicType.album => Icons.album_outlined,
              MusicType.artist => Icons.person_outline,
              MusicType.playlist => Icons.queue_music,
            },
            onTap: () => _openEntry(context, client, player, entry),
          );
        },
      );
}

class NavidromePage extends StatefulWidget {
  const NavidromePage({
    super.key,
    required this.client,
    required this.player,
    required this.onLogout,
  });

  final NavidromeClient client;
  final PlayerService player;
  final VoidCallback onLogout;

  @override
  State<NavidromePage> createState() => _NavidromePageState();
}

class _NavidromePageState extends State<NavidromePage> {
  _Section _section = _Section.recent;
  String _query = '';
  int _version = 0;

  NavidromeClient get client => widget.client;

  @override
  Widget build(BuildContext context) {
    final paged = _section.index <= _Section.favorites.index;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Navidrome'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () => setState(() => _version++),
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
        if (_query.isEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              for (final section in _Section.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(section.label),
                    selected: section == _section,
                    onSelected: (_) => setState(() => _section = section),
                  ),
                ),
            ]),
          ),
        Expanded(
          child: _query.isEmpty
              ? _EntryGrid(
                  key: ValueKey((_section, _version)),
                  client: client,
                  player: widget.player,
                  pageSize: paged ? NavidromeClient.pageSize : null,
                  load: (offset) => switch (_section) {
                    _Section.recent => client.albums('newest', offset),
                    _Section.all => client.albums('alphabeticalByName', offset),
                    _Section.favorites => client.albums('starred', offset),
                    _Section.artists => client.artists(),
                    _Section.playlists => client.playlists(),
                  },
                )
              : _SearchResults(
                  key: ValueKey((_query, _version)),
                  client: client,
                  player: widget.player,
                  query: _query,
                ),
        ),
      ]),
    );
  }
}

class _SearchResults extends StatefulWidget {
  const _SearchResults({
    super.key,
    required this.client,
    required this.player,
    required this.query,
  });

  final NavidromeClient client;
  final PlayerService player;
  final String query;

  @override
  State<_SearchResults> createState() => _SearchResultsState();
}

class _SearchResultsState extends State<_SearchResults> {
  late final _results = widget.client.search(widget.query);

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(List<MusicEntry>, List<Channel>)>(
        future: _results,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(describeError(snapshot.error!)));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (entries, songs) = snapshot.data!;
          if (entries.isEmpty && songs.isEmpty) {
            return const Center(child: Text('Aucun résultat'));
          }
          return ListView(children: [
            for (final entry in entries)
              ListTile(
                leading: Icon(entry.type == MusicType.artist
                    ? Icons.person_outline
                    : Icons.album_outlined),
                title: Text(entry.name),
                subtitle: Text(entry.subtitle),
                onTap: () =>
                    _openEntry(context, widget.client, widget.player, entry),
              ),
            for (final song in songs)
              SongTile(song: song, queue: songs, player: widget.player),
          ]);
        },
      );
}

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.queue,
    required this.player,
  });

  final Channel song;
  final List<Channel> queue;
  final PlayerService player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (_, __) {
          final selected = player.current?.mediaId == song.mediaId;
          return ListTile(
            selected: selected,
            leading: Icon(selected ? Icons.graphic_eq : Icons.music_note),
            title: Text(song.title),
            subtitle: Text(song.group),
            trailing: Text(formatDuration(song.duration)),
            onTap: () => player.play(song, queue),
          );
        },
      );
}

String formatDuration(Duration d) {
  final seconds = '${d.inSeconds % 60}'.padLeft(2, '0');
  if (d.inHours == 0) return '${d.inMinutes}:$seconds';
  return '${d.inHours}:${'${d.inMinutes % 60}'.padLeft(2, '0')}:$seconds';
}

class _SongsPage extends StatefulWidget {
  const _SongsPage({
    required this.client,
    required this.player,
    required this.entry,
  });

  final NavidromeClient client;
  final PlayerService player;
  final MusicEntry entry;

  @override
  State<_SongsPage> createState() => _SongsPageState();
}

class _SongsPageState extends State<_SongsPage> {
  late final Future<List<Channel>> _songs = widget.client.songs(widget.entry);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.entry.name)),
        body: FutureBuilder<List<Channel>>(
          future: _songs,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text(describeError(snapshot.error!)));
            }
            final songs = snapshot.data;
            if (songs == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (songs.isEmpty) return const Center(child: Text('Aucun titre'));
            return ListView(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(spacing: 12, runSpacing: 8, children: [
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: () => widget.player.play(songs.first, songs),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Tout lire'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      final shuffled = [...songs]..shuffle();
                      widget.player.play(shuffled.first, shuffled);
                    },
                    icon: const Icon(Icons.shuffle),
                    label: const Text('Aléatoire'),
                  ),
                ]),
              ),
              for (final song in songs)
                SongTile(song: song, queue: songs, player: widget.player),
            ]);
          },
        ),
      );
}
