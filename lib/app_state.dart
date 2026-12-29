// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs RATEL
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'jellyfin.dart';
import 'models.dart';
import 'navidrome.dart';
import 'parsers.dart';
import 'xtream.dart';

Playlist _parseText(String text) {
  final playlist = parsePlaylist(text);
  return Playlist(groupSeries(playlist.channels), epgUrls: playlist.epgUrls);
}

Playlist _decodeCache(String text) =>
    Playlist.fromJson(jsonDecode(text) as Map<String, dynamic>);

String _encodeCache(Playlist playlist) => jsonEncode(playlist.toJson());

String decodeBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// Reprend sur ordinateur les réglages de l'époque « Yuki Player ».
Future<void> importOldSettings(Directory directory) async {
  try {
    if (await File('${directory.path}/settings.json').exists()) return;
    for (final name in const ['yuki_player', 'fr.soafone.yuki_player']) {
      final old = Directory('${directory.parent.path}/$name');
      if (!await File('${old.path}/settings.json').exists()) continue;
      await directory.create(recursive: true);
      await for (final entry in old.list()) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        final file = entry.path.split(RegExp(r'[/\\]')).last;
        await entry.copy('${directory.path}/$file');
      }
      return;
    }
  } catch (_) {
    // L'appli démarre alors sans réglages.
  }
}

class AppState extends ChangeNotifier {
  AppState(this.directory, {http.Client? client})
      : _client = client ?? http.Client();

  final Directory directory;
  final http.Client _client;

  List<Source> sources = [];
  Set<String> favorites = {};

  /// Volume retenu sur ordinateur, de 0 à 100.
  double volume = 100;

  /// Réglages de l'égaliseur.
  Map<String, dynamic>? equalizer;
  Source? active;
  Playlist? playlist;
  bool loading = false;
  String? error;
  JellyfinClient? jellyfin;
  NavidromeClient? navidrome;
  int _request = 0;

  File get _settings => File('${directory.path}/settings.json');
  File _cache(Source s) => File('${directory.path}/playlist_${s.id}.json');

  Future<void> init() async {
    await directory.create(recursive: true);
    try {
      if (await _settings.exists()) {
        final data = jsonDecode(await _settings.readAsString())
            as Map<String, dynamic>;
        sources = [
          for (final s in data['sources'] as List)
            Source.fromJson(s as Map<String, dynamic>),
        ];
        favorites = (data['favorites'] as List).cast<String>().toSet();
        volume = (data['volume'] as num? ?? 100).toDouble();
        equalizer = data['equalizer'] as Map<String, dynamic>?;
        for (final s in sources) {
          if (s.id == data['active']) active = s;
        }
        for (final s in data['accounts'] as List? ?? const []) {
          _attach(Source.fromJson(s as Map<String, dynamic>));
        }
      }
    } catch (_) {
      error = 'Réglages illisibles : ajoutez à nouveau votre source.';
    }
    notifyListeners();
  }

  /// Charge la dernière source IPTV à la première ouverture de cet onglet.
  Future<void> openIptv() async {
    if (playlist != null || loading) return;
    final source = active ?? (sources.isEmpty ? null : sources.first);
    if (source != null) await select(source);
  }

  void _attach(Source account) {
    if (account.type == SourceType.jellyfin) {
      jellyfin = JellyfinClient(account, _client);
    } else {
      navidrome = NavidromeClient(account, _client);
    }
  }

  /// Connecte Jellyfin ou Navidrome. Seul un jeton est conservé.
  Future<void> login(
    SourceType type,
    String url,
    String username,
    String password,
  ) async {
    _attach(type == SourceType.jellyfin
        ? await JellyfinClient.login(_client, url, username, password)
        : await NavidromeClient.login(_client, url, username, password));
    notifyListeners();
    await _save();
  }

  Future<void> logout(SourceType type) async {
    if (type == SourceType.jellyfin) {
      final client = jellyfin;
      jellyfin = null;
      unawaited(client?.logout());
    } else {
      navidrome = null;
    }
    notifyListeners();
    await _save();
  }

  Future<void> _pending = Future.value();
  Timer? _saveTimer;

  /// Une écriture à la fois : elles partagent le même fichier temporaire.
  Future<void> _save() {
    final next = _pending.then((_) => _write());
    _pending = next.catchError((Object _) {});
    return next;
  }

