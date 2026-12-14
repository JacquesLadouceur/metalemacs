#!/usr/bin/env bash
# uninstall.sh — Désinstallation complète de MetalEmacs
# macOS et Linux/ChromeOS (Debian/Ubuntu)
#
# Usage, dans le Terminal (Emacs fermé) :
#
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/uninstall.sh)"
#
# Options (après « desinstaller » qui tient lieu de $0 avec bash -c) :
#
#   bash -c "$(curl -fsSL …/uninstall.sh)" desinstaller --tout
#   bash -c "$(curl -fsSL …/uninstall.sh)" desinstaller --tout --avec-gestionnaire
#
#   --tout               répond « oui » aux étapes 1 à 4, sans questions
#   --avec-gestionnaire  retire aussi Homebrew (macOS) — jamais implicite :
#                        Homebrew sert sans doute à bien d'autres logiciels
#
# Étapes, chacune confirmée séparément :
#   1. MetalEmacs : ~/.emacs.d (données personnelles archivées d'abord) et
#      les lignes ajoutées aux fichiers du shell
#   2. Outils installés par l'Assistant (Miniconda, Quarto, SWI-Prolog,
#      Poppler, Node.js, CLI des agents IA…)
#   3. Comptes et réglages des agents IA (~/.claude, ~/.codex…)
#   4. Emacs et les prérequis posés par install.sh
#   5. Homebrew (macOS, seulement avec --avec-gestionnaire ou sur demande)
#
# Jamais touché : ~/Documents/MetalEmacs (signets, profils personnels…),
# les Command Line Tools d'Apple, git et curl.

set -uo pipefail

TOUT=0
AVEC_GESTIONNAIRE=0
for arg in "$@"; do
  case "$arg" in
    --tout) TOUT=1 ;;
    --avec-gestionnaire) AVEC_GESTIONNAIRE=1 ;;
    *) printf 'Option inconnue : %s\n' "$arg" >&2; exit 2 ;;
  esac
done

TILDE="~"
CIBLE="$HOME/.emacs.d"
HORODATAGE="$(date +%Y%m%d-%H%M%S)"
SYSTEME="$(uname -s)"
RESTES=()   # ce qui n'a pu être retiré, résumé à la fin

# ─── Affichage et dialogue ──────────────────────────────────────────────

info()   { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
ok()     { printf '  \033[32m✓\033[0m %s\n' "$*"; }
avert()  { printf '  \033[33m⚠\033[0m %s\n' "$*"; }
echec()  { printf '\n\033[1;31m✗ %s\033[0m\n\n' "$*" >&2; exit 1; }
reste()  { avert "$*"; RESTES+=("$*"); }

# confirmer QUESTION [o|n] — o/n par défaut ; --tout répond oui.
confirmer() {
  local question="$1" defaut="${2:-n}" invite rep
  if [ "$TOUT" -eq 1 ]; then return 0; fi
  if [ "$defaut" = o ]; then invite="[O/n]"; else invite="[o/N]"; fi
  printf '\n  %s %s ' "$question" "$invite"
  read -r rep </dev/tty || rep=""
  rep="${rep:-$defaut}"
  case "$rep" in [oOyY]*) return 0 ;; *) return 1 ;; esac
}

# ─── Utilitaires ────────────────────────────────────────────────────────

supprimer() {   # supprime des chemins, avec sudo au besoin
  local p
  for p in "$@"; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    if rm -rf "$p" 2>/dev/null || sudo rm -rf "$p"; then
      ok "Supprimé : ${p/#$HOME/$TILDE}"
    else
      reste "Impossible de supprimer ${p/#$HOME/$TILDE}"
    fi
  done
}

sauvegarder_rc() {
  local f="$1"
  [ -f "$f.avant-desinstallation-$HORODATAGE" ] ||
    cp "$f" "$f.avant-desinstallation-$HORODATAGE"
}

# Réécrit F sans toucher à ses droits ni à un éventuel lien symbolique.
reecrire() {
  local f="$1" tmp
  tmp="$(mktemp)"
  cat > "$tmp"
  cat "$tmp" > "$f"
  rm -f "$tmp"
}

