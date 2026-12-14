#!/usr/bin/env bash
# install.sh — Préparation du système et installation de MetalEmacs
# macOS 13+ (Apple Silicon et Intel) et Linux/ChromeOS (Debian/Ubuntu)
#
# Usage, dans le Terminal :
#
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/install.sh)"
#
# Ne pas utiliser la forme « curl … | bash » : l'installateur de Homebrew
# et sudo ont besoin du clavier, que le tube leur enlèverait.
#
# Le script prépare le système, installe Emacs et ses prérequis, puis clone
# le dépôt dans ~/.emacs.d.  Il est idempotent : on peut le relancer pour
# compléter ou réparer une installation.  Les outils facultatifs (Miniconda,
# SWI-Prolog, Quarto, pdf-tools, agents IA…) restent du ressort de
# l'Assistant de MetalEmacs.

set -Eeuo pipefail

DEPOT="https://github.com/JacquesLadouceur/metalemacs.git"
CIBLE="$HOME/.emacs.d"
EMACS_MIN=29
HORODATAGE="$(date +%Y%m%d-%H%M%S)"

# ─── Affichage ──────────────────────────────────────────────────────────

info()   { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
ok()     { printf '  \033[32m✓\033[0m %s\n' "$*"; }
avert()  { printf '  \033[33m⚠\033[0m %s\n' "$*"; }
echec()  { printf '\n\033[1;31m✗ %s\033[0m\n\n' "$*" >&2; exit 1; }

trap 'printf "\n\033[1;31m✗ Échec à la ligne %s (code %s). Corrigez le problème\n  signalé ci-dessus, puis relancez ce script : il reprend là où il s’est arrêté.\033[0m\n\n" "$LINENO" "$?" >&2' ERR

# ─── Utilitaires communs ────────────────────────────────────────────────

# Renomme FICHIER en FICHIER.sauvegarde-AAAAMMJJ-HHMMSS s'il existe.
mettre_de_cote() {
  local f="$1"
  if [ -e "$f" ] || [ -L "$f" ]; then
    mv "$f" "$f.sauvegarde-$HORODATAGE"
    avert "$f existait : renommé en $(basename "$f").sauvegarde-$HORODATAGE"
  fi
}

# Version majeure d'Emacs donnée par l'exécutable $1, ou 0.
version_emacs() {
  local sortie
  sortie="$("$1" --version 2>/dev/null)" || true
  sortie="$(printf '%s\n' "$sortie" | sed -nE '1s/^GNU Emacs ([0-9]+).*/\1/p')"
  echo "${sortie:-0}"
}

verifier_version_emacs() {
  local exe="$1" v
  v="$(version_emacs "$exe")"
  if [ "$v" -lt "$EMACS_MIN" ]; then
    echec "Emacs $v détecté ; MetalEmacs requiert Emacs $EMACS_MIN ou plus récent.
  $2"
  fi
  ok "Emacs $v"
}

cloner_depot() {
  info "Dépôt MetalEmacs"
  command -v git >/dev/null || echec "git est introuvable."

  if [ -d "$CIBLE/.git" ] &&
     git -C "$CIBLE" remote get-url origin 2>/dev/null | grep -qi 'JacquesLadouceur/metalemacs'; then
    ok "Déjà cloné dans $CIBLE — mise à jour"
    git -C "$CIBLE" pull --ff-only ||
      avert "Mise à jour impossible (modifications locales ?) : utilisez M-x metal-mise-a-jour-github dans Emacs."
  else
    mettre_de_cote "$CIBLE"
    git clone "$DEPOT" "$CIBLE"
    ok "Cloné dans $CIBLE"
  fi

  # Ces fichiers ont priorité sur ~/.emacs.d/init.el : Emacs ignorerait
  # MetalEmacs s'ils restaient en place.
  mettre_de_cote "$HOME/.emacs"
  mettre_de_cote "$HOME/.emacs.el"
}

# ─── macOS ──────────────────────────────────────────────────────────────

trouver_brew() {
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$b" ]; then echo "$b"; return 0; fi
  done
  return 1
}

fichier_profil_shell() {
  case "$(basename "${SHELL:-zsh}")" in
    bash) echo "$HOME/.bash_profile" ;;
    *)    echo "$HOME/.zprofile" ;;
  esac
}

