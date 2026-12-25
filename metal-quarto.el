;;; metal-quarto.el --- Mode Quarto pour MetalEmacs -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.2

;;; Commentaires:
;; Ce module gère la configuration Quarto pour MetalEmacs :
;; - Mode poly-quarto avec polymode
;; - Pliage automatique des sections
;; - Barre d'outils header-line
;; - Formatage (gras, italique, souligné, barré, code)
;; - Bibliographie et citations (citar)
;; - Rendu Quarto (F8)
;; - Conversion Org-mode vers Quarto (.qmd)

;;; Code:

(require 'cl-lib)

;;; ═══════════════════════════════════════════════════════════════════
;;; Dépendances : Polymode et Markdown
;;; ═══════════════════════════════════════════════════════════════════

(use-package polymode
  :straight t)

(use-package poly-markdown
  :straight t)

(use-package markdown-mode
  :straight t)

(use-package quarto-mode
  :straight t
  :mode ("\\.qmd\\'" . poly-quarto-mode)
  :hook ((poly-quarto-mode . visual-line-mode))
  :init
  (setq quarto-preview-browser nil))

;;; ═══════════════════════════════════════════════════════════════════
;;; Vérification automatique de TinyTeX / TeX Live
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-quarto--tinytex-ok nil
  "Non-nil si TinyTeX a été vérifié dans cette session.")

(defvar metal-quarto--tinytex-updating nil
  "Non-nil si une mise à jour TinyTeX est en cours.")