# Retire de F la ligne MARQUEUR et la ligne qui la suit.
retirer_bloc() {
  local f="$1" marqueur="$2"
  [ -f "$f" ] && grep -qF "$marqueur" "$f" || return 0
  sauvegarder_rc "$f"
  awk -v m="$marqueur" 'index($0, m) == 1 { saute = 1; next }
                        saute { saute = 0; next } { print }' "$f" | reecrire "$f"
  ok "Lignes MetalEmacs retirées de ${f/#$HOME/$TILDE}"
}

# Retire de F le bloc « conda initialize » écrit par conda init.
retirer_conda_init() {
  local f="$1"
  [ -f "$f" ] && grep -q '^# >>> conda initialize >>>' "$f" || return 0
  sauvegarder_rc "$f"
  awk '/^# >>> conda initialize >>>/ { s = 1 }
       !s { print }
       /^# <<< conda initialize <<</ { s = 0 }' "$f" | reecrire "$f"
  ok "Bloc conda retiré de ${f/#$HOME/$TILDE}"
}

FICHIERS_SHELL=("$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.zshenv"
                "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile"
                "$HOME/.config/fish/config.fish")

emacs_actif() {
  pgrep -x Emacs >/dev/null 2>&1 || pgrep -x emacs >/dev/null 2>&1 ||
    pgrep -f 'Emacs.app/Contents/MacOS' >/dev/null 2>&1
}

# ─── Gestionnaires de paquets ───────────────────────────────────────────

BREW=""
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [ -x "$b" ] && { BREW="$b"; break; }
done

brew_present() {  # nom → « cask », « formule » ou rien
  [ -n "$BREW" ] || return 1
  if "$BREW" list --cask "$1" >/dev/null 2>&1; then echo cask
  elif "$BREW" list --formula "$1" >/dev/null 2>&1; then echo formule
  else return 1; fi
}

brew_retirer() {
  local nom genre
  for nom in "$@"; do
    genre="$(brew_present "$nom")" || continue
    if [ "$genre" = cask ]; then
      "$BREW" uninstall --cask --zap --force "$nom" && ok "$nom retiré (Homebrew)" ||
        reste "$nom : échec de brew uninstall --cask"
    else
      # Sans --ignore-dependencies : Homebrew refuse si un autre logiciel
      # en dépend, ce qui est précisément la protection voulue.
      "$BREW" uninstall --formula "$nom" && ok "$nom retiré (Homebrew)" ||
        reste "$nom conservé : un autre logiciel en dépend (brew uses --installed $nom)"
    fi
  done
}

apt_installes() {  # filtre les paquets réellement installés
  local p
  for p in "$@"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' && echo "$p"
  done
}

apt_retirer() {
  local paquets
  mapfile -t paquets < <(apt_installes "$@")
  [ "${#paquets[@]}" -gt 0 ] || { ok "Aucun paquet à retirer"; return 0; }
  # Pas de -y : apt ne demande confirmation que s'il doit retirer AUTRE
  # chose que les paquets nommés, et c'est alors à l'utilisateur de juger.
  sudo apt-get purge "${paquets[@]}" && ok "Retirés : ${paquets[*]}" ||
    reste "apt purge interrompu : ${paquets[*]}"
}

# ─── Inventaires ────────────────────────────────────────────────────────

AGENTS_NPM=("@anthropic-ai/claude-code" "@openai/codex")
OUTILS_BREW=(claude-code codex swi-prolog poppler ghostscript ripgrep ffmpeg
             drawio quarto miniconda autoconf automake pkg-config node)
OUTILS_APT=(swi-prolog ghostscript poppler-utils libpoppler-dev autoconf automake
            ripgrep ffmpeg draw.io quarto nodejs npm)
EMACS_BREW=(emacs-plus-app emacs-plus emacs-plus@29 emacs-plus@30 emacs-plus@31
            emacs emacs-mac emacs-app)
EMACS_APT=(emacs emacs-gtk emacs-pgtk emacs-nox emacs-lucid emacs-el
           emacs-common emacs-bin-common)
PREREQUIS_APT=(fonts-noto fonts-firacode fonts-hack build-essential
               libpng-dev zlib1g-dev libpoppler-glib-dev libpoppler-private-dev)
REGLAGES_AGENTS=("$HOME/.claude" "$HOME/.claude.json" "$HOME/.codex"
                 "$HOME/.gemini/antigravity-cli" "$HOME/.config/antigravity")

