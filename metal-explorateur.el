;;; metal-treemacs.el --- Configuration Treemacs pour MetalEmacs -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.1

;;; Commentaires:
;; Ce module gère la configuration Treemacs pour MetalEmacs :
;; - Apparence style Finder (lignes alternées)
;; - Gestion des volumes : clés USB et partages réseau (montage/démontage)
;; - Ouverture automatique au démarrage
;; - Raccourcis clavier
;; - Polices harmonisées avec le reste de l'interface

;;; Code:

(require 'cl-lib)
(require 'seq)

;;; ═══════════════════════════════════════════════════════════════════
;;; Configuration de base Treemacs
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-treemacs-width 35
  "Largeur courante de Treemacs (persistée dans metal-prefs.el).
Modifiée automatiquement quand l'utilisateur redimensionne manuellement.")

(defvar metal-treemacs-icones-taille 20
  "Taille des icônes PNG natives de Treemacs, en pixels.
Persistée dans metal-prefs.el.  Appliquée via `treemacs-resize-icons'.
Réglable à la volée par `M-x treemacs-resize-icons' (un conseil ci-après
sauvegarde alors la nouvelle valeur).")

;;; ── Repli des dossiers à enfant unique ──────────────────────────────
;; Treemacs peut regrouper sur une seule ligne les dossiers qui n'ont
;; qu'un enfant (« 01 - LNG-Cours/LNG-3101-A2026 »).  Désactivé par
;; défaut : chaque dossier a sa propre ligne.  Ce mécanisme exige
;; un interpréteur Python 3 : sans lui, Treemacs signale une erreur à
;; chaque rafraîchissement, d'où la désactivation automatique.

(defvar metal-treemacs-collapse-dirs 0
  "Profondeur maximale de repli des dossiers à enfant unique.
0 (défaut) désactive le repli.  Une valeur positive n'a d'effet que si un
interpréteur Python 3 est trouvé par `metal-treemacs--python3'.")

(defvar metal-treemacs-python-executable nil
  "Chemin explicite d'un interpréteur Python 3, ou nil pour détection auto.
À renseigner si la détection automatique échoue, par exemple pour
pointer l'interpréteur d'un environnement Conda précis.")

(defun metal-treemacs--python3-p (exe)
  "Retourne non-nil si EXE est un interpréteur Python 3 fonctionnel."
  (and exe
       (file-executable-p exe)
       (string-match-p "\\`Python 3"
                       (shell-command-to-string
                        (concat (shell-quote-argument exe) " --version 2>&1")))))

