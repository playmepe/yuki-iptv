// Copyright (c) 2026 contributeurs Yuki Player
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'models.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.state, required this.type});

  final AppState state;

  /// Jellyfin ou Navidrome.
  final SourceType type;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    // Jellyfin autorise les comptes sans mot de passe.
    if (_url.text.trim().isEmpty || _username.text.trim().isEmpty) {
      setState(() => _error = 'Indiquez l’adresse et l’utilisateur.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.login(
        widget.type,
        _url.text,
        _username.text.trim(),
        _password.text,
      );
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final jellyfin = widget.type == SourceType.jellyfin;
    return Scaffold(
      appBar: AppBar(title: Text(jellyfin ? 'Jellyfin' : 'Navidrome')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: _url,
                autocorrect: false,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Adresse du serveur',
                  hintText: jellyfin ? '192.168.1.10:8096' : '192.168.1.10:4533',
                  helperText: 'Sans http:// ni https://, https est essayé '
                      'en premier.',
                ),
              ),
              TextField(
                controller: _username,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Utilisateur'),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Connexion…' : 'Se connecter'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
