;; -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.1

;; Configuration de calfw (Calendar Framework) pour Emacs
;; Compatible avec use-package + straight.el
;; Tous les calendriers dans ~/Documents/MetalEmacs/calendriers/
;; ========================================================

;; --- DOSSIER CENTRALISÉ POUR TOUS LES CALENDRIERS ---
;; (defvar metal-calendrier-directory (expand-file-name "calendriers" user-emacs-directory)
;;   "Dossier contenant tous les fichiers de calendrier")

;; ;; Créer le dossier s'il n'existe pas
;; (unless (file-directory-p metal-calendrier-directory)
;;   (make-directory metal-calendrier-directory t))

(require 'cl-lib)
(require 'subr-x)

(declare-function treemacs-current-button "treemacs-core-utils")
(declare-function treemacs-button-get "treemacs-core-utils")
(declare-function treemacs-refresh "treemacs")
(declare-function dired-get-filename "dired")
(declare-function metal-pdf-ics-convertir "metal-pdf-ics")
(defvar treemacs-mode-map)

;; --- DOSSIER CENTRALISÉ POUR TOUS LES CALENDRIERS ---
(defvar metal-calendrier-directory
  (expand-file-name "Documents/MetalEmacs/calendriers" (getenv "HOME"))
  "Dossier contenant tous les fichiers de calendrier.")

(unless (file-directory-p metal-calendrier-directory)
  (make-directory metal-calendrier-directory t))

;; Fichiers de calendrier - UN SEUL FICHIER pour tout
(defvar metal-calendrier-fichier-org (expand-file-name "calendrier.org" metal-calendrier-directory)
  "Fichier Org unique pour tous les événements")

;; --- DÉSACTIVATION DU CHIFFREMENT GPG (avant tout chargement) ---
(setq plstore-encrypt-to nil)
(setq plstore-select-keys nil)

;; Hack pour contourner complètement GPG si nécessaire
(advice-add 'epg-encrypt-string :override
            (lambda (context plain recipients &optional sign always-trust)
              plain))
(advice-add 'epg-decrypt-string :override
            (lambda (context cipher)
              cipher))

;; Fermer automatiquement le buffer *Keys* s'il apparaît
(add-hook 'epa-key-list-mode-hook
          (lambda ()
            (run-with-timer 0.1 nil
                            (lambda ()
                              (when (get-buffer "*Keys*")
                                (kill-buffer "*Keys*"))))))

;; --- INSTALLATION ET CHARGEMENT DE CALFW ---
(use-package calfw
  :straight (calfw :type git :host github :repo "kiwanami/emacs-calfw"
                   :files ("*.el"))
  :demand t
  :commands (calfw-open-calendar-buffer)
  :init
  (require 'calfw nil t)
  :config
  (require 'calfw-org nil t)
  (require 'calfw-cal nil t)
  (require 'calfw-ical nil t)
  
  ;; Configuration de la langue française
  (setq calendar-week-start-day 1) ; Lundi comme premier jour
  
  ;; Noms des jours et mois en français
  (setq calendar-day-name-array
        ["Dimanche" "Lundi" "Mardi" "Mercredi" "Jeudi" "Vendredi" "Samedi"])
  (setq calendar-day-abbrev-array
        ["Dim" "Lun" "Mar" "Mer" "Jeu" "Ven" "Sam"])
  (setq calendar-month-name-array
        ["Janvier" "Février" "Mars" "Avril" "Mai" "Juin"
         "Juillet" "Août" "Septembre" "Octobre" "Novembre" "Décembre"])
  (setq calendar-month-abbrev-array
        ["Jan" "Fév" "Mar" "Avr" "Mai" "Jun"
         "Jul" "Aoû" "Sep" "Oct" "Nov" "Déc"])
  
  ;; Style du calendrier
  (setq calfw-fchar-junction ?╬
        calfw-fchar-vertical-line ?║
        calfw-fchar-horizontal-line ?═
        calfw-fchar-left-junction ?╠
        calfw-fchar-right-junction ?╣
        calfw-fchar-top-junction ?╦
        calfw-fchar-top-left-corner ?╔
        calfw-fchar-top-right-corner ?╗)
  
  ;; Personnalisation des couleurs
  (custom-set-faces
   '(calfw-face-title ((t (:weight bold :height 2.0 :inherit default))))
   '(calfw-face-header ((t (:weight bold :inherit default))))
   '(calfw-face-sunday ((t :foreground "#cc9393" :weight bold)))
   '(calfw-face-saturday ((t :foreground "#8cd0d3" :weight bold)))
   '(calfw-face-holiday ((t :foreground "#8c5353" :weight bold)))
   '(calfw-face-grid ((t :foreground "#5f5f5f")))
   '(calfw-face-default-content ((t :foreground "black" :background "#d0e8ff")))
   '(calfw-face-periods ((t :foreground "black" :background "#d0e8ff")))
   '(calfw-face-day-title ((t :inherit default)))
   '(calfw-face-default-day ((t :weight bold :inherit default)))
   '(calfw-face-annotation ((t :foreground "black" :background "#d0e8ff")))
   '(calfw-face-disable ((t :foreground "#708090")))
   '(calfw-face-today-title ((t :background "#7f9f7f" :weight bold)))
   '(calfw-face-today ((t :background "#2f4f4f" :weight bold)))
   '(calfw-face-select ((t :background "#2f3f2f")))
   '(calfw-face-toolbar ((t :inherit default)))
   '(calfw-face-toolbar-button-off ((t :weight bold :inherit default)))
   '(calfw-face-toolbar-button-on ((t :weight bold :inherit default)))))

;; Configuration des holidays canadiens et québécois
(setq calendar-holidays
      '(;; Jours fériés canadiens fédéraux
        (holiday-fixed 1 1 "Jour de l'an")
        (holiday-easter-etc -2 "Vendredi saint")
        (holiday-fixed 7 1 "Fête du Canada")
        (holiday-float 9 1 1 "Fête du Travail")
        (holiday-float 10 1 2 "Action de grâce")
        (holiday-fixed 11 11 "Jour du Souvenir")
        (holiday-fixed 12 25 "Noël")
        (holiday-fixed 12 26 "Lendemain de Noël")
        ;; Jours fériés spécifiques au Québec
        (holiday-easter-etc 1 "Lundi de Pâques")
        (holiday-float 5 1 -1 "Journée nationale des patriotes" 25)
        (holiday-fixed 6 24 "Fête nationale du Québec")
        (holiday-fixed 9 30 "Journée de la vérité et de la réconciliation")))

;; Créer le fichier calendrier.org s'il n'existe pas
(unless (file-exists-p metal-calendrier-fichier-org)
  (with-temp-file metal-calendrier-fichier-org
    (insert "#+TITLE: Mon Calendrier\n")
    (insert "#+STARTUP: overview\n\n")
    (insert "* Événements personnels\n\n")
    (insert "* Événements importés\n\n")))

;; Ajouter le dossier calendriers à org-agenda-files
(with-eval-after-load 'org
  (setq org-agenda-files (list metal-calendrier-directory)))

;; Variable pour stocker la dernière URL utilisée
(defcustom metal-calendrier-derniere-url-ics ""
  "Dernière source ICS importée (URL ou fichier local)."
  :type 'string
  :group 'calendar)

;; ------------------------------------------------------------------
;; Importation ICS : fichier local (Treemacs, Dired, tampon) ou URL
;; ------------------------------------------------------------------

(defun metal-calendrier--url-p (source)
  (string-match-p "\\`https?://\\|\\`webcal://" source))

(defun metal-calendrier--ics-desechapper (s)
  "Retire les échappements RFC 5545 de S (\\n, \\, \; \\\\)."
  (and s (replace-regexp-in-string
          "\\\\\\([nN,;\\\\]\\)"
          (lambda (m) (let ((c (aref m 1)))
                        (if (memq c '(?n ?N)) "\n" (string c))))
          s t t)))

(defun metal-calendrier--ics-date (brut)
  "Retourne (DATE . HEURE) d'une valeur DTSTART/DTEND brute, ou nil.
DATE au format AAAA-MM-JJ ; HEURE « HH:MM » ou nil (journée entière)."
  (when (and brut (string-match "\\([0-9]\\{4\\}\\)\\([0-9]\\{2\\}\\)\\([0-9]\\{2\\}\\)\\(?:T\\([0-9]\\{2\\}\\)\\([0-9]\\{2\\}\\)\\)?" brut))
    (cons (format "%s-%s-%s" (match-string 1 brut) (match-string 2 brut)
                  (match-string 3 brut))
          (and (match-string 4 brut)
               (format "%s:%s" (match-string 4 brut) (match-string 5 brut))))))

(defun metal-calendrier--jour-precedent (date)
  "DATE (AAAA-MM-JJ) moins un jour."
  (format-time-string "%Y-%m-%d"
                      (time-subtract (date-to-time (concat date " 12:00:00"))
                                     (* 24 3600))))

(defun metal-calendrier--lire-ics (fichier)
  "Liste des événements (TITRE DTSTART DTEND DESCRIPTION) de FICHIER.
Signale une erreur si FICHIER n'est pas un calendrier (page de connexion,
page d'erreur…) : l'importation précédente est alors conservée."
  (let (evenements)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents fichier))
      (goto-char (point-min))
      (unless (re-search-forward "^BEGIN:VCALENDAR" nil t)
        (error "Ce n'est pas un calendrier ICS"))
      ;; Déplier les lignes de continuation (RFC 5545)
      (goto-char (point-min))
      (while (re-search-forward "\r?\n[ \t]" nil t) (replace-match ""))
      (goto-char (point-min))
      (while (re-search-forward "^BEGIN:VEVENT" nil t)
        (let ((debut (point))
              (fin (save-excursion (re-search-forward "^END:VEVENT" nil t))))
          (when fin
            (cl-flet ((champ (nom)
                        (save-excursion
                          (goto-char debut)
                          (when (re-search-forward
                                 (concat "^" nom "\\(?:;[^:\r\n]*\\)?:\\([^\r\n]*\\)")
                                 fin t)
                            (match-string 1)))))
              (let ((titre (champ "SUMMARY")) (dtstart (champ "DTSTART")))
                (when (and titre dtstart)
                  (push (list (metal-calendrier--ics-desechapper titre)
                              dtstart (champ "DTEND")
                              (metal-calendrier--ics-desechapper
                               (champ "DESCRIPTION")))
                        evenements))))
            (goto-char fin)))))
    (nreverse evenements)))

(defun metal-calendrier--horodatage (dtstart dtend)
  "Horodatage Org pour l'intervalle DTSTART–DTEND (valeurs ICS brutes).
Retourne (TYPE . CHAÎNE), TYPE valant `planifie' ou `plage'."
  (let* ((d (metal-calendrier--ics-date dtstart))
         (f (metal-calendrier--ics-date dtend)))
    (cond
     ((null d) nil)
     ;; Journée(s) entière(s) : DTEND est exclusif.
     ((null (cdr d))
      (let ((dernier (and f (metal-calendrier--jour-precedent (car f)))))
        (if (and dernier (string< (car d) dernier))
            (cons 'plage (format "<%s>--<%s>" (car d) dernier))
          (cons 'planifie (format "<%s>" (car d))))))
     ;; Avec heures
     ((and f (cdr f) (string= (car d) (car f)))
      (cons 'planifie (format "<%s %s-%s>" (car d) (cdr d) (cdr f))))
     ((and f (cdr f))
      (cons 'plage (format "<%s %s>--<%s %s>" (car d) (cdr d) (car f) (cdr f))))
     (t (cons 'planifie (format "<%s %s>" (car d) (cdr d)))))))

(defun metal-calendrier--retirer-importations (libelle)
  "Retire du tampon courant les sections « * Importation » de source LIBELLE.
Retourne le nombre de sections retirées."
  (let ((n 0))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^\\* Importation [0-9]\\{4\\}" nil t)
        (let ((debut (line-beginning-position)))
          (forward-line 1)
          (if (looking-at (concat "[ \t]*Source : " (regexp-quote libelle)
                                  "[ \t]*$"))
              (progn
                (goto-char debut)
                (org-cut-subtree)
                (setq n (1+ n)))
            (goto-char (line-end-position))))))
    n))

(defun metal-calendrier--importer-source (source)
  "Importe dans calendrier.org le calendrier ICS SOURCE (URL ou fichier).
Une importation antérieure de la même source est remplacée, pas doublée.
Retourne le nombre d'événements importés."
  (let* ((url-p (metal-calendrier--url-p source))
         (fichier (if url-p
                      (let ((tmp (make-temp-file "metal-ics" nil ".ics")))
                        (message "Téléchargement du calendrier…")
                        (url-copy-file (replace-regexp-in-string
                                        "\\`webcal://" "https://" source)
                                       tmp t)
                        tmp)
                    (expand-file-name source)))
         (evenements (metal-calendrier--lire-ics fichier))
         (libelle (if url-p source (abbreviate-file-name fichier)))
         (n 0))
    (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
      (let ((retirees (metal-calendrier--retirer-importations libelle)))
        (when (> retirees 0)
          (message "Importation précédente de %s remplacée"
                   (file-name-nondirectory libelle))))
      (goto-char (point-max))
      (insert "\n* Importation " (format-time-string "%Y-%m-%d %H:%M") "\n"
              "  Source : " libelle
              "\n\n")
      (dolist (ev evenements)
        (pcase-let* ((`(,titre ,dtstart ,dtend ,desc) ev)
                     (h (metal-calendrier--horodatage dtstart dtend)))
          (when h
            (setq n (1+ n))
            (insert "** " (replace-regexp-in-string "\n" " " titre) "\n")
            (insert (if (eq (car h) 'planifie)
                        (format "   SCHEDULED: %s\n" (cdr h))
                      (format "   %s\n" (cdr h))))
            (when (and desc (not (string-blank-p desc)))
              (dolist (l (split-string desc "\n"))
                (insert "   " l "\n")))
            (insert "\n"))))
      (save-buffer))
    (when url-p (delete-file fichier))
    (customize-save-variable 'metal-calendrier-derniere-url-ics
                             (if url-p source fichier))
    n))

(defun metal-calendrier--ics-au-point ()
  "Fichier .ics sélectionné (Treemacs, Dired) ou visité, sinon nil."
  (let ((f (cond ((and (derived-mode-p 'treemacs-mode)
                       (fboundp 'treemacs-current-button))
                  (let ((b (treemacs-current-button)))
                    (and b (treemacs-button-get b :path))))
                 ((derived-mode-p 'dired-mode) (dired-get-filename nil t))
                 (t (buffer-file-name)))))
    (and f (stringp f) (string-match-p "\\.ics\\'" f) f)))

(defun metal-calendrier-importer-ics (&optional source)
  "Importe un calendrier ICS dans calendrier.org.
Sans SOURCE : le fichier .ics sélectionné dans Treemacs ou Dired (ou
visité dans le tampon courant) ; sinon, demande un fichier ou une URL."
  (interactive)
  (require 'icalendar)
  (let ((source
         (or source
             (metal-calendrier--ics-au-point)
             (pcase (car (read-multiple-choice
                          "Importer depuis "
                          '((?f "fichier" "Fichier .ics sur cet ordinateur")
                            (?u "URL" "Adresse web du calendrier"))))
               (?f (read-file-name "Fichier ICS : " nil nil t nil
                                   (lambda (f) (or (file-directory-p f)
                                                   (string-match-p "\\.ics\\'" f)))))
               (?u (read-string "URL du calendrier ICS : "))))))
    (condition-case err
        (let ((n (metal-calendrier--importer-source source)))
          (message "✓ %d événements importés dans %s" n
                   (file-name-nondirectory metal-calendrier-fichier-org))
          (when (y-or-n-p "Ouvrir le calendrier maintenant ? ")
            (metal-calendrier-ouvrir)))
      (error (message "✗ Erreur lors de l'importation : %s"
                      (error-message-string err))))))

;; Fonction pour synchroniser (ré-importer) les calendriers ICS
(defun metal-calendrier--sources-importees ()
  "Sources des sections « * Importation » de calendrier.org, sans doublon."
  (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-min))
        (let (sources)
          (while (re-search-forward "^\\* Importation [0-9]\\{4\\}" nil t)
            (forward-line 1)
            (when (looking-at "[ \t]*Source : \\(.+?\\)[ \t]*$")
              (push (match-string-no-properties 1) sources)))
          (delete-dups (nreverse sources)))))))

(defun metal-calendrier-synchroniser ()
  "Ré-importer tous les calendriers ICS déjà importés (fichiers et URL).
Chaque source est relue séparément et ne remplace que ses propres
événements.  Si une source est inaccessible, ses anciens événements
sont conservés et le message final la signale."
  (interactive)
  (let ((sources (or (metal-calendrier--sources-importees)
                     (unless (string-empty-p metal-calendrier-derniere-url-ics)
                       (list metal-calendrier-derniere-url-ics))))
        (total 0)
        (echecs nil))
    (cond
     ((null sources)
      (message "Aucun calendrier importé.  Utilisez d'abord M-x metal-calendrier-importer-ics"))
     ((y-or-n-p (if (cdr sources)
                    (format "Mettre à jour les %d calendriers importés ? "
                            (length sources))
                  "Mettre à jour le calendrier importé ? "))
      (dolist (source sources)
        (condition-case err
            (cl-incf total (metal-calendrier--importer-source source))
          (error
           (push (format "%s (%s)" source (error-message-string err)) echecs))))
      (metal-calendrier-ouvrir)
      (if echecs
          (message "%d événements importés.  Non mis à jour, anciens événements conservés : %s"
                   total (string-join (nreverse echecs) " ; "))
        (message "✓ %d événements importés" total))))))

;; Compatibilité avec l'ancien nom
(defun metal-calendrier-importer-ics-avec-url (url)
  "Importe le calendrier ICS URL (fichier ou adresse web) et ouvre le calendrier."
  (metal-calendrier--importer-source url)
  (metal-calendrier-ouvrir))

;; ------------------------------------------------------------------
;; Treemacs : « I » importe le .ics sélectionné (ou convertit un PDF)
;; ------------------------------------------------------------------

(defun metal-calendrier-treemacs-importer ()
  "Importe dans le calendrier le fichier sélectionné dans Treemacs.
Un .ics est importé directement ; un PDF de calendrier est d'abord
converti en .ics (à côté du PDF) par metal-pdf-ics."
  (interactive)
  (let* ((b (treemacs-current-button))
         (chemin (and b (treemacs-button-get b :path)))
         (ext (downcase (or (and (stringp chemin) (file-name-extension chemin)) ""))))
    (pcase ext
      ("ics" (metal-calendrier-importer-ics chemin))
      ("pdf"
       (unless (fboundp 'metal-pdf-ics-convertir)
         (load (expand-file-name "metal-pdf-ics.el" user-emacs-directory) nil t))
       (let ((ics (metal-pdf-ics-convertir chemin)))
         (when ics
           (treemacs-refresh)
           (when (y-or-n-p (format "Importer %s dans le calendrier ? "
                                   (file-name-nondirectory ics)))
             (metal-calendrier-importer-ics ics)))))
      (_ (user-error "Placez le curseur sur un fichier .ics ou .pdf dans Treemacs")))))

(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "I") #'metal-calendrier-treemacs-importer))

;; Configuration pour Org-mode
(with-eval-after-load 'org
  (setq calfw-org-agenda-schedule-args
        '(:deadline :scheduled :timestamp)))

;; Fonction pour ajouter un événement dans le calendrier
;; ------------------------------------------------------------------
;; Clic : nom de jour → vue Semaine ; case → vue Jour ; en vue Jour, ouvrir Org
;; ------------------------------------------------------------------
;; calfw-org pose sur chaque événement un keymap dont mouse-1 et RET
;; ouvrent calendrier.org.  On les redirige : en vue Mois ou Semaine, le
;; clic (sur un événement comme dans le vide d'une case) affiche cette
;; journée en vue Jour, dans le même tampon ; en vue Jour, un clic sur
;; un événement ouvre son entrée Org comme avant.

(declare-function calfw-org-onclick "calfw-org")
(declare-function calfw-cp-get-component "calfw")
(declare-function calfw-cp-set-view "calfw")
(declare-function calfw-cp-goto-date "calfw")
(declare-function calfw-component-view "calfw")
(declare-function calfw--cursor-to-date "calfw")
(declare-function calfw-cursor-to-nearest-date "calfw")

(defun metal-calendrier--sur-entete-p ()
  "Non nil si le point est sur la ligne des noms de jours (« Mardi »…)."
  (and (not (get-text-property (point) 'cfw:date))
       (let ((ligne (buffer-substring-no-properties
                     (line-beginning-position) (line-end-position))))
         (and (not (text-property-not-all (line-beginning-position)
                                          (line-end-position) 'cfw:date nil))
              (cl-some (lambda (nom) (string-match-p (regexp-quote nom) ligne))
                       calendar-day-name-array)))))

(defun metal-calendrier-activer (&optional date-courante)
  "Agir selon l'endroit du point dans le calendrier.
Nom de jour (en-tête) : vue Semaine de DATE-COURANTE (la date choisie
avant le clic).  Hors vue Jour : vue Jour de la date au point.  En vue
Jour, sur un événement : ouvrir l'entrée Org."
  (interactive)
  (let ((cp (calfw-cp-get-component)))
    (cond
     ((null cp) (calfw-org-onclick))
     ((metal-calendrier--sur-entete-p)
      (let ((date (or date-courante (calfw-cursor-to-nearest-date))))
        (calfw-cp-set-view cp 'week)
        (when date
          (calfw-cp-goto-date cp date t))))
     ((eq (calfw-component-view cp) 'day)
      ;; Seulement sur un événement : le vide de la journée ne fait rien.
      (when (or (get-text-property (point) 'cfw:org-h-beg)
                (get-text-property (point) 'org-marker))
        (calfw-org-onclick)))
     (t
      (let ((date (or (calfw--cursor-to-date)
                      (calfw-cursor-to-nearest-date))))
        (calfw-cp-set-view cp 'day)
        (when date
          (calfw-cp-goto-date cp date t)))))))

(defun metal-calendrier-clic (event)
  "Clic de souris : place le point sous EVENT, puis `metal-calendrier-activer'.
La date choisie avant le clic sert à la vue Semaine si on clique sur un
nom de jour, qui ne porte pas de date."
  (interactive "e")
  (let ((avant (and (derived-mode-p 'calfw-calendar-mode)
                    (ignore-errors (calfw-cursor-to-nearest-date)))))
    (mouse-set-point event)
    (metal-calendrier-activer avant)))

(with-eval-after-load 'calfw-org
  (define-key calfw-org-text-keymap [mouse-1] #'metal-calendrier-clic)
  (define-key calfw-org-text-keymap (kbd "RET") #'metal-calendrier-activer))

(with-eval-after-load 'calfw
  (define-key calfw-calendar-mode-map [mouse-1] #'metal-calendrier-clic)
  ;; Barre de vues en français : Jour, Semaine, Mois.
  (setq calfw-toolbar-buttons
        '((("Aujourd'hui" . calfw-navi-goto-today-command))
          .
          (("Jour" . (:view day))
           ("Semaine" . (:view week))
           ("Mois" . (:view month))))))

(defun metal-calendrier-ajouter-evenement ()
  "Ajoute un événement Org à la date sélectionnée"
  (interactive)
  (let* ((mdy (calfw-cursor-to-nearest-date))
         (month (calendar-extract-month mdy))
         (day (calendar-extract-day mdy))
         (year (calendar-extract-year mdy))
         (title (read-string "Titre de l'événement: "))
         (time-start (read-string "Heure début (HH:MM, vide pour journée entière): "))
         (time-end (if (and time-start (not (string-empty-p time-start)))
                       (read-string "Heure fin (HH:MM): ")
                     ""))
         (date-str (format "%04d-%02d-%02d" year month day))
         (day-name (let ((calendar-day-name-array
                          ["Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat"]))
                     (calendar-day-name (list month day year) t)))
         (timestamp ""))
    ;; Construire le timestamp
    (if (and time-start (not (string-empty-p time-start)))
        (if (and time-end (not (string-empty-p time-end)))
            (setq timestamp (format "<%s %s %s-%s>" date-str day-name time-start time-end))
          ;; Si pas d'heure de fin, ajouter 1h
          (let* ((h (string-to-number (substring time-start 0 2)))
                 (m (substring time-start 3 5))
                 (end-time (format "%02d:%s" (1+ h) m)))
            (setq timestamp (format "<%s %s %s-%s>" date-str day-name time-start end-time))))
      ;; Journée entière
      (setq timestamp (format "<%s %s>" date-str day-name)))
    
    (when (and mdy title (not (string-empty-p title)))
      (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
        (goto-char (point-max))
        (insert "\n* " title "\n")
        (insert timestamp "\n")
        (save-buffer))
      (message "Événement '%s' créé." title)
      (when (get-buffer "*Calendrier*")
        (switch-to-buffer "*Calendrier*")
        (calfw-refresh-calendar-buffer nil)))))

;; Fonction pour ajouter une tâche TODO
(defun metal-calendrier-ajouter-todo ()
  "Ajoute une tâche TODO à la date sélectionnée dans le calendrier"
  (interactive)
  (let* ((mdy (calfw-cursor-to-nearest-date))
         (month (calendar-extract-month mdy))
         (day (calendar-extract-day mdy))
         (year (calendar-extract-year mdy))
         (title (read-string "Tâche TODO: "))
         (date-str (format "%04d-%02d-%02d" year month day)))
    (when (and mdy title (not (string-empty-p title)))
      (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
        (goto-char (point-min))
        ;; Chercher la section "Événements personnels"
        (if (re-search-forward "^\\* Événements personnels" nil t)
            (progn
              (org-end-of-subtree)
              (insert "\n"))
          (goto-char (point-max)))
        (insert "** TODO " title "\n")
        (insert "   DEADLINE: <" date-str ">\n")
        (save-buffer))
      (message "TODO '%s' ajouté avec échéance le %s" title date-str)
      (calfw-refresh-calendar-buffer nil))))

;; Fonction pour rafraîchir le calendrier
(defun metal-calendrier-sync-et-rafraichir ()
  "Rafraîchit l'affichage du calendrier"
  (interactive)
  (when (get-buffer "*Calendrier*")
    (with-current-buffer "*Calendrier*"
      (calfw-refresh-calendar-buffer nil)))
  (message "✓ Calendrier rafraîchi"))

;; ------------------------------------------------------------------
;; Modifier, supprimer : retrouver l'événement visé
;; ------------------------------------------------------------------

;; Déclarations : org-agenda n'est chargé qu'au besoin.
(defvar org-agenda-prefix-format)
(defvar org-deadline-warning-days)
(declare-function org-agenda-files "org")
(declare-function org-agenda-get-day-entries "org-agenda")
(declare-function org-compile-prefix-format "org-agenda")
(declare-function org-get-heading "org")
(declare-function org-reveal "org")

(defun metal-calendrier--evenements-du-jour (date)
  "Événements Org du jour DATE (MOIS JOUR ANNÉE), par ordre d'heure.
Liste de (LIBELLÉ . MARQUEUR), où LIBELLÉ est « HEURE  TITRE »."
  (require 'org-agenda)
  (let ((org-deadline-warning-days 0)
        (org-agenda-prefix-format " ")
        (n 0)
        choix)
    (org-compile-prefix-format nil)
    (dolist (fichier (org-agenda-files))
      (dolist (item (org-agenda-get-day-entries
                     fichier date :deadline :scheduled :timestamp))
        (let ((marqueur (or (get-text-property 0 'org-hd-marker item)
                            (get-text-property 0 'org-marker item)))
              (heure (get-text-property 0 'time item)))
          (when (and (markerp marqueur) (marker-buffer marqueur))
            (with-current-buffer (marker-buffer marqueur)
              (save-excursion
                (save-restriction
                  (widen)
                  (goto-char marqueur)
                  (org-back-to-heading t)
                  (let ((position (point-marker)))
                    (unless (cl-find position choix :key #'cdr :test #'equal)
                      (let ((titre (concat
                                    (if (and (stringp heure)
                                             (not (string-blank-p heure)))
                                        (concat (string-pad
                                                 (replace-regexp-in-string
                                                  "\\`[ 0]?\\([0-9]\\):" "0\\1:"
                                                  (string-trim heure "" "[. ]+"))
                                                 13))
                                      "")
                                    ;; Sans propriétés : un titre replié
                                    ;; serait invisible dans la liste.
                                    (substring-no-properties
                                     (org-get-heading t t t t)))))
                        ;; Même heure et même titre : les garder distincts.
                        (when (assoc titre choix)
                          (setq n (1+ n)
                                titre (format "%s  (%d)" titre (1+ n))))
                        (push (cons titre position) choix)))))))))))
    (sort choix (lambda (a b) (string< (car a) (car b))))))

(defun metal-calendrier--evenement-vise ()
  "Marqueur de l'événement visé, ou nil s'il n'y en a aucun.
C'est l'événement sous le curseur.  Sinon, celui du jour sélectionné ;
quand ce jour en compte plusieurs, on demande lequel."
  (let ((marqueur (or (get-text-property (point) 'org-hd-marker)
                      (get-text-property (point) 'org-marker))))
    (if (and (markerp marqueur) (marker-buffer marqueur))
        marqueur
      (let* ((date (calfw-cursor-to-nearest-date))
             (choix (and date (metal-calendrier--evenements-du-jour date))))
        (cond
         ((null choix) nil)
         ((null (cdr choix)) (cdar choix))
         (t (cdr (assoc (completing-read "Quel événement ? "
                                         (mapcar #'car choix) nil t)
                        choix))))))))

;; Fonction pour modifier un événement
(defun metal-calendrier-modifier-evenement ()
  "Ouvrir l'événement visé pour le modifier.
Voir `metal-calendrier--evenement-vise'."
  (interactive)
  (let ((marqueur (metal-calendrier--evenement-vise)))
    (if (null marqueur)
        (message "Aucun événement trouvé à cette date")
      (switch-to-buffer (marker-buffer marqueur))
      (widen)
      (goto-char marqueur)
      (org-back-to-heading t)
      (org-reveal)
      (org-show-subtree)
      (message "Modifiez l'événement, puis enregistrez (C-x C-s)"))))

;; Fonction pour supprimer un événement
(defun metal-calendrier-supprimer-evenement ()
  "Supprimer l'événement visé, après confirmation.
Voir `metal-calendrier--evenement-vise'."
  (interactive)
  (let ((marqueur (metal-calendrier--evenement-vise)))
    (if (null marqueur)
        (message "Aucun événement trouvé à cette date")
      (when (with-current-buffer (marker-buffer marqueur)
              (save-excursion
                (save-restriction
                  (widen)
                  (goto-char marqueur)
                  (org-back-to-heading t)
                  (when (y-or-n-p (format "Supprimer « %s » ? "
                                          (org-get-heading t t t t)))
                    (org-cut-subtree)
                    (save-buffer)
                    t))))
        (when (get-buffer "*Calendrier*")
          (with-current-buffer "*Calendrier*"
            (calfw-refresh-calendar-buffer nil)))
        (message "Événement supprimé")))))

;; Fonction pour quitter et tuer le buffer calendrier
(defun metal-calendrier-quitter ()
  "Ferme le calendrier et tue le buffer"
  (interactive)
  (let ((buf (current-buffer)))
    (when buf
      (kill-buffer buf))))

;; Hook pour activer tab-line et raccourcis dans le calendrier
(add-hook 'calfw-calendar-mode-hook
          (lambda ()
            (tab-line-mode 1)
            (local-set-key (kbd "i") 'metal-calendrier-ajouter-evenement)
            (local-set-key (kbd "e") 'metal-calendrier-modifier-evenement)
            (local-set-key (kbd "d") 'metal-calendrier-supprimer-evenement)
            (local-set-key (kbd "t") 'metal-calendrier-ajouter-todo)
            (local-set-key (kbd "s") 'metal-calendrier-sync-et-rafraichir)
            (local-set-key (kbd "g") 'calfw-org-goto-date)
            (local-set-key (kbd "q") 'metal-calendrier-quitter)
            (local-set-key (kbd "RET") 'metal-calendrier-activer)
            (local-set-key (kbd "+") 'metal-calendrier-police-plus)
            (local-set-key (kbd "-") 'metal-calendrier-police-moins)
            (local-set-key (kbd "=") 'metal-calendrier-police-normale)
            (metal-calendrier--appliquer-echelle)
            ;; Ajouter la légende après un court délai
            (run-with-timer 0.1 nil #'metal-calendrier-ajouter-legende)))

;; Fonction principale pour ouvrir le calendrier (avec tous les calendriers)
(require 'calfw nil t)
(require 'calfw-org nil t)

;; Fonction pour ajouter la légende au calendrier
(defun metal-calendrier-ajouter-legende ()
  "Ajoute la légende des commandes en bas du calendrier"
  (when (get-buffer "*Calendrier*")
    (with-current-buffer "*Calendrier*"
      (let ((inhibit-read-only t))
        (save-excursion
        (goto-char (point-max))
        ;; Vérifier si la légende est déjà présente à la fin du buffer
        (unless (save-excursion
                  (forward-line -2)
                  (looking-at ".*Commandes:"))
          (let* ((gras (lambda (s) (propertize s 'face '(:weight bold))))
                 (ligne (concat " Commandes: "
                                (funcall gras "[i]") " Ajouter  "
                                (funcall gras "[e]") " Modifier  "
                                (funcall gras "[d]") " Supprimer  "
                                (funcall gras "[s]") " Sync  "
                                (funcall gras "[t]") " TODO  "
                                (funcall gras "[g]") " Aller à  "
                                (funcall gras "[+ - =]") " Taille "))
                 ;; Filets de la même largeur que la ligne de commandes.
                 (filet (make-string (string-width ligne) ?─)))
            (insert "\n" filet "\n" ligne "\n" filet "\n"))))))))

(defun metal-calendrier--fenetre-principale ()
  "Fenêtre où ouvrir le calendrier : jamais Treemacs ni une fenêtre latérale."
  (if (or (window-minibuffer-p)
          (window-dedicated-p)
          (window-parameter nil 'window-side)
          (derived-mode-p 'treemacs-mode))
      (or (get-largest-window nil nil t) (selected-window))
    (selected-window)))

;; --- Taille du texte, mémorisée dans metal-prefs.el ---
;; L'échelle s'applique à tout le tampon : réduire la seule face du contenu
;; décalerait la grille, que calfw dessine en caractères de largeur normale.
;; calfw mesure la fenêtre en caractères de taille NORMALE, sans tenir
;; compte de l'échelle : la grille restait trop petite.  On lui fournit
;; donc des dimensions divisées par le facteur d'échelle
;; (`metal-calendrier--dims'), et la grille remplit la fenêtre.

(defvar metal-calendrier-echelle -2
  "Échelle du texte du calendrier, en pas de `text-scale' (0 = normal).
Réglée par + / - / = dans *Calendrier* et mémorisée dans metal-prefs.el.")

(defun metal-calendrier--facteur ()
  "Facteur d'échelle du texte dans le tampon courant (1.0 = normal)."
  (if (bound-and-true-p text-scale-mode)
      (expt text-scale-mode-step text-scale-mode-amount)
    1.0))

(defun metal-calendrier--taille-car (window)
  "Taille réelle (LARGEUR . HAUTEUR) en pixels d'un caractère dans WINDOW.
Mesurée sur du texte inséré puis retiré du tampon affiché : la police
réduite est arrondie au pixel, le facteur théorique de l'échelle ne
suffit donc pas (la grille débordait de la fenêtre)."
  (with-selected-window window
    (let ((inhibit-read-only t)
          (inhibit-modification-hooks t)
          (buffer-undo-list t)
          (modifie (buffer-modified-p))
          (n 100))
      (save-excursion
        (goto-char (point-max))
        (let ((debut (point)))
          (insert "\n" (make-string n ?x))
          (unwind-protect
              (let ((taille (window-text-pixel-size
                             window (1+ debut) (point-max)
                             (* 4 (window-body-width window t)))))
                (cons (/ (float (car taille)) n) (cdr taille)))
            (delete-region debut (point-max))
            (set-buffer-modified-p modifie)))))))

(defvar-local metal-calendrier--correction 0
  "Colonnes à retrancher à la largeur mesurée, apprises après un rendu
qui débordait de la fenêtre (voir `metal-calendrier--verifier-largeur').")

(defvar metal-calendrier--en-correction nil
  "Non nil pendant le nouveau rendu de correction (pas de récursion).")

(defun metal-calendrier--dims (&optional window)
  "Dimensions (COLONNES . LIGNES) de WINDOW, mesurées à l'échelle du texte."
  (let* ((window (or window (selected-window)))
         (correction (buffer-local-value 'metal-calendrier--correction
                                         (window-buffer window)))
         (car-px (ignore-errors (metal-calendrier--taille-car window))))
    (if (and car-px (> (car car-px) 0) (> (cdr car-px) 0))
        (cons (max 1 (- (floor (/ (window-body-width window t) (car car-px)))
                        1 correction))
              (max 1 (floor (/ (window-body-height window t) (cdr car-px)))))
      ;; Repli : facteur théorique.
      (with-selected-window window
        (let ((f (metal-calendrier--facteur)))
          (cons (max 1 (floor (/ (- (window-body-width) 2) f)))
                (max 1 (floor (/ (window-body-height) f)))))))))

(defun metal-calendrier--dims-calfw (orig &optional window)
  "Autour de `calfw-default-window-dims' : tenir compte de l'échelle.
Seulement pour une fenêtre qui affiche le calendrier ; ailleurs, ORIG."
  (let ((w (or window (selected-window))))
    (if (with-current-buffer (window-buffer w)
          (derived-mode-p 'calfw-calendar-mode))
        (metal-calendrier--dims w)
      (funcall orig window))))

(with-eval-after-load 'calfw
  (advice-add 'calfw-default-window-dims :around
              #'metal-calendrier--dims-calfw))

(declare-function calfw-cp-get-buffer "calfw")

(defun metal-calendrier--verifier-largeur (component &rest _)
  "Après un rendu de COMPONENT : si la grille déborde, la redessiner plus étroite.
La largeur d'une ligne de grille est mesurée en pixels, telle qu'affichée.
En vue Mois l'arrondi des 7 colonnes cache un léger excès ; en vue Jour,
une seule colonne occupe toute la largeur et l'excès déborde."
  (unless metal-calendrier--en-correction
    (let* ((buf (ignore-errors (calfw-cp-get-buffer component)))
           (win (and buf (get-buffer-window buf))))
      (when win
        (with-selected-window win
          (save-excursion
            (goto-char (point-min))
            ;; Première ligne de cadre horizontale : elle porte toute la
            ;; largeur.  Le caractère vient du réglage de calfw.
            (when (re-search-forward
                   (regexp-quote (string (if (boundp 'calfw-fchar-horizontal-line)
                                             calfw-fchar-horizontal-line
                                           ?-)))
                   nil t)
              (let* ((deb (line-beginning-position))
                     (fin (line-end-position))
                     (corps (window-body-width win t))
                     ;; Limite en X bien au-delà de la fenêtre : sinon la
                     ;; mesure s'arrête au bord et ne voit jamais l'excès.
                     (large (car (window-text-pixel-size
                                  win deb fin (* 4 corps))))
                     (n (string-width (buffer-substring-no-properties deb fin))))
                (when (and (> n 0) (> large corps))
                  (let* ((px (/ (float large) n))
                         (cible (1- (floor (/ corps px)))))
                    (setq metal-calendrier--correction
                          (+ metal-calendrier--correction (max 1 (- n cible))))
                    (let ((metal-calendrier--en-correction t))
                      (calfw-refresh-calendar-buffer nil))))))))))))

(with-eval-after-load 'calfw
  (advice-add 'calfw--cp-update :after #'metal-calendrier--verifier-largeur))

(defun metal-calendrier--appliquer-echelle ()
  "Applique `metal-calendrier-echelle' au tampon courant."
  (text-scale-set metal-calendrier-echelle))

(defun metal-calendrier--changer-echelle (valeur)
  "Fixe l'échelle à VALEUR, redessine et mémorise."
  (setq metal-calendrier-echelle (max -6 (min 6 valeur)))
  (let ((buf (get-buffer "*Calendrier*")))
    (when buf
      (with-current-buffer buf
        (metal-calendrier--appliquer-echelle))
      (metal-calendrier--ajuster)))
  (when (fboundp 'metal-prefs-save)
    (metal-prefs-save))
  (message "Taille du calendrier : %+d" metal-calendrier-echelle))

(defun metal-calendrier-police-plus ()
  "Agrandit le texte du calendrier."
  (interactive)
  (metal-calendrier--changer-echelle (1+ metal-calendrier-echelle)))

(defun metal-calendrier-police-moins ()
  "Réduit le texte du calendrier."
  (interactive)
  (metal-calendrier--changer-echelle (1- metal-calendrier-echelle)))

(defun metal-calendrier-police-normale ()
  "Remet le texte du calendrier à la taille normale."
  (interactive)
  (metal-calendrier--changer-echelle 0))

(defvar-local metal-calendrier--dims nil
  "Dimensions (LARGEUR . HAUTEUR) du dernier rendu du calendrier.")

(defun metal-calendrier--ajuster ()
  "Redessine *Calendrier* à la taille de la fenêtre qui l'affiche."
  (let* ((buf (get-buffer "*Calendrier*"))
         (win (and buf (get-buffer-window buf))))
    (when (and win (fboundp 'calfw-refresh-calendar-buffer))
      (with-selected-window win
        ;; Dimensions à l'échelle du texte : elles changent après + / -,
        ;; ce qui force le nouveau rendu.
        (let ((dims (metal-calendrier--dims)))
          (unless (equal dims metal-calendrier--dims)
            (setq metal-calendrier--dims dims)
            (let ((pt (point)))
              (calfw-refresh-calendar-buffer nil)
              (goto-char (min pt (point-max))))))))))

(defvar metal-calendrier--minuterie nil)

(defun metal-calendrier--taille-changee (&rest _)
  "Redessine le calendrier peu après un changement de taille de fenêtre."
  (when (timerp metal-calendrier--minuterie)
    (cancel-timer metal-calendrier--minuterie))
  (setq metal-calendrier--minuterie
        (run-with-idle-timer 0.2 nil #'metal-calendrier--ajuster)))

(add-hook 'calfw-calendar-mode-hook
          (lambda ()
            (add-hook 'window-size-change-functions
                      #'metal-calendrier--taille-changee nil t)))

(defun metal-calendrier--format-regexp (format)
  "Regexp reconnaissant un titre produit par FORMAT (%s : n'importe quoi)."
  (concat "\\`"
          (mapconcat #'regexp-quote (split-string format "%s") ".*")
          "\\'"))

(defun metal-calendrier--debut-fin-p (s)
  "Non nil si S est un début ou une fin de période.
Reconnaît les libellés du calendrier et ceux de metal-pdf-ics."
  (cl-some (lambda (f)
             (and (stringp f) (string-match-p "%s" f)
                  (string-match-p (metal-calendrier--format-regexp f) s)))
           (list metal-calendrier-format-debut
                 metal-calendrier-format-fin
                 (bound-and-true-p metal-pdf-ics-format-debut)
                 (bound-and-true-p metal-pdf-ics-format-fin))))

(defun metal-calendrier--priorite (texte)
  "Rang d'affichage de TEXTE dans une case (plus petit = plus haut).
0 : début ou fin de période (« …:Début », « …:Fin ») et titres en
    majuscules (congés, fêtes) ; 1 : autre titre commençant par
    « Début » ou « Fin » ; 2 : le reste."
  (let ((s (string-trim (substring-no-properties texte)))
        (case-fold-search nil))
    (cond
     ((or (metal-calendrier--debut-fin-p s)
          (and (string-match-p "[[:upper:]]\\{3\\}" s)
               (not (string-match-p "[[:lower:]]" s))))
      0)
     ((string-match-p "\\`\\(Début\\|Fin\\)\\b" s) 1)
     (t 2))))

(defun metal-calendrier--trier (x y)
  "Tri des événements d'une case : priorité, puis ordre habituel de calfw.
Quand une case déborde, les débuts, fins et congés restent visibles."
  (let ((px (metal-calendrier--priorite x))
        (py (metal-calendrier--priorite y)))
    (if (/= px py)
        (< px py)
      (calfw-sorter-start-time x y))))

(defun metal-calendrier-ouvrir ()
  "Ouvre le calendrier calfw dans la fenêtre principale."
  (interactive)
  ;; Tuer l'ancien buffer s'il existe pour éviter les doublons
  (when (get-buffer "*Calendrier*")
    (kill-buffer "*Calendrier*"))
  ;; calfw calcule la grille d'après la fenêtre sélectionnée :
  ;; on sélectionne d'abord la fenêtre principale (pas Treemacs).
  (select-window (metal-calendrier--fenetre-principale))
  (calfw-open-calendar-buffer
   :sorter #'metal-calendrier--trier
   :contents-sources
   (list
    (calfw-org-create-source (org-agenda-files) "Agenda" "DarkOrange")))
  (when (get-buffer "*cfw-calendar*")
    (with-current-buffer "*cfw-calendar*"
      (rename-buffer "*Calendrier*" t)))
  ;; Si display-buffer-alist l'a placé ailleurs, ajuster à cette fenêtre.
  (metal-calendrier--ajuster)
  ;; Ajouter la légende après un court délai pour s'assurer que le buffer est prêt
  (run-with-timer 0.1 nil #'metal-calendrier-ajouter-legende))

;; Réafficher la légende après chaque rendu du calendrier : rafraîchissement,
;; mais aussi changement de vue (Jour, Semaine, Mois) et navigation, qui
;; redessinent sans passer par `calfw-refresh-calendar-buffer'.
(with-eval-after-load 'calfw
  (advice-add 'calfw--cp-update :after
              (lambda (&rest _) (metal-calendrier-ajouter-legende))))

;; Raccourcis clavier
(global-set-key (kbd "C-c c") 'metal-calendrier-ouvrir)         ; Ouvrir le calendrier
(global-set-key (kbd "C-c C-i") 'metal-calendrier-importer-ics) ; Importer un ICS
(global-set-key (kbd "C-c C-s") 'metal-calendrier-synchroniser) ; Synchroniser le ICS

(with-eval-after-load 'calfw
  (defun calfw--render-truncate (org limit-width &optional ellipsis)
    "Tronque ORG à LIMIT-WIDTH ; « ... » seulement si ELLIPSIS est non nil.
Sans ELLIPSIS (bandeaux d'événements sur plusieurs jours), calfw poursuit
le titre dans la case suivante : on coupe donc sans points de suspension."
    (when (and org (> (length org) 0))
      (setq org (replace-regexp-in-string "\n" " " org))
      (if (< limit-width (string-width org))
          (let ((str (if ellipsis
                         (concat (truncate-string-to-width
                                  (substring org 0) (max 0 (- limit-width 3)) 0 nil nil)
                                 "...")
                       (truncate-string-to-width (substring org 0) limit-width 0 nil nil))))
            (unless (get-text-property 0 'help-echo str)
              (setq str (propertize str 'help-echo org)))
            str)
        org))))



;; Plages de dates : au lieu d'un bandeau sur plusieurs jours, calfw
;; affiche « titre:Début » le premier jour et « titre:Fin » le dernier.
;; S'applique à toute plage Org <début>--<fin> du calendrier (importée ou
;; saisie à la main) ; calendrier.org n'est pas modifié.

(defcustom metal-calendrier-plages-debut-fin t
  "Non nil : afficher une plage de dates par son début et sa fin."
  :type 'boolean
  :group 'calendar)

(defcustom metal-calendrier-format-debut "%s:Début"
  "Libellé du premier jour d'une plage (%s : le titre)."
  :type 'string
  :group 'calendar)

(defcustom metal-calendrier-format-fin "%s:Fin"
  "Libellé du dernier jour d'une plage (%s : le titre)."
  :type 'string
  :group 'calendar)

(defun metal-calendrier--plages-debut-fin (items)
  "Garde, pour chaque plage d'ITEMS, seulement son premier et son dernier jour.
Les jours gardés sont marqués (propriété `metal-plage') et perdent la
propriété `extra' : calfw-org les traite alors comme des événements d'un jour."
  (if (not metal-calendrier-plages-debut-fin)
      items
    (cl-loop
     for i in items
     for extra = (get-text-property 0 'extra i)
     for n = (and (stringp extra)
                  (string-match "(\\([0-9]+\\)/\\([0-9]+\\)): " extra)
                  (cons (string-to-number (match-string 1 extra))
                        (string-to-number (match-string 2 extra))))
     if (or (null n) (= (cdr n) 1))
     collect i
     else if (memq (car n) (list 1 (cdr n)))
     collect (let ((c (copy-sequence i)))
               (put-text-property 0 (length c) 'extra nil c)
               (put-text-property 0 (length c) 'metal-plage
                                  (if (= (car n) 1) 'debut 'fin) c)
               c))))

(defun metal-calendrier--libelle-plage (orig item)
  "Préfixe « Début — » ou « Fin — » au titre d'un jour de plage."
  (let ((texte (funcall orig item))
        (bout (get-text-property 0 'metal-plage item)))
    (if (not bout)
        texte
      (let ((fmt (if (eq bout 'debut)
                     metal-calendrier-format-debut
                   metal-calendrier-format-fin)))
        ;; Pas de double préfixe si le titre commence déjà ainsi
        (if (string-prefix-p (car (split-string fmt "%s")) texte)
            texte
          (apply #'propertize (format fmt (substring-no-properties texte))
                 (text-properties-at 0 texte)))))))

(with-eval-after-load 'calfw-org
  (advice-add 'calfw-org--collect-schedules-period :filter-return
              #'metal-calendrier--plages-debut-fin)
  (advice-add 'calfw-org-summary-format :around
              #'metal-calendrier--libelle-plage))

;; =====================================================
;; RACCOURCIS DANS LE CALENDRIER
;; =====================================================
;; Navigation :
;;   n / p       : jour suivant / précédent
;;   f / b       : semaine suivante / précédente
;;   N / P       : mois suivant / précédent
;;   g           : aller à une date spécifique
;;
;; Vues :
;;   D           : vue jour
;;   W           : vue semaine
;;   M           : vue mois
;;   T           : vue deux semaines
;;
;; Actions :
;;   i           : ajouter un événement
;;   e           : modifier un événement
;;   d           : supprimer un événement
;;   t           : ajouter une tâche TODO
;;   s           : rafraîchir le calendrier
;;   SPC / RET   : voir les détails de l'événement
;;   r           : rafraîchir
;;   q           : quitter
;;   ?           : aide
;;
;; =====================================================

(message "Configuration Metal-Calendrier chargée!")
(message "Dossier calendriers: %s" metal-calendrier-directory)
(message "Raccourcis: C-c c (calendrier) | C-c C-s (sync ICS)")

(provide 'Metal-Calendrier)
