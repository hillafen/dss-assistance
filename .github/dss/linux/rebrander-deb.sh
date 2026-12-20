#!/bin/bash
# DSS-Informatique : transforme le paquet rustdesk-<version>.deb produit par build.py en
# paquet « dss-assistance » (ou « dss-technicien »). Sous Linux, le programme se repère grâce au nom de l'application
# en minuscules (service systemd, recherche des processus « dss-assistance --server »,
# fichier .desktop, schéma d'URL) : tout doit donc s'appeler dss-assistance.
# Seul /usr/lib/rustdesk/libdrmtap.so.0 garde son chemin : il est chargé par chemin absolu
# (src/server/drmtap_dl.rs).
#
# Usage : rebrander-deb.sh <entrée.deb> <sortie.deb> <icône.svg> <icône-256.png> [<Titre>]
# Titre : DSS-Assistance (par défaut) ou DSS-Technicien ; le nom du paquet est le titre en minuscules.
set -euo pipefail

ENTREE=$1
SORTIE=$2
ICONE_SVG=$3
ICONE_PNG=$4
TITRE=${5:-DSS-Assistance}
NOM=${TITRE,,}
[[ "$NOM" =~ ^dss-(assistance|technicien)$ ]] || { echo "::error::titre inattendu : $TITRE"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
D="$TMP/deb"
dpkg-deb -R "$ENTREE" "$D"

# Programme : /usr/share/rustdesk/rustdesk -> /usr/share/dss-assistance/dss-assistance
mv "$D/usr/share/rustdesk" "$D/usr/share/$NOM"
mv "$D/usr/share/$NOM/rustdesk" "$D/usr/share/$NOM/$NOM"
rm -f "$D/usr/bin/rustdesk"

# Service systemd
mv "$D/usr/share/$NOM/files/systemd/rustdesk.service" "$D/usr/share/$NOM/files/systemd/$NOM.service"
sed -i -e "s/^Description=.*/Description=$TITRE (assistance à distance DSS-Informatique)/" \
       -e "s/rustdesk/$NOM/g" "$D/usr/share/$NOM/files/systemd/$NOM.service"

# Icônes (logo DSS)
rm -f "$D/usr/share/icons/hicolor/256x256/apps/rustdesk.png" "$D/usr/share/icons/hicolor/scalable/apps/rustdesk.svg"
install -m 644 "$ICONE_PNG" "$D/usr/share/icons/hicolor/256x256/apps/$NOM.png"
install -m 644 "$ICONE_SVG" "$D/usr/share/icons/hicolor/scalable/apps/$NOM.svg"

# Raccourcis .desktop
APPS="$D/usr/share/applications"
rm -f "$APPS/rustdesk.desktop" "$APPS/rustdesk-link.desktop"
cat > "$APPS/$NOM.desktop" <<DESKTOP
[Desktop Entry]
Name=$TITRE
GenericName=Assistance à distance
Comment=Assistance à distance DSS-Informatique
Exec=$NOM %u
Icon=$NOM
Terminal=false
Type=Application
StartupNotify=true
Categories=Network;RemoteAccess;GTK;
Keywords=assistance;dépannage;bureau à distance;DSS;
StartupWMClass=$NOM
DESKTOP
cat > "$APPS/$NOM-link.desktop" <<DESKTOP
[Desktop Entry]
Name=$TITRE
NoDisplay=true
MimeType=x-scheme-handler/$NOM;
TryExec=$NOM
Exec=$NOM %u
Icon=$NOM
Terminal=false
Type=Application
StartupNotify=false
StartupWMClass=$NOM
DESKTOP
chmod 644 "$APPS"/*.desktop

# Scripts d'installation et de désinstallation : rustdesk -> dss-assistance
# (sans toucher /usr/lib/rustdesk, qui n'y figure pas)
for f in preinst postinst prerm postrm; do
  [ -f "$D/DEBIAN/$f" ] && sed -i "s/rustdesk/$NOM/g" "$D/DEBIAN/$f"
done
if grep -rq "/usr/lib/$NOM" "$D/DEBIAN"; then
  echo "::error::un script cite /usr/lib/$NOM : le chemin de libdrmtap ne doit pas changer"
  exit 1
fi

# Fichier control
sed -i -e "s/^Package: .*/Package: $NOM/" \
       -e "s/^Maintainer: .*/Maintainer: DSS-Informatique <contact@dss-informatique.fr>/" \
       -e "s|^Homepage: .*|Homepage: https://dss-informatique.fr/|" \
       -e "s/^Description: .*/Description: Assistance à distance DSS-Informatique (basé sur RustDesk, AGPL-3.0, sources : https:\/\/github.com\/hillafen\/dss-assistance)/" \
       "$D/DEBIAN/control"

# Sommes de contrôle à refaire (chemins changés)
( cd "$D" && find . -path ./DEBIAN -prune -o -type f -print | sed 's|^\./||' | sort | xargs -d '\n' md5sum > DEBIAN/md5sums )

# Vérifications : plus aucun fichier au nom de rustdesk, sauf libdrmtap
RESTE=$(cd "$D" && find . -path ./DEBIAN -prune -o -path "./usr/share/$NOM" -prune -o -path ./usr/lib/rustdesk -prune -o -iname '*rustdesk*' -print || true)
if [ -n "$RESTE" ]; then
  echo "::error::fichiers encore nommés rustdesk :"; echo "$RESTE"; exit 1
fi

# xz : la recette AppImage extrait data.tar.xz (dpkg d'Ubuntu compresse en zstd par défaut)
dpkg-deb --root-owner-group -Zxz -b "$D" "$SORTIE"
dpkg-deb -I "$SORTIE"
dpkg-deb -c "$SORTIE" | grep -E "bin/|$NOM(\.service|\.desktop)|apps/$NOM" || true
