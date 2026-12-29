#!/bin/sh
# Installe RATEL pour l'utilisateur courant et l'ajoute au menu.
# Désinstaller : ./install.sh --uninstall
set -eu

data="${XDG_DATA_HOME:-$HOME/.local/share}"
target="$HOME/.local/opt/ratel"
desktop="$data/applications/fr.soafone.ratel.desktop"
icon="$data/icons/hicolor/512x512/apps/fr.soafone.ratel.png"

if [ "${1:-}" = "--uninstall" ]; then
    rm -rf "$target" "$desktop" "$icon"
    echo "RATEL est désinstallé. Vos réglages restent dans $data/fr.soafone.ratel"
    exit 0
fi

source=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ "$source" = "$target" ]; then
    echo "Lancez ce script depuis l'archive décompressée." >&2
    exit 1
fi
if ldd "$source/ratel" "$source"/lib/*.so 2>/dev/null | grep -q "libmpv.*not found"; then
    echo "Il manque libmpv. Installez d'abord le paquet mpv (voir le README)." >&2
    exit 1
fi

rm -rf "$target"
mkdir -p "$target" "$(dirname "$desktop")" "$(dirname "$icon")"
cp -R "$source/." "$target/"
cp "$source/data/flutter_assets/branding/logo.png" "$icon"
cat > "$desktop" <<EOF
[Desktop Entry]
Type=Application
Name=RATEL
Comment=Jellyfin, Navidrome et IPTV
Exec="$target/ratel"
Icon=fr.soafone.ratel
Categories=AudioVideo;Player;
StartupWMClass=fr.soafone.ratel
EOF
echo "RATEL est installé. Vous le trouverez dans le menu des applications."
