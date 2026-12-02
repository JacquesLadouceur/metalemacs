;;; metal-pdf-ics.el --- Convertir un calendrier PDF en fichier ICS  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.0

;;; Commentaire :
;;
;; Convertit un calendrier PDF présenté en deux colonnes
;; (« Jour  N   Texte de l'événement ») sous des en-têtes de mois
;; (« Septembre 2026 ») en fichier iCalendar (RFC 5545) importable
;; dans Apple Calendrier, Google Agenda, Outlook ou metal-calendrier.
;;
;; Modèle visé : le calendrier universitaire de l'Université Laval.
;;
;; - Le texte est extrait par « pdftotext -layout » (poppler), déjà
;;   présent là où pdf-tools est installé (Homebrew, MSYS2 UCRT64).
;;   Sous Windows, le dossier bin de MSYS2 n'est pas dans le PATH :
;;   pdftotext.exe est cherché à côté d'epdfinfo.exe (voir
;;   `metal-pdf-ics--pdftotext').
;; - Chaque événement devient un événement « journée entière ».
;; - Une plage écrite dans le titre (« – 26 au 30 octobre »,
;;   « – 24 décembre 2026 au 3 janvier 2027 ») donne deux événements :
;;   « …:Début » et « …:Fin » (voir `metal-pdf-ics-plages-debut-fin').
;; - Les puces (⋅) vont dans la description, avec leur imbrication.
;; - Le jour de semaine imprimé est vérifié contre la date calculée :
;;   toute discordance est signalée.
;; - Les UID sont stables : réimporter le même calendrier met les
;;   événements à jour au lieu de les dupliquer.
;;
;; Commande : M-x metal-pdf-ics-convertir

;;; Code :

(require 'subr-x)
(require 'cl-lib)
(require 'seq)

(defgroup metal-pdf-ics nil
  "Conversion d'un calendrier PDF en fichier ICS."
  :group 'calendar)

(defcustom metal-pdf-ics-pdftotext "pdftotext"
  "Exécutable pdftotext (poppler)."
  :type 'string
  :group 'metal-pdf-ics)

(defcustom metal-pdf-ics-plages-debut-fin t
  "Non nil : une période (« 26 au 30 octobre ») devient deux événements
d'un jour, son début et sa fin. Nil : un seul événement sur plusieurs jours."
  :type 'boolean
  :group 'metal-pdf-ics)

(defcustom metal-pdf-ics-format-debut "%s:Début"
  "Titre de l'événement qui marque le début d'une période (%s : son titre)."
  :type 'string
  :group 'metal-pdf-ics)

(defcustom metal-pdf-ics-format-fin "%s:Fin"
  "Titre de l'événement qui marque la fin d'une période (%s : son titre)."
  :type 'string
  :group 'metal-pdf-ics)

(defcustom metal-pdf-ics-colonne-date-max 18
  "Colonne au-delà de laquelle un nombre en début de ligne est du texte.
Un numéro de jour isolé sur sa ligne n'est reconnu que s'il commence
avant cette colonne."
  :type 'integer
  :group 'metal-pdf-ics)

;; ------------------------------------------------------------------
;; Constantes
;; ------------------------------------------------------------------

(defconst metal-pdf-ics--mois
  '(("janvier" . 1) ("février" . 2) ("fevrier" . 2) ("mars" . 3)
    ("avril" . 4) ("mai" . 5) ("juin" . 6) ("juillet" . 7)
    ("août" . 8) ("aout" . 8) ("septembre" . 9) ("octobre" . 10)
    ("novembre" . 11) ("décembre" . 12) ("decembre" . 12))
  "Noms de mois français et leur numéro.")

(defconst metal-pdf-ics--jours
  '(("Lundi" . 1) ("Mardi" . 2) ("Mercredi" . 3) ("Jeudi" . 4)
    ("Vendredi" . 5) ("Samedi" . 6) ("Dimanche" . 7))
  "Jours de la semaine et leur numéro ISO (format-time-string %u).")

(defconst metal-pdf-ics--mois-re
  (regexp-opt (mapcar #'car metal-pdf-ics--mois))
  "Expression régulière d'un nom de mois (sans groupe).")

(defconst metal-pdf-ics--ligne-re
  (rx bos (* blank)
      (? (group (or "Lundi" "Mardi" "Mercredi" "Jeudi"
                    "Vendredi" "Samedi" "Dimanche"))
         word-end)
      (? (* blank)
         (group (** 1 2 digit)) (? "er")
         (or (>= 2 blank) (seq (* blank) eos))))
  "Début de ligne : jour de semaine facultatif, puis numéro facultatif.")

;; ------------------------------------------------------------------
;; Extraction du texte
;; ------------------------------------------------------------------

(declare-function metal-pdf-serveur-programme "metal-pdf-serveur")

(defun metal-pdf-ics--pdftotext-msys2 ()
  "Chemin de pdftotext.exe fourni par MSYS2, ou nil.
Le paquet du serveur epdfinfo tire poppler, dont les utilitaires
s'installent dans le même dossier bin (ucrt64/bin) que epdfinfo.exe.
Ce dossier n'est pas dans le PATH : il faut l'y chercher.  Le binaire
y côtoie ses DLL, il se lance donc tel quel."
  (when (and (eq system-type 'windows-nt)
             (or (fboundp 'metal-pdf-serveur-programme)
                 (require 'metal-pdf-serveur nil t)))
    (let ((epdfinfo (metal-pdf-serveur-programme)))
      (when epdfinfo
        (let ((exe (expand-file-name "pdftotext.exe"
                                     (file-name-directory epdfinfo))))
          (and (file-executable-p exe) exe))))))

(defun metal-pdf-ics--pdftotext ()
  "Chemin de l'exécutable pdftotext, ou erreur explicite.
Ordre : `metal-pdf-ics-pdftotext' (chemin ou nom dans le PATH), puis,
sous Windows, le pdftotext.exe de MSYS2."
  (or (executable-find metal-pdf-ics-pdftotext)
      (metal-pdf-ics--pdftotext-msys2)
      (user-error
       (if (eq system-type 'windows-nt)
           "pdftotext introuvable : installer le « Serveur epdfinfo » (MSYS2) dans l'Assistant, section PDF"
         "pdftotext introuvable : installer Poppler (voir l'Assistant)"))))

(defun metal-pdf-ics--texte (pdf)
  "Retourne le texte de PDF, mise en page conservée."
  (with-temp-buffer
    (let* ((coding-system-for-read 'utf-8)
           (code (call-process (metal-pdf-ics--pdftotext) nil t nil
                               "-layout" "-enc" "UTF-8"
                               (expand-file-name pdf) "-")))
      (unless (eq code 0)
        (error "pdftotext a échoué (%s) : %s" code (buffer-string)))
      (buffer-string))))

(defun metal-pdf-ics--normaliser (texte)
  "Corrige les artefacts d'extraction dans TEXTE."
  (let ((case-fold-search nil))
    (setq texte (replace-regexp-in-string "ﬁ" "fi" texte t t))
    (setq texte (replace-regexp-in-string "ﬂ" "fl" texte t t))
    ;; « 2 e période » -> « 2e période » (exposant détaché)
    (setq texte (replace-regexp-in-string
                 "\\b\\([0-9]\\) \\(e\\|er\\|re\\)\\b" "\\1\\2" texte))
    (string-trim (replace-regexp-in-string "[ \t]+" " " texte))))

;; ------------------------------------------------------------------
;; Analyse des lignes
;; ------------------------------------------------------------------

(defun metal-pdf-ics--analyser-ligne (ligne)
  "Analyse LIGNE ; retourne (JOUR NUM COLONNE TEXTE).
JOUR et NUM sont nil s'ils sont absents ; COLONNE est la colonne où
commence TEXTE (nil si la ligne ne porte pas de texte)."
  (let ((case-fold-search nil)
        jour num col texte)
    (when (string-match metal-pdf-ics--ligne-re ligne)
      (let ((fin (match-end 0)))
        (setq jour (match-string 1 ligne))
        (when (and (match-beginning 2)
                   (or jour (< (match-beginning 2)
                               metal-pdf-ics-colonne-date-max)))
          (setq num (string-to-number (match-string 2 ligne))))
        ;; Un nombre rejeté fait partie du texte.
        (when (and (match-beginning 2) (not num))
          (setq fin (or (match-end 1) 0)))
        (when (string-match "[^ \t]" ligne fin)
          (setq col (match-beginning 0)
                texte (string-trim-right (substring ligne col))))))
    (list jour num col texte)))

(defun metal-pdf-ics--titre-p (ligne base)
  "Vrai si LIGNE analysée ouvre un nouvel événement à la colonne BASE."
  (pcase-let ((`(,_ ,_ ,col ,texte) ligne))
    (and texte (<= (abs (- col base)) 1)
         (let ((case-fold-search nil))
           (string-match-p "\\`[[:upper:]]" texte)))))

(defun metal-pdf-ics--segmenter (bloc)
  "Découpe BLOC (lignes analysées) en événements.
Un bloc contient d'habitude un événement ; quand deux événements se
touchent sans ligne vide, un nouveau commence dès que l'événement
courant a déjà son jour de semaine et que paraît soit un autre jour,
soit une ligne de titre (majuscule à la colonne de base)."
  (let* ((cols (delq nil (mapcar (lambda (l) (nth 2 l)) bloc)))
         (base (and cols (apply #'min cols)))
         segments courant a-jour)
    (dolist (l bloc)
      (when (and courant a-jour
                 (or (car l) (and base (metal-pdf-ics--titre-p l base))))
        (push (nreverse courant) segments)
        (setq courant nil a-jour nil))
      (push l courant)
      (when (car l) (setq a-jour t)))
    (when courant (push (nreverse courant) segments))
    (nreverse segments)))

;; ------------------------------------------------------------------
;; Construction des événements
;; ------------------------------------------------------------------

(defun metal-pdf-ics--num-mois (nom)
  (cdr (assoc (downcase nom) metal-pdf-ics--mois)))

(defun metal-pdf-ics--date (j m a)
  "Temps Emacs du jour J, mois M, année A (à midi : pas d'effet d'heure)."
  (encode-time (list 0 0 12 j m a nil -1 nil)))

(defun metal-pdf-ics--ymd (temps)
  (format-time-string "%Y%m%d" temps))

(defun metal-pdf-ics--description (items)
  "Met en forme ITEMS, liste de (COLONNE . TEXTE), en liste à puces."
  (let ((niveaux (sort (delete-dups (mapcar #'car items)) #'<)))
    (mapconcat (lambda (it)
                 (concat (make-string (* 2 (cl-position (car it) niveaux)) ?\s)
                         "• " (cdr it)))
               items "\n")))

(defun metal-pdf-ics--fin-plage (titre jour mois annee)
  "Si TITRE contient une plage « – … au J mois [AAAA] », retourne la date
de fin (temps Emacs). JOUR MOIS ANNEE : date de début."
  (let ((case-fold-search t)
        (re (concat "– *[0-9]+\\(?:er\\)?\\(?: +" metal-pdf-ics--mois-re
                    "\\(?: +[0-9]\\{4\\}\\)?\\)? +au +\\([0-9]+\\)\\(?:er\\)? +\\("
                    metal-pdf-ics--mois-re "\\)\\(?: +\\([0-9]\\{4\\}\\)\\)?")))
    (when (string-match re titre)
      (let* ((j (string-to-number (match-string 1 titre)))
             (m (metal-pdf-ics--num-mois (match-string 2 titre)))
             (a (cond ((match-string 3 titre)
                       (string-to-number (match-string 3 titre)))
                      ((< m mois) (1+ annee))
                      (t annee))))
        (when (or (> a annee) (> m mois) (and (= m mois) (> j jour)))
          (metal-pdf-ics--date j m a))))))

(defun metal-pdf-ics--evenement (segment mois annee avertir)
  "Liste des événements (plists) construits à partir de SEGMENT.
AVERTIR est appelée avec un message en cas de problème."
  (let ((jour (cl-some #'car segment))
        (num (cl-some #'cadr segment))
        titre items)
    (dolist (l segment)
      (pcase-let ((`(,_ ,_ ,col ,texte) l))
        (when texte
          (cond ((string-prefix-p "⋅" texte)
                 (push (cons col (string-trim (substring texte 1))) items))
                (items                 ; suite de la puce précédente
                 (setcdr (car items) (concat (cdar items) " " texte)))
                (t (push texte titre))))))
    (setq titre (metal-pdf-ics--normaliser
                 (mapconcat #'identity (nreverse titre) " ")))
    (setq items (mapcar (lambda (it)
                          (cons (car it) (metal-pdf-ics--normaliser (cdr it))))
                        (nreverse items)))
    (cond
     ((not (and mois annee))
      (funcall avertir (format "Événement hors mois ignoré : %s" titre)) nil)
     ((not num)
      (funcall avertir (format "Sans numéro de jour, ignoré : %s" titre)) nil)
     ((string-empty-p titre)
      (funcall avertir (format "Sans titre, ignoré : %d/%d/%d" num mois annee)) nil)
     (t
      (let* ((debut (metal-pdf-ics--date num mois annee))
             (fin (or (metal-pdf-ics--fin-plage titre num mois annee) debut))
             (iso (string-to-number (format-time-string "%u" debut))))
        (when (and jour (/= iso (cdr (assoc jour metal-pdf-ics--jours))))
          (funcall avertir
                   (format "%s : le PDF dit « %s », la date tombe un %s — %s"
                           (format-time-string "%Y-%m-%d" debut) jour
                           (car (rassoc iso metal-pdf-ics--jours)) titre)))
        (pcase-let* ((`(,court . ,precisions) (metal-pdf-ics--titre-court titre))
                     (desc (let ((d (string-join
                                     (delq nil (list precisions
                                                     (and items (metal-pdf-ics--description items))))
                                     "\n")))
                             (unless (string-empty-p d) d))))
          (cl-flet ((jour (date titre borne)
                      (list :debut date
                            :fin (time-add date (* 24 3600)) ; DTEND exclusif
                            :titre titre
                            :description desc
                            :borne borne :sujet court)))
            (if (and metal-pdf-ics-plages-debut-fin
                     (time-less-p debut fin))
                ;; Une période devient deux événements d'un jour.
                (list (jour debut (format metal-pdf-ics-format-debut court) 'debut)
                      (jour fin (format metal-pdf-ics-format-fin court) 'fin))
              (list (list :debut debut
                          :fin (time-add fin (* 24 3600))
                          :titre court
                          :description desc))))))))))

(defun metal-pdf-ics--titre-court (titre)
  "Retourne (TITRE-COURT . PRÉCISIONS) : retire de TITRE les dates finales
(« – 26 au 30 octobre », « – 8 décembre ») et la parenthèse qui les suit,
reportées dans PRÉCISIONS (nil s'il n'y a rien à retirer)."
  (let ((case-fold-search t)
        (re (concat "\\s-*– *\\([0-9]+\\(?:er\\)?\\(?: +" metal-pdf-ics--mois-re
                    "\\)?\\(?: +[0-9]\\{4\\}\\)?\\(?: +au +[0-9]+\\(?:er\\)? +"
                    metal-pdf-ics--mois-re "\\(?: +[0-9]\\{4\\}\\)?\\)?\\)"
                    "\\s-*\\(([^()]*)\\)?\\s-*\\'"))
        precisions)
    (when (string-match re titre)
      (setq precisions (string-trim (concat (match-string 1 titre) " "
                                            (or (match-string 2 titre) "")))
            titre (substring titre 0 (match-beginning 0))))
    (cons titre precisions)))

(defun metal-pdf-ics--mots (s)
  "Mots significatifs de S (plus de 3 lettres), en minuscules."
  (seq-filter (lambda (m) (> (length m) 3))
              (split-string (downcase s) "[^[:alnum:]]+" t)))

(defun metal-pdf-ics--borne-explicite-p (ev evenements)
  "Non nil si EV, début ou fin généré d'une période, double un événement
écrit dans le calendrier : même jour, titre commençant par « Début » ou
« Fin » (selon la borne) et reprenant l'essentiel des mots de la période.
Ex. : « Session d'automne 2026:Fin » et « Fin de la session d'automne 2026 »."
  (let ((borne (plist-get ev :borne))
        (sujet (metal-pdf-ics--mots (or (plist-get ev :sujet) ""))))
    (and borne sujet
         (cl-some
          (lambda (autre)
            (and (not (plist-get autre :borne))
                 (equal (metal-pdf-ics--ymd (plist-get autre :debut))
                        (metal-pdf-ics--ymd (plist-get ev :debut)))
                 (let ((case-fold-search t)
                       (titre (plist-get autre :titre)))
                   (and (string-match-p (if (eq borne 'debut)
                                            "\\`\\s-*d[ée]but\\b"
                                          "\\`\\s-*fin\\b")
                                        titre)
                        (let ((mots (metal-pdf-ics--mots titre)))
                          (>= (cl-count-if (lambda (m) (member m mots)) sujet)
                              (* 0.6 (length sujet))))))))
          evenements))))

(defun metal-pdf-ics--sans-doublons (evenements)
  "Retire d'EVENEMENTS les débuts et fins générés déjà écrits explicitement."
  (seq-remove (lambda (ev) (metal-pdf-ics--borne-explicite-p ev evenements))
              evenements))

(defun metal-pdf-ics-analyser (texte &optional avertir)
  "Retourne (NOM . ÉVÉNEMENTS) extraits de TEXTE (sortie pdftotext -layout).
AVERTIR, si non nil, reçoit chaque message d'avertissement."
  (let ((avertir (or avertir #'ignore))
        (case-fold-search nil)
        (mois-re (concat "\\`\\s-\\{0,4\\}\\(" metal-pdf-ics--mois-re
                         "\\)\\s-+\\([0-9]\\{4\\}\\)\\b"))
        nom mois annee bloc evenements fini)
    (cl-flet ((vider ()
                (dolist (seg (metal-pdf-ics--segmenter (nreverse bloc)))
                  (dolist (ev (metal-pdf-ics--evenement seg mois annee avertir))
                    (push ev evenements)))
                (setq bloc nil)))
      (dolist (ligne (split-string texte "\n"))
        (unless fini
          (setq ligne (replace-regexp-in-string "\f" "" ligne))
          (cond
           ((string-blank-p ligne) (vider))
           ((string-match "\\`\\s-*Calendrier universitaire\\(.*?\\)\\s-*\\(Page [0-9]+ sur [0-9]+\\)?\\s-*\\'"
                          ligne)
            (vider)
            (unless mois
              (setq nom (string-trim (concat nom " " (match-string 0 ligne))))))
           ((string-match-p "\\`\\s-*Bureau du secr" ligne)
            (vider) (setq fini t))
           ((let ((case-fold-search t)) (string-match mois-re ligne))
            (vider)
            (setq mois (metal-pdf-ics--num-mois (match-string 1 ligne))
                  annee (string-to-number (match-string 2 ligne))))
           ((null mois)                ; avant le premier mois : le titre
            (setq nom (string-trim (concat nom " " (string-trim ligne)))))
           (t (push (metal-pdf-ics--analyser-ligne ligne) bloc)))))
      (vider))
    (cons nom (metal-pdf-ics--sans-doublons (nreverse evenements)))))

;; ------------------------------------------------------------------
;; Écriture ICS (RFC 5545)
;; ------------------------------------------------------------------

(defun metal-pdf-ics--echapper (s)
  (thread-last s
    (replace-regexp-in-string "\\\\" "\\\\\\\\")
    (replace-regexp-in-string ";" "\\\\;")
    (replace-regexp-in-string "," "\\\\,")
    (replace-regexp-in-string "\n" "\\\\n")))

(defun metal-pdf-ics--plier (ligne)
  "Plie LIGNE à 75 octets (RFC 5545 §3.1) sans couper un caractère."
  (let ((max 75) (n 0) morceaux (courant ""))
    (dolist (c (string-to-list ligne))
      (let ((b (string-bytes (string c))))
        (when (> (+ n b) max)
          (push courant morceaux)
          (setq courant " " n 1))
        (setq courant (concat courant (string c)) n (+ n b))))
    (push courant morceaux)
    (mapconcat #'identity (nreverse morceaux) "\r\n")))

(defun metal-pdf-ics--ics (nom evenements)
  "Texte ICS du calendrier NOM contenant EVENEMENTS."
  (let ((stamp (format-time-string "%Y%m%dT%H%M%SZ" nil t))
        (lignes (reverse (list "BEGIN:VCALENDAR" "VERSION:2.0"
                               "PRODID:-//MetalEmacs//metal-pdf-ics//FR"
                               "CALSCALE:GREGORIAN" "METHOD:PUBLISH"))))
    (when nom
      (push (concat "X-WR-CALNAME:" (metal-pdf-ics--echapper nom)) lignes))
    (dolist (ev evenements)
      (let* ((debut (metal-pdf-ics--ymd (plist-get ev :debut)))
             (titre (plist-get ev :titre))
             (desc (plist-get ev :description))
             (uid (format "%s-%s@metalemacs" debut
                          (substring (md5 (concat titre "\n" desc)) 0 12))))
        (setq lignes
              (append
               (reverse
                (delq nil
                      (list "BEGIN:VEVENT"
                            (concat "UID:" uid)
                            (concat "DTSTAMP:" stamp)
                            (concat "DTSTART;VALUE=DATE:" debut)
                            (concat "DTEND;VALUE=DATE:"
                                    (metal-pdf-ics--ymd (plist-get ev :fin)))
                            (concat "SUMMARY:" (metal-pdf-ics--echapper titre))
                            (and desc (concat "DESCRIPTION:"
                                              (metal-pdf-ics--echapper desc)))
                            "TRANSP:TRANSPARENT"
                            "END:VEVENT")))
               lignes))))
    (push "END:VCALENDAR" lignes)
    (concat (mapconcat #'metal-pdf-ics--plier (nreverse lignes) "\r\n") "\r\n")))

;; ------------------------------------------------------------------
;; Commande
;; ------------------------------------------------------------------

(declare-function dired-get-filename "dired")

(defun metal-pdf-ics--pdf-par-defaut ()
  (let ((f (or (buffer-file-name)
               (and (derived-mode-p 'dired-mode) (dired-get-filename nil t)))))
    (and f (string-match-p "\\.pdf\\'" f) f)))

;;;###autoload
(defun metal-pdf-ics-convertir (pdf &optional ics)
  "Convertit le calendrier PDF en fichier ICS.
Par défaut, le PDF est celui du tampon courant (ou du fichier au point
dans Dired) et le fichier ICS est écrit à côté, même nom, extension .ics.
Retourne le chemin du fichier ICS."
  (interactive
   (let ((defaut (metal-pdf-ics--pdf-par-defaut)))
     (list (read-file-name "Calendrier PDF : " nil defaut t
                           (and defaut (file-name-nondirectory defaut))
                           (lambda (f) (or (file-directory-p f)
                                           (string-match-p "\\.pdf\\'" f)))))))
  (let* ((ics (or ics (concat (file-name-sans-extension pdf) ".ics")))
         (avertissements nil)
         (resultat (metal-pdf-ics-analyser
                    (metal-pdf-ics--texte pdf)
                    (lambda (m) (push m avertissements))))
         (evenements (cdr resultat)))
    (when (null evenements)
      (user-error "Aucun événement reconnu dans %s"
                  (file-name-nondirectory pdf)))
    (when (or (not (called-interactively-p 'any))
              (not (file-exists-p ics))
              (y-or-n-p (format "%s existe. Le remplacer ? "
                                (file-name-nondirectory ics))))
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (metal-pdf-ics--ics (car resultat) evenements)
                      nil ics nil 'silent))
      (when avertissements
        (with-current-buffer (get-buffer-create "*PDF → ICS*")
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (format "Avertissements — %s\n\n"
                            (file-name-nondirectory pdf)))
            (dolist (m (nreverse avertissements)) (insert "• " m "\n")))
          (special-mode)
          (display-buffer (current-buffer))))
      (message "✓ %d événements → %s%s" (length evenements)
               (abbreviate-file-name ics)
               (if avertissements
                   (format " (%d avertissement(s))" (length avertissements))
                 ""))
      ics)))

(provide 'metal-pdf-ics)
;;; metal-pdf-ics.el ends here
