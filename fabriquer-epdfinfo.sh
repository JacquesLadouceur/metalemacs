#!/usr/bin/env bash
# fabriquer-epdfinfo.sh — Archive Windows autonome du serveur epdfinfo
#
# Réservé au mainteneur.  À exécuter dans MSYS2, environnement UCRT64,
# sur un poste où l'Assistant a déjà compilé epdfinfo (bouton Installer
# de la ligne « Serveur epdfinfo ») — le plus simple est de passer par
# M-x metal-pdf-serveur-fabriquer-archive, qui l'appelle correctement.
#
#   fabriquer-epdfinfo.sh VERSION DOSSIER-DE-SORTIE
#
# Produit DOSSIER-DE-SORTIE/epdfinfo-VERSION-windows-x64.zip :
#
#   bin/epdfinfo.exe     serveur de pdf-tools
#   bin/pdftotext.exe    utilitaire Poppler (import de calendriers PDF)
#   bin/*.dll            toutes les DLL dont ils dépendent, prises dans
#                        /ucrt64/bin — aucune DLL système de Windows
#   etc/fonts/           configuration de fontconfig, que la DLL cherche
#                        en ../etc/fonts par rapport à elle-même
#   LISEZMOI.txt         origine, licence et sources
#
# Le binaire est x86_64 (UCRT64), même s'il est fabriqué sur Windows ARM :
# il s'exécute nativement sur tout Windows 10/11 x64, et par émulation sur
# Windows ARM.  Le runtime UCRT fait partie de Windows depuis Windows 10.

set -euo pipefail

VERSION="${1:?Usage : fabriquer-epdfinfo.sh VERSION DOSSIER-DE-SORTIE}"
SORTIE="${2:?Usage : fabriquer-epdfinfo.sh VERSION DOSSIER-DE-SORTIE}"
NOM="epdfinfo-${VERSION}-windows-x64"
BIN=/ucrt64/bin

echec() { printf '\n✗ %s\n' "$*" >&2; exit 1; }
etape() { printf '\n==> %s\n' "$*"; }

[ "${MSYSTEM:-}" = UCRT64 ] || echec "À lancer dans l'environnement UCRT64 de MSYS2 (MSYSTEM=UCRT64)."
[ -x "$BIN/epdfinfo.exe" ] ||
  echec "$BIN/epdfinfo.exe introuvable : compilez d'abord le serveur depuis l'Assistant."
[ -x "$BIN/pdftotext.exe" ] ||
  echec "$BIN/pdftotext.exe introuvable : le paquet mingw-w64-ucrt-x86_64-poppler est requis."

etape "Outil d'analyse des dépendances"
# ntldd lit les en-têtes PE sans exécuter le programme : fiable même sous
# émulation (Windows ARM), contrairement à ldd.
pacman -S --needed --noconfirm mingw-w64-ucrt-x86_64-ntldd >/dev/null
command -v ntldd >/dev/null || echec "ntldd introuvable."

TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
DEST="$TRAVAIL/$NOM"
mkdir -p "$DEST/bin" "$DEST/etc"

etape "Programmes"
cp "$BIN/epdfinfo.exe" "$BIN/pdftotext.exe" "$DEST/bin/"

etape "DLL"
# ntldd -R : dépendances récursives.  On ne garde que les DLL présentes
# dans /ucrt64/bin, repérées par leur NOM : le chemin rapporté peut passer
# par la vraie version de Scoop plutôt que par la jonction « current ».
# Les DLL de Windows (KERNEL32, api-ms-win-*, ucrtbase…) sont fournies par
# le système et ne doivent jamais être copiées.
ntldd -R "$BIN/epdfinfo.exe" "$BIN/pdftotext.exe" |
  sed -n 's/^[[:space:]]*\([^[:space:]]*\.dll\) =>.*/\1/Ip' |
  sort -fu |
  while IFS= read -r dll; do
    if [ -f "$BIN/$dll" ]; then cp -f "$BIN/$dll" "$DEST/bin/"; fi
  done
nb_dll="$(find "$DEST/bin" -iname '*.dll' | wc -l)"
[ "$nb_dll" -gt 5 ] || echec "Seulement $nb_dll DLL trouvées : l'analyse des dépendances a échoué."
echo "  $nb_dll DLL copiées"

etape "Configuration de fontconfig"
cp -r /ucrt64/etc/fonts "$DEST/etc/"

etape "Vérification hors de MSYS2"
# Lancé avec un PATH réduit à Windows : si une DLL manque à l'archive, le
# programme ne démarre pas (code 127 ou 0xC0000135) au lieu de la trouver
# dans /ucrt64/bin.
if ! printf 'quit\n' |
     env -i PATH="$(cygpath -u "$SYSTEMROOT")/System32" SYSTEMROOT="$SYSTEMROOT" \
       "$DEST/bin/epdfinfo.exe" >/dev/null 2>"$TRAVAIL/erreur.txt"; then
  cat "$TRAVAIL/erreur.txt" >&2
  echec "epdfinfo.exe ne démarre pas seul : une DLL manque à l'archive."
fi
echo "  epdfinfo.exe démarre sans MSYS2"

etape "Notice"
poppler="$(pacman -Q mingw-w64-ucrt-x86_64-poppler | awk '{print $2}')"
cat > "$DEST/LISEZMOI.txt" <<EOF
Serveur epdfinfo pour MetalEmacs — pdf-tools ${VERSION}, Windows x64

Contenu
  bin/epdfinfo.exe    serveur de pdf-tools ${VERSION}
  bin/pdftotext.exe   utilitaire de Poppler ${poppler}
  bin/*.dll           bibliothèques de MSYS2 (UCRT64) dont ils dépendent
  etc/fonts/          configuration de fontconfig

Construit le $(date +%Y-%m-%d) dans MSYS2 UCRT64.

Licences et sources
  pdf-tools (epdfinfo) : GPL-3.0 — https://github.com/vedang/pdf-tools,
                         balise v${VERSION}
  Poppler et les autres bibliothèques : licences libres respectives ; les
  sources correspondant à chaque paquet MSYS2 sont publiées sur
  https://packages.msys2.org (voir « Source-Only Tarball » de chaque paquet)
  et https://github.com/msys2/MINGW-packages.

Cette archive est installée automatiquement par l'Assistant de MetalEmacs
dans %LOCALAPPDATA%\\MetalEmacs\\epdfinfo.  Rien à faire à la main.
EOF

etape "Archive"
mkdir -p "$SORTIE"
ZIP="$(cd "$SORTIE" && pwd)/$NOM.zip"
rm -f "$ZIP"
# tar.exe de Windows (bsdtar) sait écrire un zip ; il est présent sur
# tout Windows 10/11, inutile d'installer zip dans MSYS2.
TAR="$(cygpath -u "$SYSTEMROOT")/System32/tar.exe"
( cd "$DEST" && "$TAR" -a -c -f "$(cygpath -w "$ZIP")" bin etc LISEZMOI.txt )
[ -s "$ZIP" ] || echec "Archive non créée."

taille="$(du -h "$ZIP" | cut -f1)"
somme="$(sha256sum "$ZIP" | cut -d' ' -f1)"
printf '\n✓ %s (%s)\n' "$(cygpath -w "$ZIP")" "$taille"
printf '  SHA-256 : %s\n' "$somme"
