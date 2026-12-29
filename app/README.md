# Yuki Player

Réécriture en Flutter de yuki-iptv pour Android (téléphone et TV), Windows et Linux.
Les parseurs M3U et XSPF sont portés depuis le code Python de ce dépôt.

## Étape 1

- Playlists M3U/M3U8 et XSPF (adresse ou fichier), comptes Xtream (direct, films, séries)
- Groupes, recherche, favoris, regroupement des séries
- User-Agent et Referer par chaîne

À venir : guide TV et replay, Jellyfin, Navidrome, enregistrement.

## Compiler

Les dossiers `android/`, `windows/` et `linux/` sont générés :

    flutter create --platforms=android --org fr.soafone --project-name yuki_player .
    rm -f test/widget_test.dart
    python3 patch_android.py
    flutter build apk --release

L'application ne fournit aucune chaîne. Les identifiants Xtream sont enregistrés
en clair dans le dossier privé de l'application : ne les ajoutez jamais au dépôt.

Licence : GPL-3.0-or-later, comme yuki-iptv (voir `COPYING` et `LICENSE-NOTICE.txt`).
