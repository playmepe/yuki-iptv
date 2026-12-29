// Copyright (c) 2021, 2022 Astroncia; 2023 yuki-chan-nya; 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'models.dart';

/// Renvoie true si une source a été ajoutée.
Future<bool> showAddSource(BuildContext context, AppState state) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _AddSourceDialog(state: state),
    ) ??
    false;

class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key, required this.state});

  final AppState state;

  Future<void> _add(BuildContext context) async {
    final added = await showAddSource(context, state);
    if (added && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(BuildContext context, Source source) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « ${source.name} » ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed == true) await state.removeSource(source);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sources')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) => ListView(children: [
          for (final source in state.sources)
            ListTile(
              selected: state.active?.id == source.id,
              leading: Icon(switch (source.type) {
                SourceType.url => Icons.link,
                SourceType.file => Icons.insert_drive_file_outlined,
                _ => Icons.dns_outlined,
              }),
              title: Text(source.name),
              onTap: () {
                state.select(source);
                Navigator.of(context).pop();
              },
              trailing: IconButton(
                tooltip: 'Supprimer',
                onPressed: () => _remove(context, source),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
        ]),
      ),
    );
  }
}

class _AddSourceDialog extends StatefulWidget {
  const _AddSourceDialog({required this.state});

  final AppState state;

  @override
  State<_AddSourceDialog> createState() => _AddSourceDialogState();
}

class _AddSourceDialogState extends State<_AddSourceDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  SourceType _type = SourceType.xtream;
  XFile? _file;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file = await openFile();
    if (file != null && mounted) setState(() => _file = file);
  }

  Future<void> _submit() async {
    final url = _url.text.trim();
    final missing = switch (_type) {
      SourceType.url => url.isEmpty,
      SourceType.file => _file == null,
      SourceType.xtream => url.isEmpty ||
          _username.text.trim().isEmpty ||
          _password.text.isEmpty,
      _ => true,
    };
    if (missing) {
      setState(() => _error = 'Remplissez tous les champs.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final name = _name.text.trim();
    try {
      final adding = widget.state.addSource(
        Source(
          id: '${DateTime.now().microsecondsSinceEpoch}',
          name: name.isNotEmpty
              ? name
              : _file?.name ?? Uri.tryParse(url)?.host ?? 'Playlist',
          type: _type,
          url: url,
          username: _username.text.trim(),
          password: _password.text,
        ),
        fileBytes: _type == SourceType.file ? await _file!.readAsBytes() : null,
      );
      // Un fichier est vérifié ici ; le chargement réseau se suit à l'accueil.
      if (_type == SourceType.file) await adding;
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajouter une source'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, children: [
              for (final (type, label) in const [
                (SourceType.xtream, 'Xtream'),
                (SourceType.url, 'Adresse M3U'),
                (SourceType.file, 'Fichier M3U'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                ),
            ]),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nom (facultatif)'),
            ),
            if (_type == SourceType.file)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.folder_open),
                  label: Text(_file?.name ?? 'Choisir un fichier M3U ou XSPF'),
                ),
              )
            else
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: _type == SourceType.url
                      ? 'Adresse de la playlist'
                      : 'Serveur (http://exemple.com:8080)',
                ),
              ),
            if (_type == SourceType.xtream) ...[
              TextField(
                controller: _username,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Utilisateur'),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Ajout…' : 'Ajouter'),
        ),
      ],
    );
  }
}