  /// Enregistre le volume une fois le curseur immobile.
  void saveVolume(double value) {
    if (value == volume) return;
    volume = value;
    _saveSoon();
  }

  void saveEqualizer(Map<String, dynamic> value) {
    equalizer = value;
    _saveSoon();
  }

  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _write() async {
    final temporary = File('${_settings.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'sources': [for (final s in sources) s.toJson()],
        'favorites': favorites.toList(),
        'volume': volume,
        'equalizer': equalizer,
        'active': active?.id,
        'accounts': [
          if (jellyfin != null) jellyfin!.account.toJson(),
          if (navidrome != null) navidrome!.account.toJson(),
        ],
      }),
      flush: true,
    );
    await temporary.rename(_settings.path);
  }

  /// Ouvre une source depuis le cache, ou la télécharge la première fois.
  Future<void> select(Source source) async {
    final request = ++_request;
    active = source;
    playlist = null;
    error = null;
    loading = true;
    notifyListeners();
    await _save();
    try {
      if (await _cache(source).exists()) {
        final cached =
            await compute(_decodeCache, await _cache(source).readAsString());
        if (request != _request) return;
        playlist = cached;
        loading = false;
        notifyListeners();
        return;
      }
    } catch (_) {
      // Cache illisible : on recharge la source.
    }
    if (request == _request) await refresh();
  }

  Future<void> refresh() async {
    final source = active;
    if (source == null) return;
    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final loaded = await _load(source);
      await _cache(source).writeAsString(await compute(_encodeCache, loaded));
      if (request == _request) playlist = loaded;
    } catch (e) {
      if (request == _request) error = describeError(e);
    }
    if (request == _request) {
      loading = false;
      notifyListeners();
    }
  }

  Future<Playlist> _load(Source source) async {
    switch (source.type) {
      case SourceType.xtream:
        return XtreamClient(source, _client).load();
      case SourceType.file:
        throw const SourceException(
            'Pour mettre à jour un fichier, ajoutez-le à nouveau.');
      case SourceType.jellyfin:
      case SourceType.navidrome:
        throw const SourceException('Source IPTV invalide');
      case SourceType.url:
        final uri = Uri.tryParse(source.url.trim());
        if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) {
          throw const SourceException('Adresse de playlist invalide');
        }
        final response = await _client.get(uri, headers: {
          'User-Agent': defaultUserAgent,
        }).timeout(const Duration(seconds: 90));
        if (response.statusCode != 200) {
          throw SourceException('Le serveur a répondu ${response.statusCode}');
        }
        return compute(_parseText, decodeBytes(response.bodyBytes));
    }
  }

  Future<void> addSource(Source source, {List<int>? fileBytes}) async {
    if (fileBytes != null) {
      final parsed = await compute(_parseText, decodeBytes(fileBytes));
      await _cache(source).writeAsString(await compute(_encodeCache, parsed));
    }
    sources = [...sources, source];
    await select(source);
  }

  Future<void> removeSource(Source source) async {
    sources = [
      for (final s in sources)
        if (s.id != source.id) s,
    ];
    if (await _cache(source).exists()) await _cache(source).delete();
    if (active?.id == source.id) {
      _request++;
      active = null;
      playlist = null;
      loading = false;
      error = null;
      if (sources.isNotEmpty) return select(sources.first);
    }
    await _save();
    notifyListeners();
  }

  String _favoriteKey(Channel c) => '${active?.id}|${c.key}';

  bool isFavorite(Channel channel) => favorites.contains(_favoriteKey(channel));

  Future<void> toggleFavorite(Channel channel) async {
    final key = _favoriteKey(channel);
    if (!favorites.remove(key)) favorites.add(key);
    notifyListeners();
    await _save();
  }

  Future<List<Channel>> episodes(Channel series) async {
    if (series.seriesId.isEmpty) return series.episodes;
    return XtreamClient(active!, _client).episodes(series);
  }
}

/// Les erreurs réseau peuvent contenir l'adresse complète, donc le mot de passe.
String describeError(Object error) => switch (error) {
      SourceException(:final message) => message,
      FormatException(:final message) => message,
      TimeoutException() => 'Le serveur ne répond pas.',
      _ => 'Connexion impossible. Vérifiez l’adresse et le réseau.',
    };
