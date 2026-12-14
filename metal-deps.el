;;; metal-deps.el --- Installation des dépendances externes pour MetalEmacs -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 4.0

;;; Commentaire:
;; Ce module gère l'installation automatique des dépendances externes
;; pour MetalEmacs : Git (winget ou Scoop), Xcode CLI (macOS), HOME (Windows),
;; Homebrew/Scoop/apt, Miniconda, Quarto, SWI-Prolog, MiKTeX, Poppler,
;; pdf-tools, draw.io Desktop et ripgrep.
;; Supporte macOS, Windows et Linux (Chromebook/Debian/Ubuntu).
;;
;; Version 3.3 : Ajout de draw.io Desktop (macOS/Windows/Linux)
;;
;; Version 3.4 : Correction automatique des permissions pdf-tools sur Linux/Chromebook
;; Version 3.5 : draw.io Linux — boutons Télécharger/Installer séparés avec sélecteur .deb
;; Version 3.6 : File d'attente séquentielle pour installations asynchrones
;;               installer-logiciels dynamique (catégorie logiciels complète)
;;               Rafraîchissement intelligent de l'interface (sentinelle)
;; Version 3.7 : Ajout de ripgrep (rg) — moteur de recherche récursive rapide,
;;               requis par deadgrep pour la recherche interactive dans Emacs
;; Version 3.9 : Consoles unifiées (`metal-console-nom' / `metal-console-lancer')
;;               — nommage commun, sortie rafraîchie en temps réel, et
;;               fenêtre dédiée qui s'efface avec son tampon.
;;               Premier démarrage automatique de MSYS2 (trousseau pacman).
;; Version 3.8 : Seuil macOS « moderne » (>= 14, Sonoma) pour la chaîne PDF
;;               et Node.js.  Au-delà, Homebrew fournit des bottles fiables
;;               (Intel comme Apple Silicon) : Poppler/pdf-tools sont offerts
;;               et Node.js s'installe via Homebrew.  En dessous, ces binaires
;;               se compileraient depuis la source : Poppler/pdf-tools sont
;;               masqués (repli sur le visionneur intégré doc-view) et Node.js
;;               passe par l'installeur .pkg.  Critère désormais fondé sur la
;;               version de macOS plutôt que sur l'architecture.
;;               SWI-Prolog : sur Mac < 14, installeur officiel .dmg
;;               (universel, macOS 10.15+) au lieu de Homebrew.  ripgrep
;;               n'est pas offert sur Mac < 14.
;;               Ghostscript : proposé sur Mac < 14 comme moteur de rendu
;;               de doc-view (sans lui, doc-view affiche le PDF en texte
;;               brut au lieu des pages).  Sur Mac < 14, installé via le
;;               .pkg autonome officiel (Koch/MacTeX), Homebrew étant Tier 3
;;               sur ces systèmes (compilation depuis la source).
;; Version 4.0 : Fin des invites `sudo' dans les tampons de console.  Un
;;               tampon Emacs n'offre pas de tty : `sudo' ne peut donc pas
;;               y désactiver l'écho (mot de passe affiché en clair) ni y
;;               lire la saisie (installation bloquée).  Trois réponses,
;;               selon le cas :
;;                 — Quarto sur macOS : le cask Homebrew est conservé mais
;;                   lancé dans Terminal.app, car sa stanza `pkg' fait
;;                   appeler `sudo installer' par brew.  `reinstall' au
;;                   lieu d'`install' quand le cask est enregistré sans
;;                   exécutable (dossier supprimé à la main).  Sans
;;                   Homebrew, repli sur le .pkg de la release GitHub
;;                   (version `metal-deps-quarto-version'), ouvert par
;;                   `open -W' — authentification par dialogue système.
;;                 — Miniconda sur macOS : script officiel dans ~/miniconda3
;;                   au lieu du cask, qui passait lui aussi par `sudo'.
;;                 — Homebrew et `quarto uninstall' : lancés dans Terminal.app
;;                   via `metal-deps--lancer-dans-terminal', seule voie pour
;;                   une authentification interactive légitime.
;;               Garde-fou central : `metal-console-lancer' refuse toute
;;               commande contenant `sudo' — elle est amorcée en amont sur
;;               Linux, et redirigée vers Terminal.app sur macOS.  Le cas
;;               s'applique aussi aux désinstallations : « brew uninstall
;;               --cask » appelle sudo pour retirer le reçu pkgutil.
;; Version 4.1 : PATH du shell sous macOS.  Deux PATH coexistent et se
;;               corrigeaient jusqu'ici séparément : celui d'Emacs (traité
;;               par `metal-deps--ajouter-au-path') et celui du shell
;;               interactif, écrit dans ~/.zshrc.  L'installeur
;;               d'Antigravity dépose `agy' dans ~/.local/bin et ajoute sa
;;               ligne de PATH à ~/.bashrc, que zsh — shell par défaut de
;;               macOS depuis Catalina — ne lit jamais : d'où le
;;               « agy: command not found » dans Terminal.app alors que le
;;               binaire est bien installé.  L'Assistant vérifie désormais
;;               la déclaration des dossiers d'installation utilisateur
;;               dans les fichiers de démarrage RÉELLEMENT lus par le shell
;;               de l'utilisateur, et propose « Corriger ».  Côté Emacs,
;;               ~/.local/bin est ajouté dès le chargement plutôt qu'au
;;               premier rendu de l'Assistant.
;; Version 4.2 : Consoles interactives.  Un tampon de console ordinaire
;;               n'offrait aucune voie d'entrée : quand un installateur
;;               posait une question (« Do you want to proceed? [Y/n] »
;;               de Homebrew), la frappe de « y » était traitée comme une
;;               commande d'édition dans un tampon en lecture seule, et
;;               l'installation restait bloquée sur son invite.  Le cas
;;               était déjà connu pour Node.js, où il avait été réglé
;;               localement par `compile' avec COMINT = t ; la réponse est
;;               désormais centrale : `metal-console-lancer' met le tampon
;;               en `comint-mode', ce dont héritent tous les installateurs
;;               qui passent par lui (SWI-Prolog, Poppler, Ghostscript,
;;               Quarto, Scoop, ripgrep, draw.io…).  En complément, les
;;               commandes Homebrew sont lancées avec `NONINTERACTIVE=1'
;;               et `HOMEBREW_ASK=' vidée, pour que l'invite ne se
;;               présente pas du tout.
;;               Deux appels qui passaient par `metal-console-brancher'
;;               rejoignent `metal-console-lancer', leur commande pouvant
;;               poser une question : « brew install ripgrep » sur macOS
;;               et « scoop install miktex » sur Windows.  Leur sentinelle
;;               propre chaîne désormais `metal-console--sentinelle'.
;;               La sélection de la fenêtre est extraite dans
;;               `metal-console--selectionner-plus-tard', appelée aussi
;;               par les six lancements via `compile' (Node.js et agents
;;               IA), déjà en comint mais dont la fenêtre n'était
;;               qu'affichée.  Elle s'abstient si un minibuffer est actif
;;               ou si une installation séquentielle est en cours.
;;
;; Commandes principales :
;;   M-x metal-deps-afficher-etat     - Interface graphique avec boutons
;;   M-x metal-deps-verifier-path     - Diagnostic du PATH (macOS/Linux)
;;   M-x metal-deps-installer-logiciels   - Installe tous les logiciels
;;   M-x metal-deps-installer-tout    - Installe tous les composants

;;; Code:

(require 'cl-lib)
;; `string-join' / `string-empty-p' / `string-trim' : déjà utilisés
;; ailleurs dans ce fichier sans require explicite.  Sur Emacs 27
;; (Catalina) ils vivent encore dans subr-x seul.
(require 'subr-x)
(require 'widget)
(require 'url)
(require 'ansi-color)
;; `comint' fournit l'entrée clavier des consoles : sans lui, un
;; installateur qui pose une question reste bloqué sur son invite.
(require 'comint)
(eval-when-compile (require 'wid-edit))

;; Rendu des icônes : déléguer à `metal-icones' comme le font le tableau de
;; bord et les barres d'outils, pour un affichage couleur identique sur
;; macOS et Windows.  Sans lui, les emoji insérés bruts dépendent de la
;; fontset du système (monochrome sous Windows, boîte hexadécimale si
;; aucune fonte emoji n'est enregistrée).
(require 'metal-icones nil t)
;; Chargement souple : l'Assistant affiche l'état du serveur epdfinfo si le
;; module est disponible, et un repli explicite sinon.
(require 'metal-pdf-serveur nil t)

(declare-function metal-icone "metal-icones" (emoji &optional taille-px))
(declare-function metal-icones-precharger "metal-icones" (emojis &optional taille-px))
(declare-function metal-toolbar-emoji-size "metal-toolbar" ())
(defvar metal-icones-taille-defaut)

(defconst metal-deps--icones
  '("📋" "📦" "🎓" "📄" "👤" "🔑" "⏳")
  "Emoji affichés dans le buffer de l'Assistant.
Sert au préchargement : `metal-icones' télécharge les SVG de façon
SYNCHRONE au premier affichage, d'où l'intérêt de les demander en bloc.")

(defun metal-deps--icone-taille-px ()
  "Taille en pixels des icônes de l'Assistant.
Délègue à `metal-toolbar-emoji-px', qui dérive la taille de la hauteur de
caractère du cadre : icônes et libellés restent ainsi proportionnés quelle
que soit la taille de police.  La résolution est faite à l'appel et non au
chargement : `metal-toolbar' est chargé bien après `metal-deps'."
  (cond
   ;; Source unique : la même conversion que la barre d'outils, dérivée de
   ;; `frame-char-height'.  Une constante fixe donnait aux icônes une taille
   ;; indépendante de la police, d'où des images minuscules à côté de
   ;; libellés géants sur les postes à grande police.
   ((fboundp 'metal-toolbar-emoji-px) (metal-toolbar-emoji-px))
   ((fboundp 'metal-icones-taille) (metal-icones-taille))
   (t 20)))

(defun metal-deps--icone (emoji)
  "Retourner EMOJI rendu en icône SVG couleur.
Repli sur le caractère brut si `metal-icones' est absent, désactivé, ou
si le SVG n'a pu être obtenu."
  (if (fboundp 'metal-icone)
      (metal-icone emoji (metal-deps--icone-taille-px))
    emoji))

;; Les commandes d'installation lancées via `compile' (ex. « brew install
;; node » sur macOS) émettent de la sortie colorée par séquences ANSI.
;; Le mode Compilation ne les interprète pas par défaut : sans ce filtre,
;; le buffer *Installation Node.js* affiche des codes bruts du type
;; « ^[[32m…^[[0m ».  On colorise donc la sortie de compilation.
;; `ansi-color-compilation-filter' existe depuis Emacs 28 ; on protège pour
;; les Emacs plus anciens (ex. sur macOS Catalina).
(when (fboundp 'ansi-color-compilation-filter)
  (add-hook 'compilation-filter-hook #'ansi-color-compilation-filter))

(defgroup metal-deps nil
  "Gestion des dépendances MetalEmacs."
  :group 'convenience)

(defcustom metal-deps-tampon-journal "*MetalEmacs Journal*"
  "Tampon pour les journaux d'installation."
  :type 'string)

(defcustom metal-deps--largeur-colonne-nom 22
  "Largeur cible (en colonnes d'affichage) pour la colonne « nom »
de l'Assistant.  Les boutons commencent à cette position, donnant un
alignement vertical propre.  Augmenter si certains noms sont tronqués
ou que les boutons commencent trop tôt sur des noms longs."
  :type 'integer
  :group 'metal-deps)

;;; ═══════════════════════════════════════════════════════════════════
;;; Détection du système
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--version-macos ()
  "Retourne (majeur mineur correctif) de macOS."
  (when (eq system-type 'darwin)
    (let* ((s (string-trim (shell-command-to-string "sw_vers -productVersion")))
           (parts (mapcar #'string-to-number (split-string s "\\."))))
      (pcase (length parts)
        (3 parts)
        (2 (append parts '(0)))
        (_ nil)))))

(defun metal-deps--macos-13-plus-p ()
  "Retourne t si macOS >= 13."
  (let ((v (metal-deps--version-macos)))
    (and v (>= (car v) 13))))

(defcustom metal-deps-macos-seuil-moderne 14
  "Version majeure de macOS à partir de laquelle MetalEmacs considère
le système comme « moderne ».  Au-delà (>=), Homebrew fournit des
bottles fiables — y compris sur Intel, qui retombe sur les bottles de
la version précédente — donc on offre toute la chaîne PDF (Poppler /
pdf-tools) et l'installation de Node.js via Homebrew.  En dessous, ces
binaires se compileraient depuis la source (lent, fragile) : on bascule
alors sur des solutions sans compilation (visionneur PDF intégré
`doc-view', installeur .pkg pour Node.js).

Le seuil par défaut (14 = Sonoma) correspond à la dernière version
officiellement supportée par Homebrew.  Ajuster ici si la politique
de support évolue."
  :type 'integer
  :group 'metal-deps)

(defun metal-deps--macos-moderne-p ()
  "Retourne t si macOS >= `metal-deps-macos-seuil-moderne'.
Sur les systèmes non-macOS, retourne nil (le concept ne s'applique pas)."
  (let ((v (metal-deps--version-macos)))
    (and v (>= (car v) metal-deps-macos-seuil-moderne))))

(defun metal-deps--apple-silicon-p ()
  "Retourne t si le Mac utilise Apple Silicon."
  (and (eq system-type 'darwin)
       (string-match-p "arm64" (shell-command-to-string "uname -m"))))

(defun metal-deps--nom-systeme ()
  "Retourne le nom du système pour affichage."
  (pcase system-type
    ('darwin
     (if (metal-deps--apple-silicon-p)
         "macOS (Apple Silicon)"
       "macOS (Intel)"))
    ('windows-nt "Windows")
    ('gnu/linux 
     (if (file-exists-p "/dev/.cros_milestone")
         "Linux (Chromebook)"
       "Linux (Debian/Ubuntu)"))
    (_ "Autre")))

;;; ═══════════════════════════════════════════════════════════════════
;;; Journalisation
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--journaliser (fmt &rest args)
  "Journalise un message avec FMT et ARGS."
  (with-current-buffer (get-buffer-create metal-deps-tampon-journal)
    (goto-char (point-max))
    (insert (format-time-string "[%H:%M:%S] ")
            (apply #'format fmt args) "\n")))



;;; ═══════════════════════════════════════════════════════════════════
;;; Cache de détection
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Le rendu de l'Assistant appelle `executable-find' et `file-exists-p'
;; des dizaines de fois : une fois par outil, une fois par agent du
;; catalogue, plus les tests d'authentification.  Sur macOS et Linux
;; c'est imperceptible ; sous Windows, non.
;;
;; Deux raisons se cumulent.  D'abord `executable-find' y essaie CHAQUE
;; suffixe de `exec-suffixes' (.exe, .com, .bat, .cmd…) dans CHAQUE
;; entrée de `exec-path' — et un PATH Windows garni de Scoop, MiKTeX,
;; conda, Git et MSYS2 en compte facilement trente.  Une seule recherche
;; infructueuse représente donc plus d'une centaine d'accès disque.
;; Ensuite, sur cette machine, HOME est dans un dossier synchronisé
;; (Synology Drive) : chaque accès traverse un pilote de filtre, ce qui
;; multiplie le coût unitaire.  Quelques dizaines de recherches
;; suffisent alors à faire des secondes.
;;
;; Trois mesures, par ordre d'effet :
;;   1. mémoïsation — les répétitions (`scoop' est cherché par la moitié
;;      des prédicats) ne coûtent plus qu'une fois ;
;;   2. persistance entre deux rendus — rouvrir l'Assistant ou cliquer
;;      un bouton ◯ ne relance aucune détection ;
;;   3. préchauffage à vide après le démarrage d'Emacs — le coût est
;;      payé pendant que l'utilisateur lit son écran d'accueil, pas
;;      quand il ouvre l'Assistant.
;;
;; Le cache est vidé dès que l'état du système a pu changer : bouton
;; « Rafraîchir », fin d'une installation, ajout au PATH de session.

(defvar metal-deps--cache-detection nil
  "Table de mémoïsation des détections, ou nil si le cache est froid.")

(defvar metal-deps--cache-chaud nil
  "Non-nil quand une détection complète a déjà été faite dans la session.")

(defun metal-deps--cache-vider ()
  "Invalide le cache de détection.
À appeler chaque fois que l'état du système a pu changer : fin
d'installation, rafraîchissement du PATH, clic « Rafraîchir »."
  (setq metal-deps--cache-detection nil
        metal-deps--cache-chaud nil))

(defun metal-deps--cache-table ()
  "Retourne la table de mémoïsation, en la créant au besoin."
  (or metal-deps--cache-detection
      (setq metal-deps--cache-detection (make-hash-table :test 'equal))))

(defun metal-deps--memo (cle calcul)
  "Retourne la valeur mémoïsée pour CLE, en appelant CALCUL au besoin.
Le marqueur `absent' distingue « pas encore calculé » d'un résultat nil
légitime — sans quoi toute détection négative serait recalculée à chaque
appel, c.-à-d. précisément les cas les plus coûteux."
  (let* ((table (metal-deps--cache-table))
         (v (gethash cle table 'metal-deps--absent)))
    (if (eq v 'metal-deps--absent)
        (puthash cle (funcall calcul) table)
      v)))

(defmacro metal-deps--avec-cache (&rest corps)
  "Évalue CORPS avec `executable-find' et `file-exists-p' mémoïsés.

Les définitions RÉELLES des deux fonctions sont capturées AVANT le
`cl-letf' et appelées par `funcall'.  C'est indispensable : une fonction
de remplacement qui invoquerait `executable-find' par son nom
s'appellerait elle-même, puisque c'est précisément ce nom que `cl-letf'
vient de rebinder — d'où une récursion infinie et un
« Lisp nesting exceeds max-lisp-eval-depth ».

Le rebinding est global le temps du corps : il touche donc aussi les
appels internes d'Emacs.  C'est voulu (l'essentiel du coût est dans les
`executable-find' des prédicats), et sans danger tant que le cache est
invalidé dès qu'une installation, un ajout au PATH ou un clic
« Rafraîchir » peut avoir changé l'état du disque."
  (declare (indent 0) (debug t))
  (let ((exec-reel (gensym "exec-reel-"))
        (fichier-reel (gensym "fichier-reel-")))
    `(let ((,exec-reel (symbol-function 'executable-find))
           (,fichier-reel (symbol-function 'file-exists-p)))
       (cl-letf (((symbol-function 'executable-find)
                  (lambda (commande &rest args)
                    (metal-deps--memo
                     (cons 'exec commande)
                     (lambda () (apply ,exec-reel commande args)))))
                 ((symbol-function 'file-exists-p)
                  (lambda (fichier)
                    (metal-deps--memo
                     (cons 'fichier fichier)
                     (lambda () (funcall ,fichier-reel fichier))))))
         ,@corps))))

(defun metal-deps-prechauffer ()
  "Exécute les détections à vide pour peupler le cache.
Appelée sur un timer d'inactivité après le démarrage d'Emacs : le coût
est payé hors du chemin critique, et la première ouverture de
l'Assistant devient instantanée."
  (interactive)
  (unless metal-deps--cache-chaud
    (metal-deps--avec-cache
      (dolist (outil metal-deps-outils)
        (let ((verif (plist-get outil :verifier))
              (cond-f (plist-get outil :condition)))
          (ignore-errors (when (functionp cond-f) (funcall cond-f)))
          (ignore-errors (when (functionp verif) (funcall verif)))))
      (dolist (entry (and (boundp 'metal-deps-agents-catalogue)
                          metal-deps-agents-catalogue))
        (ignore-errors (metal-deps--agent-cli-installee-p (cdr entry)))))
    (setq metal-deps--cache-chaud t)
    (metal-deps--journaliser "Cache de détection préchauffé")))

;; Préchauffage après le démarrage : 4 secondes d'inactivité suffisent à
;; laisser passer le rendu du tableau de bord et le chargement des
;; modules.  `run-with-idle-timer' sans répétition : une seule fois.
(run-with-idle-timer 4 nil #'metal-deps-prechauffer)

;;; ═══════════════════════════════════════════════════════════════════
;;; Consoles MetalEmacs
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Tout tampon qui reçoit la sortie d'un installateur ou d'un script
;; externe est une « console ».  Son nom n'est plus écrit en dur : il est
;; fabriqué par `metal-console-nom', ce qui permet à une règle UNIQUE de
;; `display-buffer-alist' (voir init.el) de toutes les router vers une
;; side-window dédiée du bas.  Tout installateur ajouté plus tard en
;; hérite sans retouche de l'init.
;;
;; La dédicace de cette fenêtre est ce qui la fait disparaître avec son
;; tampon.  Sans elle, fermer une console laisse la fenêtre en place et
;; Emacs y recycle `other-buffer' — typiquement l'Assistant, qui se
;; retrouve alors affiché dans deux fenêtres à la fois.
;;
;; `metal-console-lancer' remplace `async-shell-command' : même ordre
;; d'arguments, mais nom normalisé et filtre de processus qui force le
;; redisplay.  Sans ce filtre, la sortie s'accumule sans être affichée
;; tant qu'aucun événement clavier ou souris ne réveille le redisplay —
;; d'où la console qui semble figée tant qu'on n'a pas cliqué dedans.
;;
;; La console est en `comint-mode'.  C'est ce qui permet de RÉPONDRE aux
;; installateurs : un tampon ordinaire n'a aucune voie d'entrée vers le
;; processus, et la frappe d'un « y » à l'invite « Do you want to
;; proceed? [Y/n] » n'atteint jamais Homebrew — elle est interprétée
;; comme une commande d'édition, dans un tampon en lecture seule.  Deux
;; conséquences pratiques sur le reste du code :
;;   — c'est `comint-output-filter' qui insère la sortie (le filtre s'y
;;     délègue), parce que lui seul avance `process-mark' ; sans cela,
;;     RET renverrait au processus tout le texte accumulé depuis le
;;     début du tampon, et non la seule saisie ;
;;   — `process-mark' doit être posé à la fin du tampon dès la création
;;     du processus, l'en-tête ayant été inséré avant.

(defconst metal-console-prefixe "*Metal Console: "
  "Préfixe commun à tous les tampons de console MetalEmacs.
Sert de point d'ancrage à la règle unique de `display-buffer-alist'.")

(defun metal-console-nom (etiquette)
  "Nom normalisé du tampon de console pour ETIQUETTE.
Les astérisques d'un ancien nom sont tolérées et retirées, ce qui permet
d'écrire indifféremment \"Quarto Install\" ou \"*Quarto Install*\" ;
un nom déjà normalisé est rendu tel quel (fonction idempotente).

  (metal-console-nom \"MSYS2 Install\") => \"*Metal Console: MSYS2 Install*\""
  (let ((brut (or etiquette "Commande")))
    (if (string-prefix-p metal-console-prefixe brut)
        brut
      (concat metal-console-prefixe (string-trim brut "\\*" "\\*") "*"))))

(defun metal-console-p (objet)
  "Retourne non-nil si OBJET (tampon ou nom de tampon) est une console."
  (let ((nom (if (bufferp objet) (buffer-name objet) objet)))
    (and (stringp nom) (string-prefix-p metal-console-prefixe nom))))

(defun metal-console--filtre (proc chaine)
  "Insère CHAINE dans le tampon de PROC et rafraîchit l'affichage.
Trois soins que le filtre par défaut ne prend pas :
- le point de CHAQUE fenêtre affichant le tampon suit la fin du tampon,
  y compris quand la fenêtre n'est pas sélectionnée — `window-point'
  d'une fenêtre non sélectionnée ne suit pas `point' ;
- les séquences ANSI des installateurs deviennent des couleurs plutôt
  que des suites de caractères parasites ;
- `redisplay' est demandé explicitement AVEC l'argument FORCE, sinon
  Emacs le diffère jusqu'au prochain événement d'entrée.

Dans une console en `comint-mode', l'insertion est déléguée à
`comint-output-filter', qui rend les trois mêmes soins (les couleurs par
`ansi-color-process-output', présent d'office dans
`comint-output-filter-functions') et fait en plus l'essentiel : avancer
`process-mark'.  Sans cette délégation, la marque resterait en arrière et
RET enverrait au processus tout le texte accumulé depuis le début.  Seul
le `redisplay' forcé reste à notre charge."
  (when (buffer-live-p (process-buffer proc))
    (if (with-current-buffer (process-buffer proc)
          (derived-mode-p 'comint-mode))
        (comint-output-filter proc chaine)
      (with-current-buffer (process-buffer proc)
        (let ((inhibit-read-only t)
              (debut (point-max)))
          (save-excursion
            (goto-char debut)
            (insert chaine)
            (ansi-color-apply-on-region debut (point-max)))
          (dolist (fen (get-buffer-window-list (current-buffer) nil t))
            (set-window-point fen (point-max))))))
    (redisplay t)))

(defun metal-console--sentinelle (proc evenement)
  "Écrit le verdict de PROC (décrit par EVENEMENT) à la fin de sa console."
  (when (and (memq (process-status proc) '(exit signal))
             (buffer-live-p (process-buffer proc)))
    (with-current-buffer (process-buffer proc)
      (let ((inhibit-read-only t))
        (goto-char (point-max))
        (insert (if (and (eq (process-status proc) 'exit)
                         (= (process-exit-status proc) 0))
                    "\n✓ Terminé.\n"
                  (format "\n⚠ %s\n" (string-trim (or evenement "")))))))
    (redisplay t)))

(defun metal-console--selectionner-plus-tard (tampon)
  "Sélectionne la fenêtre de TAMPON au tour de boucle de commande suivant.
TAMPON peut être un tampon ou un nom de tampon.

Le report d'un tour est le coeur de l'affaire.  Une console est presque
toujours lancée depuis un bouton de l'Assistant, et `widget-button-click'
enveloppe l'action du bouton dans `save-selected-window' : une sélection
faite pendant le callback serait défaite au retour du clic, sans trace.
Le point resterait dans l'Assistant — tampon de widgets en lecture seule
— et la réponse à une invite d'installateur (« Do you want to proceed?
[y/n] ») s'y heurterait au lieu d'atteindre le processus.

Deux réserves, qui protègent le travail en cours :
- rien n'est sélectionné tant qu'un minibuffer est actif, une saisie en
  cours (mot de passe sudo, `yes-or-no-p') primant sur l'affichage ;
- rien n'est sélectionné pendant une installation séquentielle, qui
  enchaîne les consoles : le point sauterait à chaque étape.  Pendant une
  file d'attente, répondre à une invite suppose donc de cliquer dans la
  console, comme avant."
  (run-at-time
   0 nil
   (lambda ()
     (let* ((tp (get-buffer tampon))
            (fenetre (and (buffer-live-p tp) (get-buffer-window tp))))
       (when (and (window-live-p fenetre)
                  (not (active-minibuffer-window))
                  (not (bound-and-true-p metal-deps--installation-en-cours)))
         (select-window fenetre)
         ;; Le point doit être là où la réponse sera lue : à la marque du
         ;; processus.  Un tampon de `compile' s'ouvre le point en tête,
         ;; et ce qu'on tape s'insérerait loin de l'invite.
         (let ((proc (get-buffer-process tp)))
           (goto-char (if (process-live-p proc) (process-mark proc) (point-max)))))))))

(defun metal-console-brancher (proc &optional etiquette)
  "Branche PROC sur la mécanique de console : tampon vidé, affiché, filtré.
Destinée aux appels qui créent eux-mêmes leur processus parce qu'ils ont
une sentinelle propre, et qui n'ont besoin que de l'affichage et du
rafraîchissement.  Retourne PROC, ce qui permet de l'intercaler tel quel
dans un `set-process-sentinel'."
  (when (process-live-p proc)
    (let ((tampon (process-buffer proc)))
      (when (buffer-live-p tampon)
        (with-current-buffer tampon
          (let ((inhibit-read-only t))
            (erase-buffer)))
        (display-buffer tampon)
        (metal-deps--journaliser "Console %s démarrée"
                                 (or etiquette (buffer-name tampon))))
      (set-process-filter proc #'metal-console--filtre)))
  proc)

(defun metal-deps--brew-non-interactif (commande)
  "Retourne COMMANDE, précédée des variables qui font taire Homebrew.
`NONINTERACTIVE' supprime les invites de confirmation, que l'étudiant n'a
aucune raison d'arbitrer.  `HOMEBREW_ASK' est vidée séparément : c'est
elle qui commande l'invite « Do you want to proceed with the
installation? [y/n] » affichée avant la mise à niveau des dépendances, et
`NONINTERACTIVE' ne la neutralise pas.  Homebrew tient une variable vide
pour absente.  Depuis que Homebrew pose cette question PAR DÉFAUT dès
qu'une formule tire des dépendances (« brew install node »), vider
`HOMEBREW_ASK' ne suffit plus : `HOMEBREW_NO_ASK=1' la désactive
explicitement.  Les deux dernières épargnent une mise à jour complète du
dépôt et les rappels d'environnement à chaque installation.  Sans effet sur une commande qui
n'appelle pas `brew', et jamais appliquée sous Windows, où la syntaxe
« VAR=1 commande » n'existe pas.

Les variables sont exportées, et non préfixées à la seule première
commande : elles valent ainsi pour toute une chaîne comme
« brew uninstall X && brew autoremove »."
  (if (and (not (eq system-type 'windows-nt))
           (string-match-p "\\_<brew\\_>" commande))
      (concat "export NONINTERACTIVE=1 HOMEBREW_NO_ASK=1 HOMEBREW_NO_AUTO_UPDATE=1 "
              "HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_ASK= ; " commande)
    commande))

(defun metal-deps--lancer-dans-terminal (commande &optional titre)
  "Exécute COMMANDE dans Terminal.app, avec un vrai terminal (macOS).
Réservée aux commandes qui exigent une authentification interactive : un
tampon Emacs n'offre pas de tty, or c'est le tty qui permet à `sudo'
de désactiver l'écho et de lire le mot de passe.  Sans lui, le mot de
passe s'affiche en clair puis la commande échoue.

Les autres commandes doivent continuer de passer par `metal-console-lancer',
qui garde la sortie dans l'Assistant.  TITRE ne sert qu'au journal.
Retourne le processus lancé, comme `metal-console-lancer', ce dont
dépend le chaînage de `metal-deps--installer-prochain'."
  (unless (eq system-type 'darwin)
    (user-error "Terminal.app n'existe que sur macOS"))
  (let ((script (expand-file-name "metal-terminal.command"
                                  temporary-file-directory)))
    (with-temp-file script
      (insert "#!/bin/bash\n"
              commande "\n"
              "status=$?\n"
              "echo\n"
              "echo \"— Terminé (code $status).  Revenez à MetalEmacs et cliquez « Rafraîchir ».\"\n"))
    (chmod script #o755)
    ;; Le verdict sera pris au clic sur « Rafraîchir » : on s'assure dès
    ;; maintenant que les dossiers où macOS et Homebrew déposent leurs
    ;; binaires sont dans `exec-path'.  Emacs lancé depuis le Finder
    ;; n'hérite pas du PATH du shell de connexion, et ne verrait donc
    ;; rien avant un redémarrage.
    (dolist (d '("/usr/local/bin" "/opt/homebrew/bin"))
      (metal-deps--ajouter-au-path d))
    (metal-deps--journaliser "Terminal.app : %s" (or titre commande))
    (start-process "metal-terminal" nil "open" "-a" "Terminal" script)))

(cl-defun metal-console-lancer (commande &optional etiquette _tampon-erreurs)
  "Exécute COMMANDE dans la console nommée d'après ETIQUETTE.
Remplaçant direct de `async-shell-command' : même ordre d'arguments, le
deuxième pouvant s'écrire avec ou sans astérisques.  Retourne le
processus lancé, ce dont dépend le chaînage de
`metal-deps--installer-prochain' (qui repère le nouveau processus par
différence avec `process-list').

Le troisième argument existe pour la seule compatibilité d'appel avec
`async-shell-command' ; il est ignoré."
  ;; Garde-fou : une commande privilégiée ne doit jamais atteindre un
  ;; tampon de console.  Sans tty, `sudo' ne peut ni masquer l'écho ni
  ;; lire la saisie : le mot de passe s'affiche en clair et la commande
  ;; reste bloquée sur son invite.  Sur Linux on amorce sudo en amont
  ;; (saisie masquée par `read-passwd', cache de ~15 min) ; sur macOS,
  ;; où ce cache n'est pas partagé avec les installeurs graphiques, on
  ;; bascule dans Terminal.app.
  (when (string-match-p "\\_<sudo\\_>" commande)
    (pcase system-type
      ('gnu/linux (metal-deps--amorcer-sudo))
      ('darwin
       (metal-deps--journaliser
        "Commande privilégiée redirigée vers Terminal.app : %s" commande)
       (cl-return-from metal-console-lancer
         (metal-deps--lancer-dans-terminal commande etiquette)))))
  (let* ((nom (metal-console-nom (or etiquette "Commande")))
         (tampon (get-buffer-create nom))
         (encours (get-buffer-process tampon))
         (commande (metal-deps--brew-non-interactif commande)))
    (when (process-live-p encours)
      (user-error "Une opération est déjà en cours dans %s" nom))
    (with-current-buffer tampon
      (let ((inhibit-read-only t))
        (erase-buffer))
      ;; `comint-mode' AVANT l'insertion de l'en-tête : il tue les
      ;; variables locales du tampon.  Il donne à la console sa voie
      ;; d'entrée — RET envoie la ligne au processus — ce sans quoi
      ;; aucune invite d'installateur n'est répondable.
      (unless (derived-mode-p 'comint-mode)
        (comint-mode))
      ;; L'en-tête est écrit par nous, pas par le processus : sans cela
      ;; il tomberait dans la zone de saisie et serait renvoyé au
      ;; processus à la première réponse de l'utilisateur.
      (setq-local comint-prompt-read-only nil)
      ;; `all' rend le soin que prenait le filtre maison : le point de
      ;; CHAQUE fenêtre affichant la console suit la sortie, y compris
      ;; quand la fenêtre n'est pas sélectionnée.  À la valeur par défaut
      ;; (nil), comint ne fait suivre que la fenêtre sélectionnée, et la
      ;; console d'une side-window resterait figée sur ses premières
      ;; lignes.
      (setq-local comint-scroll-to-bottom-on-output 'all)
      (let ((inhibit-read-only t))
        (insert (format-time-string "[%H:%M:%S] ") commande "\n"
                (make-string 60 ?─) "\n")))
    ;; SÉLECTIONNER la fenêtre, et pas seulement l'afficher.  Une console
    ;; est lancée depuis l'Assistant, tampon de widgets en lecture seule :
    ;; si le point y reste, la réponse à une invite d'installateur
    ;; (« Do you want to proceed? [y/n] ») ne descend pas dans la console
    ;; mais se heurte au « Buffer is read-only » de l'Assistant.  Rendre la
    ;; console interactive ne servait donc à rien tant que le clavier ne
    ;; lui parvenait pas.
    ;; Le report d'un tour de boucle et ses deux réserves sont expliqués
    ;; dans `metal-console--selectionner-plus-tard'.
    (display-buffer tampon)
    (metal-console--selectionner-plus-tard tampon)
    (metal-deps--journaliser "Console %s : %s" nom commande)
    (let ((proc (start-process-shell-command nom tampon commande)))
      ;; `process-mark' est posé par `start-process' au point courant du
      ;; tampon ; on le reporte après l'en-tête, faute de quoi la
      ;; première saisie renverrait aussi ces deux lignes au processus.
      (with-current-buffer tampon
        (set-marker (process-mark proc) (point-max)))
      (set-process-filter proc #'metal-console--filtre)
      (set-process-sentinel proc #'metal-console--sentinelle)
      proc)))

;;; ═══════════════════════════════════════════════════════════════════
;;; MSYS2 : premier démarrage obligatoire (Windows)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; L'installateur officiel de MSYS2 exécute au premier lancement les
;; scripts de /etc/post-install/, qui créent le trousseau de pacman.
;; Scoop, lui, se contente de déposer l'archive et de fabriquer des
;; shims : le trousseau n'existe pas, et le premier `pacman -Sy' échoue
;; en série —
;;   « Public keyring not found; have you run 'pacman-key --init'? »
;;   « key "5F944B02…" is unknown » / « keyring is not writable »
;;   « failed to synchronize all databases (invalid or corrupted
;;     database (PGP signature)) »
;; Un simple démarrage à vide suffit à tout réparer.  On le fait donc à
;; la place de l'étudiant : la consigne écrite reste dans le guide, mais
;; elle ne doit pas être la seule protection.

(defun metal-deps--home ()
  "Répertoire personnel de l'utilisateur, jamais nil.

`(getenv \"HOME\")' était utilisé nu à une quinzaine d'endroits.  Quand la
variable n'est pas définie, `expand-file-name' se rabat silencieusement
sur `default-directory' : le chemin obtenu suit alors le lecteur courant,
et pour l'installation de Scoop il finissait inscrit DURABLEMENT dans
l'environnement de l'utilisateur.  Le repli est désormais explicite.

Ne remplace pas `metal-deps--home-configure-p', qui teste bien, lui, si
HOME est défini : c'est un prérequis affiché par l'Assistant."
  (or (getenv "HOME") (getenv "USERPROFILE") (expand-file-name "~")))

(defun metal-deps--msys2-racine ()
  "Répertoire d'installation de MSYS2, ou nil s'il est introuvable.

Délègue à `metal-pdf-serveur-msys2-racine' quand ce module est chargé :
c'est lui qui installe MSYS2 et s'en sert, et deux résolutions
divergentes produisaient un désaccord silencieux — l'Assistant pouvait
afficher MSYS2 présent pendant que l'installation du serveur le déclarait
introuvable, ou l'inverse.  Une seule autorité, donc.

La liste locale ne sert plus que de repli, et couvre les mêmes
emplacements : `MSYS2_ROOT', une racine Scoop déplacée par `SCOOP', les
chemins Scoop usuels, puis ceux de l'installateur officiel."
  (if (fboundp 'metal-pdf-serveur-msys2-racine)
      (metal-pdf-serveur-msys2-racine)
    (cl-find-if
     #'file-directory-p
     (delq nil
           (list (getenv "MSYS2_ROOT")
                 (and (getenv "SCOOP")
                      (expand-file-name "apps/msys2/current" (getenv "SCOOP")))
                 (and (getenv "USERPROFILE")
                      (expand-file-name "scoop/apps/msys2/current"
                                        (getenv "USERPROFILE")))
                 (expand-file-name "scoop/apps/msys2/current"
                                   (metal-deps--home))
                 "C:/msys64"
                 "C:/tools/msys64"
                 (and (getenv "LOCALAPPDATA")
                      (expand-file-name "msys64" (getenv "LOCALAPPDATA"))))))))

(defun metal-deps--msys2-initialise-p ()
  "Non-nil si le trousseau pacman de MSYS2 a déjà été créé."
  (let ((racine (metal-deps--msys2-racine)))
    (and racine
         (file-exists-p (expand-file-name "etc/pacman.d/gnupg/pubring.gpg"
                                          racine)))))

(defun metal-deps-msys2-premier-lancement (&optional suite)
  "Effectue le premier démarrage de MSYS2 (scripts post-install).
Idempotente : ne fait rien si le trousseau existe déjà.  SUITE, si elle
est fournie, est appelée sans argument une fois l'opération terminée.

DEUX passages sont nécessaires : le premier crée le trousseau et
l'arborescence, le second termine la mise à jour du runtime.

Les options du script comptent.  `-defterm' évite l'ouverture d'une
fenêtre mintty ; `-no-start' empêche le détachement du processus, sans
quoi Emacs croirait l'opération finie alors que les scripts tournent
encore, et enchaînerait sur un `pacman' voué au même échec."
  (interactive)
  (let ((racine (metal-deps--msys2-racine)))
    (cond
     ((not (eq system-type 'windows-nt))
      (when suite (funcall suite)))
     ((null racine)
      (message "MSYS2 introuvable — installez-le d'abord."))
     ((metal-deps--msys2-initialise-p)
      (metal-deps--journaliser "MSYS2 : trousseau déjà présent")
      (when suite (funcall suite)))
     (t
      (let ((script (expand-file-name "msys2_shell.cmd" racine))
            (tampon (get-buffer-create (metal-console-nom "MSYS2 Init")))
            (restants 2))
        (if (not (file-exists-p script))
            (message "msys2_shell.cmd introuvable dans %s" racine)
          (with-current-buffer tampon
            (let ((inhibit-read-only t))
              (erase-buffer)
              (insert "Premier démarrage de MSYS2\n"
                      (make-string 60 ?─) "\n"
                      "Création du trousseau de signatures (pacman-key).\n"
                      "Une à deux minutes ; aucune fenêtre ne s'ouvrira.\n\n")))
          (display-buffer tampon)
          (metal-deps--journaliser "MSYS2 : premier démarrage (2 passages)")
          (message "⏳ Premier démarrage de MSYS2 — patientez…")
          (letrec ((lancer
                    (lambda ()
                      (let ((proc (start-process
                                   "metal-msys2-init" tampon script
                                   "-defterm" "-no-start" "-here"
                                   "-c" "exit")))
                        (set-process-filter proc #'metal-console--filtre)
                        (set-process-sentinel
                         proc
                         (lambda (p evt)
                           (when (memq (process-status p) '(exit signal))
                             (setq restants (1- restants))
                             (if (> restants 0)
                                 (funcall lancer)
                               (metal-console--sentinelle p evt)
                               (metal-deps--journaliser
                                "MSYS2 : trousseau %s après premier démarrage"
                                (if (metal-deps--msys2-initialise-p)
                                    "créé" "TOUJOURS absent"))
                               (when suite (funcall suite))))))))))
            (funcall lancer))))))))

(defun metal-deps--msys2-horloge-suspecte-p ()
  "Retourne une explication si l'horloge système paraît fausse, sinon nil.

Cas sournois : une date décalée fait échouer TOUTES les signatures, avec
exactement les messages d'un trousseau périmé.  `pacman-key --init' n'y
change alors rien — on peut le rejouer indéfiniment sans effet.  Écarter
cette hypothèse AVANT de réparer évite un diagnostic sans issue.

Le test se fait hors réseau, en comparant l'heure courante aux dates de
fichiers déjà présents sur le disque : une horloge en retard les rend
« futurs ».  Une journée de tolérance absorbe fuseaux et heure d'été."
  (let* ((fichiers (delq nil (list (locate-library "metal-deps")
                                   (expand-file-name "init.el"
                                                     user-emacs-directory)
                                   (let ((r (metal-deps--msys2-racine)))
                                     (and r (expand-file-name
                                             "msys2_shell.cmd" r))))))
         (dates (delq nil
                      (mapcar (lambda (f)
                                (and (file-readable-p f)
                                     (file-attribute-modification-time
                                      (file-attributes f))))
                              fichiers)))
         (recent (car (last (sort dates #'time-less-p))))
         (maintenant (current-time)))
    (when (and recent
               (time-less-p (time-add maintenant (* 24 60 60)) recent))
      (format "l'horloge indique le %s, alors que des fichiers déjà sur le disque sont datés du %s"
              (format-time-string "%Y-%m-%d" maintenant)
              (format-time-string "%Y-%m-%d" recent)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; MSYS2 : autoréparation de pacman (Windows)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Principe : l'utilisateur n'intervient pas.  Quand une opération pacman
;; échoue, sa sortie est DIAGNOSTIQUÉE — une cause, pas une liste de
;; causes possibles —, le remède correspondant est appliqué d'office et
;; l'opération est relancée.  Chaque remède ne sert qu'UNE fois par
;; opération : au second échec, on s'arrête sur des consignes propres à
;; la cause trouvée, et un rapport est copié dans le presse-papiers.
;;
;; Deux défauts de la version précédente motivent ce découpage :
;; - le motif « keyring » trouvait la LIGNE DE COMMANDE écrite en tête de
;;   console (« pacman -Sy … msys2-keyring ») : tout échec, même un simple
;;   verrou, passait pour un refus de signatures, et l'utilisateur
;;   aboutissait à quatre causes qui n'étaient pas la sienne ;
;; - le verrou `db.lck' laissé par un pacman interrompu n'était pas
;;   traité : ni l'installation ni la réparation ne pouvaient aboutir.
;;
;; Les échos de commande sont désormais marqués par la propriété de texte
;; `metal-console-echo', et le diagnostic ne lit que ce que les processus
;; ont réellement écrit.

(defun metal-console-echo (texte)
  "TEXTE marqué comme écho de commande, ignoré par les diagnostics."
  (propertize texte 'metal-console-echo t))

(defconst metal-deps--msys2-motifs
  '((verrou    . "unable to lock database\\|db\\.lck")
    (espace    . "not enough free disk space\\|No space left on device")
    (paquet    . "target not found")
    (reseau    . "Could not resolve host\\|Failed to connect\\|Connection timed out\\|Operation timed out\\|Operation too slow\\|Connection reset\\|SSL certificate problem\\|SSL connect error\\|failed retrieving file\\|could not be looked up remotely\\|download library error")
    (signature . "PGP signature\\|signature from\\|unknown trust\\|marginal trust\\|invalid or corrupted\\|Public keyring not found\\|keyring is not writable\\|key \"?[0-9A-F]+\"? is unknown\\|missing required signature\\|could not be imported")
    (acces     . "Permission denied\\|Access is denied\\|Device or resource busy"))
  "Causes d'échec de pacman, avec les messages qui les trahissent.
L'ORDRE est une priorité : un verrou ou une panne de réseau entraînent
en cascade des messages de signature, jamais l'inverse.")

(defconst metal-deps--msys2-processus-bloquants
  "\\`\\(?:pacman\\|gpg\\|gpg-agent\\|dirmngr\\|keyboxd\\)\\(?:\\.exe\\)?\\'"
  "Processus qui retiennent la base de pacman ou le trousseau.
Un `gpg-agent' lancé par `pacman-key' survit à la commande sous Windows :
il garde ouverts les fichiers de etc/pacman.d/gnupg, ce qui fait échouer
leur suppression et la désinstallation de MSYS2.")

(defvar metal-deps--msys2-remedes-tentes nil
  "Remèdes déjà appliqués pendant l'opération MSYS2 en cours.")

(defvar metal-deps-msys2-dernier-echec nil
  "Cause (symbole) du dernier échec MSYS2 non résolu, ou nil.
Lu par l'Assistant, qui affiche la cause sur la ligne MSYS2.")

(defun metal-deps-msys2-nouvelle-operation ()
  "Ouvre une nouvelle opération MSYS2 : chaque remède redevient disponible."
  (setq metal-deps--msys2-remedes-tentes nil))

;;; --- Diagnostic ------------------------------------------------------

(defun metal-deps--msys2-sortie (tampon)
  "Texte écrit par les processus dans TAMPON, échos de commande exclus."
  (if (not (buffer-live-p tampon))
      ""
    (with-current-buffer tampon
      (let ((pos (point-min))
            (morceaux nil))
        (while (< pos (point-max))
          (let ((fin (next-single-property-change
                      pos 'metal-console-echo nil (point-max))))
            (unless (get-text-property pos 'metal-console-echo)
              (push (buffer-substring-no-properties pos fin) morceaux))
            (setq pos fin)))
        (apply #'concat (nreverse morceaux))))))

(defun metal-deps-msys2-diagnostiquer (tampon)
  "Cause de l'échec consigné dans TAMPON, sous forme de symbole.
L'horloge passe en premier : une date fausse produit des messages de
signature que rien d'autre ne corrige."
  (or (and (metal-deps--msys2-horloge-suspecte-p) 'horloge)
      (let ((texte (metal-deps--msys2-sortie tampon))
            (case-fold-search t))
        (car (cl-find-if (lambda (m) (string-match-p (cdr m) texte))
                         metal-deps--msys2-motifs)))
      'inconnu))

;;; --- Remèdes ---------------------------------------------------------

(defun metal-deps--msys2-operation-en-cours-p ()
  "Non-nil si MetalEmacs pilote déjà un processus MSYS2 vivant."
  (cl-some (lambda (p)
             (and (process-live-p p)
                  (string-match-p "\\`\\(?:metal-msys2\\|msys2-\\|epdfinfo-\\)"
                                  (process-name p))))
           (process-list)))

(defun metal-deps--msys2-arreter-processus ()
  "Arrête les processus qui retiennent MSYS2.  Retourne leur nombre.
Aucun n'appartient à MetalEmacs : l'appelant a vérifié qu'aucune
opération n'est en cours.  Ce sont des orphelins d'une opération
interrompue (Emacs fermé, ordinateur mis en veille)."
  (let ((arretes 0)
        (case-fold-search t))
    (when (eq system-type 'windows-nt)
      (dolist (pid (list-system-processes))
        (let ((nom (cdr (assq 'comm (ignore-errors (process-attributes pid))))))
          (when (and (stringp nom)
                     (string-match-p metal-deps--msys2-processus-bloquants nom)
                     (or (eq 0 (ignore-errors (signal-process pid 'SIGKILL)))
                         (eq 0 (ignore-errors
                                 (call-process "taskkill" nil nil nil
                                               "/F" "/PID"
                                               (number-to-string pid))))))
            (setq arretes (1+ arretes))
            (metal-deps--journaliser "MSYS2 : processus %s (%d) arrêté" nom pid))))
      ;; Windows libère les fichiers d'un processus tué avec un léger délai.
      (when (> arretes 0) (sleep-for 1)))
    arretes))

(defun metal-deps--msys2-retirer-verrou ()
  "Supprime le verrou de pacman s'il existe.  Nil si c'est impossible."
  (let* ((racine (metal-deps--msys2-racine))
         (verrou (and racine
                      (expand-file-name "var/lib/pacman/db.lck" racine))))
    (if (not (and verrou (file-exists-p verrou)))
        t
      (condition-case err
          (progn (delete-file verrou)
                 (metal-deps--journaliser "MSYS2 : verrou db.lck retiré")
                 t)
        (error
         (metal-deps--journaliser "MSYS2 : verrou db.lck NON retiré (%s)"
                                  (error-message-string err))
         nil)))))

(defun metal-deps-msys2-degager ()
  "Libère MSYS2 avant une opération : orphelins arrêtés, verrou retiré.
Retourne `occupe' si MetalEmacs pilote déjà une opération MSYS2 — on ne
touche alors à rien —, nil si le verrou n'a pas pu être retiré, t sinon.

Appelée d'office au début de toute opération : un verrou ou un
`gpg-agent' laissés par une tentative interrompue ne doivent pas coûter
un premier échec à l'utilisateur."
  (interactive)
  (cond
   ((not (eq system-type 'windows-nt)) t)
   ((metal-deps--msys2-operation-en-cours-p) 'occupe)
   (t (metal-deps--msys2-arreter-processus)
      (metal-deps--msys2-retirer-verrou))))

;;; --- Échec définitif : consignes et rapport --------------------------

(defun metal-deps--msys2-resume (cause)
  "Résumé d'une ligne de CAUSE, pour le minibuffer et l'Assistant."
  (pcase cause
    ('verrou    "base de paquets verrouillée")
    ('reseau    "serveurs de MSYS2 injoignables")
    ('horloge   "horloge système fausse")
    ('signature "signatures refusées malgré la réparation")
    ('espace    "disque plein")
    ('paquet    "paquet absent des dépôts de MSYS2")
    ('acces     "accès aux fichiers refusé")
    ('occupe    "une autre opération MSYS2 est en cours")
    (_          "cause non identifiée")))

(defun metal-deps--msys2-consigne (cause)
  "Explication et marche à suivre pour CAUSE, en texte d'aide."
  (pcase cause
    ('verrou
     (concat
      "La base de paquets de MSYS2 est verrouillée, et MetalEmacs n'a pas\n"
      "réussi à la libérer, même après avoir arrêté les programmes qui la\n"
      "retenaient.\n\n"
      "Que faire :\n"
      "  → Fermez toute fenêtre MSYS2 ou tout terminal ouvert.\n"
      "  → Redémarrez l'ordinateur.\n"
      "  → Dans l'Assistant, ligne MSYS2, cliquez sur « Réparer le\n"
      "    trousseau »."))
    ('occupe
     (concat
      "Une autre opération MSYS2 est déjà en cours dans MetalEmacs\n"
      "(installation, réparation ou désinstallation).\n\n"
      "Que faire :\n"
      "  → Attendez qu'elle se termine (sa console affiche « Terminé »),\n"
      "    puis relancez l'opération depuis l'Assistant."))
    ('reseau
     (concat
      "MetalEmacs n'a pas pu télécharger les fichiers de MSYS2 : la\n"
      "connexion aux serveurs (repo.msys2.org) a échoué deux fois.  Votre\n"
      "ordinateur et votre installation ne sont pas en cause.\n\n"
      "Que faire :\n"
      "  → Changez de réseau : domicile, ou partage de connexion du\n"
      "    téléphone.  Les réseaux de campus et d'entreprise bloquent\n"
      "    souvent ces téléchargements.\n"
      "  → Désactivez le VPN ou le proxy s'il y en a un.\n"
      "  → Relancez ensuite l'opération depuis l'Assistant."))
    ('horloge
     (concat
      "L'horloge de l'ordinateur est fausse : "
      (or (metal-deps--msys2-horloge-suspecte-p) "date incohérente") ".\n"
      "Avec une date erronée, toutes les signatures paraissent invalides,\n"
      "et aucune réparation ne peut aboutir tant que l'heure n'est pas\n"
      "corrigée.\n\n"
      "Que faire :\n"
      "  → Paramètres Windows > Heure et langue > Date et heure :\n"
      "    activez « Régler l'heure automatiquement », puis cliquez sur\n"
      "    « Synchroniser maintenant ».  Vérifiez aussi le fuseau horaire.\n"
      "  → Relancez ensuite l'opération depuis l'Assistant."))
    ('signature
     (concat
      "pacman refuse toujours les signatures, alors que MetalEmacs a\n"
      "entièrement recréé le trousseau de clés.  L'installation de MSYS2\n"
      "est probablement endommagée.\n\n"
      "Que faire :\n"
      "  → Dans l'Assistant, ligne MSYS2 : « Désinstaller », puis\n"
      "    « Installer ».  C'est long (environ 1 Go), mais sans risque.\n"
      "  → Si l'échec persiste après la réinstallation, les clés de MSYS2\n"
      "    ont peut-être changé en amont : https://www.msys2.org/news/"))
    ('paquet
     (concat
      "Le paquet demandé n'existe plus dans les dépôts de MSYS2.  MSYS2\n"
      "retire régulièrement des paquets (l'environnement MINGW64 est en\n"
      "cours d'abandon) : cette version de MetalEmacs vise un paquet qui\n"
      "a disparu.\n\n"
      "Que faire :\n"
      "  → Mettez MetalEmacs à jour, redémarrez-le, puis relancez\n"
      "    l'installation depuis l'Assistant."))
    ('espace
     (concat
      "Le disque est plein : pacman n'a pas la place de télécharger et\n"
      "d'installer les paquets.\n\n"
      "Que faire :\n"
      "  → Libérez au moins 2 Go sur le disque C: (Corbeille, dossier\n"
      "    Téléchargements, Paramètres > Système > Stockage).\n"
      "  → Relancez ensuite l'opération depuis l'Assistant."))
    ('acces
     (concat
      "Windows a refusé l'accès à des fichiers de MSYS2.  C'est presque\n"
      "toujours un antivirus qui analyse ou retient les fichiers\n"
      "téléchargés.\n\n"
      "Que faire :\n"
      "  → Redémarrez l'ordinateur, puis relancez l'opération.\n"
      "  → Si l'échec se répète, excluez de l'antivirus le dossier\n"
      "    " (or (metal-deps--msys2-racine) "de MSYS2") "\n"
      "    puis relancez."))
    (_
     (concat
      "La réparation automatique n'a pas abouti, et la cause n'a pas pu\n"
      "être identifiée.\n\n"
      "Que faire :\n"
      "  → Redémarrez l'ordinateur, puis relancez l'opération depuis\n"
      "    l'Assistant."))))

(defun metal-deps--msys2-dernieres-lignes (tampon n)
  "Les N dernières lignes non vides de TAMPON (nom ou objet), ou \"\"."
  (let ((b (and tampon (get-buffer tampon))))
    (if (not (buffer-live-p b))
        ""
      (with-current-buffer b
        (mapconcat #'identity
                   (last (split-string (buffer-substring-no-properties
                                        (point-min) (point-max))
                                       "\n" t)
                         n)
                   "\n")))))

(defun metal-deps--msys2-rapport (cause tampon)
  "Rapport de diagnostic pour CAUSE, avec la fin de la sortie de TAMPON.
Conçu pour être collé tel quel dans un courriel : c'est le seul moyen
fiable de transmettre une sortie depuis un poste qu'on ne voit pas."
  (concat
   "Rapport MetalEmacs — échec MSYS2\n"
   (format "Date : %s\n" (format-time-string "%Y-%m-%d %H:%M"))
   (format "Cause diagnostiquée : %s (%s)\n"
           cause (metal-deps--msys2-resume cause))
   (format "Remèdes appliqués : %s\n"
           (if metal-deps--msys2-remedes-tentes
               (mapconcat #'symbol-name
                          (reverse metal-deps--msys2-remedes-tentes) ", ")
             "aucun"))
   (format "MSYS2 : %s\n" (or (metal-deps--msys2-racine) "introuvable"))
   (format "Emacs %s — %s\n" emacs-version system-configuration)
   "\n--- Sortie (fin) ---\n"
   (metal-deps--msys2-dernieres-lignes tampon 40)
   "\n\n--- Journal de l'Assistant (fin) ---\n"
   (metal-deps--msys2-dernieres-lignes metal-deps-tampon-journal 20)
   "\n"))

(defun metal-deps--msys2-echec-final (cause tampon)
  "Termine sur un échec de CAUSE : consignes affichées, rapport copié.
TAMPON porte la sortie de la dernière commande, ou nil."
  (setq metal-deps-msys2-dernier-echec cause)
  (when (and (eq cause 'signature)
             (boundp 'metal-pdf-serveur-signatures-refusees))
    (setq metal-pdf-serveur-signatures-refusees t))
  (metal-deps--journaliser "MSYS2 : échec définitif — %s" cause)
  (kill-new (metal-deps--msys2-rapport cause tampon))
  (let ((nom (and tampon (get-buffer tampon) (buffer-name (get-buffer tampon)))))
    (run-with-timer
     0 nil
     (lambda ()
       (metal-deps--afficher-aide
        (format "MSYS2 — %s" (metal-deps--msys2-resume cause))
        (concat
         (metal-deps--msys2-consigne cause)
         "\n\n"
         "Si rien de cela ne fonctionne : un rapport de diagnostic vient\n"
         "d'être copié dans le presse-papiers.  Collez-le (Ctrl+V) dans un\n"
         "courriel à votre enseignant ou au soutien technique."
         (if nom (format "\n\nDétail complet des commandes : tampon « %s »." nom)
           "")))
       (message "❌ MSYS2 : %s — consignes affichées"
                (metal-deps--msys2-resume cause)))))
  (run-with-timer 1 nil #'metal-deps-afficher-etat t))

;;; --- Aiguillage ------------------------------------------------------

(defun metal-deps-msys2-traiter-echec (tampon relancer)
  "Diagnostique l'échec consigné dans TAMPON et y remédie sans intervention.
RELANCER est appelée sans argument pour reprendre l'opération une fois
le remède appliqué.  Chaque remède ne sert qu'une fois par opération :
au second échec, l'utilisateur reçoit des consignes propres à la cause.

Appelée depuis une sentinelle ; tout ce qui ouvre une fenêtre ou lance
un processus passe donc par un timer."
  (let* ((cause (metal-deps-msys2-diagnostiquer tampon))
         (remede (pcase cause
                   ((or 'verrou 'acces 'inconnu) 'degager)
                   ('reseau 'patienter)
                   ('signature 'trousseau))))
    (metal-deps--journaliser "MSYS2 : échec diagnostiqué — %s" cause)
    (if (or (null remede) (memq remede metal-deps--msys2-remedes-tentes))
        (metal-deps--msys2-echec-final cause tampon)
      (push remede metal-deps--msys2-remedes-tentes)
      (pcase remede
        ('degager
         (message "🔧 MSYS2 : %s — déblocage, puis nouvel essai…"
                  (metal-deps--msys2-resume cause))
         (run-with-timer
          0.5 nil
          (lambda ()
            (pcase (metal-deps-msys2-degager)
              ('occupe (metal-deps--msys2-echec-final 'occupe tampon))
              ('nil    (metal-deps--msys2-echec-final 'verrou tampon))
              (_       (funcall relancer))))))
        ('patienter
         (message "🌐 MSYS2 : réseau capricieux — nouvel essai dans 15 s…")
         (run-with-timer 15 nil relancer))
        ('trousseau
         (message "🔑 MSYS2 : signatures refusées — reconstruction du trousseau…")
         (run-with-timer 0 nil #'metal-deps--msys2-trousseau relancer))))))

;;; --- Trousseau --------------------------------------------------------

(defun metal-deps--msys2-description ()
  "Description de la ligne MSYS2, adaptée au dernier échec constaté."
  (cond
   (metal-deps-msys2-dernier-echec
    (format "⚠ %s — suivez les consignes, puis « Réparer »"
            (metal-deps--msys2-resume metal-deps-msys2-dernier-echec)))
   ((and (boundp 'metal-pdf-serveur-signatures-refusees)
         metal-pdf-serveur-signatures-refusees)
    "signatures refusées par pacman — bouton « Réparer le trousseau »")
   ((and (fboundp 'metal-pdf-serveur-archive-offerte-p)
         (metal-pdf-serveur-archive-offerte-p))
    "Facultatif : le serveur epdfinfo s'installe sans lui")
   (t "Requis pour lire les PDF")))

(defun metal-deps-msys2-aide-trousseau ()
  "Affiche les consignes du dernier échec MSYS2, ou l'état si aucun."
  (interactive)
  (if metal-deps-msys2-dernier-echec
      (metal-deps--afficher-aide
       (format "MSYS2 — %s"
               (metal-deps--msys2-resume metal-deps-msys2-dernier-echec))
       (metal-deps--msys2-consigne metal-deps-msys2-dernier-echec))
    (message "✓ Aucun échec MSYS2 en attente")))

(defun metal-deps-msys2-reparer-trousseau ()
  "Remet MSYS2 en état : déblocage, trousseau recréé, installation reprise.

C'est le bouton « Réparer le trousseau » de l'Assistant.  Il ouvre une
nouvelle opération — chaque remède automatique redevient disponible —,
de sorte qu'un utilisateur qui a suivi les consignes d'un échec
(changé de réseau, redémarré) repart d'une ardoise propre."
  (interactive)
  (metal-deps-msys2-nouvelle-operation)
  (setq metal-deps-msys2-dernier-echec nil)
  (metal-deps--msys2-trousseau nil))

(defun metal-deps--msys2-trousseau (suite)
  "Recrée le trousseau de pacman, puis appelle SUITE sans argument.
Sans SUITE, reprend l'installation du serveur epdfinfo si elle reste à
faire.

La séquence part d'un trousseau VIDE (`rm -rf /etc/pacman.d/gnupg') :
`pacman-key --init' échoue sur un dossier gnupg endommagé, et c'est le
cas qu'une réparation doit couvrir.  Le trousseau ne contient rien de
propre à l'utilisateur — il se reconstruit entièrement.  Les clés
maîtresses d'ABORD, `msys2-keyring' ENSUITE : sa mise à jour est
elle-même un paquet signé.

La commande est confiée au bash de MSYS2, jamais à cmd.exe."
  (let ((racine (metal-deps--msys2-racine)))
    (cond
     ((null racine)
      (message "MSYS2 introuvable — installez-le d'abord depuis l'Assistant"))
     ((metal-deps--msys2-horloge-suspecte-p)
      (metal-deps--msys2-echec-final 'horloge nil))
     (t
      (let ((etat (metal-deps-msys2-degager)))
        (cond
         ((eq etat 'occupe)
          (metal-deps--msys2-echec-final 'occupe nil))
         ((null etat)
          (metal-deps--msys2-echec-final 'verrou nil))
         (t
          (cl-pushnew 'trousseau metal-deps--msys2-remedes-tentes)
          (metal-deps--msys2-lancer-trousseau racine suite))))))))

(defun metal-deps--msys2-lancer-trousseau (racine suite)
  "Lance la reconstruction du trousseau de RACINE ; SUITE au succès."
  (let ((script (expand-file-name "msys2_shell.cmd" racine))
        (commande (concat "rm -rf /etc/pacman.d/gnupg"
                          " && pacman-key --init"
                          " && pacman-key --populate msys2"
                          " && pacman -Sy --noconfirm --disable-download-timeout"
                          " msys2-keyring"))
        (tampon (get-buffer-create (metal-console-nom "MSYS2 Trousseau"))))
    (if (not (file-exists-p script))
        (metal-deps--msys2-echec-final 'inconnu nil)
      (with-current-buffer tampon
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert (metal-console-echo
                   (concat "Reconstruction du trousseau de signatures MSYS2\n"
                           (make-string 60 ?─) "\n"
                           "$ " commande "\n"
                           "Quelques minutes ; aucune fenêtre ne s'ouvrira.\n\n")))))
      (display-buffer tampon)
      (metal-deps--journaliser "MSYS2 : reconstruction du trousseau")
      (message "⏳ Reconstruction du trousseau MSYS2 — patientez…")
      (let ((proc (start-process "metal-msys2-trousseau" tampon script
                                 "-defterm" "-no-start" "-here"
                                 "-c" commande)))
        (set-process-filter proc #'metal-console--filtre)
        (set-process-sentinel
         proc
         (lambda (p evt)
           (when (memq (process-status p) '(exit signal))
             (metal-console--sentinelle p evt)
             ;; `pacman-key' laisse un gpg-agent derrière lui : il
             ;; retiendrait le trousseau et bloquerait une désinstallation.
             (metal-deps--msys2-arreter-processus)
             (if (= (process-exit-status p) 0)
                 (metal-deps--msys2-trousseau-retabli suite)
               (metal-deps-msys2-traiter-echec
                tampon
                (lambda () (metal-deps--msys2-trousseau suite)))))))))))

(defun metal-deps--msys2-trousseau-retabli (suite)
  "Conclut une reconstruction réussie, puis appelle SUITE.
Sans SUITE, enchaîne sur l'installation du serveur epdfinfo si elle
reste à faire : réparer sans terminer ce que l'utilisateur voulait faire
le laisse devant un Assistant toujours rouge."
  (metal-deps--journaliser "MSYS2 : trousseau rétabli")
  (setq metal-deps-msys2-dernier-echec nil)
  (when (boundp 'metal-pdf-serveur-signatures-refusees)
    (setq metal-pdf-serveur-signatures-refusees nil))
  (cond
   (suite
    (message "✅ Trousseau rétabli — reprise de l'opération…")
    (run-with-timer 0 nil suite))
   ((and (fboundp 'metal-pdf-serveur-version-installee)
         (metal-pdf-serveur-version-installee))
    (message "✅ Trousseau MSYS2 rétabli."))
   ((fboundp 'metal-pdf-serveur-reparer)
    (message "✅ Trousseau rétabli — reprise de l'installation du serveur…")
    (run-with-timer 0 nil #'metal-pdf-serveur-reparer))
   (t (message "✅ Trousseau rétabli — relancez l'installation du serveur")))
  (run-with-timer 1 nil #'metal-deps-afficher-etat t))

(defun metal-deps--msys2-init-differee (&rest _)
  "Planifie le premier démarrage de MSYS2 dès que l'installation est finie.
L'installateur vit dans `metal-pdf-serveur.el' et travaille de façon
asynchrone : on ne peut pas s'accrocher à sa sentinelle sans le
modifier.  On surveille donc l'apparition de `msys2_shell.cmd', avec un
plafond de vingt minutes pour ne pas laisser un timer tourner
indéfiniment si l'installation a échoué."
  (let ((essais 0))
    (letrec ((verifier
              (lambda ()
                (setq essais (1+ essais))
                (let ((racine (metal-deps--msys2-racine)))
                  (cond
                   ((metal-deps--msys2-initialise-p) nil)
                   ((and racine
                         (file-exists-p
                          (expand-file-name "msys2_shell.cmd" racine)))
                    (metal-deps-msys2-premier-lancement))
                   ((< essais 120)
                    (run-with-timer 10 nil verifier))
                   (t
                    (metal-deps--journaliser
                     "MSYS2 : installation non détectée après 20 min")))))))
      (run-with-timer 10 nil verifier))))

;; Greffe plutôt que modification : le premier démarrage suit
;; l'installation quelle que soit la voie empruntée — bouton
;; « Installer », « Tout installer », ou appel direct de la fonction.
(with-eval-after-load 'metal-pdf-serveur
  (when (fboundp 'metal-pdf-serveur-installer-msys2)
    (advice-add 'metal-pdf-serveur-installer-msys2 :after
                #'metal-deps--msys2-init-differee)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Utilitaire : exécuter et rafraîchir l'interface
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--executer-et-rafraichir (fn)
  "Exécute FN et rafraîchit l'état quand le processus associé se termine.
Si FN lance un processus asynchrone, on y attache une sentinelle qui
rafraîchit l'interface à la fin.  Si FN est synchrone, on rafraîchit
après un court délai.  Les erreurs sont capturées et affichées."
  (when metal-deps--installation-en-cours
    (user-error "Une installation séquentielle est en cours — attendez ou annulez"))
  ;; Le système va changer : le cache de détection ne vaut plus rien.
  (metal-deps--cache-vider)
  (let ((procs-avant (copy-sequence (process-list))))
    (condition-case err
        (progn
          (funcall fn)
          (let ((nouveau (cl-find-if
                          (lambda (p)
                            (and (not (memq p procs-avant))
                                 (process-live-p p)))
                          (process-list))))
            (if nouveau
                ;; Processus async détecté — chaîner la sentinelle
                (let ((ancien (process-sentinel nouveau)))
                  (set-process-sentinel
                   nouveau
                   (lambda (proc event)
                     (when (and ancien (functionp ancien))
                       (funcall ancien proc event))
                     (when (memq (process-status proc) '(exit signal))
                       (run-with-timer 1 nil #'metal-deps-afficher-etat t)))))
              ;; Pas de processus async — rafraîchir après un court délai
              (run-with-timer 2 nil #'metal-deps-afficher-etat t))))
      (error
       (message "⚠ %s" (error-message-string err))
       (run-with-timer 2 nil #'metal-deps-afficher-etat t)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; File d'attente séquentielle pour installations asynchrones
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-deps--file-attente nil
  "File d'attente des installations à effectuer.
Chaque élément est de la forme (NOM . FONCTION).")

(defvar metal-deps--installation-en-cours nil
  "Non-nil si une installation séquentielle est en cours.")

(defvar metal-deps--sudo-amorce nil
  "Non-nil si sudo a été amorcé pour la session d'installation en cours.
Réinitialisé à nil à la fin de chaque installation séquentielle.")

(defun metal-deps--amorcer-sudo ()
  "Amorce sudo en demandant le mot de passe une seule fois (Linux).
Le mot de passe est saisi via `read-passwd' qui masque les caractères
dans le minibuffer, puis envoyé à `sudo -S -v' qui valide l'authen-
tification et met à jour le timestamp sudo.  Les commandes `sudo apt
...' suivantes héritent du cache sudo (~15 min par défaut) et ne
demandent plus rien.

Ne fait rien sur macOS ou Windows.  Ne redemande pas si sudo est déjà
amorcé pour cette session ou si le timestamp sudo système est encore
valide."
  (when (and (eq system-type 'gnu/linux)
             (executable-find "sudo")
             (not metal-deps--sudo-amorce))
    (cond
     ;; sudo déjà actif au niveau système : pas besoin du mot de passe
     ((zerop (call-process "sudo" nil nil nil "-n" "-v"))
      (setq metal-deps--sudo-amorce t)
      (metal-deps--journaliser "sudo déjà actif (timestamp système valide)"))
     (t
      ;; Demander le mot de passe (saisie masquée par read-passwd)
      (let ((pw (read-passwd
                 "Mot de passe sudo (saisi une seule fois pour toute l'installation) : ")))
        (unwind-protect
            (with-temp-buffer
              (insert pw "\n")
              (let ((res (call-process-region
                          (point-min) (point-max)
                          "sudo" nil t nil "-S" "-v")))
                (if (zerop res)
                    (progn
                      (setq metal-deps--sudo-amorce t)
                      (metal-deps--journaliser "sudo amorcé avec succès"))
                  (user-error "Échec d'authentification sudo"))))
          ;; Effacer le mot de passe de la mémoire dans tous les cas
          (clear-string pw)))))))

(defun metal-deps--lancer-file-attente (outils &optional callback)
  "Lance l'installation séquentielle des OUTILS.
OUTILS est une liste de paires (NOM . FONCTION).
Chaque installation attend la fin de la précédente avant de démarrer.
CALLBACK est appelé quand toutes les installations sont terminées."
  (when metal-deps--installation-en-cours
    (user-error "Une installation séquentielle est déjà en cours"))
  ;; Amorcer sudo sur Linux pour éviter mot de passe affiché en clair
  ;; dans les buffers async-shell-command (un seul prompt pour toute la file)
  (metal-deps--amorcer-sudo)
  (metal-deps--cache-vider)
  (setq metal-deps--file-attente (copy-sequence outils))
  (setq metal-deps--installation-en-cours t)
  (metal-deps--journaliser "Début de l'installation séquentielle (%d éléments)"
                           (length outils))
  (metal-deps--installer-prochain callback))

(defun metal-deps--installer-prochain (callback)
  "Installe le prochain outil dans la file d'attente.
CALLBACK est appelé quand la file est vide.
Si l'installation a été annulée via `metal-deps--annuler-file-attente',
la sentinelle du processus en cours appelle cette fonction mais
`metal-deps--installation-en-cours' est nil : on sort silencieusement."
  (cond
   ;; Annulé — le processus en cours a fini mais on ne continue pas
   ((not metal-deps--installation-en-cours)
    nil)
   ;; File vide — terminé normalement
   ((null metal-deps--file-attente)
    (setq metal-deps--installation-en-cours nil)
    (setq metal-deps--sudo-amorce nil)
    (metal-deps--journaliser "Installation séquentielle terminée")
    (when callback (funcall callback)))
   ;; Continuer — extraire le prochain élément
   (t
    (let* ((item (pop metal-deps--file-attente))
           (nom (car item))
           (installeur (cdr item))
           (restant (length metal-deps--file-attente))
           (procs-avant (copy-sequence (process-list))))
      (metal-deps--journaliser "Installation de %s... (%d restant%s)"
                               nom restant (if (> restant 1) "s" ""))
      (message "📦 [%d restant%s] Installation de %s..."
               restant (if (> restant 1) "s" "") nom)
      (condition-case err
          (progn
            (funcall installeur)
            ;; Chercher un nouveau processus async créé par l'installeur
            (let ((nouveau-proc (cl-find-if
                                 (lambda (p)
                                   (and (not (memq p procs-avant))
                                        (process-live-p p)))
                                 (process-list))))
              (if (and nouveau-proc (process-live-p nouveau-proc))
                  ;; Processus async — chaîner la sentinelle pour enchaîner
                  (let ((ancien-sentinel (process-sentinel nouveau-proc)))
                    (set-process-sentinel
                     nouveau-proc
                     (lambda (proc event)
                       ;; Appeler la sentinelle originale (MiKTeX, draw.io, etc.)
                       (when (and ancien-sentinel (functionp ancien-sentinel))
                         (funcall ancien-sentinel proc event))
                       ;; Passer au suivant quand le processus se termine
                       (when (memq (process-status proc) '(exit signal))
                         (pcase (process-status proc)
                           ('exit
                            (if (= (process-exit-status proc) 0)
                                (metal-deps--journaliser "✓ %s installé" nom)
                              (metal-deps--journaliser "⚠ %s terminé avec code %d"
                                                       nom (process-exit-status proc))))
                           ('signal
                            (metal-deps--journaliser "⚠ %s interrompu par signal" nom)))
                         (run-with-timer 1 nil
                                         #'metal-deps--installer-prochain
                                         callback)))))
                ;; Pas de processus async — installation synchrone, continuer
                (metal-deps--journaliser "✓ %s traité (synchrone)" nom)
                (run-with-timer 1 nil
                                #'metal-deps--installer-prochain callback))))
        ;; Erreur (y compris user-error) — journaliser et continuer
        (error
         (metal-deps--journaliser "❌ Erreur %s : %s"
                                  nom (error-message-string err))
         (run-with-timer 1 nil
                         #'metal-deps--installer-prochain callback))
        ;; C-g (quit) pendant read-file-name, url-copy-file, etc.
        ;; Sans ce handler, quit échappe condition-case, le timer
        ;; l'absorbe, et installation-en-cours reste à t.
        (quit
         (metal-deps--journaliser "⚠ %s annulé par l'utilisateur (C-g)" nom)
         (run-with-timer 1 nil
                         #'metal-deps--installer-prochain callback)))))))

(defun metal-deps--annuler-file-attente ()
  "Annule la file d'attente d'installation en cours."
  (interactive)
  (if (not metal-deps--installation-en-cours)
      (message "Aucune installation en cours")
    (let ((restant (length metal-deps--file-attente)))
      (setq metal-deps--file-attente nil)
      (setq metal-deps--installation-en-cours nil)
      (metal-deps--journaliser "File d'attente annulée (%d éléments ignorés)" restant)
      (message "✓ File d'attente annulée (%d éléments ignorés)" restant))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Exécution avec élévation (Windows)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--run-elevated (command &optional buffer-name)
  "Exécute COMMAND avec élévation de privilèges sur Windows.
BUFFER-NAME est le nom du buffer pour afficher la sortie (optionnel).
Retourne t si la commande a été lancée."
  (when (eq system-type 'windows-nt)
    (let* ((script-file (expand-file-name 
                         (format "metal-cmd-%s.ps1" (format-time-string "%H%M%S"))
                         temporary-file-directory))
           ;; Nom normalisé : la sortie élevée est une console comme une
           ;; autre et doit suivre la même règle d'affichage.
           (buf-name (metal-console-nom (or buffer-name "Élévation"))))
      ;; Écrire le script
      (with-temp-file script-file
        (insert command))
      ;; Lancer PowerShell avec élévation
      (message "⚠ Une fenêtre UAC va s'ouvrir - cliquez 'Oui' pour autoriser")
      (shell-command
       (format "powershell -Command \"Start-Process powershell -Verb RunAs -Wait -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \\\"%s\\\"'\""
               script-file)
       buf-name)
      ;; Nettoyer
      (run-with-timer 5 nil (lambda (f) (when (file-exists-p f) (delete-file f))) script-file)
      t)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Détection des gestionnaires de paquets
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--chemin-brew ()
  "Retourne le chemin vers Homebrew ou nil."
  (or (executable-find "brew")
      (and (file-executable-p "/opt/homebrew/bin/brew") "/opt/homebrew/bin/brew")
      (and (file-executable-p "/usr/local/bin/brew") "/usr/local/bin/brew")))

(defun metal-deps--brew-present-p ()
  "Retourne t si Homebrew est installé."
  (not (null (metal-deps--chemin-brew))))

(defun metal-deps--macports-present-p ()
  "Retourne t si MacPorts est installé."
  (not (null (executable-find "port"))))

(defconst metal-deps--macports-prefixe "/opt/local"
  "Racine d'une installation MacPorts.")

(defun metal-deps--macports-bibliotheques-p ()
  "Retourne t si MacPorts expose des bibliothèques liables.

Contrairement à `metal-deps--macports-present-p', ce test ne dépend
pas du PATH : le linker fouille /opt/local/lib même quand la commande
`port' est introuvable.  C'est le cas qui compte pour une compilation
native."
  (and (eq system-type 'darwin)
       (file-directory-p (expand-file-name "lib" metal-deps--macports-prefixe))))

(defun metal-deps--purger-macports (valeur)
  "Retire de VALEUR, une liste de chemins séparés, les entrées MacPorts.
Retourne nil si plus rien ne subsiste, pour que `setenv' efface la
variable au lieu de la vider."
  (when valeur
    (let ((reste (seq-remove
                  (lambda (e) (string-prefix-p metal-deps--macports-prefixe e))
                  (split-string valeur path-separator t))))
      (when reste
        (mapconcat #'identity reste path-separator)))))

(defmacro metal-deps-sans-macports (&rest corps)
  "Évaluer CORPS avec un environnement purgé de MacPorts.

MacPorts installe ses bibliothèques dans /opt/local.  Sur les machines
Apple Silicon, ces bibliothèques sont souvent en x86_64 — installation
héritée d'un ancien Mac, ou reprise par l'Assistant de migration.  Le
linker les trouve avant celles de Homebrew et échoue sur des symboles
introuvables : c'est le cas typique de libz lors du build d'epdfinfo,
qui laisse l'utilisateur devant un mur de « Undefined symbols for
architecture arm64 » sans indication de la cause.

MetalEmacs ne dépend jamais de MacPorts : on l'écarte donc purement et
simplement, mais seulement le temps de CORPS.  L'environnement de
l'utilisateur n'est pas modifié, et une installation MacPorts dont il
se sert par ailleurs reste intacte."
  (declare (indent 0) (debug t))
  `(if (not (metal-deps--macports-bibliotheques-p))
       (progn ,@corps)
     (let* ((prefixe (if (file-directory-p "/opt/homebrew")
                         "/opt/homebrew"
                       "/usr/local"))
            (process-environment (copy-sequence process-environment))
            (exec-path (seq-remove
                        (lambda (e)
                          (string-prefix-p metal-deps--macports-prefixe e))
                        exec-path)))
       (setenv "PATH" (metal-deps--purger-macports (getenv "PATH")))
       (setenv "PKG_CONFIG_PATH"
               (metal-deps--purger-macports (getenv "PKG_CONFIG_PATH")))
       (setenv "LIBRARY_PATH"
               (or (metal-deps--purger-macports (getenv "LIBRARY_PATH"))
                   (expand-file-name "lib" prefixe)))
       (setenv "CPATH"
               (or (metal-deps--purger-macports (getenv "CPATH"))
                   (expand-file-name "include" prefixe)))
       (metal-deps--journaliser
        "MacPorts détecté dans %s — écarté le temps de la compilation"
        metal-deps--macports-prefixe)
       (message "ℹ️ MacPorts (%s) écarté le temps de la compilation"
                metal-deps--macports-prefixe)
       ,@corps)))

(defun metal-deps--scoop-present-p ()
  "Retourne t si Scoop est installé."
  (or (executable-find "scoop")
      ;; Chercher dans HOME d'abord (pour les chemins avec lien symbolique)
      (file-exists-p (expand-file-name "scoop/shims/scoop.ps1" (metal-deps--home)))
      ;; Fallback vers USERPROFILE
      (file-exists-p (expand-file-name "scoop/shims/scoop.ps1" (getenv "USERPROFILE")))))

(defun metal-deps--nodejs-present-p ()
  "Retourne t si Node.js et npm sont disponibles dans le PATH."
  (and (executable-find "node") (executable-find "npm")))

(defun metal-deps--scoop-path ()
  "Retourne le chemin vers le dossier Scoop."
  (let ((scoop-home (getenv "SCOOP")))
    (cond
     ;; Variable SCOOP définie
     (scoop-home scoop-home)
     ;; Chercher dans HOME d'abord
     ((file-exists-p (expand-file-name "scoop" (metal-deps--home)))
      (expand-file-name "scoop" (metal-deps--home)))
     ;; Fallback vers USERPROFILE
     (t (expand-file-name "scoop" (getenv "USERPROFILE"))))))

(defun metal-deps--scoop-7zip-present-p ()
  "Retourne t si 7zip est installé via Scoop."
  (and (metal-deps--scoop-present-p)
       (or (executable-find "7z")
           (file-exists-p (expand-file-name "apps/7zip/current/7z.exe" (metal-deps--scoop-path))))))

(defun metal-deps--scoop-ensure-7zip ()
  "S'assure que 7zip est installé via Scoop. Retourne t si OK."
  (when (and (eq system-type 'windows-nt)
             (metal-deps--scoop-present-p))
    (unless (metal-deps--scoop-7zip-present-p)
      (message "📦 Installation de 7zip (requis par Scoop)...")
      (call-process "powershell" nil nil nil "-Command" "scoop install 7zip")
      ;; Mettre à jour le PATH
      (let ((7zip-path (expand-file-name "apps/7zip/current" (metal-deps--scoop-path))))
        (when (file-exists-p 7zip-path)
          (setenv "PATH" (concat 7zip-path ";" (getenv "PATH")))
          (add-to-list 'exec-path 7zip-path)))
      (message "✓ 7zip installé"))
    t))

(defun metal-deps--apt-present-p ()
  "Retourne t si apt est disponible."
  (not (null (executable-find "apt"))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Détection des outils
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--xcode-present-p ()
  "Retourne t si Xcode Command Line Tools est installé."
  (and (eq system-type 'darwin)
       (file-exists-p "/Library/Developer/CommandLineTools")))

(defun metal-deps--home-configure-p ()
  "Retourne t si HOME est configuré sur Windows."
  (and (eq system-type 'windows-nt)
       (getenv "HOME")
       (file-directory-p (getenv "HOME"))))

(defun metal-deps--find-git-bin ()
  "Trouve un répertoire bin/cmd Git contenant git.exe. 
Retourne le répertoire ou nil. Aligné avec early-init.el."
  (when (eq system-type 'windows-nt)
    (let* ((home (metal-deps--home))
           (candidates
            (list
             ;; Git for Windows (winget / installeur officiel)
             "C:/Program Files/Git/cmd"
             "C:/Program Files/Git/bin"
             "C:/Program Files (x86)/Git/bin"
             ;; Scoop (installation par utilisateur)
             (expand-file-name "scoop/apps/git/current/bin" home)
             (expand-file-name "scoop/apps/git/current/cmd" home)
             (expand-file-name "scoop/shims" home)
             ;; Autres gestionnaires / emplacements connus
             "C:/ProgramData/chocolatey/bin"
             "C:/tools/git/bin"
             "C:/Git/bin"
             (expand-file-name "AppData/Local/Programs/Git/bin" home))))
      (catch 'found
        (dolist (dir candidates)
          (when (and (stringp dir)
                     (file-exists-p (expand-file-name "git.exe" dir)))
            (throw 'found dir)))
        nil))))

(defun metal-deps--git-present-p ()
  "Retourne t si Git est disponible.
Sur Windows, utilise la détection complète (PATH + emplacements standard,
même logique que early-init.el).  Ailleurs, vérifie simplement le PATH."
  (if (eq system-type 'windows-nt)
      (or (executable-find "git")
          (not (null (metal-deps--find-git-bin))))
    (not (null (executable-find "git")))))

(defun metal-deps--miniconda-homebrew-path ()
  "Retourne le chemin Miniconda installé via Homebrew, ou nil."
  (cl-find-if #'file-exists-p
              '("/opt/homebrew/Caskroom/miniconda"
                "/usr/local/Caskroom/miniconda")))

(defun metal-deps--miniconda-present-p ()
  "Retourne t si Miniconda/Anaconda est installé."
  (or (executable-find "conda")
      ;; Installation standard utilisateur
      (file-exists-p (expand-file-name "miniconda3" (metal-deps--home)))
      (file-exists-p (expand-file-name "anaconda3" (metal-deps--home)))
      ;; Homebrew (macOS) - dossier Caskroom
      (metal-deps--miniconda-homebrew-path)
      ;; Windows - Scoop (méthode préférée)
      (and (eq system-type 'windows-nt)
           (or (file-exists-p (expand-file-name "scoop/apps/miniconda3/current" (metal-deps--home)))
               (file-exists-p (expand-file-name "scoop/apps/miniconda3/current" (getenv "USERPROFILE")))))))

(defun metal-deps--quarto-present-p ()
  "Retourne t si Quarto est installé.
Sur macOS, regarde aussi le bundle /Applications/quarto : le .pkg (que
le cask Homebrew délègue à `installer') n'expose `quarto' que par un
lien dans /usr/local/bin, dossier qu'il crée au besoin et qu'Emacs
n'avait alors aucune raison d'avoir dans `exec-path'.  Le dossier bin
du bundle est ajouté au PATH de la session, pour que Quarto soit
utilisable aussitôt, sans redémarrer Emacs."
  (or (not (null (executable-find "quarto")))
      (and (eq system-type 'darwin)
           (file-executable-p "/Applications/quarto/bin/quarto")
           (metal-deps--ajouter-au-path "/Applications/quarto/bin"))))

(defun metal-deps--swipl-present-p ()
  "Retourne t si SWI-Prolog est installé.
Cherche `swipl' dans le PATH, et sur macOS aussi dans le bundle
applicatif officiel (/Applications/SWI-Prolog.app), où l'installeur
.dmg place l'exécutable hors du PATH."
  (or (not (null (executable-find "swipl")))
      (and (eq system-type 'darwin)
           (file-executable-p
            "/Applications/SWI-Prolog.app/Contents/MacOS/swipl"))))

;; --- Serveur epdfinfo : enveloppes tolérantes ---------------------------
;; L'Assistant doit rester affichable même si metal-pdf-serveur.el n'a pas
;; pu se charger.  Les deux fonctions ci-dessous dégradent proprement au
;; lieu de faire échouer tout le rendu du tableau.

(defun metal-deps--epdfinfo-accorde-p ()
  "Retourne non-nil si le serveur epdfinfo est accordé au Lisp épinglé."
  (and (fboundp 'metal-pdf-serveur-accorde-p)
       (metal-pdf-serveur-accorde-p)))

(defun metal-deps--epdfinfo-etat-ligne ()
  "Ligne d'état du serveur epdfinfo, ou un repli si le module est absent."
  (if (fboundp 'metal-pdf-serveur-etat-ligne)
      (metal-pdf-serveur-etat-ligne)
    "module metal-pdf-serveur non chargé"))

(defun metal-deps--msys2-present-p ()
  "Retourne non-nil si MSYS2 est installé (Windows)."
  (and (fboundp 'metal-pdf-serveur-msys2-present-p)
       (metal-pdf-serveur-msys2-present-p)))

(defun metal-deps--epdfinfo-installable-p ()
  "Retourne non-nil si l'entrée « Serveur epdfinfo » doit s'afficher.
Sous Windows dès que MSYS2 est là ; ailleurs dès que pdf-tools est en
place, puisque l'accord s'y vérifie aussi — le bouton y recompile le
serveur."
  (if (eq system-type 'windows-nt)
      ;; Avec une archive publiée, MSYS2 n'est plus un préalable.
      (or (and (fboundp 'metal-pdf-serveur-archive-offerte-p)
               (metal-pdf-serveur-archive-offerte-p))
          (and (fboundp 'metal-pdf-serveur-archive-p)
               (metal-pdf-serveur-archive-p))
          (metal-deps--msys2-present-p))
    (metal-deps--epdfinfo-present-p)))

(defun metal-deps--pdftotext-msys2 ()
  "Chemin de pdftotext.exe fourni par MSYS2 (à côté d'epdfinfo.exe), ou nil.
Le serveur epdfinfo tire poppler, dont les utilitaires s'installent dans
ucrt64/bin — dossier absent du PATH, d'où ce test explicite."
  (when (and (eq system-type 'windows-nt)
             (fboundp 'metal-pdf-serveur-programme))
    (let ((epdfinfo (metal-pdf-serveur-programme)))
      (when epdfinfo
        (let ((exe (expand-file-name "pdftotext.exe"
                                     (file-name-directory epdfinfo))))
          (and (file-executable-p exe) exe))))))

(defun metal-deps--poppler-present-p ()
  "Retourne t si Poppler est installé.
Sous Windows, ce qui compte est `pdftotext' (import de calendriers PDF,
metal-pdf-ics) : fourni par Scoop dans le PATH, ou par MSYS2 avec le
serveur epdfinfo."
  (if (eq system-type 'windows-nt)
      (and (or (executable-find "pdftotext")
               (metal-deps--pdftotext-msys2))
           t)
    (or (executable-find "pdfinfo")
        (executable-find "pdftoppm"))))

(defun metal-deps--poppler-description ()
  "Ligne descriptive de Poppler dans l'Assistant (Windows seulement)."
  (when (eq system-type 'windows-nt)
    (if (and (not (executable-find "pdftotext"))
             (metal-deps--pdftotext-msys2))
        "Import de calendriers PDF — fourni par MSYS2"
      "Import de calendriers PDF (pdftotext)")))

(defun metal-deps--ghostscript-present-p ()
  "Retourne t si Ghostscript (gs) est installé.
Ghostscript est le moteur de rendu par défaut de `doc-view', utilisé
pour afficher les PDF sur les Mac < 14 où pdf-tools n'est pas proposé.
Sans lui, doc-view ne peut pas rasteriser et affiche le source brut."
  (not (null (executable-find "gs"))))

(defun metal-deps--miktex-present-p ()
  "Retourne t si MiKTeX est installé (via Scoop)."
  (and (eq system-type 'windows-nt)
       (or (executable-find "xelatex")
           (let ((miktex-bin (expand-file-name
                              "scoop/apps/miktex/current/texmfs/install/miktex/bin/x64"
                              (metal-deps--home))))
             (file-exists-p (expand-file-name "xelatex.exe" miktex-bin))))))

(defun metal-deps--drawio-present-p ()
  "Retourne t si draw.io Desktop est installé."
  (or (executable-find "drawio")
      ;; macOS : application dans /Applications
      (and (eq system-type 'darwin)
           (file-exists-p "/Applications/draw.io.app"))
      ;; Windows : Scoop
      (and (eq system-type 'windows-nt)
           (file-exists-p (expand-file-name
                           "scoop/apps/draw.io/current/draw.io.exe"
                           (metal-deps--home))))
      ;; Linux : vérifier le .desktop ou le binaire
      (and (eq system-type 'gnu/linux)
           (or (executable-find "drawio")
               (file-exists-p "/usr/bin/drawio")))))

(defun metal-deps--ripgrep-present-p ()
  "Retourne t si ripgrep (rg) est installé."
  (not (null (executable-find "rg"))))

(defun metal-deps--ffmpeg-present-p ()
  "Retourne t si FFmpeg est installé avec son lecteur ffplay.
C'est ffplay que le secrétaire d'assemblée utilise pour faire écouter
les extraits de voix des intervenants."
  (not (null (executable-find "ffplay"))))

(defun metal-deps--chemin-epdfinfo ()
  "Retourne le chemin d'un serveur epdfinfo utilisable, ou nil.

Trois défauts corrigés ici.

Le SUFFIXE : sous Windows le binaire s'appelle `epdfinfo.exe'.  Aucun
candidat ne le portait, donc `file-executable-p' échouait sur tous, et
un serveur fraîchement installé restait invisible pour l'Assistant.

Le MOTIF `elpa/pdf-tools-*/' : il était passé tel quel à
`file-executable-p', qui ne développe pas les jokers.  Cette entrée n'a
jamais rien trouvé, sur aucune plateforme.  `file-expand-wildcards' s'en
charge.

Les EMPLACEMENTS WINDOWS : le serveur ne s'y compile pas.  Il vient du
paquet MSYS2, dont `metal-pdf-serveur.el' connaît le chemin, ou du
binaire portable livré avec MetalEmacs que `metal-pdf.el' consulte déjà.
Aucun des deux n'était cherché ici."
  (let* ((home (metal-deps--home))
         (suffixes (if (eq system-type 'windows-nt) '("" ".exe") '("")))
         (candidats
          (append
           ;; Ce que pdf-tools lancera effectivement, s'il est branché.
           (and (boundp 'pdf-info-epdfinfo-program)
                (stringp pdf-info-epdfinfo-program)
                (list pdf-info-epdfinfo-program))
           ;; Windows : le binaire fourni par le paquet MSYS2.
           (and (fboundp 'metal-pdf-serveur-programme)
                (let ((exe (metal-pdf-serveur-programme)))
                  (and exe (list exe))))
           (list
            (expand-file-name "straight/build/pdf-tools/epdfinfo" user-emacs-directory)
            ;; Repli portable, déjà consulté par `metal-pdf.el'.
            (expand-file-name "pdf-tools/epdfinfo" user-emacs-directory)
            (expand-file-name ".emacs.d/straight/build/pdf-tools/epdfinfo" home))
           (file-expand-wildcards
            (expand-file-name "elpa/pdf-tools-*/epdfinfo" user-emacs-directory)))))
    (cl-find-if
     #'file-executable-p
     (cl-loop for c in candidats
              append (mapcar (lambda (suffixe) (concat c suffixe)) suffixes)))))

(defun metal-deps--epdfinfo-present-p ()
  "Retourne t si epdfinfo est compilé et exécutable."
  (not (null (metal-deps--chemin-epdfinfo))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Gestionnaires de paquets
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-homebrew ()
  "Installe Homebrew sur macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Homebrew n'est disponible que sur macOS"))
  (if (metal-deps--brew-present-p)
      (message "✓ Homebrew déjà installé")
    (metal-deps--journaliser "Installation de Homebrew")
    ;; Le script officiel appelle `sudo' et attend une touche : les deux
    ;; exigent un vrai terminal.  Lancé dans un tampon Emacs, il affiche
    ;; le mot de passe en clair puis reste bloqué faute de pouvoir le lire.
    (let ((cmd "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""))
      (metal-deps--lancer-dans-terminal cmd "Installation de Homebrew")
      (message "Installation de Homebrew lancée dans Terminal.app…"))))

(defun metal-deps-desinstaller-homebrew ()
  "Désinstalle Homebrew sur macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Homebrew n'est disponible que sur macOS"))
  (if (not (metal-deps--brew-present-p))
      (message "Homebrew n'est pas installé")
    (when (yes-or-no-p "⚠ Ceci supprimera aussi tous les paquets installés via Homebrew. Continuer ? ")
      (metal-deps--journaliser "Désinstallation de Homebrew")
      (let ((cmd "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/uninstall.sh)\""))
        (metal-deps--lancer-dans-terminal cmd "Désinstallation de Homebrew")
        (message "Désinstallation de Homebrew lancée dans Terminal.app…")))))

(defun metal-deps-installer-scoop ()
  "Installe Scoop sur Windows (sans privilèges admin)."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "Scoop n'est disponible que sur Windows"))
  (if (metal-deps--scoop-present-p)
      (message "✓ Scoop déjà installé")
    (metal-deps--journaliser "Installation de Scoop")
    (message "📦 Installation de Scoop en cours...")
    ;; Configurer SCOOP vers HOME pour éviter les problèmes d'accents
    (let* ((scoop-dir (expand-file-name "scoop" (metal-deps--home)))
           (cmd (format "powershell -Command \"$env:SCOOP = '%s'; [Environment]::SetEnvironmentVariable('SCOOP', '%s', 'User'); Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force; irm get.scoop.sh | iex\""
                        scoop-dir scoop-dir)))
      (metal-console-lancer cmd "*Scoop Install*"))
    ;; Mettre à jour le PATH pour cette session
    (let ((scoop-shims (expand-file-name "scoop/shims" (metal-deps--home))))
      (when (file-exists-p scoop-shims)
        (setenv "PATH" (concat scoop-shims ";" (getenv "PATH")))
        (add-to-list 'exec-path scoop-shims)))
    (message "📦 Installation de Scoop lancée. Redémarrez Emacs après l'installation.")))

(defun metal-deps--ligne-node-pour-macos ()
  "Retourne la ligne majeure de Node.js compatible avec ce macOS.
Les binaires Node ont un macOS minimum (deployment target) qui monte
avec les versions :
- macOS >= 11 (Big Sur+) : dernière LTS (laisser nil → « latest LTS »)
- macOS 10.15 (Catalina) : Node 18.x (dernière ligne au minimum 10.15)
- macOS 10.14 et antérieur : Node 16.x (au-delà, .pkg non installable)
Retourne une chaîne « latest-vXX.x » identifiant le dossier de release,
ou nil pour « dernière LTS » (résolue séparément)."
  (let ((v (metal-deps--version-macos)))
    (cond
     ((null v) "latest-v18.x")              ; prudence si version indéterminée
     ((>= (car v) 11) nil)                  ; Big Sur+ : dernière LTS
     ((and (= (car v) 10) (= (nth 1 v) 15)) "latest-v18.x")  ; Catalina
     (t "latest-v16.x"))))                  ; Mojave et antérieur

(defun metal-deps--derniere-lts-node ()
  "Interroge l'index Node.js et retourne le numéro de la dernière LTS.
Ex: \"v24.15.0\".  Retourne nil en cas d'échec réseau ou de parsing."
  (ignore-errors
    (with-temp-buffer
      (let ((url-request-method "GET"))
        (when (= 0 (call-process "curl" nil t nil "-fsSL"
                                 "https://nodejs.org/dist/index.json"))
          (goto-char (point-min))
          (let* ((data (json-parse-buffer :object-type 'alist
                                          :array-type 'list))
                 (lts (cl-find-if
                       (lambda (rel)
                         (let ((l (alist-get 'lts rel)))
                           ;; json-parse-buffer rend `false' JSON comme :false
                           ;; et une string (nom de LTS) sinon.
                           (and l (stringp l))))
                       data)))
            (and lts (alist-get 'version lts))))))))

(defun metal-deps--url-pkg-node ()
  "Construit l'URL du .pkg Node.js adapté à ce macOS.
Privilégie la dernière LTS sur macOS récent ; plafonne sur les anciens."
  (let ((ligne (metal-deps--ligne-node-pour-macos)))
    (if ligne
        ;; macOS ancien : dossier de ligne figé (latest-v18.x / latest-v16.x).
        ;; On lit SHASUMS256.txt pour extraire le numéro de version exact
        ;; (le .pkg n'y figure pas toujours, mais les .tar.* oui), puis on
        ;; construit l'URL du .pkg à partir de ce numéro.
        (let* ((base (format "https://nodejs.org/download/release/%s/" ligne))
               (ver (ignore-errors
                      (with-temp-buffer
                        (when (= 0 (call-process
                                    "curl" nil t nil "-fsSL"
                                    (concat base "SHASUMS256.txt")))
                          (goto-char (point-min))
                          (when (re-search-forward
                                 "node-\\(v[0-9]+\\.[0-9]+\\.[0-9]+\\)-darwin"
                                 nil t)
                            (match-string 1)))))))
          (and ver (format "%snode-%s.pkg" base ver)))
      ;; macOS récent : dernière LTS via l'index JSON.
      (let ((ver (metal-deps--derniere-lts-node)))
        (and ver (format "https://nodejs.org/dist/%s/node-%s.pkg" ver ver))))))

(defun metal-deps--installer-nodejs-pkg ()
  "Télécharge le .pkg Node.js adapté au macOS et l'ouvre pour installation.
L'étudiant n'a plus qu'à double-cliquer « Continuer » dans l'installeur
Apple.  Évite toute compilation Homebrew (lente/impossible sur vieux Mac)."
  (let ((url (metal-deps--url-pkg-node)))
    (if (not url)
        (metal-deps--afficher-aide
         "Installer Node.js — téléchargement impossible"
         (concat
          "Impossible de déterminer la version de Node.js à télécharger\n"
          "(réseau indisponible ?).\n\n"
          "Téléchargez manuellement l'installeur .pkg depuis :\n"
          "  https://nodejs.org/en/download\n\n"
          "Choisissez « macOS Installer (.pkg) », puis double-cliquez\n"
          "le fichier téléchargé pour l'installer."))
      (let* ((dest (expand-file-name
                    (file-name-nondirectory url) "~/Downloads"))
             (buf (metal-console-nom "Installation Node.js")))
        (metal-deps--journaliser "Installation de Node.js via .pkg : %s" url)
        (with-current-buffer (get-buffer-create buf)
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (format "Téléchargement de Node.js…\n  %s\n\n" url))
            (insert "L'installeur Apple s'ouvrira automatiquement à la fin.\n"
                    "Suivez les étapes (« Continuer » / « Installer »).\n")))
        (display-buffer buf)
        ;; Télécharger puis ouvrir le .pkg (open déclenche l'installeur Apple).
        ;; `-sS' (silent + show-errors) supprime la barre de progression de
        ;; curl — qui s'affiche avec des retours chariot ^M illisibles dans
        ;; un buffer Emacs — tout en conservant les messages d'erreur.
        ;; (On évite `--no-progress-meter', absent du curl 7.64 de Catalina.)
        (let* ((cmd (format
                     "curl -fSL -sS -o %s %s && echo TERMINE && open %s"
                     (shell-quote-argument dest)
                     (shell-quote-argument url)
                     (shell-quote-argument dest)))
               (proc (start-process-shell-command
                      "metal-node-pkg" buf cmd)))
          ;; Filtre de console : la sortie de curl s'affiche au fil de
          ;; l'eau au lieu d'attendre un clic dans la fenêtre.
          (set-process-filter proc #'metal-console--filtre)
          (set-process-sentinel
           proc
           (lambda (_p event)
             (with-current-buffer (get-buffer-create buf)
               (let ((inhibit-read-only t))
                 (goto-char (point-max))
                 (if (string-match-p "finished" event)
                     (insert "\n✓ Installeur ouvert.  Terminez l'installation,\n"
                             "  puis cliquez « Rafraîchir » dans l'Assistant.\n")
                   (insert (format "\n⚠ Problème : %s\n" (string-trim event))))))
             (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))))

(defun metal-deps--ajouter-au-path (dir)
  "Ajoute DIR à `exec-path' et au PATH de la session s'il existe.
Idempotente : n'ajoute rien si DIR est déjà présent (comparaison par
chemin absolu).  Retourne t si DIR a été ajouté ou était déjà là, nil
s'il n'existe pas.  Rend un binaire fraîchement installé visible par
`executable-find' sans redémarrer Emacs."
  (when (and dir (file-directory-p dir))
    (add-to-list 'exec-path dir)
    (let ((path (or (getenv "PATH") ""))
          (sep (if (eq system-type 'windows-nt) ";" ":")))
      (unless (cl-find dir (split-string path sep t)
                       :test (lambda (a b)
                               (string-equal (expand-file-name a)
                                             (expand-file-name b))))
        (setenv "PATH" (concat dir sep path))
        ;; Un nouveau répertoire dans le PATH peut rendre visible un
        ;; binaire jusque-là introuvable : les « absent » mémoïsés sont
        ;; périmés.
        (metal-deps--cache-vider)
        (metal-deps--journaliser "PATH rafraîchi : %s ajouté à la session" dir)))
    t))

(defun metal-deps--rafraichir-path-scoop ()
  "Ajoute le dossier des shims Scoop à `exec-path' et au PATH de la session.
Sur Windows, un paquet fraîchement installé via Scoop (node, npm…) crée
son shim dans `~/scoop/shims', mais Emacs a capturé son environnement au
démarrage : `executable-find' ne le voit donc pas avant un redémarrage.
Cette fonction rend le shim visible IMMÉDIATEMENT, sans redémarrer.
Idempotente : n'ajoute rien si le dossier est déjà présent."
  (when (eq system-type 'windows-nt)
    (metal-deps--ajouter-au-path
     (expand-file-name "shims" (metal-deps--scoop-path)))))

(defun metal-deps--rafraichir-path-agent (spec)
  "Rafraîchit le PATH de session pour l'agent décrit par SPEC.
Couvre les emplacements d'installation courants selon l'OS, afin que la
commande de l'agent (`:commande') soit visible sans redémarrer Emacs :
- shims Scoop (Windows) ;
- ~/.local/bin (installeurs curl/bash macOS/Linux, ex. agy) ;
- %LOCALAPPDATA%/agy/bin (installeur PowerShell d'Antigravity) ;
- prefix npm utilisateur ~/.npm-global/bin (Linux)."
  (ignore spec)
  (metal-deps--rafraichir-path-scoop)
  (metal-deps--ajouter-au-path (expand-file-name "~/.local/bin"))
  (metal-deps--ajouter-au-path (expand-file-name "~/.npm-global/bin"))
  (when (eq system-type 'windows-nt)
    (let ((localappdata (or (getenv "LOCALAPPDATA")
                            (expand-file-name "AppData/Local" "~"))))
      (metal-deps--ajouter-au-path
       (expand-file-name "agy/bin" localappdata)))))

(defun metal-deps-installer-nodejs ()
  "Installe Node.js (et npm) selon l'OS (et la version sur macOS).
- macOS >= 14 (Sonoma+) : Homebrew (brew install node — bottle, rapide),
                          Intel comme Apple Silicon
- macOS < 14            : installeur .pkg officiel (évite la compilation
                          Homebrew depuis la source, faute de bottle)
- Linux                 : affiche les commandes apt/dnf/pacman (nécessite sudo)
- Windows               : utilise Scoop si disponible, sinon pointe vers nodejs.org"
  (interactive)
  (cond
   ;; Déjà installé
   ((metal-deps--nodejs-present-p)
    (message "✓ Node.js déjà installé (npm version : %s)"
             (string-trim (shell-command-to-string "npm --version"))))
   ;; macOS : >= 14 → Homebrew ; < 14 → .pkg officiel
   ((eq system-type 'darwin)
    (if (metal-deps--macos-moderne-p)
        ;; macOS moderne : bottle disponible, installation rapide via Homebrew
        (if (executable-find "brew")
            (when (yes-or-no-p "Installer Node.js via Homebrew (brew install node) ? ")
              (metal-deps--journaliser "Installation de Node.js via Homebrew (Apple Silicon)")
              (let ((compilation-buffer-name-function
                     (lambda (_) (metal-console-nom "Installation Node.js"))))
                ;; COMINT = t : buffer interactif.  brew demande « Do you want
                ;; to proceed? [y/n] » ; sans comint, le buffer est en lecture
                ;; seule et « y » déclenche « y is undefined » au lieu d'être
                ;; transmis au processus.  Depuis la version 4.2, la même
                ;; garantie vaut pour `metal-console-lancer' ; ce cas-ci reste
                ;; sur `compile' parce qu'il dépend de
                ;; `compilation-finish-functions' pour rafraîchir le PATH.
                (metal-console--selectionner-plus-tard
                 (compile (metal-deps--brew-non-interactif "brew install node")
                          t))))
          (metal-deps--afficher-aide
           "Installer Node.js — Homebrew requis"
           (concat
            "Homebrew n'est pas installé.\n\n"
            "Installez d'abord Homebrew via la section « 📦 Gestionnaires de\n"
            "paquets » de l'Assistant (bouton [Installer] à côté de Homebrew),\n"
            "puis revenez ici pour installer Node.js.")))
      ;; macOS < 14 : pas de bottle → Homebrew compilerait tout depuis la
      ;; source (node → ada-url → llvm…).  On passe par l'installeur .pkg
      ;; officiel.
      (when (yes-or-no-p
             "Installer Node.js via l'installeur officiel (.pkg) ? ")
        (metal-deps--installer-nodejs-pkg))))
   ;; Linux : instructions manuelles (sudo requis)
   ((eq system-type 'gnu/linux)
    (metal-deps--afficher-aide
     "Installer Node.js sur Linux"
     (concat
      "Node.js (qui inclut npm) doit être installé via votre gestionnaire de\n"
      "paquets système.  Ouvrez un terminal et exécutez selon votre distribution :\n\n"
      "  Debian / Ubuntu / ChromeOS Linux :\n"
      "    sudo apt update\n"
      "    sudo apt install -y nodejs npm\n\n"
      "  Fedora / RHEL :\n"
      "    sudo dnf install -y nodejs npm\n\n"
      "  Arch Linux :\n"
      "    sudo pacman -S nodejs npm\n\n"
      "Documentation officielle :\n"
      "  https://nodejs.org/en/download/package-manager\n\n"
      "Note : si « npm install -g » échoue plus tard avec EACCES,\n"
      "configurez npm pour installer en mode utilisateur :\n\n"
      "  mkdir -p ~/.npm-global\n"
      "  npm config set prefix ~/.npm-global\n"
      "  echo 'export PATH=~/.npm-global/bin:$PATH' >> ~/.bashrc\n"
      "  source ~/.bashrc\n\n"
      "Une fois Node.js installé, revenez à l'Assistant et cliquez sur\n"
      "« Rafraîchir » pour voir les agents IA disponibles à l'installation.")))
   ;; Windows : Scoop si disponible
   ((eq system-type 'windows-nt)
    (if (metal-deps--scoop-present-p)
        (progn
          (metal-deps--journaliser "Installation de Node.js via Scoop")
          (when (yes-or-no-p "Installer Node.js via Scoop (scoop install nodejs) ? ")
            (let ((buf (compile "scoop install nodejs" t)))
              (metal-console--selectionner-plus-tard buf)
              ;; `compile' est asynchrone : rafraîchir le PATH de la
              ;; session et re-rendre l'Assistant UNE FOIS l'installation
              ;; terminée, pour que `node' apparaisse installé sans
              ;; redémarrer Emacs.
              (when (bufferp buf)
                (with-current-buffer buf
                  (setq-local
                   compilation-finish-functions
                   (list
                    (lambda (_compil-buf _msg)
                      (metal-deps--rafraichir-path-scoop)
                      (if (metal-deps--nodejs-present-p)
                          (metal-deps--journaliser
                           "Node.js détecté après installation (sans redémarrage)")
                        (metal-deps--journaliser
                         "Node.js installé mais non détecté ; redémarrage peut être requis"))
                      (when (fboundp 'metal-deps-afficher-etat)
                        (run-with-timer 0.5 nil #'metal-deps-afficher-etat t))))))))))
      (metal-deps--afficher-aide
       "Installer Node.js sur Windows"
       (concat
        "Deux options pour installer Node.js sur Windows :\n\n"
        "1. Via Scoop (recommandé, sans admin) :\n"
        "   Installez d'abord Scoop via la section « 📦 Gestionnaires de paquets »\n"
        "   de l'Assistant, puis revenez ici cliquer sur Installer.\n\n"
        "2. Installateur officiel :\n"
        "   https://nodejs.org/en/download/\n\n"
        "Une fois Node.js installé, cliquez « Rafraîchir » dans l'Assistant."))))
   (t (user-error "OS non supporté pour l'installation automatique de Node.js"))))

(defun metal-deps-desinstaller-nodejs ()
  "Désinstalle Node.js + npm selon l'OS.
Avertit que d'autres outils peuvent en dépendre (yarn, Electron, etc.)."
  (interactive)
  (cond
   ((not (metal-deps--nodejs-present-p))
    (message "Node.js n'est pas installé"))
   ;; macOS : >= 14 → brew uninstall ; < 14 → suppression manuelle (.pkg)
   ((eq system-type 'darwin)
    (if (metal-deps--macos-moderne-p)
        ;; macOS moderne : installé via Homebrew
        (if (executable-find "brew")
            (when (yes-or-no-p
                   "Désinstaller Node.js (brew uninstall node) ?  D'autres outils peuvent en dépendre. ")
              (metal-deps--journaliser "Désinstallation Node.js via Homebrew")
              (let ((compilation-buffer-name-function
                     (lambda (_) (metal-console-nom "Désinstallation Node.js"))))
                (metal-console--selectionner-plus-tard
                 (compile (metal-deps--brew-non-interactif "brew uninstall node && brew autoremove")
                          t))))
          (metal-deps--afficher-aide
           "Désinstaller Node.js"
           (concat
            "Node.js a été installé via Homebrew, mais la commande « brew »\n"
            "est introuvable dans le PATH.  Ouvrez un terminal, assurez-vous\n"
            "que Homebrew est accessible, puis exécutez :\n\n"
            "  brew uninstall node")))
      ;; Intel : installé via l'installeur .pkg → suppression manuelle
      (metal-deps--afficher-aide
       "Désinstaller Node.js"
       (concat
        "Node.js a été installé via l'installeur officiel (.pkg).\n"
        "Apple ne fournit pas de désinstalleur ; supprimez les fichiers\n"
        "installés.  Ouvrez un terminal et exécutez :\n\n"
        "  sudo rm -rf /usr/local/bin/node /usr/local/bin/npm \\\n"
        "    /usr/local/bin/npx /usr/local/include/node \\\n"
        "    /usr/local/lib/node_modules \\\n"
        "    /usr/local/share/man/man1/node.1 \\\n"
        "    /usr/local/share/doc/node\n\n"
        "Vérifiez ensuite que plus rien ne répond :\n"
        "  which node    (ne doit rien afficher)\n\n"
        "Note : d'autres outils (yarn, applications Electron) peuvent\n"
        "dépendre de Node.js."))))
   ;; Linux : instructions manuelles
   ((eq system-type 'gnu/linux)
    (metal-deps--afficher-aide
     "Désinstaller Node.js sur Linux"
     (concat
      "Selon votre gestionnaire de paquets, ouvrez un terminal et exécutez :\n\n"
      "  Debian / Ubuntu / ChromeOS Linux :\n"
      "    sudo apt purge nodejs npm && sudo apt autoremove\n\n"
      "  Fedora / RHEL :\n"
      "    sudo dnf remove nodejs npm\n\n"
      "  Arch Linux :\n"
      "    sudo pacman -R nodejs npm\n\n"
      "⚠ Attention : d'autres outils sur votre système peuvent dépendre de\n"
      "Node.js (yarn, certaines applications Electron, etc.).  Vérifiez\n"
      "avant de désinstaller.")))
   ;; Windows : Scoop si utilisé
   ((eq system-type 'windows-nt)
    (if (metal-deps--scoop-present-p)
        (when (yes-or-no-p
               "Désinstaller Node.js (scoop uninstall nodejs -p) ?  Les paquets npm globaux (agents IA) partiront aussi. ")
          (metal-deps--journaliser "Désinstallation Node.js via Scoop")
          (metal-console--selectionner-plus-tard
           (compile "scoop uninstall nodejs -p" t)))
      (metal-deps--afficher-aide
       "Désinstaller Node.js sur Windows"
       "Désinstaller via :\n  • Panneau de configuration > Programmes\n  • ou la commande Scoop si vous l'avez utilisée à l'install")))))

(defun metal-deps--scoop-add-extras-bucket ()
  "Ajoute le bucket 'extras' à Scoop si nécessaire."
  (when (and (eq system-type 'windows-nt)
             (metal-deps--scoop-present-p))
    (let* ((scoop-shims (expand-file-name "scoop/shims" (metal-deps--home)))
           (scoop-cmd (expand-file-name "scoop.cmd" scoop-shims))
           (buckets (if (file-exists-p scoop-cmd)
                        (shell-command-to-string (format "\"%s\" bucket list 2>nul" scoop-cmd))
                      (shell-command-to-string "scoop bucket list 2>nul"))))
      (unless (string-match-p "extras" buckets)
        (message "📦 Ajout du bucket 'extras' à Scoop...")
        (if (file-exists-p scoop-cmd)
            (call-process scoop-cmd nil nil nil "bucket" "add" "extras")
          (shell-command "scoop bucket add extras"))))))

(defun metal-deps-desinstaller-scoop ()
  "Affiche les instructions de désinstallation de Scoop sur Windows.

`scoop uninstall scoop' exige une confirmation interactive (Read-Host)
qu'un processus lancé par Emacs ne peut pas fournir, et une suppression
manuelle par `Remove-Item' échoue sur les jonctions que Scoop crée.  On
dirige donc l'utilisateur vers la commande officielle, à lancer lui-même
dans une invite de commandes (cmd) ou PowerShell."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "Scoop n'est disponible que sur Windows"))
  (if (not (metal-deps--scoop-present-p))
      (message "Scoop n'est pas installé")
    (let ((buf-name "*Désinstaller Scoop*"))
      (with-current-buffer (get-buffer-create buf-name)
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert "Désinstallation de Scoop\n")
          (insert "════════════════════════\n\n")
          (insert "Ouvrez une invite de commandes (cmd) ou PowerShell,\n")
          (insert "puis lancez cette commande :\n\n")
          (insert "    scoop uninstall scoop\n\n")
          (insert "Répondez « y » lorsque Scoop demande confirmation.\n")
          (insert "Ceci supprimera Scoop ainsi que tous les paquets\n")
          (insert "installés via Scoop.\n"))
        (goto-char (point-min))
        (view-mode 1)
        ;; Afficher le buffer comme onglet dans la tab-line de la fenêtre.
        (when (featurep 'tab-line)
          (setq-local tab-line-exclude nil)
          (tab-line-mode 1)))
      (switch-to-buffer buf-name)
      (metal-deps--journaliser "Instructions de désinstallation de Scoop affichées")
      (message "Pour désinstaller Scoop, lancez « scoop uninstall scoop » dans cmd."))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Git for Windows (via winget)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--winget-disponible-p ()
  "Retourne non-nil si la commande `winget' est disponible (Windows)."
  (and (eq system-type 'windows-nt)
       (executable-find "winget")))

(defun metal-deps-installer-git ()
  "Installe Git for Windows via winget, en mode silencieux.
Sur Windows, early-init.el tente déjà cette installation au démarrage si Git
est absent ; cette commande sert de point d'entrée manuel depuis l'Assistant.
Si winget est indisponible, affiche les méthodes d'installation alternatives."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "Cette installation de Git est réservée à Windows"))
  (if (metal-deps--git-present-p)
      (message "✓ Git déjà disponible")
    (if (not (metal-deps--winget-disponible-p))
        ;; winget absent : on ne peut pas installer automatiquement.
        (metal-deps--afficher-aide
         "Installer Git — winget indisponible"
         (concat
          "winget n'est pas disponible sur ce système.\n\n"
          "Installez Git for Windows par l'une de ces méthodes, puis\n"
          "redémarrez MetalEmacs :\n\n"
          "  • Téléchargement officiel :\n"
          "      https://git-scm.com/download/win\n\n"
          "  • Scoop (sans droits administrateur) :\n"
          "      scoop install git\n"))
      ;; winget présent : installation silencieuse.
      (progn
        (metal-deps--journaliser "Installation de Git for Windows via winget")
        (message "📦 Installation de Git for Windows via winget...")
        (let* ((cmd (concat "winget install --id Git.Git -e --source winget "
                            "--accept-package-agreements --accept-source-agreements --silent"))
               (code (call-process "powershell" nil
                                   (get-buffer-create (metal-console-nom "Installation Git")) nil
                                   "-NoProfile" "-ExecutionPolicy" "Bypass"
                                   "-Command" cmd)))
          (if (and (numberp code) (= code 0))
              (progn
                ;; winget installe Git system-wide ; le PATH du processus Emacs
                ;; courant n'est pas rafraîchi.  On ajoute l'emplacement détecté
                ;; à `exec-path' pour la session, sinon il sera pris au prochain
                ;; démarrage.
                (let ((git-bin (or (metal-deps--find-git-bin)
                                   "C:/Program Files/Git/cmd")))
                  (when (file-exists-p (expand-file-name "git.exe" git-bin))
                    (add-to-list 'exec-path git-bin)
                    (setenv "PATH" (concat git-bin ";" (getenv "PATH")))))
                (message "✓ Git for Windows installé. Redémarrez MetalEmacs si Git n'est pas détecté."))
            (message "⚠ winget a renvoyé le code %s — voir *Installation Git*." code)))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Xcode Command Line Tools (macOS)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-xcode-clt ()
  "Installe Xcode Command Line Tools sur macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Cette fonction est uniquement pour macOS"))
  (if (metal-deps--xcode-present-p)
      (message "✓ Command Line Tools déjà installé")
    (metal-deps--journaliser "Installation de Command Line Tools")
    (metal-console-lancer "xcode-select --install" "*Xcode CLT Install*")
    (message "Suivez les instructions de la fenêtre qui s'ouvre...")))

(defun metal-deps-desinstaller-xcode-clt ()
  "Désinstalle Xcode Command Line Tools sur macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Cette fonction est uniquement pour macOS"))
  (if (not (metal-deps--xcode-present-p))
      (message "Command Line Tools n'est pas installé")
    (metal-deps--journaliser "Désinstallation de Command Line Tools")
    (kill-new "sudo rm -rf /Library/Developer/CommandLineTools")
    (let ((buf (get-buffer-create "*MetalEmacs - Désinstallation*")))
      (with-current-buffer buf
        (erase-buffer)
        (insert "\n")
        (insert "  ╔═══════════════════════════════════════════════════════════╗\n")
        (insert "  ║      Désinstallation de Command Line Tools                 ║\n")
        (insert "  ╚═══════════════════════════════════════════════════════════╝\n")
        (insert "\n")
        (insert "  La commande suivante a été copiée dans le presse-papiers :\n")
        (insert "\n")
        (insert "      sudo rm -rf /Library/Developer/CommandLineTools\n")
        (insert "\n")
        (insert "  Instructions :\n")
        (insert "\n")
        (insert "    1. Ouvrez le Terminal\n")
        (insert "    2. Collez la commande (Cmd+V) et appuyez sur Entrée\n")
        (insert "    3. Entrez votre mot de passe administrateur\n")
        (insert "    4. Une fois terminé, appuyez sur Entrée ci-dessous\n")
        (insert "\n")
        (setq buffer-read-only t)
        (goto-char (point-min)))
      (tab-bar-new-tab)
      (switch-to-buffer buf)
      (delete-other-windows)
      (read-string "Appuyez sur Entrée une fois la désinstallation terminée...")
      (kill-buffer buf)
      (tab-bar-close-tab))
    (if (not (metal-deps--xcode-present-p))
        (message "✓ Command Line Tools désinstallé")
      (message "⚠ Command Line Tools toujours présent."))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Miniconda
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-miniconda ()
  "Installe Miniconda dans le dossier utilisateur (sans privilèges admin)."
  (interactive)
  (if (metal-deps--miniconda-present-p)
      (message "✓ Miniconda déjà installé")
    (metal-deps--journaliser "Installation de Miniconda")
    (pcase system-type
      ('darwin
       ;; Toujours l'installeur officiel, jamais « brew install --cask
       ;; miniconda » : ce cask porte une stanza `pkg', donc Homebrew y
       ;; délègue à `sudo installer' — invite de mot de passe inutilisable
       ;; depuis un tampon Emacs.  Le script officiel installe dans
       ;; ~/miniconda3 sans aucun privilège, ce que promet d'ailleurs la
       ;; docstring de cette commande.
       (let* ((arch (if (metal-deps--apple-silicon-p) "arm64" "x86_64"))
              (url (format "https://repo.anaconda.com/miniconda/Miniconda3-latest-MacOSX-%s.sh" arch))
              (script (expand-file-name "miniconda-installer.sh" temporary-file-directory)))
         (message "📦 Téléchargement de Miniconda...")
         (url-copy-file url script t)
         (chmod script #o755)
         (metal-console-lancer (format "bash %s -b" (shell-quote-argument script))
                               "*Miniconda Install*")))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (metal-deps--scoop-add-extras-bucket)
             (message "📦 Installation de Miniconda via Scoop...")
             (metal-console-lancer "scoop install miniconda3" "*Miniconda Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (let* ((url "https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh")
              (script (expand-file-name "miniconda-installer.sh" temporary-file-directory)))
         (message "📦 Téléchargement de Miniconda...")
         (url-copy-file url script t)
         (chmod script #o755)
         (metal-console-lancer (format "bash %s -b" script) "*Miniconda Install*"))))))

(defun metal-deps-desinstaller-miniconda ()
  "Désinstalle Miniconda."
  (interactive)
  (if (not (metal-deps--miniconda-present-p))
      (message "Miniconda n'est pas installé")
    (cond
     ((and (eq system-type 'darwin)
           (metal-deps--miniconda-homebrew-path))
      (let ((caskroom-path (metal-deps--miniconda-homebrew-path)))
        (when (yes-or-no-p (format "Supprimer Miniconda dans %s ? " caskroom-path))
          (metal-deps--journaliser "Désinstallation de Miniconda : %s" caskroom-path)
          (metal-console-lancer (format "rm -rf %s" (shell-quote-argument caskroom-path)) "*Miniconda Uninstall*")
          (let ((conda-link "/opt/homebrew/bin/conda"))
            (when (file-symlink-p conda-link)
              (delete-file conda-link)))
          (message "Désinstallation de Miniconda lancée..."))))
     ((eq system-type 'windows-nt)
      (if (metal-deps--scoop-present-p)
          (when (yes-or-no-p "Supprimer Miniconda, y compris tous les environnements conda ? ")
            (metal-deps--journaliser "Désinstallation de Miniconda via Scoop")
            (message "⏳ Désinstallation de Miniconda en cours...")
            (metal-console-lancer "scoop uninstall miniconda3 -p" "*Miniconda Uninstall*"))
        (message "Miniconda a été installé à l'extérieur de Scoop. Désinstallez manuellement.")))
     (t
      (let ((chemins (list
                      (expand-file-name "miniconda3" (metal-deps--home))
                      (expand-file-name "anaconda3" (metal-deps--home)))))
        (let ((trouve (cl-find-if #'file-exists-p chemins)))
          (if trouve
              (when (yes-or-no-p (format "Supprimer Miniconda dans %s ? " trouve))
                (metal-deps--journaliser "Désinstallation de Miniconda : %s" trouve)
                (metal-console-lancer (format "rm -rf %s" (shell-quote-argument trouve)) "*Miniconda Uninstall*"))
            (message "Miniconda détecté mais emplacement non trouvé. Désinstallez manuellement."))))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Polices Fira (thème Beamer metropolis)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Le thème `metropolis' cherche « Fira Sans Light » et « Fira Mono ».
;; Faute de les trouver, LuaLaTeX compile quand même, mais avec une
;; police de repli, et `luaotfload' reconstruit sa base de polices à
;; chaque compilation.  Deux voies selon la plateforme :
;;   — macOS avec Homebrew : polices système (casks), utilisables
;;     aussi hors LaTeX ;
;;   — ailleurs : paquet LaTeX `fira', dans le TinyTeX de Quarto
;;     (macOS sans Homebrew, Linux) ou dans MiKTeX (Windows).
;; Aucune reconstruction manuelle de la base `luaotfload' n'est requise :
;; il la relance de lui-même quand une police lui manque, et trouvera
;; alors les nouvelles.

(defconst metal-deps--fira-casks "font-fira-sans font-fira-mono"
  "Casks Homebrew des polices Fira attendues par le thème metropolis.")

(defun metal-deps--commande-fira-tinytex ()
  "Commande shell installant le paquet LaTeX `fira' dans TinyTeX.
Le sous-dossier de tlmgr dépend de la plateforme (universal-darwin,
x86_64-linux, aarch64-linux…) : on le cherche par motif, dans les deux
emplacements où Quarto dépose TinyTeX (~/Library/TinyTeX sous macOS,
~/.TinyTeX sous Linux).  `tlmgr install' sur un paquet déjà présent ne
fait rien et réussit."
  (concat
   "{ t=$(ls \"$HOME\"/Library/TinyTeX/bin/*/tlmgr "
   "\"$HOME\"/.TinyTeX/bin/*/tlmgr 2>/dev/null | head -n 1); "
   "if [ -n \"$t\" ]; then \"$t\" install fira; "
   "else echo '⚠ tlmgr introuvable : polices Fira non installées'; fi; }"))

(defun metal-deps--commande-fira-miktex ()
  "Commande installant le paquet `fira' dans MiKTeX (Windows).
Chemin complet vers miktex.exe quand il est connu : juste après
l'installation par Scoop, le PATH hérité par le shell peut encore
l'ignorer."
  (let ((exe (expand-file-name
              "scoop/apps/miktex/current/texmfs/install/miktex/bin/x64/miktex.exe"
              (metal-deps--home))))
    (format "\"%s\" packages install fira"
            (if (file-exists-p exe)
                (subst-char-in-string ?/ ?\\ exe)
              "miktex"))))

(defun metal-deps-installer-polices-fira ()
  "Installe les polices Fira requises par le thème Beamer metropolis.
Appelée automatiquement à la suite de Quarto (macOS, Linux) et de
MiKTeX (Windows) ; la commande reste utile seule pour les postes où
ces outils étaient déjà installés."
  (interactive)
  (metal-deps--journaliser "Installation des polices Fira")
  (pcase system-type
    ('darwin
     (metal-console-lancer
      (if (metal-deps--brew-present-p)
          (concat "brew install --cask " metal-deps--fira-casks)
        (metal-deps--commande-fira-tinytex))
      "Polices Fira"))
    ('windows-nt
     (if (metal-deps--miktex-present-p)
         (metal-console-lancer (metal-deps--commande-fira-miktex) "Polices Fira")
       (message "⚠ MiKTeX requis pour les polices Fira. Installez d'abord MiKTeX.")))
    (_
     (metal-console-lancer (metal-deps--commande-fira-tinytex) "Polices Fira"))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Quarto
;;; ═══════════════════════════════════════════════════════════════════

(defcustom metal-deps-quarto-version "1.10.18"
  "Version de Quarto téléchargée depuis la release GitHub.
Sert sur Linux (.deb) et sur les Mac sans Homebrew (.pkg de repli) ; le
cask Homebrew et Scoop imposent, eux, la version de leur dépôt.  Voir
https://quarto.org/docs/download/ pour la version courante."
  :type 'string
  :group 'metal-deps)

(defun metal-deps--quarto-artefact ()
  "Nom de l'artefact de release Quarto pour la plateforme courante."
  (let ((v metal-deps-quarto-version))
    (pcase system-type
      ('darwin     (format "quarto-%s-macos.pkg" v))
      ('windows-nt (format "quarto-%s-win.msi" v))
      (_           (format "quarto-%s-linux-%s.deb" v
                           (if (string-match-p "\\`\\(aarch64\\|arm\\)"
                                               system-configuration)
                               "arm64" "amd64"))))))

(defun metal-deps--quarto-url ()
  "URL de téléchargement de l'artefact Quarto pour cette plateforme."
  (format "https://github.com/quarto-dev/quarto-cli/releases/download/v%s/%s"
          metal-deps-quarto-version (metal-deps--quarto-artefact)))

(defun metal-deps--quarto-cask-present-p ()
  "Retourne t si le cask Homebrew de Quarto est encore enregistré.
Deux gestionnaires se disputeraient alors /usr/local/bin/quarto : un
`brew upgrade' ultérieur réécrirait le lien posé par le .pkg."
  (and (eq system-type 'darwin)
       (or (file-exists-p "/opt/homebrew/Caskroom/quarto")
           (file-exists-p "/usr/local/Caskroom/quarto"))))

(defun metal-deps--installer-quarto-pkg ()
  "Télécharge le .pkg officiel de Quarto et l'ouvre pour installation.
Repli pour les Mac sans Homebrew (la voie normale étant le cask, voir
`metal-deps-installer-quarto').  La version installée est celle
d'`metal-deps-quarto-version'.

L'installeur Apple demande lui-même le mot de passe administrateur, dans
son dialogue système : aucun `sudo' ne transite par Emacs.  C'est le
point clé — `sudo' lancé depuis un tampon Emacs n'a pas de tty, donc il
affiche le mot de passe en clair et échoue ensuite faute de pouvoir le
lire.

`open -W' attend la fermeture de l'installeur, ce qui permet d'enchaîner
TinyTeX sur le `quarto' fraîchement posé dans /usr/local/bin."
  (let* ((url (metal-deps--quarto-url))
         (dest (expand-file-name (file-name-nondirectory url) "~/Downloads"))
         (buf (metal-console-nom "Installation Quarto")))
    (metal-deps--journaliser "Installation de Quarto via .pkg : %s" url)
    (with-current-buffer (get-buffer-create buf)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Téléchargement de Quarto %s…\n  %s\n\n"
                        metal-deps-quarto-version url))
        (insert "L'installeur Apple s'ouvrira automatiquement à la fin.\n"
                "macOS demandera le mot de passe dans sa propre fenêtre.\n"
                "TinyTeX suivra, à la fermeture de l'installeur.\n")))
    (display-buffer buf)
    ;; `-sS' masque la barre de progression de curl (illisible dans un
    ;; tampon) sans supprimer les messages d'erreur.
    (let* ((cmd (format
                 "curl -fSL -sS -o %s %s && echo TELECHARGE && open -W %s && \
export PATH=\"/usr/local/bin:$PATH\" && quarto install tinytex --no-prompt && %s"
                 (shell-quote-argument dest)
                 (shell-quote-argument url)
                 (shell-quote-argument dest)
                 (metal-deps--commande-fira-tinytex)))
           (proc (start-process-shell-command "metal-quarto-pkg" buf cmd)))
      (set-process-filter proc #'metal-console--filtre)
      (set-process-sentinel
       proc
       (lambda (_p event)
         ;; Emacs lancé depuis le Finder n'a pas /usr/local/bin dans son
         ;; PATH : sans cela, quarto reste invisible jusqu'au redémarrage.
         (metal-deps--ajouter-au-path "/usr/local/bin")
         (with-current-buffer (get-buffer-create buf)
           (let ((inhibit-read-only t))
             (goto-char (point-max))
             (if (and (string-match-p "finished" event)
                      (metal-deps--quarto-present-p))
                 (insert "\n✓ Quarto, TinyTeX et polices Fira installés.\n")
               (insert (format "\n⚠ Installation incomplète : %s\n"
                               (string-trim event))
                       "Si l'installeur a été annulé, relancez ;\n"
                       "sinon voir https://quarto.org/docs/download/\n"))))
         (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))

(defun metal-deps-installer-quarto ()
  "Installe Quarto.
Sous macOS et Linux, installe aussi TinyTeX et les polices Fira du
thème Beamer metropolis (voir `metal-deps-installer-polices-fira').
Sous Windows, TinyTeX est volontairement omis : MetalEmacs y installe
MiKTeX (voir `metal-deps-installer-miktex'), et deux distributions LaTeX simultanées
mènent Quarto à ignorer MiKTeX au profit de son TinyTeX interne.

Sur macOS, l'installation passe par le cask Homebrew, lancé dans
Terminal.app : le cask délègue à `sudo installer', dont l'invite de mot
de passe est inutilisable depuis un tampon Emacs (pas de tty).  Sans
Homebrew, repli sur le .pkg officiel de la release GitHub."
  (interactive)
  (if (metal-deps--quarto-present-p)
      (message "✓ Quarto déjà installé")
    (metal-deps--journaliser "Installation de Quarto")
    (pcase system-type
      ('darwin
       (if (metal-deps--brew-present-p)
           ;; Le cask porte une stanza `pkg' : Homebrew délègue à
           ;; `sudo installer', qui exige un tty.  Terminal.app le
           ;; fournit ; le garde-fou de `metal-console-lancer' ne peut
           ;; rien ici, car le `sudo' est interne à brew et n'apparaît
           ;; pas dans la commande.
           (metal-deps--lancer-dans-terminal
            (concat
             (if (metal-deps--quarto-cask-present-p)
                 ;; Cask enregistré mais exécutable absent (dossier
                 ;; supprimé à la main) : `install' se contenterait de
                 ;; répondre « already installed ».
                 "brew reinstall --cask quarto"
               "brew install --cask quarto")
             " && quarto install tinytex --no-prompt"
             ;; Polices en dernier : un échec ici ne doit pas priver
             ;; l'utilisateur de TinyTeX.
             " && brew install --cask " metal-deps--fira-casks)
            "Installation de Quarto")
         ;; Sans Homebrew : .pkg officiel, l'installeur Apple se charge
         ;; lui-même de l'authentification.
         (metal-deps--installer-quarto-pkg)))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (metal-deps--scoop-add-extras-bucket)
             (message "📦 Installation de Quarto via Scoop (sans TinyTeX : MiKTeX sert de distribution LaTeX)...")
             (metal-console-lancer "scoop install quarto" "*Quarto Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       ;; `dpkg' exige les privilèges : on amorce sudo ici aussi, et pas
       ;; seulement dans la file séquentielle — le bouton individuel de
       ;; l'Assistant tombait autrement sur l'invite en clair.
       (metal-deps--amorcer-sudo)
       (let* ((url (metal-deps--quarto-url))
              (deb (expand-file-name "quarto.deb" temporary-file-directory)))
         (message "📦 Téléchargement de Quarto %s…" metal-deps-quarto-version)
         (url-copy-file url deb t)
         (metal-console-lancer
          (format "sudo dpkg -i %s && quarto install tinytex --no-prompt && %s"
                  (shell-quote-argument deb)
                  (metal-deps--commande-fira-tinytex))
          "*Quarto Install*"))))))

(defconst metal-deps--quarto-prelude-desinstallation
  "quarto uninstall tinytex --no-prompt ; "
  "Retire TinyTeX (et le paquet `fira' qu'il contient) avant Quarto.
TinyTeX vit hors du dossier de Quarto (~/Library/TinyTeX, ~/.TinyTeX) :
sans cette étape, il survivrait à la désinstallation.  Séparé par « ; »
et non « && » : l'absence de TinyTeX ne doit pas bloquer la suite.")

(defun metal-deps--fira-casks-desinstallation ()
  "Suffixe retirant les casks de polices Fira, si Homebrew les a posés."
  (if (and (metal-deps--brew-present-p)
           (cl-some (lambda (racine)
                      (file-directory-p
                       (expand-file-name "Caskroom/font-fira-sans" racine)))
                    '("/opt/homebrew" "/usr/local")))
      (concat " ; brew uninstall --cask " metal-deps--fira-casks)
    ""))

(defun metal-deps-desinstaller-quarto ()
  "Désinstalle Quarto, avec TinyTeX et les polices Fira qu'il a amenés."
  (interactive)
  (if (not (metal-deps--quarto-present-p))
      (message "Quarto n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller Quarto ? ")
      (metal-deps--journaliser "Désinstallation de Quarto")
      (pcase system-type
        ('darwin
         (cond
          ;; Ancienne installation par cask
          ;; `brew uninstall --cask' appelle `sudo' pour retirer le reçu
          ;; pkgutil (org.rstudio.quarto) : il lui faut un vrai terminal.
          ((metal-deps--quarto-cask-present-p)
           (metal-deps--lancer-dans-terminal
            (concat metal-deps--quarto-prelude-desinstallation
                    "brew uninstall --cask --zap quarto --force"
                    (metal-deps--fira-casks-desinstallation))
            "Désinstallation du cask Quarto"))
          ;; Installation par .pkg : `quarto uninstall' retire le dossier,
          ;; le lien et le reçu pkgutil.  Il appelle sudo, donc terminal.
          ((file-directory-p "/Applications/quarto")
           (metal-deps--lancer-dans-terminal
            (concat metal-deps--quarto-prelude-desinstallation
                    "quarto uninstall"
                    (metal-deps--fira-casks-desinstallation))
            "Désinstallation de Quarto"))
          (t
           (message "Quarto installé à l'extérieur de MetalEmacs. Désinstallez manuellement."))))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall quarto -p" "*Quarto Uninstall*")
           (message "Quarto installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "quarto"))
             (progn
               (metal-deps--amorcer-sudo)
               (metal-console-lancer
                (concat metal-deps--quarto-prelude-desinstallation
                        "sudo apt purge quarto -y && sudo apt autoremove -y")
                "*Quarto Uninstall*"))
           (message "Quarto installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - SWI-Prolog
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--installer-swipl-dmg ()
  "Télécharge et monte le .dmg universel officiel de SWI-Prolog.
Destiné aux Mac < 14, où Homebrew compilerait depuis la source.  Le
bundle officiel couvre macOS 10.15+ et contient des binaires universels
(Intel + Apple Silicon).  On télécharge la dernière version stable via
l'URL `latest' (le serveur répond par une redirection 303 que `curl -L'
suit), on monte l'image avec `hdiutil', puis on ouvre le volume dans le
Finder : l'étudiant n'a plus qu'à glisser SWI-Prolog.app dans
/Applications.

Note : un .dmg ne s'installe pas via un installeur Apple comme un .pkg ;
le glisser-déposer final reste manuel (norme macOS pour les bundles)."
  (let* ((url "https://www.swi-prolog.org/download/stable/bin/swipl-latest.fat.dmg")
         (dest (expand-file-name "swipl-latest.fat.dmg" "~/Downloads"))
         (buf (metal-console-nom "Installation SWI-Prolog")))
    (metal-deps--journaliser "Installation de SWI-Prolog via .dmg : %s" url)
    (with-current-buffer (get-buffer-create buf)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Téléchargement de SWI-Prolog…\n  %s\n\n" url))
        (insert "Une fenêtre du Finder s'ouvrira à la fin du téléchargement.\n"
                "Glissez « SWI-Prolog.app » dans le dossier « Applications »,\n"
                "puis cliquez « Rafraîchir » dans l'Assistant.\n")))
    (display-buffer buf)
    ;; Télécharge (curl -L suit la redirection 303 « latest »), monte le
    ;; .dmg sans interaction (-nobrowse -accept), puis ouvre le volume.
    ;; `-sS' masque la barre de progression (illisible dans un buffer) tout
    ;; en conservant les erreurs.
    (let* ((cmd (format
                 "curl -fSL -sS -o %s %s && echo TELECHARGE && \
hdiutil attach %s -nobrowse -accept && \
open /Volumes/SWI-Prolog* 2>/dev/null; \
open -R /Volumes/SWI-Prolog*/SWI-Prolog.app 2>/dev/null"
                 (shell-quote-argument dest)
                 (shell-quote-argument url)
                 (shell-quote-argument dest)))
           (proc (start-process-shell-command "metal-swipl-dmg" buf cmd)))
      ;; Filtre de console : la sortie de curl s'affiche au fil de l'eau
      ;; au lieu d'attendre un clic dans la fenêtre.
      (set-process-filter proc #'metal-console--filtre)
      (set-process-sentinel
       proc
       (lambda (_p event)
         (with-current-buffer (get-buffer-create buf)
           (let ((inhibit-read-only t))
             (goto-char (point-max))
             (if (string-match-p "finished" event)
                 (insert "\n✓ Image montée.  Glissez SWI-Prolog.app dans\n"
                         "  Applications, puis cliquez « Rafraîchir ».\n")
               (insert (format "\n⚠ Problème : %s\n" (string-trim event))
                       "Téléchargez manuellement depuis :\n"
                       "  https://www.swi-prolog.org/download/stable\n"))))
         (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))

(defun metal-deps-installer-swi-prolog ()
  "Installe SWI-Prolog.
- macOS >= 14 : Homebrew (bottle, rapide)
- macOS < 14  : .dmg universel officiel (évite la compilation Homebrew
                depuis la source, faute de bottle)"
  (interactive)
  (if (metal-deps--swipl-present-p)
      (message "✓ SWI-Prolog déjà installé")
    (metal-deps--journaliser "Installation de SWI-Prolog")
    (pcase system-type
      ('darwin
       (if (metal-deps--macos-moderne-p)
           (if (metal-deps--brew-present-p)
               (metal-console-lancer "brew install swi-prolog" "*SWI-Prolog Install*")
             (browse-url "https://www.swi-prolog.org/download/stable")
             (message "Installez d'abord Homebrew, ou téléchargez depuis le site"))
         ;; macOS < 14 : installeur officiel (.dmg universel)
         (when (yes-or-no-p
                "Installer SWI-Prolog via l'installeur officiel (.dmg) ? ")
           (metal-deps--installer-swipl-dmg))))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (metal-deps--scoop-add-extras-bucket)
             (message "📦 Installation de SWI-Prolog via Scoop...")
             (metal-console-lancer "scoop install swipl" "*SWI-Prolog Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (if (metal-deps--apt-present-p)
           (metal-console-lancer "sudo apt install swi-prolog -y" "*SWI-Prolog Install*")
         (message "Installez swi-prolog avec votre gestionnaire de paquets"))))))

(defun metal-deps-desinstaller-swi-prolog ()
  "Désinstalle SWI-Prolog."
  (interactive)
  (if (not (metal-deps--swipl-present-p))
      (message "SWI-Prolog n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller SWI-Prolog ? ")
      (metal-deps--journaliser "Désinstallation de SWI-Prolog")
      (pcase system-type
        ('darwin
         (cond
          ;; Bundle officiel (.dmg) dans /Applications
          ((file-directory-p "/Applications/SWI-Prolog.app")
           (when (yes-or-no-p
                  "Supprimer /Applications/SWI-Prolog.app ? ")
             (delete-directory "/Applications/SWI-Prolog.app" t)
             (message "✓ SWI-Prolog.app supprimé")))
          ;; Installé via Homebrew
          ((and (metal-deps--brew-present-p)
                (= 0 (call-process "brew" nil nil nil "list" "swi-prolog")))
           (metal-console-lancer "brew uninstall swi-prolog && brew autoremove" "*SWI-Prolog Uninstall*"))
          (t
           (message "SWI-Prolog installé à l'extérieur de MetalEmacs. Désinstallez manuellement."))))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall swipl -p" "*SWI-Prolog Uninstall*")
           (message "SWI-Prolog installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "swi-prolog"))
             (metal-console-lancer "sudo apt purge swi-prolog -y && sudo apt autoremove -y" "*SWI-Prolog Uninstall*")
           (message "SWI-Prolog installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - Poppler et pdf-tools
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-poppler ()
  "Installe Poppler (requis pour pdf-tools)."
  (interactive)
  (if (metal-deps--poppler-present-p)
      (message "✓ Poppler déjà installé")
    (metal-deps--journaliser "Installation de Poppler")
    (pcase system-type
      ('darwin
       (if (metal-deps--brew-present-p)
           (metal-console-lancer "brew install poppler automake autoconf pkg-config" "*Poppler Install*")
         (message "Installez d'abord Homebrew")))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (message "📦 Installation de Poppler via Scoop...")
             (metal-console-lancer "scoop install poppler" "*Poppler Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (if (metal-deps--apt-present-p)
           (metal-console-lancer "sudo apt install -y libpoppler-dev libpoppler-glib-dev poppler-utils autoconf automake" "*Poppler Install*")
         (message "Installez poppler avec votre gestionnaire de paquets"))))))

(defcustom metal-deps-ghostscript-pkg-url
  "https://pages.uoregon.edu/koch/Ghostscript-10.07.0.pkg"
  "URL du .pkg Ghostscript autonome pour macOS (binaires universels).
Maintenu par Richard Koch (mainteneur de MacTeX) ; indépendant de
Homebrew, il installe `gs' dans /usr/local/bin et fonctionne sur
macOS Big Sur (11) et ultérieur — donc sur les Mac < 14 où Homebrew
est en Tier 3 et compilerait depuis la source.

Ces URLs sont versionnées (pas de lien « latest ») : si elle devient
obsolète, l'installateur ouvre la page de téléchargement dans le
navigateur.  Mettre à jour la version ici au besoin (voir
https://pages.uoregon.edu/koch/)."
  :type 'string
  :group 'metal-deps)

(defun metal-deps--installer-ghostscript-pkg ()
  "Télécharge et ouvre le .pkg Ghostscript autonome (macOS < 14).
Évite Homebrew (Tier 3 sur ces systèmes).  En cas d'échec du
téléchargement (URL périmée, réseau), ouvre la page de Koch dans le
navigateur pour un téléchargement manuel."
  (let* ((url metal-deps-ghostscript-pkg-url)
         (dest (expand-file-name (file-name-nondirectory url) "~/Downloads"))
         (buf (metal-console-nom "Installation Ghostscript")))
    (metal-deps--journaliser "Installation de Ghostscript via .pkg : %s" url)
    (with-current-buffer (get-buffer-create buf)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Téléchargement de Ghostscript…\n  %s\n\n" url))
        (insert "L'installeur Apple s'ouvrira automatiquement à la fin.\n"
                "Suivez les étapes, puis cliquez « Rafraîchir » dans l'Assistant.\n")))
    (display-buffer buf)
    (let* ((cmd (format
                 "curl -fSL -sS -o %s %s && echo TELECHARGE && open %s"
                 (shell-quote-argument dest)
                 (shell-quote-argument url)
                 (shell-quote-argument dest)))
           (proc (start-process-shell-command "metal-gs-pkg" buf cmd)))
      ;; Filtre de console : la sortie de curl s'affiche au fil de l'eau
      ;; au lieu d'attendre un clic dans la fenêtre.
      (set-process-filter proc #'metal-console--filtre)
      (set-process-sentinel
       proc
       (lambda (_p event)
         (with-current-buffer (get-buffer-create buf)
           (let ((inhibit-read-only t))
             (goto-char (point-max))
             (if (string-match-p "finished" event)
                 (insert "\n✓ Installeur ouvert.  Terminez l'installation,\n"
                         "  puis cliquez « Rafraîchir ».\n")
               (insert (format "\n⚠ Téléchargement impossible : %s\n" (string-trim event))
                       "Ouverture de la page de téléchargement…\n")
               (browse-url "https://pages.uoregon.edu/koch/"))))
         (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))

(defun metal-deps-installer-ghostscript ()
  "Installe Ghostscript (gs), moteur de rendu de `doc-view'.
Sur les Mac < 14, MetalEmacs n'offre pas pdf-tools et affiche les PDF
avec `doc-view', qui a besoin de `gs' pour convertir les pages en
images.  Sans Ghostscript, doc-view ne montre que le source brut.

- macOS < 14 : .pkg autonome officiel (Homebrew est Tier 3 et
               compilerait depuis la source)
- macOS >= 14 : Homebrew (bottle)
- Linux/Windows : gestionnaire système"
  (interactive)
  (if (metal-deps--ghostscript-present-p)
      (message "✓ Ghostscript déjà installé")
    (metal-deps--journaliser "Installation de Ghostscript")
    (pcase system-type
      ('darwin
       (if (metal-deps--macos-moderne-p)
           (if (metal-deps--brew-present-p)
               (metal-console-lancer "brew install ghostscript" "*Ghostscript Install*")
             (message "Installez d'abord Homebrew"))
         ;; macOS < 14 : installeur .pkg autonome
         (when (yes-or-no-p
                "Installer Ghostscript via l'installeur officiel (.pkg) ? ")
           (metal-deps--installer-ghostscript-pkg))))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (metal-console-lancer "scoop install ghostscript" "*Ghostscript Install*")
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (if (metal-deps--apt-present-p)
           (metal-console-lancer "sudo apt install -y ghostscript" "*Ghostscript Install*")
         (message "Installez ghostscript avec votre gestionnaire de paquets"))))))

(defun metal-deps-desinstaller-ghostscript ()
  "Désinstalle Ghostscript."
  (interactive)
  (if (not (metal-deps--ghostscript-present-p))
      (message "Ghostscript n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller Ghostscript ? ")
      (metal-deps--journaliser "Désinstallation de Ghostscript")
      (pcase system-type
        ('darwin
         (cond
          ;; Installé via Homebrew (Mac >= 14)
          ((and (metal-deps--brew-present-p)
                (= 0 (call-process "brew" nil nil nil "list" "ghostscript")))
           (metal-console-lancer "brew uninstall ghostscript && brew autoremove" "*Ghostscript Uninstall*"))
          ;; Installé via le .pkg autonome : binaires dans /usr/local/bin.
          ;; La suppression nécessite root ; on guide plutôt que de tenter
          ;; un rm -rf silencieux sur /usr/local.
          ((file-executable-p "/usr/local/bin/gs")
           (metal-deps--afficher-aide
            "Désinstaller Ghostscript (.pkg)"
            (concat
             "Ghostscript a été installé via l'installeur .pkg autonome.\n"
             "Pour le retirer, ouvrez un terminal et exécutez :\n\n"
             "  sudo rm -f /usr/local/bin/gs /usr/local/bin/gs-noX11 \\\n"
             "    /usr/local/bin/gs-X11\n"
             "  sudo rm -rf /usr/local/share/ghostscript\n\n"
             "(Les binaires appartiennent à root : sudo est requis.)")))
          (t
           (message "Ghostscript installé à l'extérieur de MetalEmacs. Désinstallez manuellement."))))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall ghostscript -p" "*Ghostscript Uninstall*")
           (message "Ghostscript installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "ghostscript"))
             (metal-console-lancer "sudo apt purge ghostscript -y && sudo apt autoremove -y" "*Ghostscript Uninstall*")
           (message "Ghostscript installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

(defun metal-deps-installer-pdf-tools ()
  "Installe et compile pdf-tools."
  (interactive)
  (metal-deps--journaliser "Installation de pdf-tools")
  
  ;; Vérifier et installer Poppler si nécessaire
  (unless (metal-deps--poppler-present-p)
    (metal-deps-installer-poppler)
    (message "⚠ Attendez l'installation de Poppler puis relancez cette commande")
    (user-error "Poppler requis"))
  
  ;; Le dossier de build n'est PAS supprimé ici : `init.el' a déjà
  ;; construit le paquet au démarrage, et straight garde ce fait en cache.
  ;; Le supprimer rendait le `straight-use-package' suivant inopérant (il
  ;; se croit déjà fait) et laissait le paquet sans sources — donc rien à
  ;; compiler pour epdfinfo.  `straight-rebuild-package', déclenché par
  ;; l'alignement, reconstruit proprement quand c'est nécessaire.
  
  ;; ;; Configurer les variables d'environnement pour la compilation sur macOS
  ;; (when (eq system-type 'darwin)
  ;;   (setenv "PKG_CONFIG_PATH" "/opt/homebrew/lib/pkgconfig:/opt/homebrew/share/pkgconfig")
  ;;   (setenv "ACLOCAL_PATH" "/opt/homebrew/share/aclocal"))

  ;; Configurer les variables d'environnement pour la compilation sur macOS
  (when (eq system-type 'darwin)
    (let* ((brew (metal-deps--chemin-brew))
           (prefix (cond
                    ((and brew (string-prefix-p "/opt/" brew)) "/opt/homebrew")
                    (brew "/usr/local")
                    (t "/opt/homebrew")))
           ;; Sur macOS Tahoe arm64, poppler 26+ tire gpgmepp qui dépend
           ;; transitivement de libgpg-error. Or libgpg-error est keg-only
           ;; chez brew : son gpg-error.pc n'est PAS dans le PKG_CONFIG_PATH
           ;; par défaut. Sans ce chemin, autoconf échoue avec
           ;; « Package 'gpg-error', required by 'gpgmepp', not found ».
           (pkg-paths (list (format "%s/opt/libgpg-error/lib/pkgconfig" prefix)
                            (format "%s/lib/pkgconfig" prefix)
                            (format "%s/share/pkgconfig" prefix)
                            (getenv "PKG_CONFIG_PATH"))))
      (setenv "PKG_CONFIG_PATH"
              (mapconcat #'identity
                         (delq nil (delete "" pkg-paths))
                         ":"))
      (setenv "ACLOCAL_PATH" (format "%s/share/aclocal" prefix))))
  
  ;; Installer pdf-tools SUR LE COMMIT ÉPINGLÉ.
  ;;
  ;; Surtout pas `(straight-use-package 'pdf-tools)' : le symbole nu prend
  ;; la recette MELPA par défaut, sans `:commit', et pose le clone sur
  ;; master.  Le binaire se compile bien, mais au démarrage suivant
  ;; `metal-pdf-serveur-aligner-straight' voit un HEAD différent du commit
  ;; épinglé et purge straight/build — effaçant l'epdfinfo qu'on vient de
  ;; compiler.  L'outil réapparaît alors « non installé » à chaque
  ;; redémarrage, et les PDF retombent sur doc-view.
  ;;
  ;; straight.el ignore un `:commit' dans la recette : on clone d'abord,
  ;; puis on bascule le dépôt sur le commit épinglé via
  ;; `metal-pdf-serveur-aligner-straight', qui reconstruit au besoin.
  (message "📦 Installation de pdf-tools...")
  (straight-use-package
   '(pdf-tools :type git :host github :repo "vedang/pdf-tools"
               :files (:defaults "README"
                                 ("build" "Makefile")
                                 ("build" "server"))))
  (when (fboundp 'metal-pdf-serveur-aligner-straight)
    (metal-pdf-serveur-aligner-straight))
  (require 'pdf-tools)
  
  ;; Sur Linux/Chromebook : corriger les permissions du script autobuild
  (when (eq system-type 'gnu/linux)
    (let ((autobuild (expand-file-name
                      "straight/build/pdf-tools/build/server/autobuild"
                      user-emacs-directory)))
      (when (file-exists-p autobuild)
        (set-file-modes autobuild #o755)
        (metal-deps--journaliser "chmod +x appliqué sur %s" autobuild))))
  
  ;; Compiler epdfinfo si nécessaire
  (unless (metal-deps--epdfinfo-present-p)
    (message "🔧 Compilation de epdfinfo...")
    (pdf-tools-install t t))

  ;; Noter l'origine du serveur : c'est ce témoin qui permet à l'Assistant
  ;; de constater l'accord entre le Lisp et le binaire hors Windows.
  (when (fboundp 'metal-pdf-serveur-noter-construction)
    (metal-pdf-serveur-noter-construction))
  
  ;; (message "✓ pdf-tools installé")
  )

(defun metal-deps-reparer-epdfinfo ()
  "Répare l'attribut quarantine de epdfinfo sur macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Cette fonction est uniquement pour macOS"))
  (let ((chemin (metal-deps--chemin-epdfinfo)))
    (if chemin
        (progn
          (shell-command (format "xattr -d com.apple.quarantine %s 2>/dev/null" 
                                 (shell-quote-argument chemin)))
          (message "✓ Attribut quarantine supprimé de %s" chemin))
      (message "⚠ epdfinfo non trouvé"))))

(defun metal-deps-desinstaller-pdf-tools ()
  "Désinstalle pdf-tools."
  (interactive)
  (when (yes-or-no-p "Voulez-vous vraiment désinstaller pdf-tools ? ")
    (metal-deps--journaliser "Désinstallation de pdf-tools")
    (let ((repos-dir (expand-file-name "straight/repos/pdf-tools" user-emacs-directory))
          (build-dir (expand-file-name "straight/build/pdf-tools" user-emacs-directory)))
      (when (file-exists-p repos-dir)
        (delete-directory repos-dir t))
      (when (file-exists-p build-dir)
        (delete-directory build-dir t)))
    (when (boundp 'straight--build-cache)
      (remhash "pdf-tools" straight--build-cache))
    (when (boundp 'straight--recipe-cache)
      (remhash 'pdf-tools straight--recipe-cache))
    (message "✓ pdf-tools désinstallé. Redémarrez Emacs avant de réinstaller.")))

(defun metal-deps-desinstaller-poppler ()
  "Désinstalle poppler."
  (interactive)
  (if (not (metal-deps--poppler-present-p))
      (message "Poppler n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller Poppler ? ")
      (metal-deps--journaliser "Désinstallation de Poppler")
      (pcase system-type
        ('darwin
         (if (and (metal-deps--brew-present-p)
                  (= 0 (call-process "brew" nil nil nil "list" "poppler")))
             (metal-console-lancer "brew uninstall poppler && brew autoremove" "*Poppler Uninstall*")
           (message "Poppler installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('windows-nt
         (let ((exe (executable-find "pdftotext")))
           (cond
            ((and exe (metal-deps--scoop-present-p)
                  (string-match-p "/scoop/" (downcase exe)))
             (metal-console-lancer "scoop uninstall poppler -p" "*Poppler Uninstall*"))
            ((and (not exe) (metal-deps--pdftotext-msys2))
             (message "Poppler est fourni par MSYS2 avec le serveur epdfinfo : désinstallez ce dernier."))
            (t
             (message "Poppler installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "poppler-utils"))
             (metal-console-lancer "sudo apt purge poppler-utils -y && sudo apt autoremove -y" "*Poppler Uninstall*")
           (message "Poppler installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - draw.io Desktop
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-telecharger-drawio ()
  "Ouvre la page de téléchargement de draw.io Desktop sur GitHub."
  (interactive)
  (browse-url "https://github.com/jgraph/drawio-desktop/releases/latest")
  (message "Téléchargez le fichier .deb depuis la page GitHub"))

(defun metal-deps-installer-drawio-deb ()
  "Installe draw.io Desktop à partir d'un fichier .deb téléchargé.
Ouvre un sélecteur de fichiers pour choisir le .deb."
  (interactive)
  (let* ((default-dir (if (file-directory-p "/mnt/chromeos/MyFiles/Downloads")
                          "/mnt/chromeos/MyFiles/Downloads/"
                        "~/Downloads/"))
         (deb (read-file-name "Choisir le fichier .deb de draw.io : "
                             default-dir nil t nil
                             (lambda (f)
                               (or (file-directory-p f)
                                   (string-match-p "\\.deb\\'" f))))))
    (unless (and deb (string-match-p "\\.deb\\'" deb))
      (user-error "Aucun fichier .deb sélectionné"))
    (unless (file-exists-p deb)
      (user-error "Fichier introuvable : %s" deb))
    (metal-deps--journaliser "Installation de draw.io depuis %s" deb)
    (message "📦 Installation de draw.io...")
    (let ((buf-name (metal-console-nom "draw.io Install")))
      (set-process-sentinel
       (metal-console-brancher
        (start-process-shell-command
         "drawio-install" buf-name
         (format "sudo dpkg -i %s; sudo apt install -f -y"
                 (shell-quote-argument (expand-file-name deb)))))
       (lambda (proc _event)
         (when (eq (process-status proc) 'exit)
           (if (= (process-exit-status proc) 0)
               (progn
                 (message "✅ draw.io installé avec succès")
                 (run-with-timer 1 nil #'metal-deps-afficher-etat t))
             (message "❌ Erreur lors de l'installation de draw.io. Voir %s" buf-name)))))
      (display-buffer buf-name))))

(defun metal-deps-installer-drawio ()
  "Installe draw.io Desktop."
  (interactive)
  (if (metal-deps--drawio-present-p)
      (message "✓ draw.io déjà installé")
    (metal-deps--journaliser "Installation de draw.io Desktop")
    (pcase system-type
      ('darwin
       (if (metal-deps--brew-present-p)
           (progn
             (message "📦 Installation de draw.io via Homebrew...")
             (metal-console-lancer "brew install --cask drawio" "*draw.io Install*"))
         (browse-url "https://github.com/jgraph/drawio-desktop/releases")
         (message "Téléchargez draw.io depuis le site web")))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (metal-deps--scoop-add-extras-bucket)
             (message "📦 Installation de draw.io via Scoop...")
             (metal-console-lancer "scoop install draw.io" "*draw.io Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (metal-deps-installer-drawio-deb)))))

(defun metal-deps-desinstaller-drawio ()
  "Désinstalle draw.io Desktop."
  (interactive)
  (if (not (metal-deps--drawio-present-p))
      (message "draw.io n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller draw.io ? ")
      (metal-deps--journaliser "Désinstallation de draw.io")
      (pcase system-type
        ('darwin
         (if (and (metal-deps--brew-present-p)
                  (= 0 (call-process "brew" nil nil nil "list" "--cask" "drawio")))
             ;; Cask d'application (.app) : pas de reçu pkgutil, donc pas
             ;; de `sudo' — la console convient.  Si Homebrew se met à
             ;; demander le mot de passe ici, router vers Terminal.app
             ;; comme pour Quarto.
             (metal-console-lancer "brew uninstall --cask --zap drawio" "*draw.io Uninstall*")
           (message "draw.io installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall draw.io -p" "*draw.io Uninstall*")
           (message "draw.io installé à l'extérieur de Scoop. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "draw.io"))
             (metal-console-lancer "sudo apt purge draw.io -y && sudo apt autoremove -y" "*draw.io Uninstall*")
           (message "draw.io installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - ripgrep
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-ripgrep ()
  "Installe ripgrep (rg), un outil de recherche récursive ultra-rapide.
Requis par le paquet Emacs `deadgrep' pour la recherche interactive
dans les fichiers de projet."
  (interactive)
  (if (metal-deps--ripgrep-present-p)
      (message "✓ ripgrep déjà installé")
    (metal-deps--journaliser "Installation de ripgrep")
    (pcase system-type
      ('darwin
       (if (metal-deps--brew-present-p)
           (let ((buf-name (metal-console-nom "ripgrep Install")))
             (message "📦 Installation de ripgrep via Homebrew...")
             ;; Via `metal-console-lancer' plutôt que `metal-console-brancher' :
             ;; « brew install » peut poser sa question de confirmation, à
             ;; laquelle seule une console en comint permet de répondre.  La
             ;; sentinelle propre à ripgrep chaîne `metal-console--sentinelle'
             ;; pour ne pas perdre la ligne de verdict en fin de console.
             (set-process-sentinel
              (metal-console-lancer "brew install ripgrep" "ripgrep Install")
              (lambda (proc evenement)
                (metal-console--sentinelle proc evenement)
                (when (eq (process-status proc) 'exit)
                  (if (= (process-exit-status proc) 0)
                      (message "✅ ripgrep installé avec succès")
                    (message "❌ Erreur lors de l'installation de ripgrep. Voir %s"
                             buf-name))))))
         (browse-url "https://github.com/BurntSushi/ripgrep/releases")
         (message "Téléchargez ripgrep depuis le site web")))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (message "📦 Installation de ripgrep via Scoop...")
             (metal-console-lancer "scoop install ripgrep" "*ripgrep Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (if (metal-deps--apt-present-p)
           (metal-console-lancer "sudo apt install ripgrep -y" "*ripgrep Install*")
         (message "Installez ripgrep avec votre gestionnaire de paquets"))))))

(defun metal-deps-desinstaller-ripgrep ()
  "Désinstalle ripgrep."
  (interactive)
  (if (not (metal-deps--ripgrep-present-p))
      (message "ripgrep n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller ripgrep ? ")
      (metal-deps--journaliser "Désinstallation de ripgrep")
      (pcase system-type
        ('darwin
         (if (and (metal-deps--brew-present-p)
                  (= 0 (call-process "brew" nil nil nil "list" "ripgrep")))
             (metal-console-lancer "brew uninstall ripgrep && brew autoremove" "*ripgrep Uninstall*")
           (message "ripgrep installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall ripgrep -p" "*ripgrep Uninstall*")
           (message "ripgrep installé à l'extérieur de Scoop. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "ripgrep"))
             (metal-console-lancer "sudo apt purge ripgrep -y && sudo apt autoremove -y" "*ripgrep Uninstall*")
           (message "ripgrep installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - FFmpeg
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-ffmpeg ()
  "Installe FFmpeg (avec son lecteur ffplay).
Sert au secrétaire d'assemblée : écoute des extraits de voix pour
nommer les intervenants du verbatim."
  (interactive)
  (if (metal-deps--ffmpeg-present-p)
      (message "✓ FFmpeg déjà installé")
    (metal-deps--journaliser "Installation de FFmpeg")
    (pcase system-type
      ('darwin
       (if (metal-deps--brew-present-p)
           (let ((buf-name (metal-console-nom "FFmpeg Install")))
             (message "📦 Installation de FFmpeg via Homebrew (plusieurs minutes)...")
             ;; Console comint (comme ripgrep) : « brew install » peut poser
             ;; une question de confirmation.
             (set-process-sentinel
              (metal-console-lancer "brew install ffmpeg" "FFmpeg Install")
              (lambda (proc evenement)
                (metal-console--sentinelle proc evenement)
                (when (eq (process-status proc) 'exit)
                  (if (= (process-exit-status proc) 0)
                      (message "✅ FFmpeg installé avec succès")
                    (message "❌ Erreur lors de l'installation de FFmpeg. Voir %s"
                             buf-name))))))
         (message "⚠ Homebrew requis. Installez-le d'abord depuis l'Assistant.")))
      ('windows-nt
       (if (metal-deps--scoop-present-p)
           (progn
             (metal-deps--scoop-ensure-7zip)
             (message "📦 Installation de FFmpeg via Scoop...")
             (metal-console-lancer "scoop install ffmpeg" "*FFmpeg Install*"))
         (message "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop")))
      ('gnu/linux
       (if (metal-deps--apt-present-p)
           (metal-console-lancer "sudo apt install ffmpeg -y" "*FFmpeg Install*")
         (message "Installez ffmpeg avec votre gestionnaire de paquets"))))))

(defun metal-deps-desinstaller-ffmpeg ()
  "Désinstalle FFmpeg."
  (interactive)
  (if (not (metal-deps--ffmpeg-present-p))
      (message "FFmpeg n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller FFmpeg ? ")
      (metal-deps--journaliser "Désinstallation de FFmpeg")
      (pcase system-type
        ('darwin
         (if (and (metal-deps--brew-present-p)
                  (= 0 (call-process "brew" nil nil nil "list" "ffmpeg")))
             ;; autoremove : retire aussi les nombreuses dépendances
             ;; installées pour FFmpeg (suppression complète, sans résidus).
             (metal-console-lancer "brew uninstall ffmpeg && brew autoremove" "*FFmpeg Uninstall*")
           (message "FFmpeg installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))
        ('windows-nt
         (if (metal-deps--scoop-present-p)
             (metal-console-lancer "scoop uninstall ffmpeg -p" "*FFmpeg Uninstall*")
           (message "FFmpeg installé à l'extérieur de Scoop. Désinstallez manuellement.")))
        ('gnu/linux
         (if (= 0 (call-process "dpkg" nil nil nil "-s" "ffmpeg"))
             (metal-console-lancer "sudo apt purge ffmpeg -y && sudo apt autoremove -y" "*FFmpeg Uninstall*")
           (message "FFmpeg installé à l'extérieur de MetalEmacs. Désinstallez manuellement.")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Installateurs - MiKTeX (Windows)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-miktex ()
  "Installe MiKTeX via Scoop et configure l'auto-installation des paquets."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "MiKTeX est géré uniquement sur Windows dans MetalEmacs"))
  (if (metal-deps--miktex-present-p)
      (message "✓ MiKTeX déjà installé")
    (unless (metal-deps--scoop-present-p)
      (user-error "⚠ Scoop requis. Lancez d'abord M-x metal-deps-installer-scoop"))
    (metal-deps--journaliser "Installation de MiKTeX")
    (metal-deps--scoop-ensure-7zip)
    (message "📦 Installation de MiKTeX via Scoop (peut prendre plusieurs minutes)...")
    (let ((buf-name (metal-console-nom "MiKTeX Install")))
      ;; Via `metal-console-lancer' : console en comint, donc répondable si
      ;; Scoop pose une question, et fenêtre sélectionnée.  La sentinelle
      ;; propre à MiKTeX chaîne `metal-console--sentinelle' pour garder la
      ;; ligne de verdict.
      (set-process-sentinel
       (metal-console-lancer "scoop install miktex" "MiKTeX Install")
       (lambda (proc evenement)
         (metal-console--sentinelle proc evenement)
         (when (eq (process-status proc) 'exit)
           (if (= (process-exit-status proc) 0)
               (progn
                 ;; Configurer auto-installation des paquets manquants
                 (let ((initexmf (expand-file-name
                                  "scoop/apps/miktex/current/texmfs/install/miktex/bin/x64/initexmf.exe"
                                  (metal-deps--home))))
                   (when (file-exists-p initexmf)
                     (call-process initexmf nil nil nil
                                   "--set-config-value=[MPM]AutoInstall=1")
                     (metal-deps--journaliser "MiKTeX configuré : auto-installation activée")))
                 ;; Mettre à jour le PATH
                 (metal-deps--configurer-chemin-miktex)
                 (message "✅ MiKTeX installé et configuré (auto-installation des paquets activée)")
                 ;; L'auto-installation de MiKTeX ne joue pas pour les
                 ;; polices cherchées par nom (fontspec/luaotfload) :
                 ;; le paquet `fira' doit être installé explicitement.
                 (metal-deps-installer-polices-fira))
             (message "❌ Erreur lors de l'installation de MiKTeX. Voir %s" buf-name))))))))

(defun metal-deps--configurer-chemin-miktex ()
  "Ajoute MiKTeX au PATH d'Emacs si installé via Scoop."
  (when (eq system-type 'windows-nt)
    (let ((miktex-bin (expand-file-name
                       "scoop/apps/miktex/current/texmfs/install/miktex/bin/x64"
                       (metal-deps--home))))
      (when (file-directory-p miktex-bin)
        (add-to-list 'exec-path miktex-bin)
        (setenv "PATH" (concat miktex-bin ";" (getenv "PATH")))))))

(defun metal-deps-desinstaller-miktex ()
  "Désinstalle MiKTeX via Scoop."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "MiKTeX est géré uniquement sur Windows dans MetalEmacs"))
  (if (not (metal-deps--miktex-present-p))
      (message "MiKTeX n'est pas installé")
    (when (yes-or-no-p "Voulez-vous vraiment désinstaller MiKTeX ? ")
      (metal-deps--journaliser "Désinstallation de MiKTeX")
      (if (metal-deps--scoop-present-p)
          (metal-console-lancer "scoop uninstall miktex -p" "*MiKTeX Uninstall*")
        (message "MiKTeX installé à l'extérieur de Scoop. Désinstallez manuellement.")))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Agents IA — Catalogue et gestion
;;; ═══════════════════════════════════════════════════════════════════

;; Déclarations pour satisfaire le byte-compiler (metal-agent.el peut ne
;; pas être chargé au moment où ce fichier est byte-compilé).
(defvar metal-agent-providers)
(defvar metal-agent-provider)
(declare-function metal-agent-authentifier-cli "metal-agent" (&optional id force))

(defvar metal-deps-agents-catalogue nil
  "Catalogue des agents IA installables/utilisables via l'Assistant.

IMPORTANT : ne plus coder d'agents en dur ici.  Le catalogue est
desormais charge depuis un fichier editable par l'utilisateur
(voir `metal-deps-agents-catalogue-fichier' dans le module
`metal-agents-catalogue-externe').  Cette variable est peuplee au
chargement de ce module ; elle reste nil si le module n'est pas charge.

Format de chaque entree : (ID :nom S :commande S ...).  Voir l'en-tete
du fichier catalogue pour la liste complete des champs.")

(defun metal-deps--claude-authentifie-p ()
  "Détection multi-OS pour Claude : fichier credentials OU keychain natif.

- Linux/Windows : présence de ~/.claude/.credentials.json
- macOS         : entrée « Claude Code-credentials » dans le Keychain
- Linux moderne : entrée correspondante dans Secret Service (libsecret)
- Windows       : entrée dans le Credential Manager (via cmdkey)"
  (or (file-exists-p (expand-file-name "~/.claude/.credentials.json"))
      ;; macOS Keychain
      (and (eq system-type 'darwin)
           (executable-find "security")
           (zerop (call-process
                   "security" nil nil nil
                   "find-generic-password" "-s" "Claude Code-credentials")))
      ;; Linux Secret Service (GNOME Keyring, KWallet via libsecret).
      (and (memq system-type '(gnu/linux gnu))
           (executable-find "secret-tool")
           (zerop (call-process
                   "secret-tool" nil nil nil
                   "search" "service" "Claude Code-credentials")))
      ;; Windows Credential Manager.
      (and (eq system-type 'windows-nt)
           (executable-find "cmdkey")
           (with-temp-buffer
             (call-process "cmdkey" nil t nil "/list")
             (goto-char (point-min))
             (re-search-forward "Claude Code-credentials" nil t)))))

;; (defun metal-deps--agent-authentifie-p (spec)
;;   "Retourne t si l'agent défini par SPEC semble authentifié.
;; Vérifie dans l'ordre :
;;   1. La fonction :auth-verifier (si définie).
;;   2. Au moins un des :auth-fichiers existe.
;;   3. Au moins une des :auth-env est définie et non vide."
;;   (let ((verifier  (plist-get spec :auth-verifier))
;;         (fichiers  (plist-get spec :auth-fichiers))
;;         (env-vars  (plist-get spec :auth-env)))
;;     (or (and verifier
;;              (functionp verifier)
;;              (ignore-errors (funcall verifier)))
;;         (cl-some (lambda (f) (file-exists-p (expand-file-name f))) fichiers)
;;         (cl-some (lambda (v) (let ((val (getenv v)))
;;                                (and val (not (string-empty-p val)))))
;;                  env-vars))))

(defun metal-deps--agent-authentifie-p (spec)
  "Compatibilité : non-nil seulement si l'agent est *prouvé* authentifié."
  (eq 'oui (metal-agent-etat-auth (car (rassq spec metal-deps-agents-catalogue)))))

(defun metal-deps--quote-safe (s)
  "Quote S pour le shell sans backslasher inutilement (cf. `@google/x')."
  (if (string-match-p "\\`[A-Za-z0-9@/._+-]+\\'" s)
      s
    (shell-quote-argument s)))

(defun metal-deps--agent-cli-installee-p (agent-spec)
  "Retourne le chemin de la CLI si elle est installée, sinon nil.
AGENT-SPEC est le PLIST (sans le ID) du catalogue.

La présence est testée sur l'EXÉCUTABLE, pas sur la commande complète :
certaines commandes comportent une sous-commande (ex. \"gh copilot\", où
l'exécutable réel est \"gh\" et \"copilot\" est une extension).  On utilise
`:executable' si fourni, sinon le PREMIER mot de `:commande'.  Ainsi
`executable-find' cherche bien un binaire existant plutôt qu'une chaîne
à plusieurs mots qui ne correspond à aucun fichier."
  (let* ((commande (plist-get agent-spec :commande))
         (executable (or (plist-get agent-spec :executable)
                         (and commande
                              (car (split-string commande "[ \t]+" t))))))
    (and executable (executable-find executable))))

(defun metal-deps--agent-enregistre-p (id)
  "Retourne t si l'agent ID est dans `metal-agent-providers'."
  (and (boundp 'metal-agent-providers)
       (assq id metal-agent-providers)))

(defun metal-deps--agent-complet-p (id agent-spec)
  "Retourne le chemin de la CLI si l'agent ID est utilisable, sinon nil.

Prédicat PUR (sans effet de bord) : le statut « installé » repose sur la
présence réelle de la CLI (`metal-deps--agent-cli-installee-p'), et non
sur l'enregistrement dans `metal-agent-providers' (persisté via Custom,
peu fiable comme unique source de vérité).

L'enregistrement en mémoire des agents dont la CLI est présente est géré
séparément par `metal-deps--synchroniser-agents-installes', appelé une
seule fois avant le rendu — jamais depuis un prédicat d'affichage."
  (ignore id)
  (metal-deps--agent-cli-installee-p agent-spec))

(defun metal-deps--synchroniser-agents-installes ()
  "Enregistrer en mémoire les agents du catalogue dont la CLI est présente.
À appeler UNE FOIS avant de construire l'affichage de l'assistant.  Sans
effet de bord pendant le rendu : évite que `metal-agent-providers' change
au milieu de la boucle d'affichage (source de désynchronisation des
boutons).  N'écrit pas dans Custom ; se contente de peupler la variable
en mémoire pour que `metal-agent.el' connaisse les agents utilisables."
  (unless (boundp 'metal-agent-providers)
    (defvar metal-agent-providers nil))
  (dolist (entry metal-deps-agents-catalogue)
    (let* ((id   (car entry))
           (spec (cdr entry)))
      (when (and (metal-deps--agent-cli-installee-p spec)
                 (not (metal-deps--agent-enregistre-p id))
                 (fboundp 'metal-deps--agent-spec->provider-entry))
        (add-to-list 'metal-agent-providers
                     (metal-deps--agent-spec->provider-entry id spec)
                     t)))))

;; (defun metal-deps--agent-spec->provider-entry (id spec)
;;   "Convertit une entrée du catalogue en entrée pour `metal-agent-providers'.
;; Propage tous les champs que `metal-agent.el' lit sur le provider, y
;; compris `:isoler-fichier' (isolation des CLI exploratoires comme agy /
;; codex) et `:dernier-message' (lecture de la réponse via fichier)."
;;   (let ((entry (list :label       (plist-get spec :nom)
;;                      :color       (plist-get spec :couleur)
;;                      :command     (plist-get spec :commande)
;;                      :args        (plist-get spec :args)
;;                      :buffer-name (format "*Metal %s*" (plist-get spec :nom))
;;                      :format      (plist-get spec :format)
;;                      :auth-args   (plist-get spec :auth-args)
;;                      :auth-aide   (plist-get spec :auth-aide))))
;;     ;; Champs optionnels : propagés seulement si présents dans le catalogue,
;;     ;; pour ne pas polluer l'entrée provider avec des nil inutiles.
;;     (dolist (cle '(:isoler-fichier :dernier-message :via-process :extract-fn))
;;       (when (plist-member spec cle)
;;         (setq entry (plist-put entry cle (plist-get spec cle)))))
;;     (cons id entry)))


(defun metal-deps--agent-spec->provider-entry (id spec)
  "Convertit une spécification d'agent ID et SPEC en entrée pour `metal-agent-providers`.

Deux régimes selon que l'agent est défini dans le catalogue ou non :

- Agent PRÉSENT dans `metal-deps-agents-catalogue' : on n'enregistre
  qu'un état MINIMAL (`:label', plus `:catalogue t' comme marqueur).
  Toute la config (`:command', `:args', `:format'…) est relue à la
  volée depuis le catalogue par `metal-agent--provider-prop'.  Ainsi,
  modifier le catalogue suffit ; aucune copie figée ne peut diverger.

- Agent ABSENT du catalogue (créé hors Assistant, cas résiduel) : on
  conserve l'entrée COMPLÈTE, car `metal-custom.el' est alors la seule
  source de vérité pour cet agent."
  (if (and (boundp 'metal-deps-agents-catalogue)
           (assq id metal-deps-agents-catalogue))
      ;; Agent du catalogue : état minimal, config relue du catalogue.
      (cons id (list :label (plist-get spec :nom)
                     :catalogue t))
    ;; Agent hors catalogue : entrée complète (Custom = seule source).
    (let* ((commande (plist-get spec :commande))
           (args-bruts (plist-get spec :args))
           (format-style (plist-get spec :format))
           (plist-interne (list :label       (plist-get spec :nom)
                                :color       (plist-get spec :couleur)
                                :command     commande
                                :args        args-bruts
                                :buffer-name (format "*Metal %s*" (plist-get spec :nom))
                                :format      format-style
                                :via-process (plist-get spec :via-process)
                                :auth-mode   (or (plist-get spec :auth-mode)
                                                 (if (or (plist-get spec :auth-args)
                                                         (plist-get spec :auth-fichiers))
                                                     'interne
                                                   'externe)))))
      (cons id plist-interne))))


(defun metal-deps--assurer-npm-prefix-user ()
  "Configure npm pour installer en mode utilisateur (~/.npm-global).
Évite les erreurs EACCES sur Linux où `npm install -g' essaie sinon
d'écrire dans /usr/local/lib/node_modules (root requis).

Fonction idempotente — sûre à appeler plusieurs fois.  N'agit que sur
Linux ; sur macOS (npm via Homebrew) et Windows (Scoop), les permissions
sont déjà OK par défaut.

Modifications :
1. Crée ~/.npm-global si nécessaire
2. Configure « npm config set prefix » vers ce dossier
3. Ajoute ~/.npm-global/bin à `exec-path' et `PATH' pour la session
4. Ajoute la ligne export PATH=... à ~/.bashrc et ~/.zshrc si absente"
  (when (and (eq system-type 'gnu/linux)
             (executable-find "npm"))
    (let* ((prefix (expand-file-name "~/.npm-global"))
           (bin (expand-file-name "bin" prefix))
           (prefix-actuel
            (string-trim
             (shell-command-to-string "npm config get prefix 2>/dev/null"))))
      ;; 1) Créer le dossier si nécessaire
      (unless (file-directory-p prefix)
        (make-directory prefix t))
      ;; 2) Configurer npm si pas déjà fait
      (unless (string= prefix-actuel prefix)
        (call-process "npm" nil nil nil "config" "set" "prefix" prefix)
        (metal-deps--journaliser
         "npm configuré pour utiliser ~/.npm-global (évite EACCES sur npm install -g)"))
      ;; 3) Ajouter bin à exec-path et PATH pour la session courante
      (add-to-list 'exec-path bin)
      (let ((path-env (or (getenv "PATH") "")))
        (unless (string-match-p (regexp-quote bin) path-env)
          (setenv "PATH" (concat bin path-separator path-env))))
      ;; 4) Persister dans les shell rc files si présents
      (dolist (rc '("~/.bashrc" "~/.zshrc" "~/.profile"))
        (let ((rc-path (expand-file-name rc)))
          (when (file-exists-p rc-path)
            (with-temp-buffer
              (insert-file-contents rc-path)
              (goto-char (point-min))
              (unless (search-forward "npm-global/bin" nil t)
                (goto-char (point-max))
                (unless (bolp) (insert "\n"))
                (insert "\n# Added by MetalEmacs Assistant for npm user prefix\n"
                        "export PATH=\"$HOME/.npm-global/bin:$PATH\"\n")
                (let ((inhibit-message t))
                  (write-region (point-min) (point-max) rc-path nil 'quiet))
                (metal-deps--journaliser
                 "PATH npm-global ajouté à %s" rc)))))))))

(defun metal-deps--commande-installation-cli (agent-spec)
  "Retourne (PROG ARGS… PAQUET) pour installer la CLI de AGENT-SPEC.
Priorité : pipx > npm > brew.  Sur Linux, configure aussi le prefix
npm en mode utilisateur pour éviter les erreurs EACCES."
  (cond
   ((and (plist-get agent-spec :paquet-pipx) (executable-find "pipx"))
    (list "pipx" "install" (plist-get agent-spec :paquet-pipx)))
   ((and (plist-get agent-spec :paquet-pipx) (executable-find "pip"))
    (list "pip" "install" "--user" (plist-get agent-spec :paquet-pipx)))
   ((and (plist-get agent-spec :paquet-npm) (executable-find "npm"))
    ;; Configurer le prefix user sur Linux avant tout npm install -g.
    (metal-deps--assurer-npm-prefix-user)
    (list "npm" "install" "-g" (plist-get agent-spec :paquet-npm)))
   ((and (plist-get agent-spec :paquet-brew) (executable-find "brew"))
    (list "brew" "install" (plist-get agent-spec :paquet-brew)))
   (t nil)))

(defun metal-deps--commande-desinstallation-cli (agent-spec)
  "Retourne (PROG ARGS… PAQUET) pour désinstaller la CLI de AGENT-SPEC."
  (cond
   ((and (plist-get agent-spec :paquet-pipx) (executable-find "pipx"))
    (list "pipx" "uninstall" (plist-get agent-spec :paquet-pipx)))
   ((and (plist-get agent-spec :paquet-pipx) (executable-find "pip"))
    (list "pip" "uninstall" "-y" (plist-get agent-spec :paquet-pipx)))
   ((and (plist-get agent-spec :paquet-npm) (executable-find "npm"))
    ;; Même prefix user qu'à l'install pour que npm trouve le paquet.
    (metal-deps--assurer-npm-prefix-user)
    (list "npm" "uninstall" "-g" (plist-get agent-spec :paquet-npm)))
   ((and (plist-get agent-spec :paquet-brew) (executable-find "brew"))
    (list "brew" "uninstall" (plist-get agent-spec :paquet-brew)))
   (t nil)))

(defun metal-deps--install-manuelle-pour (spec)
  "Retourne le texte d'instructions d'installation manuelle pour SPEC.
Cherche d'abord une entrée pour `system-type', sinon une entrée
fallback `t', sinon nil."
  (let ((manuelle (plist-get spec :install-manuelle)))
    (or (cdr (assq system-type manuelle))
        (cdr (assq t           manuelle)))))

(defun metal-deps--gestionnaires-suggeres (agent-spec)
  "Retourne une liste textuelle des gestionnaires que AGENT-SPEC pourrait
utiliser, mais qui ne sont pas installés sur le système.  Ex:
\\='(\"npm (Node.js)\" \"brew (Homebrew)\")'."
  (delq nil
        (list (and (plist-get agent-spec :paquet-npm)
                   (not (executable-find "npm"))
                   "npm (installer Node.js)")
              (and (plist-get agent-spec :paquet-pipx)
                   (not (executable-find "pipx"))
                   (not (executable-find "pip"))
                   "pipx ou pip (installer Python)")
              (and (plist-get agent-spec :paquet-brew)
                   (not (executable-find "brew"))
                   (memq system-type '(darwin gnu/linux))
                   "brew (Homebrew)"))))

(defun metal-deps--afficher-aide (titre corps)
  "Affiche un buffer d'aide en help-mode avec TITRE et CORPS.
Les URL dans CORPS deviennent cliquables via `goto-address-mode'."
  (let* ((buf-name (format "*MetalEmacs — %s*" titre))
         (buf (get-buffer-create buf-name)))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize (format "%s\n" titre)
                            'face '(:weight bold :height 1.2)))
        (insert (make-string 60 ?─) "\n\n")
        (insert corps)
        (insert "\n\nFermez ce buffer avec C-x k quand terminé.\n"))
      (goto-char (point-min))
      (help-mode)
      (when (fboundp 'goto-address-mode)
        (goto-address-mode 1))
      (setq buffer-read-only t))
    (display-buffer buf)))

(defun metal-deps--afficher-aide-install (nom corps)
  "Affiche un buffer d'aide à l'installation manuelle.
NOM est le nom de l'agent ; CORPS est le texte des instructions."
  (metal-deps--afficher-aide (format "Installation manuelle — %s" nom) corps))

(defun metal-deps--desinstall-manuelle-pour (spec)
  "Retourne le texte de desinstallation manuelle pour SPEC.
Cherche `:desinstall-manuelle' pour `system-type', sinon l'entree
fallback `t', sinon nil.  Pendant du `:install-manuelle'."
  (let ((manuelle (plist-get spec :desinstall-manuelle)))
    (or (cdr (assq system-type manuelle))
        (cdr (assq t           manuelle)))))

(defun metal-deps--afficher-aide-desinstall (nom corps)
  "Affiche un buffer d'aide à la désinstallation manuelle.
NOM est le nom de l'agent ; CORPS est le texte de la procédure."
  (metal-deps--afficher-aide (format "Désinstallation manuelle — %s" nom) corps))

(defun metal-deps--afficher-procedure-auth (id)
  "Affiche la procédure d'authentification pour l'agent ID.
Utilisé quand la CLI n'est pas installée (impossible de lancer l'auth
en terminal) — pointe l'utilisateur vers l'installation puis détaille
la procédure d'auth pour référence future."
  (let* ((spec (cdr (assq id metal-deps-agents-catalogue)))
         (nom (plist-get spec :nom))
         (aide (plist-get spec :auth-aide)))
    (unless spec
      (user-error "Agent inconnu : %s" id))
    (metal-deps--afficher-aide
     (format "Procédure d'authentification — %s" nom)
     (concat
      "Pour utiliser cet agent, il faut deux étapes :\n\n"
      "  1. Installer la CLI\n"
      "     Cliquez sur le bouton [Installer] de cet agent dans l'Assistant.\n\n"
      "  2. Authentifier la CLI\n"
      (or aide "     Suivez les instructions de la documentation de l'agent.")
      "\n\nUne fois la CLI installée (statut ✓), cliquez sur « authentifier »\n"
      "dans cette section pour lancer le flux d'authentification dans un terminal."))))


(defun metal-deps--installer-agent-ia (id)
  "Installe l'agent ID : enregistre dans `metal-agent-providers' + installe CLI.

Si aucun gestionnaire automatique n'est disponible pour l'OS courant,
affiche un buffer d'aide avec les instructions manuelles (champ
`:install-manuelle' du catalogue) plutôt que de lever une erreur sèche."
  (let* ((spec (cdr (assq id metal-deps-agents-catalogue))))
    (unless spec
      (user-error "Agent inconnu dans le catalogue : %s" id))
    ;; 1) Enregistrer dans metal-agent-providers (persisté via Custom).
    (unless (boundp 'metal-agent-providers)
      (require 'metal-agent nil t))
    (unless (boundp 'metal-agent-providers)
      (defvar metal-agent-providers nil))
    (if (metal-deps--agent-enregistre-p id)
        (metal-deps--journaliser "Agent « %s » déjà enregistré (%s)"
                                 (plist-get spec :nom) id)
      (customize-save-variable
       'metal-agent-providers
       (append metal-agent-providers
               (list (metal-deps--agent-spec->provider-entry id spec))))
      (message "Agent « %s » enregistré (%s)." (plist-get spec :nom) id)
      (metal-deps--journaliser "Agent « %s » enregistré dans metal-agent-providers"
                               (plist-get spec :nom)))
    ;; 2) Installer la CLI si absente.
    (cond
     ((metal-deps--agent-cli-installee-p spec)
      (message "Agent « %s » : configuré ; CLI déjà installée."
               (plist-get spec :nom)))
     (t
      (let ((cmd (metal-deps--commande-installation-cli spec)))
        (cond
         ;; Cas 1 : un gestionnaire automatique est disponible → lancer compile.
         (cmd
          (let* ((cmdline (mapconcat #'metal-deps--quote-safe cmd " "))
                 (compilation-buffer-name-function
                  (lambda (_) (metal-console-nom (format "Installation %s" (plist-get spec :nom))))))
            (when (yes-or-no-p
                   (format "Installer « %s » via %s ?  Commande : %s "
                           (plist-get spec :nom) (car cmd) cmdline))
              (metal-deps--journaliser "Installation CLI : %s" cmdline)
              (let ((buf (compile cmdline t))
                    (agent-spec spec))
                (when (buffer-live-p buf)
                  (metal-console--selectionner-plus-tard buf)
                  (with-current-buffer buf
                    (when (fboundp 'ansi-color-compilation-filter)
                      (add-hook 'compilation-filter-hook
                                'ansi-color-compilation-filter nil t))
                    ;; `compile' est asynchrone : à la fin, rafraîchir le
                    ;; PATH de session (le binaire de l'agent vient d'être
                    ;; posé dans un dossier qu'Emacs ne connaît pas encore)
                    ;; et re-rendre l'Assistant, pour que l'agent apparaisse
                    ;; installé SANS redémarrer Emacs.
                    (setq-local
                     compilation-finish-functions
                     (list
                      (lambda (_compil-buf _msg)
                        (metal-deps--rafraichir-path-agent agent-spec)
                        (if (metal-deps--agent-cli-installee-p agent-spec)
                            (metal-deps--journaliser
                             "Agent « %s » : CLI détectée après installation (sans redémarrage)"
                             (plist-get agent-spec :nom))
                          (metal-deps--journaliser
                           "Agent « %s » : CLI installée mais non détectée ; un nouveau terminal / redémarrage peut être requis"
                           (plist-get agent-spec :nom)))
                        (when (fboundp 'metal-deps-afficher-etat)
                          (run-with-timer 0.5 nil #'metal-deps-afficher-etat t))))))))
              (message
               "Installation lancée.  Une fois terminée, utiliser le bouton « Authentifier » ou « M-x metal-agent-authentifier-cli »."))))
         ;; Cas 2 : pas de gestionnaire mais des instructions manuelles.
         ((metal-deps--install-manuelle-pour spec)
          (metal-deps--afficher-aide-install
           (plist-get spec :nom)
           (metal-deps--install-manuelle-pour spec)))
         ;; Cas 3 : pas de gestionnaire et pas d'instructions.
         ;; Si l'agent a besoin de npm et que Node.js n'est pas installé,
         ;; proposer directement de l'installer (au lieu d'un buffer
         ;; d'aide qui force l'utilisateur à scroller chercher Node.js).
         ((and (plist-get spec :paquet-npm)
               (not (metal-deps--nodejs-present-p)))
          (if (yes-or-no-p
               (format "« %s » nécessite Node.js (npm), qui n'est pas installé.  L'installer maintenant ? "
                       (plist-get spec :nom)))
              (progn
                (metal-deps--journaliser
                 "Install agent « %s » bloquée : Node.js manquant — lancement de l'installation Node.js"
                 (plist-get spec :nom))
                (metal-deps-installer-nodejs)
                (message
                 "Node.js : installation en cours/instructions affichées.  Une fois terminée, cliquez à nouveau sur « Installer » pour %s."
                 (plist-get spec :nom)))
            (message "Installation de « %s » annulée."
                     (plist-get spec :nom))))
         ;; Sinon : afficher un message générique pointant vers
         ;; les prérequis manquants (pipx, brew…).
         (t
          (let ((manquants (metal-deps--gestionnaires-suggeres spec)))
            (metal-deps--afficher-aide-install
             (plist-get spec :nom)
             (concat
              "Aucun gestionnaire de paquets reconnu n'est installé sur ce système.\n\n"
              "Pour installer « " (plist-get spec :nom) " », vous avez besoin de l'un de :\n"
              (mapconcat (lambda (g) (concat "  • " g)) manquants "\n")
              "\n\nInstallez d'abord l'un de ces prérequis depuis la section "
              "« 📦 Gestionnaires de paquets » de l'Assistant, puis cliquez à "
              "nouveau sur « Installer » pour cet agent.")))))))))) 

(defun metal-deps--desinstaller-agent-ia (id)
  "Désinstalle l'agent ID : retire de `metal-agent-providers' + désinstalle CLI.

Si la CLI est présente mais n'a pas été posée par un gestionnaire de
paquets connu (npm, brew, pipx), l'Assistant ne peut rien désinstaller :
il affiche alors la procédure manuelle et NE TOUCHE À RIEN — ni au
registre, ni au catalogue.  Retirer l'agent du registre dans ce cas ne
changerait pas son statut (qui reflète la présence de la CLI) et
laisserait l'utilisateur devant un état à moitié défait."
  (let* ((spec (cdr (assq id metal-deps-agents-catalogue)))
         (nom  (plist-get spec :nom))
         (installee (and spec (metal-deps--agent-cli-installee-p spec)))
         ;; Non désinstallable : CLI présente, mais aucun gestionnaire de
         ;; paquets connu ne peut la retirer.
         (bloque (and installee
                      (null (metal-deps--commande-desinstallation-cli spec)))))
    (unless spec
      (user-error "Agent inconnu dans le catalogue : %s" id))
    ;; Cas « non désinstallable » : afficher la procédure et NE RIEN
    ;; modifier — ni registre, ni catalogue, ni confirmation demandée.
    (when bloque
      (let ((chemin (and (plist-get spec :commande)
                         (executable-find (plist-get spec :commande)))))
        (metal-deps--journaliser
         "Désinstallation impossible depuis l'Assistant pour « %s »" nom)
        (metal-deps--afficher-aide-desinstall
         nom
         (concat
          "« " nom " » ne peut pas être désinstallé depuis l'Assistant.\n\n"
          "Sa CLI n'a pas été posée par un gestionnaire de paquets (npm,\n"
          "Homebrew, pipx) : elle vient d'un script d'installation qui a\n"
          "copié le binaire et modifié votre profil de shell.  Il n'existe\n"
          "aucune commande de désinstallation à lancer.\n\n"
          "Procédure manuelle\n"
          "──────────────────\n\n"
          (or (metal-deps--desinstall-manuelle-pour spec)
              (concat
               "  1. Supprimer le binaire :\n"
               (if chemin
                   (concat "       rm " chemin "\n\n")
                 "       (binaire introuvable dans le PATH)\n\n")
               "  2. Retirer du profil de shell (~/.zshrc, ~/.bashrc) les\n"
               "     lignes de PATH et d'alias ajoutées par l'installeur.\n\n"
               "  3. Rouvrir un terminal, puis cliquer « Rafraîchir » ici.\n"))
          "\nTant que le binaire est joignable, cette ligne continuera\n"
          "d'afficher « Désinstaller » : le statut reflète la présence de\n"
          "la CLI sur le système."))))
    (when (and (not bloque)
               (yes-or-no-p (format "Désinstaller complètement « %s » (registre + CLI) ? " nom)))
      ;; 1) Désenregistrer.
      (when (metal-deps--agent-enregistre-p id)
        (customize-save-variable
         'metal-agent-providers
         (assq-delete-all id (and (boundp 'metal-agent-providers)
                                  metal-agent-providers)))
        ;; Si c'était l'agent actif, on bascule sur un autre disponible (ou nil).
        (when (and (boundp 'metal-agent-provider)
                   (eq metal-agent-provider id))
          (customize-save-variable
           'metal-agent-provider
           (car-safe (car-safe metal-agent-providers))))
        (metal-deps--journaliser "Agent « %s » retiré de metal-agent-providers" nom))
      ;; 2) Désinstaller la CLI si présente.
      ;;
      ;; Le cas « CLI présente sans gestionnaire connu » n'arrive plus
      ;; ici : le garde `bloque' l'a intercepté en amont, avant toute
      ;; modification.  Restent deux cas.
      (let ((cmd (and (metal-deps--agent-cli-installee-p spec)
                      (metal-deps--commande-desinstallation-cli spec))))
        (if cmd
            ;; Gestionnaire de paquets connu.  Le message de fin viendra
            ;; du tampon de compilation : `compile' est asynchrone.
            (let* ((cmdline (mapconcat #'metal-deps--quote-safe cmd " "))
                   (compilation-buffer-name-function
                    (lambda (_) (metal-console-nom (format "Désinstallation %s" nom)))))
              (metal-deps--journaliser "Désinstallation CLI : %s" cmdline)
              (metal-console--selectionner-plus-tard (compile cmdline t))
              (message "Désinstallation de « %s » lancée…" nom))
          ;; CLI absente : il n'y avait rien à retirer.
          (message "« %s » retiré du registre (CLI déjà absente)." nom))))))

(defun metal-deps--authentifier-agent-ia (id)
  "Lance l'authentification interactive pour l'agent ID."
  (let ((spec (cdr (assq id metal-deps-agents-catalogue))))
    (unless (metal-deps--agent-cli-installee-p spec)
      (user-error "CLI de « %s » introuvable — installer d'abord" (plist-get spec :nom)))
    (require 'metal-agent nil t)
    (if (fboundp 'metal-agent-authentifier-cli)
        (metal-agent-authentifier-cli id)
      (user-error "metal-agent.el n'est pas chargé"))))

(defun metal-deps--agent-catalogue->outil (entry)
  "Convertit une entrée du catalogue en outil pour `metal-deps-outils'.
Le statut « installé » signifie : enregistré dans `metal-agent-providers'
ET CLI présente sur le système."
  (let* ((id (car entry))
         (spec (cdr entry))
         (nom (plist-get spec :nom))
         (desc (plist-get spec :description)))
    (list :nom nom
          :verifier      (lambda () (metal-deps--agent-complet-p id spec))
          :installer     (lambda () (metal-deps--installer-agent-ia id))
          :desinstaller  (lambda () (metal-deps--desinstaller-agent-ia id))
          :categorie     'agents-ia
          :description   desc
          :agent-id      id)))

;;; ═══════════════════════════════════════════════════════════════════
;;; PATH du shell (macOS et Linux)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Deux PATH coexistent, et corriger l'un ne corrige pas l'autre :
;;
;;   — celui d'Emacs, rafraîchi par `metal-deps--ajouter-au-path' et
;;     `metal-deps--configurer-chemins' ;
;;   — celui du shell interactif, écrit dans ~/.zshrc, que l'utilisateur
;;     retrouve dans Terminal.app.
;;
;; Le cas typique est celui d'`agy' : son installeur officiel s'exécute
;; sous bash et écrit sa ligne de PATH dans ~/.bashrc — que zsh, shell par
;; défaut de macOS depuis Catalina, ne lit jamais.  Le binaire est bien
;; dans ~/.local/bin, mais le terminal répond « command not found ».
;;
;; La vérification est une ANALYSE STATIQUE des fichiers de démarrage,
;; pas un lancement du shell.  Un `zsh -lic "echo $PATH"' donnerait la
;; réponse exacte, mais ferait dépendre l'Assistant d'une configuration
;; étudiante inconnue : un shell interactif qui attend une saisie fige
;; Emacs, `call-process' n'ayant pas de délai d'expiration.

(defcustom metal-deps-path-dossiers
  '("~/.local/bin" "/opt/homebrew/bin" "/opt/homebrew/sbin" "~/.npm-global/bin")
  "Dossiers d'installation utilisateur qui doivent figurer dans le PATH.
Seuls ceux qui existent réellement sur le disque sont pris en compte :
inutile de déclarer un dossier vide dans le fichier du shell."
  :type '(repeat directory)
  :group 'metal-deps)

(defconst metal-deps--path-marqueur
  "# MetalEmacs — PATH (bloc géré par l'Assistant, ne pas modifier)"
  "Ligne de repère du bloc écrit par MetalEmacs dans le fichier du shell.
Sert à l'idempotence : le bloc est réécrit sur place, jamais dupliqué.")

(defun metal-deps--path-shell-nom ()
  "Retourne le nom du shell de connexion (\"zsh\", \"bash\", \"fish\"…)."
  (let ((shell (getenv "SHELL")))
    (if (and shell (not (string-empty-p shell)))
        (file-name-nondirectory shell)
      "zsh")))

(defun metal-deps--path-fichiers-lus ()
  "Fichiers de démarrage réellement lus par le shell de l'utilisateur.
C'est le cœur du diagnostic : une déclaration de PATH présente dans
~/.bashrc ne compte PAS si le shell est zsh.  `/etc/paths' et
`/etc/paths.d' sont inclus sur macOS, où `path_helper' les traite au
démarrage de tout shell de connexion."
  (append
   (pcase (metal-deps--path-shell-nom)
     ("bash" '("~/.bash_profile" "~/.bashrc" "~/.profile"))
     ("fish" '("~/.config/fish/config.fish"))
     (_      '("~/.zshenv" "~/.zprofile" "~/.zshrc")))
   (when (eq system-type 'darwin)
     (cons "/etc/paths"
           (ignore-errors
             (directory-files "/etc/paths.d" t "\\`[^.]"))))))

(defun metal-deps--path-fichier-cible ()
  "Fichier de configuration où écrire la correction."
  (expand-file-name
   (pcase (metal-deps--path-shell-nom)
     ("bash" "~/.bash_profile")
     ("fish" "~/.config/fish/config.fish")
     (_      "~/.zshrc"))))

(defun metal-deps--path-dossiers-presents ()
  "Dossiers de `metal-deps-path-dossiers' existant sur le disque."
  (cl-remove-if-not
   #'file-directory-p
   (mapcar (lambda (d) (directory-file-name (expand-file-name d)))
           metal-deps-path-dossiers)))

(defun metal-deps--path-declare-p (dossier)
  "Retourne non-nil si DOSSIER est déclaré dans un fichier lu par le shell.
Les trois écritures usuelles sont reconnues (chemin absolu, $HOME, ~) et
les lignes commentées sont ignorées."
  (let ((motifs (list dossier
                      (replace-regexp-in-string
                       (concat "\\`" (regexp-quote (expand-file-name "~")))
                       "$HOME" dossier)
                      (replace-regexp-in-string
                       (concat "\\`" (regexp-quote (expand-file-name "~")))
                       "~" dossier))))
    (cl-some
     (lambda (fichier)
       (let ((f (expand-file-name fichier)))
         (and (file-readable-p f)
              (with-temp-buffer
                (insert-file-contents f)
                (cl-some
                 (lambda (motif)
                   (goto-char (point-min))
                   (re-search-forward
                    (concat "^[^#\n]*" (regexp-quote motif)) nil t))
                 motifs)))))
     (metal-deps--path-fichiers-lus))))

(defun metal-deps--path-manquants ()
  "Dossiers présents sur le disque mais absents du PATH du shell.
Mémoïsé : le rendu de l'Assistant interroge le même état plusieurs fois."
  (metal-deps--memo
   'path-shell-manquants
   (lambda ()
     (cl-remove-if #'metal-deps--path-declare-p
                   (metal-deps--path-dossiers-presents)))))

(defun metal-deps--path-shell-correct-p ()
  "Prédicat d'état pour l'Assistant : t si le PATH du shell est complet."
  (null (metal-deps--path-manquants)))

(defun metal-deps--path-description ()
  "Description dynamique affichée dans l'Assistant."
  (let ((manquants (metal-deps--path-manquants))
        (fichier (file-name-nondirectory (metal-deps--path-fichier-cible))))
    (if manquants
        (format "%s absent%s de %s"
                (mapconcat #'abbreviate-file-name manquants ", ")
                (if (cdr manquants) "s" "") fichier)
      (format "%s complet (%s)" fichier (metal-deps--path-shell-nom)))))

(defun metal-deps--path-ligne-export (dossiers)
  "Retourne la ligne d'export à écrire pour DOSSIERS, selon le shell."
  (let ((abreges (mapcar (lambda (d)
                           (replace-regexp-in-string
                            (concat "\\`" (regexp-quote (expand-file-name "~")))
                            "$HOME" d))
                         dossiers)))
    (if (string= (metal-deps--path-shell-nom) "fish")
        (concat "fish_add_path " (string-join abreges " "))
      (concat "export PATH=\"" (string-join abreges ":") ":$PATH\""))))

(defun metal-deps-corriger-path-shell ()
  "Déclare les dossiers d'installation utilisateur dans le fichier du shell.
Idempotente : le bloc repéré par `metal-deps--path-marqueur' est réécrit
sur place s'il existe déjà, jamais dupliqué — un étudiant peut donc
cliquer « Corriger » autant de fois qu'il veut.  Une copie de sauvegarde
du fichier est faite avant toute écriture.

Le PATH de la session Emacs est rafraîchi dans la foulée ; le PATH du
terminal, lui, ne changera qu'à l'ouverture d'un nouvel onglet."
  (interactive)
  (let* ((dossiers (metal-deps--path-dossiers-presents))
         (fichier (metal-deps--path-fichier-cible))
         (bloc (concat metal-deps--path-marqueur "\n"
                       (metal-deps--path-ligne-export dossiers) "\n")))
    (if (null dossiers)
        (message "Aucun dossier à déclarer : rien à corriger.")
      (make-directory (file-name-directory fichier) t)
      (when (file-exists-p fichier)
        (copy-file fichier (concat fichier ".metal-sauvegarde") t)
        (metal-deps--journaliser "Sauvegarde : %s.metal-sauvegarde" fichier))
      (with-temp-buffer
        (when (file-readable-p fichier)
          (insert-file-contents fichier))
        ;; Retirer un bloc MetalEmacs antérieur (marqueur + ligne suivante)
        ;; avant de réécrire : c'est ce qui rend l'opération rejouable et
        ;; permet d'ajouter un dossier apparu depuis la première correction.
        (goto-char (point-min))
        (while (re-search-forward
                (concat "^" (regexp-quote metal-deps--path-marqueur) "\n.*\n?")
                nil t)
          (replace-match ""))
        (goto-char (point-max))
        (unless (or (bobp) (bolp)) (insert "\n"))
        (insert "\n" bloc)
        ;; Fins de ligne Unix imposées : un fichier de shell en CRLF fait
        ;; échouer zsh sur « command not found: $'\r' ».
        (let ((coding-system-for-write 'utf-8-unix))
          (write-region (point-min) (point-max) fichier nil 'silencieux)))
      ;; Côté Emacs, appliquer immédiatement.
      (dolist (d dossiers) (metal-deps--ajouter-au-path d))
      (metal-deps--cache-vider)
      (metal-deps--journaliser "PATH du shell corrigé dans %s : %s"
                               fichier (string-join dossiers ", "))
      (message "PATH déclaré dans %s — ouvrez un nouveau terminal."
               (abbreviate-file-name fichier)))))

(defun metal-deps-lier-agy ()
  "Crée un lien `agy' quand seul l'exécutable `antigravity' est présent.
Le cask Homebrew installe le binaire sous le nom `antigravity', alors que
le catalogue d'agents et le CLI attendent tous deux `agy'."
  (interactive)
  (let ((source (executable-find "antigravity"))
        (cible (expand-file-name "~/.local/bin/agy")))
    (cond
     ((executable-find "agy")
      (message "agy est déjà accessible."))
     ((null source)
      (message "Ni agy ni antigravity ne sont installés."))
     ((y-or-n-p (format "Créer le lien %s vers %s ? "
                        (abbreviate-file-name cible) source))
      (make-directory (file-name-directory cible) t)
      (make-symbolic-link source cible t)
      (metal-deps--ajouter-au-path (file-name-directory cible))
      (metal-deps--cache-vider)
      (metal-deps--journaliser "Lien agy créé vers %s" source)
      (message "Lien créé : %s" (abbreviate-file-name cible))))))

;;;###autoload
(defun metal-deps-verifier-path ()
  "Affiche un diagnostic du PATH : Emacs, shell, et exécutables attendus."
  (interactive)
  (metal-deps--cache-vider)
  (let ((manquants (metal-deps--path-manquants)))
    (with-current-buffer (get-buffer-create "*MetalEmacs PATH*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert "  Diagnostic du PATH\n  " (make-string 66 ?─) "\n\n")
        (insert (format "  Système : %s\n" (metal-deps--nom-systeme)))
        (insert (format "  Shell   : %s\n" (metal-deps--path-shell-nom)))
        (insert (format "  Fichier : %s\n\n"
                        (abbreviate-file-name (metal-deps--path-fichier-cible))))
        (insert "  Fichiers lus par ce shell\n")
        (dolist (f (metal-deps--path-fichiers-lus))
          (insert (format "    %-40s %s\n" (abbreviate-file-name f)
                          (if (file-readable-p (expand-file-name f))
                              "présent" "absent"))))
        (insert "\n  Dossiers attendus\n")
        (dolist (d (mapcar (lambda (x) (directory-file-name (expand-file-name x)))
                           metal-deps-path-dossiers))
          (insert (format "    %-40s %s\n" (abbreviate-file-name d)
                          (cond ((not (file-directory-p d)) "absent du disque")
                                ((member d manquants) "hors PATH du shell")
                                (t "déclaré")))))
        (insert "\n  Exécutables\n")
        (dolist (x '("agy" "claude" "codex" "quarto" "swipl" "node" "git"))
          (insert (format "    %-40s %s\n" x
                          (or (executable-find x) "introuvable dans Emacs"))))
        (when manquants
          (insert "\n  M-x metal-deps-corriger-path-shell pour corriger.\n"))
        (goto-char (point-min))
        (special-mode)))
    (display-buffer "*MetalEmacs PATH*")
    manquants))


;;; ═══════════════════════════════════════════════════════════════════
;;; Liste des outils
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-deps-outils
  '(;; Prérequis système
    (:nom "HOME (Windows)" 
     :verifier metal-deps--home-configure-p
     :installer ignore 
     :desinstaller nil
     :categorie prerequis 
     :windows-seulement t)
    (:nom "Git" 
     :verifier metal-deps--git-present-p
     :installer metal-deps-installer-git 
     :desinstaller nil
     :categorie prerequis 
     :windows-seulement t)
    (:nom "Command Line Tools" 
     :verifier metal-deps--xcode-present-p
     :installer metal-deps-installer-xcode-clt 
     :desinstaller metal-deps-desinstaller-xcode-clt
     :categorie prerequis 
     :macos-seulement t)
    ;; PATH du shell : `~/.local/bin' n'est pas dans le PATH par défaut de
    ;; macOS, et l'installeur d'agy écrit sa ligne dans ~/.bashrc, ignoré
    ;; par zsh.  `:libelle-installer' remplace « Installer » par
    ;; « Corriger » : rien n'est installé ici, un fichier est amendé.
    (:nom "PATH du terminal"
     :verifier metal-deps--path-shell-correct-p
     :installer metal-deps-corriger-path-shell
     :libelle-installer "Corriger"
     :desinstaller nil
     :categorie prerequis
     :description metal-deps--path-description
     :condition (lambda () (memq system-type '(darwin gnu/linux))))
    
    ;; Gestionnaires de paquets
    (:nom "Homebrew" 
     :verifier metal-deps--brew-present-p
     :installer metal-deps-installer-homebrew 
     :desinstaller metal-deps-desinstaller-homebrew
     :categorie gestionnaire 
     :macos-seulement t)
    (:nom "Scoop" 
     :verifier metal-deps--scoop-present-p
     :installer metal-deps-installer-scoop 
     :desinstaller metal-deps-desinstaller-scoop
     :categorie gestionnaire 
     :windows-seulement t)
    (:nom "apt" 
     :verifier metal-deps--apt-present-p
     :installer ignore 
     :desinstaller nil
     :categorie gestionnaire 
     :linux-seulement t)
    ;; Node.js / npm : prérequis multi-OS pour les agents IA (Claude,
    ;; ChatGPT, Gemini installés via npm install -g).  Sur Linux il faut
    ;; sudo donc on affiche les commandes ; macOS via brew ; Windows via Scoop.
    (:nom "Node.js (npm)"
     :verifier metal-deps--nodejs-present-p
     :installer metal-deps-installer-nodejs
     :desinstaller metal-deps-desinstaller-nodejs
     :categorie gestionnaire
     :description "Requis pour Claude, ChatGPT et Gemini")
    
    ;; Logiciels
    (:nom "Miniconda" 
     :verifier metal-deps--miniconda-present-p
     :installer metal-deps-installer-miniconda 
     :desinstaller metal-deps-desinstaller-miniconda
     :categorie logiciels)
    (:nom "Quarto" 
     :verifier metal-deps--quarto-present-p
     :installer metal-deps-installer-quarto 
     :desinstaller metal-deps-desinstaller-quarto
     :categorie logiciels)
    (:nom "SWI-Prolog" 
     :verifier metal-deps--swipl-present-p
     :installer metal-deps-installer-swi-prolog 
     :desinstaller metal-deps-desinstaller-swi-prolog
     :categorie logiciels)
    (:nom "MiKTeX" 
     :verifier metal-deps--miktex-present-p
     :installer metal-deps-installer-miktex 
     :desinstaller metal-deps-desinstaller-miktex
     :categorie logiciels 
     :windows-seulement t)
    (:nom "draw.io" 
     :verifier metal-deps--drawio-present-p
     :installer metal-deps-installer-drawio 
     :desinstaller metal-deps-desinstaller-drawio
     :telecharger metal-deps-telecharger-drawio
     :categorie logiciels
     :condition (lambda () (not (eq system-type 'gnu/linux))))
    (:nom "ripgrep" 
     :verifier metal-deps--ripgrep-present-p
     :installer metal-deps-installer-ripgrep 
     :desinstaller metal-deps-desinstaller-ripgrep
     :categorie logiciels
     :description "Recherche multi-fichiers (C-c g)"
     :condition (lambda () (or (not (eq system-type 'darwin))
                               (metal-deps--macos-moderne-p))))
    ;; FFmpeg : lecteur ffplay pour écouter les extraits de voix des
    ;; intervenants (secrétaire d'assemblée).  Hors des installations
    ;; groupées : via Homebrew, il entraîne une quarantaine de dépendances
    ;; et plusieurs minutes d'installation.
    (:nom "FFmpeg"
     :verifier metal-deps--ffmpeg-present-p
     :installer metal-deps-installer-ffmpeg
     :desinstaller metal-deps-desinstaller-ffmpeg
     :categorie logiciels
     :description "Écoute des voix (secrétaire d'assemblée)"
     :hors-groupe t
     :condition (lambda () (or (not (eq system-type 'darwin))
                               (metal-deps--macos-moderne-p))))
    
    ;; PDF.  Poppler + pdf-tools nécessitent une compilation native
    ;; (epdfinfo).  Sur macOS, on ne les propose qu'à partir du seuil
    ;; « moderne » (>= 14) où Homebrew fournit des bottles fiables (Intel
    ;; comme Apple Silicon) : sous ce seuil la compilation depuis la source
    ;; est lente et fragile, et MetalEmacs se rabat sur le visionneur PDF
    ;; intégré `doc-view'.  Hors macOS, le seuil ne s'applique pas.
    ;; Sous Windows, Poppler ne sert pas à pdf-tools (le serveur MSYS2
    ;; apporte le sien) mais à l'import de calendriers PDF (pdftotext) :
    ;; il est offert via Scoop, léger, pour ne pas imposer MSYS2 (~1 Go,
    ;; hors des installations groupées) à une première installation.
    (:nom "Poppler" 
     :verifier metal-deps--poppler-present-p
     :installer metal-deps-installer-poppler 
     :desinstaller metal-deps-desinstaller-poppler
     :categorie pdf
     :description metal-deps--poppler-description
     :condition (lambda () (or (not (eq system-type 'darwin))
                               (metal-deps--macos-moderne-p))))
    (:nom "pdf-tools" 
     :verifier metal-deps--epdfinfo-present-p
     :installer metal-deps-installer-pdf-tools 
     :desinstaller metal-deps-desinstaller-pdf-tools
     :categorie pdf
     :condition (lambda () (and (not (eq system-type 'windows-nt))
                                (or (not (eq system-type 'darwin))
                                    (metal-deps--macos-moderne-p)))))
    ;; MSYS2 : préalable au serveur epdfinfo sous Windows.  Il fournit
    ;; `pacman', et surtout un mingw64/bin où le binaire côtoie ses DLL,
    ;; ce qui évite le conflit classique avec Git for Windows.
    (:nom "MSYS2"
     :verifier metal-deps--msys2-present-p
     :installer metal-pdf-serveur-installer-msys2
     :desinstaller metal-pdf-serveur-desinstaller-msys2
     :categorie pdf
     :description metal-deps--msys2-description
     :windows-seulement t
     ;; Réparation du trousseau de signatures : offerte en permanence dès
     ;; que MSYS2 est là.  Un trousseau PÉRIMÉ est indiscernable d'un
     ;; trousseau sain tant qu'on ne teste que la présence de
     ;; `pubring.gpg' — le bouton ne peut donc pas dépendre d'un
     ;; `:verifier', il doit rester joignable même quand tout paraît vert.
     :action-secondaire metal-deps-msys2-reparer-trousseau
     :bouton-secondaire "Réparer le trousseau"
     ;; Volontairement exclu des installations groupées : un gigaoctet
     ;; déclenché sans y penser passe pour un plantage.
     :hors-groupe t)
    ;; Serveur epdfinfo.  L'installation est offerte ; la RÉVISION de la
    ;; version épinglée ne l'est pas — elle appartient au mainteneur, par
    ;; `M-x metal-pdfinfo-mise-a-jour', et parvient aux étudiants par
    ;; `git pull'.  L'état compare le serveur installé à la version
    ;; épinglée : c'est ce désaccord, silencieux autrement, qui casse
    ;; l'ouverture des PDF.
    ;; Serveur epdfinfo.  Le bouton unique fait le geste adapté à l'état :
    ;; installer le paquet MSYS2 s'il manque, sinon réaligner le Lisp sur
    ;; la version du serveur.  Aucune intervention du mainteneur n'est
    ;; requise : c'est le serveur, qu'on ne choisit pas, qui fait autorité.
    (:nom "Serveur epdfinfo"
     :verifier metal-deps--epdfinfo-accorde-p
     :installer metal-pdf-serveur-reparer
     :desinstaller metal-pdf-serveur-desinstaller
     :categorie pdf
     :description metal-deps--epdfinfo-etat-ligne
     :condition metal-deps--epdfinfo-installable-p)
    ;; Ghostscript : moteur de rendu de `doc-view'.  Proposé seulement là où
    ;; doc-view est le visionneur de repli, c.-à-d. sur les Mac < 14 (où
    ;; pdf-tools n'est pas offert).  Sans lui, doc-view affiche le PDF en
    ;; texte brut au lieu de rendre les pages.
    (:nom "Ghostscript"
     :verifier metal-deps--ghostscript-present-p
     :installer metal-deps-installer-ghostscript
     :desinstaller metal-deps-desinstaller-ghostscript
     :categorie pdf
     :description "Rendu PDF pour doc-view (Mac < 14)"
     :condition (lambda () (and (eq system-type 'darwin)
                                (not (metal-deps--macos-moderne-p))))))
  "Liste des outils gérés par MetalEmacs.")

;; Les outils-agents sont calculés dynamiquement à chaque accès (et non
;; figés au chargement) parce que `metal-agent-providers' peut contenir
;; des agents personnalisés ajoutés par l'utilisateur après le démarrage.

(defun metal-deps--outil-agent-personnalise (provider-entry)
  "Convertit une entrée perso de `metal-agent-providers' en outil.
Un agent perso n'est pas dans le catalogue : pas d'installation auto,
pas de détection d'auth — l'utilisateur a fourni les détails à la main."
  (let* ((id      (car provider-entry))
         (spec    (cdr provider-entry))
         (nom     (or (plist-get spec :label) (symbol-name id)))
         (commande (plist-get spec :command)))
    (list :nom nom
          :verifier      (lambda () (and commande (executable-find commande)))
          :installer     nil
          :desinstaller  (lambda () (metal-deps--retirer-agent-personnalise id))
          :categorie     'agents-ia
          :description   "Agent personnalisé"
          :agent-id      id
          :agent-perso   t)))

(defun metal-deps--definir-agent-defaut (id)
  "Définit l'agent ID comme défaut persistant (via Custom).
Aussi appliqué immédiatement à la session courante."
  (require 'metal-agent nil t)
  (customize-save-variable 'metal-agent-provider id)
  (let* ((spec (cdr (assq id metal-deps-agents-catalogue)))
         (label (or (plist-get spec :nom)
                    (and (boundp 'metal-agent-providers)
                         (plist-get (cdr (assq id metal-agent-providers))
                                    :label))
                    (symbol-name id))))
    (metal-deps--journaliser "Agent par défaut défini : %s (%s)" label id)
    (message "Agent par défaut : %s (sauvegardé)" label))
  (when (fboundp 'force-mode-line-update)
    (force-mode-line-update t))
  (metal-deps-afficher-etat))

(defun metal-deps--retirer-agent-personnalise (id)
  "Retire l'agent personnalisé ID de `metal-agent-providers'.
Ne désinstalle PAS la CLI : l'utilisateur l'a installée à la main,
c'est à lui de la gérer."
  (let* ((spec (and (boundp 'metal-agent-providers)
                    (cdr (assq id metal-agent-providers))))
         (nom (or (plist-get spec :label) (symbol-name id))))
    (when (yes-or-no-p
           (format "Retirer l'agent « %s » de la liste ?  (La CLI ne sera pas désinstallée.) "
                   nom))
      (customize-save-variable
       'metal-agent-providers
       (assq-delete-all id (and (boundp 'metal-agent-providers)
                                metal-agent-providers)))
      ;; Si c'était l'agent actif, basculer vers un autre.
      (when (and (boundp 'metal-agent-provider)
                 (eq metal-agent-provider id))
        (customize-save-variable
         'metal-agent-provider
         (car-safe (car-safe (and (boundp 'metal-agent-providers)
                                  metal-agent-providers)))))
      (metal-deps--journaliser "Agent personnalisé « %s » retiré" nom)
      (message "Agent « %s » retiré." nom))))

(defun metal-deps--ajouter-agent-personnalise ()
  "Ajoute un agent CLI personnalisé à `metal-agent-providers'.
L'utilisateur doit avoir déjà installé la CLI sur son système.
Demande interactivement les informations nécessaires."
  (interactive)
  (require 'metal-agent nil t)
  (let* ((id-str (string-trim
                  (read-string "ID unique (symbole sans espaces, ex: mon-agent) : ")))
         (id (and (not (string-empty-p id-str)) (intern id-str))))
    (unless id
      (user-error "ID requis"))
    (when (assq id metal-deps-agents-catalogue)
      (user-error "L'ID « %s » est utilisé par le catalogue intégré" id-str))
    (when (and (boundp 'metal-agent-providers)
               (assq id metal-agent-providers))
      (user-error "L'ID « %s » est déjà utilisé" id-str))
    (let* ((nom (string-trim
                 (read-string "Nom affiché (ex: Mon Agent) : ")))
           (commande (string-trim
                      (read-string "Commande CLI (ex: mon-cli) : ")))
           (args-str (read-string
                      "Arguments par défaut (séparés par espaces, vide = aucun) : "))
           (args (if (string-empty-p (string-trim args-str))
                     nil
                   (split-string-and-unquote args-str)))
           (format-str
            (completing-read
             "Format de sortie : "
             '("claude-style" "codex-style")
             nil t nil nil "claude-style"))
           (format-sym (intern format-str)))
      (when (string-empty-p nom)
        (user-error "Nom requis"))
      (when (string-empty-p commande)
        (user-error "Commande requise"))
      ;; Avertir si la CLI est introuvable (mais permettre quand même).
      (unless (executable-find commande)
        (unless (yes-or-no-p
                 (format "La commande « %s » est introuvable dans le PATH.  Ajouter quand même ? "
                         commande))
          (user-error "Annulé")))
      (let ((entry (cons id
                         (list :label nom
                               :command commande
                               :args args
                               :buffer-name (format "*Metal %s*" nom)
                               :format format-sym))))
        (customize-save-variable
         'metal-agent-providers
         (append (and (boundp 'metal-agent-providers) metal-agent-providers)
                 (list entry)))
        (metal-deps--journaliser "Agent personnalisé « %s » ajouté (commande : %s)"
                                 nom commande)
        (message "Agent « %s » ajouté." nom)
        (run-with-timer 0.3 nil #'metal-deps-afficher-etat t)))))

(defun metal-deps--sync-providers-avec-catalogue ()
  "Synchronise les entrées catalogue dans `metal-agent-providers'.
Quand le catalogue change `:nom' ou d'autres champs (ex: Codex → ChatGPT,
Gemini CLI → Gemini), les entrées persistées dans Custom gardent
l'ancien nom — donc le `:buffer-name' reste figé (ex: « *Metal Codex* »
alors que le buffer attendu serait « *Metal ChatGPT* »).

Cette fonction met à jour les entrées du catalogue dans providers à
chaque ouverture de l'Assistant.  Idempotent.  Ne touche pas aux
agents personnalisés (qui ne sont pas dans le catalogue)."
  (require 'metal-agent nil t)
  (when (boundp 'metal-agent-providers)
    (let (modifie)
      (dolist (entry metal-deps-agents-catalogue)
        (let* ((id (car entry))
               (spec (cdr entry))
               (provider-existant (assq id metal-agent-providers))
               (nouveau-provider (metal-deps--agent-spec->provider-entry id spec)))
          ;; Si l'agent est déjà enregistré et ses champs ont changé,
          ;; mettre à jour l'entrée.
          (when (and provider-existant
                     (not (equal (cdr provider-existant)
                                 (cdr nouveau-provider))))
            (setq metal-agent-providers
                  (cons nouveau-provider
                        (assq-delete-all id metal-agent-providers)))
            (setq modifie t))))
      (when modifie
        (customize-save-variable 'metal-agent-providers metal-agent-providers)
        (metal-deps--journaliser
         "Providers synchronisés avec le catalogue (label/buffer-name mis à jour)")))))

(defun metal-deps--collecter-outils-agents ()
  "Retourne la liste des outils-agents (catalogue + personnalisés).
Les agents personnalisés sont ceux présents dans `metal-agent-providers'
mais absents du catalogue."
  (let* ((ids-catalogue (mapcar #'car metal-deps-agents-catalogue))
         (providers (and (boundp 'metal-agent-providers)
                         metal-agent-providers))
         (perso (cl-remove-if (lambda (p) (memq (car p) ids-catalogue))
                              providers)))
    (append (mapcar #'metal-deps--agent-catalogue->outil
                    metal-deps-agents-catalogue)
            (mapcar #'metal-deps--outil-agent-personnalise perso))))

(defun metal-deps--tous-les-outils ()
  "Retourne la liste complète des outils (statiques + agents dynamiques)."
  (append metal-deps-outils
          (metal-deps--collecter-outils-agents)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Filtrage et vérification des outils
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--outil-applicable-p (outil)
  "Retourne t si OUTIL s'applique au système actuel."
  (let ((macos-seulement (plist-get outil :macos-seulement))
        (windows-seulement (plist-get outil :windows-seulement))
        (linux-seulement (plist-get outil :linux-seulement))
        (condition-fn (plist-get outil :condition)))
    (and (or (not macos-seulement) (eq system-type 'darwin))
         (or (not windows-seulement) (eq system-type 'windows-nt))
         (or (not linux-seulement) (eq system-type 'gnu/linux))
         (or (not condition-fn) (funcall condition-fn)))))

(defun metal-deps--outil-present-p (outil)
  "Retourne t si OUTIL est installé."
  (let ((verifier (plist-get outil :verifier)))
    (when verifier
      (funcall verifier))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Collecte des outils à installer (par catégorie ou tous)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--collecter-a-installer (&optional categorie)
  "Retourne une liste de paires (NOM . INSTALLEUR) pour les outils manquants.
Si CATEGORIE est non-nil, filtre par cette catégorie.
Exclut les outils déjà installés, non applicables, ou sans installeur."
  (let (resultat)
    (dolist (outil (metal-deps--tous-les-outils))
      (when (and (metal-deps--outil-applicable-p outil)
                 (not (metal-deps--outil-present-p outil))
                 (or (null categorie)
                     (eq (plist-get outil :categorie) categorie)))
        (let ((installeur (plist-get outil :installer)))
          ;; `:hors-groupe' exclut un outil des boutons « Installer les
          ;; logiciels » et « Tout installer », sans le retirer de
          ;; l'affichage : réservé aux téléchargements très lourds, qu'on
          ;; ne déclenche que délibérément.
          (when (and installeur (not (eq installeur 'ignore))
                     (not (plist-get outil :hors-groupe)))
            (push (cons (plist-get outil :nom) installeur) resultat)))))
    (nreverse resultat)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Interface graphique (style du tableau de bord)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-afficher-etat (&optional forcer)
  "Affiche l'état des dépendances avec interface graphique.
Avec FORCER non-nil — ce que fait tout appel interactif, ainsi que le
bouton « Rafraîchir » et les sentinelles de fin d'installation — le
cache de détection est vidé au préalable et l'état est relu du système.

Sans FORCER, l'affichage se contente du cache s'il est chaud, ce qui
rend la réouverture instantanée.  S'il est froid ET que l'appel vient
d'un clic, on peint d'abord un écran d'attente et la détection part sur
un timer : la fenêtre s'ouvre tout de suite au lieu de faire patienter
devant un Emacs figé."
  (interactive (list t))
  (when forcer
    ;; Un installateur lancé dans Terminal.app (.pkg, cask à stanza
    ;; `pkg') peut avoir CRÉÉ l'un de ces dossiers après le lancement ;
    ;; `metal-deps--ajouter-au-path' ignore un dossier absent, il faut
    ;; donc le reproposer au moment de relire le système.
    (when (eq system-type 'darwin)
      (dolist (d '("/usr/local/bin" "/opt/homebrew/bin"))
        (metal-deps--ajouter-au-path d)))
    (metal-deps--cache-vider))
  (if (or metal-deps--cache-chaud (not (eq system-type 'windows-nt)))
      (metal-deps--rendre-etat)
    ;; Cache froid sous Windows : afficher, puis détecter.
    (metal-deps--afficher-patience)
    (run-with-timer 0.05 nil
                    (lambda ()
                      (metal-deps-prechauffer)
                      (metal-deps--rendre-etat)))))

;;; ── Mise en forme (style du tableau de bord) ───────────────────────
;;
;; L'Assistant reprend le langage visuel du tableau de bord : police
;; proportionnelle, titres de section en petites capitales grises,
;; pilules pour les actions globales, pastilles pour les états, colonnes
;; alignées par `:align-to'.  Les primitives (couleurs, pilules,
;; liens cliquables) sont celles de metal-dashboard.el ; le thème est
;; celui que l'utilisateur choisit au tableau de bord (`load-theme'
;; global) — l'Assistant n'a pas de sélecteur à lui et se redessine via
;; `metal-apparence-apres-changement-hook'.
;;
;; Les anciens `push-button' de widget.el sont remplacés par du texte
;; cliquable (souris et RET) : leur habillage « [Installer] » ne se
;; laisse pas styler proprement.  TAB / S-TAB parcourent les éléments
;; cliquables, comme le faisait `widget-keymap'.

(defvar metal-dashboard--mono)
(defvar metal-dashboard--types)
(defvar metal-dashboard-interligne)
(declare-function metal-dashboard--sombre-p "metal-dashboard")
(declare-function metal-dashboard--couleur "metal-dashboard")
(declare-function metal-dashboard--aller "metal-dashboard")
(declare-function metal-dashboard--cliquable "metal-dashboard")
(declare-function metal-dashboard--pilule "metal-dashboard")
(declare-function metal-dashboard--lien "metal-dashboard")
(declare-function metal-dashboard--titre-section "metal-dashboard")
(declare-function metal-dashboard--touche "metal-dashboard")

(defconst metal-deps--assistant-tampon "*MetalEmacs Assistant*"
  "Nom du tampon de l'Assistant.")

(defvar-local metal-deps--largeur-rendue nil
  "Largeur de fenêtre (en colonnes) au dernier rendu de l'Assistant.")

(defun metal-deps--ui-charger ()
  "Charger les primitives graphiques du tableau de bord si nécessaire.
metal-deps.el est chargé avant metal-dashboard.el dans init.el ; au
moment d'un rendu, le tableau de bord est normalement déjà là."
  (or (featurep 'metal-dashboard)
      (require 'metal-dashboard nil t)
      (load (expand-file-name "metal-dashboard" user-emacs-directory) t t)))

(defun metal-deps--ui-teinte (cle)
  "Couleur d'état CLE (`vert', `gris', `orange', `rouge') selon le thème."
  (let ((sombre (metal-dashboard--sombre-p)))
    (pcase cle
      ('vert   (if sombre "#6FCFB5" "#1F9E80"))
      ('gris   (if sombre "#5A616C" "#AEB6C1"))
      ('orange (if sombre "#F0955E" "#E0701E"))
      ('rouge  (if sombre "#F07F7F" "#A42525")))))

(defun metal-deps--ui-pastille (texte type)
  "Pastille TEXTE (en capitales) aux couleurs du TYPE du tableau de bord.
TYPE : `el' (vert), `autre' (gris), `pl' (orange)…"
  (let* ((e (assq type metal-dashboard--types))
         (sombre (metal-dashboard--sombre-p))
         (encre (if sombre (nth 4 e) (nth 2 e)))
         (fond  (if sombre (nth 5 e) (nth 3 e))))
    (propertize (upcase texte)
                'face `(:family ,metal-dashboard--mono :height 0.8 :weight bold
                        :foreground ,encre :background ,fond
                        :box (:line-width (6 . 3) :color ,fond)))))

(defun metal-deps--ui-rond (couleur &optional style)
  "Petit disque de COULEUR.  STYLE : nil (plein), `creux' ou `radio'.
Dessiné en SVG pour un rendu identique sur toutes les plateformes ;
repli sur ● ○ ◉ sans support SVG."
  (if (and (display-graphic-p) (image-type-available-p 'svg))
      (let* ((px (max 9 (round (* (frame-char-height) 0.5))))
             (c (/ px 2.0))
             (corps
              (pcase style
                ('creux (format "<circle cx='%s' cy='%s' r='%s' fill='none' stroke='%s' stroke-width='1.5'/>"
                                c c (- c 1) couleur))
                ('radio (format "<circle cx='%s' cy='%s' r='%s' fill='none' stroke='%s' stroke-width='1.5'/><circle cx='%s' cy='%s' r='%s' fill='%s'/>"
                                c c (- c 1) couleur c c (* c 0.45) couleur))
                (_ (format "<circle cx='%s' cy='%s' r='%s' fill='%s'/>"
                           c c (* c 0.8) couleur)))))
        (propertize " " 'display
                    (create-image
                     (format "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>"
                             px px corps)
                     'svg t :ascent 'center)))
    (propertize (pcase style ('creux "○") ('radio "◉") (_ "●"))
                'face `(:foreground ,couleur))))

(defun metal-deps--ui-discret (texte action aide)
  "Action secondaire grise (ex. « Désinstaller ») ; rouge au survol."
  (metal-dashboard--cliquable
   (propertize texte 'face '(:inherit shadow :height 0.92))
   action aide
   `(:foreground ,(metal-deps--ui-teinte 'rouge) :underline t)))

(defun metal-deps--ui-bouton (texte action aide)
  "Bouton plein couleur d'accent (ex. « Installer »)."
  (let* ((sombre (metal-dashboard--sombre-p))
         (fond (metal-dashboard--couleur 'accent))
         (encre (if sombre "#16181C" "#FFFFFF"))
         (survol (if sombre "#A9BFFF" "#2448B0")))
    (metal-dashboard--cliquable
     (propertize texte 'face `(:foreground ,encre :background ,fond
                               :weight semi-bold :height 0.92
                               :box (:line-width (10 . -1) :color ,fond)))
     action aide
     `(:foreground ,encre :background ,survol
       :box (:line-width (10 . -1) :color ,survol)))))

(defun metal-deps--ui-filet (debut fin)
  "Filet horizontal fin de la colonne DEBUT à la colonne FIN."
  (concat (metal-dashboard--aller debut)
          (propertize " "
                      'display `(space :align-to ,fin)
                      'face `(:height 0.4
                              :underline (:color ,(metal-dashboard--couleur 'bordure)
                                          :position t)))
          (propertize "\n" 'face '(:height 0.5))))

;;; ── Navigation au clavier ──────────────────────────────────────────

(defun metal-deps--ui-cible-p (pos)
  "Non nil si POS porte un élément cliquable."
  (eq (get-text-property pos 'pointer) 'hand))

(defun metal-deps--ui-suivant ()
  "Aller à l'élément cliquable suivant (reprend au début)."
  (interactive)
  (let ((pos (point)) (fin (point-max)))
    (while (and (< pos fin) (metal-deps--ui-cible-p pos)) (setq pos (1+ pos)))
    (while (and (< pos fin) (not (metal-deps--ui-cible-p pos))) (setq pos (1+ pos)))
    (when (>= pos fin)
      (setq pos (point-min))
      (while (and (< pos fin) (not (metal-deps--ui-cible-p pos))) (setq pos (1+ pos))))
    (when (< pos fin) (goto-char pos))))

(defun metal-deps--ui-precedent ()
  "Aller à l'élément cliquable précédent."
  (interactive)
  (let ((pos (point)) (debut (point-min)))
    ;; Revenir au début de l'élément courant, puis en sortir.
    (while (and (> pos debut) (metal-deps--ui-cible-p pos)
                (metal-deps--ui-cible-p (1- pos)))
      (setq pos (1- pos)))
    (setq pos (1- pos))
    (while (and (>= pos debut) (not (metal-deps--ui-cible-p pos))) (setq pos (1- pos)))
    (when (>= pos debut)
      (while (and (> pos debut) (metal-deps--ui-cible-p (1- pos))) (setq pos (1- pos)))
      (goto-char pos))))

(defvar metal-deps-assistant-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "TAB") #'metal-deps--ui-suivant)
    (define-key m (kbd "<backtab>") #'metal-deps--ui-precedent)
    (define-key m (kbd "g") (lambda () (interactive) (metal-deps-afficher-etat t)))
    m)
  "Clavier local de l'Assistant.")

;;; ── Rendu ──────────────────────────────────────────────────────────

(defun metal-deps--afficher-patience ()
  "Peint immédiatement un Assistant minimal pendant la détection.
Le tampon est le même que celui du rendu complet : il sera simplement
réécrit sur place, sans changement de fenêtre ni saut visuel."
  (let ((buf (get-buffer-create metal-deps--assistant-tampon)))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (remove-overlays)
        (setq-local buffer-face-mode-face 'variable-pitch
                    line-prefix '(space :width 6))
        (buffer-face-mode 1)
        (insert "\n")
        (insert (propertize "Assistant" 'face '(:height 1.8 :weight semi-bold)))
        (insert "\n")
        (insert (propertize "Détection des logiciels installés…" 'face 'shadow))
        (insert "\n")))
    (display-buffer buf)
    (redisplay t)))

(defun metal-deps--ui-actions (outil present x-action)
  "Insérer, à partir de X-ACTION, les actions de OUTIL selon PRESENT.
Une action secondaire (Réparer, Télécharger) se place juste avant la
colonne d'action, l'action principale dans la colonne."
  (let ((installeur (plist-get outil :installer))
        (desinstalleur (plist-get outil :desinstaller))
        (fn2 (plist-get outil :action-secondaire))
        (telecharger (plist-get outil :telecharger))
        (nom (plist-get outil :nom)))
    (cond
     (present
      (when fn2
        (insert (metal-dashboard--aller (- x-action 10))
                (metal-dashboard--lien
                 (or (plist-get outil :bouton-secondaire) "Réparer")
                 (lambda () (metal-deps--executer-et-rafraichir fn2))
                 (format "%s : réparer ou reconfigurer" nom))))
      (when desinstalleur
        (insert (metal-dashboard--aller x-action)
                (metal-deps--ui-discret
                 "Désinstaller"
                 (lambda () (metal-deps--executer-et-rafraichir desinstalleur))
                 (format "Désinstaller %s" nom)))))
     ((and installeur (not (eq installeur 'ignore)))
      (when (and telecharger (eq system-type 'gnu/linux))
        (insert (metal-dashboard--aller (- x-action 12))
                (metal-dashboard--lien "Télécharger"
                                       (lambda () (funcall telecharger))
                                       (format "Télécharger %s" nom))))
      (insert (metal-dashboard--aller x-action)
              (metal-deps--ui-bouton
               (or (plist-get outil :libelle-installer) "Installer")
               (lambda () (metal-deps--executer-et-rafraichir installeur))
               (format "Installer %s" nom)))))))

(defun metal-deps--ui-ligne-outil (outil x-nom x-desc x-action)
  "Insérer la ligne d'un outil ordinaire (hors agents IA)."
  (let* ((present (metal-deps--outil-present-p outil))
         (desc (let ((d (plist-get outil :description)))
                 (if (functionp d) (ignore-errors (funcall d)) d))))
    (insert (if present
                (metal-deps--ui-rond (metal-deps--ui-teinte 'vert))
              (metal-deps--ui-rond (metal-deps--ui-teinte 'gris) 'creux))
            (metal-dashboard--aller x-nom)
            (propertize (plist-get outil :nom) 'face '(:weight semi-bold)))
    (when (and desc (not (string-empty-p desc)))
      (insert (metal-dashboard--aller x-desc)
              (propertize (truncate-string-to-width
                           desc (max 10 (- x-action x-desc
                                           (if (and present (plist-get outil :action-secondaire))
                                               13 3)))
                           nil nil "…")
                          'face '(:inherit shadow :height 0.92))))
    (metal-deps--ui-actions outil present x-action)
    (insert "\n")))

(defun metal-deps--ui-ligne-agent (outil x-nom x-desc x-action)
  "Insérer le bloc d'un agent IA : état, authentification, accès."
  (let* ((nom (plist-get outil :nom))
         (present (metal-deps--outil-present-p outil))
         (agent-id (plist-get outil :agent-id))
         (spec (cdr (assq agent-id metal-deps-agents-catalogue)))
         (desc (let ((d (plist-get outil :description)))
                 (if (functionp d) (ignore-errors (funcall d)) d)))
         (authentifie (and spec (metal-deps--agent-authentifie-p spec)))
         (verifiable (and spec
                          (fboundp 'metal-deps--agent-auth-verifiable-p)
                          (metal-deps--agent-auth-verifiable-p spec)))
         ;; Un agent perso (hors catalogue) est réputé utilisable ; un
         ;; agent à auth externe (agy) aussi : tous deux peuvent devenir
         ;; l'agent par défaut.
         (utilisable (and present (or (not spec) authentifie (not verifiable))))
         (est-defaut (and utilisable (boundp 'metal-agent-provider)
                          (eq metal-agent-provider agent-id))))
    ;; --- État : même code que les autres lignes (● installé, ○ absent).
    ;; Le choix de l'agent par défaut est un attribut distinct, affiché
    ;; plus loin dans la ligne : le mêler au point d'état rendait un agent
    ;; installé mais non par défaut indiscernable d'un agent absent.
    (insert
     (if present
         (metal-deps--ui-rond (metal-deps--ui-teinte 'vert))
       (metal-deps--ui-rond (metal-deps--ui-teinte 'gris) 'creux))
     (metal-dashboard--aller x-nom)
     (propertize nom 'face '(:weight semi-bold))
     (metal-dashboard--aller x-desc))
    ;; --- Authentification ---
    (let ((id agent-id))
      (insert
       (cond
        (authentifie (metal-deps--ui-pastille "authentifié" 'el))
        ((and present spec (not verifiable))
         (propertize (metal-deps--ui-pastille "auth. externe" 'autre)
                     'help-echo "Authentification gérée par l'application de l'agent"))
        ((and present spec)
         (metal-dashboard--lien "authentifier"
                                (lambda () (metal-deps--authentifier-agent-ia id))
                                "Lancer l'authentification dans un terminal"))
        (spec
         (metal-dashboard--lien "authentifier"
                                (lambda () (metal-deps--afficher-procedure-auth id))
                                "Afficher la procédure d'authentification"))
        (t ""))))
    ;; --- Éditer : colonne fixe, juste après la pastille la plus large
    ;; (« AUTH. EXTERNE » ≈ 17 colonnes).  La description ne s'intercale
    ;; plus ici : en police proportionnelle, sa largeur réelle déborde la
    ;; troncature calculée en colonnes et poussait « éditer » sur la
    ;; colonne « Par défaut » (« éditerPar défaut », pastilles superposées).
    ;; Elle passe sur la deuxième ligne, avec l'accès aux fichiers.
    (when (and spec (fboundp 'metal-deps-formulaire-editer-agent))
      (let ((aid agent-id))
        (insert (metal-dashboard--aller (+ x-desc 19))
                (metal-dashboard--lien
                 "éditer"
                 (lambda () (metal-deps-formulaire-editer-agent aid))
                 "Modifier cet agent dans le formulaire"))))
    ;; --- Agent par défaut : boutons radio ---
    ;; Un seul agent peut être l'agent par défaut : le bouton radio rend
    ;; cette exclusivité lisible d'un coup d'œil (◉ choisi, ○ les autres),
    ;; là où une pastille « PAR DÉFAUT » voisine de liens « Par défaut »
    ;; de même libellé laissait croire à plusieurs agents par défaut.
    (when utilisable
      (let* ((id agent-id)
             (accent (metal-dashboard--couleur 'accent))
             (rond (if est-defaut
                       (metal-deps--ui-rond accent 'radio)
                     (metal-deps--ui-rond (metal-deps--ui-teinte 'gris) 'creux)))
             (libelle (if est-defaut
                          (propertize "Par défaut" 'face `(:foreground ,accent :weight semi-bold))
                        (propertize "Par défaut" 'face 'shadow))))
        (insert (metal-dashboard--aller (- x-action 16))
                (if est-defaut
                    (propertize (concat rond " " libelle)
                                'help-echo (format "%s est l'agent utilisé au démarrage" nom))
                  (metal-dashboard--cliquable
                   (concat rond " " libelle)
                   (lambda () (metal-deps--definir-agent-defaut id))
                   (format "Faire de « %s » l'agent utilisé au démarrage" nom))))))
    (metal-deps--ui-actions outil present x-action)
    (insert "\n")
    ;; --- Deuxième ligne : description, puis accès aux fichiers ---
    (let* ((acces (and present
                       (require 'metal-agent-permissions nil t)
                       (metal-agent-permissions-spec agent-id)))
           (a-desc (and desc (not (string-empty-p desc)))))
      (when (or acces a-desc)
        (insert (metal-dashboard--aller x-desc))
        (when a-desc
          (insert (propertize (truncate-string-to-width
                               desc (max 10 (- x-action x-desc (if acces 40 2)))
                               nil nil "…")
                              'face '(:inherit shadow :height 0.92)
                              'help-echo desc)))
        (when acces
          (let* ((id agent-id)
                 (ouvert (ignore-errors (metal-agent-permissions-active-p agent-id)))
                 (aide (concat "L'agent peut-il lire les fichiers que MetalEmacs "
                               "lui transmet ?  Le changement vaut dès la "
                               "prochaine requête."))
                 (e (assq (if ouvert 'el 'pl) metal-dashboard--types))
                 (encre (if (metal-dashboard--sombre-p) (nth 4 e) (nth 2 e))))
            (when a-desc
              (insert (propertize "  ·  " 'face 'shadow)))
            (insert (propertize "Accès aux fichiers : " 'face '(:inherit shadow :height 0.92)
                                'help-echo aide)
                    (propertize (if ouvert "autorisé" "bloqué")
                                'face `(:foreground ,encre :weight semi-bold :height 0.92)
                                'help-echo aide)
                    (propertize "  ·  " 'face 'shadow)
                    (metal-dashboard--lien
                     (if ouvert "Bloquer" "Autoriser")
                     (lambda ()
                       (metal-deps--executer-et-rafraichir
                        (lambda () (metal-agent-permissions-basculer id))))
                     aide))))
        (insert "\n")))))

(defun metal-deps--rendre-etat (&optional sans-afficher)
  "Construit et affiche le tampon de l'Assistant.
Corps historique de `metal-deps-afficher-etat', désormais appelé sous
`metal-deps--avec-cache' : les détections répétées d'un même binaire ne
sont payées qu'une fois par rendu, et pas du tout si le cache est déjà
chaud.  Avec SANS-AFFICHER, le tampon est redessiné sur place sans être
affiché ni sélectionné (changement de thème)."
  (metal-deps--ui-charger)
  (metal-deps--avec-cache
  ;; Précharger les icônes SVG (silencieux ; hors-ligne, chaque emoji
  ;; retombe simplement sur son caractère Unicode).
  (when (fboundp 'metal-icones-precharger)
    (metal-icones-precharger metal-deps--icones (metal-deps--icone-taille-px)))
  ;; Rafraîchir le PATH de session : un binaire installé manuellement
  ;; depuis le dernier rendu (ex. le CLI agy déposé dans
  ;; %LOCALAPPDATA%/agy/bin ou ~/.local/bin) doit être détecté au clic
  ;; « Rafraîchir » sans redémarrer Emacs.
  (metal-deps--rafraichir-path-agent nil)
  ;; Synchroniser les entrées du catalogue avec metal-agent-providers
  ;; (pour propager les changements de :nom/:buffer-name aux entrées
  ;; déjà persistées dans Custom).
  (metal-deps--sync-providers-avec-catalogue)
  ;; Enregistrer en mémoire les agents du catalogue dont la CLI est
  ;; présente (ex. installés manuellement).  Fait UNE FOIS ici, avant le
  ;; rendu, pour que `metal-agent-providers' soit stable pendant toute la
  ;; boucle d'affichage (sinon les radios se désynchronisent).
  (metal-deps--synchroniser-agents-installes)
  (let* ((buf (get-buffer-create metal-deps--assistant-tampon))
         ;; Mémoriser la position d'affichage si le buffer est déjà ouvert,
         ;; pour la restaurer après le rerendu.  Sans ça, un clic sur un
         ;; radio (changer agent défaut) ferait remonter l'affichage en haut.
         (win-existante (get-buffer-window buf))
         (point-precedent (and win-existante
                               (with-current-buffer buf (point))))
         (start-precedent (and win-existante
                               (window-start win-existante))))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (remove-overlays)
        (fundamental-mode)
        ;; Famille monospace lue AVANT le remappage proportionnel.
        (setq metal-dashboard--mono (face-attribute 'default :family nil t))
        (setq-local line-spacing metal-dashboard-interligne
                    truncate-lines t
                    buffer-face-mode-face 'variable-pitch)
        (buffer-face-mode 1)
        (when (fboundp 'global-hl-line-unhighlight)
          (global-hl-line-unhighlight))
        (setq-local global-hl-line-mode nil)
        (let* ((fenetre (or win-existante (selected-window)))
               (marge 6)
               (_mem (setq-local metal-deps--largeur-rendue (window-width fenetre)))
               (largeur (max 72 (- (window-width fenetre) (* 2 marge) 2)))
               (x-nom (+ marge 3))
               (x-desc (+ x-nom (max 18 metal-deps--largeur-colonne-nom)))
               (x-action (- (+ marge largeur) 14))
               (sections '((prerequis   . "Prérequis système")
                           (gestionnaire . "Gestionnaires de paquets")
                           (logiciels   . "Logiciels")
                           (pdf         . "Support PDF")
                           (agents-ia   . "Agents IA")))
               (tous (cl-remove-if-not #'metal-deps--outil-applicable-p
                                       (metal-deps--tous-les-outils)))
               (composants (cl-remove-if (lambda (o)
                                           (eq (plist-get o :categorie) 'agents-ia))
                                         tous))
               (n-presents (cl-count-if #'metal-deps--outil-present-p composants)))
          (setq-local line-prefix `(space :width ,marge))
          (setq-local wrap-prefix `(space :width ,marge))
          ;; --- En-tête ---
          (insert "\n"
                  (propertize (metal-deps--nom-systeme) 'face 'shadow)
                  (metal-dashboard--aller (- (+ marge largeur) 15))
                  (propertize "MetalEmacs 1.1" 'face 'shadow)
                  "\n"
                  (propertize "Assistant" 'face '(:height 1.8 :weight semi-bold))
                  "\n"
                  (propertize (format "Dépendances et agents IA  ·  %d composant%s sur %d installé%s"
                                      n-presents (if (> n-presents 1) "s" "")
                                      (length composants)
                                      (if (> n-presents 1) "s" ""))
                              'face 'shadow)
                  "\n")
          (when metal-deps--installation-en-cours
            (let ((n (length metal-deps--file-attente)))
              (insert (propertize (format "Installation en cours — %d restant%s"
                                          n (if (> n 1) "s" ""))
                                  'face `(:foreground ,(metal-deps--ui-teinte 'orange)
                                          :weight semi-bold))
                      "\n")))
          (insert "\n")
          ;; --- Actions globales (pilules) ---
          (insert
           (mapconcat
            #'identity
            (delq nil
                  (list
                   (metal-dashboard--pilule
                    "#2C55C9" "Installer les logiciels"
                    "Installer tous les logiciels manquants"
                    #'metal-deps-installer-logiciels)
                   (metal-dashboard--pilule
                    "#1F9E80" "Tout installer"
                    "Installer tous les composants manquants"
                    #'metal-deps-installer-tout)
                   (metal-dashboard--pilule
                    "#7B4FDB" "Rafraîchir"
                    "Relire l'état du système (touche g)"
                    ;; FORCER : le bouton existe pour relire le système,
                    ;; pas pour redessiner le cache.
                    (lambda () (metal-deps-afficher-etat t)))
                   (when metal-deps--installation-en-cours
                     (metal-dashboard--pilule
                      "#D9534F" "Annuler"
                      "Annuler les installations en attente"
                      (lambda ()
                        (metal-deps--annuler-file-attente)
                        (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))
            "   ")
           "\n\n\n")
          ;; --- Sections ---
          (dolist (section sections)
            (let* ((cat-id (car section))
                   (outils (cl-remove-if-not
                            (lambda (o) (eq (plist-get o :categorie) cat-id))
                            tous))
                   (n (cl-count-if #'metal-deps--outil-present-p outils)))
              (when outils
                (insert (metal-dashboard--titre-section (cdr section))
                        (metal-dashboard--aller x-action)
                        (propertize (if (eq cat-id 'agents-ia)
                                        (format "%d installé%s" n (if (> n 1) "s" ""))
                                      (format "%d / %d" n (length outils)))
                                    'face '(:inherit shadow :height 0.85))
                        "\n")
                (if (not (eq cat-id 'agents-ia))
                    (dolist (o outils)
                      (metal-deps--ui-ligne-outil o x-nom x-desc x-action))
                  (let ((premier t))
                    (dolist (o outils)
                      (unless premier
                        (insert (metal-deps--ui-filet marge (+ marge largeur))))
                      (setq premier nil)
                      (metal-deps--ui-ligne-agent o x-nom x-desc x-action)))
                  ;; Ajouter un agent perso + légende du radio.
                  (insert "\n"
                          (metal-dashboard--lien
                           "+ Ajouter un autre agent…"
                           (lambda ()
                             ;; Ouvrir directement le formulaire (onglet
                             ;; tab-line) si disponible ; sinon, repli sur
                             ;; l'ancien flux.
                             (if (fboundp 'metal-deps-formulaire-nouvel-agent)
                                 (metal-deps-formulaire-nouvel-agent)
                               (call-interactively
                                #'metal-deps--ajouter-agent-personnalise)))
                           "Déclarer un agent qui n'est pas au catalogue")
                          "\n"))
                (insert "\n"))))
          ;; --- Pied : légende et touches ---
          (insert (metal-deps--ui-filet marge (+ marge largeur))
                  (propertize "Légende  " 'face 'shadow)
                  (metal-deps--ui-rond (metal-deps--ui-teinte 'vert))
                  (propertize " installé     " 'face 'shadow)
                  (metal-deps--ui-rond (metal-deps--ui-teinte 'gris) 'creux)
                  (propertize " absent     " 'face 'shadow)
                  (metal-deps--ui-rond (metal-dashboard--couleur 'accent) 'radio)
                  (propertize " agent par défaut (cliquer un autre ○ pour en changer)"
                              'face 'shadow)
                  "\n"
                  (metal-dashboard--touche "TAB")
                  (propertize " élément suivant   " 'face 'shadow)
                  (metal-dashboard--touche "g")
                  (propertize " rafraîchir" 'face 'shadow)
                  "\n")))
      (use-local-map metal-deps-assistant-map)
      ;; Restaurer la position d'affichage : si on était dans un buffer
      ;; déjà ouvert, garder le point et le window-start ; sinon aller
      ;; au début (premier affichage).
      (if point-precedent
          (goto-char (min point-precedent (point-max)))
        (goto-char (point-min)))
      (read-only-mode 1)
      ;; Tab-line NORMALE : l'Assistant apparaît comme onglet de la
      ;; fenêtre, aux côtés des autres buffers (*scratch*,
      ;; *Tableau-de-bord*, Nouvel agent…).  Pas de regroupement custom.
      (setq-local tab-line-exclude nil)
      (tab-line-mode 1))
    ;; Affichage du buffer.  Si l'Assistant a déjà une fenêtre (cas d'un
    ;; rafraîchissement après installation), on la réutilise au lieu de
    ;; faire un `switch-to-buffer' aveugle : sinon, quand le rafraîchissement
    ;; est déclenché depuis la fenêtre de sortie d'`async-shell-command'
    ;; (ex. *Homebrew Install*), l'Assistant s'empilerait par-dessus,
    ;; laissant deux vues *MetalEmacs Assistant* côte à côte.
    (unless sans-afficher
      (let ((win (get-buffer-window buf)))
        (if win
            (select-window win)
          (switch-to-buffer buf))))
    ;; Le switch-to-buffer peut réinitialiser le window-start ; on
    ;; le restaure explicitement après pour préserver le défilement.
    (when (and start-precedent (get-buffer-window buf))
      (set-window-start (get-buffer-window buf)
                        (min start-precedent (point-max))))
    ;; Le rendu vient de faire toutes les détections : le cache est chaud.
    ;; Marqué ICI plutôt que dans `metal-deps-prechauffer' parce que le
    ;; rendu appelle `metal-deps--rafraichir-path-agent', qui invalide le
    ;; cache s'il découvre un répertoire à ajouter au PATH.
    (setq metal-deps--cache-chaud t))))

;; Redimensionnement : l'Assistant suit la largeur de sa fenêtre, comme
;; le tableau de bord, sans qu'il faille presser « g ».  Le redessin
;; n'utilise que le cache de détection : s'il est froid (détection
;; coûteuse, surtout sous Windows), on s'abstient plutôt que de figer
;; Emacs pendant un glissement de bordure.
(defvar metal-deps--minuterie-taille nil
  "Minuterie du redessin différé de l'Assistant après redimensionnement.")

(defun metal-deps--redessiner-apres-taille ()
  "Redessiner l'Assistant visible si la largeur de sa fenêtre a changé."
  (setq metal-deps--minuterie-taille nil)
  (let* ((buf (get-buffer metal-deps--assistant-tampon))
         (win (and buf (get-buffer-window buf t))))
    (when (and win metal-deps--cache-chaud
               (not (eql (window-width win)
                         (buffer-local-value 'metal-deps--largeur-rendue buf))))
      ;; `metal-deps--rendre-etat' mesure la fenêtre sélectionnée quand
      ;; il ne trouve pas celle du tampon ; on se place donc dans la
      ;; fenêtre de l'Assistant, sans changer la sélection visible.
      (with-selected-window win
        (ignore-errors (metal-deps--rendre-etat t))))))

(add-hook 'window-size-change-functions
          (lambda (_frame)
            (when (get-buffer metal-deps--assistant-tampon)
              (when metal-deps--minuterie-taille
                (cancel-timer metal-deps--minuterie-taille))
              (setq metal-deps--minuterie-taille
                    (run-with-idle-timer 0.3 nil
                                         #'metal-deps--redessiner-apres-taille)))))

;; Le thème se choisit au tableau de bord et vaut pour tout Emacs :
;; redessiner l'Assistant ouvert pour que pastilles et boutons suivent.
(add-hook 'metal-apparence-apres-changement-hook
          (lambda ()
            (when (get-buffer metal-deps--assistant-tampon)
              (ignore-errors (metal-deps--rendre-etat t)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Commandes d'installation groupées (séquentielles)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps-installer-logiciels ()
  "Installe tous les logiciels manquants de la catégorie `logiciels'.
Les installations sont exécutées séquentiellement pour éviter les
conflits entre gestionnaires de paquets (Homebrew, Scoop, apt)."
  (interactive)
  (let ((a-installer (metal-deps--collecter-a-installer 'logiciels)))
    (if (null a-installer)
        (message "✓ Tous les logiciels sont déjà installés")
      (message "Installation séquentielle de %d logiciel%s : %s"
               (length a-installer)
               (if (> (length a-installer) 1) "s" "")
               (mapconcat #'car a-installer ", "))
      (metal-deps--lancer-file-attente
       a-installer
       (lambda ()
         (message "✓ Installation des logiciels terminée. Cliquez Rafraîchir pour vérifier.")
         (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))

(defun metal-deps-installer-tout ()
  "Installe tous les composants manquants (prérequis, gestionnaires, logiciels, PDF).
Les installations sont exécutées séquentiellement pour éviter les
conflits entre gestionnaires de paquets."
  (interactive)
  (let ((a-installer (metal-deps--collecter-a-installer)))
    (if (null a-installer)
        (message "✓ Tous les composants sont déjà installés")
      (message "Installation séquentielle de %d composant%s : %s"
               (length a-installer)
               (if (> (length a-installer) 1) "s" "")
               (mapconcat #'car a-installer ", "))
      (metal-deps--lancer-file-attente
       a-installer
       (lambda ()
         (message "✓ Installation complète terminée. Cliquez Rafraîchir pour vérifier.")
         (run-with-timer 1 nil #'metal-deps-afficher-etat t))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Vérification au démarrage
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--verifier-au-demarrage ()
  "Vérifie les dépendances au démarrage et affiche un avertissement si nécessaire."
  (let ((manquants (cl-remove-if
                    (lambda (o)
                      (or (not (metal-deps--outil-applicable-p o))
                          (not (eq (plist-get o :categorie) 'logiciels))
                          (metal-deps--outil-present-p o)))
                    metal-deps-outils)))
    (when manquants
      (run-with-idle-timer
       2 nil
       (lambda ()
         (message "⚠ Logiciels disponibles : %s — M-x metal-deps-afficher-etat"
                  (mapconcat (lambda (o) (plist-get o :nom)) manquants ", ")))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Configuration des chemins
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-deps--configurer-chemins ()
  "Configure les chemins pour les outils installés."
  ;; Git sur Windows (plusieurs sources possibles)
  (when (eq system-type 'windows-nt)
    (let ((git-bin (metal-deps--find-git-bin)))
      (when git-bin
        (add-to-list 'exec-path git-bin)
        (setenv "PATH" (concat git-bin ";" (getenv "PATH")))
        ;; `diff.exe' (requis par Ediff, donc par la revue Metal Agent)
        ;; ne vit PAS dans Git/cmd ni Git/bin, mais dans le `usr/bin'
        ;; frère (ex. C:/Program Files/Git/usr/bin).  Sans lui,
        ;; `(executable-find "diff")' renvoie nil et Ediff plante avec
        ;; « No such file or directory, diff ».  On dérive ce dossier
        ;; depuis git-bin et on l'ajoute s'il contient bien diff.exe.
        (let* ((git-racine (directory-file-name
                            (file-name-directory
                             (directory-file-name git-bin))))
               (usr-bin (expand-file-name "usr/bin" git-racine)))
          (when (file-exists-p (expand-file-name "diff.exe" usr-bin))
            (add-to-list 'exec-path usr-bin)
            (setenv "PATH" (concat usr-bin ";" (getenv "PATH")))
            (metal-deps--journaliser
             "diff.exe trouvé et ajouté au PATH : %s" usr-bin))))))
  
  ;; Homebrew sur macOS : Apple Silicon (/opt/homebrew) ou Intel (/usr/local)
  (when (eq system-type 'darwin)
    (dolist (brew-bin '("/opt/homebrew/bin" "/usr/local/bin"))
      (when (file-exists-p (expand-file-name "brew" brew-bin))
        (add-to-list 'exec-path brew-bin)
        (setenv "PATH" (concat brew-bin ":" (getenv "PATH"))))))

  ;; Dossiers d'installation utilisateur (macOS et Linux).  Emacs lancé en
  ;; mode graphique n'hérite pas du PATH du shell de connexion : sans cet
  ;; ajout, `executable-find' ne voit pas ~/.local/bin — donc pas `agy' —
  ;; tant qu'un rendu de l'Assistant n'a pas appelé
  ;; `metal-deps--rafraichir-path-agent'.  Fait ici, au chargement, pour
  ;; que metal-agent trouve la CLI dès le premier appel de la session.
  (when (memq system-type '(darwin gnu/linux))
    (dolist (d '("~/.local/bin" "~/.npm-global/bin"))
      (metal-deps--ajouter-au-path (expand-file-name d))))

  ;; SWI-Prolog sur macOS via le bundle officiel (.dmg) : l'exécutable
  ;; `swipl' vit dans /Applications/SWI-Prolog.app/Contents/MacOS, hors
  ;; PATH.  C'est le cas d'installation sur les Mac < 14 (cf.
  ;; `metal-deps--installer-swipl-dmg').  On l'ajoute pour que metal-prolog
  ;; et les sous-processus trouvent `swipl' sans configuration manuelle.
  (when (eq system-type 'darwin)
    (let ((swipl-bin "/Applications/SWI-Prolog.app/Contents/MacOS"))
      (when (file-executable-p (expand-file-name "swipl" swipl-bin))
        (add-to-list 'exec-path swipl-bin)
        (setenv "PATH" (concat swipl-bin ":" (getenv "PATH"))))))
  
  ;; Scoop sur Windows
  (when (and (eq system-type 'windows-nt)
             (metal-deps--scoop-present-p))
    (let ((scoop-shims (expand-file-name "shims" (metal-deps--scoop-path))))
      (when (file-exists-p scoop-shims)
        (add-to-list 'exec-path scoop-shims)
        (setenv "PATH" (concat scoop-shims ";" (getenv "PATH"))))))
  
  ;; MiKTeX sur Windows (via Scoop)
  (metal-deps--configurer-chemin-miktex)
  
  ;; Miniconda - dossier utilisateur
  (let ((conda-paths (list
                      (expand-file-name "miniconda3" (getenv "USERPROFILE"))
                      (expand-file-name "scoop/apps/miniconda3/current" (metal-deps--home))
                      (expand-file-name "scoop/apps/miniconda3/current" (getenv "USERPROFILE"))
                      (expand-file-name "miniconda3" (metal-deps--home))
                      (expand-file-name "anaconda3" (metal-deps--home)))))
    (dolist (p conda-paths)
      (when (and p (file-exists-p p))
        (add-to-list 'exec-path p)
        (add-to-list 'exec-path (expand-file-name "Scripts" p))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Initialisation
;;; ═══════════════════════════════════════════════════════════════════

(metal-deps--configurer-chemins)
(add-hook 'emacs-startup-hook #'metal-deps--verifier-au-demarrage)

;; Raccourcis clavier pour pdf-view
(with-eval-after-load 'pdf-tools
  (define-key pdf-view-mode-map (kbd "<right>") 'pdf-view-next-page)
  (define-key pdf-view-mode-map (kbd "<left>") 'pdf-view-previous-page))

;; Linux/Chromebook : corriger automatiquement les permissions d'autobuild
;; avant chaque compilation de pdf-tools (straight.el recrée le fichier
;; sans le bit exécutable, ce qui cause « Permission denied » code 126).
(when (eq system-type 'gnu/linux)
  (advice-add 'pdf-tools-install :before
              (lambda (&rest _)
                (let ((autobuild (expand-file-name
                                  "straight/build/pdf-tools/build/server/autobuild"
                                  user-emacs-directory)))
                  (when (file-exists-p autobuild)
                    (set-file-modes autobuild #o755))))))

;; macOS : écarter MacPorts pendant la compilation de epdfinfo.
;; Posé sur `pdf-tools-install' plutôt que dans
;; `metal-deps-installer-pdf-tools' pour couvrir aussi l'appel direct,
;; que les étudiants tapent naturellement puisque c'est le nom
;; documenté en amont.
(when (eq system-type 'darwin)
  (advice-add 'pdf-tools-install :around
              (lambda (fn &rest args)
                (metal-deps-sans-macports (apply fn args)))
              '((name . metal-deps--pdf-sans-macports))))

(provide 'metal-deps)

;;; metal-deps.el ends here
