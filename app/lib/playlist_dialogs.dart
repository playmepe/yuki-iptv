// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'navidrome.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Exécute une modification et affiche le résultat. Renvoie true si réussie.
Future<bool> runChange(
  BuildContext context,
  Future<void> Function() change, [
  String? success,
]) async {
  try {
    await change();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, describeError(e));
    return false;
  }
}

/// Demande un nom ; null si annulé.
Future<String?> askName(
  BuildContext context,
  String title, [
  String initial = '',
]) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom'),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Valider')),
        ],
      );
}

Future<void> createPlaylist(
  BuildContext context,
  NavidromeClient client, [
  List<String> songIds = const [],
]) async {
  final name = await askName(context, 'Nouvelle playlist');
  if (name == null || !context.mounted) return;
  await runChange(
    context,
    () => client.createPlaylist(name, songIds),
    'Playlist « $name » créée',
  );
}

/// Ajoute des titres à une playlist existante ou nouvelle.
Future<void> addToPlaylist(
  BuildContext context,
  NavidromeClient client,
  List<String> songIds,
) async {
  final List<MusicEntry> playlists;
  try {
    playlists = [
      for (final p in await client.playlists())
        if (p.editable) p,
    ];
  } catch (e) {
    if (context.mounted) showMessage(context, describeError(e));
    return;
  }
  if (!context.mounted) return;
  // Chaîne vide : nouvelle playlist.
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Ajouter à une playlist'),
      children: [
        ListTile(
          autofocus: true,
          leading: const Icon(Icons.add),
          title: const Text('Nouvelle playlist'),
          onTap: () => Navigator.of(context).pop(''),
        ),
        for (final p in playlists)
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(p.name),
            subtitle: Text(p.subtitle),
            onTap: () => Navigator.of(context).pop(p.id),
          ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice.isEmpty) return createPlaylist(context, client, songIds);
  final name = playlists.firstWhere((p) => p.id == choice).name;
  await runChange(
    context,
    () => client.addToPlaylist(choice, songIds),
    'Ajouté à « $name »',
  );
}

class StarButton extends StatelessWidget {
  const StarButton({
    super.key,
    required this.client,
    required this.id,
    this.type,
  });

  final NavidromeClient client;
  final String id;

  /// null pour un titre.
  final MusicType? type;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: client,
        builder: (context, _) {
          final starred = client.isStarred(id);
          return IconButton(
            tooltip: starred ? 'Retirer des favoris' : 'Ajouter aux favoris',
            onPressed: () => toggleStar(context, client, id, type),
            icon: Icon(starred ? Icons.favorite : Icons.favorite_border),
          );
        },
      );
}

Future<void> toggleStar(
  BuildContext context,
  NavidromeClient client,
  String id, [
  MusicType? type,
]) =>
    runChange(context, () => client.toggleStar(id, type));
