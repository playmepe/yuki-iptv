# Yuki Player

Réécriture en Flutter de yuki-iptv pour Android (téléphone et TV), Windows et Linux.
Les parseurs M3U et XSPF sont portés depuis le code Python de ce dépôt.

## Fonctions

- Choix de Jellyfin, Navidrome ou Xtream au lancement, puis barre de navigation
- Jellyfin : bibliothèques, reprise de lecture, épisodes suivants, recherche
- Navidrome : albums, artistes, recherche, lecture en arrière-plan, favoris,
  création et modification de playlists
- Égaliseur dix bandes en surimpression, dans tous les services
- Visualiseur de musique : barres, onde ou cercle
- Volume réglable et manette de type Xbox sur Windows et Linux
- Xtream et playlists M3U/XSPF : groupes, recherche, favoris, séries

### Manette (Windows et Linux)

| Commande | Action |
|---|---|
| Croix ou stick gauche | Se déplacer |
| A / B | Valider / revenir |
| LB / RB | Service précédent / suivant |
| X ou Menu | Lecture / pause |
| Y | Favori |
| LT / RT | Titre ou chaîne précédent / suivant |
| Stick droit | Volume (vertical), avancer ou reculer (horizontal) |
| Affichage | Accueil |
| Clic du stick gauche | Égaliseur |

À venir : guide TV et replay, enregistrement.

## Compiler

Les dossiers `android/`, `windows/` et `linux/` sont générés :

    flutter create --platforms=android --org fr.soafone --project-name yuki_player .
    rm -f test/widget_test.dart
    python3 patch_android.py
    flutter build apk --release

L'application ne fournit aucune chaîne. Les identifiants Xtream sont enregistrés
en clair dans le dossier privé de l'application ; pour Jellyfin et Navidrome, seul
un jeton est conservé. N'ajoutez jamais ces informations au dépôt.

Licence : GPL-3.0-or-later, comme yuki-iptv (voir `COPYING` et `LICENSE-NOTICE.txt`).