(defun metal-treemacs--python3 ()
  "Retourne le chemin d'un interpréteur Python 3 utilisable, ou nil.
Essaie dans l'ordre : `metal-treemacs-python-executable', l'interpréteur
Python courant (`python-shell-interpreter', suivi de l'environnement
Conda actif), puis « python3 » et « python » dans le PATH."
  (seq-some (lambda (candidat)
              (let ((exe (if (file-name-absolute-p candidat)
                             candidat
                           (executable-find candidat))))
                (and (metal-treemacs--python3-p exe) exe)))
            (delq nil (list metal-treemacs-python-executable
                            (bound-and-true-p python-shell-interpreter)
                            "python3"
                            "python"))))

(defun metal-treemacs-configurer-repli ()
  "Activer le repli des dossiers si un interpréteur Python 3 est disponible.
Sinon désactiver proprement le repli.  Appelable interactivement après
un changement d'environnement Python."
  (interactive)
  (let ((python (and (> metal-treemacs-collapse-dirs 0)
                     (metal-treemacs--python3))))
    (setq treemacs-python-executable python
          treemacs-collapse-dirs (if python metal-treemacs-collapse-dirs 0))
    (when (called-interactively-p 'interactive)
      (message (if python
                   (format "Repli Treemacs actif (profondeur %d) — %s"
                           treemacs-collapse-dirs python)
                 "Repli Treemacs désactivé : aucun interpréteur Python 3 trouvé")))
    (when (and python
               (fboundp 'treemacs-get-local-window)
               (treemacs-get-local-window))
      (treemacs-refresh))
    python))

(use-package treemacs
  :straight t
  :defer t
  :config
  ;; --- Apparence Finder-like ---
  (setq treemacs-space-between-root-nodes t
        treemacs-indentation 2
        treemacs-indentation-string " "
        treemacs-width metal-treemacs-width
        treemacs-width-is-initially-locked t
        treemacs-text-scale (if (memq system-type '(gnu/linux windows-nt)) 1 0)
        treemacs-collapse-dirs metal-treemacs-collapse-dirs
        treemacs-display-in-side-window t
        treemacs-position 'left
        treemacs-no-png-images nil
        treemacs-is-never-other-window t)
  (treemacs-git-mode -1)
  ;; Valider la disponibilité de Python 3 : le repli est désactivé sinon.
  (metal-treemacs-configurer-repli)
  ;; --- Taille des icônes PNG natives ---
  ;; Appliquer la taille persistée et la maintenir à jour quand l'utilisateur
  ;; règle via `M-x treemacs-resize-icons'.
  (treemacs-resize-icons metal-treemacs-icones-taille)
  (defun metal-treemacs--save-icon-size (size &rest _)
    "Mémoriser et persister la taille d'icône SIZE choisie par l'utilisateur."
    (setq metal-treemacs-icones-taille size)
    (when (fboundp 'metal-prefs-save)
      (metal-prefs-save)))
  (advice-add 'treemacs-resize-icons :after #'metal-treemacs--save-icon-size)
  ;; --- Bordure douce et épaisse (facilite le drag) ---
  ;; Séparateurs à droite (épais, pour le glisser) et en bas (entre deux
  ;; fenêtres empilées : filet net sous la mode-line de la fenêtre du haut).
  (setq window-divider-default-right-width 6
        window-divider-default-bottom-width 3
        window-divider-default-places t)
  (window-divider-mode 1)
  ;; Couleurs du séparateur : fixées par `metal-apparence' selon le thème
  ;; (teinte du panneau + filet d'un pixel).

  ;; --- Persistance de la largeur ---
  ;; Treemacs gère lui-même le verrouillage via `t w`.
  ;; On se contente de persister la largeur entre les sessions.

  (defun metal-treemacs--save-width ()
    "Sauvegarde la largeur courante de Treemacs dans metal-prefs."
    (when-let* ((tw (treemacs-get-local-window)))
      (let ((new-width (window-width tw)))
        (setq metal-treemacs-width new-width
              treemacs-width new-width)
        (when (fboundp 'metal-prefs-save)
          (metal-prefs-save)))))

  ;; Sauvegarder après un redimensionnement via treemacs-set-width (touche w)
  (advice-add 'treemacs-set-width :after
              (lambda (&rest _) (metal-treemacs--save-width)))

  ;; Sauvegarder périodiquement quand la largeur a changé
  (defvar metal-treemacs--last-saved-width metal-treemacs-width
    "Dernière largeur sauvegardée, pour éviter les écritures inutiles.")

  (defun metal-treemacs--maybe-save-width ()
    "Sauvegarde la largeur si elle a changé depuis la dernière sauvegarde."
    (when-let* ((tw (treemacs-get-local-window)))
      (let ((current-width (window-width tw)))
        (unless (= current-width metal-treemacs--last-saved-width)
          (setq metal-treemacs--last-saved-width current-width)
          (metal-treemacs--save-width)))))

  (run-with-idle-timer 3 t #'metal-treemacs--maybe-save-width))

;;; ═══════════════════════════════════════════════════════════════════
;;; Thème et rafraîchissement
;;; ═══════════════════════════════════════════════════════════════════

;;; ═══════════════════════════════════════════════════════════════════
;;; Icônes : thème natif « Default » de Treemacs (PNG intégrés)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; MetalEmacs n'utilise plus nerd-icons.  Treemacs s'appuie sur son thème
;; natif « Default » (images PNG incluses dans le paquet treemacs), activé
;; via `treemacs-no-png-images nil' dans le bloc `use-package treemacs'
;; ci-dessus.  La taille des icônes est réglée par `treemacs-resize-icons'
;; (variable `metal-treemacs-icones-taille', persistée).  Aucune police ni
;; paquet externe n'est requis.


(with-eval-after-load 'treemacs
  ;; Rafraîchissement automatique après certaines opérations
  (add-hook 'treemacs-delete-file-functions 
            (lambda (&rest _) (treemacs-refresh)))
  (add-hook 'treemacs-delete-project-functions 
            (lambda (&rest _) (treemacs-refresh)))
  
  ;; Rafraîchissement après changement de root
  (advice-add 'treemacs-select-directory :after 
              (lambda (&rest _) (treemacs-refresh))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Lignes alternées style Finder
;;; ═══════════════════════════════════════════════════════════════════

(defface metal-treemacs-stripe-face
  '((t :background "#F5F5F7" :extend t))
  "Face pour les lignes impaires dans Treemacs."
  :group 'treemacs)

;; Alias pour compatibilité
(defface treemacs-stripe-face
  '((t :background "#F5F5F7" :extend t))
  "Face pour les lignes impaires dans Treemacs (alias)."
  :group 'treemacs)

(defcustom metal-treemacs-bandes nil
  "Si non nil, alterner la couleur de fond des lignes de l'explorateur.
Désactivé par défaut : le panneau est teinté par `metal-apparence'."
  :type 'boolean
  :group 'treemacs)

(defun metal-treemacs--stripe-rows ()
  "Ajoute une couleur de fond alternée dans Treemacs (si activé)."
  (metal-treemacs--clear-stripes)
  (when metal-treemacs-bandes
  (save-excursion
    (goto-char (point-min))
    (let ((line-num 0))
      (while (not (eobp))
        (when (cl-oddp line-num)
          (let ((ov (make-overlay (line-beginning-position) 
                                   (line-end-position))))
            (overlay-put ov 'face 'metal-treemacs-stripe-face)
            (overlay-put ov 'metal-treemacs-stripe t)
            (overlay-put ov 'priority -50)
            (overlay-put ov 'after-string 
                         (propertize " " 'display 
                                     '(space :align-to right-fringe)
                                     'face 'metal-treemacs-stripe-face))))
        (setq line-num (1+ line-num))
        (forward-line 1))))))

;; Alias pour compatibilité avec l'ancien nom
(defalias 'my/treemacs-stripe-rows 'metal-treemacs--stripe-rows)

(defun metal-treemacs--clear-stripes ()
  "Supprime les overlays de bandes."
  (remove-overlays (point-min) (point-max) 'metal-treemacs-stripe t)
  ;; Aussi nettoyer l'ancien format
  (remove-overlays (point-min) (point-max) 'treemacs-stripe t))

;; Alias pour compatibilité
(defalias 'my/treemacs-clear-stripes 'metal-treemacs--clear-stripes)

(defun metal-treemacs--refresh-stripes ()
  "Rafraîchit les bandes alternées."
  (when (eq major-mode 'treemacs-mode)
    (metal-treemacs--clear-stripes)
    (metal-treemacs--stripe-rows)))

;; Alias pour compatibilité
(defalias 'my/treemacs-refresh-stripes 'metal-treemacs--refresh-stripes)

;;; ── Recalcul des bandes après un redessin ───────────────────────────
;; Treemacs efface et réécrit tout son tampon dès qu'un projet est ajouté
;; ou retiré (« v » et « V »), et les recouvrements disparaissent avec le
;; texte qui les portait.  Les conseils posés plus bas sur `treemacs-refresh'
;; et consorts ne suffisent pas : dans le trajet de « v », le tampon est
;; redessiné APRÈS eux, par le minuteur d'annotations différées puis par
;; `treemacs-goto-node'.  On raccroche donc le recalcul à la modification du
;; tampon elle-même, ce qui couvre tous les trajets, présents et à venir.
;;
;; Le recalcul ne touche qu'aux recouvrements, jamais au texte : il ne peut
;; pas se déclencher lui-même.  Le minuteur regroupe les modifications d'un
;; même redessin en un seul calcul.

(defvar metal-treemacs--stripe-timer nil
  "Minuteur de regroupement du recalcul des bandes alternées.")

(defun metal-treemacs--restripe-tous-tampons ()
  "Recalculer les bandes dans tous les tampons Treemacs vivants."
  (setq metal-treemacs--stripe-timer nil)
  (dolist (buf (buffer-list))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (when (eq major-mode 'treemacs-mode)
          (metal-treemacs--refresh-stripes))))))

(defun metal-treemacs--planifier-bandes (&rest _)
  "Reprogrammer le recalcul des bandes après une modification du tampon.
Destinée à `after-change-functions', d'où les arguments ignorés."
  (when (eq major-mode 'treemacs-mode)
    (when (timerp metal-treemacs--stripe-timer)
      (cancel-timer metal-treemacs--stripe-timer))
    (setq metal-treemacs--stripe-timer
          (run-with-idle-timer 0.1 nil #'metal-treemacs--restripe-tous-tampons))))


(with-eval-after-load 'treemacs
  (add-hook 'treemacs-mode-hook
            (lambda ()
              (run-with-idle-timer 0.5 nil
                                   (lambda ()
                                     (when (treemacs-get-local-buffer)
                                       (with-current-buffer (treemacs-get-local-buffer)
                                         (metal-treemacs--stripe-rows)))))))
  (add-hook 'treemacs-mode-hook
            (lambda ()
              (add-hook 'after-change-functions
                        #'metal-treemacs--planifier-bandes nil t)))
  (add-hook 'treemacs-mode-hook (lambda () (setq-local indicate-empty-lines nil)))
  (add-hook 'treemacs-mode-hook
            (lambda ()
              (setq-local line-spacing
                          (round (* (metal-font-height) 0.04)))))
  ;; Troncature des noms trop longs.
  ;;
  ;; Sans cela, un nom de fichier plus large que la colonne se poursuit sur
  ;; une deuxième ligne, au ras de la marge gauche — ce qui casse
  ;; l'alignement des icônes et décale les bandes alternées.  Treemacs s'en
  ;; remet aux valeurs par défaut d'Emacs, insuffisantes ici : un
  ;; `visual-line-mode' global, ou un `truncate-partial-width-windows' mis
  ;; à nil ailleurs dans la configuration, l'emportent sur elles.
  ;;
  ;; Profondeur 90 pour passer APRÈS les autres hooks : un mode activé plus
  ;; tôt rétablirait sinon l'enroulement.
  (add-hook 'treemacs-mode-hook
            (lambda ()
              (setq-local truncate-lines t)
              (setq-local truncate-partial-width-windows nil)
              (setq-local word-wrap nil)
              (when (bound-and-true-p visual-line-mode)
                (visual-line-mode -1)))
            90)
  (advice-add 'treemacs-refresh :after #'metal-treemacs--refresh-stripes)
  (advice-add 'treemacs-collapse-parent-node :after #'metal-treemacs--refresh-stripes)
  (advice-add 'treemacs-toggle-node :after #'metal-treemacs--refresh-stripes))


;;; ═══════════════════════════════════════════════════════════════════
;;; Correctif : annotations différées sur nœuds périmés
;;; ═══════════════════════════════════════════════════════════════════

;; Treemacs arme un minuteur de 0,5 s à chaque rendu de répertoire, dans
;; `treemacs--create-buttons' (treemacs-rendering.el).  Ce minuteur est
;; programmé inconditionnellement, hors du `pcase treemacs--git-mode' qui
;; le précède : le désactiver par `(treemacs-git-mode -1)' n'y change rien.
;;
;; Le premier argument est une position de bouton, capturée au moment du
;; rendu.  Si l'arbre est redessiné dans le demi-seconde qui suit, la
;; position devient périmée : `treemacs-button-get' renvoie nil, et le
;; `(1+ (treemacs-button-get btn :depth))' de
;; `treemacs--apply-annotations-deferred' signale
;;   (wrong-type-argument number-or-marker-p nil)
;;
;; La fonction vérifie déjà que le tampon est vivant, mais jamais que le
;; bouton l'est encore.  On complète la vérification.  L'annotation sautée
;; est sans conséquence : elle est recalculée au rendu suivant, et
;; `treemacs-git-mode' étant désactivé ici, la table transmise est vide.

(with-eval-after-load 'treemacs
  (define-advice treemacs--apply-annotations-deferred
      (:around (fn btn path buffer git-future) metal-ignorer-noeuds-perimes)
    "Ne rien faire si BTN ne désigne plus un nœud vivant de BUFFER."
    (when (and (buffer-live-p buffer)
               (integer-or-marker-p btn)
               (with-current-buffer buffer
                 (and (<= (point-min) btn (point-max))
                      (numberp (treemacs-button-get btn :depth)))))
      (funcall fn btn path buffer git-future))))


(defun metal-treemacs--update-line-spacing ()
  "Met à jour le line-spacing de Treemacs selon la taille de police courante."
  (when-let* ((buf (treemacs-get-local-buffer)))
    (with-current-buffer buf
      (setq-local line-spacing
                  (round (* (metal-font-height) 0.04))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Polices harmonisées
;;; ═══════════════════════════════════════════════════════════════════

(with-eval-after-load 'treemacs
  ;; Uniformiser toutes les polices Treemacs avec le reste de l'interface
  (let ((font-height (if (fboundp 'metal-font-height)
                         (metal-font-height)
                       120))
        ;; Police d'interface (proportionnelle), comme dans `metal-setup-fonts'
        (mono-font (cond
                    ((eq system-type 'darwin) "Helvetica Neue")
                    ((eq system-type 'windows-nt) "Segoe UI")
                    (t "Sans Serif"))))
    (dolist (face '(treemacs-root-face
                    treemacs-git-unmodified-face
                    treemacs-root-unreadable-face
                    treemacs-root-remote-face
                    treemacs-directory-face
                    treemacs-file-face
                    ;; treemacs-git-modified-face
                    ;; treemacs-git-untracked-face
                    ;; treemacs-git-added-face
                    ;; treemacs-git-ignored-face
                    ;; treemacs-git-conflict-face
                    treemacs-tags-face))
      (set-face-attribute face nil :family mono-font :height font-height))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Ouverture au démarrage
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-treemacs--stabilize-width ()
  "Stabilise la largeur de Treemacs pour qu'elle ne change pas
lors du redimensionnement du frame.
Simule un left-click interne qui déclenche le mécanisme de
préservation de la taille de la side-window dans Emacs."
  (when-let* ((tw (treemacs-get-local-window)))
    (save-selected-window
      (treemacs-leftclick-action `(down-mouse-1 (,tw 1 (0 . 0) 0))))))

(defun metal-treemacs-open-on-startup ()
  "Ouvre Treemacs au démarrage sans voler le focus."
  (let ((inhibit-message t) 
        (message-log-max nil))
    (require 'treemacs)
    (metal-treemacs-configurer-repli)
    ;; (when (fboundp 'treemacs-git-mode)
    ;;   (treemacs-git-mode 'simple))
    (save-selected-window
      (treemacs))
    ;; Stabiliser la largeur après que le layout soit finalisé
    (run-with-idle-timer 0.5 nil #'metal-treemacs--stabilize-width)))

;; Alias pour compatibilité
(defalias 'my/treemacs-open-on-startup 'metal-treemacs-open-on-startup)

(add-hook 'after-init-hook #'metal-treemacs-open-on-startup)

;;; ═══════════════════════════════════════════════════════════════════
;;; Raccourcis globaux
;;; ═══════════════════════════════════════════════════════════════════

(with-eval-after-load 'treemacs
  (global-set-key (kbd "M-0")       #'treemacs-select-window)
  (global-set-key (kbd "C-x t t")   #'treemacs)
  (global-set-key (kbd "C-x t d")   #'treemacs-select-directory)
  (global-set-key (kbd "C-x t C-t") #'treemacs-find-file)
  (global-set-key (kbd "C-x t 1")   #'treemacs-delete-other-windows)
  (global-set-key (kbd "C-x t w")   #'treemacs-set-width))

;;; ═══════════════════════════════════════════════════════════════════
;;; Gestion des volumes : clés USB et partages réseau
;;; ═══════════════════════════════════════════════════════════════════

;; « v » monte dans Treemacs tous les volumes détectés, « V » les retire
;; tous.  Deux familles sont couvertes : les volumes amovibles (clés USB)
;; et les partages réseau montés dans l'Explorateur Windows.
;;
;; Sous Windows, la détection ne balaie plus les lettres de lecteur.  Un
;; `file-exists-p' sur la lettre d'un partage déconnecté bloque Emacs le
;; temps du délai SMB — plusieurs dizaines de secondes quand le tunnel
;; n'est pas monté.  On interroge à la place la table locale des
;; connexions (`Win32_NetworkConnection'), qui ne touche pas au réseau,
;; complétée par une requête restreinte sur `Win32_LogicalDisk' pour les
;; lecteurs des dossiers partagés Parallels, absents de cette table ; et
;; l'on retient le chemin UNC plutôt que la lettre : la lettre dépend de
;; la session d'ouverture (elle disparaît notamment sous élévation UAC),
;; l'UNC non.

(defvar metal-treemacs-lettres-amovibles
  '("D" "E" "F" "G" "H" "I" "J" "K" "L")
  "Lettres de lecteur examinées sous Windows en l'absence de PowerShell.
Sert aussi à reconnaître un projet Treemacs comme volume amovible.")

(defvar metal-treemacs-volumes-reseau-manuels nil
  "Chemins UNC à monter même s'ils ne figurent pas dans l'Explorateur.
Un partage simplement visité dans l'Explorateur, sans lettre assignée,
n'apparaît pas dans la table des connexions Windows : l'inscrire ici le
rend disponible sous « v ».  Les barres obliques inverses sont acceptées.
Exemple :

  (setq metal-treemacs-volumes-reseau-manuels
        \\='(\"//ugreen.mon-tailnet.ts.net/Partage\"))")

;; --- Utils chemins/canonisation ---
(defun metal--unc-p (path)
  "Vrai si PATH désigne un partage réseau (forme UNC)."
  (and (stringp path)
       (string-prefix-p "//" (subst-char-in-string ?\\ ?/ path))))

(defun metal--canonical (path)
  "Retourne PATH en forme canonique pour Treemacs (D:/, //serveur/partage/).
Un chemin UNC n'est pas résolu par `file-truename' : la résolution
provoquerait un accès au partage, donc une attente si celui-ci est
injoignable.  La normalisation se limite alors aux séparateurs."
  (let ((fwd (subst-char-in-string ?\\ ?/ path)))
    (file-name-as-directory
     (if (string-prefix-p "//" fwd)
         fwd
       (subst-char-in-string ?\\ ?/ (file-truename path))))))

;; --- Détection des volumes montés ---
(defconst metal--ps-volumes
  (concat "[Console]::OutputEncoding=[Text.Encoding]::UTF8; "
          "Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=2' | "
          "ForEach-Object { 'AMO|' + $_.DeviceID }; "
          "Get-CimInstance Win32_NetworkConnection | "
          "ForEach-Object { 'RES|' + $_.RemoteName }; "
          "Get-CimInstance -Query 'SELECT DeviceID,ProviderName FROM "
          "Win32_LogicalDisk WHERE DriveType=4' | "
          "Where-Object { $_.ProviderName } | "
          "ForEach-Object { 'RES|' + $_.ProviderName }")
  "Script PowerShell listant volumes amovibles et partages réseau.
Aucune guillemet double n'y figure : leur échappement vers PowerShell
n'est pas fiable depuis Emacs sous Windows.

Deux sources couvrent les partages.  `Win32_NetworkConnection' recense
les connexions SMB ordinaires, mais ignore les lecteurs montés par un
redirecteur d'hyperviseur (dossiers partagés de Parallels, hôte « Mac »).
Ceux-ci ne figurent que dans `Win32_LogicalDisk' (DriveType=4).  Cette
seconde requête est une requête WQL restreinte à DeviceID et
ProviderName : sans liste de propriétés, WMI calculerait la taille et
l'espace libre, donc accéderait au partage lui-même.  Les doublons entre
les deux sources sont éliminés par `metal--usb-roots'.")

(defun metal--volumes-w32 ()
  "Liste des volumes amovibles et réseau sous Windows.
Retourne des chemins racine : « e:/ » pour une clé, « //serveur/partage »
pour un partage.  Sans PowerShell, retombe sur un balayage des lettres de
`metal-treemacs-lettres-amovibles'."
  (let ((ps (or (executable-find "pwsh") (executable-find "powershell")))
        (coding-system-for-read 'utf-8-dos)
        (res '()))
    (if (null ps)
        (mapcar (lambda (d) (concat (downcase d) ":/"))
                (seq-filter (lambda (d) (file-exists-p (concat d ":/")))
                            metal-treemacs-lettres-amovibles))
      (with-temp-buffer
        (when (eq 0 (call-process ps nil t nil "-NoProfile" "-NonInteractive"
                                  "-Command" metal--ps-volumes))
          (goto-char (point-min))
          (while (re-search-forward "^\\(AMO\\|RES\\)|\\(.+?\\)[ \t\r]*$" nil t)
            (let ((type (match-string 1))
                  (val  (match-string 2)))
              (push (if (equal type "AMO")
                        (concat (downcase val) "/")
                      (subst-char-in-string ?\\ ?/ val))
                    res)))))
      (nreverse res))))

(defun metal--volume-reseau-joignable-p (unc)
  "Vrai si l'hôte de UNC accepte une connexion sur le port SMB.
Un test TCP échoue en une fraction de seconde quand l'hôte est absent,
là où un accès au système de fichiers attendrait le délai SMB complet."
  (let ((hote (car (split-string (subst-char-in-string ?\\ ?/ unc) "/" t))))
    (and hote
         (condition-case nil
             (let ((proc (make-network-process :name "metal-smb"
                                               :host hote
                                               :service 445
                                               :nowait nil)))
               (when proc (delete-process proc) t))
           (error nil)))))

(defun metal--usb-roots ()
  "Liste des chemins racine des volumes montés, amovibles et réseau.
Le nom historique est conservé pour ne pas rompre les appels existants."
  (delete-dups
   (append
    (cond
     ((eq system-type 'windows-nt)
      (metal--volumes-w32))
     ((eq system-type 'darwin)
      (let ((volumes-dir "/Volumes"))
        (when (file-directory-p volumes-dir)
          (seq-filter #'file-directory-p
                      (directory-files volumes-dir t "^[^.].*")))))
     ((eq system-type 'gnu/linux)
      (let ((media-dirs '("/media" "/run/media")))
        (apply #'append
               (mapcar (lambda (dir)
                         (when (file-directory-p dir)
                           (directory-files dir t "^[^.].*")))
                       media-dirs))))
     (t nil))
    (seq-filter #'metal--volume-reseau-joignable-p
                (mapcar (lambda (p) (subst-char-in-string ?\\ ?/ p))
                        metal-treemacs-volumes-reseau-manuels)))))

(defun metal--nom-volume-reseau (unc)
  "Nom court pour le partage UNC, sous la forme « Partage (serveur) ».
Un nom d'hôte est réduit à son premier segment : un nom MagicDNS complet
occuperait sinon toute la largeur de Treemacs.  Une adresse IP est en
revanche gardée entière — la tronquer au premier point donnerait « 100 »
pour toute adresse Tailscale."
  (let* ((parts   (split-string (subst-char-in-string ?\\ ?/ unc) "/" t))
         (hote    (car parts))
         (partage (cadr parts))
         (court   (and hote
                       (if (string-match-p "\\`[0-9]+\\(\\.[0-9]+\\)+\\'" hote)
                           hote
                         (car (split-string hote "\\."))))))
    (if (and court partage)
        (format "%s (%s)" partage court)
      (or partage hote unc))))

(defun metal--treemacs-project-name (path)
  "Nom court et stable pour PATH."
  (cond
   ((metal--unc-p path)
    (metal--nom-volume-reseau path))
   ((eq system-type 'windows-nt)
    (upcase (substring path 0 1)))
   (t
    (file-name-nondirectory (directory-file-name path)))))

;; --- Helpers pour reconnaître et nettoyer les projets ---
(defun metal--usb-project-p (project)
  "Vrai si PROJECT correspond à un volume amovible ou à un partage réseau.
Le chemin n'est pas passé à `file-truename' : sur un projet UNC, la
résolution atteindrait le partage."
  (let* ((path (treemacs-project->path project))
         (fwd  (subst-char-in-string ?\\ ?/ path)))
    (cond
     ((string-prefix-p "//" fwd) t)
     ((eq system-type 'windows-nt)
      (member (upcase (substring fwd 0 1)) metal-treemacs-lettres-amovibles))
     ((eq system-type 'darwin)
      (string-prefix-p "/Volumes/" fwd))
     ((eq system-type 'gnu/linux)
      (or (string-prefix-p "/media/" fwd)
          (string-prefix-p "/run/media/" fwd)))
     (t nil))))

(defun metal--stale-project-p (project)
  "Vrai si le chemin du PROJECT n'existe plus.
Les chemins UNC sont exclus du test : `file-exists-p' y bloquerait le
temps du délai SMB si le partage n'est plus joignable.  Ils sont de toute
façon retirés par `metal--usb-project-p', évalué avant."
  (let ((path (treemacs-project->path project)))
    (and (not (metal--unc-p path))
         (not (file-exists-p path)))))

(defun metal-treemacs-ajouter-usb ()
  "Monte dans Treemacs les volumes détectés, sans doublon.
Couvre les volumes amovibles (clés USB) et les partages réseau montés
dans l'Explorateur, ces derniers sous leur chemin UNC.  Ouvre Treemacs si
nécessaire et, si possible, se place sur le dernier volume monté."
  (interactive)
  (require 'treemacs)
  ;; S'assurer que Treemacs et le workspace existent
  (unless (treemacs-get-local-window)
    (treemacs))

  (let* ((roots (mapcar #'metal--canonical (metal--usb-roots)))
         (ws    (treemacs-current-workspace))
         (existing (mapcar #'treemacs-project->name
                           (treemacs-workspace->projects ws)))
         (added-projs '())
         (added-names '()))
    (dolist (path roots)
      (let ((name (metal--treemacs-project-name path)))
        (unless (member name existing)
          (let ((proj
                 (if (fboundp 'treemacs-do-add-project-to-workspace)
                     ;; API programmatique, retourne l'objet projet
                     (treemacs-do-add-project-to-workspace path name)
                   ;; Fallback: API interactive avec args, puis on retrouve l'objet
                   (progn
                     (treemacs-add-project-to-workspace path name)
                     (seq-find (lambda (p)
                                 (string= (treemacs-project->name p) name))
                               (treemacs-workspace->projects
                                (treemacs-current-workspace)))))))
            (when proj (push proj added-projs)))
          (push name added-names)
          (push name existing))))
    (if added-names
        (progn
          (when (treemacs-get-local-window)
            (treemacs-select-window)
            (treemacs-refresh)
            ;; Aller au projet si possible
            (let ((proj (car (last added-projs))))
              (when proj
                (ignore-errors 
                  (when (fboundp 'treemacs-goto-node)
                    (treemacs-goto-node proj))))))
          (message "[Volumes] %d volume(s) monté(s) : %s"
                   (length added-names)
                   (mapconcat #'identity (nreverse added-names) ", ")))
      (message "[Volumes] Aucun nouveau volume à monter."))))

;; --- Retrait dans Treemacs ---
(defun metal-treemacs-retirer-usb ()
  "Démonte de Treemacs tous les volumes, amovibles et réseau.
Retire aussi les projets dont le chemin local n'existe plus.  Un projet
resté sur un partage injoignable disparaît sans qu'aucun accès réseau
soit tenté."
  (interactive)
  (unless (featurep 'treemacs) (require 'treemacs))
  (let* ((ws (treemacs-current-workspace))
         (projects (treemacs-workspace->projects ws))
         (removed 0))
    ;; Retirer tous les projets reconnus comme USB
    (dolist (p projects)
      (when (metal--usb-project-p p)
        (treemacs-do-remove-project-from-workspace p)
        (cl-incf removed)))
    ;; Retirer les projets dont le chemin n'existe plus
    (setq projects (treemacs-workspace->projects (treemacs-current-workspace)))
    (dolist (p projects)
      (when (metal--stale-project-p p)
        (treemacs-do-remove-project-from-workspace p)
        (cl-incf removed)))
    ;; Si plus aucun projet, ajouter Home comme fallback
    (when (null (treemacs-workspace->projects (treemacs-current-workspace)))
      (let ((fallback (expand-file-name "~")))
        (when (file-directory-p fallback)
          (if (fboundp 'treemacs-do-add-project-to-workspace)
              (treemacs-do-add-project-to-workspace fallback "Home")
            (treemacs-add-project-to-workspace fallback "Home")))))
    ;; Rafraîchir l'affichage
    (when (treemacs-get-local-window)
      (treemacs-select-window)
      (treemacs-refresh))
    (message "[Volumes] %d volume(s) démonté(s) (amovibles, réseau et/ou invalides)."
             removed)))

;; Noms explicites, les anciens restant valides pour la barre d'outils et
;; le tableau de bord.
(defalias 'metal-treemacs-monter-volumes   'metal-treemacs-ajouter-usb)
(defalias 'metal-treemacs-demonter-volumes 'metal-treemacs-retirer-usb)

;;; ── Purge des volumes au démarrage ──────────────────────────────────
;; Treemacs restaure ses projets depuis `treemacs-persist'.  Un partage
;; monté hier y figure encore ce matin : au premier rendu, Treemacs le
;; parcourt, et si le tunnel n'est pas monté, Emacs attend le délai SMB
;; avant d'afficher quoi que ce soit.  Les volumes sont donc retirés au
;; démarrage — « v » les remonte en une frappe quand ils sont là.

(defvar metal-treemacs-purger-volumes-au-demarrage t
  "Retirer au démarrage les volumes restaurés de la session précédente.
Mettre à nil pour conserver le comportement de Treemacs, au risque d'une
attente au premier affichage si un partage n'est plus joignable.")

(defun metal-treemacs-purger-volumes ()
  "Retirer les volumes hérités de la session précédente.
Aucun accès disque ni réseau : la reconnaissance se fait sur le chemin."
  (interactive)
  (when (and metal-treemacs-purger-volumes-au-demarrage
             (featurep 'treemacs))
    (ignore-errors
      (let* ((ws      (treemacs-current-workspace))
             (projets (and ws (treemacs-workspace->projects ws)))
             (volumes (seq-filter #'metal--usb-project-p projets)))
        (when volumes
          ;; Treemacs refuse un espace de travail vide : garantir un repli.
          (when (= (length volumes) (length projets))
            (treemacs-do-add-project-to-workspace (expand-file-name "~") "Home"))
          (dolist (p volumes)
            (treemacs-do-remove-project-from-workspace p)))))))

;; Profondeur 95 : après `metal-treemacs-open-on-startup', qui charge
;; Treemacs et crée l'espace de travail.
(add-hook 'after-init-hook #'metal-treemacs-purger-volumes 95)

;;; ═══════════════════════════════════════════════════════════════════
;;; Raccourcis des volumes dans Treemacs
;;; ═══════════════════════════════════════════════════════════════════

;; 1) Keymap local au mode
(defvar metal-treemacs-usb-keymap
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "v") #'metal-treemacs-ajouter-usb)
    (define-key map (kbd "V") #'metal-treemacs-retirer-usb)
    map)
  "Keymap pour metal-treemacs-keys-mode (utilisé seulement dans treemacs-mode).
« v » monte les volumes détectés, « V » les démonte tous.")

;; 2) Minor-mode buffer-local, désactivé par défaut
(define-minor-mode metal-treemacs-keys-mode
  "Raccourcis de montage des volumes pour Treemacs."
  :init-value nil
  :lighter ""
  :keymap metal-treemacs-usb-keymap)

;; 3) L'activer uniquement dans treemacs-mode
(add-hook 'treemacs-mode-hook (lambda () (metal-treemacs-keys-mode 1)))

;; 4) (Optionnel) Nettoyage immédiat dans la session courante si le mode a fui partout
(defun metal-treemacs-keys-mode-off-everywhere ()
  "Désactive metal-treemacs-keys-mode dans tous les buffers."
  (interactive)
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (bound-and-true-p metal-treemacs-keys-mode)
        (metal-treemacs-keys-mode -1)))))

;; 5) Support Evil (optionnel) — ces bindings ne s'appliquent qu'à treemacs-mode
(with-eval-after-load 'evil
  (with-eval-after-load 'treemacs
    (evil-define-key 'normal treemacs-mode-map
      (kbd "v") #'metal-treemacs-ajouter-usb
      (kbd "V") #'metal-treemacs-retirer-usb)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Menu contextuel de Treemacs (clic droit ou Ctrl-clic)
;;; ═══════════════════════════════════════════════════════════════════

;; `context-menu-mode' (activé dans init.el) a priorité sur les touches de
;; Treemacs.  Depuis Emacs 31, il associe [mouse-3] à `ignore' : le menu de
;; Treemacs, lancé par [mouse-3], ne s'ouvrait donc plus.  On remplace les
;; touches de ce mode, dans les tampons Treemacs seulement.
(defvar metal-treemacs-menu-contextuel-map
  (let ((map (make-sparse-keymap)))
    (define-key map [down-mouse-3] #'ignore)
    (define-key map [mouse-3] #'treemacs-rightclick-menu)
    ;; Ctrl-clic : équivalent du clic droit sur Mac
    (when (eq system-type 'darwin)
      (define-key map [C-down-mouse-1] #'ignore)
      (define-key map [C-mouse-1] #'treemacs-rightclick-menu))
    map)
  "Touches qui remplacent celles de `context-menu-mode' dans Treemacs.")

(defun metal-treemacs--activer-menu-contextuel ()
  "Redonne à Treemacs son propre menu contextuel dans le tampon courant."
  (setq-local minor-mode-overriding-map-alist
              (cons (cons 'context-menu-mode
                          metal-treemacs-menu-contextuel-map)
                    (assq-delete-all 'context-menu-mode
                                     (copy-sequence
                                      minor-mode-overriding-map-alist)))))

(add-hook 'treemacs-mode-hook #'metal-treemacs--activer-menu-contextuel)

;;; ═══════════════════════════════════════════════════════════════════
;;; Compression/Décompression ZIP dans Treemacs
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-dossier-zip
  (expand-file-name "zip" user-emacs-directory)
  "Dossier contenant zip.exe et unzip.exe sous Windows.")

(defun metal--trouver-unzip ()
  "Retourne le chemin vers unzip (macOS/Linux) ou unzip.exe (Windows)."
  (if (eq system-type 'windows-nt)
      (expand-file-name "unzip.exe" metal-dossier-zip)
    "/usr/bin/unzip"))

(defun metal--trouver-zip ()
  "Retourne le chemin vers zip (macOS/Linux) ou zip.exe (Windows)."
  (if (eq system-type 'windows-nt)
      (expand-file-name "zip.exe" metal-dossier-zip)
    "/usr/bin/zip"))

(defun metal-decompresser-zip ()
  "Décompresse le fichier .zip sélectionné directement dans le dossier actif de Treemacs.
Évite la duplication de dossier (cours1/cours1/)."
  (interactive)
  (let* ((bouton (treemacs-current-button))
         (chemin (and bouton (treemacs-button-get bouton :path))))
    (unless (and chemin
                 (string-equal (downcase (or (file-name-extension chemin) "")) "zip"))
      (user-error "Placez le curseur sur un fichier .zip dans Treemacs"))
    (let* ((unzip (metal--trouver-unzip))
           (dossier-parent (file-name-directory chemin)))
      ;; Extraction directement dans le dossier parent (pas de sous-dossier)
      (let ((default-directory dossier-parent))
        (with-current-buffer (get-buffer-create "*metal-unzip*")
          (erase-buffer)
          (let ((resultat (call-process unzip nil t t "-o" chemin)))
            (unless (= 0 resultat)
              (pop-to-buffer "*metal-unzip*")
              (error "Échec de 'unzip' (code %d) — voir le buffer *metal-unzip*" resultat)))))
      ;; Rafraîchissement Treemacs
      (treemacs-refresh)
      (message "Décompressé : %s dans %s"
               (file-name-nondirectory chemin) dossier-parent))))

(defun metal-compresser-zip ()
  "Compresse le fichier ou dossier sélectionné dans Treemacs en .zip."
  (interactive)
  (let* ((bouton (treemacs-current-button))
         (chemin (and bouton (treemacs-button-get bouton :path))))
    (unless chemin
      (user-error "Placez le curseur sur un fichier ou dossier dans Treemacs"))
    (let* ((commande-zip (metal--trouver-zip))
           (dossier-parent (file-name-directory chemin))
           (nom (file-name-nondirectory (directory-file-name chemin)))
           (fichier-zip (expand-file-name (concat nom ".zip") dossier-parent)))
      ;; Vérifier si le .zip existe déjà
      (when (file-exists-p fichier-zip)
        (unless (y-or-n-p (format "Le fichier %s existe déjà. Écraser ? " fichier-zip))
          (user-error "Opération annulée")))
      ;; Compression
      (let ((default-directory dossier-parent))
        (with-current-buffer (get-buffer-create "*metal-zip*")
          (erase-buffer)
          (let ((resultat (call-process commande-zip nil t t "-r" fichier-zip nom)))
            (unless (= 0 resultat)
              (pop-to-buffer "*metal-zip*")
              (error "Échec de 'zip' (code %d) — voir le buffer *metal-zip*" resultat)))))
      ;; Rafraîchissement Treemacs
      (treemacs-refresh)
      (message "Compressé : %s → %s" nom (file-name-nondirectory fichier-zip)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Raccourcis ZIP dans Treemacs
;;; ═══════════════════════════════════════════════════════════════════

(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "U") #'metal-decompresser-zip)
  (define-key treemacs-mode-map (kbd "Z") #'metal-compresser-zip))


;;; ═══════════════════════════════════════════════════════════════════
;;; Raccourcis dans Treemacs
;;; ═══════════════════════════════════════════════════════════════════

(defun metal/treemacs-save-buffer-here ()
  "Save the previous buffer to the directory at point in Treemacs."
  (interactive)
  (let* ((path (treemacs--nearest-path (treemacs-current-button)))
         (dir (file-name-as-directory
               (if (file-directory-p path)
                   path
                 (file-name-directory path))))
         (buf (window-buffer (next-window)))
         (base-name (with-current-buffer buf
                      (or (and (buffer-file-name)
                               (file-name-nondirectory (buffer-file-name)))
                          (buffer-name))))
         (target (read-file-name "Save as: " dir nil nil base-name)))
    (with-current-buffer buf
      (write-region (point-min) (point-max) target nil nil nil t))
    (message "Saved to %s" target)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Création de fichiers/dossiers via dialogue graphique (c f / c d)
;;; ═══════════════════════════════════════════════════════════════════


(defun metal-treemacs--dossier-courant ()
  "Retourne le dossier associé au nœud courant de Treemacs."
  (let* ((btn (treemacs-current-button))
         (path (when btn (treemacs-button-get btn :path))))
    (if (and path (stringp path))
        (if (file-directory-p path)
            (file-name-as-directory path)
          (file-name-directory path))
      (expand-file-name "~/Documents/"))))

(defun metal-treemacs-create-file ()
  "Créer un fichier dans le dossier courant de Treemacs.
Le nom est saisi dans le minibuffer, sans dialogue graphique."
  (interactive)
  (let* ((dir (metal-treemacs--dossier-courant))
         (nom (string-trim (read-string "Nom du fichier : "))))
    (unless (string-empty-p nom)
      (let ((filepath (expand-file-name nom dir)))
        (when (or (not (file-exists-p filepath))
                  (yes-or-no-p (format "« %s » existe déjà. Écraser ? "
                                       (file-name-nondirectory filepath))))
          (make-directory (file-name-directory filepath) t)
          (write-region "" nil filepath nil 'silent)
          (treemacs-refresh)
          (find-file filepath))))))

(defun metal-treemacs-create-dir ()
  "Créer un dossier dans le dossier courant de Treemacs.
Le nom est saisi dans le minibuffer, sans dialogue graphique."
  (interactive)
  (let* ((dir (metal-treemacs--dossier-courant))
         (nom (string-trim (read-string "Nom du dossier : "))))
    (unless (string-empty-p nom)
      (let ((new-dir (expand-file-name nom dir)))
        (if (file-exists-p new-dir)
            (message "« %s » existe déjà." (file-name-nondirectory new-dir))
          (make-directory new-dir t)
          (treemacs-refresh)
          (message "Dossier créé : %s" new-dir))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Recherche de fichiers et de dossiers (C-f)
;;; ═══════════════════════════════════════════════════════════════════

;; Équivalent de `consult-find', à partir du dossier sous le curseur.  La
;; liste est dressée par Emacs et non par la commande « find » : cela
;; fonctionne aussi sous Windows, et les accents des noms de fichiers de
;; macOS (forme décomposée) correspondent à ceux qu'on tape.

(defun metal-treemacs--lister (racine)
  "Lister fichiers et dossiers sous RACINE, à toute profondeur.
Les chemins sont relatifs à RACINE ; ceux des dossiers finissent par « / ».
Les éléments cachés sont omis et les liens vers des dossiers ne sont pas
suivis."
  (let ((a-visiter (list "")) (completion-regexp-list nil) resultat)
    (while a-visiter
      (let* ((rel (pop a-visiter))
             (dir (concat racine rel)))
        (dolist (nom (ignore-errors (file-name-all-completions "" dir)))
          (unless (string-prefix-p "." nom) ; cachés, « ./ » et « ../ »
            (let ((chemin (concat rel nom)))
              (push chemin resultat)
              (when (and (string-suffix-p "/" nom)
                         (not (file-symlink-p
                               (directory-file-name (concat dir nom)))))
                (push chemin a-visiter)))))))
    (nreverse resultat)))

(defun metal-treemacs--fenetre-principale ()
  "Fenêtre d'édition la plus récente, hors Treemacs et consoles, ou nil."
  (let (choix)
    (dolist (w (window-list nil 'no-minibuffer))
      (when (and (not (window-parameter w 'window-side))
                 (not (window-dedicated-p w))
                 (not (with-current-buffer (window-buffer w)
                        (derived-mode-p 'treemacs-mode)))
                 (or (null choix)
                     (> (window-use-time w) (window-use-time choix))))
        (setq choix w)))
    choix))

(defun metal-treemacs-chercher ()
  "Chercher un fichier ou un dossier sous le dossier au curseur.
La recherche porte sur tous les sous-dossiers.  Le fichier choisi s'ouvre
dans la fenêtre d'édition ; un dossier s'ouvre dans Dired."
  (interactive)
  (let* ((racine (metal-treemacs--dossier-courant))
         (nom (file-name-nondirectory (directory-file-name racine)))
         (elements (progn
                     (message "Lecture de « %s »… (C-g pour arrêter)" nom)
                     (metal-treemacs--lister racine))))
    (unless elements
      (user-error "Le dossier « %s » est vide" nom))
    (let* ((completion-ignore-case t)
           ;; Trouver le texte n'importe où dans le chemin, pas seulement
           ;; au début (le style `basic' cacherait les autres résultats)
           (completion-category-overrides
            '((metal-chemin (styles substring orderless))))
           (choix (completing-read
                   (format "Chercher dans « %s » : " nom)
                   (lambda (texte pred action)
                     (if (eq action 'metadata)
                         '(metadata (category . metal-chemin))
                       (complete-with-action action elements texte pred)))
                   nil t)))
      (unless (string-empty-p choix)
        (let ((fenetre (metal-treemacs--fenetre-principale))
              (fichier (expand-file-name choix racine)))
          (if (null fenetre)
              (find-file-other-window fichier)
            (select-window fenetre)
            (find-file fichier)))))))

(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "C-f") #'metal-treemacs-chercher))

(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "n") nil)
  (define-key treemacs-mode-map (kbd "U") #'metal-decompresser-zip)
  (define-key treemacs-mode-map (kbd "Z") #'metal-compresser-zip)
  (define-key treemacs-mode-map (kbd "S") #'metal/treemacs-save-buffer-here)
  (define-key treemacs-mode-map (kbd "c f") #'metal-treemacs-create-file)
  (define-key treemacs-mode-map (kbd "c d") #'metal-treemacs-create-dir))

(with-eval-after-load 'treemacs
  (when (eq system-type 'windows-nt)
    (advice-add 'treemacs-root-up :override
                (lambda (&optional _)
                  (interactive "P")
                  (let* ((project (car (treemacs-workspace->projects
                                        (treemacs-current-workspace))))
                         (old-root (treemacs-project->path project))
                         (new-root (file-name-directory
                                    (directory-file-name old-root)))
                         (new-name (file-name-nondirectory
                                    (directory-file-name new-root))))
                    (treemacs-do-remove-project-from-workspace
                     project :ignore-last-project-restriction)
                    (treemacs-do-add-project-to-workspace new-root new-name)
                    (treemacs--reset-dom)))
                '((name . metal--treemacs-root-up-fast)))))

(with-eval-after-load 'treemacs
  (defun metal-treemacs-monter-dossier ()
    "Remonte d'un niveau dans Treemacs sans dialogue."
    (interactive)
    (let* ((project (car (treemacs-workspace->projects
                          (treemacs-current-workspace))))
           (old-root (treemacs-project->path project))
           (new-root (file-name-directory
                      (directory-file-name old-root))))
      (cl-letf (((symbol-function 'read-directory-name)
                 (lambda (&rest _) new-root)))
        (treemacs-select-directory))))

  (defun metal-treemacs-descendre-dossier ()
    "Descend dans le dossier sélectionné dans Treemacs."
    (interactive)
    (let* ((btn (treemacs-current-button))
           (path (and btn (treemacs-button-get btn :path))))
      (if (and path (file-directory-p path))
          (cl-letf (((symbol-function 'read-directory-name)
                     (lambda (&rest _) path)))
            (treemacs-select-directory))
        (message "Placez le curseur sur un dossier dans Treemacs"))))

  (define-key treemacs-mode-map (kbd "M-H") #'metal-treemacs-monter-dossier)
  (define-key treemacs-mode-map (kbd "M-L") #'metal-treemacs-descendre-dossier))

(defun toggle-treemacs-and-fullscreen ()
  "Bascule l'affichage de Treemacs. Ouvre si fermé (et quitte le plein écran), ouvre sinon."
  (interactive)
  (if (treemacs-is-treemacs-window-selected?)
      (progn
        (treemacs-quit)    ;; Ferme l'explorateur de fichiers
        (toggle-frame-fullscreen))  ;; Active le mode plein écran
    (progn
      (treemacs)           ;; Ouvre Treemacs
      (toggle-frame-fullscreen))))  ;; Active le mode plein écran


;;; ═══════════════════════════════════════════════════════════════════
;;; Icônes « Metal » (SVG, dessinées au trait)
;;; ═══════════════════════════════════════════════════════════════════
;;
;; Thème d'icônes Treemacs « Metal » : dossiers au trait gris, racine à la
;; couleur d'accent, fichiers au trait coloré selon leur type (mêmes
;; familles de couleurs que les pastilles du tableau de bord).  Les icônes
;; sont générées en SVG — aucune police ni fichier d'image requis — et
;; régénérées à chaque changement de thème clair/sombre (leur fond doit
;; suivre celui du panneau).  Repli : thème « Default » (PNG).

(defcustom metal-treemacs-icones-metal t
  "Si non nil, utiliser les icônes SVG « Metal » dans l'explorateur."
  :type 'boolean
  :group 'treemacs)

(defconst metal-treemacs--trace-dossier
  "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"
  "Tracé SVG (24×24) d'un dossier fermé.")

(defconst metal-treemacs--trace-dossier-ouvert
  "M4 19h13l3.5-8H7.5zM4 19V7a2 2 0 0 1 2-2h4l2 2h5a2 2 0 0 1 2 2v2"
  "Tracé SVG (24×24) d'un dossier ouvert.")

(defconst metal-treemacs--trace-fichier
  "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5"
  "Tracé SVG (24×24) d'une page.")

(defconst metal-treemacs--couleurs-types
  '((("qmd" "md" "markdown" "tex" "bib" "docx" "doc" "rtf") . "#3D6BE0")
    (("py" "ipynb" "pyc") . "#C9A220")
    (("pl" "pro" "plt") . "#E0701E")
    (("org") . "#7B4FDB")
    (("pdf") . "#D23F3F")
    (("el" "elc") . "#1F9E80")
    (("csv" "tsv" "xlsx" "xls" "ods") . "#1F9E80")
    (("drawio" "svg" "png" "jpg" "jpeg" "gif" "webp") . "#C2477A")
    (("pptx" "ppt" "key") . "#E0701E"))
  "Couleur du trait des icônes de fichier, par extension.")

(defun metal-treemacs--image-svg (trace couleur px fond &optional remplir)
  "Image SVG du TRACE en COULEUR, PX pixels, sur FOND ; REMPLIR teinte l'intérieur."
  (create-image
   (format (concat "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 24 24'>"
                   "<path d='%s' fill='%s' fill-opacity='%s' stroke='%s' stroke-width='1.7'"
                   " stroke-linecap='round' stroke-linejoin='round'/></svg>")
           px px trace couleur (if remplir "0.18" "0") couleur)
   'svg t :ascent 'center :background fond))

(defun metal-treemacs--icone-svg (trace couleur px fond &optional remplir)
  "Chaîne d'icône Treemacs (image + espace) pour TRACE en COULEUR."
  (concat (propertize " " 'display
                      (metal-treemacs--image-svg trace couleur px fond remplir))
          " "))

(defvar treemacs--themes)
(declare-function treemacs-theme->name "treemacs-themes")
(declare-function treemacs-load-theme "treemacs-themes")
(declare-function treemacs-get-local-window "treemacs-scope")

(with-eval-after-load 'treemacs
  (defun metal-treemacs-installer-icones ()
    "Créer (ou recréer) le thème d'icônes « Metal » et l'activer."
    (interactive)
    (when (and metal-treemacs-icones-metal
               (display-graphic-p)
               (image-type-available-p 'svg))
      (let* ((sombre (and (fboundp 'metal-apparence-sombre-p)
                          (metal-apparence-sombre-p)))
             (px (max 12 (or metal-treemacs-icones-taille 20)))
             (fond (or (face-background 'treemacs-window-background-face nil 'default)
                       (face-background 'default)))
             (gris (if sombre "#8A93A0" "#7A8290"))
             (accent (if sombre "#8AA8FF" "#2C55C9"))
             (ico-racine (metal-treemacs--icone-svg
                          metal-treemacs--trace-dossier accent px fond t))
             (ico-ferme (metal-treemacs--icone-svg
                         metal-treemacs--trace-dossier gris px fond))
             (ico-ouvert (metal-treemacs--icone-svg
                          metal-treemacs--trace-dossier-ouvert gris px fond))
             (ico-fichier (metal-treemacs--icone-svg
                           metal-treemacs--trace-fichier gris px fond)))
        ;; Retirer une version précédente du thème avant de le recréer.
        (setq treemacs--themes
              (cl-remove "Metal" treemacs--themes
                         :key #'treemacs-theme->name :test #'equal))
        (treemacs-create-theme "Metal"
          :extends "Default"
          :config
          (progn
            (treemacs-create-icon :icon ico-racine :extensions (root-open root-closed) :fallback "")
            (treemacs-create-icon :icon ico-ferme :extensions (dir-closed) :fallback "+ ")
            (treemacs-create-icon :icon ico-ouvert :extensions (dir-open) :fallback "- ")
            (treemacs-create-icon :icon ico-fichier :extensions (fallback))
            ;; Toutes les icônes héritées de « Default » : les dossiers à nom
            ;; spécial (« test-closed », « src-open »…) prennent le dossier
            ;; au trait, les extensions de fichier la page grise.  Les
            ;; couleurs par type sont posées ensuite.
            (let (dossiers-fermes dossiers-ouverts fichiers)
              (dolist (cle (ht-keys (treemacs-theme->gui-icons treemacs--current-theme)))
                (when (stringp cle)
                  (cond ((string-suffix-p "-closed" cle) (push cle dossiers-fermes))
                        ((string-suffix-p "-open" cle) (push cle dossiers-ouverts))
                        (t (push cle fichiers)))))
              (treemacs-create-icon :icon ico-ferme :extensions dossiers-fermes :fallback "+ ")
              (treemacs-create-icon :icon ico-ouvert :extensions dossiers-ouverts :fallback "- ")
              (treemacs-create-icon :icon ico-fichier :extensions fichiers))
            (dolist (paire metal-treemacs--couleurs-types)
              (let ((ico (metal-treemacs--icone-svg
                          metal-treemacs--trace-fichier (cdr paire) px fond))
                    (exts (car paire)))
                (treemacs-create-icon :icon ico :extensions exts)))))
        (treemacs-load-theme "Metal")
        (when-let* ((w (treemacs-get-local-window)))
          (with-selected-window w
            (ignore-errors (treemacs-refresh)))))))
  (metal-treemacs-installer-icones)
  ;; Changement de taille (M-x treemacs-resize-icons) : regénérer en SVG.
  (advice-add 'treemacs-resize-icons :after
              (lambda (&rest _) (metal-treemacs-installer-icones)))
  ;; Changement de thème clair/sombre : le fond des icônes doit suivre.
  (add-hook 'metal-apparence-apres-changement-hook
            #'metal-treemacs-installer-icones))

(provide 'metal-explorateur)

;;; metal-treemacs.el ends here