preparer_macos() {
  local version majeur brew profil ligne

  info "Système"
  version="$(sw_vers -productVersion)"
  majeur="${version%%.*}"
  [ "$majeur" -ge 13 ] ||
    echec "macOS $version : MetalEmacs requiert macOS 13 (Ventura) ou plus récent."
  ok "macOS $version ($(uname -m))"

  # Command Line Tools (fournissent git).  L'installateur de Homebrew les
  # installe lui-même ; on ne s'en occupe que si Homebrew est déjà là.
  info "Command Line Tools et Homebrew"
  if ! brew="$(trouver_brew)"; then
    avert "Homebrew absent : installation (mot de passe administrateur demandé)."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    brew="$(trouver_brew)" || echec "Homebrew introuvable après son installation."
  fi
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    echec "Les Command Line Tools sont absents. Terminez leur installation
  dans la fenêtre qui vient de s'ouvrir, puis relancez ce script."
  fi
  ok "Command Line Tools"
  ok "Homebrew ($brew)"

  # Homebrew dans le PATH : pour cette session et pour les suivantes.
  eval "$("$brew" shellenv)"
  profil="$(fichier_profil_shell)"
  ligne="eval \"\$($brew shellenv)\""
  if ! grep -qsF "$ligne" "$profil"; then
    printf '\n# Homebrew — ajouté par MetalEmacs\n%s\n' "$ligne" >> "$profil"
    ok "Homebrew ajouté au PATH dans $(basename "$profil")"
  fi

  info "Emacs"
  if brew list --cask emacs-plus-app >/dev/null 2>&1; then
    ok "emacs-plus-app déjà installé"
  else
    # Le cask pose Emacs.app ET « Emacs Client.app » : Homebrew refuse
    # d'écraser l'une ou l'autre (restes d'une installation antérieure).
    local app restes=()
    for app in "/Applications/Emacs.app" "/Applications/Emacs Client.app"; do
      [ -e "$app" ] && restes+=("$app")
    done
    if [ "${#restes[@]}" -gt 0 ]; then
      printf '  %s\n' "${restes[@]}"
      echec "Ces applications, installées hors Homebrew ou restes d'une installation
  antérieure, empêchent l'installation d'Emacs. Mettez-les à la corbeille,
  puis relancez ce script."
    fi
    brew tap d12frosted/emacs-plus
    # Homebrew 6+ exige d'approuver les dépôts tiers ; sans effet avant.
    brew trust d12frosted/emacs-plus >/dev/null 2>&1 || true
    HOMEBREW_NO_ASK=1 brew install --cask emacs-plus-app
  fi
  verifier_version_emacs /Applications/Emacs.app/Contents/MacOS/Emacs \
    "Mettez Emacs à jour : brew upgrade --cask emacs-plus-app"
}

# ─── Linux / ChromeOS (Debian, Ubuntu) ──────────────────────────────────

preparer_linux() {
  local nom id codename id_like

  info "Système"
  [ -r /etc/os-release ] || echec "Distribution Linux non reconnue (/etc/os-release absent)."
  nom="$(. /etc/os-release; echo "${PRETTY_NAME:-inconnue}")"
  id="$(. /etc/os-release; echo "${ID:-}")"
  id_like="$(. /etc/os-release; echo "${ID_LIKE:-}")"
  codename="$(. /etc/os-release; echo "${VERSION_CODENAME:-}")"
  case " $id $id_like " in
    *" debian "*|*" ubuntu "*) ok "$nom" ;;
    *) echec "Seules Debian et Ubuntu sont prises en charge (détecté : $nom)." ;;
  esac
  command -v sudo >/dev/null || echec "sudo est introuvable."

  info "Mise à jour du système (mot de passe demandé par sudo)"
  sudo apt-get update
  sudo apt-get upgrade -y

  info "Emacs"
  if [ "$id" = debian ] && [ "$codename" = bookworm ]; then
    # Debian 12 n'offre qu'Emacs 28 : passer par les backports.
    if [ ! -f /etc/apt/sources.list.d/backports.list ]; then
      echo "deb http://deb.debian.org/debian bookworm-backports main" |
        sudo tee /etc/apt/sources.list.d/backports.list >/dev/null
      sudo apt-get update
    fi
    sudo apt-get install -y -t bookworm-backports emacs
  else
    sudo apt-get install -y emacs
  fi
  verifier_version_emacs emacs \
    "Passez à Debian 13 ou Ubuntu 24.04+ (ou : sudo snap install emacs --classic)."

  info "Prérequis (git, polices, outils de compilation pour pdf-tools)"
  sudo apt-get install -y git curl \
    fonts-noto fonts-firacode fonts-hack \
    build-essential libpng-dev zlib1g-dev \
    libpoppler-glib-dev libpoppler-private-dev
  ok "Prérequis installés"
}

# ─── Programme principal ────────────────────────────────────────────────

[ "$(id -u)" -ne 0 ] || echec "Ne lancez pas ce script avec sudo ni en tant que root."

case "$(uname -s)" in
  Darwin) preparer_macos ;;
  Linux)  preparer_linux ;;
  *)      echec "Système non pris en charge : $(uname -s). Sous Windows, utilisez install.ps1." ;;
esac

cloner_depot

info "Installation terminée"
cat <<EOF

  1. Lancez Emacs (sous macOS : Applications ▸ Emacs).
     Le premier démarrage télécharge les paquets : 5 à 15 minutes.
  2. Ouvrez ensuite l'Assistant pour installer les outils voulus
     (Miniconda, SWI-Prolog, Quarto, pdf-tools, agents IA…).
EOF

if [ "$(uname -s)" = Darwin ]; then
  echo "  Ouvrez un nouvel onglet du Terminal pour que le PATH de Homebrew s'applique."
fi
if [ -e /dev/.cros_milestone ] || [ "$(hostname)" = penguin ]; then
  cat <<EOF

  Chromebook : dans Paramètres ▸ Appareil ▸ Clavier, cochez « Traiter les
  touches de la rangée supérieure comme touches de fonction » et remappez
  Lanceur sur Ctrl.
EOF
fi
echo
