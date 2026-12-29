<p align="center">
  <img src="branding/logo.png" width="140" alt="Logo de RATEL : une tête de ratel stylisée">
</p>

<h1 align="center">RATEL</h1>

<p align="center">
  Jellyfin, Navidrome et IPTV dans une seule application,<br>
  pour Android, Android TV, Windows et Linux.
</p>

<p align="center">
  <a href="https://github.com/soafone-sketch/ratel/releases/latest"><b>Télécharger la dernière version</b></a>
</p>

<!-- captures -->

## Fonctions

**Partout**

- Choix du service au lancement, puis passage de l'un à l'autre par une barre
- Égaliseur dix bandes en surimpression, avec préréglages
- Télécommande sur Android TV, manette de type Xbox sur Windows et Linux

**Jellyfin**

- Bibliothèques, recherche, reprise de lecture, épisode suivant automatique
- Choix de la piste audio et des sous-titres

**Navidrome**

- Albums, artistes, recherche, lecture aléatoire
- Favoris, création et modification de playlists
- Visualiseur de musique : barres, onde ou cercle
- Lecture en arrière-plan sur Android, volume réglable sur ordinateur

**Xtream et playlists**

- Comptes Xtream, playlists M3U/M3U8 et XSPF, par adresse ou fichier
- Direct, films et séries, groupes, recherche et favoris
- Relance automatique quand un direct coupe

RATEL ne fournit aucune chaîne ni aucun contenu : il lit vos serveurs et vos playlists.

## Installation

Les fichiers sont sur la page [Releases](https://github.com/soafone-sketch/ratel/releases/latest).

### Android et Android TV

Android 7.0 ou plus récent.

1. Téléchargez `ratel-android.apk` sur l'appareil.
2. Ouvrez le fichier et autorisez l'installation depuis cette source.

Sur Android TV, transférez le fichier avec une clé USB ou une application d'envoi de fichiers.

Si une mise à jour est refusée, désinstallez d'abord l'ancienne version. Vos comptes seront alors à ressaisir.

### Windows

Windows 10 ou plus récent, 64 bits.

1. Téléchargez `ratel-windows.zip` et décompressez-le entièrement.
2. Lancez `ratel.exe` dans le dossier `RATEL`.

L'application n'est pas signée : si SmartScreen s'affiche, choisissez « Informations complémentaires », puis « Exécuter quand même ».

### Linux

Distribution 64 bits récente, avec libmpv 2 : Ubuntu 24.04, Debian 13, Fedora 40, Arch ou plus récent.

1. Installez mpv :

   ```sh
   sudo apt install mpv                # Ubuntu, Debian, Mint
   sudo dnf install mpv-libs           # Fedora
   sudo pacman -S mpv                  # Arch, Manjaro
   ```

2. Téléchargez `ratel-linux.tar.gz`, puis :

   ```sh
   tar -xzf ratel-linux.tar.gz
   ./ratel/install.sh
   ```

RATEL apparaît dans le menu des applications. Pour l'essayer sans l'installer, lancez `./ratel/ratel`. Pour le retirer : `./ratel/install.sh --uninstall`.

## Manette (Windows et Linux)

| Commande | Action |
|---|---|
| Croix ou stick gauche | Se déplacer |
| A / B | Valider / revenir |
| LB / RB | Service précédent / suivant |
| LT / RT | Titre ou chaîne précédent / suivant |
| X ou Menu | Lecture / pause |
| Y | Favori |
| Stick droit | Volume (vertical), avancer ou reculer (horizontal) |
| Clic du stick gauche | Égaliseur |
| Affichage | Accueil |

La saisie de texte demande un clavier.

## Vos données

Comptes et réglages restent sur l'appareil, sans chiffrement. Pour Jellyfin et Navidrome, seul un jeton de connexion est gardé, jamais le mot de passe. Les identifiants Xtream et les adresses de playlists sont gardés tels quels.

Le visualiseur télécharge le titre une seconde fois, en qualité réduite si le serveur sait convertir. À éviter avec un forfait mobile limité.

## Du lecteur IPTV à RATEL

1. **Astroncia IPTV** : le lecteur IPTV d'origine, pour Linux, écrit en Python et Qt.
2. **yuki-iptv** (2023) : sa suite, par yuki-chan-nya, avec guide TV, replay et enregistrement. Ce dépôt est issu de la version 0.0.5, par le fork de [playmepe](https://github.com/playmepe/yuki-iptv).
3. **Réécriture en Flutter** (décembre 2026) : l'ancienne interface ne pouvait pas fonctionner sur Android. Les lecteurs de playlists M3U et XSPF ont été portés, et des tests vérifient que les M3U donnent le même résultat qu'avant.
4. **Jellyfin et Navidrome** : le lecteur IPTV devient un lecteur pour tous vos médias.
5. **RATEL** : un nouveau nom pour un projet qui n'est plus seulement un lecteur IPTV. Le ratel est un petit animal réputé ne reculer devant rien.

L'ancien code Python reste dans l'[historique Git](https://github.com/soafone-sketch/ratel/tree/8fea2f14a46f8cc0b915bafa7e8d2eb08effd963). Le détail des versions est dans [CHANGELOG.md](CHANGELOG.md).

**Pas encore repris de yuki-iptv :** guide TV, replay, enregistrement, réglages d'image par chaîne, éditeur de playlists.

## Compiler

Il faut [Flutter](https://docs.flutter.dev/get-started/install) (version stable) et Python 3. Les dossiers propres à chaque système sont générés, par exemple pour Linux :

```sh
flutter create --org fr.soafone --project-name ratel --platforms=linux .
python3 packaging/prepare.py linux
flutter run -d linux
```

Remplacez `linux` par `android` ou `windows` selon le cas. Les tests se lancent avec `flutter test`.

Pour publier une version : mettez à jour `pubspec.yaml` et `CHANGELOG.md`, puis lancez le workflow **RATEL** depuis l'onglet Actions en cochant la publication.

## Licence

RATEL est distribué sous licence [GPL-3.0 ou ultérieure](COPYING), comme yuki-iptv.

- Copyright 2021-2022 Astroncia
- Copyright 2023 yuki-chan-nya
- Copyright 2026 contributeurs RATEL

Les mentions d'origine sont conservées dans [`licenses/`](licenses).
