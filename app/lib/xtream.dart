// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Erreur affichable telle quelle : ne contient ni adresse ni identifiant.
class SourceException implements Exception {
  const SourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

const defaultUserAgent = 'Mozilla/5.0 YukiPlayer/0.1';

class XtreamClient {
  XtreamClient(this.source, this.client) : _base = _normalize(source.url);

  final Source source;
  final http.Client client;
  final String _base;

  static String _normalize(String url) {
    var base = url.trim();
    if (!base.contains('://')) base = 'http://$base';
    final uri = Uri.tryParse(base);
    if (uri == null || uri.host.isEmpty) {
      throw const SourceException('Adresse du serveur invalide');
    }
    final path = uri.path
        .replaceFirst(RegExp(r'/(player_api|get)\.php$'), '')
        .replaceFirst(RegExp(r'/+$'), '');
    return '${uri.origin}$path';
  }

  Future<dynamic> _get([Map<String, String> parameters = const {}]) async {
    final uri = Uri.parse('$_base/player_api.php').replace(queryParameters: {
      'username': source.username,
      'password': source.password,
      ...parameters,
    });
    final response = await client.get(uri, headers: {
      'User-Agent': defaultUserAgent,
    }).timeout(const Duration(seconds: 90));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SourceException('Identifiants Xtream refusés');
    }
    if (response.statusCode != 200) {
      throw SourceException('Le serveur a répondu ${response.statusCode}');
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
    } on FormatException {
      throw const SourceException('Réponse Xtream illisible');
    }
  }

  String _stream(String type, Object? id, String extension) =>
      '$_base/$type/${Uri.encodeComponent(source.username)}'
      '/${Uri.encodeComponent(source.password)}/$id.$extension';

  Future<Playlist> load() async {
    final account = await _get();
    final info = account is Map ? account['user_info'] : null;
    if (info is! Map || '${info['auth']}' != '1') {
      throw const SourceException('Identifiants Xtream refusés');
    }

    Future<Map<String, String>> categories(String action) async => {
          for (final c in _maps(await _get({'action': action})))
            '${c['category_id']}': _text(c['category_name']),
        };

    final channels = <Channel>[];

    final liveGroups = await categories('get_live_categories');
    for (final s in _maps(await _get({'action': 'get_live_streams'}))) {
      channels.add(Channel(
        title: _text(s['name']),
        url: _stream('live', s['stream_id'], 'ts'),
        logo: _text(s['stream_icon']),
        group: liveGroups['${s['category_id']}'] ?? '',
        tvgId: _text(s['epg_channel_id']),
        catchupDays: '${s['tv_archive_duration'] ?? 0}',
      ));
    }

    // Certains abonnements n'ont que le direct : ce n'est pas une erreur.
    try {
      final groups = await categories('get_vod_categories');
      for (final s in _maps(await _get({'action': 'get_vod_streams'}))) {
        final extension = _text(s['container_extension']);
        channels.add(Channel(
          title: _text(s['name']),
          url: _stream(
              'movie', s['stream_id'], extension.isEmpty ? 'mp4' : extension),
          kind: MediaKind.movie,
          logo: _text(s['stream_icon']),
          group: groups['${s['category_id']}'] ?? '',
        ));
      }
    } on SourceException {
      // Pas de films.
    }
    try {
      final groups = await categories('get_series_categories');
      for (final s in _maps(await _get({'action': 'get_series'}))) {
        channels.add(Channel(
          title: _text(s['name']),
          url: 'xtream-series:${s['series_id']}',
          kind: MediaKind.series,
          logo: _text(s['cover']),
          group: groups['${s['category_id']}'] ?? '',
          seriesId: '${s['series_id']}',
        ));
      }
    } on SourceException {
      // Pas de séries.
    }
    if (channels.isEmpty) {
      throw const SourceException('Ce compte ne contient aucune chaîne');
    }
    return Playlist(channels, epgUrls: [
      Uri.parse('$_base/xmltv.php').replace(queryParameters: {
        'username': source.username,
        'password': source.password,
      }).toString(),
    ]);
  }

  Future<List<Channel>> episodes(Channel series) async {
    final data = await _get({
      'action': 'get_series_info',
      'series_id': series.seriesId,
    });
    final raw = data is Map ? data['episodes'] : null;
    final seasons = raw is Map
        ? raw.values
        : raw is List
            ? raw
            : const <dynamic>[];
    return [
      for (final season in seasons)
        for (final e in _maps(season))
          Channel(
            title: 'S${'${e['season'] ?? '?'}'.padLeft(2, '0')}'
                'E${'${e['episode_num'] ?? '?'}'.padLeft(2, '0')} '
                '${_text(e['title'])}',
            url: _stream(
              'series',
              e['id'],
              _text(e['container_extension']).isEmpty
                  ? 'mp4'
                  : _text(e['container_extension']),
            ),
            kind: MediaKind.movie,
            logo: series.logo,
            group: series.title,
          ),
    ];
  }

  static Iterable<Map<dynamic, dynamic>> _maps(dynamic value) =>
      value is List ? value.whereType<Map<dynamic, dynamic>>() : const [];

  static String _text(dynamic value) => value == null ? '' : '$value'.trim();
}
