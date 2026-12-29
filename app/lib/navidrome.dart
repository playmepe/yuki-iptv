// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'models.dart';
import 'server.dart';
import 'xtream.dart';

enum MusicType { album, artist, playlist }

/// Album, artiste ou playlist.
class MusicEntry {
  const MusicEntry({
    required this.id,
    required this.type,
    required this.name,
    this.subtitle = '',
    this.cover = '',
  });

  final String id;
  final MusicType type;
  final String name;
  final String subtitle;
  final String cover;
}

/// Client de l'API Subsonic, que Navidrome implémente.
class NavidromeClient implements PlaybackReporter {
  NavidromeClient(this.account, this._client);

  final Source account;
  final http.Client _client;

  static const pageSize = 60;

  static Future<Source> login(
    http.Client client,
    String url,
    String username,
    String password,
  ) async {
    final base = await resolveServer(url, RegExp(r'/app(/.*)?$'), (base) async {
      final response = await client.get(Uri.parse('$base/rest/ping.view')
          .replace(queryParameters: {
        'v': '1.16.1',
        'c': 'YukiPlayer',
        'f': 'json',
      }));
      // Sans identifiants, le serveur répond par une erreur Subsonic.
      return (decodeJson(response) as Map).containsKey('subsonic-response');
    });
    final random = Random.secure();
    final salt =
        List.generate(20, (_) => random.nextInt(16).toRadixString(16)).join();
    final account = Source(
      id: 'navidrome',
      name: username,
      type: SourceType.navidrome,
      url: base,
      username: username,
      password: md5.convert(utf8.encode('$password$salt')).toString(),
      extra: salt,
    );
    await NavidromeClient(account, client)._get('ping');
    return account;
  }

  Uri _uri(String method, [Map<String, String> query = const {}]) =>
      Uri.parse('${account.url}/rest/$method.view').replace(queryParameters: {
        'u': account.username,
        't': account.password,
        's': account.extra,
        'v': '1.16.1',
        'c': 'YukiPlayer',
        'f': 'json',
        ...query,
      });

  Future<Map<String, dynamic>> _get(
    String method, [
    Map<String, String> query = const {},
  ]) async {
    final response = await _client
        .get(_uri(method, query))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw SourceException('Le serveur a répondu ${response.statusCode}');
    }
    final body = decodeJson(response);
    final data = body is Map ? body['subsonic-response'] : null;
    if (data is! Map<String, dynamic>) {
      throw const SourceException('Réponse du serveur illisible');
    }
    if (data['status'] != 'ok') {
      final error = data['error'];
      final code = error is Map ? error['code'] : null;
      throw SourceException(code == 40
          ? 'Utilisateur ou mot de passe refusé'
          : 'Navidrome a refusé la demande (code $code)');
    }
    return data;
  }

  String _cover(dynamic id) => text(id).isEmpty
      ? ''
      : _uri('getCoverArt', {'id': text(id), 'size': '400'}).toString();

  MusicEntry _album(Map<String, dynamic> a) => MusicEntry(
        id: text(a['id']),
        type: MusicType.album,
        name: text(a['name']),
        subtitle: text(a['artist']),
        cover: _cover(a['coverArt']),
      );

  MusicEntry _artist(Map<String, dynamic> a) => MusicEntry(
        id: text(a['id']),
        type: MusicType.artist,
        name: text(a['name']),
        subtitle: a['albumCount'] == null ? '' : '${a['albumCount']} album(s)',
        cover: _cover(a['coverArt']),
      );

  Channel _song(Map<String, dynamic> s) => Channel(
        title: text(s['title']),
        url: _uri('stream', {'id': text(s['id'])}).toString(),
        kind: MediaKind.music,
        logo: _cover(s['coverArt']),
        group: text(s['artist']),
        album: text(s['album']),
        mediaId: text(s['id']),
        duration: Duration(
          seconds: s['duration'] is num ? (s['duration'] as num).toInt() : 0,
        ),
        autoNext: true,
        reporter: this,
      );

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map<String, dynamic> ? value : const {};

  /// [order] : newest, alphabeticalByName ou starred.
  Future<List<MusicEntry>> albums(String order, int offset) async {
    final data = await _get('getAlbumList2', {
      'type': order,
      'size': '$pageSize',
      'offset': '$offset',
    });
    return maps(_map(data['albumList2'])['album']).map(_album).toList();
  }

  Future<List<MusicEntry>> artists() async {
    final data = await _get('getArtists');
    return [
      for (final index in maps(_map(data['artists'])['index']))
        ...maps(index['artist']).map(_artist),
    ];
  }

  Future<List<MusicEntry>> artistAlbums(String id) async {
    final data = await _get('getArtist', {'id': id});
    return maps(_map(data['artist'])['album']).map(_album).toList();
  }

  Future<List<MusicEntry>> playlists() async {
    final data = await _get('getPlaylists');
    return [
      for (final p in maps(_map(data['playlists'])['playlist']))
        MusicEntry(
          id: text(p['id']),
          type: MusicType.playlist,
          name: text(p['name']),
          subtitle: '${p['songCount'] ?? 0} titre(s)',
          cover: _cover(p['coverArt']),
        ),
    ];
  }

  Future<List<Channel>> songs(MusicEntry entry) async {
    if (entry.type == MusicType.playlist) {
      final data = await _get('getPlaylist', {'id': entry.id});
      return maps(_map(data['playlist'])['entry']).map(_song).toList();
    }
    final data = await _get('getAlbum', {'id': entry.id});
    return maps(_map(data['album'])['song']).map(_song).toList();
  }

  Future<(List<MusicEntry>, List<Channel>)> search(String query) async {
    final data = await _get('search3', {
      'query': query,
      'artistCount': '10',
      'albumCount': '20',
      'songCount': '50',
    });
    final result = _map(data['searchResult3']);
    return (
      [
        ...maps(result['artist']).map(_artist),
        ...maps(result['album']).map(_album),
      ],
      maps(result['song']).map(_song).toList(),
    );
  }

  @override
  Future<void> started(Channel channel, Duration position) =>
      _get('scrobble', {'id': channel.mediaId, 'submission': 'false'});

  @override
  Future<void> progress(Channel channel, Duration position, bool paused) async {
  }

  /// Compte l'écoute après la moitié du titre ou quatre minutes.
  @override
  Future<void> stopped(Channel channel, Duration position) async {
    final enough = position >= const Duration(minutes: 4) ||
        channel.duration > Duration.zero && position * 2 >= channel.duration;
    if (enough) {
      await _get('scrobble', {'id': channel.mediaId, 'submission': 'true'});
    }
  }
}
