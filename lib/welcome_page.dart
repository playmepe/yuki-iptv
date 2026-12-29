// Copyright (c) 2026 contributeurs RATEL
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

enum Service {
  jellyfin('Jellyfin', 'Films, séries et musique', Icons.movie_outlined),
  navidrome('Navidrome', 'Votre musique', Icons.library_music_outlined),
  xtream('Xtream', 'TV en direct, films et playlists M3U', Icons.live_tv);

  const Service(this.label, this.description, this.icon);
  final String label;
  final String description;
  final IconData icon;
}

/// Premier écran : choix du service.
class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.accounts,
    required this.onSelect,
  });

  /// Nom du compte de chaque service déjà configuré.
  final Map<Service, String> accounts;
  final ValueChanged<Service> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('branding/logo.png', width: 88, height: 88),
          const SizedBox(height: 12),
          Text('Que voulez-vous ouvrir ?', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final service in Service.values)
                SizedBox(
                  width: 300,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      autofocus: service == Service.values.first,
                      contentPadding: const EdgeInsets.all(16),
                      leading: Icon(service.icon, size: 36),
                      title: Text(
                        service.label,
                        style: theme.textTheme.titleLarge,
                      ),
                      subtitle: Text(
                        '${service.description}\n'
                        '${accounts[service] ?? 'À connecter'}',
                      ),
                      onTap: () => onSelect(service),
                    ),
                  ),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}
