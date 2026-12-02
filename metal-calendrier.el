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
  "Liste des événements (TITRE DTSTART DTEND DESCRIPTION) de FICHIER."
  (let (evenements)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents fichier))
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

(defun metal-calendrier--importer-source (source)
  "Importe dans calendrier.org le calendrier ICS SOURCE (URL ou fichier).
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
         (n 0))
    (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
      (goto-char (point-max))
      (insert "\n* Importation " (format-time-string "%Y-%m-%d %H:%M") "\n"
              "  Source : " (if url-p source (abbreviate-file-name fichier))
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

;; Fonction pour synchroniser (ré-importer) le calendrier ICS
(defun metal-calendrier-synchroniser ()
  "Ré-importe la dernière source ICS (fichier ou URL) en remplaçant les
importations précédentes."
  (interactive)
  (if (string-empty-p metal-calendrier-derniere-url-ics)
      (message "Aucune source sauvegardée. Utilise d'abord M-x metal-calendrier-importer-ics")
    (when (y-or-n-p "Cela va remplacer les événements importés. Continuer ? ")
      (with-current-buffer (find-file-noselect metal-calendrier-fichier-org)
        (goto-char (point-min))
        (while (re-search-forward "^\\* Importation [0-9]\\{4\\}" nil t)
          (beginning-of-line)
          (org-cut-subtree))
        (save-buffer))
      (message "✓ %d événements importés"
               (metal-calendrier--importer-source metal-calendrier-derniere-url-ics))
      (metal-calendrier-ouvrir))))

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

;; Fonction pour modifier un événement
(defun metal-calendrier-modifier-evenement ()
  "Ouvre l'événement sous le curseur pour le modifier"
  (interactive)
  (let ((date (calfw-cursor-to-nearest-date)))
    (when date
      (find-file metal-calendrier-fichier-org)
      (goto-char (point-min))
      (let ((date-str (format "%04d-%02d-%02d"
                              (calendar-extract-year date)
                              (calendar-extract-month date)
                              (calendar-extract-day date))))
        (if (re-search-forward (concat "<" date-str) nil t)
            (progn
              (org-back-to-heading)
              (org-show-subtree)
              (message "Modifie l'événement, puis sauvegarde (C-x C-s)"))
          (message "Aucun événement trouvé à cette date"))))))

;; Fonction pour supprimer un événement
(defun metal-calendrier-supprimer-evenement ()
  "Supprime l'événement sous le curseur"
  (interactive)
  (let ((date (calfw-cursor-to-nearest-date)))
    (when date
      (find-file metal-calendrier-fichier-org)
      (goto-char (point-min))
      (let ((date-str (format "%04d-%02d-%02d"
                              (calendar-extract-year date)
                              (calendar-extract-month date)
                              (calendar-extract-day date))))
        (if (re-search-forward (concat "<" date-str) nil t)
            (progn
              ;; Aller au début de la ligne avec le timestamp
              (beginning-of-line)
              ;; Chercher l'en-tête de cet événement (peut être * ou **)
              (if (re-search-backward "^\\*+ " nil t)
                  (let* ((heading-pos (point))
                         (level (org-current-level))
                         (heading-text (org-get-heading t t t t)))
                    (org-show-subtree)
                    (when (y-or-n-p (format "Supprimer '%s' ?" heading-text))
                      ;; Supprimer seulement ce sous-arbre
                      (org-cut-subtree)
                      (save-buffer)
                      (message "Événement supprimé")
                      (when (get-buffer "*Calendrier*")
                        (switch-to-buffer "*Calendrier*")
                        (calfw-refresh-calendar-buffer nil))))
                (message "En-tête non trouvé")))
          (message "Aucun événement trouvé à cette date"))))))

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
            (local-set-key (kbd "RET") 'calfw-show-details-command)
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
        (goto-char (point-max))
        ;; Vérifier si la légende est déjà présente à la fin du buffer
        (unless (save-excursion
                  (forward-line -2)
                  (looking-at ".*Commandes:"))
          (insert "\n")
          (insert "──────────────────────────────────────────────────────────────-----------──────────────\n")
          (insert " Commandes: ")
          (insert (propertize "[i]" 'face '(:weight bold)))
          (insert " Ajouter  ")
          (insert (propertize "[e]" 'face '(:weight bold)))
          (insert " Modifier  ")
          (insert (propertize "[d]" 'face '(:weight bold)))
          (insert " Supprimer  ")
          (insert (propertize "[s]" 'face '(:weight bold)))
          (insert " Sync  ")
          (insert (propertize "[t]" 'face '(:weight bold)))
          (insert " TODO  ")
          (insert (propertize "[g]" 'face '(:weight bold)))
          (insert " Aller à\n")
          (insert "──────────────────────────────────────────────────────────────-----------──────────────\n"))
        (goto-char (point-min))))))

(defun metal-calendrier--fenetre-principale ()
  "Fenêtre où ouvrir le calendrier : jamais Treemacs ni une fenêtre latérale."
  (if (or (window-minibuffer-p)
          (window-dedicated-p)
          (window-parameter nil 'window-side)
          (derived-mode-p 'treemacs-mode))
      (or (get-largest-window nil nil t) (selected-window))
    (selected-window)))

(defvar-local metal-calendrier--dims nil
  "Dimensions (LARGEUR . HAUTEUR) du dernier rendu du calendrier.")

(defun metal-calendrier--ajuster ()
  "Redessine *Calendrier* à la taille de la fenêtre qui l'affiche."
  (let* ((buf (get-buffer "*Calendrier*"))
         (win (and buf (get-buffer-window buf))))
    (when (and win (fboundp 'calfw-refresh-calendar-buffer))
      (with-selected-window win
        (let ((dims (cons (window-body-width) (window-body-height))))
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

(defun metal-calendrier--priorite (texte)
  "Rang d'affichage de TEXTE dans une case (plus petit = plus haut).
0 : début ou fin de période (« Début — », « Fin — ») et titres en
    majuscules (congés, fêtes) ; 1 : autre titre commençant par
    « Début » ou « Fin » ; 2 : le reste."
  (let ((s (string-trim (substring-no-properties texte)))
        (case-fold-search nil))
    (cond
     ((or (string-prefix-p (car (split-string metal-calendrier-format-debut "%s")) s)
          (string-prefix-p (car (split-string metal-calendrier-format-fin "%s")) s)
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

;; Réafficher la légende après chaque rafraîchissement du calendrier
(advice-add 'calfw-refresh-calendar-buffer :after
            (lambda (&rest _) (metal-calendrier-ajouter-legende)))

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
;; affiche « Début — titre » le premier jour et « Fin — titre » le dernier.
;; S'applique à toute plage Org <début>--<fin> du calendrier (importée ou
;; saisie à la main) ; calendrier.org n'est pas modifié.

(defcustom metal-calendrier-plages-debut-fin t
  "Non nil : afficher une plage de dates par son début et sa fin."
  :type 'boolean
  :group 'calendar)

(defcustom metal-calendrier-format-debut "Début — %s"
  "Libellé du premier jour d'une plage (%s : le titre)."
  :type 'string
  :group 'calendar)

(defcustom metal-calendrier-format-fin "Fin — %s"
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