lister() {  # affiche une liste à puces, si non vide
  local x
  for x in "$@"; do printf '      • %s\n' "${x/#$HOME/$TILDE}"; done
}

# ─── Étape 1 : MetalEmacs ───────────────────────────────────────────────

archiver_donnees() {
  local dest_dir dest liste
  dest_dir="$HOME/Documents/MetalEmacs"
  [ -d "$dest_dir" ] || dest_dir="$HOME"
  dest="$dest_dir/sauvegarde-emacs.d-$HORODATAGE.tar.gz"
  liste="$(mktemp)"

  # Données personnelles = fichiers absents du dépôt ou modifiés localement
  # (corbeille, notes, calendriers, secrétaire, préférences…), hors caches.
  if [ -d "$CIBLE/.git" ]; then
    { git -C "$CIBLE" -c core.quotepath=false ls-files --others; git -C "$CIBLE" -c core.quotepath=false ls-files --modified; } |
      grep -vE '^(straight|eln-cache|auto-save-list|auto-saves|backups|var|url|transient|zip|org-persist|elpa|icones/twemoji)/' |
      grep -vE '(\.elc|\.eln|~)$' | sort -u > "$liste"
  else
    (cd "$CIBLE" && find . -type f) |
      grep -vE '^\./(straight|eln-cache|elpa)/' > "$liste"
  fi

  if [ ! -s "$liste" ]; then
    ok "Aucune donnée personnelle à archiver"
  elif tar -czf "$dest" -C "$CIBLE" -T "$liste"; then
    ok "Données personnelles archivées : ${dest/#$HOME/$TILDE} ($(wc -l < "$liste" | tr -d ' ') fichiers)"
  else
    rm -f "$liste"
    echec "Archivage impossible : ~/.emacs.d n'a PAS été supprimé."
  fi
  rm -f "$liste"
}

etape_metalemacs() {
  info "1. MetalEmacs"
  if [ ! -d "$CIBLE" ]; then
    ok "~/.emacs.d absent"
  else
    echo "      ~/.emacs.d sera supprimé ; vos fichiers personnels qui s'y trouvent"
    echo "      (corbeille, notes, calendriers, préférences…) seront d'abord archivés."
    if confirmer "Supprimer MetalEmacs (~/.emacs.d) ?" o; then
      archiver_donnees
      supprimer "$CIBLE"
      # Sauvegardes laissées par install.sh
      supprimer "$HOME"/.emacs.d.sauvegarde-*
    fi
  fi
  local f
  for f in "${FICHIERS_SHELL[@]}"; do
    retirer_bloc "$f" "# MetalEmacs — PATH (bloc géré par l'Assistant"
    retirer_bloc "$f" "# Added by MetalEmacs Assistant for npm user prefix"
  done
  [ "$SYSTEME" = Darwin ] && supprimer "$HOME/Library/Preferences/org.gnu.Emacs.plist"
  ok "~/Documents/MetalEmacs est conservé (signets, profils personnels…)"
}

# ─── Étape 2 : outils de l'Assistant ────────────────────────────────────

