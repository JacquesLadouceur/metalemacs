;; -*- coding: utf-8; lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.1

;; (setq debug-on-event 'sigusr2)

(setq custom-file (expand-file-name "metal-custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file))

;; Désactiver complètement vc-mode (cause de lenteur avec M-H)
(setq vc-handled-backends nil)

(setq warning-suppress-log-types '((initialization)))

;; Note: La configuration précoce (HOME, Git Portable, PATH) est dans early-init.el

;; Désactiver les écrans de démarrage par défaut
(setq-default inhibit-startup-screen t
              inhibit-startup-message t
              inhibit-startup-echo-area-message user-login-name)

;; Désactiver complètement le chiffrement GPG pour plstore
(setq plstore-encrypt-to nil)
(setq plstore-select-keys nil)

(advice-add 'epg-encrypt-string :override
            (lambda (context plain recipients &optional sign always-trust)
              plain))
(advice-add 'epg-decrypt-string :override
            (lambda (context cipher)
              cipher))

(advice-remove 'command-error-default-function
               'help-command-error-confusable-suggestions)

(when (eq system-type 'windows-nt)
  (let ((emacs-bin (expand-file-name "bin" (getenv "EMACS_DIR"))))
    ;; ou directement :
    ;; (let ((emacs-bin "C:/Program Files/Emacs/emacs-29.1/bin"))
    (setenv "PATH" (concat emacs-bin ";" (getenv "PATH")))
    (add-to-list 'exec-path emacs-bin)))

(setq epg-gpg-program "")
;; (setq org-gcal-token-file "~/.emacs.d/org-gcal-token.el")

(setq line-number-display-limit-width 2000000)

;; Forcer UTF-8 partout
(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8)
(set-default-coding-systems 'utf-8)
(set-terminal-coding-system 'utf-8)
(set-keyboard-coding-system 'utf-8)
(setq default-buffer-file-coding-system 'utf-8)


;; Presse-papiers : sous Windows, il est en UTF-16 (CF_UNICODETEXT) ;
;; le forcer en UTF-8 corrompt tout caractère non ASCII copié ou collé
;; (accents, emoji).  Ailleurs, UTF-8.  Réglé ici une seule fois.
(set-selection-coding-system
 (if (eq system-type 'windows-nt) 'utf-16le-dos 'utf-8))

(setq debug-on-quit nil)



(defun jl/insert-for-yank-safe (orig-fn string &rest args)
  "Remplacer la region active par STRING de facon plus sure.
Si une region est active, la supprimer puis inserer STRING dans un bloc
avec redisplay limite. Sinon, laisser le comportement normal."
  (if (and (use-region-p)
           (stringp string))
      (let ((beg (region-beginning))
            (end (region-end))
            (inhibit-redisplay t)
            (inhibit-message t))
        (undo-boundary)
        (delete-region beg end)
        (goto-char beg)
        (apply orig-fn string args)
        (undo-boundary)
        (redisplay))
    ;; Pas de region active (ou arg bizarre) -> comportement normal
    (apply orig-fn string args)))

(with-eval-after-load 'simple
  (advice-add 'insert-for-yank :around #'jl/insert-for-yank-safe))

  
(setq frame-title-format "👤 – MetalEmacs 1.1")

(setq write-region-inhibit-fsync t)

;; Compilation native : les trampolines sont désactivés dans early-init.el
;; (`native-comp-enable-subr-trampolines').

;; Désactive les warnings de compilation native dans le minibuffer
(setq native-comp-async-report-warnings-errors nil)
;; Pas de compilation native à la volée (modules chargés en source).
;; `native-comp-deferred-compilation' est l'ancien nom, obsolète depuis Emacs 29.
(setq native-comp-jit-compilation nil)


(defvar metal-encoding-candidates
  '("windows-1252" "latin-1" "utf-8" "iso-8859-1" "mac-roman")
  "List of coding systems offered for manual decode.")

(defun metal-read-coding-from-list ()
  "Prompt user to pick a coding from `metal-encoding-candidates` (no default)."
  (let ((choice (completing-read
                 "Coding: " metal-encoding-candidates nil t "")))
    (if (and choice (not (string-empty-p choice)))
        (intern choice)
      (user-error "No coding selected"))))

(defun metal-decode-encode-buffer (coding)
  "Décode le buffer entier comme si ses octets étaient encodés avec CODING.
Ignore les buffers spéciaux comme Treemacs, Dashboard, etc."
  (interactive (list (metal-read-coding-from-list)))
  (cond
   ((eq major-mode 'treemacs-mode)
    (user-error "Impossible de décoder le buffer Treemacs"))
   ((eq major-mode 'dashboard-mode)
    (user-error "Impossible de décoder le buffer Dashboard"))
   ((and (not (buffer-file-name))
         (not (y-or-n-p "Ce buffer n'a pas de fichier. Décoder quand même ? ")))
    (message "Décodage annulé"))
   (t
    (let ((inhibit-read-only t))
      (save-excursion
        (decode-coding-region (point-min) (point-max) coding)))
    (message "Buffer décodé avec %s" coding))))

(defun metal-decode-encode-selection (beg end coding)
  "Decode region BEG..END as if its bytes were encoded with CODING."
  (interactive (list (region-beginning) (region-end) (metal-read-coding-from-list)))
  (let ((inhibit-read-only t))
    (save-excursion
      (decode-coding-region beg end coding))))

;; Convenience wrappers
(defun my/decode-raw-bytes-in-buffer (coding)
  "Decode current buffer with CODING."
  (interactive (list (metal-read-coding-from-list)))
  (metal-decode-encode-buffer coding))

(defun my/decode-raw-bytes-latin1 ()
  (interactive)
  (my/decode-raw-bytes-in-buffer 'latin-1))

(defun my/decode-raw-bytes-cp1252 ()
  (interactive)
  (my/decode-raw-bytes-in-buffer 'windows-1252))


;; Activer cua-mode
(cua-mode 1)

;; C-a = tout sélectionner sous Windows (Cmd-A le fait déjà sous macOS).
;; Carte d'émulation : prioritaire sur les cartes locales (Org, etc.).
(when (eq system-type 'windows-nt)
  (defvar metal-cua-extra-map
    (let ((m (make-sparse-keymap)))
      (define-key m (kbd "C-a") #'mark-whole-buffer)
      m)
    "Raccourcis Windows absents de cua-mode.")
  (add-to-list 'emulation-mode-map-alists
               `((t . ,metal-cua-extra-map))))

;; Shift + flèches pour sélectionner visuellement
(setq shift-select-mode t)

;; Intégration propre avec le presse-papiers système
(setq select-enable-clipboard t)
(setq save-interprogram-paste-before-kill t)

;; Définir des raccourcis globaux plus intuitifs,
;; uniquement en dehors des modes majeurs connus

(defun my-intuitive-copy-cut-paste ()
  (unless (derived-mode-p 'special-mode 'magit-mode 'org-mode 'dired-mode)
    (let ((map (make-sparse-keymap)))
      (set-keymap-parent map (current-local-map))
      ;; On ne prend C-c que la ou il n'est pas deja un prefixe
      ;; (Python, Prolog, markdown, snippet... s'en servent).
      (unless (keymapp (key-binding (kbd "C-c")))
        (define-key map (kbd "C-c") #'kill-ring-save))
      ;;  (define-key map (kbd "C-x") #'kill-region)
      (define-key map (kbd "C-v") #'yank)
      (define-key map (kbd "C-z") #'undo)
      (use-local-map map))))

;; Activer ces raccourcis dans les buffers standards
(add-hook 'text-mode-hook #'my-intuitive-copy-cut-paste)
(add-hook 'prog-mode-hook #'my-intuitive-copy-cut-paste)

;; Optionnel : les mêmes avec Cmd sur macOS
(when (eq system-type 'darwin)
  (global-set-key (kbd "s-c") #'kill-ring-save)
  (global-set-key (kbd "s-x") #'kill-region)
  (global-set-key (kbd "s-v") #'yank)
  (global-set-key (kbd "s-z") #'undo))

(defun lisp-db-activate ()
  "Active debug-on-error et le rend persistant avec custom-set-variables."
  (interactive)
  (setq debug-on-error t)
  (customize-save-variable 'debug-on-error t))

(defun lisp-db-deactivate ()
  "Désactive debug-on-error et le rend persistant avec custom-set-variables."
  (interactive)
  (setq debug-on-error nil)
  (customize-save-variable 'debug-on-error nil))


(when (eq system-type 'darwin)  ;; Si macOS
  (let ((autoreconf-path (executable-find "autoreconf")))
    (when autoreconf-path
      (setenv "PATH" (concat (file-name-directory autoreconf-path) ":" (getenv "PATH")))
      ;; exec-path contient des DOSSIERS, pas le chemin de l'exécutable
      (add-to-list 'exec-path (file-name-directory autoreconf-path)))))

;; Ajuster la taille initiale de Emacs
(defun tailleInitiale ()
  (let* ((base-factor 0.70)
         ;; Hauteur réduite sur Windows (barre des tâches)
         (height-factor (if (eq system-type 'windows-nt) 0.60 0.70))
         ;; Utiliser la taille du moniteur principal
         (screen-width (display-pixel-width))
         (screen-height (display-pixel-height))
         (a-width (* screen-width base-factor))
         (a-height (* screen-height height-factor))
         ;; Centrer horizontalement et verticalement
         (a-left (truncate (/ (- screen-width a-width) 2)))
         (a-top (truncate (/ (- screen-height a-height) 2))))
    ;; Appliquer la taille d'abord
    (set-frame-size (selected-frame) (truncate a-width) (truncate a-height) t)
    ;; Puis la position
    (set-frame-position (selected-frame) a-left a-top)
    ;; Réajuster Treemacs à sa largeur normale
    (when (and (fboundp 'treemacs-get-local-window)
               (treemacs-get-local-window))
      (with-selected-window (treemacs-get-local-window)
        (treemacs--set-width treemacs-width)))))

(setq frame-resize-pixelwise t)

(add-hook 'emacs-startup-hook
          (lambda ()
            ;; Ne redimensionner que si des preferences existent (pas au premier demarrage)
            (when (file-exists-p (expand-file-name "metal-prefs.el" user-emacs-directory))
              (tailleInitiale))
            (setq frame-title-format "MetalEmacs 1.1")))


;; Apparence et interface
(column-number-mode 1)
(context-menu-mode 1)
;; Thème : chargé par `metal-apparence-appliquer', après la lecture des
;; préférences (voir plus bas, après `metal-prefs-load-all').
(header-line-indent-mode 1)
(setq debug-on-error nil)

;; macOS : touche Option droite pour accents
(when (eq system-type 'darwin)
  (setq ns-right-alternate-modifier 'none))


(setq initial-scratch-message nil)
(setq-default major-mode 'fundamental-mode)



 

(global-set-key (kbd "<f1>") #'metal-dashboard-open)


(global-set-key (kbd "<f2>") 'toggle-treemacs-and-fullscreen)


(setq warning-minimum-level :error)

(setq gc-cons-threshold 50000000)  ;; 50 MB - compromis performance/stabilité
;; `max-specpdl-size' est sans effet depuis Emacs 29 : retiré.
(setq
 inhibit-startup-screen t
 sentence-end-double-space nil
 ring-bell-function 'ignore
 save-interprogram-paste-before-kill t
 mark-even-if-inactive nil
 kill-whole-line t
 use-short-answers t
 load-prefer-newer t
 confirm-kill-processes nil
 truncate-string-ellipsis "…"
 help-window-select t
 delete-by-moving-to-trash t
 scroll-preserve-screen-position t
 completions-detailed t
 next-error-message-highlight t
 read-minibuffer-restore-windows t
 save-some-buffers-default-predicate 'save-some-buffers-root
 kill-do-not-save-duplicates t
 )

;; Après une réponse à une question oui/non, Emacs laisse « Question ? (y or n) y »
;; dans la zone d'écho jusqu'au message suivant : on croirait qu'il faut
;; répondre encore.  On efface la zone d'écho dès la réponse donnée (les
;; messages émis ensuite par l'appelant s'affichent normalement).
(defun metal--effacer-echo-apres-reponse (orig &rest args)
  "Appelle ORIG avec ARGS, puis efface la question restée dans la zone d'écho."
  (prog1 (apply orig args)
    (message nil)))

(advice-add 'y-or-n-p :around #'metal--effacer-echo-apres-reponse)
(advice-add 'yes-or-no-p :around #'metal--effacer-echo-apres-reponse)

(setq inhibit-startup-message t
      inhibit-startup-buffer-menu t)


(setq-default indent-tabs-mode t)
(set-charset-priority 'unicode)
;; (prefer-coding-system 'utf-8-unix)
(delete-selection-mode t)
(column-number-mode)
(savehist-mode)
(global-hl-line-mode 1)
(add-hook 'prog-mode-hook #'hl-line-mode)
(add-hook 'text-mode-hook #'hl-line-mode)

;; Sauvegardes Emacs propres et centralisees

;; Backups actifs
(setq make-backup-files t)

;; Gestion des versions
(setq version-control t)
(setq kept-old-versions 2)
(setq kept-new-versions 10)
(setq delete-old-versions t)

;; Copier plutot que renommer
(setq backup-by-copying t)

;; Pas de fichiers .# visibles
(setq create-lockfiles nil)

;; Auto-save actif (recuperation apres plantage)
(setq auto-save-default t)

;; Dossier unique pour les backups
(setq backup-directory-alist
      `(("." . ,(expand-file-name "backups/" user-emacs-directory))))

;; Dossier unique pour les auto-saves
(setq auto-save-file-name-transforms
      `((".*"
         ,(expand-file-name "auto-saves/" user-emacs-directory)
         t)))

;; Ne pas sauvegarder les fichiers systeme/cache inutiles
;; On garde le prédicat par défaut (qui exclut les fichiers temporaires)
;; et on y ajoute nos exclusions.
(setq backup-enable-predicate
      (lambda (filename)
        (and
         (normal-backup-enable-predicate filename)
         (not
          (or
          (string-match-p "/\\.cache/" filename)
          (string-match-p "treemacs-persist" filename)
          (string-match-p "recentf" filename)
          (string-match-p "savehist" filename)
          (string-match-p "places" filename)
          (string-match-p "bookmarks" filename)
          (string-match-p "/straight/" filename)
          (string-match-p "/eln-cache/" filename)
          (string-match-p "/url/" filename)
          (string-match-p "/var/" filename))))))


;; Creer automatiquement les dossiers si necessaire
(make-directory
 (expand-file-name "backups/" user-emacs-directory)
 t)

(make-directory
 (expand-file-name "auto-saves/" user-emacs-directory)
 t)

(setq-default buffer-file-coding-system 'utf-8)

;; Configuration de base - DÉBUT
;;
;; Bootstrap straight.el : détecte le premier démarrage et affiche un
;; message à l'utilisateur (utile pour les étudiants qui clonent le
;; dépôt depuis GitHub la première fois).

(defvar bootstrap-version)

(let* ((straight-dir (expand-file-name "straight" user-emacs-directory))
       (premier-demarrage (not (file-directory-p straight-dir)))
       (bootstrap-file
        (expand-file-name "straight/repos/straight.el/bootstrap.el"
                          user-emacs-directory))
       (bootstrap-version 7))

  ;; Message de bienvenue au premier démarrage
  (when premier-demarrage
    (let ((buf (get-buffer-create "*MetalEmacs - Premier démarrage*")))
      (with-current-buffer buf
        (erase-buffer)
        (insert "
╔══════════════════════════════════════════════════════════════════╗
║              Bienvenue dans MetalEmacs                           ║
╚══════════════════════════════════════════════════════════════════╝

Premier démarrage détecté.  MetalEmacs va maintenant télécharger
et installer toutes ses dépendances.

    Cette opération peut prendre 5 à 15 minutes selon votre
    connexion Internet (~100 paquets à télécharger et compiler).

   Étapes en cours :
   1. Installation de straight.el (gestionnaire de paquets)
   2. Téléchargement des paquets MELPA et GNU ELPA
   3. Compilation native (Emacs 29+) en arrière-plan

Après ce premier démarrage, les lancements ultérieurs seront
quasi-instantanés.

Pour les mises à jour futures :
   M-x metal-mise-a-jour-github
   puis redémarrez Emacs.
")
        (goto-char (point-min))
        (setq buffer-read-only t))
      ;; Afficher le buffer seul en plein écran pendant l'installation,
      ;; sans le *scratch* à côté. Le layout normal (dashboard, tab-line,
      ;; treemacs…) s'installera après, au démarrage suivant.
      (switch-to-buffer buf)
      (delete-other-windows)
      (redisplay)))

  ;; Installation de straight.el si absent
  (unless (file-exists-p bootstrap-file)
    (with-current-buffer
        (url-retrieve-synchronously
         "https://raw.githubusercontent.com/radian-software/straight.el/develop/install.el"
         'silent 'inhibit-cookies)
      (goto-char (point-max))
      (eval-print-last-sexp)))
  (load bootstrap-file nil 'nomessage))

(straight-use-package 'use-package)

;; Org : on garde celui fourni avec Emacs.  Sans cette déclaration, un paquet
;; qui dépend d'Org (org-pdfview, par exemple) fait cloner et activer par
;; straight une version plus récente, chargée APRÈS l'Org intégré déjà en
;; mémoire (ox-latex, etc.) — d'où l'avertissement « Org version mismatch ».
;; Déclarer Org `built-in' empêche straight de le télécharger.
(straight-use-package '(org :type built-in))

(use-package straight
  :custom
  (straight-use-package-by-default t))

(if (eq system-type 'darwin)
(use-package exec-path-from-shell
  :config
  (setq exec-path-from-shell-variables
        '("LANG" "LC_ALL" "PATH" "PYTHONPATH"))  ;; Ajoute d'autres variables si nécessaire
  (exec-path-from-shell-initialize)))



;; ============================================================
;; MetalEmacs - Polices (taille physique) + Prefs + Frame geometry
;; Emacs 30.2 compatible - copie/colle tel quel
;; ============================================================

(require 'frameset)

(defgroup metal-font nil
  "Outils pour le dimensionnement physique des polices."
  :group 'faces)

(defconst metal-font-base 120
  "Hauteur de base de la police (en dixiemes de point). 120 = 12pt.")

(defcustom metal-font-size-offset 0
  "Correction utilisateur ajoutee a la hauteur de base.
Increments de 10 (1pt)."
  :type 'integer
  :group 'metal-font)

;; ------------------------------------------------------------
;; Preferences MetalEmacs: sauvegarde/restauration (offset + geometrie)
;; IMPORTANT: on sauvegarde la taille en pixels pour etre stable meme si la police change.
;; ------------------------------------------------------------

(defvar metal-prefs-file (expand-file-name "metal-prefs.el" user-emacs-directory)
  "Fichier de sauvegarde des preferences MetalEmacs (variables + geometrie du frame).")

(defvar metal-frame-left nil
  "Position X (pixels) du frame.")

(defvar metal-frame-top nil
  "Position Y (pixels) du frame.")

(defvar metal-frame-px-width nil
  "Largeur du frame en pixels.")

(defvar metal-frame-px-height nil
  "Hauteur du frame en pixels.")

(defvar metal-frame-fullscreen nil
  "Etat fullscreen (nil, maximized, fullboth, etc.).")

(defun metal-frame--lire-geom (&optional frame)
  "Lit la geometrie du FRAME courant (position + taille en pixels)."
  (let* ((frame (or frame (selected-frame)))
         (left (frame-parameter frame 'left))
         (top  (frame-parameter frame 'top))
         (fs   (frame-parameter frame 'fullscreen)))
    ;; left/top peuvent etre (cons ..) selon plateforme; on normalise
    (setq metal-frame-left (if (consp left) (car left) left))
    (setq metal-frame-top  (if (consp top)  (car top)  top))
    ;; (setq metal-frame-px-width  (frame-pixel-width frame))
    ;; (setq metal-frame-px-height (frame-pixel-height frame))
    (setq metal-frame-px-width  (frame-text-width frame))
    (setq metal-frame-px-height (frame-text-height frame))
    (setq metal-frame-fullscreen fs)))

;; Taille « normale » du frame quand il s'ouvre en plein écran : c'est la
;; taille à laquelle ramène un double-clic dans la barre de titre.
(defconst metal-frame-ratio-restaure (/ 2.0 3)
  "Fraction de l'écran occupée par le frame quand il quitte le plein écran.")

(defun metal-frame--reduire (frame)
  "Ramène FRAME aux deux tiers de son écran, centré."
  (let* ((ecran (frame-monitor-geometry frame))
         (zone  (frame-monitor-workarea frame))
         (largeur (round (* metal-frame-ratio-restaure (nth 2 ecran))))
         (hauteur (round (* metal-frame-ratio-restaure (nth 3 ecran))))
         ;; `set-frame-size' règle la zone de texte : retirer les bordures,
         ;; la barre de titre, etc.
         (bord-l (- (frame-outer-width frame) (frame-text-width frame)))
         (bord-h (- (frame-outer-height frame) (frame-text-height frame))))
    (set-frame-size frame (- largeur bord-l) (- hauteur bord-h) t)
    ;; Forme (+ N) : N peut être négatif sur un deuxième écran
    (modify-frame-parameters
     frame
     `((left . (+ ,(+ (nth 0 zone) (/ (- (nth 2 zone) largeur) 2))))
       (top  . (+ ,(+ (nth 1 zone) (/ (- (nth 3 zone) hauteur) 2))))))))

(defun metal-frame--geom-pleine-p (frame)
  "Non-nil si la taille sauvegardée couvre presque tout l'écran de FRAME."
  (let ((zone (frame-monitor-workarea frame)))
    (and (numberp metal-frame-px-width)
         (numberp metal-frame-px-height)
         (>= metal-frame-px-width  (* 0.9 (nth 2 zone)))
         (>= metal-frame-px-height (* 0.9 (nth 3 zone))))))

(defun metal-frame--agrandir (frame etat)
  "Met FRAME dans l'état plein écran ETAT, s'il existe encore."
  (when (frame-live-p frame)
    (set-frame-parameter frame 'fullscreen etat)))

(defun metal-frame-appliquer-geom (&optional frame)
  "Applique la geometrie sauvegardee au FRAME (si disponible).
Si le frame etait en plein ecran, il est d'abord reduit aux deux tiers de
l'ecran, puis agrandi : Emacs retient ainsi cette taille reduite, et un
double-clic dans la barre de titre y ramene."
  (let ((frame (or frame (selected-frame))))
    (when (frame-live-p frame)
      (if (or metal-frame-fullscreen (metal-frame--geom-pleine-p frame))
          (progn
            (metal-frame--reduire frame)
            ;; Laisser le système terminer la réduction avant d'agrandir,
            ;; sinon il retient une mauvaise taille (constaté sous Linux).
            (run-at-time 0.3 nil #'metal-frame--agrandir frame
                         (or metal-frame-fullscreen 'maximized)))
        ;; Position d abord
        (when (and (numberp metal-frame-left) (numberp metal-frame-top))
          (set-frame-position frame metal-frame-left metal-frame-top))
        ;; Taille en pixels (3e argument t = pixels)
        (when (and (numberp metal-frame-px-width) (numberp metal-frame-px-height))
          (set-frame-size frame metal-frame-px-width metal-frame-px-height t))))))

(defun metal-prefs-load ()
  "Charge les preferences sauvegardees."
  (when (file-exists-p metal-prefs-file)
    (load metal-prefs-file t t)))


(defun metal-prefs-save ()
  "Sauvegarde les preferences (variables + geometrie du frame).
Ne sauvegarde la position/taille que si les valeurs sont numeriques
(evite les symboles comme + qui causent des erreurs au rechargement)."
  (metal-frame--lire-geom)
  (let ((coding-system-for-write 'utf-8-unix))
  (with-temp-file metal-prefs-file
    (insert ";;; metal-prefs.el --- Preferences MetalEmacs, genere automatiquement  -*- lexical-binding: t; coding: utf-8 -*-\n")
    (insert (format "(setq metal-font-size-offset %d)\n" metal-font-size-offset))
    ;; Apparence : thème et prénom de l'accueil
    (when (boundp 'metal-apparence-theme)
      (insert (format "(setq metal-apparence-theme '%s)\n" metal-apparence-theme)))
    (when (and (boundp 'metal-utilisateur-prenom)
               (stringp metal-utilisateur-prenom))
      (insert (format "(setq metal-utilisateur-prenom %S)\n" metal-utilisateur-prenom)))
    ;; Taille des icônes des barres (offset emoji, en centièmes)
    (when (boundp 'metal-toolbar-emoji-size-offset)
      (insert (format "(setq metal-toolbar-emoji-size-offset %d)\n"
                      metal-toolbar-emoji-size-offset)))
    ;; Largeur Treemacs (variable définie par metal-explorateur, chargé plus tard)
    (when (boundp 'metal-treemacs-width)
      (insert (format "(setq metal-treemacs-width %d)\n" metal-treemacs-width)))
    ;; Taille du texte du calendrier (pas de text-scale)
    (when (boundp 'metal-calendrier-echelle)
      (insert (format "(setq metal-calendrier-echelle %d)\n" metal-calendrier-echelle)))
    ;; Taille des icônes Treemacs (pixels)
    (when (boundp 'metal-treemacs-icon-size)
      (insert (format "(setq metal-treemacs-icon-size %d)\n" metal-treemacs-icon-size)))
    ;; Position: seulement si numerique (pas de symboles comme +)
    (when (numberp metal-frame-left)
      (insert (format "(setq metal-frame-left %d)\n" metal-frame-left)))
    (when (numberp metal-frame-top)
      (insert (format "(setq metal-frame-top %d)\n" metal-frame-top)))
    ;; Taille: seulement si numerique et raisonnable
    (when (and (numberp metal-frame-px-width) (> metal-frame-px-width 100))
      (insert (format "(setq metal-frame-px-width %d)\n" metal-frame-px-width)))
    (when (and (numberp metal-frame-px-height) (> metal-frame-px-height 100))
      (insert (format "(setq metal-frame-px-height %d)\n" metal-frame-px-height)))
    ;; Fullscreen: quoter le symbole (maximized, fullboth, etc.)
    (insert (format "(setq metal-frame-fullscreen %s)\n"
                    (if metal-frame-fullscreen
                        (format "'%s" metal-frame-fullscreen)
                      "nil"))))))

(defun metal-prefs-save-all ()
  "Sauvegarde toutes les preferences MetalEmacs."
  (interactive)
  (metal-prefs-save))

(defun metal-prefs-load-all ()
  "Charge toutes les preferences MetalEmacs."
  (metal-prefs-load))

;; ------------------------------------------------------------
;; Calcul de la hauteur de police
;; ------------------------------------------------------------

(defun metal-font-height (&optional _frame)
  "Retourne la hauteur de police: base (120) + offset utilisateur.
L'argument FRAME est ignore (garde pour compatibilite)."
  (+ metal-font-base metal-font-size-offset))

(defun metal-font-appliquer (&optional frame)
  "Applique la hauteur calculee a la police par defaut."
  (interactive)
  (set-face-attribute 'default frame :height (metal-font-height frame)))

;; ------------------------------------------------------------
;; Commandes utilisateur (offset) + raccourcis
;; ------------------------------------------------------------

(defun metal-font-increase ()
  "Augmente la taille des polices de 10 (1pt)."
  (interactive)
  (setq metal-font-size-offset (+ metal-font-size-offset 10))
  (metal-setup-fonts)
  (metal-prefs-save-all)
  (message "Taille police: %d" (metal-font-height)))

(defun metal-font-decrease ()
  "Diminue la taille des polices de 10 (1pt)."
  (interactive)
  (setq metal-font-size-offset (- metal-font-size-offset 10))
  (metal-setup-fonts)
  (metal-prefs-save-all)
  (message "Taille police: %d" (metal-font-height)))

(defun metal-font-reset ()
  "Reinitialise la taille des polices a la valeur de base (120)."
  (interactive)
  (setq metal-font-size-offset 0)
  (metal-setup-fonts)
  (metal-prefs-save-all)
  (message "Taille police reinitialisee: %d" (metal-font-height)))


;; (global-set-key (kbd "C--") #'metal-font-decrease)
;; (global-set-key (kbd "C-0") #'metal-font-reset)

;; ------------------------------------------------------------
;; Application des polices (interface + code)
;; ------------------------------------------------------------

(defun metal-setup-fonts ()
  "Configurer les polices pour MetalEmacs."
  (let* ((prop-font (cond
                     ((eq system-type 'darwin) "Helvetica Neue")   ;; Mac
                     ((eq system-type 'windows-nt) "Segoe UI")     ;; Windows
                     (t "Sans Serif")))                            ;; Linux
         (mono-font (cond
                     ((eq system-type 'darwin) "Menlo")            ;; Mac
                     ((eq system-type 'windows-nt) "Consolas")     ;; Windows
                     (t "DejaVu Sans Mono")))                      ;; Linux
         (font-height (metal-font-height)))

    ;; Police par defaut (monospace pour le code)
    (set-face-attribute 'default nil
                        :family mono-font
                        :height font-height)

    ;; Police proportionnelle (pour l interface)
    (set-face-attribute 'variable-pitch nil
                        :family prop-font
                        :height font-height)

    ;; Appliquer aux elements d interface (faces toujours presentes)
    (dolist (face '(header-line
                    mode-line
                    mode-line-inactive))
      (when (facep face)
        (set-face-attribute face nil :family prop-font :height font-height)))

    ;; Tab-line : seulement quand tab-line est charge (sinon faces absentes)
    (with-eval-after-load 'tab-line
      (dolist (face '(tab-line
                      tab-line-tab
                      tab-line-tab-current
                      tab-line-tab-inactive))
        (when (facep face)
          (set-face-attribute face nil :family prop-font :height font-height))))

    ;; Mettre a jour Treemacs si charge (tous les systemes)
    (when (featurep 'treemacs)
      (dolist (face '(treemacs-root-face
                      treemacs-git-unmodified-face
                      treemacs-root-unreadable-face
                      treemacs-root-remote-face
                      treemacs-directory-face
                      treemacs-file-face
                      treemacs-git-modified-face
                      treemacs-git-untracked-face
                      treemacs-git-added-face
                      treemacs-git-ignored-face
                      treemacs-git-conflict-face
                      treemacs-tags-face))
        (when (facep face)
          ;; Police d'interface (proportionnelle) dans l'explorateur
          (set-face-attribute face nil :family prop-font :height font-height))))
    (when (fboundp 'metal-treemacs--update-line-spacing)
      (metal-treemacs--update-line-spacing))

    (message "Polices: %s / %s (taille: %d)" prop-font mono-font font-height)))


(defun metal-configurer-emoji ()
  "Rattache Segoe UI Emoji au fontset sous Windows."
  (when (and (display-graphic-p)
             (member "Segoe UI Emoji" (font-family-list)))
    (set-fontset-font t 'emoji
                      (font-spec :family "Segoe UI Emoji") nil 'prepend)
    (set-fontset-font t 'symbol
                      (font-spec :family "Segoe UI Emoji") nil 'append)))

(add-hook 'after-make-frame-functions
          (lambda (frame)
            (with-selected-frame frame (metal-configurer-emoji))))
(metal-configurer-emoji)

;; ------------------------------------------------------------
;; Demarrage / Theme / Sauvegardes
;; ------------------------------------------------------------

;; Charger les preferences (offset) des le demarrage
(metal-prefs-load-all)

;; Apparence : thème Modus (clair, sombre ou système), onglets plats,
;; mode-line épurée.  Après les préférences, qui fixent le thème choisi.
;; Chemin explicite : `user-emacs-directory' n'est ajouté à `load-path'
;; que plus bas.
(require 'metal-apparence
         (expand-file-name "metal-apparence" user-emacs-directory))
(metal-apparence-appliquer)


;; Restaurer taille/position du frame APRES affichage complet (plus fiable)
(add-hook 'window-setup-hook
          (lambda ()
            (run-at-time 0 nil #'metal-frame-appliquer-geom)))

;; Si Emacs cree d autres frames (daemon, emacsclient, etc.)
(add-hook 'after-make-frame-functions
          (lambda (f)
            (with-selected-frame f
              (run-at-time 0 nil (lambda () (metal-frame-appliquer-geom f))))))

;; Appliquer les polices au demarrage
(add-hook 'after-init-hook #'metal-setup-fonts)

;; Appliquer les polices quand Treemacs est charge
(with-eval-after-load 'treemacs
  (metal-setup-fonts))

;; Reappliquer apres changement de theme
(add-hook 'after-load-theme-hook #'metal-setup-fonts)

;; (defun metal-prefs-save-all-safe ()
;;   "Sauvegarde securisee des preferences MetalEmacs."
;;   (condition-case err
;;       (progn
;;         (message "MetalEmacs: sauvegarde des preferences...")
;;         (metal-prefs-save-all)
;;         (message "MetalEmacs: preferences sauvegardees."))
;;     (error
;;      (message "MetalEmacs: erreur pendant la sauvegarde des preferences: %S" err))))

(defun metal-prefs-save-all-safe ()
  "Sauvegarde securisee des preferences MetalEmacs."
  (condition-case err
      (progn
        (message "MetalEmacs: sauvegarde des preferences...")
        (metal-prefs-save-all)
        (message "MetalEmacs: preferences sauvegardees."))
    (error
     (message "MetalEmacs: erreur pendant la sauvegarde des preferences: %S" err))))

;; Sauver a la sortie (offset + frame)
(add-hook 'kill-emacs-hook #'metal-prefs-save-all-safe)

;; Sauvegarder aussi quand Emacs perd le focus.
;; `focus-out-hook' est obsolète depuis Emacs 27 : on passe par
;; `after-focus-change-function', et par la version protégée, pour
;; qu'une erreur d'écriture ne remonte jamais à l'utilisateur.
(defun metal-prefs--sauver-si-focus-perdu ()
  "Sauvegarder les préférences quand aucun frame n'a le focus."
  (unless (frame-focus-state)
    (let ((inhibit-message t))
      (metal-prefs-save-all-safe))))

(add-function :after after-focus-change-function
              #'metal-prefs--sauver-si-focus-perdu)

;; fin polices


(use-package recentf
  :init
  (setq recentf-max-saved-items 50
        recentf-auto-cleanup 'never)
  :config
  (recentf-mode 1))


;; Synchronisation des couleurs PDF avec le thème : déplacée dans metal-pdf.el.

;; tab-line dans les PDF : déplacé dans metal-pdf.el
;; (`metal-pdf--activer-tab-line'), avec les autres entrées de
;; `pdf-view-mode-hook'.  Une lambda anonyme ici s'ajoutait une fois de plus
;; à chaque rechargement d'init.el et ne pouvait pas être retirée par son nom.

;; === PDF-TOOLS ===
;; (if (eq system-type 'windows-nt)
;;     (use-package pdf-tools
;;       :init
;;       (setenv "PATH" (concat "~/.emacs.d/pdf-tools/;" (getenv "PATH")))
;;       (add-to-list 'exec-path "~/.emacs.d/pdf-tools/")
;;       :custom
;;       (pdf-info-epdfinfo-program "~/.emacs.d/pdf-tools/epdfinfo.exe")
;;       :config
;;       (when (file-executable-p pdf-info-epdfinfo-program)
;;         (pdf-tools-install t nil t))
;;       (setq-default pdf-view-display-size 'fit-width))
;;   (use-package pdf-tools
;;     :defer t
;;     :config
;;     (when (or (executable-find "epdfinfo")
;;               (file-executable-p
;;                (expand-file-name "straight/build/pdf-tools/epdfinfo"
;;                                  user-emacs-directory)))
;;       (pdf-tools-install t nil t))
;;     (setq-default pdf-view-display-size 'fit-width)))

;; Le répertoire des modules MetalEmacs doit être sur `load-path' avant le
;; bloc pdf-tools, qui lit les constantes de metal-pdf-version.  `add-to-list'
;; est idempotent : la ligne équivalente plus bas reste sans effet.
(add-to-list 'load-path user-emacs-directory)

;; PDF-TOOLS — bloc entièrement protégé.
;;
;; Même principe que le `dolist' des modules d'interface plus bas : pdf-tools
;; dépend d'un binaire natif, d'un clone git et d'une reconstruction straight,
;; c'est-à-dire de trois choses qui peuvent échouer sur la machine d'un
;; étudiant.  Perdre le visionneur PDF est ennuyeux ; perdre tout MetalEmacs
;; parce que le visionneur a échoué est inacceptable.  Toute erreur est donc
;; journalisée, et l'initialisation continue.
;;
;; `debug-on-error' est neutralisé le temps du bloc : sous --debug-init, une
;; erreur ouvrirait un *Backtrace* et interromprait quand même le chargement,
;; ce qui annulerait la protection.
(let ((debug-on-error nil))
  (condition-case err
      (progn
        (require 'metal-pdf-version)  ; version et commit épinglés (généré)
        (require 'metal-pdf-serveur)  ; état du serveur + M-x mise à jour

        ;; straight.el n'a pas de mot-clé `:commit' : il l'ignorerait en
        ;; silence.  On le laisse donc cloner sur la branche par défaut,
        ;; puis `metal-pdf-serveur-aligner-straight' bascule le dépôt sur
        ;; le commit épinglé et reconstruit — d'où l'ordre : clone D'ABORD,
        ;; alignement ENSUITE.
        (straight-use-package
         '(pdf-tools :type git :host github :repo "vedang/pdf-tools"
                     :files (:defaults "README"
                                       ("build" "Makefile")
                                       ("build" "server"))))
        (metal-pdf-serveur-aligner-straight)

        (use-package pdf-tools
          :straight nil                 ; recette déjà appliquée ci-dessus
          :custom
          (pdf-info-epdfinfo-program
           (or (metal-pdf-serveur-programme) ; MSYS2 : exe et DLL réunis
               (executable-find "epdfinfo")
               (expand-file-name "straight/build/pdf-tools/epdfinfo"
                                 user-emacs-directory)))
          :config
          (cond
           ;; Windows : le serveur vient du paquet MSYS2, il ne doit JAMAIS
           ;; être compilé.  Or `pdf-tools-install', si le test du serveur
           ;; échoue, lance une compilation qui passe par
           ;; `pdf-tools-msys2-directory' : celle-ci ne cherche MSYS2 que dans
           ;; X:/msys64 (pas sous Scoop), demande « Do you have Msys2
           ;; installed ? » et bloque le démarrage.  On lui fournit donc la
           ;; racine trouvée par MetalEmacs, on teste le serveur nous-mêmes et
           ;; on active sans passer par `pdf-tools-install'.
           ((eq system-type 'windows-nt)
            (setq pdf-tools-msys2-directory (metal-pdf-serveur-msys2-racine))
            (if (and (stringp pdf-info-epdfinfo-program)
                     (file-executable-p pdf-info-epdfinfo-program)
                     (condition-case e
                         (progn (pdf-info-check-epdfinfo) t)
                       (error
                        (metal-pdf-serveur--journal
                         "epdfinfo inutilisable : %s"
                         (error-message-string e))
                        nil)))
                (progn
                  (pdf-tools-install-noverify)
                  (metal-pdf-serveur-noter-construction))
              (warn "MetalEmacs : serveur epdfinfo %s — les PDF s'ouvriront avec doc-view"
                    (metal-pdf-serveur-etat-ligne))))
           ((file-executable-p pdf-info-epdfinfo-program)
            (pdf-tools-install t nil t)
            ;; Note l'origine du serveur : c'est ce témoin qui permet à
            ;; l'Assistant de détecter un désaccord hors Windows.
            (metal-pdf-serveur-noter-construction))
           (t
            (warn "MetalEmacs : serveur epdfinfo %s"
                  (metal-pdf-serveur-etat-ligne))))
          (setq-default pdf-view-display-size 'fit-width)))
    (error
     (message "MetalEmacs : pdf-tools indisponible — %s"
              (error-message-string err))
     (message "MetalEmacs : les PDF s'ouvriront avec doc-view"))))


(defun jl/init-file-p ()
  (and buffer-file-name
       user-init-file
       (string= (file-truename buffer-file-name)
                (file-truename user-init-file))))

;; (defun jl/init-safe-write-region (orig-fn &rest args)
;;   "Simplifie la sauvegarde du fichier init.el pour limiter les blocages."
;;   (if (jl/init-file-p)
;;       (let ((before-save-hook nil)
;;             (after-save-hook  nil)
;;             (write-file-functions nil)
;;             (file-name-handler-alist nil)
;;             (auto-save-visited-mode nil)
;;             (auto-save-default nil)
;;             (inhibit-redisplay t)
;;             (inhibit-message t)
;;             ;; Eviter les fsync bloquants
;;             (write-region-inhibit-fsync t)
;;             ;; Eviter des copies/renames lourds
;;             (file-precious-flag nil)
;;             (backup-by-copying nil)
;;             ;; Eviter que le GC intervienne pendant le save
;;             (gc-cons-threshold most-positive-fixnum))
;;         (apply orig-fn args))
;;     (apply orig-fn args)))

;; (advice-add 'basic-save-buffer :around #'jl/init-safe-write-region)


(use-package highlight-indent-guides
  :hook (prog-mode . highlight-indent-guides-mode)
  :config
  (setq highlight-indent-guides-method 'character))


;; Reveal


(global-visual-line-mode 1)

(require 'printing)
(pr-update-menus)


;; ===============================
;;  METAL-DEPS - Assistant d'installation des dépendances
;; ===============================

;; Charger metal-deps.el depuis le répertoire de configuration
(add-to-list 'load-path user-emacs-directory)
(require 'metal-deps)
(with-eval-after-load 'metal-deps
  (require 'metal-agents-catalogue-externe))

(with-eval-after-load 'metal-agents-catalogue-externe
  (require 'metal-agents-formulaire))

(with-eval-after-load 'metal-agents-formulaire
  (require 'metal-agents-formulaire-detection))

(autoload 'metal-verifier-installation "metal-verification" nil t)

;; ===============================
;;  TREEMACS [EXTERNE]
;; ===============================
(require 'metal-explorateur)
(require 'metal-dired)

(require 'metal-nettoyer)

;; Vertico : minibuffer moderne
(use-package vertico
  :init
  (vertico-mode))

;; Marginalia : infos contextuelles dans les menus
(use-package marginalia
  :init
  (marginalia-mode))

;; ;; Orderless: complétion flexible
(use-package orderless
  :custom
  (completion-styles '(basic partial-completion orderless))
  (completion-category-defaults nil)
  :config
  (setq orderless-component-separator " *& *"))


;; ============================================================
;; METAL SEARCH & REPLACE
;; - C-s : recherche (consult-line)
;; - C-r : recherche/remplacement visuel (visual-regexp)
;; - C-e : iedit depuis consult (remplacer toutes les occurrences)
;; ============================================================

;; Consult : recherche moderne
(use-package consult
  :bind (("C-s" . consult-line)))

;; Visual-regexp : remplacement avec preview en temps réel
;; Note: utilise la syntaxe regex Emacs (ex: théories\? pour théorie/théories)
(use-package visual-regexp
  :bind (("C-r" . query-replace-regexp)))

;; Iedit : édition multiple simultanée
(use-package iedit)


;; --- Bindings intuitifs pour quitter iedit ---
;; C-g et <escape> sortent d'iedit en annulant les modifications.
;; RET sort en gardant les modifications.

(with-eval-after-load 'iedit
  ;; C-g : sortir et annuler les modifications (convention Emacs)
  (define-key iedit-mode-keymap (kbd "C-g") #'iedit--quit)
  ;; <escape> : meme comportement que C-g
  (define-key iedit-mode-keymap (kbd "<escape>") #'iedit--quit)
  ;; RET : sortir en gardant les modifications
  (define-key iedit-mode-keymap (kbd "RET") #'iedit-done)
  ;; C-x C-s : sauvegarder le buffer (sort d'iedit en gardant les modifs)
  (define-key iedit-mode-keymap (kbd "C-x C-s")
              (lambda () (interactive) (iedit-done) (save-buffer))))


;; --- Iedit depuis Consult (C-e) ---

(defun metal-iedit-from-consult ()
  "Prend le motif saisi dans Consult et lance iedit.
Si on est dans le minibuffer, le motif est extrait, le minibuffer est
ferme, et iedit-start est appele dans la fenetre source.
Hors minibuffer, demande le motif via read-string."
  (interactive)
  (if (minibufferp)
      (let ((pattern (minibuffer-contents-no-properties))
            (win (minibuffer-selected-window)))
        (run-at-time 0 nil
                     (lambda ()
                       (when (and (window-live-p win)
                                  (stringp pattern)
                                  (> (length pattern) 0))
                         (with-selected-window win
                           (iedit-start pattern (point-min) (point-max))))))
        (abort-recursive-edit))
    (let ((pattern (read-string "Iedit (motif) : "
                                (or (thing-at-point 'symbol t)
                                    (thing-at-point 'word t)
                                    ""))))
      (when (> (length pattern) 0)
        (iedit-start pattern (point-min) (point-max))))))

;; C-e dans le minibuffer pour iedit
(define-key minibuffer-local-map (kbd "C-e") #'metal-iedit-from-consult)


(defun mon/configure-tab-indentation ()
  "TAB/S-TAB : décale via mes fonctions custom, sauf en Org/Markdown/CSV/TSV/Makefile.
csv-mode (et tsv-mode, qui en dérive) hérite de text-mode : sans cette
exclusion, TAB y insérait des espaces au lieu du séparateur \\t.
makefile-mode hérite de prog-mode : les lignes de recette d'un Makefile
doivent commencer par un vrai \\t, sinon make échoue (« missing separator »)."
  (unless (or (derived-mode-p 'org-mode 'markdown-mode 'csv-mode 'makefile-mode)
              (minibufferp))
    (local-set-key (kbd "<tab>")   #'metal-shift-right-at-point-or-region)
    (local-set-key (kbd "TAB")     #'metal-shift-right-at-point-or-region)
    (local-set-key (kbd "<S-tab>") #'metal-shift-left-at-point-or-region)
    (local-set-key [backtab]       #'metal-shift-left-at-point-or-region)))

(add-hook 'prog-mode-hook #'mon/configure-tab-indentation)
(add-hook 'text-mode-hook
          (lambda ()
            (unless (derived-mode-p 'org-mode)
              (mon/configure-tab-indentation))))

;; Configuration de base - FIN

;; Configuration pour tous les modes de programmation

(add-hook 'prog-mode-hook 'display-line-numbers-mode )

;; (add-hook 'prog-mode-hook
;;           (lambda ()
;;             (auto-fill-mode 1)
;;             (setq comment-auto-fill-only-comments t)
;;             (setq comment-multi-line t)
;;             (setq fill-column 79)))


;; Configuration CSV mode

(defun metal-inserer-tabulation ()
  "Insérer un caractère de tabulation littéral (séparateur TSV)."
  (interactive)
  (insert "\t"))

(use-package csv-mode
  ;; .tsv → tsv-mode (séparateur \t) ; motifs ancrés sur l'extension.
  :mode (("\\.tsv\\'" . tsv-mode)
         ("\\.\\(csv\\|tabular\\|vcf\\)\\'" . csv-mode))
  :config
  (add-hook 'csv-mode-hook
            (lambda ()
              (visual-line-mode -1)      ; désactive le Wrap
              (setq truncate-lines t)))  ; active la troncature
  ;; Dans un TSV, TAB insère un vrai \t.
  (define-key tsv-mode-map (kbd "TAB")   #'metal-inserer-tabulation)
  (define-key tsv-mode-map (kbd "<tab>") #'metal-inserer-tabulation))

(use-package vlf
  :ensure t
  :config (require 'vlf-setup))

;; Fin CSV mode


;; ===============================
;;  METAL-PYTHON - Configuration Python et Conda
;; ===============================

(require 'metal-python)


;; ===============================
;;  METAL-PROLOG - Configuration SWI-Prolog
;; ===============================

(require 'metal-prolog)

;; ChatGPT - Début

(defun chatgpt ()
  "Ouvre ChatGPT (web) dans un navigateur externe avec le code sélectionné ou la ligne courante copié dans le presse-papiers, suivi d'une consigne."
  (interactive)
  (let* ((code (if (use-region-p)
                   (buffer-substring-no-properties (region-beginning) (region-end))
                 (thing-at-point 'line t)))
         (texte-a-copier (concat code "\n\nExplique ce code."))
         (url "https://chat.openai.com"))
    (kill-new texte-a-copier)
    (browse-url url)
    (message "✅ Code copié. ChatGPT ouvert dans le navigateur. Collez-le avec Ctrl-V ou Cmd-V.")))

;; ChatGPT - Fin

(with-eval-after-load 'comint
  (define-key comint-mode-map [up] 'comint-previous-input)
  (define-key comint-mode-map [down] 'comint-next-input))


;; ===============================
;;  METAL-ORG - Configuration Org-mode
;; ===============================

;; Remappe les S-<flèche> d'Org vers C-S-<flèche> dans les contextes spéciaux
;; (TODO, priorité, timestamps, tableaux). Doit être défini AVANT le chargement
;; d'Org pour être pris en compte.
;; Résultat :
;;   S-<flèche>    → metal-buf-deplace-* (déplacement de buffer global)
;;   C-S-<flèche>  → commandes contextuelles Org (cycler TODO, modifier date…)
(setq org-replace-disputed-keys t)

(require 'metal-org)

;; (require 'metal-securite)

(use-package yasnippet
  :ensure t
  :demand t
  :config
  (require 'cl-lib)

  (defvar metal-yas-historique nil
    "Historique des modeles yasnippet choisis.")

  (defun metal-yas-prompt (prompt choix &optional display-fn)
    "Choisir un modele yasnippet en alimentant un historique dedie."
    (let* ((noms (mapcar (or display-fn #'identity) choix))
           (nom (completing-read prompt noms nil t nil 'metal-yas-historique)))
      (nth (or (cl-position nom noms :test #'string=) 0) choix)))

  (setq yas-prompt-functions '(metal-yas-prompt))
  (add-to-list 'savehist-additional-variables 'metal-yas-historique)

  (defun metal-yas-recharger ()
    "Recompiler puis recharger tous les modeles yasnippet."
    (interactive)
    (yas-recompile-all)
    (yas-reload-all)
    (message "Modeles yasnippet recompiles et recharges."))

  (yas-reload-all)
  (yas-global-mode 1))   ;; active YAS dans tous les buffers

;; F10 : derniers modeles utilises en tete, le reste alphabetique
(require 'vertico-multiform)
(vertico-multiform-mode 1)
(add-to-list 'vertico-multiform-commands
             '(yas-insert-snippet (vertico-sort-function . vertico-sort-history-alpha)))

(global-set-key [f10] 'yas-insert-snippet)
(global-set-key (kbd "C-<f10>") 'metal-yas-recharger)


;; Début Onglets

;; Onglets plats aux couleurs du thème (`metal-apparence').  Les vagues
;; powerline d'avant étaient des images calculées une seule fois : elles
;; ne suivaient pas le passage au thème sombre.
;; Le séparateur (filet vertical) est posé par `metal-apparence'.
(setq tab-line-tab-name-function #'metal-apparence--nom-onglet)
(setq tab-line-new-button-show nil)

;; --- Tab-line mur à mur : afficher un onglet PARTOUT, sans exception -------
;;
;; `global-tab-line-mode' n'installe pas la tab-line dans tous les buffers :
;; `tab-line-mode--turn-on' en écarte plusieurs via trois mécanismes —
;; `tab-line-exclude-modes' (liste de modes), la variable buffer-local
;; `tab-line-exclude', et la symbol-property `tab-line-exclude' posée sur
;; certains major-modes (help, dired…).  On neutralise l'ensemble :
;;   - `tab-line-exclude-modes' vidé ci-dessous ;
;;   - `tab-line-mode--turn-on' redéfini plus bas pour ignorer toute exclusion
;;     de mode et n'écarter que les cas techniquement obligés.
;;
;; Bouton × de fermeture visible sur tous les onglets (fenêtre sélectionnée
;; ou non) — cohérent avec l'advice `tab-line-close-tab' plus bas.
(setq tab-line-close-button-show t)
(setq tab-line-exclude-modes nil)

;; `global-tab-line-mode' n'active `tab-line-mode' que dans les buffers pour
;; lesquels `tab-line-mode--turn-on' juge la tab-line pertinente.  Par défaut
;; cette fonction saute aussi les buffers dont le mode porte la propriété
;; `tab-line-exclude' (symbol-property posée par help-mode, dired, etc.) — que
;; ni `tab-line-exclude-modes' ni la variable buffer-local ne couvrent.  On la
;; remplace par une version qui n'exclut QUE les cas techniquement obligés :
;;   - le minibuffer (n'affiche jamais de tab-line) ;
;;   - les buffers internes dont le nom commence par une espace (transitoires,
;;     invisibles à l'utilisateur — y coller une tab-line n'a pas de sens et
;;     provoque des artefacts d'affichage).
;; Tout le reste — help, dired, magit, compilation, side-windows — reçoit un
;; onglet.
;;
;; Enveloppé dans `with-eval-after-load' : `tab-line-mode--turn-on' est défini
;; dans `tab-line.el'.  Sans cette précaution, un chargement de `tab-line'
;; POSTÉRIEUR à init.el restaurerait la version d'origine et annulerait
;; l'override.
(with-eval-after-load 'tab-line
  (defun tab-line-mode--turn-on ()
    "Activer `tab-line-mode' dans tout buffer utilisateur (override MetalEmacs).
Ne conserve que les exclusions techniques indispensables : minibuffer et
buffers internes (nom débutant par une espace)."
    (unless (or (minibufferp)
                (string-match-p "\\` " (buffer-name)))
      (tab-line-mode 1)))
  ;; Si `global-tab-line-mode' était déjà actif avec l'ancienne logique, le
  ;; rebasculer applique l'override aux buffers déjà ouverts au démarrage.
  (when (bound-and-true-p global-tab-line-mode)
    (global-tab-line-mode -1)
    (global-tab-line-mode 1)))
;;; -------------------------------------------------------------------------

(defun metal/tampon-emporte-sa-fenetre-p (window buffer)
  "Retourne non-nil si BUFFER doit emporter sa fenêtre à la fermeture.
Vrai pour les consoles MetalEmacs (préfixe `metal-console-prefixe',
défini dans metal-deps.el) et, plus largement, pour tout tampon logé
dans une side-window dédiée.

Le test par préfixe est écrit en dur en second recours : metal-deps est
chargé APRÈS cette section, et l'advice doit rester correcte même si le
module a échoué au chargement."
  (let ((win (or (and (buffer-live-p buffer) (get-buffer-window buffer))
                 window))
        (nom (and (buffer-live-p buffer) (buffer-name buffer))))
    (and (window-live-p win)
         (not (one-window-p 'nomini))
         (or (and nom (string-prefix-p "*Metal Console: " nom))
             (and (window-parameter win 'window-side)
                  (window-dedicated-p win))))))

(define-advice tab-line-close-tab (:override (&optional e))
  "Ferme l'onglet actif.
Si l'onglet apparait dans une autre fenêtre, ferme l'onglet en utilisant la fonction `bury-buffer'.
Si l'onglet est unique, ferme l'onglet avec la fonction `kill-buffer`.
Finalement, si c'est le dernier onglet d'une fenêtre,la fenêtre est fermée avec la fonction `delete-window`.

CAS PARTICULIER — consoles et side-windows dédiées.  La logique
ci-dessous ne supprime la fenêtre que si l'onglet fermé était son SEUL
onglet.  Or la fenêtre du bas garde dans son historique les tampons
qu'elle a déjà montrés : `tab-line-tabs-window-buffers' en renvoie donc
plusieurs, la fenêtre survit, et Emacs y affiche `other-buffer' —
c.-à-d. le tampon le plus récent, typiquement *MetalEmacs Assistant*,
qui se retrouve affiché DEUX FOIS.  Pour ces tampons-là on passe donc
par `quit-restore-window', qui retire la fenêtre au lieu de la recycler."
  (interactive "e")
  (let* ((posnp (event-start e))
         (window (posn-window posnp))
         (buffer (get-pos-property 1 'tab (car (posn-string posnp)))))
    (if (metal/tampon-emporte-sa-fenetre-p window buffer)
        (quit-restore-window (get-buffer-window buffer) 'kill)
      (with-selected-window window
        (let ((tab-list (tab-line-tabs-window-buffers))
              (buffer-list (flatten-list
                            (seq-reduce (lambda (list window)
                                          (select-window window t)
                                          (cons (tab-line-tabs-window-buffers) list))
                                        (window-list) nil))))
          (select-window window)
          (if (> (seq-count (lambda (b) (eq b buffer)) buffer-list) 1)
              (progn
                (if (eq buffer (current-buffer))
                    (bury-buffer)
                  (set-window-prev-buffers window (assq-delete-all buffer (window-prev-buffers)))
                  (set-window-next-buffers window (delq buffer (window-next-buffers))))
                (unless (cdr tab-list)
                  (ignore-errors (delete-window window))))
            (and (kill-buffer buffer)
                 (unless (cdr tab-list)
                   (ignore-errors (delete-window window))))))))
    (force-mode-line-update)))

(global-tab-line-mode)

;; --- Filet de sécurité : tampons créés sans major-mode ------------------
;;
;; `global-tab-line-mode' est un mode globalisé : il n'agit que lorsqu'un
;; major-mode s'installe dans un tampon (after-change-major-mode-hook).
;; Un tampon créé par `get-buffer-create' et affiché tel quel — sortie
;; d'un processus comme *Quarto Render*, *Async Shell Command*… — reste
;; en fundamental-mode sans qu'aucun mode n'ait été « lancé » : il échappe
;; donc à la tab-line et n'a pas de × de fermeture.
;;
;; On complète au moment de l'AFFICHAGE : chaque fois qu'une fenêtre
;; change de tampon, un tampon visible dépourvu de tab-line la reçoit.
;; Mêmes exclusions que `tab-line-mode--turn-on' (minibuffer, tampons
;; internes à espace initiale), plus :
;;   - rien si `global-tab-line-mode' est coupé (frame de révision Ediff,
;;     cf. metal-revision.el, qui le coupe exprès puis le rétablit) ;
;;   - rien si le tampon gère lui-même `tab-line-format' (valeur locale
;;     posée exprès, ex. nil dans les tampons de révision).
(defun metal/tab-line-assurer (&optional frame)
  "Donner une tab-line aux tampons affichés dans FRAME qui n'en ont pas."
  (when (bound-and-true-p global-tab-line-mode)
    (dolist (win (window-list (if (framep frame) frame (selected-frame))
                              'no-minibuffer))
      (with-current-buffer (window-buffer win)
        (unless (or (bound-and-true-p tab-line-mode)
                    (minibufferp)
                    (string-prefix-p " " (buffer-name))
                    (local-variable-p 'tab-line-format))
          (tab-line-mode 1))))))

(add-hook 'window-buffer-change-functions #'metal/tab-line-assurer)


;; Fin Onglets

(put 'dired-find-alternate-file 'disabled nil)

(defun yank-with-indent ()
  (interactive)
  (let ((indent
         (buffer-substring-no-properties (line-beginning-position) (line-end-position))))
    (message indent)
    (yank)
    (narrow-to-region (mark t) (point))
    (pop-to-mark-command)
    (replace-string "\n" (concat "\n" indent))
    (widen)))



;; Déplacement de buffers entre fenêtres (S-flèche) : déplacé dans
;; metal-buf-deplace.el.
(require 'metal-buf-deplace)


(setq ns-pop-up-frames nil)  ;; Empêche la création de nouveaux frames

;; *******************************************
;; Mise à jour de .emacs.d :
;;    Dans Treemacs, sélectionner emacs.d.zip, .emacs.d.zip,
;;    le dossier .emacs.d directement, ou n'importe quel
;;    dossier contenant un sous-dossier .emacs.d
;;    puis appuyer sur M (Shift+M)
;; *******************************************
(defun metal-mise-a-jour-emacs-d ()
  "Met à jour .emacs.d depuis un ZIP ou un dossier sélectionné dans Treemacs.
Accepte les sources suivantes :
  - Un fichier emacs.d.zip ou .emacs.d.zip (sera extrait)
  - Le dossier .emacs.d directement
  - N'importe quel dossier contenant un sous-dossier .emacs.d

Processus :
1. Vérifie la source sélectionnée
2. Crée un backup (.emacs.d.backup-YYYYMMDD-HHMMSS)
3. Extrait ou copie le nouveau .emacs.d
4. Remplace la configuration actuelle
5. Propose de redémarrer Emacs

Raccourci Treemacs : M (Shift+M)"
  (interactive)
  (let* ((bouton (treemacs-current-button))
         (chemin (and bouton (treemacs-button-get bouton :path))))
    ;; Vérification 1 : quelque chose est sélectionné
    (unless chemin
      (user-error "Placez le curseur sur un fichier ou dossier dans Treemacs"))

    ;; Déterminer le type de source
    (let* ((nom (file-name-nondirectory (directory-file-name chemin)))
           ;; ZIP : accepter emacs.d.zip ou .emacs.d.zip
           (est-zip (and (not (file-directory-p chemin))
                         (member nom '("emacs.d.zip" ".emacs.d.zip"))))
           ;; Dossier .emacs.d sélectionné directement
           (est-emacs-d-direct
            (and (file-directory-p chemin)
                 (string-equal nom ".emacs.d")))
           ;; N'importe quel dossier contenant directement .emacs.d
           (est-dossier-avec-emacs-d
            (and (file-directory-p chemin)
                 (not est-emacs-d-direct)
                 (file-directory-p (expand-file-name ".emacs.d" chemin)))))

      ;; Vérification 2 : source valide
      (unless (or est-zip est-emacs-d-direct est-dossier-avec-emacs-d)
        (user-error "Sélectionnez un fichier 'emacs.d.zip' / '.emacs.d.zip', le dossier '.emacs.d', ou un dossier contenant '.emacs.d' (trouvé : %s)" nom))

      ;; Confirmation avant de continuer
      (unless (yes-or-no-p
               (format "⚠️  Cette opération va remplacer votre configuration .emacs.d actuelle.\nSource : %s\nUn backup sera créé automatiquement.\n\nContinuer ? "
                       (abbreviate-file-name chemin)))
        (user-error "Mise à jour annulée"))

      (let* ((unzip (metal--trouver-unzip))
             (emacs-d-dir (expand-file-name user-emacs-directory))
             (parent-dir (file-name-directory (directory-file-name emacs-d-dir)))
             (timestamp (format-time-string "%Y%m%d-%H%M%S"))
             (backup-name (concat ".emacs.d.backup-" timestamp))
             (backup-dir (expand-file-name backup-name parent-dir))
             (temp-dir (make-temp-file "metal-update-" t)))

        (message "🔄 Début de la mise à jour de .emacs.d...")

        ;; Étape 1 : Créer le backup
        (condition-case err
            (progn
              (message "📦 Création du backup : %s..." backup-name)
              (copy-directory emacs-d-dir backup-dir t t t)
              (message "✅ Backup créé avec succès"))
          (error
           (user-error "❌ Échec de la création du backup : %s" (error-message-string err))))

        ;; Étape 2 : Obtenir le nouveau .emacs.d
        (let ((nouveau-emacs-d nil))
          (cond
           ;; Source = emacs.d.zip ou .emacs.d.zip
           (est-zip
            (condition-case err
                (progn
                  (message "📂 Extraction de %s..." nom)
                  (let ((default-directory temp-dir))
                    (with-current-buffer (get-buffer-create "*metal-update*")
                      (erase-buffer)
                      (let ((resultat (call-process unzip nil t t "-o" chemin)))
                        (unless (= 0 resultat)
                          (pop-to-buffer "*metal-update*")
                          (error "Échec de 'unzip' (code %d)" resultat)))))
                  (setq nouveau-emacs-d (expand-file-name ".emacs.d" temp-dir))
                  (message "✅ Extraction réussie"))
              (error
               (ignore-errors (delete-directory temp-dir t))
               (user-error "❌ Échec de l'extraction : %s" (error-message-string err)))))

           ;; Source = dossier .emacs.d sélectionné directement
           (est-emacs-d-direct
            (setq nouveau-emacs-d (directory-file-name chemin))
            (message "📂 Source : dossier .emacs.d direct"))

           ;; Source = dossier quelconque contenant .emacs.d
           (est-dossier-avec-emacs-d
            (setq nouveau-emacs-d (expand-file-name ".emacs.d" chemin))
            (message "📂 Source : dossier %s contenant .emacs.d" nom)))

          ;; Vérification : le .emacs.d existe dans la source
          (unless (and nouveau-emacs-d (file-directory-p nouveau-emacs-d))
            (ignore-errors (delete-directory temp-dir t))
            (user-error "❌ Pas de dossier .emacs.d trouvé dans la source"))

          ;; Étape 3 : Supprimer l'ancien .emacs.d (sans passer par la corbeille)
          (condition-case err
              (let ((metal-securite-inhiber t)
                    (delete-by-moving-to-trash nil))
                (message "🗑️  Suppression de l'ancien .emacs.d...")
                (delete-directory emacs-d-dir t)
                (message "✅ Ancien .emacs.d supprimé"))
            (error
             (ignore-errors (delete-directory temp-dir t))
             (user-error "❌ Échec de la suppression : %s\nBackup disponible : %s"
                        (error-message-string err) backup-dir)))

          ;; Étape 4 : Copier le nouveau .emacs.d
          (condition-case err
              (progn
                (message "📥 Installation du nouveau .emacs.d...")
                (copy-directory nouveau-emacs-d emacs-d-dir t t t)
                (message "✅ Nouveau .emacs.d installé"))
            (error
             (message "❌ Échec de l'installation : %s" (error-message-string err))
             (message "⚠️  RESTAURATION DU BACKUP...")
             (condition-case _restore-err
                 (let ((metal-securite-inhiber t)
                       (delete-by-moving-to-trash nil))
                   (when (file-directory-p emacs-d-dir)
                     (delete-directory emacs-d-dir t))
                   (copy-directory backup-dir emacs-d-dir t t t)
                   (user-error "Installation échouée. Backup restauré automatiquement."))
               (error
                (user-error "❌❌ CRITIQUE : Échec de la restauration ! Backup manuel requis : %s"
                           backup-dir))))))

        ;; Étape 5 : Nettoyage du dossier temporaire (sans corbeille)
        (let ((metal-securite-inhiber t)
              (delete-by-moving-to-trash nil))
          (ignore-errors (delete-directory temp-dir t)))

        ;; Étape 6 : Rafraîchir Treemacs si ouvert
        (when (treemacs-get-local-window)
          (treemacs-refresh))

        ;; Étape 7 : Message final et proposition de redémarrage
        (message "✨ Mise à jour terminée avec succès !")
        (message "📦 Backup disponible : %s" backup-dir)

        (when (yes-or-no-p "🔄 Voulez-vous redémarrer Emacs maintenant pour appliquer les changements ? ")
          (save-some-buffers)
          (kill-emacs))))))

(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "M") #'metal-mise-a-jour-emacs-d))



;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Bouton "Système"
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defun ouvrir-emacs-d-dired ()
  "Ouvre le dossier .emacs.d dans dired."
  (interactive)
  (dired user-emacs-directory))

(defun modeline-bouton-systeme ()
  "Affiche un bouton SYS dans la modeline pour ouvrir .emacs.d dans dired."
  (let ((map (make-sparse-keymap)))
    (define-key map [mode-line mouse-1] #'ouvrir-emacs-d-dired)
    (propertize
     " SYS "
     'mouse-face 'mode-line-highlight
     'local-map map
     'help-echo "Clique pour ouvrir .emacs.d dans dired")))

(setq-default mode-line-format
  (append mode-line-format
          '((:eval (modeline-bouton-systeme)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Ouverture des fichiers dired dans la même fenêtre
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(with-eval-after-load 'dired
  ;; Le clic du milieu (mouse-2) ouvre dans la même fenêtre
  ;; au lieu d'ouvrir dans une autre fenêtre.
  (define-key dired-mode-map [mouse-2] #'dired-mouse-find-file)
  ;; Idem pour le double-clic gauche.
  (define-key dired-mode-map [double-mouse-1] #'dired-mouse-find-file))

;; *******************************************
;;  Wikitionnaire
;; *******************************************


  (defun search-wiktionary (word)
  "Rechercher le mot WORD dans le Wiktionnaire et afficher le résultat dans un buffer.
   Si aucun mot n'est sélectionné, utiliser le mot sous le curseur ou permettre la saisie du mot."
  (interactive
   (list (if (use-region-p)
             (buffer-substring-no-properties (region-beginning) (region-end))
           (let ((word-under-cursor (thing-at-point 'word t)))
             (if word-under-cursor
                 word-under-cursor
               (read-string "Rechercher sur Wiktionnaire : "))))))
  (let ((url (concat "https://fr.wiktionary.org/wiki/" (url-hexify-string (downcase word))))
        (buffer-name "*Résultat de Wiktionnairet*"))
    (if (featurep 'xwidget-internal)
        (xwidget-webkit-browse-url url)
        (browse-url url))))


;; (global-set-key (kbd "C-c w") 'search-wiktionary)

;; ############################################################################
;; Wipipedia
;; ############################################################################

  (defun search-wikipedia (word)
  "Rechercher le mot WORD dans wikipedia et afficher le résultat dans un buffer.
   Si aucun mot n'est sélectionné, utiliser le mot sous le curseur ou permettre la saisie du mot."
  (interactive
   (list (if (use-region-p)
             (buffer-substring-no-properties (region-beginning) (region-end))
           (let ((word-under-cursor (thing-at-point 'word t)))
             (if word-under-cursor
                 word-under-cursor
               (read-string "Rechercher dans Wikipedia : "))))))
  (let ((url (concat "https://fr.wikipedia.org/wiki/" (url-hexify-string (downcase word))))
        (buffer-name "*Résultat de Wikipedia*"))
    (if (featurep 'xwidget-internal)
        (xwidget-webkit-browse-url url)
        (browse-url url))))


(global-set-key (kbd "C-c w") 'search-wiktionary)

;; ##########################################################


(defun metal-python-shell-bascule-position ()
  "Bascule la position du shell Python (bas ↔ droite), la rend permanente et (ré)affiche le shell."
  (interactive)
  (let* ((nouveau (if (eq metal-python-shell-position-defaut 'bottom) 'right 'bottom))
         (buf (python-shell-get-buffer)))
    ;; Sauvegarder la préférence
    (setq metal-python-shell-position-defaut nouveau)
    (customize-save-variable 'metal-python-shell-position-defaut nouveau)
    ;; Appliquer la règle d'affichage
    (metal--python-appliquer-regle nouveau)
    ;; Créer le shell si besoin
    (unless (and buf (buffer-live-p buf))
      (run-python)
      (setq buf (python-shell-get-buffer)))
    ;; Repositionner/afficher
    (metal--python-afficher-ou-repositionner buf nouveau)
    (message "✅ Shell Python désormais %s."
             (if (eq nouveau 'bottom) "en bas" "à droite"))))

(defun aide-memoire-python ()
  (interactive)
  (find-file  "~/.emacs.d/AideMemoire-Python.pdf"))



;; (defun my/format-toolbar-button-icon (icon tooltip action)
;;   "Créer un bouton cliquable avec une icône colorée."
;;   (propertize (format " %s " icon)
;;               'mouse-face '(:background "#e0e0e0")
;;               'help-echo tooltip
;;               'keymap (let ((map (make-sparse-keymap)))
;;                         (define-key map [header-line mouse-1] action)
;;                         map)))














(use-package shackle
  :config
  (setq shackle-rules
        '(
          ;; Pour les résultats de consult
          ("\\*Consult.*\\*" :align below :size 0.4 :select t)

          ;; Pour les occur classiques aussi
          ("\\*Occur\\*" :align below :size 0.4 :select t)

          ;; Autres suggestions
          ("\\*Help\\*" :align below :size 0.3 :select t)
          ("\\*Warnings\\*" :align below :size 0.3 :select nil)
          ))
  (shackle-mode 1))


;; ===============================
;;  METAL-QUARTO - Mode Quarto
;; ===============================

(load (expand-file-name "metal-quarto.el" user-emacs-directory))


;; Calendrier


(load (expand-file-name "metal-calendrier.el" user-emacs-directory))
(load (expand-file-name "metal-pdf-ics.el" user-emacs-directory))


;; Calendrier Fin


;; ===============================
;;  METAL-DASHBOARD - Tableau de bord
;; ===============================

(load (expand-file-name "metal-dashboard.el" user-emacs-directory))


;; ===============================
;;  METAL-TREEMACS - Gestionnaire de fichiers
;;  (inclut gestion USB et compression ZIP)
;; ===============================

;; (load (expand-file-name "metal-treemacs.el" user-emacs-directory))

(require 'metal-securite)


;; (defun trace-save-hooks ()
;;   (message "before-save-hook triggered"))

;; (add-hook 'before-save-hook #'trace-save-hooks)



;;; Fonctions d'impression


;;; Metal-Emacs Print - Dialogue système natif avec couleurs
(use-package htmlize
  :ensure t)

(use-package deadgrep
  :if (executable-find "rg")
  :bind ("C-c g" . deadgrep))

(defun metal/print-buffer ()
  "Ouvre le dialogue d'impression système (avec couleurs pour le code)."
  (interactive)
  (let ((file (buffer-file-name)))
    (cond
     ;; PDF : ouvrir directement
     ((and file (string-suffix-p ".pdf" file t))
      (metal/open-print-dialog file))
     ;; Code/Texte : exporter en HTML pour conserver les couleurs
     (t
      (let* ((buffer-name (if file (file-name-nondirectory file) (buffer-name)))
             (html-file (expand-file-name (concat buffer-name ".html") temporary-file-directory)))
        (metal/htmlize-buffer-to-file html-file buffer-name)
        (metal/open-print-dialog html-file))))))

(defun metal/open-print-dialog (file)
  "Ouvre le dialogue d'impression système pour FILE."
  (cond
   ((eq system-type 'darwin)
    (shell-command (format "open %s" (shell-quote-argument file)))
    (run-at-time 0.5 nil 
      (lambda () (shell-command "osascript -e 'tell application \"System Events\" to keystroke \"p\" using command down'"))))
   ((eq system-type 'windows-nt)
    (shell-command (format "start \"\" \"%s\"" file)))
   (t
    (shell-command (format "xdg-open %s" (shell-quote-argument file))))))

(defun metal/htmlize-buffer-to-file (file title)
  "Exporte le buffer en HTML avec couleurs et TITLE comme nom."
  (let ((html-buffer (htmlize-buffer)))
    (with-current-buffer html-buffer
      ;; Ajouter CSS pour cacher l'URL dans le pied de page à l'impression
      (goto-char (point-min))
      (when (re-search-forward "</head>" nil t)
        (replace-match "<style>@page { margin: 1cm; } @media print { footer, .url { display: none; } }</style></head>"))
      ;; Remplacer le titre
      (goto-char (point-min))
      (when (re-search-forward "<title>\\(.*\\)</title>" nil t)
        (replace-match (format "<title>%s</title>" title)))
      (write-file file))
    (kill-buffer html-buffer)))

;;; Remplacer le menu Print sous File
(with-eval-after-load 'menu-bar
  (define-key global-map [menu-bar file print] 
    '(menu-item "Imprimer..." metal/print-buffer :keys "C-c p p")))

;;; Raccourci
(global-set-key (kbd "C-c p p") #'metal/print-buffer)

;; Rendre la fenêtre visible avec tout chargé et afficher le dashboard
(add-hook 'prog-mode-hook
          (lambda ()
            (auto-fill-mode 1)
            (setq comment-auto-fill-only-comments t)
            (setq comment-multi-line t)
            (setq fill-column 79)
            (setq comment-column 0)))

;; Forcer le dashboard après un court délai (après que tout soit chargé)
(run-with-idle-timer
 0.1 nil
 (lambda ()
   (when (fboundp 'metal-dashboard-open)
     (let ((dash-buf (metal-dashboard-open)))
       (when dash-buf
         ;; Trouver la fenêtre qui n'est pas treemacs
         (catch 'done
           (dolist (win (window-list))
             (unless (string-match-p "Treemacs" (buffer-name (window-buffer win)))
               (select-window win)
               (switch-to-buffer dash-buf)
               (throw 'done nil)))))))))

;; Préparation d'une distribution MetalEmacs (déplacé dans metal-distribution.el)
(require 'metal-distribution)

(require 'metal-capture)


(with-eval-after-load 'markdown-mode
  (define-key markdown-mode-map (kbd "<f6>") #'markdown-table-align))

(defun metal-text-scale-in-mouse-buffer (fn)
  "Applique une fonction text-scale dans le buffer sous la souris."
  (let ((win (window-at (cadr (mouse-position))
                        (cddr (mouse-position))
                        (car (mouse-position)))))
    (when win
      (with-selected-window win
        (funcall fn 1)))))

(defun metal-text-scale-increase-mouse ()
  (interactive)
  (metal-text-scale-in-mouse-buffer #'text-scale-increase))

(defun metal-text-scale-decrease-mouse ()
  (interactive)
  (metal-text-scale-in-mouse-buffer #'text-scale-decrease))

(defun metal-text-scale-reset-all ()
  "Remet tous les buffers à la taille définie au dashboard."
  (interactive)
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and (boundp 'text-scale-mode) text-scale-mode)
        (text-scale-set 0)))))

;; Faire que les buffers transitoires apparaissent en side-window en bas.
;; NOTE : *compilation* est volontairement EXCLU de cette liste — il est
;; routé vers la fenêtre d'édition principale (en haut, à côté de *scratch*)
;; par la règle qui suit.  Le motif side-window le renvoyait sinon dans la
;; fenêtre basse, où il se greffait en onglet à côté du *Tableau-de-bord*.

;; NOTE : ces tampons-ci sont nommés par Emacs lui-même (ou par
;; metal-quarto.el) et ne peuvent donc pas rejoindre le nommage
;; « *Metal Console: … » de la règle unifiée plus bas.  Ils gardent leur
;; entrée propre, volontairement SANS `dedicated' : *Warnings* et
;; *Backtrace* surgissent de façon imprévisible, et une fenêtre qui
;; s'évanouit sous les yeux gêne plus qu'elle n'aide en diagnostic.
;; (Faire passer *Quarto Render* par `metal-console-lancer' dans
;; metal-quarto.el le ferait basculer sous la règle unifiée.)
(setq display-buffer-alist
      (append display-buffer-alist
              '(("\\`\\*\\(Quarto Render\\|Compile-Log\\|Warnings\\|Backtrace\\|Async Shell Command\\)\\*\\'"
                 (display-buffer-in-side-window)
                 (side . bottom)
                 (window-height . 0.30)
                 (slot . 0)))))

;; Routage de *compilation* vers la fenêtre principale (haut).
;;
;; Les installations de l'Assistant passent par `compile' → `compilation-start'
;; → `display-buffer'.  Sans règle dédiée, le buffer atterrit dans la fenêtre
;; basse (celle du *Tableau-de-bord*), où `global-tab-line-mode' lui colle un
;; onglet à côté du dashboard.  On veut au contraire qu'il s'ouvre dans la
;; grande fenêtre d'édition du haut, comme un onglet frère de *scratch*.
;;
;; `metal/fenetre-principale-p' identifie cette fenêtre : non latérale
;; (pas de paramètre `window-side'), non dédiée, et n'affichant pas un buffer
;; « spécial » persistant du bas (dashboard, notes, compilation elle-même).
;; `display-buffer-use-some-window' s'en sert pour réutiliser cette fenêtre
;; plutôt que d'en créer une nouvelle.
(defun metal/fenetre-principale-p (win)
  "Retourne non-nil si WIN est la fenêtre d'édition principale (haut).
Exclut les side-windows, les fenêtres dédiées et celles affichant les
buffers persistants du bas (dashboard / notes)."
  (and (not (window-parameter win 'window-side))
       (not (window-dedicated-p win))
       (let ((nom (buffer-name (window-buffer win))))
         (not (string-match-p
               "\\`\\*\\(Tableau-de-bord\\|Notes rapides\\|compilation\\)\\*"
               nom)))))

(defun metal/afficher-compilation-en-haut (buffer alist)
  "Affiche BUFFER (*compilation*) dans la fenêtre d'édition principale.
Réutilise d'abord une fenêtre déjà occupée par ce buffer, sinon choisit la
fenêtre principale via `metal/fenetre-principale-p'."
  (or (display-buffer-reuse-window buffer alist)
      (let ((win (catch 'trouve
                   (dolist (w (window-list nil 'no-minibuffer))
                     (when (metal/fenetre-principale-p w)
                       (throw 'trouve w))))))
        (when win
          (window--display-buffer buffer win 'reuse alist)))))

(add-to-list 'display-buffer-alist
             '("\\`\\*compilation\\*\\'"
               (metal/afficher-compilation-en-haut)))

;; Routage de l'Assistant vers la fenêtre du haut — Windows seulement.
;;
;; Symptôme : à la PREMIÈRE ouverture de l'Assistant seulement, le tampon
;; atterrit dans la fenêtre du bas ; les ouvertures suivantes sont
;; correctes.  L'asymétrie livre la cause : au premier appel le tampon
;; n'existe pas encore, `display-buffer-reuse-window' n'a donc rien à
;; réutiliser et le choix retombe sur une fenêtre « disponible » — celle
;; du bas, la fenêtre du haut étant la fenêtre sélectionnée.  Aux appels
;; suivants, la fenêtre où le tampon vit déjà est réutilisée : le bon
;; placement observé ensuite n'est qu'un effet de mémoire, pas une règle.
;;
;; `metal/fenetre-principale-p' (ci-dessus) ne convient PAS ici : elle
;; exclut les fenêtres affichant *Tableau-de-bord*, or c'est justement la
;; fenêtre du haut dans la disposition courante.  Elle ne trouverait
;; aucune cible et laisserait le comportement par défaut reprendre la
;; main.  D'où une sélection purement géométrique : la fenêtre non
;; latérale et non dédiée dont le bord supérieur est le plus haut.
;;
;; La règle est ajoutée en TÊTE (`add-to-list' sans le t final) : shackle
;; s'insère dans `display-buffer-alist' via `shackle-mode' plus haut dans
;; ce fichier, et `display-buffer' s'arrête à la première correspondance.
(defun metal/fenetre-du-haut ()
  "Retourne la fenêtre non latérale la plus haute du frame courant.
Contrairement à `metal/fenetre-principale-p', ne tient aucun compte du
tampon affiché : seule la géométrie décide."
  (let ((min-haut most-positive-fixnum)
        meilleure)
    (dolist (w (window-list nil 'no-minibuffer))
      (unless (or (window-parameter w 'window-side)
                  (window-dedicated-p w))
        (let ((haut (nth 1 (window-edges w))))
          (when (< haut min-haut)
            (setq min-haut haut
                  meilleure w)))))
    meilleure))

(defun metal/afficher-assistant-en-haut (buffer alist)
  "Affiche BUFFER dans la fenêtre du haut.
Réutilise d'abord une fenêtre montrant déjà BUFFER, sinon vise la fenêtre
retournée par `metal/fenetre-du-haut'.  Retourne nil si aucune fenêtre ne
convient, ce qui laisse `display-buffer' poursuivre avec ses actions par
défaut."
  (or (display-buffer-reuse-window buffer alist)
      (let ((win (metal/fenetre-du-haut)))
        (when win
          (window--display-buffer buffer win 'reuse alist)))))

(when (eq system-type 'windows-nt)
  (add-to-list 'display-buffer-alist
               '("\\`\\*MetalEmacs Assistant\\*\\'"
                 (metal/afficher-assistant-en-haut))))

;; Consoles MetalEmacs — RÈGLE UNIQUE.
;;
;; Elle ne repose pas sur une énumération de motifs à rallonge, mais sur
;; le nommage produit par `metal-console-nom' (metal-deps.el) : tout
;; tampon recevant la sortie d'un installateur ou d'un script externe
;; s'appelle « *Metal Console: … ».  Un installateur ajouté plus tard en
;; hérite sans qu'il faille revenir ici.
;;
;; `dedicated . t' est le point décisif.  Une side-window est déjà
;; dédiée, mais FAIBLEMENT (valeur `side'), ce qui n'entraîne pas la
;; suppression de la fenêtre à la mort du tampon.  La dédicace forte le
;; fait — et couvre toutes les voies de fermeture : le × de la tab-line,
;; C-x k, et la sentinelle de fin d'installateur.
;;
;; `slot' distinct de 0 : une fenêtre fortement dédiée n'accepte pas un
;; second tampon.  Sans slot propre, une console et un *Warnings*
;; simultanés se disputeraient la même fenêtre.
;;
;; APPEND (le `t' final) : la règle est ajoutée en QUEUE de
;; `display-buffer-alist'.  `display-buffer' s'arrête à la première
;; correspondance ; placée en tête, cette règle coifferait le routage de
;; *compilation* vers la fenêtre du haut.
(add-to-list 'display-buffer-alist
             '("\\`\\*Metal Console: "
               (display-buffer-in-side-window)
               (side . bottom)
               (window-height . 0.30)
               (slot . 1)
               (dedicated . t))
             t)

(global-set-key (kbd "C-+") 'metal-text-scale-increase-mouse)
(global-set-key (kbd "C-=") 'metal-text-scale-increase-mouse)
(global-set-key (kbd "C--") 'metal-text-scale-decrease-mouse)
(global-set-key (kbd "C-0") 'metal-text-scale-reset-all)
(global-set-key (kbd "C-<tab>") #'metal-inserer-tabulation)

;; Chargement des modules d'interface.  metal-toolbar doit venir en premier
;; (les autres en dépendent).  Chaque require est isolé : si un module
;; échoue (ex. dépendance native absente), on journalise l'erreur mais on
;; continue à charger les suivants — un seul module défaillant ne doit
;; jamais empêcher le reste de MetalEmacs (dont metal-git) de se charger.
(require 'metal-toolbar)   ; en premier — prérequis des autres barres
(dolist (mod '(metal-quarto metal-pdf metal-git))
  (condition-case err
      (require mod)
    (error
     (message "MetalEmacs : échec du chargement de %s — %s"
              mod (error-message-string err)))))

(condition-case err
    (require 'metal-agent)
  (error (message "MetalEmacs : échec du chargement de metal-agent — %s"
                  (error-message-string err))))

;; Comparer deux documents dans le frame de révision de l'agent
;; (mêmes boutons ⬅️ ➡️ ✅ ↩️ Terminer / Annuler).
(autoload 'metal-comparer-documents "metal-revision"
  "Comparer deux fichiers dans le frame de révision MetalEmacs." t)
(autoload 'metal-comparer-tampons "metal-revision"
  "Comparer deux tampons dans le frame de révision MetalEmacs." t)

;; Recharger les préférences APRÈS le chargement des modules.  Les valeurs
;; sauvegardées qui concernent des `defcustom' définis dans les modules
;; (p. ex. `metal-toolbar-emoji-size-offset') doivent être appliquées une fois ces
;; defcustom évalués, sinon le `defcustom' réinitialise la variable à son
;; défaut et le réglage utilisateur est perdu.  Le premier chargement (au
;; début) sert aux réglages utilisés tôt (police, géométrie) ; ce second
;; chargement, idempotent, garantit la pérennité des réglages liés aux modules.
(metal-prefs-load-all)

;; Réappliquer la taille des icônes Treemacs avec la valeur fraîchement
;; rechargée (le `treemacs-resize-icons' du :config a utilisé la valeur par
;; défaut, avant que les prefs ne soient relues ici).  On neutralise
;; temporairement le conseil de sauvegarde pour ne pas réécrire metal-prefs
;; à chaque démarrage (l'appel ne fait qu'appliquer, pas enregistrer).
(with-eval-after-load 'treemacs
  (when (and (boundp 'metal-treemacs-icon-size)
             (fboundp 'treemacs-resize-icons))
    (let ((inhibit-message t))
      (ignore-errors
        (advice-remove 'treemacs-resize-icons #'metal-treemacs--save-icon-size))
      (treemacs-resize-icons metal-treemacs-icon-size)
      (when (fboundp 'metal-treemacs--save-icon-size)
        (advice-add 'treemacs-resize-icons :after #'metal-treemacs--save-icon-size)))))

;; ------------------------------------------------------------
;; Densité des lignes de Treemacs
;; ------------------------------------------------------------
;; La hauteur des lignes de Treemacs est imposée surtout par la taille des
;; icônes (`metal-treemacs-icon-size', appliquée via `treemacs-resize-icons').
;; On supprime en plus tout espacement inter-ligne dans le buffer Treemacs
;; pour resserrer l'affichage au maximum permis par les icônes.
;;
;; Variable réglable : `metal-treemacs-line-spacing' (nil ou 0 = le plus
;; serré ; un entier positif ajoute des pixels entre les lignes).
(defcustom metal-treemacs-line-spacing 0
  "Espacement inter-ligne (en pixels) dans le buffer Treemacs.
0 ou nil = lignes au plus serré (hauteur imposée par les icônes).
Un entier positif ajoute de l'espace vertical entre les lignes."
  :type '(choice (const :tag "Aucun" nil) integer)
  :group 'metal)

(defun metal-treemacs--appliquer-line-spacing ()
  "Appliquer `metal-treemacs-line-spacing' au buffer Treemacs courant."
  (setq-local line-spacing metal-treemacs-line-spacing))

(add-hook 'treemacs-mode-hook #'metal-treemacs--appliquer-line-spacing)

;; Appliquer immédiatement aux buffers Treemacs déjà ouverts (rechargement
;; de la config sans redémarrage).
(dolist (buf (buffer-list))
  (with-current-buffer buf
    (when (derived-mode-p 'treemacs-mode)
      (metal-treemacs--appliquer-line-spacing))))



;; ------------------------------------------------------------
;; Largeur de Treemacs proportionnelle à celle du frame
;; ------------------------------------------------------------
;; Quand le frame change de taille (double-clic dans la barre de titre,
;; bouton vert, bord glissé), Treemacs garde la même fraction de la largeur.
;; Si l'utilisateur déplace lui-même le séparateur, la nouvelle fraction est
;; retenue.

(defvar metal-treemacs--fraction nil
  "Fraction de la largeur du frame occupée par Treemacs.")
(defvar metal-treemacs--largeur-frame nil
  "Largeur du frame (en colonnes) au dernier ajustement.")
(defvar metal-treemacs--minuterie-ajuster nil
  "Minuterie de l'ajustement en attente.")

(defconst metal-treemacs-largeur-min 18
  "Largeur minimale de Treemacs (en colonnes) après un ajustement.")

(defun metal-treemacs--fenetre (frame)
  "Retourne la fenêtre Treemacs de FRAME, ou nil."
  (seq-find (lambda (w)
              (eq (buffer-local-value 'major-mode (window-buffer w))
                  'treemacs-mode))
            (window-list frame 'no-minibuffer)))

(defun metal-treemacs--fixer-largeur (fenetre largeur)
  "Donne à FENETRE la largeur LARGEUR (en colonnes), même verrouillée."
  (let ((delta (- (max largeur metal-treemacs-largeur-min)
                  (window-width fenetre))))
    (unless (zerop delta)
      (window-preserve-size fenetre t nil)
      (ignore-errors (window-resize fenetre delta t t))
      (window-preserve-size fenetre t t))))

(defun metal-treemacs--ajuster (frame)
  "Ajuste la largeur de Treemacs à celle de FRAME."
  (setq metal-treemacs--minuterie-ajuster nil)
  (when-let* ((_ (frame-live-p frame))
              (fen (metal-treemacs--fenetre frame)))
    (let* ((largeur-frame (frame-width frame))
           (largeur (window-width fen))
           (prevue (and metal-treemacs--fraction
                        (max metal-treemacs-largeur-min
                             (round (* metal-treemacs--fraction
                                       largeur-frame))))))
      (cond
       ;; Déjà à la bonne largeur
       ((eql largeur prevue))
       ;; Le frame a changé de largeur : suivre
       ((and prevue (/= largeur-frame metal-treemacs--largeur-frame))
        (metal-treemacs--fixer-largeur fen prevue))
       ;; Seul Treemacs a changé : retenir la nouvelle fraction
       (t (setq metal-treemacs--fraction
                (/ (float largeur) largeur-frame))))
      (setq metal-treemacs--largeur-frame largeur-frame))))

(defun metal-treemacs--demander-ajustement (frame)
  "Ajuste Treemacs dans FRAME dès que les changements de taille sont finis."
  (when (metal-treemacs--fenetre frame)
    (when (timerp metal-treemacs--minuterie-ajuster)
      (cancel-timer metal-treemacs--minuterie-ajuster))
    (setq metal-treemacs--minuterie-ajuster
          (run-at-time 0.1 nil #'metal-treemacs--ajuster frame))))

(defun metal-treemacs--activer-ajustement ()
  "Active l'ajustement, en partant de la largeur sauvegardée."
  (when-let* ((fen (metal-treemacs--fenetre (selected-frame))))
    (when (bound-and-true-p metal-treemacs-width)
      (metal-treemacs--fixer-largeur fen metal-treemacs-width))
    (metal-treemacs--ajuster (selected-frame)))
  (add-hook 'window-size-change-functions
            #'metal-treemacs--demander-ajustement))

;; Seulement quand le démarrage est fini : pendant celui-ci, le frame change
;; plusieurs fois de taille et la largeur sauvegardée serait faussée.
(run-with-idle-timer 2 nil #'metal-treemacs--activer-ajustement)


;;; Intégration de metal-secretaire dans MetalEmacs -*- lexical-binding: t; -*-
;;

;; Module secrétaire d'assemblée — personnel, chargé seulement s'il est présent.
(when (require 'metal-secretaire nil t)
  ;; Répertoire de travail des séances (optionnel).
  (setq metal-secretaire-repertoire
        (expand-file-name "secretaire/" user-emacs-directory))
  ;; Raccourcis (préfixe « C-c é » pour éviter les collisions Org).
  (define-key global-map (kbd "C-c é c") #'metal-secretaire-configurer-cle)
  (define-key global-map (kbd "C-c é e") #'metal-secretaire-enregistrer)
  (define-key global-map (kbd "C-c é t") #'metal-secretaire-transcrire)
  (define-key global-map (kbd "C-c é p") #'metal-secretaire-rediger-pv)
  (define-key global-map (kbd "C-c é r") #'metal-secretaire-renommer-intervenant)
  (define-key global-map (kbd "C-c é k") #'metal-secretaire-interrompre)
  (define-key global-map (kbd "C-c é b") #'metal-secretaire-toggle-active))

;; Toujours poser les questions dans le minibuffer, jamais en boîte de dialogue
(setq use-dialog-box nil)

;; Recharger tout seul un buffer non modifié quand son fichier change sur le disque
(global-auto-revert-mode 1)

(setq flymake-start-on-save-buffer nil)

;; Un seul serveur : si une autre instance d'Emacs tourne déjà, ne pas
;; tenter d'en démarrer un second (deux instances qui éditent le même
;; fichier, c'est aussi une source de questions « changed on disk »).
(require 'server)
(unless (server-running-p)
  (server-start))

(load (expand-file-name "metal-diagnostic-gel.el" user-emacs-directory) t)

;; Message de démarrage avec info MetalEmacs
(message "init.el chargé - MetalEmacs v1.1 actif (C-c m a = Assistant, C-c m d = Diagnostic)")

