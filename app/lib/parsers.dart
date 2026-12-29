// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

// Portage de m3u.py, xspf.py et series.py.
import 'package:xml/xml.dart';

import 'models.dart';

final _title = RegExp(r'[,](?!.*[,])(.*?)$');
final _regexps = <String, RegExp>{};

String _attribute(String name, String line, [String fallback = '']) {
  final regexp = _regexps.putIfAbsent(name, () => RegExp('$name="(.*?)"'));
  return (regexp.firstMatch(line)?.group(1) ?? fallback).trim();
}

/// Lit une playlist M3U ou, à défaut, XSPF.
Playlist parsePlaylist(String text) {
  if (text.contains('#EXTM3U') && text.contains('#EXTINF')) {
    return parseM3u(text);
  }
  return parseXspf(text);
}

Playlist parseM3u(String text) {
  if (!text.contains('#EXTM3U') || !text.contains('#EXTINF')) {
    throw const FormatException('Playlist M3U invalide');
  }
  var mainEpg = '';
  final epgUrls = <String>[];
  final channels = <Channel>[];
  final buffer = <String>[];

  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTM3U')) {
      var epg = _attribute('x-tvg-url', line);
      if (epg.isEmpty) epg = _attribute('tvg-url', line);
      if (epg.isEmpty) epg = _attribute('url-tvg', line);
      if (epg.isNotEmpty) mainEpg = epg;
      continue;
    }
    if (line.startsWith('#')) {
      buffer.add(line);
      continue;
    }
    final channel = _parseChannel(buffer, line);
    buffer.clear();
    if (channel == null) continue;
    if (channel.tvgUrl.isNotEmpty && !epgUrls.contains(channel.tvgUrl)) {
      epgUrls.add(channel.tvgUrl);
    }
    channels.add(channel);
  }
  if (channels.isEmpty) {
    throw const FormatException('Aucune chaîne trouvée');
  }
  return Playlist(channels, epgUrls: mainEpg.isEmpty ? epgUrls : [mainEpg]);
}

Channel? _parseChannel(List<String> tags, String rawUrl) {
  String? info;
  // Ces balises sont prioritaires sur les attributs de #EXTINF.
  String? group, logo, userAgent, referer;

  String? value(String tag, String prefix) {
    if (!tag.startsWith(prefix)) return null;
    final result = tag.substring(prefix.length).trim();
    return result.isEmpty ? null : result;
  }

  for (final tag in tags) {
    if (tag.startsWith('#EXTINF:')) info = tag;
    group = value(tag, '#EXTGRP:') ?? group;
    logo = value(tag, '#EXTLOGO:') ?? logo;
    final option = value(tag, '#EXTVLCOPT:');
    if (option != null) {
      userAgent = value(option, 'http-user-agent=') ?? userAgent;
      referer = value(option, 'http-referrer=') ?? referer;
    }
  }
  if (info == null) return null;

  // Arguments à la Kodi : url|User-Agent=...&Referer=...
  final parts = rawUrl.split('|');
  var kodiUserAgent = '';
  var kodiReferer = '';
  if (parts.length > 1) {
    for (final argument in parts[1].split('&')) {
      final equals = argument.indexOf('=');
      if (equals < 0) continue;
      final name = argument.substring(0, equals).toLowerCase();
      final content = argument.substring(equals + 1);
      if (name == 'user-agent') kodiUserAgent = content;
      if (name == 'referer') kodiReferer = content;
    }
  }

  var tvgUrl = _attribute('tvg-url', info);
  if (tvgUrl.isEmpty) tvgUrl = _attribute('url-tvg', info);
  var tvgId = _attribute('tvg-id', info);
  if (tvgId.isEmpty) tvgId = _attribute('tvg-ID', info);
  var catchup = _attribute('catchup', info);
  if (catchup.isEmpty) catchup = _attribute('catchup-type', info, 'default');
  final days = int.tryParse(_attribute('catchup-days', info)) ?? 1;

  final url = parts[0];
  return Channel(
    title: (_title.firstMatch(info)?.group(1) ?? '').trim(),
    url: url,
    kind: _isFile(url) ? MediaKind.movie : MediaKind.live,
    tvgName: _attribute('tvg-name', info),
    tvgId: tvgId,
    logo: logo ?? _attribute('tvg-logo', info),
    group: group ?? _attribute('group-title', info),
    tvgUrl: tvgUrl,
    catchup: catchup,
    catchupSource: _attribute('catchup-source', info),
    catchupDays: '$days',
    userAgent: userAgent ??
        (kodiUserAgent.isNotEmpty
            ? kodiUserAgent
            : _attribute('user-agent', info)),
    referer: referer ?? kodiReferer,
  );
}

bool _isFile(String url) {
  final path = url.split('?').first.toLowerCase();
  return const ['.mp4', '.mkv', '.avi', '.mov', '.m4v', '.webm']
      .any(path.endsWith);
}

Playlist parseXspf(String text) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(text.trim());
  } on XmlException {
    throw const FormatException('Playlist M3U ou XSPF invalide');
  }
  String read(XmlElement track, String name) => track.childElements
      .where((e) => e.name.local == name)
      .map((e) => e.innerText.trim())
      .firstWhere((_) => true, orElse: () => '');

  final channels = <Channel>[];
  for (final track in document.descendantElements) {
    if (track.name.local != 'track') continue;
    final url = read(track, 'location');
    if (url.isEmpty) continue;
    final title = read(track, 'title');
    channels.add(Channel(
      title: title.isEmpty ? url : title,
      url: url,
      kind: _isFile(url) ? MediaKind.movie : MediaKind.live,
      group: read(track, 'album'),
    ));
  }
  if (channels.isEmpty) {
    throw const FormatException('Aucune chaîne trouvée');
  }
  return Playlist(channels);
}

final _series = RegExp(
  r'^(?<series>.*?) S(?<season>.\d{1,2}).*E(?<episode>.\d{1,2}.*)$',
  caseSensitive: false,
);

/// Regroupe les épisodes (« Nom S01 E02 ») d'une playlist en séries.
List<Channel> groupSeries(List<Channel> channels) {
  final result = <Channel>[];
  final episodes = <String, List<Channel>>{};
  for (final channel in channels) {
    final name = channel.tvgName.isEmpty ? channel.title : channel.tvgName;
    final series = _series.firstMatch(name)?.namedGroup('series');
    if (series == null) {
      result.add(channel);
    } else {
      episodes.putIfAbsent(series, () => []).add(channel);
    }
  }
  for (final entry in episodes.entries) {
    final first = entry.value.first;
    result.add(Channel(
      title: entry.key,
      url: 'm3u-series:${entry.key}',
      kind: MediaKind.series,
      logo: first.logo,
      group: first.group,
      episodes: entry.value,
    ));
  }
  return result;
}
