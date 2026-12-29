// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'server.dart';
import 'xtream.dart';

class JellyfinItem {
  JellyfinItem(this.json);

  final Map<String, dynamic> json;

  String get id => text(json['Id']);
  String get type => text(json['Type']);
  String get collection => text(json['CollectionType']);
  bool get isFolder => json['IsFolder'] == true;
  bool get isAudio => json['MediaType'] == 'Audio';
  bool get isEpisode => type == 'Episode';
  bool get isPlayable =>
      !isFolder && const ['Video', 'Audio'].contains(json['MediaType']);

  Map<String, dynamic> get _userData =>
      json['UserData'] as Map<String, dynamic>? ?? const {};
  bool get played => _userData['Played'] == true;
  Duration get position => _ticks(_userData['PlaybackPositionTicks']);
  Duration get duration => _ticks(json['RunTimeTicks']);

  /// Part déjà vue, de 0 à 1.
  double get progress => duration == Duration.zero
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);

  String get name {
    final name = text(json['Name']);
    final season = json['ParentIndexNumber'];
    final episode = json['IndexNumber'];
    if (!isEpisode || season == null || episode == null) return name;
    return 'S${'$season'.padLeft(2, '0')}E${'$episode'.padLeft(2, '0')} $name';
  }

  String get subtitle {
    if (isEpisode) return text(json['SeriesName']);
    final artist = text(json['AlbumArtist']);
    if (artist.isNotEmpty) return artist;
    return text(json['ProductionYear']);
  }

  static Duration _ticks(dynamic value) =>
      Duration(microseconds: value is num ? value ~/ 10 : 0);
}

class JellyfinClient implements PlaybackReporter {
  JellyfinClient(this.account, this._client);

  final Source account;
  final http.Client _client;

  static const pageSize = 60;

  String get _userId => account.extra.split('|').first;

