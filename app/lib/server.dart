// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'xtream.dart';

/// Trouve l'adresse d'un serveur. Sans protocole, essaie https puis http.
Future<String> resolveServer(
  String input,
  RegExp webPath,
  Future<bool> Function(String base) probe,
) async {
  final text = input.trim();
  final candidates =
      text.contains('://') ? [text] : ['https://$text', 'http://$text'];
  for (final candidate in candidates) {
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        uri.host.isEmpty ||
        !uri.isScheme('http') && !uri.isScheme('https')) {
      throw const SourceException('Adresse du serveur invalide');
    }
    final path =
        uri.path.replaceFirst(webPath, '').replaceFirst(RegExp(r'/+$'), '');
    final base = '${uri.origin}$path';
    try {
      if (await probe(base).timeout(const Duration(seconds: 8))) return base;
    } catch (_) {
      // On essaie l'adresse suivante.
    }
  }
  throw const SourceException(
      'Serveur introuvable. Vérifiez l’adresse et le port.');
}

dynamic decodeJson(http.Response response) {
  try {
    return jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    throw const SourceException('Réponse du serveur illisible');
  }
}

Iterable<Map<String, dynamic>> maps(dynamic value) =>
    value is List ? value.whereType<Map<String, dynamic>>() : const [];

String text(dynamic value) => value == null ? '' : '$value';
