// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

enum MediaKind { live, movie, series, music }

/// Informe un serveur de l'avancement de la lecture.
abstract interface class PlaybackReporter {
  Future<void> started(Channel channel, Duration position);
  Future<void> progress(Channel channel, Duration position, bool paused);
  Future<void> stopped(Channel channel, Duration position);
}

class Channel {
  Channel({
    required this.title,
    required this.url,
    this.kind = MediaKind.live,
    this.tvgName = '',
    this.tvgId = '',
    this.logo = '',
    this.group = '',
    this.tvgUrl = '',
    this.catchup = 'default',
    this.catchupSource = '',
    this.catchupDays = '1',
    this.userAgent = '',
    this.referer = '',
    this.seriesId = '',
    this.episodes = const [],
    this.mediaId = '',
    this.album = '',
    this.start = Duration.zero,
    this.duration = Duration.zero,
    this.autoNext = false,
    this.reporter,
  });

  final String title;
  final String url;
  final MediaKind kind;
  final String tvgName;
  final String tvgId;
  final String logo;

  /// Vide si la chaîne n'a pas de groupe.
  final String group;
  final String tvgUrl;
  final String catchup;
  final String catchupSource;
  final String catchupDays;
  final String userAgent;
  final String referer;

  /// Identifiant Xtream d'une série, dont les épisodes sont chargés à la demande.
  final String seriesId;

  /// Épisodes d'une série trouvée dans une playlist M3U.
  final List<Channel> episodes;

  // Les champs suivants viennent de Jellyfin ou Navidrome et ne sont pas mis
  // en cache.
  final String mediaId;
  final String album;
  final Duration start;
  final Duration duration;

  /// Passe à l'élément suivant à la fin de la lecture.
  final bool autoNext;
  final PlaybackReporter? reporter;

  bool get isMusic => kind == MediaKind.music;

  bool get isSeries => kind == MediaKind.series;

  String get key => '${kind.name}|$url|$title';

  Map<String, String> get headers => {
        if (userAgent.isNotEmpty) 'User-Agent': userAgent,
        if (referer.isNotEmpty) 'Referer': referer,
      };

  Map<String, dynamic> toJson() => {
        'title': title,
        'url': url,
        'kind': kind.name,
        'tvgName': tvgName,
        'tvgId': tvgId,
        'logo': logo,
        'group': group,
        'tvgUrl': tvgUrl,
        'catchup': catchup,
        'catchupSource': catchupSource,
        'catchupDays': catchupDays,
        'userAgent': userAgent,
        'referer': referer,
        'seriesId': seriesId,
        if (episodes.isNotEmpty)
          'episodes': [for (final e in episodes) e.toJson()],
      };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
        title: j['title'] as String,
        url: j['url'] as String,
        kind: MediaKind.values.byName(j['kind'] as String),
        tvgName: j['tvgName'] as String,
        tvgId: j['tvgId'] as String,
        logo: j['logo'] as String,
        group: j['group'] as String,
        tvgUrl: j['tvgUrl'] as String,
        catchup: j['catchup'] as String,
        catchupSource: j['catchupSource'] as String,
        catchupDays: j['catchupDays'] as String,
        userAgent: j['userAgent'] as String,
        referer: j['referer'] as String,
        seriesId: j['seriesId'] as String,
        episodes: [
          for (final e in (j['episodes'] as List? ?? const []))
            Channel.fromJson(e as Map<String, dynamic>),
        ],
      );
}

class Playlist {
  Playlist(this.channels, {this.epgUrls = const []});

  final List<Channel> channels;
  final List<String> epgUrls;

  Map<String, dynamic> toJson() => {
        'epgUrls': epgUrls,
        'channels': [for (final c in channels) c.toJson()],
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        [
          for (final c in j['channels'] as List)
            Channel.fromJson(c as Map<String, dynamic>),
        ],
        epgUrls: (j['epgUrls'] as List).cast<String>(),
      );
}

enum SourceType { url, file, xtream, jellyfin, navidrome }

class Source {
  Source({
    required this.id,
    required this.name,
    required this.type,
    this.url = '',
    this.username = '',
    this.password = '',
    this.extra = '',
  });

  final String id;
  final String name;
  final SourceType type;
  final String url;
  final String username;

  /// Mot de passe Xtream, ou jeton pour Jellyfin et Navidrome.
  final String password;

  /// Jellyfin : « utilisateur|appareil ». Navidrome : sel du jeton.
  final String extra;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'url': url,
        'username': username,
        'password': password,
        'extra': extra,
      };

  factory Source.fromJson(Map<String, dynamic> j) => Source(
        id: j['id'] as String,
        name: j['name'] as String,
        type: SourceType.values.byName(j['type'] as String),
        url: j['url'] as String,
        username: j['username'] as String,
        password: j['password'] as String,
        extra: j['extra'] as String? ?? '',
      );
}