etape_outils() {
  info "2. Outils installés par l'Assistant"
  local presents=() n p

  if command -v npm >/dev/null; then
    for p in "${AGENTS_NPM[@]}"; do
      npm ls -g --depth=0 "$p" >/dev/null 2>&1 && presents+=("$p (npm)")
    done
  fi
  [ -e "$HOME/.local/bin/agy" ] && presents+=("agy (Antigravity)")
  if [ "$SYSTEME" = Darwin ]; then
    for n in "${OUTILS_BREW[@]}"; do brew_present "$n" >/dev/null && presents+=("$n (Homebrew)"); done
    [ -d /Applications/SWI-Prolog.app ] && presents+=("/Applications/SWI-Prolog.app")
    [ -d /Applications/quarto ] && presents+=("Quarto (.pkg)")
    [ -x /usr/local/bin/node ] && ! brew_present node >/dev/null && presents+=("Node.js (.pkg)")
  else
    for n in $(apt_installes "${OUTILS_APT[@]}"); do presents+=("$n (apt)"); done
  fi
  for p in "$HOME/miniconda3" "$HOME/anaconda3" "$HOME/.npm-global"; do
    [ -d "$p" ] && presents+=("$p")
  done

  if [ "${#presents[@]}" -eq 0 ]; then ok "Aucun outil à retirer"; return; fi
  echo "      Seront retirés (Homebrew et apt refusent d'eux-mêmes un paquet"
  echo "      dont un autre logiciel dépend) :"
  lister "${presents[@]}"
  confirmer "Retirer ces outils ?" o || return

  # Les CLI npm d'abord : il faut encore npm pour les retirer.
  if command -v npm >/dev/null; then
    for p in "${AGENTS_NPM[@]}"; do
      if npm ls -g --depth=0 "$p" >/dev/null 2>&1; then
        { npm uninstall -g "$p" >/dev/null 2>&1 || sudo npm uninstall -g "$p" >/dev/null; } &&
          ok "$p retiré (npm)" || reste "$p : échec de npm uninstall -g"
      fi
    done
  fi
  supprimer "$HOME/.local/bin/agy"

  if [ "$SYSTEME" = Darwin ]; then
    brew_retirer "${OUTILS_BREW[@]}"
    [ -n "$BREW" ] && "$BREW" autoremove >/dev/null 2>&1
    supprimer /Applications/SWI-Prolog.app
    if [ -d /Applications/quarto ]; then
      supprimer /Applications/quarto /usr/local/bin/quarto
      sudo pkgutil --forget org.rstudio.quarto >/dev/null 2>&1 &&
        ok "Reçu pkgutil de Quarto oublié"
    fi
    if [ -x /usr/local/bin/node ] && ! brew_present node >/dev/null; then
      supprimer /usr/local/bin/node /usr/local/bin/npm /usr/local/bin/npx \
        /usr/local/include/node /usr/local/lib/node_modules \
        /usr/local/share/man/man1/node.1 /usr/local/share/doc/node
    fi
  else
    apt_retirer "${OUTILS_APT[@]}"
  fi

  # Miniconda (installateur .sh) et ses traces
  supprimer "$HOME/miniconda3" "$HOME/anaconda3" "$HOME/.conda" "$HOME/.condarc"
  local f
  for f in "${FICHIERS_SHELL[@]}"; do retirer_conda_init "$f"; done

  # Préfixe npm utilisateur
  supprimer "$HOME/.npm-global"
  if [ -f "$HOME/.npmrc" ] && grep -q 'npm-global' "$HOME/.npmrc"; then
    sauvegarder_rc "$HOME/.npmrc"
    grep -v 'npm-global' "$HOME/.npmrc" | reecrire "$HOME/.npmrc"
    ok "Préfixe npm retiré de ~/.npmrc"
  fi
}

# ─── Étape 3 : comptes et réglages des agents IA ────────────────────────

etape_agents() {
  info "3. Comptes et réglages des agents IA"
  local presents=() p
  for p in "${REGLAGES_AGENTS[@]}"; do [ -e "$p" ] && presents+=("$p"); done
  if [ "${#presents[@]}" -eq 0 ]; then ok "Rien à retirer"; return; fi
  echo "      Déconnecte les agents et efface leurs réglages et historiques,"
  echo "      y compris pour un usage hors de MetalEmacs :"
  lister "${presents[@]}"
  confirmer "Supprimer ces dossiers ?" n || return
  supprimer "${presents[@]}"
  rmdir "$HOME/.gemini" 2>/dev/null || true
}

# ─── Étape 4 : Emacs et prérequis ───────────────────────────────────────