(defvar metal-quarto--tinytex-after-update nil
  "Fonction à appeler après une mise à jour TinyTeX réussie.
Utilisé pour relancer le rendu automatiquement.")

(defun metal-quarto--tinytex-annee-locale ()
  "Retourne l'année TeX Live locale (ex: 2025), ou nil si introuvable."
  (let ((out (shell-command-to-string "tlmgr --version 2>/dev/null")))
    (when (string-match "TeX Live (\\([0-9]\\{4\\}\\))" out)
      (string-to-number (match-string 1 out)))))

(defun metal-quarto--tinytex-obsolete-p ()
  "Retourne non-nil si tlmgr ne peut plus se connecter au dépôt distant.
Contacte le réseau — à n'appeler qu'une fois (au démarrage)."
  (let ((out (shell-command-to-string "tlmgr update --list 2>&1 | head -20")))
    (string-match-p "is older than remote repository" out)))

(defun metal-quarto--strip-ansi (str)
  "Retire les séquences d'échappement ANSI de STR."
  (replace-regexp-in-string "\033\\[[0-9;]*[a-zA-Z]" "" str))

(defvar metal-quarto--tinytex-last-message-time 0
  "Timestamp du dernier message affiché dans le minibuffer.")

(defun metal-quarto--tinytex-filter (proc string)
  "Filtre de processus : affiche la progression dans le minibuffer.
Gère les retours chariot (\\r) pour écraser la ligne courante dans le buffer.
Limite la fréquence d'affichage dans le minibuffer pour éviter le flood."
  (let ((clean (metal-quarto--strip-ansi string)))
    ;; Écriture dans le buffer avec gestion du \r
    (when (buffer-live-p (process-buffer proc))
      (with-current-buffer (process-buffer proc)
        ;; Découper par \r : seul le dernier segment compte pour la ligne
        (let ((segments (split-string clean "\r")))
          (dolist (seg segments)
            (when (> (length seg) 0)
              ;; Effacer la ligne courante (depuis le dernier \n)
              (goto-char (point-max))
              (let ((bol (save-excursion
                           (beginning-of-line)
                           (point))))
                ;; Si ce segment ne commence pas par \n, écraser la ligne
                (unless (string-prefix-p "\n" seg)
                  (delete-region bol (point-max))))
              (goto-char (point-max))
              (insert seg))))))
    ;; Affichage minibuffer : max 2 fois par seconde
    (let ((now (float-time)))
      (when (> (- now metal-quarto--tinytex-last-message-time) 0.5)
        (setq metal-quarto--tinytex-last-message-time now)
        ;; Extraire la dernière ligne significative
        (let* ((segments (split-string clean "\r"))
               (last-seg (car (last segments)))
               (lines (when last-seg (split-string last-seg "\n" t "[ \t]+")))
               (last-line (when lines (car (last lines)))))
          (when (and last-line (> (length last-line) 0))
            (when (> (length last-line) 80)
              (setq last-line (concat (substring last-line 0 77) "...")))
            (message "⟳ TinyTeX : %s" last-line)))))))

(defun metal-quarto--tinytex-sentinel (proc event)
  "Sentinel : gère la fin du processus de mise à jour TinyTeX."
  (setq metal-quarto--tinytex-updating nil)
  (let ((callback metal-quarto--tinytex-after-update))
    (setq metal-quarto--tinytex-after-update nil)
    (cond
     ((string-match-p "finished" event)
      (setq metal-quarto--tinytex-ok t)
      (message "✓ MetalEmacs : TinyTeX mis à jour avec succès.")
      (when (buffer-live-p (process-buffer proc))
        (kill-buffer (process-buffer proc)))
      ;; Relancer le rendu si un callback est en attente
      (when callback
        (message "✓ TinyTeX à jour — relance du rendu...")
        (run-at-time 0.5 nil callback)))
     (t
      (message "✗ MetalEmacs : Échec mise à jour TinyTeX. Voir *TinyTeX Update*.")
      (when (buffer-live-p (process-buffer proc))
        (display-buffer (process-buffer proc)))))))

(defun metal-quarto--tinytex-reinstall-async (&optional after-callback)
  "Réinstalle TinyTeX via Quarto de façon asynchrone.
AFTER-CALLBACK sera appelé après une mise à jour réussie."
  (setq metal-quarto--tinytex-updating t)
  (setq metal-quarto--tinytex-after-update after-callback)
  (let ((buf (get-buffer-create "*TinyTeX Update*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "═══ Mise à jour TinyTeX ═══  %s\n\n"
                        (format-time-string "%Y-%m-%d %H:%M:%S")))))
    (message "⟳ MetalEmacs : Mise à jour TinyTeX en cours...")
    (let ((proc (make-process
                 :name "metal-tinytex-update"
                 :buffer buf
                 :command '("quarto" "install" "tinytex" "--update-path" "--no-prompt")
                 :filter #'metal-quarto--tinytex-filter
                 :sentinel #'metal-quarto--tinytex-sentinel)))
      (display-buffer buf '(display-buffer-at-bottom . ((window-height . 8))))
      proc)))

(defun metal-quarto--ensure-tinytex (&optional after-callback)
  "Vérifie que TinyTeX est à jour avant un rendu.
Si une mise à jour est nécessaire, la lance de façon asynchrone et
appelle AFTER-CALLBACK une fois terminée.
Retourne t si le rendu peut continuer immédiatement, nil s'il faut attendre."
  (cond
   ;; Déjà vérifié cette session → continuer
   (metal-quarto--tinytex-ok t)
   ;; Mise à jour déjà en cours → attendre
   (metal-quarto--tinytex-updating
    (message "⟳ MetalEmacs : Mise à jour TinyTeX en cours, patientez...")
    nil)
   ;; tlmgr ou quarto absent → on laisse Quarto gérer
   ((not (and (executable-find "tlmgr") (executable-find "quarto")))
    (setq metal-quarto--tinytex-ok t)
    t)
   ;; Pas de décalage → tout va bien
   ((not (metal-quarto--tinytex-obsolete-p))
    (setq metal-quarto--tinytex-ok t)
    t)
   ;; Décalage détecté → lancer la mise à jour asynchrone
   (t
    (metal-quarto--tinytex-reinstall-async after-callback)
    nil)))

;; -----------------------------------------------------------------------
;; Vérification au démarrage d'Emacs
;; -----------------------------------------------------------------------

(defun metal-quarto--check-tinytex-at-startup ()
  "Vérifie TinyTeX au démarrage d'Emacs.
Étape 1 : compare l'année TeX Live locale à l'année courante (instantané).
Étape 2 : si différentes, contacte le dépôt distant (asynchrone) pour confirmer.
Étape 3 : si obsolète, demande confirmation à l'utilisateur."
  (when (and (executable-find "quarto")
             (executable-find "tlmgr")
             (not metal-quarto--tinytex-ok))
    (let ((annee-texlive (metal-quarto--tinytex-annee-locale))
          (annee-courante (string-to-number (format-time-string "%Y"))))
      (if (or (not annee-texlive)
              (>= annee-texlive annee-courante))
          ;; Même année → pas besoin de vérifier le réseau
          (setq metal-quarto--tinytex-ok t)
        ;; Année différente → vérifier auprès du dépôt distant
        (let ((proc (start-process "metal-tinytex-check" "*TinyTeX Check*"
                                   "bash" "-c" "tlmgr update --list 2>&1 | head -20")))
          (set-process-sentinel
           proc
           (lambda (p _event)
             (when (and (eq (process-status p) 'exit)
                        (buffer-live-p (process-buffer p)))
               (let ((output (with-current-buffer (process-buffer p)
                               (buffer-string))))
                 (kill-buffer (process-buffer p))
                 (if (string-match-p "is older than remote repository" output)
                     ;; Confirmé obsolète → demander à l'utilisateur
                     (if (y-or-n-p
                          (format "MetalEmacs : TinyTeX (TeX Live %d) est obsolète. Mettre à jour ? "
                                  annee-texlive))
                         (metal-quarto--tinytex-reinstall-async)
                       (message "MetalEmacs : Mise à jour reportée. Elle sera relancée au prochain F8."))
                   ;; Le dépôt n'a pas encore basculé → tout va bien
                   (setq metal-quarto--tinytex-ok t)))))))))))

(add-hook 'emacs-startup-hook #'metal-quarto--check-tinytex-at-startup)

;;; ═══════════════════════════════════════════════════════════════════
;;; Pliage avec outline-minor-mode
;;; ═══════════════════════════════════════════════════════════════════

;; Activation de outline-minor-mode dans markdown/quarto
(add-hook 'markdown-mode-hook #'outline-minor-mode)

;; Titres markdown (un ou plusieurs #)
(setq markdown-mode-outline-regexp "^#+ ")

;; TAB : plier/déplier la section courante
(defun metal--yas-deployable-p ()
  "Retourne non nil si un modèle YASnippet peut être déployé au point.
La vérification est protégée : si YASnippet est absent ou si son API
interne change, la fonction retourne nil sans provoquer d'erreur."
  (and (bound-and-true-p yas-minor-mode)
       (fboundp 'yas--templates-for-key-at-point)
       (yas--templates-for-key-at-point)
       t))

(defun metal-outline-cycle ()
  "Sur un titre : faire défiler l'état de la section.
Le cycle passe par trois états : repliée, sous-titres visibles, puis
entièrement déployée ; l'état intermédiaire est sauté lorsque la section
ne contient aucun sous-titre.  Ailleurs, déployer le modèle YASnippet
dont l'abréviation précède le point, s'il en existe un ; sinon, TAB
normal."
  (interactive)
  (cond
   ((and outline-minor-mode
         (save-excursion
           (beginning-of-line)
           (looking-at outline-regexp)))
    (if (fboundp 'outline-cycle)
        (outline-cycle)
      (outline-toggle-children)))
   ((metal--yas-deployable-p)
    (yas-expand))
   (t
    (indent-for-tab-command))))

(define-key outline-minor-mode-map (kbd "<tab>") #'metal-outline-cycle)
(define-key outline-minor-mode-map (kbd "TAB")   #'metal-outline-cycle)

(add-hook 'outline-minor-mode-hook
          (lambda ()
            (setq-local minor-mode-overriding-map-alist
                        (list (cons 'outline-minor-mode
                                    outline-minor-mode-map)))))

;; S-TAB : plier tout ou tout déplier
(defvar-local metal-outline-global-state nil
  "Niveau de titre actuellement affiché par Maj-Tab, ou nil.
nil signifie que le tampon n'a pas encore été plié par Maj-Tab (ou
qu'il est entièrement déployé) ; sinon, c'est le niveau le plus
profond dont les titres sont visibles.  Propre à chaque tampon.")

(defun metal-outline--titres ()
  "Retourner la liste des titres Markdown du tampon, en ordre.
Chaque élément est (POSITION . NIVEAU), NIVEAU étant le nombre de `#'.
La front matter YAML et les blocs de code (où `# ...' est un
commentaire Python, pas un titre) sont ignorés.  Le repérage est fait
ici plutôt que par `outline-level' : sous polymode, markdown-mode
croit parfois un titre situé dans un bloc de code et lui donne le
niveau 7, ce qui le fait disparaître au pliage."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      ;; Sauter la front matter YAML.
      (when (looking-at "^---[ \t]*$")
        (forward-line 1)
        (if (re-search-forward "^\\(---\\|\\.\\.\\.\\)[ \t]*$" nil t)
            (forward-line 1)
          (goto-char (point-min))))
      (let ((titres nil)
            (cloture nil))
        (while (not (eobp))
          (cond
           ;; Fin d'un bloc de code ouvert.
           (cloture
            (when (looking-at (concat "^[ \t]*" (regexp-quote cloture) "[ \t]*$"))
              (setq cloture nil)))
           ;; Début d'un bloc de code (``` ou ~~~).
           ((looking-at "^[ \t]*\\(```+\\|~~~+\\)")
            (setq cloture (match-string 1)))
           ;; Titre Markdown.
           ((looking-at "^\\(#+\\)[ \t]")
            (push (cons (point) (length (match-string 1))) titres)))
          (forward-line 1))
        (nreverse titres)))))

(defun metal-outline--plier-au-niveau (titres niveau)
  "Plier le tampon en ne laissant visibles que les TITRES de niveau <= NIVEAU.
TITRES est la liste retournée par `metal-outline--titres'."
  (save-restriction
    (widen)
    (when titres
      ;; Tout cacher à partir du premier titre...
      (outline-flag-region (caar titres) (point-max) t)
      ;; ...puis rendre visible la ligne de chaque titre retenu.
      (dolist (titre titres)
        (when (<= (cdr titre) niveau)
          (let ((debut (car titre)))
            (outline-flag-region
             (if (> debut (point-min)) (1- debut) debut)
             (save-excursion (goto-char debut) (line-end-position))
             nil)))))))

(defun metal-outline-shifttab ()
  "Parcourir les niveaux de titres du document.
Le premier appel plie tout et n'affiche que le plus haut niveau présent
(les `#' s'il y en a, sinon les `##', etc.).  Chaque appel suivant
ajoute le niveau inférieur : `#' et `##', puis `#', `##' et `###', etc.
Lorsque tous les niveaux sont affichés, l'appel suivant replie tout et
revient au plus haut niveau.  S'il n'existe qu'un seul niveau de titres,
Maj-Tab alterne entre ce niveau et le document entièrement déployé."
  (interactive)
  (let* ((titres (metal-outline--titres))
         (niveaux (sort (delete-dups (mapcar #'cdr titres)) #'<))
         (courant metal-outline-global-state)
         (suivant (and courant (car (seq-filter (lambda (n) (> n courant))
                                                niveaux)))))
    (cond
     ((null titres)
      (message "Aucun titre dans ce document."))
     ;; Un seul niveau : alterner entre plié et déployé.
     ((and courant (null (cdr niveaux)))
      (outline-show-all)
      (setq metal-outline-global-state nil))
     ;; Niveau suivant disponible : l'ajouter.
     (suivant
      (metal-outline--plier-au-niveau titres suivant)
      (setq metal-outline-global-state suivant))
     ;; Premier appel, ou tous les niveaux déjà affichés : revenir au haut.
     (t
      (metal-outline--plier-au-niveau titres (car niveaux))
      (setq metal-outline-global-state (car niveaux))))))

;; Désactivé pour essayer le comportement standard : Maj-Tab revient à
;; `markdown-shifttab' (cycle OVERVIEW → CONTENTS → SHOW ALL de markdown-mode).
;; Pour retrouver le parcours niveau par niveau, décommenter la ligne suivante.
;; (define-key outline-minor-mode-map (kbd "<backtab>") #'metal-outline-shifttab)

;; M-up / M-down : déplacer une section (diapositive) vers le haut/bas
(define-key outline-minor-mode-map (kbd "M-<up>")   #'outline-move-subtree-up)
(define-key outline-minor-mode-map (kbd "M-<down>") #'outline-move-subtree-down)

;;; ═══════════════════════════════════════════════════════════════════
;;; Pliage automatique à l'ouverture des .qmd
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-outline-initial-level 1
  "Niveau de titre à garder visible au chargement.
1 = seuls les titres `#` restent visibles, 2 = `##` aussi, etc.")

(defun metal--collapse-buffer-on-open ()
  "Activer outline-minor-mode et plier le buffer si c'est un .qmd."
  (when (and buffer-file-name
             (string-match-p "\\.qmd\\'" buffer-file-name))
    (outline-minor-mode 1)
    (setq-local markdown-mode-outline-regexp "^#+ ")
    (let ((buf (current-buffer)))
      (run-with-idle-timer
       0.1 nil
       (lambda ()
         (when (buffer-live-p buf)
           (with-current-buffer buf
             (save-excursion
               (goto-char (point-min))
               (outline-hide-body)))))))))

(add-hook 'markdown-mode-hook #'metal--collapse-buffer-on-open)

;;; ═══════════════════════════════════════════════════════════════════
;;; Projet Quarto et rendu
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-quarto-modeles-dir
  (expand-file-name "~/Documents/MetalEmacs/modeles/")
  "Dossier des modèles Quarto personnels.
Un modèle trouvé ici l'emporte sur celui livré avec MetalEmacs (sous-dossier
`modeles/' de `user-emacs-directory'), suivant la même convention que les
profils agentiques : une personnalisation survit ainsi aux mises à jour.")

(defun metal-quarto--auteur ()
  "Nom de l'auteur à inscrire dans un nouvel en-tête.
Le nom complet du compte (`user-full-name') s'il ressemble à un vrai nom
\(au moins deux mots) ; sinon « Auteur », à remplacer à la main."
  (if (and (stringp user-full-name)
           (string-match-p "[[:alpha:]]+[[:space:]]+[[:alpha:]]" user-full-name))
      (string-trim user-full-name)
    "Auteur"))

(defun metal-quarto--modele-remplir (texte)
  "Remplacer dans TEXTE les champs d'un modèle : {{auteur}}."
  (replace-regexp-in-string "{{auteur}}" (metal-quarto--auteur) texte t t))

(defun metal-quarto--modele (nom)
  "Retourner le contenu du modèle NOM, personnel d'abord, livré ensuite.
Signale une erreur si aucun des deux n'existe : mieux vaut un message clair
qu'un document plausible mais faux, produit par un gabarit de secours qui
aurait divergé du modèle réel."
  (let ((perso (expand-file-name nom metal-quarto-modeles-dir))
        (livre (expand-file-name (concat "modeles/" nom) user-emacs-directory)))
    (cond
     ((file-exists-p perso) (metal-quarto--modele-remplir
                             (with-temp-buffer (insert-file-contents perso)
                                               (buffer-string))))
     ((file-exists-p livre) (metal-quarto--modele-remplir
                             (with-temp-buffer (insert-file-contents livre)
                                               (buffer-string))))
     (t (user-error "Modèle Quarto introuvable : %s (cherché dans %s et %s)"
                    nom metal-quarto-modeles-dir
                    (expand-file-name "modeles/" user-emacs-directory))))))

(defun metal-quarto-front-matter-document (&optional titre)
  "Front matter complète d'un document Quarto autonome, avec TITRE.
Le corps de la configuration vient de `modeles/quarto-config.txt', le même
fichier que celui écrit dans `_metadata.yml' par
`metal-quarto--creer-metadata' : document autonome et document réparti sur
plusieurs fichiers ne peuvent donc pas diverger."
  (concat "---\n"
          "title: \"" (or titre "Titre") "\"\n"
          "author: \"" (metal-quarto--auteur) "\"\n"
          ;; « today » : Quarto inscrit la date du rendu, dans la langue
          ;; du document (lang: fr → « 20 décembre 2026 »).
          "date: today\n"
          (metal-quarto--modele "quarto-config.txt")
          "---\n\n"))

(defun metal-quarto--creer-metadata (dir)
  "Écrire `_metadata.yml' dans DIR avec la configuration documentaire MetalEmacs.
Retourne le chemin du fichier écrit.  Écrase sans demander : les appelants
vérifient l'état du dossier avant d'appeler.

Le contenu est celui de `modeles/quarto-config.txt', sans titre ni délimiteurs
`---' : c'est la seule différence avec la front matter d'un document autonome,
que `metal-quarto-front-matter-document' compose à partir du même modèle.

Le fichier `_metadata.yml' applique des options communes à tous les .qmd du
dossier sans transformer celui-ci en projet Quarto (ce qui forcerait la
validation YAML de tous les .qmd voisins, y compris les brouillons).  Il
n'est destiné qu'aux documents répartis sur plusieurs fichiers ; un document
autonome porte sa propre front matter.

Les ressources `metal-boites.lua' et `metal-tcolorbox.sty' doivent se trouver
dans le même dossier : c'est `metal-dashboard--copier-ressources-quarto' qui
s'en charge à la création du document.

La police de caractères n'est pas précisée : le moteur LaTeX par défaut
\(pdflatex\) utilisera Latin Modern, garanti présent sur toute distribution.
Pour une autre police, ajouter `pdf-engine: xelatex' et `mainfont:' au modèle."
  (let ((file (expand-file-name "_metadata.yml" dir)))
    (with-temp-file file
      (insert (metal-quarto--modele "quarto-config.txt")))
    file))

(defvar metal-quarto-dossiers-chapitres
  '("Chapitres" "Fichiers")
  "Noms possibles du sous-dossier des fichiers d'un document multifichiers.
Le premier sert de valeur par défaut à l'invite de création.")

(defun metal-quarto--dossier-chapitres-p (dir)
  "Vrai si DIR est le sous-dossier des fichiers d'un document multifichiers.
Deux conditions : son nom figure dans `metal-quarto-dossiers-chapitres', et
son parent porte un `_metadata.yml' complet."
  (let* ((nu     (directory-file-name (expand-file-name dir)))
         (nom    (file-name-nondirectory nu))
         (parent (file-name-directory nu)))
    (and parent
         (member nom metal-quarto-dossiers-chapitres)
         (file-exists-p (expand-file-name "_metadata.yml" parent))
         t)))

(defun metal-quarto--ajouter-include (chapitre)
  "Ajouter un `include' de CHAPITRE au document maître, si celui-ci est repérable.
Le maître est le seul .qmd présent à la racine du document multifichiers.
En cas d'ambiguïté — aucun ou plusieurs .qmd — rien n'est modifié : mieux
vaut laisser l'auteur composer sa table des matières que se tromper de
fichier."
  (let* ((dir     (file-name-directory chapitre))
         (dossier (file-name-nondirectory (directory-file-name dir)))
         (racine  (file-name-directory (directory-file-name dir)))
         (maitres (and racine (directory-files racine t "\\.qmd\\'"))))
    (when (= (length maitres) 1)
      (let ((ligne (format "{{< include %s/%s >}}"
                           dossier (file-name-nondirectory chapitre))))
        (with-current-buffer (find-file-noselect (car maitres))
          (goto-char (point-max))
          (unless (save-excursion (search-backward ligne nil t))
            (unless (bolp) (insert "\n"))
            (insert ligne "\n")
            (save-buffer)
            (message "↳ include ajouté à %s"
                     (file-name-nondirectory (car maitres)))))))))

(defun metal-quarto-contexte-dossier (dir)
  "Déterminer comment traiter un nouveau .qmd créé dans DIR.

La règle, dans l'ordre :

  sous-dossier des chapitres  → `chapitre' : pas de front matter
  dossier VIDE                → `vierge'   : proposer un multifichiers
  `_metadata.yml' sur place   → `metadata' : pas de front matter
  sinon                       → nil        : front matter complète

Autrement dit : un dossier deja peuple donne un document autonome avec sa
front matter, SAUF si un `_metadata.yml' y fournit deja la configuration —
inutile alors de la dupliquer dans chaque document.

`chapitre' vient en premier parce que le sous-dossier des chapitres est
vide au moment ou l'on y cree le premier fichier : sans cette priorite,
la regle du dossier vide y proposerait un second document multifichiers
a l'interieur du premier.  Un fichier de chapitre n'etant jamais rendu
seul — il est inclus dans le maitre — l'absence de front matter y est
correcte.

Un `_quarto.yml' d'un ancetre n'est pas examine : seul compte ce que
contient le dossier lui-meme."
  (cond
   ((metal-quarto--dossier-chapitres-p dir) 'chapitre)
   ((null (directory-files dir nil "\\`[^.]" t)) 'vierge)
   ((file-exists-p (expand-file-name "_metadata.yml" dir)) 'metadata)
   (t nil)))

(defun metal-quarto--front-matter-end ()
  "Position de la fin du front matter YAML (le second `---'), ou nil.
Le front matter doit commencer à la toute première ligne du fichier."
  (save-restriction
    (widen)                       ; polymode : sortir du narrowing de chunk
    (save-excursion
      (goto-char (point-min))
      (when (looking-at "---[ \t]*$")
        (forward-line 1)
        (when (re-search-forward "^\\(---\\|\\.\\.\\.\\)[ \t]*$" nil t)
          (match-beginning 0))))))

(defun metal-quarto--detect-output-format ()
  "Détecte le format de sortie depuis le YAML front-matter.
La recherche est BORNÉE au front matter (entre les deux `---'
initiaux) : les mentions de formats dans le corps du document —
exemples de code, documentation — ne comptent pas.
Si plusieurs formats sont déclarés sous `format:', c'est le PREMIER
dans l'ordre du document qui gagne."
  (save-restriction
    (widen)                       ; polymode : sortir du narrowing de chunk
    (let ((fin (metal-quarto--front-matter-end)))
      (when fin
        (save-excursion
          (goto-char (point-min))
        ;; Forme inline : format: beamer
        (cond
         ((re-search-forward "^format:[ \t]*beamer" fin t) 'beamer)
         ((re-search-forward "^format:[ \t]*pdf" fin t) 'pdf)
         ((re-search-forward "^format:[ \t]*html" fin t) 'html)
         ;; Forme bloc : premier format déclaré dans le front matter
         (t
          (let ((meilleur nil) (pos-min most-positive-fixnum))
            (dolist (paire '(("^  beamer:" . beamer)
                             ("^  pdf:" . pdf)
                             ("^  html:" . html)))
              (save-excursion
                (goto-char (point-min))
                (when (and (re-search-forward (car paire) fin t)
                           (< (match-beginning 0) pos-min))
                  (setq pos-min (match-beginning 0)
                        meilleur (cdr paire)))))
            meilleur))))))))

(defvar metal-quarto-delai-rafraichissement-treemacs 1.0
  "Délai d'inactivité, en secondes, avant de redessiner Treemacs.
Laisse retomber la rafale d'événements de fichiers produite par un rendu
Quarto avant de reconstruire l'arbre.")

(defun metal-quarto--rafraichir-treemacs ()
  "Redessiner Treemacs après un rendu Quarto.
Le rendu crée et détruit une rafale de fichiers — PDF, dossier `_files',
`mediabag', intermédiaires dans `.quarto' — qui laissent l'affichage
incohérent.

Le rafraîchissement est différé par un minuteur d'inactivité plutôt
qu'exécuté directement dans la sentinelle du processus : appelé pendant
que les événements de fichiers arrivent encore, il entre en concurrence
avec les minuteurs internes de Treemacs — dont
`treemacs--apply-annotations-deferred', qui échoue alors sur des
positions de nœuds devenues nulles.

Le redessin a lieu dans la fenêtre Treemacs sélectionnée, suivant la même
convention que `metal-treemacs-configurer-repli' : `treemacs-refresh'
attend un contexte de fenêtre, pas seulement un tampon courant.

Sans effet si Treemacs n'est pas chargé ou pas affiché."
  (when (and (fboundp 'treemacs-get-local-window)
             (fboundp 'treemacs-refresh))
    (run-with-idle-timer
     metal-quarto-delai-rafraichissement-treemacs nil
     (lambda ()
       (let ((fenetre (and (fboundp 'treemacs-get-local-window)
                           (treemacs-get-local-window))))
         (when (window-live-p fenetre)
           (with-selected-window fenetre
             (let ((inhibit-message t))
               (treemacs-refresh)))))))))

(defun metal-quarto-produire-document ()
  "Produire le document à partir du fichier Quarto courant.
Détecte le format de sortie dans l'en-tête YAML (beamer/pdf/html) et
force `quarto render' vers ce format ; à défaut, laisse Quarto décider.
Vérifie TinyTeX avant le rendu : si une mise à jour est nécessaire, le
rendu est relancé automatiquement après.

Le rendu est asynchrone (Emacs reste disponible). À la fin, le code de
sortie est vérifié : en cas de succès, le buffer `*Quarto Render*' est
fermé et un message de confirmation s'affiche ; en cas d'échec, le
buffer reste visible avec le code d'erreur."
  (interactive)
  (when buffer-file-name
    (let ((buf (current-buffer)))
      (if (metal-quarto--ensure-tinytex
           (lambda ()
             (when (buffer-live-p buf)
               (with-current-buffer buf
                 (metal-quarto-produire-document)))))
          ;; TinyTeX OK → procéder au rendu
          (progn
            (save-buffer)
            (let* ((file   buffer-file-name)
                   (dir    (file-name-directory file))
                   (name   (file-name-nondirectory file))
                   (format (metal-quarto--detect-output-format))
                   (args   (append (list "render" name)
                                   (pcase format
                                     ('beamer '("--to" "beamer"))
                                     ('pdf    '("--to" "pdf"))
                                     ('html   '("--to" "html"))
                                     (_       nil))))
                   (default-directory dir)
                   (output-buf (get-buffer-create "*Quarto Render*")))
              (with-current-buffer output-buf
                (let ((inhibit-read-only t)) (erase-buffer)))
              (message "Quarto: rendu de %s (%s)..."
                       name (or format "format par défaut"))
              (make-process
               :name "quarto-render"
               :buffer output-buf
               :command (cons "quarto" args)
               :sentinel
               (lambda (proc _event)
                 (when (memq (process-status proc) '(exit signal))
                   (let ((code (process-exit-status proc)))
                     (if (zerop code)
                         (progn
                           (when (buffer-live-p output-buf)
                             (kill-buffer output-buf))
                           (message "Quarto: rendu terminé pour %s" name)
                           (metal-quarto--rafraichir-treemacs))
                       (message "Quarto: ERREUR (code %d) pour %s" code name)
                       (when (buffer-live-p output-buf)
                         (display-buffer output-buf)))))))))
        ;; TinyTeX en cours de mise à jour → message déjà affiché
        nil))))

(defun metal-quarto-produire-manuscrit-pul ()
  "Produire la version Word (manuscrit PUL) du fichier Quarto courant.
Force `quarto render --to docx', ce qui ignore tout format PDF hérité
d'un en-tête de document ou d'un fichier de projet (`_quarto.yml',
`_metadata.yml'). LuaLaTeX n'est donc jamais appelé : le manuscrit Word
est produit sans dépendre de TinyTeX.

Le rendu est asynchrone. À la fin, le code de sortie est vérifié : en
cas de succès, le buffer `*Quarto Render*' est fermé et un message de
confirmation s'affiche ; en cas d'échec, le buffer reste visible avec
le code d'erreur."
  (interactive)
  (when buffer-file-name
    (save-buffer)
    (let* ((file       buffer-file-name)
           (dir        (file-name-directory file))
           (name       (file-name-nondirectory file))
           (default-directory dir)
           (output-buf (get-buffer-create "*Quarto Render*")))
      (with-current-buffer output-buf
        (let ((inhibit-read-only t)) (erase-buffer)))
      (message "Quarto: production du manuscrit Word (%s)..." name)
      (make-process
       :name "quarto-render-docx"
       :buffer output-buf
       :command (list "quarto" "render" name "--to" "docx")
       :sentinel
       (lambda (proc _event)
         (when (memq (process-status proc) '(exit signal))
           (let ((code (process-exit-status proc)))
             (if (zerop code)
                 (progn
                   (when (buffer-live-p output-buf)
                     (kill-buffer output-buf))
                   (message "Quarto: manuscrit Word terminé pour %s" name)
                   (metal-quarto--rafraichir-treemacs))
               (message "Quarto: ERREUR (code %d) pour %s" code name)
               (when (buffer-live-p output-buf)
                 (display-buffer output-buf))))))))))

;; Raccourcis clavier
(with-eval-after-load 'quarto-mode
  (define-key poly-quarto-mode-map (kbd "<S-f8>") #'quarto-preview)
  (define-key poly-quarto-mode-map (kbd "<f8>") #'metal-quarto-produire-document))

;; Raccourci global F8
(global-set-key (kbd "<f8>") #'metal-quarto-produire-document)

;;; ═══════════════════════════════════════════════════════════════════
;;; Formatage : helpers
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-quarto--wrap-or-insert (before after)
  "Entoure la région active avec BEFORE et AFTER, ou insère autour du point."
  (if (use-region-p)
      (let ((beg (region-beginning))
            (end (region-end)))
        (save-excursion
          (goto-char end) (insert after)
          (goto-char beg) (insert before)))
    (insert before after)
    (backward-char (length after))))

(defun metal-quarto-bold ()
  "Gras (**...**) sur la région ou le mot au point (toggle).
Gère également le cas du passage gras+italique (***w***)."
  (interactive)
  (let ((delim "**"))
    ;; Détection spéciale : si on est déjà en *w* et qu'on appuie sur Gras,
    ;; on veut passer à ***w*** et non **(*w*)**
    (if (and (use-region-p)
             (let* ((beg (region-beginning))
                    (end (region-end))
                    (len1 (length "*"))
                    (len2 (length "**"))
                    (len3 (length "***")))
               (and (>= beg len1)
                    (<= (+ end len1) (point-max))
                    (string= (buffer-substring-no-properties (- beg len1) beg) "*")
                    (string= (buffer-substring-no-properties end (+ end len1)) "*")
                    ;; Mais pas déjà **w** ni ***w***
                    (not (and (>= beg len2)
                              (string= (buffer-substring-no-properties (- beg len2) beg) "**")
                              (string= (buffer-substring-no-properties end (+ end len2)) "**")))
                    (not (and (>= beg len3)
                              (string= (buffer-substring-no-properties (- beg len3) beg) "***")
                              (string= (buffer-substring-no-properties end (+ end len3)) "***"))))))
        ;; On est dans *w* : on ajoute ** externe ⇒ ***w***
        (let ((beg (region-beginning))
              (end (region-end)))
          (save-excursion
            (goto-char end) (insert "**")
            (goto-char beg) (insert "**")))
      ;; Autres cas gérés par le toggle générique
      (my/org-toggle-wrap-with delim))))

(defun metal-quarto-italic ()
  "Italique (*...*) sur la région ou le mot au point (toggle).
Gère également le cas du passage gras+italique (***w***)."
  (interactive)
  (let ((delim "*"))
    ;; Détection spéciale : si on est déjà en **w** et qu'on appuie sur Italique,
    ;; on veut passer à ***w*** et non *(**w**)*
    (if (and (use-region-p)
             (let* ((beg (region-beginning))
                    (end (region-end))
                    (len2 (length "**"))
                    (len3 (length "***")))
               (and (>= beg len2)
                    (<= (+ end len2) (point-max))
                    (string= (buffer-substring-no-properties (- beg len2) beg) "**")
                    (string= (buffer-substring-no-properties end (+ end len2)) "**")
                    ;; Mais pas déjà ***w***
                    (not (and (>= beg len3)
                              (string= (buffer-substring-no-properties (- beg len3) beg) "***")
                              (string= (buffer-substring-no-properties end (+ end len3)) "***"))))))
        ;; On est dans **w** : on ajoute un * externe ⇒ ***w***
        (save-excursion
          (goto-char end) (insert "*")
          (goto-char beg) (insert "*"))
      ;; Autres cas gérés par le toggle générique
      (my/org-toggle-wrap-with delim))))

(defconst metal-quarto-underline-ouvrant "["
  "Marqueur ouvrant du soulignement Pandoc.")

(defconst metal-quarto-underline-fermant "]{.underline}"
  "Marqueur fermant du soulignement Pandoc.")

(defconst metal-quarto-underline-regexp
  "\\[\\([^][]*\\)\\]{\\.underline}"
  "Expression régulière reconnaissant un soulignement Pandoc complet.
Le groupe 1 capture le texte souligné.  Les crochets internes sont
exclus, ce qui évite de confondre la construction avec un lien Markdown
imbriqué.")

(defun metal-quarto--underline-englobant ()
  "Retourne le soulignement Pandoc contenant le point, ou nil.
La valeur est la liste (DÉBUT FIN DÉBUT-TEXTE FIN-TEXTE), positions du
marqueur complet puis du seul texte souligné.

On balaie la ligne à la recherche de la construction entière plutôt que
de chercher le crochet ouvrant en arrière : un lien Markdown
[texte](url) ou un span portant une autre classe ne peuvent ainsi pas
être pris pour un soulignement."
  (save-excursion
    (let ((pos (point))
          (fin-ligne (line-end-position))
          (trouve nil))
      (goto-char (line-beginning-position))
      (while (and (not trouve)
                  (re-search-forward metal-quarto-underline-regexp fin-ligne t))
        (when (and (<= (match-beginning 0) pos)
                   (>= (match-end 0) pos))
          (setq trouve (list (match-beginning 0) (match-end 0)
                             (match-beginning 1) (match-end 1)))))
      trouve)))

(defun metal-quarto--underline-poser (debut fin)
  "Entoure la région DEBUT..FIN des marqueurs de soulignement."
  (save-excursion
    (goto-char fin)   (insert metal-quarto-underline-fermant)
    (goto-char debut) (insert metal-quarto-underline-ouvrant)))

(defun metal-quarto--underline-retirer (englobant)
  "Retire les marqueurs du soulignement décrit par ENGLOBANT.
Le marqueur fermant est supprimé en premier : effacer l'ouvrant
d'abord décalerait toutes les positions suivantes."
  (let ((debut (nth 0 englobant))
        (fin (nth 1 englobant))
        (debut-texte (nth 2 englobant))
        (fin-texte (nth 3 englobant)))
    (save-excursion
      (delete-region fin-texte fin)
      (delete-region debut debut-texte))))

(defun metal-quarto-underline ()
  "Bascule le soulignement sur la région ou le mot au point.
Produit la syntaxe native de Pandoc, [texte]{.underline}, et non du
LaTeX brut.

La distinction est essentielle : Pandoc ne charge le paquet `ulem' que
lorsqu'il reconnaît lui-même un soulignement dans le Markdown.  Un
\\uline{...} écrit à la main lui échappe — il le recopie tel quel dans
le .tex sans charger le paquet, et LuaLaTeX s'arrête sur « Undefined
control sequence ».  La syntaxe native produit le même \\uline{} en
LaTeX, mais avec le paquet chargé, et un span de classe `underline' en
HTML."
  (interactive)
  (let ((englobant (metal-quarto--underline-englobant)))
    (cond
     ;; Déjà souligné : on retire
     (englobant
      (metal-quarto--underline-retirer englobant))
     ;; Région active : on l'entoure
     ((use-region-p)
      (when (fboundp 'trim-selection-to-word-boundaries)
        (trim-selection-to-word-boundaries))
      (metal-quarto--underline-poser (region-beginning) (region-end)))
     ;; Sinon le mot au point
     (t
      (let ((bornes (bounds-of-thing-at-point 'word)))
        (if bornes
            (metal-quarto--underline-poser (car bornes) (cdr bornes))
          ;; Aucun mot : poser les marqueurs vides, point à l'intérieur
          (insert metal-quarto-underline-ouvrant
                  metal-quarto-underline-fermant)
          (goto-char (- (point)
                        (length metal-quarto-underline-fermant)))))))))

;;; --- Conversion de l'ancienne syntaxe ------------------------------

(defconst metal-quarto--uline-regexp
  "\\\\uline{\\([^{}]*\\)}"
  "Expression régulière reconnaissant un \\uline{...} littéral.")

(defun metal-quarto--dans-du-code-p ()
  "Retourne non-nil si le point se trouve dans du code littéral.
Vrai entre deux accents graves sur la même ligne, ou dans un bloc de
code délimité par des lignes de trois accents graves.  Ces occurrences
documentent la syntaxe au lieu de l'employer : les convertir
défigurerait le texte."
  (or
   ;; Nombre impair d'accents graves avant le point sur la ligne
   (cl-oddp (count ?` (buffer-substring-no-properties
                       (line-beginning-position) (point))))
   ;; Nombre impair de délimiteurs de bloc au-dessus
   (cl-oddp (save-excursion
              (let ((limite (point))
                    (n 0))
                (goto-char (point-min))
                (while (re-search-forward "^[ \t]*```" limite t)
                  (setq n (1+ n)))
                n)))))

(defun metal-quarto-convertir-uline (dossier)
  "Convertit \\uline{texte} en [texte]{.underline} dans les .qmd de DOSSIER.
Balaie récursivement DOSSIER.  Les occurrences situées dans du code
littéral sont laissées telles quelles : elles documentent la syntaxe au
lieu de l'employer.  Les fichiers modifiés sont enregistrés et un
rapport s'affiche."
  (interactive "DDossier à convertir : ")
  (let ((fichiers (directory-files-recursively dossier "\\.qmd\\'"))
        (rapport nil)
        (total 0))
    (dolist (f fichiers)
      (let ((n 0))
        (with-current-buffer (find-file-noselect f)
          (save-excursion
            (goto-char (point-min))
            (while (re-search-forward metal-quarto--uline-regexp nil t)
              (let ((texte (match-string 1))
                    (debut (match-beginning 0))
                    (fin (match-end 0)))
                (save-excursion
                  (goto-char debut)
                  (unless (metal-quarto--dans-du-code-p)
                    (delete-region debut fin)
                    (insert metal-quarto-underline-ouvrant texte
                            metal-quarto-underline-fermant)
                    (setq n (1+ n)))))))
          (when (> n 0)
            (save-buffer)
            (setq total (+ total n))
            (push (format "  %2d  %s" n (file-relative-name f dossier))
                  rapport)))))
    (if (null rapport)
        (message "Aucun \\uline{} à convertir dans %s" dossier)
      (with-current-buffer (get-buffer-create "*Conversion uline*")
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert (format "%d soulignement%s converti%s dans %d fichier%s\n\n"
                          total (if (> total 1) "s" "") (if (> total 1) "s" "")
                          (length rapport) (if (> (length rapport) 1) "s" "")))
          (insert (mapconcat #'identity (nreverse rapport) "\n") "\n")))
      (display-buffer "*Conversion uline*")
      (message "%d soulignement(s) converti(s)" total))))

(defun metal-quarto-strike ()
  "Bascule le barré en Markdown (~~...~~) sur la région ou le mot au point."
  (interactive)
  (my/org-toggle-wrap-with "~~"))

(defun metal-quarto-code ()
  "Code inline (`...`) sur la région ou le mot au point (toggle)."
  (interactive)
  (my/org-toggle-wrap-with "`"))

(defun metal-quarto-code-block ()
  "Insère un bloc de code clôturé pour Quarto/Markdown."
  (interactive)
  (let ((lang (read-string "Langage (vide pour aucun) : ")))
    (insert "```" lang "\n")
    (save-excursion
      (insert "\n```"))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Documentation et aide
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-quarto-doc-buffer ()
  "Ouvrir le guide officiel Quarto.
Si xwidget-webkit est disponible, l'ouvrir dans Emacs, sinon navigateur externe."
  (interactive)
  (let ((url "https://quarto.org/docs/guide/"))
    (cond
     ((and (featurep 'xwidget-internal)
           (display-graphic-p)
           (fboundp 'xwidget-webkit-browse-url))
      (require 'xwidget)
      (xwidget-webkit-browse-url url))
     (t
      (browse-url url)))))

(defun metal-quarto-open-cheatsheet ()
  "Ouvre la feuille de référence quarto-aide-memoire.pdf dans Emacs."
  (interactive)
  (let ((pdf-file (expand-file-name "aide-memoire-qmd.pdf" user-emacs-directory)))
    (if (file-exists-p pdf-file)
        (find-file pdf-file)
      (user-error "Fichier introuvable : %s" pdf-file))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Encadrés (callouts) Quarto
;;; ═══════════════════════════════════════════════════════════════════

(defconst metal-quarto-callout-types
  '(("Note"      . "note")
    ("Conseil"   . "tip")
    ("Avertissement" . "warning")
    ("Important" . "important")
    ("Attention" . "caution"))
  "Encadrés (callouts) Quarto : libellé français vers classe Quarto.
Quarto impose les classes anglaises (.callout-note, etc.) ; seuls les
libellés présentés à l'utilisateur sont en français.")

(defun metal-quarto--inserer-callout (type)
  "Insère un encadré Quarto de type TYPE.
Si une région est active, son contenu devient le corps de l'encadré ;
sinon, insère un gabarit vide avec le point positionné dans le corps."
  (if (use-region-p)
      (let* ((beg (region-beginning))
             (end (region-end))
             (contenu (string-trim (buffer-substring-no-properties beg end))))
        (delete-region beg end)
        (goto-char beg)
        (insert (format "::: {.callout-%s}\n%s\n:::\n" type contenu)))
    (let ((debut (point)))
      (insert (format "::: {.callout-%s}\n\n:::\n" type))
      ;; Replacer le point sur la ligne vide du corps.
      (goto-char debut)
      (forward-line 1)
      (end-of-line))))

(defun metal-quarto-callout-note ()
  "Insère un encadré Quarto « note » (information complémentaire)."
  (interactive)
  (metal-quarto--inserer-callout "note"))

(defun metal-quarto-callout-tip ()
  "Insère un encadré Quarto « tip » (conseil pratique)."
  (interactive)
  (metal-quarto--inserer-callout "tip"))

(defun metal-quarto-callout-warning ()
  "Insère un encadré Quarto « warning » (mise en garde)."
  (interactive)
  (metal-quarto--inserer-callout "warning"))

(defun metal-quarto-callout-important ()
  "Insère un encadré Quarto « important » (information cruciale)."
  (interactive)
  (metal-quarto--inserer-callout "important"))

(defun metal-quarto-callout-caution ()
  "Insère un encadré Quarto « caution » (précaution à prendre)."
  (interactive)
  (metal-quarto--inserer-callout "caution"))

(defun metal-quarto-callout ()
  "Insère un encadré Quarto, type choisi via `completing-read'.
Les types sont présentés en français mais insérés avec leur classe
Quarto anglaise.  Réutilise la région active comme corps de l'encadré
le cas échéant."
  (interactive)
  (let* ((libelle (completing-read "Type d'encadré : "
                                   metal-quarto-callout-types nil t nil nil "Note"))
         (type (cdr (assoc libelle metal-quarto-callout-types))))
    (metal-quarto--inserer-callout type)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Figures, notes et références
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-quarto-figure (chemin legende &optional id)
  "Insère une figure Quarto avec CHEMIN, LEGENDE et ID optionnel.
Produit la syntaxe Markdown ![légende](chemin){#fig-id}, avec une
ancre #fig-ID permettant le renvoi via @fig-ID.  Si CHEMIN est vide et
qu'une région est active, son contenu sert de légende et seul le
chemin reste à compléter."
  (interactive
   (let* ((region (and (use-region-p)
                       (string-trim (buffer-substring-no-properties
                                     (region-beginning) (region-end)))))
          (chemin (read-string "Chemin de l'image : " "images/"))
          (legende (read-string "Légende : " region))
          (id (read-string "Identifiant (pour @fig-…, vide pour aucun) : ")))
     (list chemin legende id)))
  (when (use-region-p)
    (delete-region (region-beginning) (region-end)))
  (let ((ancre (if (and id (not (string-empty-p id)))
                   (format "{#fig-%s}" id)
                 "")))
    (insert (format "![%s](%s)%s\n" legende chemin ancre))))

(defun metal-quarto--fin-paragraphe-courant ()
  "Retourne la position de fin du paragraphe courant.
Cherche la prochaine ligne vide à partir du début du paragraphe (et non
du point), afin de fonctionner peu importe la position du point à
l'intérieur du paragraphe.  Retourne `point-max' si aucune ligne vide
ne suit."
  (save-excursion
    (let ((debut (progn (backward-paragraph) (point))))
      (goto-char debut)
      (if (re-search-forward "\n[ \t]*\n" nil t)
          (match-beginning 0)
        (point-max)))))

(defun metal-quarto-note-bas-de-page (corps)
  "Insère une note de bas de page Quarto avec CORPS comme contenu.
Le marqueur [^id] est inséré au point ; la définition [^id]: CORPS est
placée après le paragraphe courant, séparée par une ligne vide.  Si une
région est active, son contenu sert de proposition initiale pour CORPS."
  (interactive
   (list (read-string "Texte de la note : "
                       (and (use-region-p)
                            (string-trim (buffer-substring-no-properties
                                          (region-beginning) (region-end)))))))
  (when (use-region-p)
    (delete-region (region-beginning) (region-end)))
  (let* ((id (format-time-string "note-%s"))
         (fin (metal-quarto--fin-paragraphe-courant)))
    (insert (format "[^%s]" id))
    (save-excursion
      (goto-char fin)
      (insert (format "\n\n[^%s]: %s" id corps)))))

(defun metal-quarto-citation (cle &optional page)
  "Insère une citation Quarto [@CLE] au point.
Avec PAGE non vide, produit [@CLE, p. PAGE].  Les citations renvoient
à une entrée du fichier indiqué par `bibliography:' dans l'en-tête YAML."
  (interactive
   (list (read-string "Clé de citation (sans @) : ")
         (read-string "Page (vide pour aucune) : ")))
  (insert (if (and page (not (string-empty-p page)))
              (format "[@%s, p. %s]" cle page)
            (format "[@%s]" cle))))

(defconst metal-quarto-renvoi-types
  '(("Figure"   . "fig")
    ("Tableau"  . "tbl")
    ("Section"  . "sec")
    ("Équation" . "eq"))
  "Types de renvois croisés Quarto : libellé français vers préfixe d'ancre.")

(defun metal-quarto--ancres-existantes (prefixe)
  "Retourne la liste des identifiants d'ancres {#PREFIXE-id} du buffer."
  (let (ancres)
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward
              (format "{#%s-\\([[:alnum:]_-]+\\)}" (regexp-quote prefixe))
              nil t)
        (push (match-string 1) ancres)))
    (nreverse ancres)))

(defun metal-quarto-renvoi ()
  "Insère un renvoi croisé Quarto (@fig-id, @tbl-id, @sec-id, @eq-id) au point.
Le type est choisi via `completing-read', puis l'identifiant est
complété à partir des ancres {#type-id} déjà présentes dans le buffer,
sans empêcher la saisie d'un nouvel identifiant."
  (interactive)
  (let* ((libelle (completing-read "Type de renvoi : "
                                    metal-quarto-renvoi-types nil t))
         (prefixe (cdr (assoc libelle metal-quarto-renvoi-types)))
         (candidats (metal-quarto--ancres-existantes prefixe))
         (id (completing-read (format "Identifiant (@%s-…) : " prefixe)
                               candidats)))
    (insert (format "@%s-%s" prefixe id))))

(defun metal-quarto-bibliographie ()
  "Ajoute les champs `bibliography:' et `csl:' à l'en-tête YAML.
Insère les champs juste avant la ligne de fermeture --- de l'en-tête
si celui-ci existe ; sinon, insère un en-tête minimal au début du
buffer.  Ne duplique pas un champ `bibliography:' déjà présent."
  (interactive)
  (save-excursion
    (goto-char (point-min))
    (if (looking-at "^---[ \t]*$")
        (let ((fin-entete
               (save-excursion
                 (forward-line 1)
                 (when (re-search-forward "^---[ \t]*$" nil t)
                   (line-beginning-position)))))
          (if (and fin-entete
                   (save-excursion
                     (goto-char (point-min))
                     (re-search-forward "^bibliography:" fin-entete t)))
              (message "Un champ « bibliography: » est déjà présent.")
            (if fin-entete
                (progn
                  (goto-char fin-entete)
                  (let ((fichier (read-string "Fichier de bibliographie : "
                                              "references.bib")))
                    (insert (format "bibliography: %s\n" fichier))
                    (insert "csl: \n")))
              (user-error "En-tête YAML mal fermé"))))
      (let ((fichier (read-string "Fichier de bibliographie : "
                                  "references.bib")))
        (insert "---\n"
                (format "bibliography: %s\n" fichier)
                "csl: \n"
                "---\n\n")))))

(defconst metal-quarto-references-menu
  '(("Citation (choisir dans la bibliographie)" . metal-quarto-citer)
    ("Citation (clé saisie à la main)" . metal-quarto-citation)
    ("Note de bas de page" . metal-quarto-note-bas-de-page)
    ("Image / figure"      . metal-quarto-figure)
    ("Renvoi croisé (@fig-, @tbl-, @sec-)" . metal-quarto-renvoi))
  "Menu unifié des insertions de type référence.
Libellé français vers commande interactive correspondante.")

(defun metal-quarto-references ()
  "Propose un choix de référence à insérer (note, citation, image, renvoi).
Point d'entrée unique regroupant `metal-quarto-citer',
`metal-quarto-note-bas-de-page', `metal-quarto-citation',
`metal-quarto-figure' et `metal-quarto-renvoi', sélectionné via
`completing-read'."
  (interactive)
  (let* ((libelle (completing-read "Insérer : "
                                    metal-quarto-references-menu nil t))
         (commande (cdr (assoc libelle metal-quarto-references-menu))))
    (call-interactively commande)))

;;; ═══════════════════════════════════════════════════════════════════
;;; Bibliographie : citar
;;; ═══════════════════════════════════════════════════════════════════

(defgroup metal-quarto nil
  "Édition de documents Quarto dans MetalEmacs."
  :group 'quarto
  :prefix "metal-quarto-")

(defcustom metal-quarto-bibliographie-defaut nil
  "Fichiers .bib à utiliser quand le document n'en déclare aucun.
Cette valeur est demandée à la première utilisation d'une commande de
citation, puis conservée d'une session à l'autre par
`customize-save-variable'.  Un document qui déclare lui-même sa
bibliographie a toujours priorité sur ce réglage."
  :type '(repeat file)
  :group 'metal-quarto)

(use-package citar
  :straight t
  :init
  (setq citar-bibliography metal-quarto-bibliographie-defaut)
  (setq citar-templates
        '((main   . "${author editor:30}  ${date year issued:4}  ${title:48}")
          (suffix . "  ${=key= id:20}")
          (preview . "${author editor} (${year issued date}) ${title}.\n")
          (note   . "Notes sur ${author editor}, ${title}"))))

(defun metal-quarto--bib-nettoyer (chaine)
  "Retire les espaces et les guillemets entourant CHAINE."
  (string-trim (string-trim chaine) "[\"']" "[\"']"))

(defun metal-quarto--bib-champs-yaml (fichier)
  "Retourne les valeurs brutes du champ `bibliography:' de FICHIER.
Reconnaît les trois écritures YAML admises par Quarto : valeur simple,
tableau en ligne entre crochets, et liste à tirets sur les lignes
suivantes."
  (when (and fichier (file-readable-p fichier))
    (with-temp-buffer
      (insert-file-contents fichier)
      (goto-char (point-min))
      (when (re-search-forward "^bibliography:[ \t]*\\(.*\\)$" nil t)
        (let ((valeur (string-trim (match-string-no-properties 1)))
              (fichiers nil))
          (cond
           ((string-empty-p valeur)
            (forward-line 1)
            (while (looking-at "^[ \t]*-[ \t]*\\(.+\\)$")
              (push (metal-quarto--bib-nettoyer
                     (match-string-no-properties 1))
                    fichiers)
              (forward-line 1)))
           ((string-prefix-p "[" valeur)
            (dolist (f (split-string (string-trim valeur "\\[" "\\]") "," t))
              (push (metal-quarto--bib-nettoyer f) fichiers)))
           (t (push (metal-quarto--bib-nettoyer valeur) fichiers)))
          (nreverse fichiers))))))

(defun metal-quarto--bib-sources ()
  "Fichiers susceptibles de déclarer la bibliographie du document courant.
Le fichier lui-même d'abord, puis les `_metadata.yml' et `_quarto.yml'
des dossiers parents : un chapitre dépourvu d'en-tête YAML hérite ainsi
de la bibliographie déclarée à la racine du projet."
  (let* ((fichier (buffer-file-name))
         (dossier (file-name-directory (or fichier default-directory)))
         (dm (locate-dominating-file dossier "_metadata.yml"))
         (dq (locate-dominating-file dossier "_quarto.yml"))
         (sources (list fichier
                        (and dm (expand-file-name "_metadata.yml" dm))
                        (and dq (expand-file-name "_quarto.yml" dq)))))
    (seq-filter (lambda (f) (and f (file-readable-p f))) sources)))

(defun metal-quarto--bib-declaree ()
  "Bibliographie déclarée pour le document courant, ou nil.
Retourne une liste de chemins absolus existants ; les chemins relatifs
sont résolus par rapport au fichier qui les déclare, comme le fait
Quarto lui-même."
  (let ((resultat nil))
    (dolist (source (metal-quarto--bib-sources))
      (unless resultat
        (let ((bruts (metal-quarto--bib-champs-yaml source)))
          (when bruts
            (setq resultat
                  (seq-filter
                   #'file-readable-p
                   (mapcar (lambda (f)
                             (expand-file-name
                              f (file-name-directory source)))
                           bruts)))))))
    resultat))

(defun metal-quarto-bib-choisir ()
  "Demande le fichier .bib à utiliser et conserve le choix.
Le chemin est enregistré dans `metal-quarto-bibliographie-defaut', ce
qui évite d'avoir à le redonner aux sessions suivantes.  Retourne la
liste des fichiers retenus."
  (interactive)
  (let* ((fichier (read-file-name "Fichier de bibliographie (.bib) : "
                                  nil nil t nil
                                  (lambda (f)
                                    (or (file-directory-p f)
                                        (string-suffix-p ".bib" f)))))
         (liste (list (expand-file-name fichier))))
    (customize-save-variable 'metal-quarto-bibliographie-defaut liste)
    (setq citar-bibliography liste)
    (message "Bibliographie enregistrée : %s" fichier)
    liste))

(defun metal-quarto-bib-assurer (&optional demander)
  "Règle `citar-bibliography' pour le tampon courant.
La bibliographie déclarée par le document ou par le projet a priorité ;
à défaut, `metal-quarto-bibliographie-defaut' est utilisé.  Si aucune
des deux n'est disponible et que DEMANDER est non nil, le fichier est
demandé une fois, puis mémorisé."
  (let ((locale (metal-quarto--bib-declaree))
        (defaut (seq-filter #'file-readable-p
                            metal-quarto-bibliographie-defaut)))
    (cond
     (locale (setq-local citar-bibliography locale))
     (defaut (setq-local citar-bibliography defaut))
     (demander (setq-local citar-bibliography (metal-quarto-bib-choisir))))))

(defun metal-quarto-citer ()
  "Insère une citation choisie dans la bibliographie du document.
Ouvre la liste des entrées avec leurs auteurs, leur année et leur titre ;
plusieurs entrées peuvent être retenues pour une citation groupée."
  (interactive)
  (metal-quarto-bib-assurer t)
  (call-interactively #'citar-insert-citation))

(defun metal-quarto--activer-citar ()
  "Active la complétion des clés de citation dans le tampon courant.
Après la saisie d'un `@', \\[completion-at-point] propose les entrées
de la bibliographie.  Aucune question n'est posée à l'ouverture du
fichier : la bibliographie n'est demandée qu'au premier appel d'une
commande de citation."
  (metal-quarto-bib-assurer nil)
  (add-hook 'completion-at-point-functions #'citar-capf 90 t))

;;; ═══════════════════════════════════════════════════════════════════
;;; Barre d'outils header-line
;;; ═══════════════════════════════════════════════════════════════════

(require 'metal-toolbar)

;; La barre elle-même (groupes, menus Titres/Insérer/Encadrés/Diapo/Aide)
;; est définie dans metal-quarto-barre.el.
(require 'metal-quarto-barre)

(defun metal-quarto-header-line ()
  "Active la barre d'outils dans tout fichier Markdown (Quarto ou non).
S'applique aux fichiers .md comme aux .qmd : les fonctions de
formatage (gras, italique, code, etc.) sont identiques.  Le bouton
« Produire le document » utilise Quarto, qui sait traiter aussi
bien les fichiers Markdown ordinaires que Quarto."
  (metal-toolbar-setup-header-line-style)
  (setq-local header-line-format
              '(:eval (metal-quarto-toolbar-format))))

;; Activer cette barre pour tous les fichiers Markdown (.md et .qmd)
(add-hook 'markdown-mode-hook #'metal-quarto-header-line)

;; --- Liens vers des fichiers locaux : décodage des %XX ------------------
;;
;; Un lien Markdown encode les espaces et les accents de son adresse :
;; [Cours 4-5.py](./Cours%204-5.py).  Pandoc et les lecteurs PDF le
;; décodent, mais `markdown-follow-link-at-point' (C-c C-o, clic) passe
;; l'adresse telle quelle à `find-file' : Emacs ouvrait alors un fichier
;; vide nommé « Cours%204-5.py ».  On décode l'adresse avant l'ouverture
;; (%20 → espace, %C3%A9 → é).  Les URL complètes (https://…) ne passent
;; pas par ici : markdown-mode les envoie au navigateur.

(require 'url-util)

(defun metal-quarto-traduire-lien (fichier)
  "Décoder l'adresse locale FICHIER d'un lien Markdown (%20, %C3%A9…)."
  (if (string-match-p "%[[:xdigit:]]\\{2\\}" fichier)
      (decode-coding-string (url-unhex-string fichier) 'utf-8)
    fichier))

(with-eval-after-load 'markdown-mode
  (setq markdown-translate-filename-function #'metal-quarto-traduire-lien))

;; Complétion des clés de citation après un « @ »
(add-hook 'markdown-mode-hook #'metal-quarto--activer-citar)

(define-key markdown-mode-map (kbd "C-c c") #'metal-quarto-citer)

;;; ═══════════════════════════════════════════════════════════════════
;;; Conversion Org-mode vers Quarto (.qmd)
;;; ═══════════════════════════════════════════════════════════════════

(defgroup metal-org-to-qmd nil
  "Conversion de fichiers Org-mode vers Quarto."
  :group 'quarto
  :prefix "metal-org-to-qmd-")

(defcustom metal-org-to-qmd-default-theme "default"
  "Thème RevealJS par défaut pour les présentations."
  :type 'string
  :group 'metal-org-to-qmd)

(defcustom metal-org-to-qmd-slide-number t
  "Afficher les numéros de diapositives."
  :type 'boolean
  :group 'metal-org-to-qmd)

(defcustom metal-org-to-qmd-transition "slide"
  "Type de transition entre diapositives."
  :type '(choice (const "slide")
                 (const "fade")
                 (const "convex")
                 (const "concave")
                 (const "zoom")
                 (const "none"))
  :group 'metal-org-to-qmd)

(defcustom metal-org-to-qmd-heading-offset 1
  "Décalage des niveaux de titres Org vers Markdown.
Avec 1, un titre * en Org devient ## en QMD (niveau 2 = diapositive)."
  :type 'integer
  :group 'metal-org-to-qmd)

(defcustom metal-org-to-qmd-include-yaml-header nil
  "Si non-nil, génère l'en-tête YAML pour Quarto.
Par défaut nil (pas d'en-tête généré)."
  :type 'boolean
  :group 'metal-org-to-qmd)

(defun metal-org-to-qmd--extract-keyword (keyword)
  "Extraire la valeur d'un KEYWORD du buffer Org courant."
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward (format "^#\\+%s:[ \t]*\\(.+\\)$" keyword) nil t)
      (match-string-no-properties 1))))

(defun metal-org-to-qmd--generate-yaml-header ()
  "Générer l'en-tête YAML pour Quarto RevealJS."
  (let ((title (or (metal-org-to-qmd--extract-keyword "TITLE") "Présentation"))
        (subtitle (metal-org-to-qmd--extract-keyword "SUBTITLE")))
    (concat "---\n"
            (format "title: \"%s\"\n" title)
            (when subtitle (format "subtitle: \"%s\"\n" subtitle))
            "format: \n"
            "  revealjs:\n"
            (format "    theme: %s\n" metal-org-to-qmd-default-theme)
            (format "    slide-number: %s\n" (if metal-org-to-qmd-slide-number "true" "false"))
            (format "    transition: %s\n" metal-org-to-qmd-transition)
            "---\n\n")))

(defun metal-org-to-qmd--convert-heading (level text)
  "Convertir un titre Org de niveau LEVEL avec TEXT en Markdown.
Les titres sont décalés selon `metal-org-to-qmd-heading-offset'."
  (let ((md-level (+ level metal-org-to-qmd-heading-offset)))
    (concat (make-string md-level ?#) " " text "\n")))

(defun metal-org-to-qmd--convert-list-item (text indent-level)
  "Convertir un élément de liste avec TEXT et INDENT-LEVEL."
  (let ((indent (make-string (* indent-level 2) ?\s)))
    (concat indent "- " (string-trim text) "\n")))

(defun metal-org-to-qmd--convert-remarque (content)
  "Convertir un bloc remarque avec CONTENT en callout Quarto."
  (concat "::: {.callout-note}\n"
          (string-trim content) "\n"
          ":::\n\n"))

(defun metal-org-to-qmd--convert-code-block (lang content)
  "Convertir un bloc de code avec LANG et CONTENT."
  (concat "```" (or lang "") "\n"
          content
          "```\n\n"))

(defun metal-org-to-qmd--process-buffer ()
  "Traiter le buffer Org courant et retourner le contenu QMD."
  (let ((output (if metal-org-to-qmd-include-yaml-header
                    (metal-org-to-qmd--generate-yaml-header)
                  ""))
        (in-code nil)
        (code-lang nil)
        (code-content "")
        (in-remarque nil)
        (remarque-content ""))
    (save-excursion
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position)
                     (line-end-position))))
          (cond
           ;; Ignorer les lignes de configuration Org
           ((string-match-p "^#\\+\\(SETUPFILE\\|TITLE\\|SUBTITLE\\|OPTIONS\\):" line)
            nil)

           ;; Début de bloc remarque LaTeX
           ((string-match "^\\\\begin{remarque}" line)
            (setq in-remarque t
                  remarque-content ""))

           ;; Fin de bloc remarque
           ((string-match "^\\\\end{remarque}" line)
            (setq output (concat output (metal-org-to-qmd--convert-remarque remarque-content)))
            (setq in-remarque nil))

           ;; Contenu de remarque
           (in-remarque
            (setq remarque-content (concat remarque-content line "\n")))

           ;; Début de bloc code Org
           ((string-match "^#\\+begin_\\(src\\|code\\|example\\)\\(?:[ \t]+\\([a-zA-Z0-9_-]+\\)\\)?" line)
            (setq in-code t
                  code-lang (match-string 2 line)
                  code-content ""))

           ;; Fin de bloc code
           ((string-match "^#\\+end_\\(src\\|code\\|example\\)" line)
            (setq output (concat output (metal-org-to-qmd--convert-code-block code-lang code-content)))
            (setq in-code nil))

           ;; Contenu de code
           (in-code
            (setq code-content (concat code-content line "\n")))

           ;; Titres Org (* ** *** etc.)
           ((string-match "^\\(\\*+\\)[ \t]+\\(.+\\)$" line)
            (let ((level (length (match-string 1 line)))
                  (text (match-string 2 line)))
              (setq output (concat output "\n" (metal-org-to-qmd--convert-heading level text)))))

           ;; Éléments de liste Org
           ((string-match "^\\([ \t]*\\)-[ \t]+\\(.+\\)$" line)
            (let ((indent (/ (length (match-string 1 line)) 2))
                  (text (match-string 2 line)))
              (setq output (concat output (metal-org-to-qmd--convert-list-item text indent)))))

           ;; Commandes LaTeX à ignorer
           ((string-match "^\\\\\\(Large\\|footnotesize\\|center\\|col[GDF]\\|lstinputlisting\\)" line)
            nil)

           ;; Liens Org [[lien][texte]] -> [texte](lien)
           ((string-match "\\[\\[\\([^]]+\\)\\]\\[\\([^]]+\\)\\]\\]" line)
            (let ((url (match-string 1 line))
                  (text (match-string 2 line)))
              (setq line (replace-regexp-in-string
                          "\\[\\[\\([^]]+\\)\\]\\[\\([^]]+\\)\\]\\]"
                          (format "[%s](%s)" text url)
                          line t t))
              (setq output (concat output line "\n"))))

           ;; Lignes normales (non vides, pas de commandes Org/LaTeX)
           ((and (not (string-match-p "^[ \t]*$" line))
                 (not (string-match-p "^#\\+" line))
                 (not (string-match-p "^{{{" line)))
            (setq output (concat output line "\n")))

           ;; Lignes vides
           ((string-match-p "^[ \t]*$" line)
            (setq output (concat output "\n")))))
        (forward-line 1)))
    ;; Nettoyer les lignes vides multiples
    (replace-regexp-in-string "\n\\{3,\\}" "\n\n" output)))

;;;###autoload
(defun metal-org-to-qmd-convert-buffer ()
  "Convertir le buffer Org courant en Quarto et afficher dans un nouveau buffer."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Ce buffer n'est pas en mode Org"))
  (let ((qmd-content (metal-org-to-qmd--process-buffer))
        (qmd-buffer (get-buffer-create "*Org to QMD*")))
    (with-current-buffer qmd-buffer
      (erase-buffer)
      (insert qmd-content)
      (when (fboundp 'markdown-mode)
        (markdown-mode))
      (goto-char (point-min)))
    (switch-to-buffer-other-window qmd-buffer)
    (message "Conversion terminée. Vérifiez et sauvegardez avec C-x C-w")))

;;;###autoload
(defun metal-org-to-qmd-convert-file (org-file &optional qmd-file)
  "Convertir ORG-FILE en QMD-FILE.
Si QMD-FILE n'est pas spécifié, utilise le même nom avec extension .qmd."
  (interactive "fFichier Org à convertir: ")
  (let* ((qmd-file (or qmd-file
                       (concat (file-name-sans-extension org-file) ".qmd")))
         (qmd-content nil))
    (with-temp-buffer
      (insert-file-contents org-file)
      (org-mode)
      (setq qmd-content (metal-org-to-qmd--process-buffer)))
    (with-temp-file qmd-file
      (insert qmd-content))
    (message "Fichier converti: %s" qmd-file)
    qmd-file))

;;;###autoload
(defun metal-org-to-qmd-export ()
  "Exporter le buffer Org courant vers un fichier .qmd dans le même répertoire."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Ce buffer n'est pas en mode Org"))
  (let* ((org-file (buffer-file-name))
         (qmd-file (concat (file-name-sans-extension org-file) ".qmd")))
    (when (or (not (file-exists-p qmd-file))
              (yes-or-no-p (format "Le fichier %s existe. Écraser? " qmd-file)))
      (metal-org-to-qmd-convert-file org-file qmd-file)
      (find-file-other-window qmd-file))))

;; Raccourci dans org-mode
(with-eval-after-load 'org
  (define-key org-mode-map (kbd "C-c q") #'metal-org-to-qmd-export))

;;; ═══════════════════════════════════════════════════════════════════
;;; Conversion texte → tableau LaTeX / Markdown
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-quarto--parse-table-lines (text separator)
  "Parse TEXT en liste de paires (col1 . col2) selon SEPARATOR."
  (let ((lines (split-string text "\n" t "[ \t]*"))
        (result '()))
    (dolist (line lines)
      (let* ((parts (split-string line (regexp-quote separator)))
             (col1 (string-trim (or (nth 0 parts) "")))
             (col2 (string-trim (or (nth 1 parts) ""))))
        (when (and (> (length col1) 0) (> (length col2) 0))
          (push (cons col1 col2) result))))
    (nreverse result)))

(defun metal-quarto--max-width (pairs accessor)
  "Retourne la largeur max des éléments de PAIRS via ACCESSOR."
  (apply #'max (mapcar (lambda (p) (length (funcall accessor p))) pairs)))

(defun metal-quarto-texte-vers-tableau-latex (beg end separator)
  "Convertit la région en tableau LaTeX.
Demande le séparateur (ex. : ou | ou , ou \\t) puis le style :
  1. Grillage complet (lignes verticales + horizontales)
  2. Lignes verticales seulement
  3. Booktabs (style académique)"
  (interactive "r\nsSéparateur: ")
  (let* ((sep (if (string= separator "\\t") "\t" separator))
         (text (buffer-substring-no-properties beg end))
         (pairs (metal-quarto--parse-table-lines text sep))
         (w1 (metal-quarto--max-width pairs #'car))
         (style (completing-read "Style: "
                                 '("1 - Grillage complet"
                                   "2 - Lignes verticales"
                                   "3 - Booktabs")
                                 nil t))
         (style-num (string-to-number (substring style 0 1)))
         (output "```{=latex}\n"))
    (pcase style-num
      ;; Grillage complet
      (1
       (setq output (concat output "\\begin{tabular}{|l|l|}\n\\hline\n"))
       (dolist (p pairs)
         (let ((col1 (car p))
               (col2 (cdr p)))
           (setq output (concat output
                                col1 (make-string (- w1 (length col1)) ?\s)
                                " & " col2 " \\\\ \\hline\n"))))
       (setq output (concat output "\\end{tabular}\n")))
      ;; Lignes verticales seulement
      (2
       (setq output (concat output "\\begin{tabular}{|l|l|}\n\\hline\n"))
       (dolist (p pairs)
         (let ((col1 (car p))
               (col2 (cdr p)))
           (setq output (concat output
                                col1 (make-string (- w1 (length col1)) ?\s)
                                " & " col2 " \\\\\n"))))
       (setq output (concat output "\\hline\n\\end{tabular}\n")))
      ;; Booktabs
      (3
       (setq output (concat output "\\begin{tabular}{ll}\n\\toprule\n"))
       (let ((last-p (car (last pairs))))
         (dolist (p pairs)
           (let ((col1 (car p))
                 (col2 (cdr p)))
             (setq output (concat output
                                  col1 (make-string (- w1 (length col1)) ?\s)
                                  " & " col2 " \\\\\n")))))
       (setq output (concat output "\\bottomrule\n\\end{tabular}\n"))))
    (setq output (concat output "```\n"))
    (delete-region beg end)
    (insert output)))

(defun metal-quarto-texte-vers-tableau-md (beg end separator)
  "Convertit la région en tableau Markdown.
Demande le séparateur (ex. : ou | ou , ou \\t).
La région doit contenir des lignes au format :
  colonne1 SEPARATEUR colonne2"
  (interactive "r\nsSéparateur: ")
  (let* ((sep (if (string= separator "\\t") "\t" separator))
         (text (buffer-substring-no-properties beg end))
         (pairs (metal-quarto--parse-table-lines text sep))
         (w1 (metal-quarto--max-width pairs #'car))
         (w2 (metal-quarto--max-width pairs #'cdr))
         (header (concat "| " (make-string w1 ?\s) " | " (make-string w2 ?\s) " |\n"))
         (sep-line (concat "|-" (make-string w1 ?-) "-|-" (make-string w2 ?-) "-|\n"))
         (output (concat header sep-line)))
    (dolist (p pairs)
      (let ((col1 (car p))
            (col2 (cdr p)))
        (setq output (concat output
                             "| " col1 (make-string (- w1 (length col1)) ?\s)
                             " | " col2 (make-string (- w2 (length col2)) ?\s)
                             " |\n"))))
    (delete-region beg end)
    (insert output)))



(provide 'metal-quarto)

;;; metal-quarto.el ends here