  /// Jellyfin 12 n'accepte plus que l'en-tête Authorization.
  static Map<String, String> _headers(String deviceId, [String token = '']) => {
        'Authorization': 'MediaBrowser Client="Yuki Player", '
            'Device="Yuki Player", DeviceId="$deviceId", Version="0.3.0"'
            '${token.isEmpty ? '' : ', Token="$token"'}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  static Future<Source> login(
    http.Client client,
    String url,
    String username,
    String password,
  ) async {
    final base = await resolveServer(url, RegExp(r'/web(/.*)?$'), (base) async {
      final response =
          await client.get(Uri.parse('$base/System/Info/Public'));
      return response.statusCode == 200 &&
          (decodeJson(response) as Map).containsKey('Version');
    });
    final random = Random.secure();
    final deviceId =
        List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
    final response = await client
        .post(
          Uri.parse('$base/Users/AuthenticateByName'),
          headers: _headers(deviceId),
          body: jsonEncode({'Username': username, 'Pw': password}),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 401) {
      throw const SourceException('Utilisateur ou mot de passe refusé');
    }
    if (response.statusCode != 200) {
      throw SourceException('Le serveur a répondu ${response.statusCode}');
    }
    final data = decodeJson(response) as Map<String, dynamic>;
    final user = data['User'] as Map<String, dynamic>;
    return Source(
      id: 'jellyfin',
      name: text(user['Name']),
      type: SourceType.jellyfin,
      url: base,
      username: username,
      password: text(data['AccessToken']),
      extra: '${user['Id']}|$deviceId',
    );
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Object? body,
  }) async {
    final request = http.Request(
      method,
      Uri.parse('${account.url}$path')
          .replace(queryParameters: query.isEmpty ? null : query),
    )..headers.addAll(_headers(
        account.extra.split('|').last,
        account.password,
      ));
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 30)),
    );
    if (response.statusCode == 401) {
      throw const SourceException(
          'Session expirée : déconnectez-vous puis reconnectez-vous.');
    }
    if (response.statusCode >= 400) {
      throw SourceException('Le serveur a répondu ${response.statusCode}');
    }
    return response;
  }

  Future<List<JellyfinItem>> _items(
    String path,
    Map<String, String> query,
  ) async {
    final data = decodeJson(await _send('GET', path, query: {
      'userId': _userId,
      ...query,
    }));
    return [
      for (final item in maps((data as Map)['Items']))
        // Épisodes annoncés mais absents du serveur.
        if (item['LocationType'] != 'Virtual' || item['IsFolder'] == true)
          JellyfinItem(item),
    ];
  }

  Future<List<JellyfinItem>> views() => _items('/UserViews', const {});

  Future<List<JellyfinItem>> resume() => _items('/UserItems/Resume', const {
        'mediaTypes': 'Video',
        'limit': '20',
      });

  Future<List<JellyfinItem>> nextUp() =>
      _items('/Shows/NextUp', const {'limit': '20'});

  Future<List<JellyfinItem>> children(JellyfinItem parent, int offset) {
    final type = switch (parent.collection) {
      'movies' => 'Movie',
      'tvshows' => 'Series',
      'music' => 'MusicAlbum',
      _ => null,
    };
    final ordered =
        const ['Series', 'Season', 'MusicAlbum'].contains(parent.type);
    return _items('/Items', {
      'parentId': parent.id,
      if (type != null) ...{'recursive': 'true', 'includeItemTypes': type},
      'sortBy': ordered ? 'ParentIndexNumber,IndexNumber,SortName' : 'SortName',
      'startIndex': '$offset',
      'limit': '$pageSize',
    });
  }

  Future<List<JellyfinItem>> search(String query) => _items('/Items', {
        'searchTerm': query,
        'recursive': 'true',
        'includeItemTypes': 'Movie,Series,Episode,MusicAlbum,Audio',
        'limit': '$pageSize',
      });

  String image(JellyfinItem item) {
    final tags = item.json['ImageTags'];
    var id = item.id;
    if (tags is! Map || tags['Primary'] == null) {
      // Un épisode ou une piste sans image utilise celle de son parent.
      id = text(item.json['SeriesId']);
      if (id.isEmpty) id = text(item.json['AlbumId']);
      if (id.isEmpty) return '';
    }
    return '${account.url}/Items/$id/Images/Primary?maxWidth=400&quality=85';
  }

  Channel toChannel(JellyfinItem item) => Channel(
        title: item.name,
        url: Uri.parse('${account.url}/'
                '${item.isAudio ? 'Audio' : 'Videos'}/${item.id}/stream')
            .replace(queryParameters: {
          'static': 'true',
          'mediaSourceId': item.id,
          'ApiKey': account.password,
        }).toString(),
        kind: item.isAudio ? MediaKind.music : MediaKind.movie,
        logo: image(item),
        group: item.subtitle,
        album: text(item.json['Album']),
        mediaId: item.id,
        start: item.position,
        duration: item.duration,
        autoNext: item.isAudio || item.isEpisode,
        reporter: this,
      );

  Future<void> _playing(
    String path,
    Channel channel,
    Duration position, {
    bool paused = false,
  }) =>
      _send('POST', '/Sessions/Playing$path', body: {
        'ItemId': channel.mediaId,
        'MediaSourceId': channel.mediaId,
        'PositionTicks': position.inMicroseconds * 10,
        'IsPaused': paused,
        'CanSeek': true,
        'PlayMethod': 'DirectPlay',
      });

  @override
  Future<void> started(Channel channel, Duration position) =>
      _playing('', channel, position);

  @override
  Future<void> progress(Channel channel, Duration position, bool paused) =>
      _playing('/Progress', channel, position, paused: paused);

  @override
  Future<void> stopped(Channel channel, Duration position) =>
      _playing('/Stopped', channel, position);

  Future<void> logout() async {
    try {
      await _send('POST', '/Sessions/Logout');
    } catch (_) {
      // Le jeton local est déjà oublié.
    }
  }
}