etape_emacs() {
  info "4. Emacs et prérequis posés par install.sh"
  if [ "$SYSTEME" = Darwin ]; then
    # Toutes les voies d'installation courantes, pas seulement celle
    # d'install.sh : un Emacs posé autrement doit partir aussi.
    local presents=() n hors_brew=0
    for n in "${EMACS_BREW[@]}"; do
      brew_present "$n" >/dev/null && presents+=("$n (Homebrew)")
    done
    if [ -d /Applications/Emacs.app ] && [ "${#presents[@]}" -eq 0 ]; then
      hors_brew=1
      presents+=("/Applications/Emacs.app (installé hors Homebrew)")
    fi
    if [ -e "/Applications/Emacs Client.app" ] && [ "${#presents[@]}" -eq 0 ]; then
      presents+=("/Applications/Emacs Client.app (reste d'une installation antérieure)")
    fi
    if [ "${#presents[@]}" -eq 0 ]; then ok "Emacs absent"; return; fi
    lister "${presents[@]}"
    confirmer "Retirer Emacs ?" o || return
    brew_retirer "${EMACS_BREW[@]}"
    [ "$hors_brew" -eq 1 ] && supprimer /Applications/Emacs.app
    # Reste possible d'un cask emacs-plus-app retiré incomplètement
    brew_present emacs-plus-app >/dev/null || supprimer "/Applications/Emacs Client.app"
    [ -n "$BREW" ] && "$BREW" untap d12frosted/emacs-plus >/dev/null 2>&1 &&
      ok "Dépôt d12frosted/emacs-plus retiré"
    supprimer "$HOME/Library/Caches/org.gnu.Emacs" \
      "$HOME/Library/Saved Application State/org.gnu.Emacs.savedState"
    [ -d /Applications/Emacs.app ] && reste "/Applications/Emacs.app est toujours présent"
  else
    local presents=()
    mapfile -t presents < <(apt_installes "${EMACS_APT[@]}" "${PREREQUIS_APT[@]}")
    if [ "${#presents[@]}" -eq 0 ]; then ok "Rien à retirer"; return; fi
    echo "      Paquets installés (git et curl sont conservés) :"
    lister "${presents[@]}"
    confirmer "Retirer ces paquets ?" o || return
    apt_retirer "${presents[@]}"
    local bp=/etc/apt/sources.list.d/backports.list
    if [ -f "$bp" ] && [ "$(cat "$bp")" = "deb http://deb.debian.org/debian bookworm-backports main" ]; then
      sudo rm -f "$bp" && sudo apt-get update -qq && ok "Dépôt bookworm-backports retiré"
    fi
    sudo apt-get autoremove --purge
  fi
}

# ─── Étape 5 : Homebrew ─────────────────────────────────────────────────

etape_gestionnaire() {
  [ "$SYSTEME" = Darwin ] && [ -n "$BREW" ] || return 0
  info "5. Homebrew"
  local n
  n="$("$BREW" list --formula 2>/dev/null | wc -l | tr -d ' ')"
  echo "      Homebrew gère encore $n formule(s) et $("$BREW" list --cask 2>/dev/null | wc -l | tr -d ' ') cask(s) :"
  echo "      les retirer TOUS est le prix de sa désinstallation."
  if [ "$AVEC_GESTIONNAIRE" -eq 1 ]; then
    :   # demandé explicitement sur la ligne de commande
  else
    local sauve="$TOUT"; TOUT=0
    confirmer "Désinstaller Homebrew et tout ce qu'il gère ?" n || { TOUT="$sauve"; ok "Homebrew conservé"; return; }
    TOUT="$sauve"
  fi
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/uninstall.sh)" ||
    { reste "Désinstallation de Homebrew interrompue"; return; }
  local f
  for f in "${FICHIERS_SHELL[@]}"; do
    retirer_bloc "$f" "# Homebrew — ajouté par MetalEmacs"
  done
}

# ─── Programme principal ────────────────────────────────────────────────

[ "$(id -u)" -ne 0 ] || echec "Ne lancez pas ce script avec sudo ni en tant que root."
case "$SYSTEME" in
  Darwin) ;;
  Linux) command -v dpkg-query >/dev/null || echec "Seules Debian et Ubuntu sont prises en charge." ;;
  *) echec "Système non pris en charge : $SYSTEME. Sous Windows, utilisez uninstall.ps1." ;;
esac
emacs_actif && echec "Emacs est ouvert : quittez-le, puis relancez ce script."

printf '\n\033[1mDésinstallation de MetalEmacs\033[0m\n'
[ "$TOUT" -eq 1 ] && echo "  Mode --tout : aucune question avant l'étape Homebrew."

etape_metalemacs
etape_outils
etape_agents
etape_emacs
etape_gestionnaire

info "Désinstallation terminée"
if [ "${#RESTES[@]}" -gt 0 ]; then
  echo "  Reste à régler à la main :"
  lister "${RESTES[@]}"
fi
echo "  Fermez ce terminal et ouvrez-en un nouveau pour que le PATH soit à jour."
echo "  Les copies des fichiers du shell modifiés portent le suffixe"
echo "  .avant-desinstallation-$HORODATAGE."
echo
