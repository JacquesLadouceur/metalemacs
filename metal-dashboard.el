;;; metal-dashboard.el --- Tableau de bord MetalEmacs -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.2


;;; Commentaires:
;; Ce module fournit le tableau de bord de MetalEmacs :
;; - Affichage des fichiers récents
;; - Création rapide de fichiers (Quarto, Python, Prolog, Org)
;; - Accès au calendrier, notes, etc.

;;; Code:

(require 'recentf)
(require 'cl-lib)
(require 'subr-x)
(require 'ucs-normalize)
(require 'url)
(require 'xml)
(require 'metal-icones nil t)
(require 'metal-signets)

;; Fournies par `metal-quarto.el'.  Chargement non forcé ici : la création
;; de document teste `fboundp' et retombe sur la front matter complète si
;; le module n'est pas encore chargé.
(declare-function metal-quarto-contexte-dossier "metal-quarto" (dir))
(declare-function metal-quarto--creer-metadata "metal-quarto" (dir))
(declare-function metal-quarto--ajouter-include "metal-quarto" (chapitre))
(declare-function metal-quarto--modele "metal-quarto" (nom))
(declare-function metal-quarto-front-matter-document "metal-quarto" (&optional titre))
(defvar metal-quarto-dossiers-chapitres)

;;; ═══════════════════════════════════════════════════════════════════
;;; Icônes : rendu SVG couleur délégué à `metal-icones.el'
;;; ═══════════════════════════════════════════════════════════════════
;;
;; La logique de rendu (dérivation du codepoint, téléchargement paresseux,
;; cache, repli sur emoji Unicode) est centralisée dans `metal-icones.el',
;; partagé avec `metal-toolbar.el' pour que TOUTES les barres d'outils et
;; le tableau de bord affichent des icônes couleur identiques sur macOS et
;; Windows.  Les fonctions ci-dessous ne sont plus que de fines enveloppes
;; conservées pour compatibilité avec les appels existants du module.

(defun metal-dashboard--icone-taille-px ()
  "Retourner la taille en pixels des icônes, dérivée des préférences.
Suit `metal-toolbar-emoji-size' (échelle ~160 = 100 %) si disponible,
sinon la valeur par défaut du module d'icônes."
  (if (fboundp 'metal-toolbar-emoji-size)
      (max 14 (round (* (metal-toolbar-emoji-size) 0.125)))
    (if (boundp 'metal-icones-taille-defaut) metal-icones-taille-defaut 20)))

(defun metal-dashboard--icone (emoji &optional taille-px)
  "Retourner EMOJI rendu comme icône SVG couleur (repli : emoji Unicode).
Enveloppe autour de `metal-icone' utilisant la taille du dashboard par
défaut."
  (if (fboundp 'metal-icone)
      (metal-icone emoji (or taille-px (metal-dashboard--icone-taille-px)))
    emoji))

(defun metal-dashboard--mdicon (emoji color &optional height fallback v-adjust)
  "Retourner EMOJI comme icône SVG couleur, dimensionnée par HEIGHT.
Signature conservée pour compatibilité (COLOR et FALLBACK ignorés).
HEIGHT est un multiplicateur (défaut 1.2) appliqué à la taille de base ;
V-ADJUST décale verticalement le repli texte le cas échéant."
  (ignore color fallback)
  (let* ((echelle (or height 1.2))
         (px (round (* (metal-dashboard--icone-taille-px) echelle)))
         (image (and (fboundp 'metal-icones-image)
                     (metal-icones-image emoji px))))
    (if image
        (propertize emoji 'display image 'rear-nonsticky t)
      ;; Repli : emoji Unicode dimensionné par :height (comportement d'origine).
      (let ((s (propertize emoji 'face `(:height ,echelle))))
        (if v-adjust
            (propertize s 'display `((raise ,(- v-adjust))))
          s)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Variables
;;; ═══════════════════════════════════════════════════════════════════

(defvar metal-dashboard-buffer-name "*Tableau-de-bord*"
  "Nom du buffer du tableau de bord.")

(defvar metal-dashboard-quarto-ressources
  '("metal-boites.lua" "metal-tcolorbox.sty")
  "Fichiers à copier dans le dossier de chaque nouveau document ou présentation Quarto.")

(defvar metal-dashboard-quarto-ressources-dir
  (expand-file-name "quarto/" user-emacs-directory)
  "Dossier source contenant les ressources Quarto.")

(defcustom metal-dashboard-notes-dir
  (expand-file-name "~/Documents/MetalEmacs/Notes/")
  "Dossier des notes rapides ouvert par le bouton « Notes rapides » du tableau de bord.

Placé dans ~/Documents/MetalEmacs/ plutôt que dans `user-emacs-directory'
pour survivre aux mises à jour de MetalEmacs (le dossier .emacs.d peut
être écrasé par la distribution, effaçant son contenu utilisateur)."
  :type 'directory
  :group 'metal-dashboard)

(defcustom metal-dashboard-notes-tri 'date
  "Critère de tri par défaut dans le buffer « Notes rapides ».
Valeurs possibles :
  - `date' : par date de modification, plus récente en premier
  - `nom'  : par ordre alphabétique du nom de fichier"
  :type '(choice (const :tag "Par date" date)
                 (const :tag "Par nom" nom))
  :group 'metal-dashboard)

(defun metal-dashboard--migrer-notes-si-besoin ()
  "Déplacer l'ancien `notes.org' vers le nouveau dossier `metal-dashboard-notes-dir'.
Migration unique pour les utilisateurs qui avaient l'ancien emplacement
(fichier unique). Le fichier est déplacé tel quel comme une note parmi
d'autres."
  (let* ((ancien-emacs-d (expand-file-name "notes.org" user-emacs-directory))
         (ancien-documents (expand-file-name "~/Documents/MetalEmacs/notes.org"))
         (nouveau-dir metal-dashboard-notes-dir)
         (cible (expand-file-name "notes.org" nouveau-dir)))
    ;; Migrer depuis ~/.emacs.d/notes.org
    (when (and (file-exists-p ancien-emacs-d)
               (not (file-exists-p cible)))
      (make-directory nouveau-dir t)
      (rename-file ancien-emacs-d cible)
      (message "📝 notes.org déplacé : %s → %s" ancien-emacs-d cible))
    ;; Migrer depuis ~/Documents/MetalEmacs/notes.org (fichier unique
    ;; à côté du nouveau dossier)
    (when (and (file-exists-p ancien-documents)
               (not (file-equal-p ancien-documents cible))
               (not (file-exists-p cible)))
      (make-directory nouveau-dir t)
      (rename-file ancien-documents cible)
      (message "📝 notes.org déplacé : %s → %s" ancien-documents cible))))

;; Exécuter la migration au chargement du module
(metal-dashboard--migrer-notes-si-besoin)

;;; ═══════════════════════════════════════════════════════════════════
;;; Notes rapides : buffer dédié pour gérer plusieurs notes
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-dashboard--notes-format-date-relative (mtime)
  "Convertir un temps de modification MTIME en chaîne relative en français.
Renvoie par exemple « il y a 2 heures », « hier », « il y a 3 jours »."
  (let* ((maintenant (float-time))
         (diff (- maintenant (float-time mtime)))
         (minutes (/ diff 60))
         (heures (/ minutes 60))
         (jours (/ heures 24)))
    (cond
     ((< diff 60)
      "à l'instant")
     ((< minutes 60)
      (format "il y a %d minute%s"
              (floor minutes)
              (if (>= minutes 2) "s" "")))
     ((< heures 2)
      "il y a une heure")
     ((< heures 24)
      (format "il y a %d heures" (floor heures)))
     ((< jours 2)
      "hier")
     ((< jours 7)
      (format "il y a %d jours" (floor jours)))
     ((< jours 30)
      (let ((n (floor (/ jours 7))))
        (format "il y a %d semaine%s" n (if (> n 1) "s" ""))))
     ((< jours 365)
      (format "il y a %d mois" (floor (/ jours 30))))
     (t
      (let ((n (floor (/ jours 365))))
        (format "il y a %d an%s" n (if (> n 1) "s" "")))))))

(defun metal-dashboard--notes-creer-template (filepath)
  "Insérer un en-tête Org standard dans le fichier FILEPATH nouvellement créé.
Le titre est dérivé du nom de fichier (sans extension)."
  (let ((titre (file-name-base filepath)))
    (insert (format "#+TITLE: %s\n" titre)
            "#+OPTIONS: toc:nil num:nil date:nil author:nil\n"
            "#+OUTPUT_TYPE: document\n"
            "#+LATEX_CLASS: article\n"
            "#+LATEX_HEADER: \\usepackage[margin=1in]{geometry}\n\n")))

;; Les dossiers de notes sont de vrais sous-dossiers de
;; `metal-dashboard-notes-dir' : ceux créés dans l'explorateur ou le
;; Finder apparaissent donc aussi dans le tampon.

(defvar metal-dashboard--notes-dossier nil
  "Dossier affiché dans `*Notes rapides*' ; nil pour la racine.")

(defun metal-dashboard--notes-dossier-courant ()
  "Retourner le dossier affiché, ou la racine s'il n'existe plus."
  (file-name-as-directory
   (if (and metal-dashboard--notes-dossier
            (file-directory-p metal-dashboard--notes-dossier))
       metal-dashboard--notes-dossier
     metal-dashboard-notes-dir)))

(defun metal-dashboard--notes-racine-p (dossier)
  "Non nil si DOSSIER est la racine des notes rapides."
  (string= (file-name-as-directory (expand-file-name dossier))
           (file-name-as-directory (expand-file-name metal-dashboard-notes-dir))))

(defun metal-dashboard--notes-sous-dossiers (dossier)
  "Retourner les sous-dossiers de DOSSIER, par ordre alphabétique.
Les dossiers cachés ou techniques (« . », « _ », ltximg) sont ignorés."
  (when (file-directory-p dossier)
    (sort (seq-filter
           (lambda (f)
             (and (file-directory-p f)
                  (not (string= (file-name-nondirectory f) "ltximg"))))
           (directory-files dossier t "\\`[^._]" t))
          (lambda (a b)
            (string< (metal-dashboard--signets-clef-tri (file-name-nondirectory a))
                     (metal-dashboard--signets-clef-tri (file-name-nondirectory b)))))))

(defun metal-dashboard--notes-tous-dossiers (&optional dossier)
  "Retourner tous les dossiers de notes sous DOSSIER (défaut : la racine)."
  (cl-loop for d in (metal-dashboard--notes-sous-dossiers
                     (or dossier metal-dashboard-notes-dir))
           collect d
           unless (file-symlink-p d)
           append (metal-dashboard--notes-tous-dossiers d)))

(defun metal-dashboard--notes-nom-dossier (dossier)
  "Retourner le nom affiché de DOSSIER, relatif à la racine des notes."
  (if (metal-dashboard--notes-racine-p dossier)
      "Notes rapides"
    (directory-file-name
     (file-relative-name dossier metal-dashboard-notes-dir))))

(defun metal-dashboard--notes-aller (dossier)
  "Afficher DOSSIER dans le tampon `*Notes rapides*'."
  (setq metal-dashboard--notes-dossier dossier)
  (switch-to-buffer (metal-dashboard--notes-rendre))
  (goto-char (point-min)))

(defun metal-dashboard--notes-remonter ()
  "Revenir au dossier parent, sans dépasser la racine des notes."
  (interactive)
  (let ((d (metal-dashboard--notes-dossier-courant)))
    (unless (metal-dashboard--notes-racine-p d)
      (metal-dashboard--notes-aller
       (file-name-directory (directory-file-name d))))))

(defun metal-dashboard--notes-valider-nom-dossier (nom)
  "Retourner NOM élagué, ou signaler une erreur s'il est inutilisable."
  (setq nom (string-trim nom))
  (when (string-empty-p nom)
    (user-error "Nom de dossier vide"))
  (when (string-match-p "\\`[._]\\|[\\/:*?\"<>|]" nom)
    (user-error "Nom de dossier non valide : %s" nom))
  nom)

(defun metal-dashboard--notes-creer-dossier (nom parent)
  "Créer le dossier NOM dans PARENT et retourner son chemin."
  (setq nom (metal-dashboard--notes-valider-nom-dossier nom))
  (let ((d (expand-file-name nom parent)))
    (when (file-exists-p d)
      (user-error "« %s » existe déjà" nom))
    (make-directory d t)
    d))

(defun metal-dashboard--notes-nouveau-dossier ()
  "Demander un nom et créer un dossier dans le dossier affiché."
  (interactive)
  (metal-dashboard--notes-creer-dossier
   (read-string "Nom du dossier : ")
   (metal-dashboard--notes-dossier-courant))
  (metal-dashboard--notes-actualiser))

(defun metal-dashboard--notes-choisir-dossier (note evenement)
  "Demander où déplacer NOTE et retourner le dossier choisi, ou nil.
NOTE est une note ou un dossier ; un dossier ne peut aller ni dans
lui-même ni dans un de ses sous-dossiers.  Menu contextuel si EVENEMENT
vient de la souris, minibuffer sinon."
  (let* ((ici (file-name-directory note))
         (dossiers (cl-remove-if
                    (lambda (d)
                      (or (string= (file-name-as-directory d) ici)
                          (and (file-directory-p note)
                               (string-prefix-p (file-name-as-directory note)
                                                (file-name-as-directory d)))))
                    (cons (file-name-as-directory
                           (expand-file-name metal-dashboard-notes-dir))
                          (metal-dashboard--notes-tous-dossiers))))
         (choix (mapcar (lambda (d)
                          (cons (metal-dashboard--notes-nom-dossier d) d))
                        dossiers))
         (reponse
          (if (mouse-event-p evenement)
              (x-popup-menu
               evenement
               (list (format "Déplacer « %s » vers" (file-name-base note))
                     (cons ""
                           (append choix '(("Nouveau dossier…" . nouveau))))))
            (let ((nom (completing-read
                        (format "Déplacer « %s » vers : " (file-name-base note))
                        (append (mapcar #'car choix) '("Nouveau dossier…"))
                        nil t)))
              (if (string= nom "Nouveau dossier…")
                  'nouveau
                (cdr (assoc nom choix)))))))
    (if (eq reponse 'nouveau)
        (metal-dashboard--notes-creer-dossier
         (read-string "Nom du dossier : ") metal-dashboard-notes-dir)
      reponse)))

(defun metal-dashboard--notes-deplacer (note &optional evenement)
  "Déplacer NOTE (note ou dossier) dans un autre dossier de notes.
Les tampons déjà ouverts suivent.  EVENEMENT, par défaut le dernier
reçu, détermine si le choix se fait dans un menu ou au minibuffer."
  (setq note (directory-file-name note))
  (when-let* ((dossier (metal-dashboard--notes-choisir-dossier
                        note (or evenement last-input-event))))
    (let ((cible (expand-file-name (file-name-nondirectory note) dossier))
          (nom (if (file-directory-p note)
                   (file-name-nondirectory note)
                 (file-name-base note))))
      (when (file-exists-p cible)
        (user-error "« %s » existe déjà dans « %s »"
                    nom (metal-dashboard--notes-nom-dossier dossier)))
      (metal-dashboard--notes-relocaliser note cible)
      (metal-dashboard--notes-actualiser)
      (message "« %s » → « %s »"
               nom (metal-dashboard--notes-nom-dossier dossier)))))

(defun metal-dashboard--notes-relocaliser (source cible)
  "Renommer SOURCE (note ou dossier) en CIBLE ; les tampons ouverts suivent."
  (let ((suivis
         (if (file-directory-p source)
             (mapcar (lambda (e) (cons (car e) (expand-file-name (cdr e) cible)))
                     (metal-dashboard--notes-tampons-dans source))
           (when-let* ((b (find-buffer-visiting source)))
             (list (cons b cible))))))
    (rename-file source cible t)
    (dolist (e suivis)
      (with-current-buffer (car e)
        (set-visited-file-name (cdr e) t t)))))

(defun metal-dashboard--notes-tampons-dans (dossier)
  "Retourner les (TAMPON . CHEMIN-RELATIF) des fichiers ouverts sous DOSSIER.
Les liens des dossiers sont résolus, mais pas celui du fichier lui-même :
une note liée à iCloud est un lien symbolique et reste à sa place ici."
  (let ((racine (file-name-as-directory (file-truename dossier))))
    (cl-loop for b in (buffer-list)
             for f = (buffer-file-name b)
             for reel = (and f (not (file-remote-p f))
                             (expand-file-name
                              (file-name-nondirectory f)
                              (file-truename (file-name-directory f))))
             when (and reel (string-prefix-p racine reel))
             collect (cons b (substring reel (length racine))))))

(defun metal-dashboard--notes-renommer-dossier (dossier)
  "Demander un nouveau nom et renommer DOSSIER.
Les tampons ouverts sur ses fichiers suivent."
  (let* ((source (directory-file-name dossier))
         (ancien (file-name-nondirectory source))
         (nom (metal-dashboard--notes-valider-nom-dossier
               (read-string "Nouveau nom du dossier : " ancien)))
         (cible (expand-file-name nom (file-name-directory source))))
    (unless (string= nom ancien)
      ;; Même dossier : simple changement de casse (macOS, Windows).
      (when (and (file-exists-p cible) (not (file-equal-p source cible)))
        (user-error "« %s » existe déjà" nom))
      (metal-dashboard--notes-relocaliser source cible)
      (metal-dashboard--notes-actualiser)
      (message "« %s » renommé « %s »" ancien nom))))

(defun metal-dashboard--notes-supprimer-dossier (dossier)
  "Mettre DOSSIER et son contenu dans la corbeille, après confirmation.
Rien n'est supprimé si la copie dans la corbeille MetalEmacs échoue."
  (let* ((source (directory-file-name dossier))
         (nom (file-name-nondirectory source))
         (n (length (directory-files-recursively source "")))
         (tampons (mapcar #'car (metal-dashboard--notes-tampons-dans source))))
    (when (cl-some #'buffer-modified-p tampons)
      (user-error "Un fichier de « %s » a des modifications non sauvegardées" nom))
    (when (yes-or-no-p
           (if (zerop n)
               (format "Supprimer le dossier vide « %s » ? " nom)
             (format "Mettre « %s » (%d fichier%s) à la corbeille ? "
                     nom n (if (> n 1) "s" ""))))
      (unless (or (zerop n)
                  (and (fboundp 'metal-securite--copier-dossier-vers-corbeille)
                       (metal-securite--copier-dossier-vers-corbeille source)))
        (user-error "Copie dans la corbeille impossible : « %s » n'a pas été supprimé" nom))
      (mapc #'kill-buffer tampons)
      (delete-directory source t t)
      (metal-dashboard--notes-actualiser)
      (message (if (zerop n) "« %s » supprimé" "« %s » mis à la corbeille") nom))))

(defun metal-dashboard--notes-menu-dossier (dossier)
  "Afficher le menu contextuel de DOSSIER."
  (let ((evenement last-input-event))
    (pcase (x-popup-menu
            evenement
            (list (file-name-nondirectory (directory-file-name dossier))
                  '("" ("Déplacer vers…" . deplacer)
                    ("Renommer…" . renommer)
                    ("Supprimer…" . supprimer))))
      ('deplacer (metal-dashboard--notes-deplacer dossier evenement))
      ('renommer (metal-dashboard--notes-renommer-dossier dossier))
      ('supprimer (metal-dashboard--notes-supprimer-dossier dossier)))))

(defun metal-dashboard--notes-deplacer-au-point ()
  "Déplacer la note ou le dossier de la ligne ; sinon, demander quelle note."
  (interactive)
  (let ((note (get-text-property (line-beginning-position)
                                 'metal-dashboard-note)))
    (unless note
      (let ((notes (mapcar (lambda (e) (cons (file-name-base (car e)) (car e)))
                           (metal-dashboard--notes-liste-fichiers))))
        (unless notes (user-error "Aucune note dans ce dossier"))
        (setq note (cdr (assoc (completing-read "Note à déplacer : " notes nil t)
                               notes)))))
    (metal-dashboard--notes-deplacer note)))

(defun metal-dashboard--notes-creer-nouvelle ()
  "Demander un nom de note et la créer dans le dossier affiché.
Si l'utilisateur n'a pas tapé l'extension .org, elle est ajoutée
automatiquement. Si le fichier existe déjà, il est simplement ouvert."
  (interactive)
  (let* ((nom (read-string "Nom de la nouvelle note : "))
         (nom-avec-ext (if (string-suffix-p ".org" nom)
                           nom
                         (concat nom ".org")))
         (filepath (expand-file-name nom-avec-ext
                                     (metal-dashboard--notes-dossier-courant)))
         (nouveau (not (file-exists-p filepath))))
    (when (string-empty-p nom)
      (user-error "Nom de note vide"))
    (find-file filepath)
    (when (and nouveau (= (buffer-size) 0))
      (metal-dashboard--notes-creer-template filepath)
      (save-buffer))))

(defun metal-dashboard--notes-liste-fichiers (&optional dossier)
  "Retourner la liste des fichiers .org de DOSSIER (défaut : celui affiché).
Chaque élément est un cons (FILEPATH . MTIME) où MTIME est le
moment de la dernière modification."
  (let ((dir (or dossier (metal-dashboard--notes-dossier-courant))))
    (when (file-directory-p dir)
      (mapcar (lambda (f)
                (cons f (file-attribute-modification-time
                         (file-attributes f))))
              (directory-files dir t "\\`[^.].*\\.org\\'" t)))))

(defun metal-dashboard--notes-trier (fichiers critere)
  "Trier la liste FICHIERS selon CRITERE (`date' ou `nom').
Pour `date', les plus récents apparaissent en premier.  Pour `nom',
casse et accents sont ignorés : « À faire » se range avec les A."
  (cond
   ((eq critere 'nom)
    (sort fichiers (lambda (a b)
                     (string< (metal-dashboard--signets-clef-tri
                               (file-name-nondirectory (car a)))
                              (metal-dashboard--signets-clef-tri
                               (file-name-nondirectory (car b)))))))
   (t  ; date par défaut
    (sort fichiers (lambda (a b)
                     (time-less-p (cdr b) (cdr a)))))))

(defun metal-dashboard--notes-bouton-ouvrir (filepath)
  "Construire l'action qui ouvre FILEPATH en remplaçant le buffer courant."
  (lambda (_button)
    (let ((buffer-notes (current-buffer)))
      (find-file filepath)
      (kill-buffer buffer-notes))))

(defun metal-dashboard--notes-bouton-creer ()
  "Construire l'action qui crée une nouvelle note et remplace le buffer."
  (lambda (_button)
    (let ((buffer-notes (current-buffer)))
      (call-interactively #'metal-dashboard--notes-creer-nouvelle)
      (when (buffer-live-p buffer-notes)
        (kill-buffer buffer-notes)))))

(defun metal-dashboard--notes-changer-tri ()
  "Basculer le critère de tri entre date et nom, puis rafraîchir le buffer."
  (interactive)
  (setq metal-dashboard-notes-tri
        (if (eq metal-dashboard-notes-tri 'date) 'nom 'date))
  (metal-dashboard--notes-actualiser))

(defun metal-dashboard--notes-actualiser ()
  "Redessiner `*Notes rapides*' en restant dans le dossier affiché."
  (interactive)
  (switch-to-buffer (metal-dashboard--notes-rendre)))

(defun metal-dashboard--notes-entree-dossier (dossier)
  "Construire l'entrée de liste de DOSSIER."
  (let* ((notes (cl-loop for d in (cons dossier
                                        (metal-dashboard--notes-tous-dossiers dossier))
                         append (metal-dashboard--notes-liste-fichiers d)))
         (n (length notes))
         (recente (cdr (car (metal-dashboard--notes-trier notes 'date)))))
    (list :nom (file-name-nondirectory dossier)
          :pastille (metal-dashboard--icone "📁")
          :info (if (zerop n) "vide" (format "%d note%s" n (if (> n 1) "s" "")))
          :date (if recente
                    (metal-dashboard--notes-format-date-relative recente)
                  "")
          :aide (format "Ouvrir le dossier %s\nClic droit : déplacer, renommer, supprimer"
                        (file-name-nondirectory dossier))
          :note dossier
          :clic-droit (lambda () (metal-dashboard--notes-menu-dossier dossier))
          :action (lambda () (metal-dashboard--notes-aller dossier)))))

(defun metal-dashboard--notes-rendre ()
  "Dessiner le tampon `*Notes rapides*' et le retourner (sans l'afficher).
Les dossiers viennent en premier, par ordre alphabétique ; le tri choisi
s'applique aux notes."
  (let* ((buf (get-buffer-create "*Notes rapides*"))
         (dossier (metal-dashboard--notes-dossier-courant))
         (racine (metal-dashboard--notes-racine-p dossier))
         (dossiers (metal-dashboard--notes-sous-dossiers dossier))
         (nd (length dossiers))
         (fichiers (metal-dashboard--notes-trier
                    (metal-dashboard--notes-liste-fichiers dossier)
                    metal-dashboard-notes-tri))
         (n (length fichiers))
         (plus-recente (and fichiers
                            (car (sort (mapcar #'cdr fichiers)
                                       (lambda (a b) (time-less-p b a))))))
         (creer (lambda ()
                  (let ((liste (current-buffer)))
                    (call-interactively #'metal-dashboard--notes-creer-nouvelle)
                    (when (buffer-live-p liste) (kill-buffer liste))))))
    (metal-dashboard--liste-rendre
     buf
     (list
      :titre (if racine
                 "Notes rapides"
               (replace-regexp-in-string
                "/" " › " (metal-dashboard--notes-nom-dossier dossier)))
      :dossier dossier
      :resume (concat
               (if (zerop nd) ""
                 (format "%d dossier%s  ·  " nd (if (> nd 1) "s" "")))
               (if plus-recente
                   (format "%d note%s  ·  la plus récente modifiée %s"
                           n (if (> n 1) "s" "")
                           (metal-dashboard--notes-format-date-relative plus-recente))
                 "Aucune note"))
      :pilules (append
                (unless racine
                  (list (metal-dashboard--pilule
                         "#8A93A0" "Retour"
                         "Revenir au dossier parent (touche ^)"
                         #'metal-dashboard--notes-remonter)))
                (list (metal-dashboard--pilule
                       "#C9A220" "Nouvelle note"
                       "Créer une note dans ce dossier (touche n)" creer)
                      (metal-dashboard--pilule
                       "#4A78C8" "Nouveau dossier"
                       "Créer un dossier (touche d)"
                       #'metal-dashboard--notes-nouveau-dossier)))
      :section "Notes"
      :tri metal-dashboard-notes-tri
      :basculer-tri #'metal-dashboard--notes-changer-tri
      :rafraichir #'metal-dashboard--notes-actualiser
      :entrees
      (append
       (mapcar #'metal-dashboard--notes-entree-dossier dossiers)
       (mapcar (lambda (entree)
                 (let ((f (car entree)))
                   (list :nom (file-name-base f)
                         :date (metal-dashboard--notes-format-date-relative (cdr entree))
                         :aide (format "Ouvrir %s\nClic droit : déplacer dans un dossier"
                                       (abbreviate-file-name f))
                         :note f
                         :clic-droit (lambda () (metal-dashboard--notes-deplacer f))
                         :action (lambda ()
                                   (let ((liste (current-buffer)))
                                     (find-file f)
                                     (kill-buffer liste))))))
               fichiers))
      :clavier `(("n" . ,creer)
                 ("d" . metal-dashboard--notes-nouveau-dossier)
                 ("m" . metal-dashboard--notes-deplacer-au-point)
                 ("^" . metal-dashboard--notes-remonter))
      :touches '(("n" . "note") ("d" . "dossier") ("m" . "déplacer"))))
    buf))

(defun metal-dashboard-notes-ouvrir ()
  "Ouvrir le buffer `*Notes rapides*' à la racine du dossier des notes.
Si le dossier n'existe pas, le créer. S'il ne contient ni note ni
dossier, demander immédiatement un nom pour créer la première note."
  (interactive)
  (make-directory metal-dashboard-notes-dir t)
  (setq metal-dashboard--notes-dossier nil)
  (if (and (null (metal-dashboard--notes-liste-fichiers))
           (null (metal-dashboard--notes-sous-dossiers metal-dashboard-notes-dir)))
      ;; Aucune note : on demande directement un nom.
      (call-interactively #'metal-dashboard--notes-creer-nouvelle)
    (switch-to-buffer (metal-dashboard--notes-rendre))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Signets : buffer dédié pour gérer plusieurs fichiers de signets
;;; ═══════════════════════════════════════════════════════════════════

(defcustom metal-dashboard-signets-tri 'date
  "Critère de tri par défaut dans le buffer « Signets ».
Valeurs possibles :
  - `date' : par date de modification, plus récente en premier
  - `nom'  : par ordre alphabétique du nom de fichier"
  :type '(choice (const :tag "Par date" date)
                 (const :tag "Par nom" nom))
  :group 'metal-dashboard)

(defun metal-dashboard--signets-dir ()
  "Retourne le dossier des signets défini dans `metal-org.el'.
Fournit une valeur de repli si le module n'est pas encore chargé."
  (if (boundp 'metal-org-signets-dir)
      metal-org-signets-dir
    (expand-file-name "~/Documents/MetalEmacs/Signets/")))

(defun metal-dashboard--signets-creer-template (filepath)
  "Insérer un en-tête Org standard dans le fichier de signets FILEPATH.
Le titre est dérivé du nom de fichier (sans extension) et une première
section « Général » est ajoutée."
  (let ((titre (file-name-base filepath)))
    (insert (format "#+TITLE: %s\n\n* Général\n" titre))))

(defun metal-dashboard--signets-creer-nouvelle ()
  "Demander un nom de fichier de signets et le créer dans le dossier.
Si l'utilisateur n'a pas tapé l'extension .org, elle est ajoutée
automatiquement. Le fichier créé devient le fichier de signets actif."
  (interactive)
  (let* ((dir (metal-dashboard--signets-dir))
         (nom (read-string "Nom de la nouvelle liste de signets : "))
         (nom-avec-ext (if (string-suffix-p ".org" nom)
                           nom
                         (concat nom ".org")))
         (filepath (expand-file-name nom-avec-ext dir))
         (nouveau (not (file-exists-p filepath))))
    (when (string-empty-p nom)
      (user-error "Nom de fichier de signets vide"))
    (make-directory dir t)
    (when (fboundp 'metal-org-selectionner-signets)
      (metal-org-selectionner-signets filepath))
    (find-file filepath)
    (when (and nouveau (= (buffer-size) 0))
      (metal-dashboard--signets-creer-template filepath)
      (save-buffer))))

(defun metal-dashboard--signets-liste-fichiers ()
  "Retourner la liste des fichiers .org du dossier des signets.
Chaque élément est un cons (FILEPATH . MTIME) où MTIME est le
moment de la dernière modification."
  (let ((dir (metal-dashboard--signets-dir)))
    (when (file-directory-p dir)
      (mapcar (lambda (f)
                (cons f (file-attribute-modification-time
                         (file-attributes f))))
              (directory-files dir t "\\`[^.].*\\.org\\'" t)))))

(defun metal-dashboard--signets-trier (fichiers critere)
  "Trier la liste FICHIERS selon CRITERE (`date' ou `nom').
Pour `date', les plus récents apparaissent en premier.  Pour `nom',
casse et accents sont ignorés : « À faire » se range avec les A."
  (cond
   ((eq critere 'nom)
    (sort fichiers (lambda (a b)
                     (string< (metal-dashboard--signets-clef-tri
                               (file-name-nondirectory (car a)))
                              (metal-dashboard--signets-clef-tri
                               (file-name-nondirectory (car b)))))))
   (t  ; date par défaut
    (sort fichiers (lambda (a b)
                     (time-less-p (cdr b) (cdr a)))))))

(defun metal-dashboard--signets-bouton-ouvrir (filepath)
  "Construire l'action qui ouvre FILEPATH comme fichier de signets actif.
Remplace le buffer de sélection courant."
  (lambda (_button)
    (let ((buffer-signets (current-buffer)))
      (when (fboundp 'metal-org-selectionner-signets)
        (metal-org-selectionner-signets filepath))
      (find-file filepath)
      (kill-buffer buffer-signets))))

(defun metal-dashboard--signets-bouton-creer ()
  "Construire l'action qui crée un nouveau fichier de signets."
  (lambda (_button)
    (let ((buffer-signets (current-buffer)))
      (call-interactively #'metal-dashboard--signets-creer-nouvelle)
      (when (buffer-live-p buffer-signets)
        (kill-buffer buffer-signets)))))

(defun metal-dashboard--signets-changer-tri ()
  "Basculer le critère de tri entre date et nom, puis rafraîchir le buffer."
  (interactive)
  (setq metal-dashboard-signets-tri
        (if (eq metal-dashboard-signets-tri 'date) 'nom 'date))
  (metal-dashboard-signets-ouvrir))

;;; ── Capture d'un lien depuis le presse-papiers ─────────────────────

(defun metal-dashboard--signets-utile (chaine)
  "Retourner CHAINE élaguée si elle contient autre chose que du blanc.
Retourne nil sinon.  Indispensable pour chaîner les sources du
presse-papiers avec `or\\=': le port NS de macOS renvoie la chaîne vide
— et non nil — pour un type de sélection qu\\='il ne gère pas, ce qui
arrêterait le `or\\=' sur une valeur inexploitable."
  (when (stringp chaine)
    (let ((elaguee (string-trim chaine)))
      (unless (string-empty-p elaguee) elaguee))))

(defun metal-dashboard--signets-presse-papiers ()
  "Retourner le contenu du presse-papiers système, ou une chaîne vide.
Interroge la sélection CLIPBOARD sous ses deux types (le navigateur doit
être encore ouvert sous X11), puis retombe sur l'anneau de kill d'Emacs.
Chaque source est ignorée si elle est vide ou ne contient que du blanc."
  (or (metal-dashboard--signets-utile
       (ignore-errors (gui-get-selection 'CLIPBOARD 'UTF8_STRING)))
      (metal-dashboard--signets-utile
       (ignore-errors (gui-get-selection 'CLIPBOARD 'STRING)))
      (metal-dashboard--signets-utile
       (ignore-errors (current-kill 0 t)))
      ""))

(defun metal-dashboard--signets-url-p (chaine)
  "Retourner non-nil si CHAINE ressemble à une adresse http(s)."
  (and (stringp chaine)
       (string-match-p "\\`https?://[^[:space:]]+\\'" chaine)))

(defun metal-dashboard--signets-extraire-url (chaine)
  "Retourner la première adresse http(s) contenue dans CHAINE, ou nil.
Tolère ce qui entoure le lien : titre de page copié avec l'adresse,
guillemets, chevrons, parenthèses Markdown, retours de ligne."
  (when (and (stringp chaine)
             (string-match "https?://[^ \t\n\r\f\"<>]+" chaine))
    ;; Retirer la ponctuation ou les délimiteurs collés à la fin du lien.
    (replace-regexp-in-string "[].,;:!?'\")]+\\'" "" (match-string 0 chaine))))

(defun metal-dashboard--signets-titre-extraire ()
  "Retourner le titre HTML du tampon courant, ou nil.
Le tampon contient la réponse brute de `url-retrieve\=' : ses octets ne
sont pas décodés, d'où le `decode-coding-string\=' — sans lui, tout titre
accentué revenait en mojibake."
  (goto-char (point-min))
  (when (re-search-forward "<title[^>]*>\\([^<]*\\)</title>" nil t)
    (let ((titre (string-trim
                  (replace-regexp-in-string
                   "[ \t\n\r]+" " "
                   (xml-substitute-special
                    (decode-coding-string (match-string 1) 'utf-8))))))
      (unless (string-empty-p titre) titre))))

(defun metal-dashboard--signets-titre-async (url)
  "Lancer la récupération du titre de URL ; retourner une cellule résultat.
Le titre est déposé dans le `car\=' de la cellule dès que la page répond.

La requête ne bloque plus Emacs : `url-retrieve-synchronously\=' gelait
tout, et son argument TIMEOUT ne borne que la boucle d'attente — la
résolution DNS et la poignée de main TLS d'`open-network-stream' lui
échappent, et chaque redirection relance le chrono. L'en-tête Range
demande en outre les premiers kilooctets seulement : le titre est dans
la tête du document, inutile de rapatrier la page entière (les serveurs
qui ignorent Range renvoient simplement tout, sans dommage)."
  (let ((cellule (cons nil nil))
        (url-request-extra-headers '(("Range" . "bytes=0-8191"))))
    (ignore-errors
      (url-retrieve
       url
       (lambda (statut cellule)
         (unwind-protect
             (unless (plist-get statut :error)
               (setcar cellule (metal-dashboard--signets-titre-extraire)))
           (kill-buffer (current-buffer))))
       (list cellule) t t))
    cellule))

(defun metal-dashboard--signets-clef-tri (chaine)
  "Retourner la clef de comparaison de CHAINE : minuscules, sans accents.
La décomposition NFD sépare la lettre de son signe diacritique, qui est
ensuite retiré : « Éducation » et « education » donnent la même clef."
  (replace-regexp-in-string
   "[\u0300-\u036f]" ""
   (ucs-normalize-NFD-string (downcase chaine))))

(defun metal-dashboard--signets-table (candidats)
  "Retourner une table de complétion préservant l'ordre de CANDIDATS.
Sans cela, les interfaces de complétion (Vertico, Ivy, etc.) réordonnent
la liste selon leur propre tri et défont le tri sans accents."
  (lambda (chaine predicat action)
    (if (eq action 'metadata)
        '(metadata (display-sort-function . identity)
                   (cycle-sort-function . identity))
      (complete-with-action action candidats chaine predicat))))

(defcustom metal-dashboard-signets-prefixe "- "
  "Préfixe des entrées de signet écrites dans les fichiers .org.
Vaut « - » : les signets sont des éléments de liste, classés par ordre
alphabétique dans leur sous-liste.  Avec un autre préfixe (« ** » pour des
titres), ils sont ajoutés à la fin, sans être classés."
  :type 'string
  :group 'metal-dashboard)

(defun metal-dashboard--signets-inserer (filepath chemin url titre)
  "Insérer le signet URL/TITRE dans la sous-liste CHEMIN de FILEPATH.
L'entrée est écrite avec `metal-dashboard-signets-prefixe', à sa place
alphabétique.  La sous-liste est créée si elle n'existe pas."
  (metal-signets-inserer
   filepath chemin
   (format "%s[[%s][%s]]" metal-dashboard-signets-prefixe url
           (if (string-empty-p titre) url titre))))

(defun metal-dashboard-signets-ajouter-lien ()
  "Ajouter un signet à partir du lien copié dans le presse-papiers.
L'adresse est reprise automatiquement du presse-papiers ; elle n'est
demandée que si celui-ci n'en contient aucune.  Demande ensuite la liste
de destination (si plusieurs existent), la sous-liste où classer le signet
(« Cours > Corpus » en crée une nouvelle), puis le titre — récupéré en arrière-plan depuis la
page distante."
  (interactive)
  (let ((fichiers (mapcar #'car (metal-dashboard--signets-liste-fichiers))))
    (unless fichiers
      (user-error "Aucune liste de signets : créez-en une d'abord"))
    (let* ((fichier
            (if (cdr fichiers)
                (expand-file-name
                 (completing-read "Liste : "
                                  (mapcar #'file-name-nondirectory fichiers)
                                  nil t)
                 (metal-dashboard--signets-dir))
              (car fichiers)))
           (brut (metal-dashboard--signets-presse-papiers))
           ;; L'adresse est prise telle quelle dans le presse-papiers ; on
           ;; ne demande la saisie que s'il n'y a rien d'exploitable.
           (url (or (metal-dashboard--signets-extraire-url brut)
                    (metal-dashboard--signets-extraire-url
                     (read-string "Aucun lien dans le presse-papiers, URL : ")))))
      (unless (metal-dashboard--signets-url-p url)
        (user-error "Adresse invalide : %s" (or url "")))
      ;; La requête réseau est lancée d'abord et l'invite de section — qui
      ;; ne consulte que le disque — passe avant l'invite de titre : le
      ;; temps de choisir la section, la réponse distante est arrivée et
      ;; l'attente devient invisible.
      (let* ((attente (metal-dashboard--signets-titre-async url))
             (chemins (or (metal-signets-chemins fichier) '(("Général"))))
             (noms (mapcar #'metal-signets-chemin-nom chemins))
             (chemin (metal-signets-lire-chemin
                      (completing-read
                       "Sous-liste (« A > B » pour en créer une) : "
                       (metal-dashboard--signets-table noms)
                       nil nil nil nil (car noms))
                      chemins))
             (titre (read-string "Titre : " (or (car attente) ""))))
        (metal-dashboard--signets-inserer fichier chemin url titre)
        (message "Signet ajouté dans %s (%s)"
                 (file-name-nondirectory fichier)
                 (metal-signets-chemin-nom chemin))))))

(defun metal-dashboard--signets-compter (filepath)
  "Retourner (LIENS . SOUS-LISTES) du fichier FILEPATH, à tous les niveaux."
  (with-temp-buffer
    (insert-file-contents filepath)
    (cons (how-many "\\[\\[[a-z]+:" (point-min) (point-max))
          (length (metal-signets-arbre)))))

(defun metal-dashboard--signets-menu (fichier)
  "Afficher le menu contextuel de la liste de signets FICHIER."
  (when (eq (x-popup-menu last-input-event
                          (list (file-name-base fichier)
                                '("" ("Classer les liens par ordre alphabétique" . trier))))
            'trier)
    (metal-signets-trier-fichier fichier)
    (metal-dashboard--signets-rendre)))

(defun metal-dashboard--signets-rendre ()
  "Dessiner le tampon `*Signets*' et le retourner (sans l'afficher)."
  (let* ((buf (get-buffer-create "*Signets*"))
         (dir (metal-dashboard--signets-dir))
         (fichiers (metal-dashboard--signets-trier
                    (metal-dashboard--signets-liste-fichiers)
                    metal-dashboard-signets-tri))
         (comptes (mapcar (lambda (e)
                            (or (ignore-errors (metal-dashboard--signets-compter (car e)))
                                (cons 0 0)))
                          fichiers))
         (n (length fichiers))
         (total (apply #'+ (mapcar #'car comptes)))
         (pluriel (lambda (k mot) (format "%d %s%s" k mot (if (> k 1) "s" ""))))
         (ajouter (lambda ()
                    (call-interactively #'metal-dashboard-signets-ajouter-lien)
                    ;; Mettre à jour les compteurs sans déplacer l'affichage.
                    (when (get-buffer "*Signets*")
                      (metal-dashboard--signets-rendre))))
         (creer (lambda ()
                  (let ((liste (current-buffer)))
                    (call-interactively #'metal-dashboard--signets-creer-nouvelle)
                    (when (buffer-live-p liste) (kill-buffer liste))))))
    (metal-dashboard--liste-rendre
     buf
     (list
      :titre "Signets"
      :dossier dir
      :resume (format "%s  ·  %s"
                      (funcall pluriel n "liste")
                      (funcall pluriel total "lien"))
      :pilules (list (metal-dashboard--pilule
                      "#7B4FDB" "Ajouter le lien copié"
                      "Capturer l'adresse copiée dans le navigateur (touche a)"
                      ajouter)
                     (metal-dashboard--pilule
                      "#A88BE8" "Nouvelle liste"
                      "Créer une liste de signets (touche n)" creer))
      :section "Listes"
      :tri metal-dashboard-signets-tri
      :basculer-tri #'metal-dashboard--signets-changer-tri
      :rafraichir #'metal-dashboard-signets-ouvrir
      :entrees
      (cl-mapcar
       (lambda (entree compte)
         (let ((f (car entree)))
           (list :nom (file-name-base f)
                 :info (format "%s  ·  %s"
                               (funcall pluriel (car compte) "lien")
                               (funcall pluriel (cdr compte) "sous-liste"))
                 :date (metal-dashboard--notes-format-date-relative (cdr entree))
                 :aide (format "Ouvrir %s\nClic droit : classer les liens"
                               (abbreviate-file-name f))
                 :clic-droit (lambda () (metal-dashboard--signets-menu f))
                 :action (lambda ()
                           (let ((liste (current-buffer)))
                             (when (fboundp 'metal-org-selectionner-signets)
                               (metal-org-selectionner-signets f))
                             (find-file f)
                             (kill-buffer liste))))))
       fichiers comptes)
      :clavier `(("a" . ,ajouter) ("n" . ,creer))
      :touches '(("a" . "ajouter") ("n" . "nouvelle liste"))))
    buf))

(defun metal-dashboard-signets-ouvrir ()
  "Ouvrir le buffer `*Signets*' listant les fichiers de signets du dossier.
Si le dossier n'existe pas, le créer. Si aucun fichier n'existe,
demander immédiatement un nom pour créer le premier."
  (interactive)
  (make-directory (metal-dashboard--signets-dir) t)
  (if (null (metal-dashboard--signets-liste-fichiers))
      ;; Aucun fichier : on demande directement un nom.
      (call-interactively #'metal-dashboard--signets-creer-nouvelle)
    (switch-to-buffer (metal-dashboard--signets-rendre))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Fonctions auxiliaires
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-dashboard--copier-ressources-quarto (dossier-cible)
  "Copier les ressources Quarto dans DOSSIER-CIBLE si absentes."
  (dolist (fichier metal-dashboard-quarto-ressources)
    (let ((source (expand-file-name fichier metal-dashboard-quarto-ressources-dir))
          (cible  (expand-file-name fichier dossier-cible)))
      (when (and (file-exists-p source)
                 (not (file-exists-p cible)))
        (copy-file source cible)
        (message "📋 %s → %s" fichier (abbreviate-file-name dossier-cible))))))

(defun metal-dashboard--insert-clickable (text action &optional help-text)
  "Insérer TEXT comme bouton cliquable avec ACTION."
  (let ((start (point)))
    (insert text)
    (make-text-button start (point)
                      'face '(:foreground "#0066cc" :underline nil)
                      'mouse-face 'highlight
                      'help-echo (or help-text "")
                      'action (lambda (_btn) 
                                (if (commandp action)
                                    (call-interactively action)
                                  (funcall action)))
                      'follow-link t
                      'pointer 'hand)))

(defun metal-dashboard--insert-to-column (column)
  "Insérer des espaces jusqu'à COLUMN.
Cette méthode utilise les colonnes texte Emacs plutôt que des pixels.
Elle est plus stable entre macOS et Windows pour ce dashboard."
  (let ((column (max 0 column)))
    (when (> column (current-column))
      (insert (make-string (- column (current-column)) ? )))))

(defun metal-dashboard--insert-new-file-entry (key icon label action help key-column)
  "Insérer une entrée de création de fichier à KEY-COLUMN."
  (metal-dashboard--insert-to-column key-column)
  (insert (format "[%s] " key))
  (insert icon)
  (insert " ")
  (metal-dashboard--insert-clickable label action help))

(defun metal-dashboard--insert-new-file-row
    (left-key left-icon left-label left-action left-help
              right-key right-icon right-label right-action right-help
              left-key-column right-key-column)
  "Insérer une ligne à deux colonnes pour la section Nouveaux fichiers."
  (metal-dashboard--insert-new-file-entry
   left-key left-icon left-label left-action left-help
   left-key-column)
  (metal-dashboard--insert-to-column right-key-column)
  (metal-dashboard--insert-new-file-entry
   right-key right-icon right-label right-action right-help
   right-key-column)
  (insert "\n"))

(defun metal-dashboard--separator (&optional width)
  "Retourner un séparateur élégant bordeaux de largeur WIDTH."
  (let ((w (or width 80)))
    (propertize (concat (make-string w ?━) "\n")
                'face '(:foreground "#8B0000"))))

(defun metal-dashboard--format-recent-file (file)
  "Formater un fichier récent : nom + dossier parent."
  (let* ((name (file-name-nondirectory file))
         (dir (file-name-nondirectory
               (directory-file-name (file-name-directory file)))))
    (format "%s  (%s)" name dir)))

(defun metal-dashboard--recentf-acceptable-p (file)
  "Retourne t si FILE doit apparaître dans les fichiers récents."
  (and (file-exists-p file)
       ;; Exclure les fichiers temporaires
       (not (string-match-p "^/tmp" file))
       (not (string-match-p "/tmp/" file))
       ;; Exclure les fichiers compilés et de sauvegarde
       (not (string-match-p "\\.elc$" file))
       (not (string-match-p (regexp-quote temporary-file-directory) file))
       (not (string-match-p "recentf$" file))
       (not (string-match-p "#" file))
       (not (string-match-p "~$" file))
       ;; Exclure les copies de conflit de Syncthing
       (not (string-match-p "\\.sync-conflict-" file))
       ;; Exclure les fichiers de cache et configuration Emacs
       (not (string-match-p "\\.cache" file))
       (not (string-match-p "treemacs-persist" file))
       (not (string-match-p "calendrier.org" file))
       (not (string-match-p "eln-cache" file))
       (not (string-match-p "/straight/" file))
       (not (string-match-p "bookmarks$" file))
       (not (string-match-p "places$" file))
       (not (string-match-p "savehist$" file))
       (not (string-match-p "\\.newsrc" file))
       (not (string-match-p "ido\\.last$" file))
       (not (string-match-p "tramp$" file))
       (not (string-match-p "org-id-locations$" file))
       (not (string-match-p "projectile-bookmarks" file))
       (not (string-match-p "\\.gpg$" file))
       ;; Exclure les fichiers auto-save
       (not (string-match-p "^\\." (file-name-nondirectory file)))))

(defvar metal-dashboard-actualites-file
  (expand-file-name "metal-news.org" user-emacs-directory)
  "Fichier org contenant les liens d'actualités.")

(defun metal-dashboard--parse-actualites ()
  "Parser le fichier metal-news.org et retourner une liste de (nom . url)."
  (let ((file metal-dashboard-actualites-file)
        (sites nil))
    (when (file-exists-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (while (re-search-forward "^\\*\\* \\(.+\\)$" nil t)
          (let ((name (match-string 1)))
            (forward-line 1)
            (when (looking-at "^https?://[^ \t\n]+")
              (push (cons name (match-string 0)) sites))))))
    (nreverse sites)))

(defcustom metal-dashboard-actualites-tri 'ordre
  "Critère de tri dans le tampon « Actualités ».
  - `ordre' : l'ordre du fichier metal-news.org
  - `nom'   : par ordre alphabétique du nom du site"
  :type '(choice (const :tag "Ordre du fichier" ordre)
                 (const :tag "Par nom" nom))
  :group 'metal-dashboard)

(defun metal-dashboard--actualites-hote (url)
  "Nom d'hôte de URL, sans « www. »."
  (let ((hote (or (ignore-errors (url-host (url-generic-parse-url url))) url)))
    (replace-regexp-in-string "\\`www\\." "" hote)))

(defun metal-dashboard--actualites-changer-tri ()
  "Basculer le tri des actualités entre l'ordre du fichier et le nom."
  (interactive)
  (setq metal-dashboard-actualites-tri
        (if (eq metal-dashboard-actualites-tri 'nom) 'ordre 'nom))
  (metal-dashboard--actualites-rendre))

(defun metal-dashboard-actualites-ajouter ()
  "Ajouter un site à metal-news.org (adresse prise dans le presse-papiers)."
  (interactive)
  (let* ((url (or (metal-dashboard--signets-extraire-url
                   (metal-dashboard--signets-presse-papiers))
                  (metal-dashboard--signets-extraire-url
                   (read-string "Aucun lien dans le presse-papiers, URL : ")))))
    (unless (metal-dashboard--signets-url-p url)
      (user-error "Adresse invalide : %s" (or url "")))
    (let* ((attente (metal-dashboard--signets-titre-async url))
           (nom (read-string "Nom du site : "
                             (or (car attente)
                                 (metal-dashboard--actualites-hote url))))
           (fichier metal-dashboard-actualites-file))
      (with-temp-buffer
        (when (file-exists-p fichier) (insert-file-contents fichier))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (unless (save-excursion (re-search-backward "^\\* " nil t))
          (insert "* Sites d'actualités\n"))
        (insert "\n** " nom "\n" url "\n")
        (write-region (point-min) (point-max) fichier nil 'silent))
      (message "Site ajouté : %s" nom)
      (when (get-buffer "*Actualités*")
        (metal-dashboard--actualites-rendre)))))

(defun metal-dashboard--actualites-rendre ()
  "Dessiner le tampon `*Actualités*' et le retourner (sans l'afficher)."
  (let* ((buf (get-buffer-create "*Actualités*"))
         (fichier metal-dashboard-actualites-file)
         (sites (metal-dashboard--parse-actualites))
         (sites (if (eq metal-dashboard-actualites-tri 'nom)
                    (sort (copy-sequence sites)
                          (lambda (x y) (string-collate-lessp
                                         (car x) (car y) nil t)))
                  sites))
         (n (length sites))
         (editer (lambda ()
                   (find-file fichier)))
         (ajouter (lambda ()
                    (call-interactively #'metal-dashboard-actualites-ajouter))))
    (metal-dashboard--liste-rendre
     buf
     (list
      :titre "Actualités"
      :dossier (file-name-directory fichier)
      :resume (format "%d site%s" n (if (> n 1) "s" ""))
      :pilules (list (metal-dashboard--pilule
                      "#2C55C9" "Ajouter le lien copié"
                      "Ajouter le site copié dans le navigateur (touche a)"
                      ajouter)
                     (metal-dashboard--pilule
                      "#7C95DE" "Modifier la liste"
                      "Ouvrir metal-news.org (touche e)" editer))
      :section "Sites"
      :tri (if (eq metal-dashboard-actualites-tri 'nom) 'nom 'date)
      :tri-libelle "ordre"
      :basculer-tri #'metal-dashboard--actualites-changer-tri
      :rafraichir #'metal-dashboard-actualites-menu
      :entrees
      (mapcar (lambda (site)
                (let ((url (cdr site)))
                  (list :nom (car site)
                        :date (metal-dashboard--actualites-hote url)
                        :aide (format "Ouvrir %s dans le navigateur" url)
                        :action (lambda () (browse-url url)))))
              sites)
      :clavier `(("a" . ,ajouter) ("e" . ,editer))
      :touches '(("a" . "ajouter") ("e" . "modifier"))))
    buf))

(defun metal-dashboard-actualites-menu ()
  "Ouvrir le tampon `*Actualités*' listant les sites de metal-news.org."
  (interactive)
  (if (null (metal-dashboard--parse-actualites))
      (progn
        (message "Aucun site trouvé dans %s" metal-dashboard-actualites-file)
        (when (y-or-n-p "Créer le fichier metal-news.org ? ")
          (find-file metal-dashboard-actualites-file)))
    (switch-to-buffer (metal-dashboard--actualites-rendre))))

(defun metal-dashboard--make-action-button (label help-text action)
  "Créer un bouton cliquable avec LABEL, HELP-TEXT et ACTION."
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] action)
    (define-key map (kbd "RET") action)
    (propertize label
                'mouse-face 'highlight
                'help-echo help-text
                'keymap map)))

(defun metal-dashboard--make-file-link (filepath &optional display-name)
  "Créer un lien cliquable vers FILEPATH avec DISPLAY-NAME optionnel."
  (let ((name (or display-name filepath)))
    (propertize name
                'face '(:foreground "#0066cc")
                'mouse-face 'highlight
                'help-echo filepath
                'keymap (let ((map (make-sparse-keymap)))
                          (define-key map [mouse-1]
                            (lambda () (interactive) (find-file filepath)))
                          (define-key map (kbd "RET")
                            (lambda () (interactive) (find-file filepath)))
                          map))))

(defun metal-dashboard--header-buttons ()
  "Créer la barre de boutons d'en-tête."
  (let* ((px (metal-dashboard--icone-taille-px))
         (icon-folder    (metal-dashboard--icone "❓" (round (* px 1.6))))
         (icon-calendar  (metal-dashboard--icone "📅" (round (* px 1.5))))
         (icon-notes     (metal-dashboard--icone "📝" (round (* px 1.5))))
         (icon-signets   (metal-dashboard--icone "🔖" (round (* px 1.4))))
         (icon-news      (metal-dashboard--icone "📰" (round (* px 1.5))))
         (icon-assistant (metal-dashboard--icone "🔧" (round (* px 1.5))))

         (text-face '(:foreground "#0066cc" :weight bold)))
    (concat
     (metal-dashboard--make-action-button
      (concat icon-folder " " (propertize "METAL" 'face text-face))
      "Ouvrir l'aide-mémoire de MetalEmacs"
      #'metal-aide-memoire-ouvrir)
     "  "
     (metal-dashboard--make-action-button
      (concat icon-calendar " " (propertize "Calendrier" 'face text-face))
      "Ouvrir le calendrier"
      (lambda ()
        (interactive)
        (if (fboundp 'metal-calendrier-ouvrir)
            (metal-calendrier-ouvrir)
          (calendar))))
     "  "
     (metal-dashboard--make-action-button
      (concat icon-notes " " (propertize "Notes rapides" 'face text-face))
      "Ouvrir les notes rapides"
      (lambda ()
        (interactive)
        (metal-dashboard-notes-ouvrir)))
     "  "
     (metal-dashboard--make-action-button
      (concat icon-signets " " (propertize "Signets" 'face text-face))
      "Ouvrir les signets web"
      (lambda ()
        (interactive)
        (metal-dashboard-signets-ouvrir)))
     "  "
     (metal-dashboard--make-action-button
      (concat icon-news " " (propertize "Actualités" 'face text-face))
      "Choisir un site d'actualités"
      #'metal-dashboard-actualites-menu)
     "  "
     (metal-dashboard--make-action-button
      (concat icon-assistant " " (propertize "Assistant" 'face text-face))
      "Ouvrir l'assistant d'installation"
      (lambda ()
        (interactive)
        (require 'metal-deps nil t)
        (if (fboundp 'metal-deps-afficher-etat)
            (metal-deps-afficher-etat)
          (message "metal-deps non disponible - vérifiez que le fichier existe"))))
     "  "
     (if (fboundp 'metal-agent-dashboard-buttons)
          (or (metal-agent-dashboard-buttons) "")
       ""))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Fonctions de création de fichiers
;;; ═══════════════════════════════════════════════════════════════════
(defun metal-dashboard--treemacs-selected-dir ()
  "Retourne le dossier sélectionné dans Treemacs.
Si un fichier est sélectionné, retourne son dossier parent.
Sinon, affiche un message d'erreur."
  (let* ((buf (and (fboundp 'treemacs-get-local-buffer)
                   (treemacs-get-local-buffer)))
         (win (and (buffer-live-p buf)
                   (get-buffer-window buf t)))
         (pos (and win (window-point win)))
         (path (and pos
                    (with-current-buffer buf
                      (get-text-property pos :path)))))
    (cond
     ;; Cas 1 : dossier
     ((and path (file-directory-p path))
      (file-name-as-directory path))

     ;; Cas 2 : fichier
     ((and path (file-regular-p path))
      (file-name-directory path))

     ;; Cas 3 : autre chemin existant
     ((and path (file-exists-p path))
      (file-name-directory path))

     ;; Cas 4 : rien → message utilisateur
     (t
      (user-error "Veuillez sélectionner un dossier ou un fichier dans Treemacs")))))

(defun metal-dashboard--create-new-file (extension prompt &optional template)
  "Créer un nouveau fichier dans le dossier sélectionné dans Treemacs."
  (cl-block metal-dashboard--create-new-file
    (let* ((dir (metal-dashboard--treemacs-selected-dir))
           (name (string-trim (read-string prompt)))
           (replace nil))

      (unless dir
        (user-error "Aucun dossier Treemacs sélectionné"))

      (when (string-empty-p name)
        (user-error "Nom de fichier vide"))

      (when (string-match-p "[/\\]" name)
        (user-error "Le nom ne doit pas contenir / ou \\"))

      ;; Évite test.qmd.qmd
      (when (string-suffix-p extension name t)
        (setq name (substring name 0 (- (length name) (length extension)))))

      (let ((filepath (expand-file-name (concat name extension) dir)))

        (when (file-exists-p filepath)
          (let ((choice (read-char-choice
                         (format "« %s » existe déjà : [r]emplacer, [o]uvrir, [a]nnuler ? "
                                 (file-name-nondirectory filepath))
                         '(?r ?o ?a))))
            (pcase choice
              (?r (setq replace t))
              (?o (find-file filepath)
                  (cl-return-from metal-dashboard--create-new-file))
              (?a (message "Annulé.")
                  (cl-return-from metal-dashboard--create-new-file)))))

        ;; Crée seulement le dossier parent, jamais le fichier comme dossier.
        (make-directory (file-name-directory filepath) t)

        (find-file filepath)
        (when (or (= (buffer-size) 0) replace)
          (erase-buffer)
          (when template
            (insert template)))
        (save-buffer)
        (message "Fichier créé : %s" filepath)))))

(defun metal-dashboard-new-qmd ()
  "Créer une présentation Quarto."
  (interactive)
  (let* ((template (metal-quarto--modele "presentation-quarto.txt")))
    (metal-dashboard--create-new-file
     ".qmd"
     "Présentation Quarto: "
     template)
    ;; Copier les ressources Quarto dans le dossier de la présentation
    (when (and buffer-file-name
               (string-suffix-p ".qmd" buffer-file-name t))
      (metal-dashboard--copier-ressources-quarto
       (file-name-directory buffer-file-name)))))

(defun metal-dashboard-new-qmd-document ()
  "Créer un document Quarto, avec ou sans en-tête selon le contexte du dossier.

Si le dossier fournit déjà la configuration (via `_metadata.yml' complet, ou
via un `_quarto.yml' ancêtre), le document est créé sans front matter et
amorcé par un titre de section.  Sinon il reçoit la front matter complète du
modèle partagé `modeles/quarto-config.txt', via
`metal-quarto-front-matter-document'.

Dans un dossier entièrement vide, le minibuffer propose de basculer en
document réparti sur plusieurs fichiers.  Le squelette écrit alors est :

  _metadata.yml
  maître.qmd
  Chapitres/          (ou Fichiers/, au choix)

Le fichier nommé à l'invite devient le document maître.  Les documents créés
ensuite dans le sous-dossier sont détectés comme chapitres : pas de front
matter, et leur `include' est ajouté au maître.  La question multifichiers
n'est jamais posée si le dossier contient déjà un .qmd."
  (interactive)
  (let* ((dir (metal-dashboard--treemacs-selected-dir))
         (ctx (and (fboundp 'metal-quarto-contexte-dossier)
                   (metal-quarto-contexte-dossier dir)))
         (dossier-chapitres nil))

    (when (and (eq ctx 'vierge)
               (y-or-n-p "Dossier vide — document réparti sur plusieurs fichiers ? "))
      (setq dossier-chapitres
            (completing-read "Nom du sous-dossier des fichiers : "
                             metal-quarto-dossiers-chapitres
                             nil nil
                             (car metal-quarto-dossiers-chapitres)))
      (metal-quarto--creer-metadata dir)
      (make-directory (expand-file-name dossier-chapitres dir) t)
      (setq ctx 'maitre))

    (metal-dashboard--create-new-file
     ".qmd"
     (if (eq ctx 'maitre) "Document maître: " "Document Quarto: ")
     (if (memq ctx '(chapitre metadata maitre))
         ""
       (metal-quarto-front-matter-document)))

    (when (and buffer-file-name
               (string-suffix-p ".qmd" buffer-file-name t))
      (when (= (buffer-size) 0)
        (pcase ctx
          ;; Document maître : titre seul, le reste vient de `_metadata.yml'.
          ('maitre
           (insert "---\n"
                   "title: \"" (file-name-base buffer-file-name) "\"\n"
                   "---\n\n"
                   "<!-- Un include par fichier, dans l'ordre de lecture.\n"
                   "     Les documents créés dans " dossier-chapitres "/ s'ajoutent ici. -->\n\n"))
          ;; Sans front matter : amorcer par un titre de section.
          ((or 'chapitre 'metadata)
           (insert "# " (file-name-base buffer-file-name) "\n\n")))
        (save-buffer))

      ;; Un chapitre s'annonce au maître ; les ressources vivent à la racine.
      (if (eq ctx 'chapitre)
          (metal-quarto--ajouter-include buffer-file-name)
        (metal-dashboard--copier-ressources-quarto
         (file-name-directory buffer-file-name))))))

(defun metal-dashboard-new-python ()
  "Créer un fichier Python."
  (interactive)
  (metal-dashboard--create-new-file
   ".py"
   "Fichier Python: "
   "#!/usr/bin/env python3\n# -*- coding: utf-8 -*-\n\n"))

(defun metal-dashboard-new-prolog ()
  "Créer un fichier Prolog."
  (interactive)
  (metal-dashboard--create-new-file
   ".pl"
   "Fichier Prolog: "
   "% -*- mode: prolog -*-\n\n"))

(defun metal-dashboard-new-org-document ()
  "Créer un document Org-mode."
  (interactive)
  (metal-dashboard--create-new-file
   ".org"
   "Document Org-mode: "
   (concat
    ":HEADER: \n"
    "#+TITLE: \n"
    "#+SUBTITLE: \n"
    "#+AUTHOR: \n"
    "#+DATE: \n"
    "#+OPTIONS: toc:nil num:t date:nil\n"
    "#+OUTPUT_TYPE: document\n"
    "#+LATEX_CLASS: article\n"
    "#+LATEX_HEADER: \\usepackage[margin=1in]{geometry}\n"
    "#+LATEX_HEADER: \\usepackage{listings}\n"
    "#+LATEX_HEADER: \\lstset{basicstyle=\\ttfamily\\small, breaklines=true, frame=single, columns=fullflexible, keepspaces=true, showstringspaces=false}\n"
    ":END: \n"
    "\n")))

(defun metal-dashboard-new-drawio ()
  "Créer un diagramme draw.io et l'ouvrir dans draw.io."
  (interactive)
  (let* ((dir (metal-dashboard--treemacs-selected-dir))
         (name (string-trim (read-string "Diagramme draw.io: ")))
         (filepath nil)
         (replace nil))
    (when (string-empty-p name)
      (user-error "Nom de fichier vide"))
    (when (string-match-p "[/\\]" name)
      (user-error "Le nom ne doit pas contenir / ou \\"))
    (when (string-suffix-p ".drawio" name t)
      (setq name (substring name 0 (- (length name) (length ".drawio")))))
    (setq filepath (expand-file-name (concat name ".drawio") dir))

    (when (file-exists-p filepath)
      (let ((choice (read-char-choice
                     (format "« %s » existe déjà : [r]emplacer, [o]uvrir, [a]nnuler ? "
                             (file-name-nondirectory filepath))
                     '(?r ?o ?a))))
        (pcase choice
          (?r (setq replace t))
          (?o (metal-dashboard--open-in-drawio filepath)
              (cl-return-from metal-dashboard-new-drawio))
          (?a (message "Annulé.")
              (cl-return-from metal-dashboard-new-drawio)))))

    (when (or replace (not (file-exists-p filepath)))
      (with-temp-file filepath
        (insert
         "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
         "<mxfile host=\"app.diagrams.net\" type=\"device\">\n"
         "  <diagram id=\"diag1\" name=\"Page-1\">\n"
         "    <mxGraphModel dx=\"1024\" dy=\"768\" grid=\"1\" gridSize=\"10\" guides=\"1\" tooltips=\"1\" connect=\"1\" arrows=\"1\" fold=\"1\" page=\"1\" pageScale=\"1\" pageWidth=\"1169\" pageHeight=\"827\" math=\"0\" shadow=\"0\">\n"
         "      <root>\n"
         "        <mxCell id=\"0\"/>\n"
         "        <mxCell id=\"1\" parent=\"0\"/>\n"
         "      </root>\n"
         "    </mxGraphModel>\n"
         "  </diagram>\n"
         "</mxfile>\n")))

    (message "Ouverture de %s dans draw.io..."
             (file-name-nondirectory filepath))
    (metal-dashboard--open-in-drawio filepath)))

(defun metal-dashboard--open-in-drawio (filepath)
  "Ouvre FILEPATH dans draw.io Desktop ou la version web sur Linux."
  (let ((filepath (expand-file-name filepath)))
    (pcase system-type
      ('darwin
       (start-process "drawio" nil "open" "-a" "draw.io" filepath))
      ('windows-nt
       (let ((drawio-exe
              (or (executable-find "drawio")
                  (expand-file-name
                   "scoop/apps/draw.io/current/draw.io.exe"
                   (or (getenv "HOME") (getenv "USERPROFILE"))))))
         (if (and drawio-exe (file-exists-p drawio-exe))
             (start-process "drawio" nil drawio-exe filepath)
           (start-process "drawio" nil "cmd" "/c" "start" "" filepath))))
      ('gnu/linux
       (let ((drawio-exe (or (executable-find "drawio")
                             (and (file-exists-p "/usr/bin/drawio") "/usr/bin/drawio"))))
         (if drawio-exe
             (start-process "drawio" nil drawio-exe filepath)
           ;; Pas de draw.io Desktop — ouvrir la version web
           (browse-url "https://app.diagrams.net/")
           (message "draw.io web ouvert — utilisez Fichier > Ouvrir pour charger %s"
                    (file-name-nondirectory filepath))))))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Fonction principale du dashboard
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-dashboard--date-francaise ()
  "Retourne la date en français, indépendamment de la locale."
  (let* ((jours '("Dimanche" "Lundi" "Mardi" "Mercredi" "Jeudi" "Vendredi" "Samedi"))
         (mois '("janvier" "février" "mars" "avril" "mai" "juin"
                 "juillet" "août" "septembre" "octobre" "novembre" "décembre"))
         (maintenant (decode-time))
         (jour-semaine (nth (nth 6 maintenant) jours))
         (jour (nth 3 maintenant))
         (nom-mois (nth (1- (nth 4 maintenant)) mois))
         (annee (nth 5 maintenant)))
    (format "%s %d %s %d" jour-semaine jour nom-mois annee)))

;;; ── Mise en forme (couleurs, pastilles, boutons) ───────────────────

(defconst metal-dashboard--types
  ;; type  libellé  encre-clair  fond-clair  encre-sombre  fond-sombre
  '((qmd   "QMD" "#2448B0" "#E3E9F8" "#8AA8FF" "#252E45")
    (py    "PY"  "#7A5A00" "#F6EED6" "#E6C16A" "#36311E")
    (pl    "PL"  "#A63E06" "#FBE7DA" "#F0955E" "#3A2A20")
    (org   "ORG" "#5B33B5" "#ECE5FA" "#B79CF7" "#2F2940")
    (pdf   "PDF" "#A42525" "#F8E1E1" "#F07F7F" "#3A2426")
    (el    "EL"  "#16725C" "#DDF0EA" "#6FCFB5" "#1F3531")
    (dia   "DIA" "#16725C" "#DDF0EA" "#6FCFB5" "#1F3531")
    (autre nil   "#4A5260" "#E9EBEE" "#AEB6C1" "#2A2D33"))
  "Libellé et couleurs des pastilles de type de fichier.")

(defconst metal-dashboard--extensions
  '(("qmd" . qmd) ("md" . qmd) ("py" . py) ("pl" . pl) ("pro" . pl)
    ("org" . org) ("pdf" . pdf) ("el" . el) ("drawio" . dia))
  "Correspondance extension → type de pastille.")

(defun metal-dashboard--sombre-p ()
  "Retourner non nil si le thème courant est sombre."
  (if (fboundp 'metal-apparence-sombre-p)
      (metal-apparence-sombre-p)
    (eq (frame-parameter nil 'background-mode) 'dark)))

(defun metal-dashboard--couleur (cle)
  "Retourner la couleur d'interface CLE pour le thème courant."
  (let ((sombre (metal-dashboard--sombre-p)))
    (pcase cle
      ('accent  (if sombre "#8AA8FF" "#2C55C9"))
      ('pilule  (if (fboundp 'metal-apparence-couleur)
                    (metal-apparence-couleur 'bg-dim (if sombre "#1E2126" "#EDEFF2"))
                  (if sombre "#1E2126" "#EDEFF2")))
      ('survol  (if sombre "#2B303A" "#DCE4F7"))
      ('bordure (if (fboundp 'metal-apparence-couleur)
                    (metal-apparence-couleur 'border (if sombre "#3A3F48" "#C9CED6"))
                  (if sombre "#3A3F48" "#C9CED6")))
      (_ nil))))

;; Segoe UI (Windows) a des métriques verticales plus hautes que
;; Helvetica Neue (macOS) : à interligne égal, les lignes s'écartent
;; davantage sous Windows.  On compense par plateforme.
(defcustom metal-dashboard-interligne
  (if (eq system-type 'windows-nt) 0.12 0.35)
  "Interligne du tableau de bord (fraction de la hauteur de ligne)."
  :type 'number
  :group 'metal-apparence)

(defvar metal-dashboard--mono nil
  "Famille monospace utilisée dans le tableau de bord (calculée au rendu).")

(defcustom metal-dashboard-marge 2
  "Marge gauche et droite du tableau de bord (en colonnes)."
  :type 'integer
  :group 'metal-apparence)

(defun metal-dashboard--aller (colonne)
  "Retourner un espace qui aligne la suite à COLONNE."
  (propertize " " 'display `(space :align-to ,colonne)))

(defun metal-dashboard--centrer (texte largeur)
  "Centrer TEXTE dans LARGEUR caractères."
  (let* ((n (max 0 (- largeur (length texte))))
         (g (/ n 2)))
    (concat (make-string g ?\s) texte (make-string (- n g) ?\s))))

(defun metal-dashboard--type-fichier (fichier)
  "Retourner (TYPE . LIBELLÉ) de la pastille pour FICHIER."
  (let* ((ext (downcase (or (file-name-extension fichier) "")))
         (type (or (cdr (assoc ext metal-dashboard--extensions)) 'autre))
         (libelle (or (nth 1 (assq type metal-dashboard--types))
                      (upcase (truncate-string-to-width
                               (if (string-empty-p ext) "—" ext) 3)))))
    (cons type libelle)))

(defun metal-dashboard--pastille (type &optional libelle)
  "Retourner la pastille colorée du TYPE, avec LIBELLE éventuel."
  (let* ((e (assq type metal-dashboard--types))
         (sombre (metal-dashboard--sombre-p))
         (encre (if sombre (nth 4 e) (nth 2 e)))
         (fond  (if sombre (nth 5 e) (nth 3 e))))
    (propertize (metal-dashboard--centrer (or libelle (nth 1 e) "") 3)
                'face `(:family ,metal-dashboard--mono :height 0.8 :weight bold
                        :foreground ,encre :background ,fond
                        :box (:line-width (6 . 3) :color ,fond)))))

(defun metal-dashboard--carre (couleur fond)
  "Petit carré COULEUR sur FOND (SVG ; repli : caractère ■)."
  (if (and (display-graphic-p) (image-type-available-p 'svg))
      (let ((px (max 8 (round (* (frame-char-height) 0.45)))))
        (propertize
         " " 'display
         (create-image
          (format "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'><rect width='%d' height='%d' fill='%s'/><rect width='%d' height='%d' rx='2' fill='%s'/></svg>"
                  px px px px fond px px couleur)
          'svg t :ascent 'center)))
    (propertize "■" 'face `(:foreground ,couleur))))

(defun metal-dashboard--cliquable (texte action aide &optional mouse-face)
  "Rendre TEXTE cliquable (souris et RET) : ACTION, infobulle AIDE."
  (let ((map (make-sparse-keymap))
        (cmd (if (commandp action)
                 action
               (lambda () (interactive) (funcall action)))))
    (define-key map [mouse-1] cmd)
    (define-key map (kbd "RET") cmd)
    (propertize texte
                'mouse-face (or mouse-face 'highlight)
                'help-echo aide
                'pointer 'hand
                'keymap map)))

(defun metal-dashboard--pilule (couleur libelle aide action)
  "Bouton arrondi : carré COULEUR, LIBELLE, infobulle AIDE, ACTION."
  (let* ((fond  (metal-dashboard--couleur 'pilule))
         (survol (metal-dashboard--couleur 'survol))
         (face  `(:background ,fond :weight medium
                  :box (:line-width (12 . 7) :color ,fond)))
         (s (concat (metal-dashboard--carre couleur fond) "  " libelle)))
    (add-face-text-property 0 (length s) face t s)
    (metal-dashboard--cliquable
     s action aide
     `(:background ,survol :box (:line-width (12 . 7) :color ,survol)))))

(defun metal-dashboard--touche (touche)
  "Indication de raccourci clavier TOUCHE."
  (propertize (concat " " touche " ")
              'face `(:family ,metal-dashboard--mono :height 0.8
                      :inherit shadow
                      :box (:line-width 1 :color ,(metal-dashboard--couleur 'bordure)))))

(defun metal-dashboard--titre-section (texte)
  "Titre de section discret, en capitales."
  (propertize (upcase texte) 'face '(:inherit shadow :height 0.8 :weight bold)))

(defun metal-dashboard--lien (texte action aide)
  "Lien textuel couleur d'accent."
  (metal-dashboard--cliquable
   (propertize texte 'face `(:foreground ,(metal-dashboard--couleur 'accent)))
   action aide))

(defun metal-dashboard--prenom ()
  "Prénom de l'accueil, ou nil."
  (and (fboundp 'metal-utilisateur-prenom-affiche)
       (metal-utilisateur-prenom-affiche)))

;;; ── Rendu ──────────────────────────────────────────────────────────

(defun metal-dashboard--inserer-entete (marge largeur)
  "Insérer la date, l'accueil et les boutons de navigation."
  (insert (propertize (metal-dashboard--date-francaise) 'face 'shadow)
          (metal-dashboard--aller (- (+ marge largeur) 15))
          (propertize "MetalEmacs 1.1" 'face 'shadow)
          "\n")
  (let ((prenom (metal-dashboard--prenom)))
    (insert (metal-dashboard--cliquable
             (propertize (if prenom (format "Bonjour, %s" prenom) "Bonjour")
                         'face '(:height 1.8 :weight semi-bold))
             (lambda ()
               (when (fboundp 'metal-utilisateur-definir-prenom)
                 (call-interactively 'metal-utilisateur-definir-prenom)))
             "Modifier le prénom affiché"
             '(:height 1.8 :weight semi-bold))
            "\n\n"))
  (let ((boutons
         (list
          (metal-dashboard--pilule
           "#D9534F" "METAL" "Ouvrir l'aide-mémoire de MetalEmacs"
           #'metal-aide-memoire-ouvrir)
          (metal-dashboard--pilule
           "#E0701E" "Calendrier" "Ouvrir le calendrier"
           (lambda ()
             (if (fboundp 'metal-calendrier-ouvrir)
                 (metal-calendrier-ouvrir)
               (calendar))))
          (metal-dashboard--pilule
           "#C9A220" "Notes rapides" "Ouvrir les notes rapides"
           #'metal-dashboard-notes-ouvrir)
          (metal-dashboard--pilule
           "#7B4FDB" "Signets" "Ouvrir les signets web"
           #'metal-dashboard-signets-ouvrir)
          (metal-dashboard--pilule
           "#2C55C9" "Actualités" "Ouvrir les sites d'actualités"
           #'metal-dashboard-actualites-menu)
          (metal-dashboard--pilule
           "#1F9E80" "Assistant" "Ouvrir l'assistant d'installation"
           (lambda ()
             (require 'metal-deps nil t)
             (if (fboundp 'metal-deps-afficher-etat)
                 (metal-deps-afficher-etat)
               (message "metal-deps non disponible")))))))
    (insert (mapconcat #'identity boutons "   "))
    (when (fboundp 'metal-agent-dashboard-buttons)
      (let ((extra (metal-agent-dashboard-buttons)))
        (when (and extra (not (string-empty-p extra)))
          (insert "   " extra))))
    (insert "\n\n\n")))

(defun metal-dashboard--inserer-nouveau (marge largeur)
  "Insérer la grille « Nouveau » (2 rangées de 3 cartes)."
  (insert (metal-dashboard--titre-section "Nouveau") "\n")
  (let* ((cartes
          `(("p" qmd "Présentation" "Quarto · Beamer"
             metal-dashboard-new-qmd "Créer une présentation Quarto")
            ("d" qmd "Document" "Quarto · LuaLaTeX"
             metal-dashboard-new-qmd-document "Créer un document Quarto")
            ("y" py "Python" "Script .py"
             metal-dashboard-new-python "Créer un fichier Python")
            ("r" pl "Prolog" "SWI-Prolog .pl"
             metal-dashboard-new-prolog "Créer un fichier Prolog")
            ("o" org "Document Org" "Notes .org"
             metal-dashboard-new-org-document "Créer un document Org-mode")
            ("g" dia "Diagramme" "draw.io"
             metal-dashboard-new-drawio "Créer un diagramme draw.io")))
         (colw (/ largeur 3)))
    (dolist (rangee (list (seq-take cartes 3) (seq-drop cartes 3)))
      (let ((ligne1 "") (ligne2 "") (i 0))
        (dolist (c rangee)
          (pcase-let* ((`(,touche ,type ,nom ,desc ,action ,aide) c)
                       (x (+ marge (* i colw))))
            (setq ligne1
                  (concat ligne1
                          (metal-dashboard--aller x)
                          (metal-dashboard--cliquable
                           (concat (metal-dashboard--pastille type)
                                   (metal-dashboard--aller (+ x 6))
                                   (propertize nom 'face '(:weight semi-bold)))
                           action (format "%s (touche %s)" aide touche)))
                  ligne2
                  (concat ligne2
                          (metal-dashboard--aller (+ x 6))
                          (propertize desc 'face '(:inherit shadow :height 0.9))))
            (setq i (1+ i))))
        (insert ligne1 "\n" ligne2 "\n\n"))))
  (insert "\n"))

(defun metal-dashboard--recents-par-date (fichiers)
  "Trier FICHIERS du plus récemment modifié au plus ancien.
C'est la date de modification que l'onglet affiche : l'ordre de la
liste suit donc la colonne des dates.  Les fichiers absents sont omis."
  (let ((dates (delq nil
                     (mapcar (lambda (f)
                               (let ((attrs (file-attributes f)))
                                 (and attrs
                                      (cons f (file-attribute-modification-time
                                               attrs)))))
                             fichiers))))
    (mapcar #'car
            (sort dates (lambda (a b) (time-less-p (cdr b) (cdr a)))))))

(defun metal-dashboard-recents-tous ()
  "Afficher tous les fichiers récents dans un onglet Dired (metal-dired).
Les fichiers sont triés du plus récemment modifié au plus ancien.
Repli sur la sélection au minitampon si metal-dired n'est pas chargé."
  (interactive)
  (if (fboundp 'metal-dired-liste)
      (metal-dired-liste
       "Fichiers récents"
       (metal-dashboard--recents-par-date
        (seq-filter #'metal-dashboard--recentf-acceptable-p recentf-list)))
    (call-interactively (if (fboundp 'recentf-open) #'recentf-open #'recentf-open-files))))

(defun metal-dashboard--inserer-recents (marge largeur)
  "Insérer la liste numérotée des fichiers récents."
  (insert (metal-dashboard--titre-section "Fichiers récents")
          (metal-dashboard--aller (- (+ marge largeur) 13))
          (metal-dashboard--lien
           "Tout afficher"
           #'metal-dashboard-recents-tous
           "Tous les fichiers récents, dans un onglet Dired")
          "\n")
  (let* ((fichiers (seq-take
                    (seq-filter #'metal-dashboard--recentf-acceptable-p
                                recentf-list)
                    9))
         (x-nom (+ marge 6))
         (x-dossier (+ marge (max 34 (round (* largeur 0.6)))))
         (x-num (- (+ marge largeur) 2))
         (n 0))
    (if (null fichiers)
        (insert (propertize "Aucun fichier récent pour l'instant." 'face 'shadow) "\n")
      (dolist (f fichiers)
        (setq n (1+ n))
        (let* ((type (metal-dashboard--type-fichier f))
               (nom (truncate-string-to-width
                     (file-name-nondirectory f) (- x-dossier x-nom 2) nil nil "…"))
               (dossier (truncate-string-to-width
                         (file-name-nondirectory
                          (directory-file-name (file-name-directory f)))
                         (max 8 (- x-num x-dossier 3)) nil nil "…"))
               (chemin f))
          (insert (metal-dashboard--aller marge)
                  (metal-dashboard--cliquable
                   (concat (metal-dashboard--pastille (car type) (cdr type))
                           (metal-dashboard--aller x-nom)
                           (propertize nom 'face `(:family ,metal-dashboard--mono)))
                   (lambda () (find-file chemin))
                   chemin)
                  (metal-dashboard--aller x-dossier)
                  (propertize dossier 'face 'shadow)
                  (metal-dashboard--aller x-num)
                  (propertize (number-to-string n)
                              'face `(:inherit shadow :family ,metal-dashboard--mono))
                  "\n")))))
  (insert "\n\n")
  ;; Retourner la liste affichée pour les raccourcis 1 à 9.
  (seq-take (seq-filter #'metal-dashboard--recentf-acceptable-p recentf-list) 9))

(defun metal-dashboard--inserer-reglages ()
  "Insérer la ligne discrète des réglages d'affichage."
  (let ((sep (propertize "     ·     " 'face 'shadow))
        (police (if (fboundp 'metal-font-height) (metal-font-height) 120))
        (icones (if (fboundp 'metal-toolbar-emoji-size) (metal-toolbar-emoji-size) 120))
        (rafraichir (lambda (f) (lambda () (when (fboundp f) (funcall f) (metal-dashboard-open))))))
    (insert
     (propertize (format "Police %d  " police) 'face 'shadow)
     (metal-dashboard--lien "−" (funcall rafraichir 'metal-font-decrease) "Diminuer la police (touche -)")
     "  "
     (metal-dashboard--lien "+" (funcall rafraichir 'metal-font-increase) "Augmenter la police (touche +)")
     "  "
     (metal-dashboard--lien "réinitialiser" (funcall rafraichir 'metal-font-reset) "Taille par défaut (touche 0)")
     sep
     (propertize (format "Icônes %d  " icones) 'face 'shadow)
     (metal-dashboard--lien "−" (funcall rafraichir 'metal-toolbar-emoji-decrease) "Diminuer les icônes")
     "  "
     (metal-dashboard--lien "+" (funcall rafraichir 'metal-toolbar-emoji-increase) "Augmenter les icônes")
     "  "
     (metal-dashboard--lien "réinitialiser" (funcall rafraichir 'metal-toolbar-emoji-reset) "Taille par défaut")
     sep
     (propertize (format "Thème %s  "
                         (if (fboundp 'metal-apparence-nom-theme)
                             (metal-apparence-nom-theme)
                           "Clair"))
                 'face 'shadow)
     (metal-dashboard--lien "changer"
                            (lambda ()
                              (if (fboundp 'metal-apparence-choisir)
                                  (call-interactively #'metal-apparence-choisir)
                                (message "metal-apparence non chargé")))
                            "Clair, sombre ou système (touche t : basculer)")
     "\n")))

(defun metal-dashboard--clavier (recents)
  "Construire le clavier local ; RECENTS est la liste numérotée."
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "p") #'metal-dashboard-new-qmd)
    (define-key map (kbd "d") #'metal-dashboard-new-qmd-document)
    (define-key map (kbd "y") #'metal-dashboard-new-python)
    (define-key map (kbd "r") #'metal-dashboard-new-prolog)
    (define-key map (kbd "o") #'metal-dashboard-new-org-document)
    (define-key map (kbd "g") #'metal-dashboard-new-drawio)
    (define-key map (kbd "G") #'metal-dashboard-open)
    (define-key map (kbd "+") (lambda () (interactive)
                                (when (fboundp 'metal-font-increase)
                                  (metal-font-increase) (metal-dashboard-open))))
    (define-key map (kbd "-") (lambda () (interactive)
                                (when (fboundp 'metal-font-decrease)
                                  (metal-font-decrease) (metal-dashboard-open))))
    (define-key map (kbd "0") (lambda () (interactive)
                                (when (fboundp 'metal-font-reset)
                                  (metal-font-reset) (metal-dashboard-open))))
    (define-key map (kbd "t") (lambda () (interactive)
                                (when (fboundp 'metal-apparence-basculer)
                                  (metal-apparence-basculer))))
    (let ((n 0))
      (dolist (f recents)
        (setq n (1+ n))
        (let ((chemin f))
          (define-key map (kbd (number-to-string n))
            (lambda () (interactive) (find-file chemin))))))
    map))

(defun metal-dashboard-open ()
  "Afficher le tableau de bord MetalEmacs."
  (interactive)
  ;; S'assurer que recentf est actif et à jour
  (recentf-mode 1)
  (ignore-errors (recentf-save-list))
  (ignore-errors (recentf-load-list))

  (let ((buf (get-buffer-create metal-dashboard-buffer-name)))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (fundamental-mode)
        ;; Famille monospace lue AVANT le remappage proportionnel.
        (setq metal-dashboard--mono (face-attribute 'default :family nil t))
        (setq-local cursor-type nil
                    line-spacing metal-dashboard-interligne
                    truncate-lines t
                    buffer-face-mode-face 'variable-pitch)
        (buffer-face-mode 1)
        ;; Pas de surlignage de la ligne courante dans le tableau de bord.
        (when (fboundp 'global-hl-line-unhighlight)
          (global-hl-line-unhighlight))
        (setq-local global-hl-line-mode nil)
        (let* ((fenetre (or (get-buffer-window buf) (selected-window)))
               (marge metal-dashboard-marge)
               (largeur (max 72 (- (window-width fenetre) (* 2 marge) 2)))
               recents)
          (setq-local line-prefix `(space :width ,marge))
          (setq-local wrap-prefix `(space :width ,marge))
          (insert "\n")
          (metal-dashboard--inserer-entete marge largeur)
          (metal-dashboard--inserer-nouveau marge largeur)
          (setq recents (metal-dashboard--inserer-recents marge largeur))
          (metal-dashboard--inserer-reglages)
          (use-local-map (metal-dashboard--clavier recents)))
        (goto-char (point-min))
        (setq buffer-read-only t)))
    (when (called-interactively-p 'any)
      (switch-to-buffer buf))
    buf))

;; Redessiner le tableau de bord quand le thème change.
(add-hook 'metal-apparence-apres-changement-hook
          (lambda ()
            (when (get-buffer metal-dashboard-buffer-name)
              (metal-dashboard-open))))

;;; ── Listes de fichiers (notes rapides, signets) ────────────────────
;;
;; Rendu commun aux tampons *Notes rapides* et *Signets*, dans le style
;; du tableau de bord : police proportionnelle, pastilles, pilules,
;; colonnes alignées.  Toutes les entrées sont affichées ; les neuf
;; premières reçoivent en plus un numéro (touches 1 à 9).

(defun metal-dashboard--cible-p (pos)
  "Non nil si POS porte un élément cliquable."
  (eq (get-text-property pos 'pointer) 'hand))

(defun metal-dashboard-element-suivant ()
  "Aller à l'élément cliquable suivant (reprend au début)."
  (interactive)
  (let ((pos (point)) (fin (point-max)))
    (while (and (< pos fin) (metal-dashboard--cible-p pos)) (setq pos (1+ pos)))
    (while (and (< pos fin) (not (metal-dashboard--cible-p pos))) (setq pos (1+ pos)))
    (when (>= pos fin)
      (setq pos (point-min))
      (while (and (< pos fin) (not (metal-dashboard--cible-p pos))) (setq pos (1+ pos))))
    (when (< pos fin) (goto-char pos))))

(defun metal-dashboard-element-precedent ()
  "Aller à l'élément cliquable précédent."
  (interactive)
  (let ((pos (point)) (debut (point-min)))
    (while (and (> pos debut) (metal-dashboard--cible-p pos)
                (metal-dashboard--cible-p (1- pos)))
      (setq pos (1- pos)))
    (setq pos (1- pos))
    (while (and (>= pos debut) (not (metal-dashboard--cible-p pos))) (setq pos (1- pos)))
    (when (>= pos debut)
      (while (and (> pos debut) (metal-dashboard--cible-p (1- pos))) (setq pos (1- pos)))
      (goto-char pos))))

(defun metal-dashboard--commande (action)
  "Retourner ACTION sous forme de commande interactive."
  (if (commandp action) action (lambda () (interactive) (funcall action))))

(defvar-local metal-dashboard--largeur-rendue nil
  "Largeur de fenêtre (en colonnes) au dernier rendu du tampon.")

(defun metal-dashboard--liste-rendre (buf spec)
  "Dessiner dans BUF une liste de fichiers dans le style du tableau de bord.
SPEC est une plist :
  :titre :dossier :resume  textes de l'en-tête ;
  :pilules                 boutons d'action déjà construites ;
  :section                 titre de la liste ;
  :tri :basculer-tri       critère courant (`date'/`nom') et sa commande ;
  :tri-libelle             libellé du critère autre que `nom' (« date ») ;
  :rafraichir              commande de la touche g ;
  :entrees                 plists (:nom :info :date :aide :action), avec
                           au besoin :pastille (à la place de ORG),
                           :clic-droit (action) et :note (fichier
                           ou dossier de la ligne) ;
  :clavier :touches        raccourcis propres (touche . action) et leur
                           libellé pour le pied de page."
  (with-current-buffer buf
    (let ((inhibit-read-only t)
          (point-precedent (point))
          (win (get-buffer-window buf)))
      (erase-buffer)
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
      (let* ((fenetre (or win (selected-window)))
             (marge metal-dashboard-marge)
             (largeur (max 44 (- (window-width fenetre) (* 2 marge) 2)))
             (droite (+ marge largeur))
             (x-nom (+ marge 6))
             (x-date (- droite 18))
             (x-info (- x-date 24))
             (x-num (- droite 2))
             (dossier (plist-get spec :dossier))
             (critere (plist-get spec :tri))
             (basculer (plist-get spec :basculer-tri))
             (libelle-tri (or (plist-get spec :tri-libelle) "date"))
             (entrees (plist-get spec :entrees))
             ;; Colonne d'info masquée quand la fenêtre est trop étroite
             ;; pour la loger sans écraser les noms.
             (avec-info (and (>= (- x-info x-nom) 24)
                             (cl-some (lambda (e) (plist-get e :info)) entrees)))
             (n 0)
             (map (make-sparse-keymap)))
        (setq-local metal-dashboard--largeur-rendue (window-width fenetre))
        (setq-local line-prefix `(space :width ,marge))
        (setq-local wrap-prefix `(space :width ,marge))
        ;; --- En-tête ---
        (insert "\n"
                (propertize (abbreviate-file-name (directory-file-name dossier))
                            'face 'shadow)
                (metal-dashboard--aller (- droite 15))
                (metal-dashboard--lien "Ouvrir le dossier"
                                       (lambda () (dired dossier))
                                       "Ouvrir le dossier dans Dired")
                "\n"
                (propertize (plist-get spec :titre)
                            'face '(:height 1.8 :weight semi-bold))
                "\n"
                (propertize (plist-get spec :resume) 'face 'shadow)
                "\n\n"
                (mapconcat #'identity (plist-get spec :pilules) "   ")
                "\n\n\n")
        ;; --- Titre de section et tri ---
        (insert (metal-dashboard--titre-section (plist-get spec :section))
                (metal-dashboard--aller (- droite 19))
                (propertize "Trier par  " 'face '(:inherit shadow :height 0.9))
                (if (eq critere 'nom)
                    (metal-dashboard--lien libelle-tri basculer
                                           (format "Trier par %s (touche t)" libelle-tri))
                  (propertize libelle-tri 'face '(:weight semi-bold :height 0.9)))
                (propertize "  ·  " 'face 'shadow)
                (if (eq critere 'nom)
                    (propertize "nom" 'face '(:weight semi-bold :height 0.9))
                  (metal-dashboard--lien "nom" basculer "Trier par nom (touche t)"))
                "\n")
        ;; --- Entrées : toutes, numérotées de 1 à 9 ---
        (dolist (e entrees)
          (setq n (1+ n))
          (let ((nom (truncate-string-to-width
                      (plist-get e :nom)
                      (max 12 (- (if avec-info x-info x-date) x-nom 2))
                      nil nil "…"))
                (action (plist-get e :action))
                (debut (point)))
            (insert (metal-dashboard--cliquable
                     (concat (or (plist-get e :pastille)
                                 (metal-dashboard--pastille 'org))
                             (metal-dashboard--aller x-nom)
                             (propertize nom 'face '(:weight semi-bold)))
                     action
                     (plist-get e :aide)))
            (when-let* ((droit (plist-get e :clic-droit))
                        (carte (get-text-property debut 'keymap)))
              ;; La carte du texte passe avant celle de `context-menu-mode'.
              (define-key carte [down-mouse-3] #'ignore)
              (define-key carte [mouse-3] (metal-dashboard--commande droit)))
            (when (plist-get e :note)
              (put-text-property debut (point) 'metal-dashboard-note
                                 (plist-get e :note)))
            (when (and avec-info (plist-get e :info))
              (insert (metal-dashboard--aller x-info)
                      (propertize (plist-get e :info)
                                  'face '(:inherit shadow :height 0.92))))
            (insert (metal-dashboard--aller x-date)
                    (propertize (plist-get e :date)
                                'face '(:inherit shadow :height 0.92)))
            (when (<= n 9)
              (insert (metal-dashboard--aller x-num)
                      (propertize (number-to-string n)
                                  'face `(:inherit shadow :family ,metal-dashboard--mono)))
              (define-key map (kbd (number-to-string n))
                (metal-dashboard--commande action)))
            (insert "\n")))
        ;; --- Pied : raccourcis ---
        (let ((touches (append (plist-get spec :touches)
                               (list (cons (cond ((>= n 9) "1–9") ((<= n 1) "1") (t (format "1–%d" n)))
                                           "ouvrir")
                                     '("t" . "trier")
                                     '("g" . "rafraîchir")
                                     '("TAB" . "suivant")))))
          ;; Une seule ligne, libellés courts : les pilules au-dessus
          ;; donnent déjà le sens complet de chaque action.
          (insert "\n\n"
                  (mapconcat (lambda (k)
                               (concat (metal-dashboard--touche (car k)) " "
                                       (propertize (cdr k) 'face 'shadow)))
                             touches "    ")
                  "\n"))
        ;; --- Clavier local ---
        (dolist (k (plist-get spec :clavier))
          (define-key map (kbd (car k)) (metal-dashboard--commande (cdr k))))
        (define-key map (kbd "t") (metal-dashboard--commande basculer))
        (define-key map (kbd "g") (metal-dashboard--commande (plist-get spec :rafraichir)))
        (define-key map (kbd "TAB") #'metal-dashboard-element-suivant)
        (define-key map (kbd "<backtab>") #'metal-dashboard-element-precedent)
        (use-local-map map))
      (goto-char (min point-precedent (point-max)))
      (setq buffer-read-only t)
      (setq-local tab-line-exclude nil)
      (tab-line-mode 1)))
  buf)

;; Le thème choisi au tableau de bord vaut aussi pour ces deux tampons.
(add-hook 'metal-apparence-apres-changement-hook
          (lambda ()
            (when (get-buffer "*Notes rapides*")
              (ignore-errors (metal-dashboard--notes-rendre)))
            (when (get-buffer "*Signets*")
              (ignore-errors (metal-dashboard--signets-rendre)))
            (when (get-buffer "*Actualités*")
              (ignore-errors (metal-dashboard--actualites-rendre)))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Démarrage automatique
;;; ═══════════════════════════════════════════════════════════════════


(setq initial-buffer-choice
      (lambda ()
        (or (get-buffer "*Tableau-de-bord*")
            (metal-dashboard-open))))

(add-hook 'window-setup-hook
          (lambda ()
            ;; Ouvrir treemacs
            (ignore-errors
              (when (fboundp 'treemacs)
                (unless (treemacs-current-visibility)
                  (treemacs))))
            ;; Ouvrir le dashboard
            (metal-dashboard-open)))

;; ── Pas d'onglet *scratch* au démarrage ─────────────────────────────

(defun metal-dashboard--retirer-scratch ()
  "Retirer l'onglet *scratch* : seul le tableau de bord reste au démarrage.
Les onglets d'une fenêtre sont les tampons qu'elle a déjà montrés ; il
suffit d'ôter *scratch* de son historique.  Le tampon existe toujours."
  (when-let* ((scratch (get-buffer "*scratch*")))
    (dolist (win (window-list nil 'no-minibuf))
      (set-window-prev-buffers
       win (assq-delete-all scratch (copy-sequence (window-prev-buffers win))))
      (set-window-next-buffers
       win (remq scratch (window-next-buffers win))))
    (force-mode-line-update t)))

;; Après le tableau de bord, qu'init.el rouvre dans un minuteur de 0,1 s.
(add-hook 'window-setup-hook
          (lambda ()
            (run-with-idle-timer 0.3 nil #'metal-dashboard--retirer-scratch)))

;; ── Dernier onglet fermé : revenir au tableau de bord ────────────────

(declare-function tab-line-tabs-window-buffers "tab-line")

(defun metal-dashboard--reprendre-fenetre (win)
  "Afficher le tableau de bord dans WIN, comme seul onglet."
  (when (window-live-p win)
    (select-window win)
    (switch-to-buffer (metal-dashboard-open))
    (set-window-prev-buffers win nil)
    (set-window-next-buffers win nil)
    (force-mode-line-update t)))

(defun metal-dashboard--onglet-unique (win)
  "Retourner le tampon de WIN s'il est son seul onglet, sinon nil.
Toujours nil dans une fenêtre latérale (consoles, explorateur)."
  (and (window-live-p win)
       (not (window-minibuffer-p win))
       (not (window-parameter win 'window-side))
       (null (cdr (with-selected-window win (tab-line-tabs-window-buffers))))
       (window-buffer win)))

(defun metal-dashboard--si-ferme (win dernier)
  "Reprendre WIN si DERNIER, son unique onglet, n'y est plus affiché.
Rien ne change si la fermeture a été annulée ou si la fenêtre a disparu."
  (when (and dernier (window-live-p win)
             (not (eq (window-buffer win) dernier)))
    (metal-dashboard--reprendre-fenetre win)))

(defun metal-dashboard--apres-dernier-onglet (fermer &optional e)
  "Appeler FERMER avec E, puis afficher le tableau de bord s'il ne reste rien.
Sans cela, Emacs montrerait *scratch* ou un tampon quelconque."
  (let* ((win (if (consp e) (posn-window (event-start e)) (selected-window)))
         (dernier (metal-dashboard--onglet-unique win)))
    (prog1 (funcall fermer e)
      (metal-dashboard--si-ferme win dernier))))

;; Clic sur le × : s'ajoute à la version de `tab-line-close-tab' d'init.el.
(with-eval-after-load 'tab-line
  (advice-add 'tab-line-close-tab :around
              #'metal-dashboard--apres-dernier-onglet))

;; Fermeture au clavier (C-x k).
(defvar metal-dashboard--avant-kill nil
  "Cons (FENÊTRE . SEUL-ONGLET) relevé avant une commande de fermeture.")

(defun metal-dashboard--relever-avant-kill ()
  "Relever l'onglet unique de la fenêtre avant C-x k."
  (when (memq this-command '(kill-buffer kill-current-buffer))
    (setq metal-dashboard--avant-kill
          (cons (selected-window)
                (metal-dashboard--onglet-unique (selected-window))))))

(defun metal-dashboard--apres-kill ()
  "Afficher le tableau de bord si C-x k a fermé le dernier onglet."
  (when (and metal-dashboard--avant-kill (zerop (minibuffer-depth)))
    (let ((releve metal-dashboard--avant-kill))
      (setq metal-dashboard--avant-kill nil)
      (metal-dashboard--si-ferme (car releve) (cdr releve)))))

(with-eval-after-load 'tab-line
  (add-hook 'pre-command-hook #'metal-dashboard--relever-avant-kill)
  (add-hook 'post-command-hook #'metal-dashboard--apres-kill))

(setq inhibit-startup-buffer-menu t
      inhibit-startup-message t)

;; Redessiner le tableau de bord et ses listes quand leur fenêtre change
;; de largeur.  Les listes ne sont redessinées que si la largeur a
;; réellement changé (un simple changement de hauteur n'y touche pas).
(defconst metal-dashboard--tampons-adaptatifs
  '(("*Notes rapides*" . metal-dashboard--notes-rendre)
    ("*Signets*"       . metal-dashboard--signets-rendre)
    ("*Actualités*"    . metal-dashboard--actualites-rendre))
  "Tampons de liste à redessiner au redimensionnement, avec leur fonction.")

(defvar metal-dashboard--minuterie-taille nil
  "Minuterie du redessin différé après un redimensionnement.")

(defun metal-dashboard--redessiner-apres-taille ()
  "Redessiner les tampons visibles dont la largeur de fenêtre a changé."
  (setq metal-dashboard--minuterie-taille nil)
  (when-let* ((buf (get-buffer "*Tableau-de-bord*")))
    (when (get-buffer-window buf t)
      (metal-dashboard-open)))
  (dolist (e metal-dashboard--tampons-adaptatifs)
    (let* ((buf (get-buffer (car e)))
           (win (and buf (get-buffer-window buf t))))
      (when (and win (fboundp (cdr e))
                 (not (eql (window-width win)
                           (buffer-local-value 'metal-dashboard--largeur-rendue buf))))
        (let ((pt (window-point win))
              (debut (window-start win)))
          (ignore-errors (funcall (cdr e)))
          (when (window-live-p win)
            (set-window-start win (min debut (with-current-buffer buf (point-max))) t)
            (set-window-point win (min pt (with-current-buffer buf (point-max))))))))))

(add-hook 'window-size-change-functions
          (lambda (_frame)
            ;; Différer et regrouper : un glissement de bordure émet une
            ;; rafale d'événements.
            (when metal-dashboard--minuterie-taille
              (cancel-timer metal-dashboard--minuterie-taille))
            (setq metal-dashboard--minuterie-taille
                  (run-with-idle-timer 0.3 nil
                                       #'metal-dashboard--redessiner-apres-taille))))

(add-hook 'window-setup-hook
          (lambda ()
            (when (get-buffer "*Messages*")
              (delete-windows-on "*Messages*"))))

;;; ═══════════════════════════════════════════════════════════════════
;;; Ouverture automatique des .drawio dans draw.io (Desktop ou web)
;;; ═══════════════════════════════════════════════════════════════════

(defun metal-dashboard--drawio-find-file-handler ()
  "Si le fichier ouvert est un .drawio, l'ouvrir dans draw.io
et tuer le buffer Emacs correspondant."
  (when (and buffer-file-name
             (string-match-p "\\.drawio$" buffer-file-name))
    (let ((filepath buffer-file-name))
      (message "📊 Ouverture dans draw.io...")
      (metal-dashboard--open-in-drawio filepath)
      ;; Tuer le buffer XML (inutile dans Emacs)
      (run-with-timer 0.5 nil
                      (lambda (buf)
                        (when (buffer-live-p buf)
                          (kill-buffer buf)))
                      (current-buffer)))))

(add-hook 'find-file-hook #'metal-dashboard--drawio-find-file-handler)

(provide 'metal-dashboard)

;;; metal-dashboard.el ends here
