;;; metal-secretaire.el --- Agent secretaire d'assemblee deliberante -*- lexical-binding: t; -*-

;; Author: Jacques Ladouceur
;; Keywords: tools, convenience, ai, transcription
;; Package-Requires: ((emacs "29.1"))

;;; Commentary:

;; metal-secretaire.el fournit un « agent secretaire d'assemblee » pour
;; MetalEmacs.  Il transcrit l'enregistrement audio d'une assemblee
;; deliberante (conseil/assemblee de departement universitaire) et produit un
;; proces-verbal synthetique, le tout DANS UN SEUL DOCUMENT .sec.
;;
;; MODELE DU DOCUMENT .sec
;; -----------------------
;; Un fichier .sec est un document Org ordinaire (il s'ouvre en `org-mode',
;; avec la barre Org habituelle).  Il sert de support unique a toute la
;; seance et s'organise ainsi :
;;
;;     #+TITLE: Assemblee departementale — 8 juin 2026
;;     #+DATE: 2026-06-08 13:00
;;     #+PRESENTS: Prenom Nom, Prenom Nom, ...   (liste des presences du PV)
;;     #+VISIO: Prenom Nom, ...                  (presents a distance, sous-ensemble)
;;     #+ABSENTS: Prenom Nom, ...                (absent.e.s/excuse.e.s)
;;     #+SECRETAIRE: Prenom Nom                  (signature du PV)
;;     #+LEXIQUE: Universite Laval, LNG-3108, ...
;;     * Ordre du jour
;;     ** 1. Adoption de l'ordre du jour
;;        :PROPERTIES: :LEXIQUE: huis clos, varia :END:
;;     ** 2. ...
;;     * Proces-verbal          <- insere par 📋, APRES l'ordre du jour
;;     ** 1. ...
;;     * Verbatim               <- insere par 🎙️, en FIN de document
;;     ** [00:00:12] Intervenant 1
;;
;; PRESENCES
;; ---------
;; La liste des membres vit dans un fichier Org a cases a cocher,
;; presences.org ([X] = present, [ ] = absent, « :: visio » = present a
;; distance), cherche dans le dossier du .sec puis ses parents (ou designe
;; par #+PRESENCES: dans le .sec).  A la creation du .sec depuis l'ordre du
;; jour, #+PRESENTS, #+VISIO et #+ABSENTS sont remplis d'apres cette liste ;
;; Secrétaire ▼ → Remplir les présences les regenere apres avoir coche les
;; presences du jour.
;;
;; L'utilisateur part d'un .sec contenant l'ordre du jour.  La transcription
;; ajoute la section « Verbatim » en fin ; la redaction ajoute la section
;; « Proces-verbal » juste apres l'ordre du jour.  Les deux operations
;; modifient le buffer courant ; rien n'est ecrit dans des fichiers separes.
;;
;; AUDIO
;; -----
;; Le fichier audio est cherche dans le dossier du .sec : d'abord un fichier
;; de meme nom de base (seance.sec -> seance.m4a/.wav/.mp3/...), sinon le seul
;; fichier audio present, sinon le plus recent.  S'il n'y en a aucun, le
;; module invite a enregistrer en ouvrant une app native (QuickTime /
;; Dictaphone sur macOS) : la capture directe par Emacs est bloquee par
;; macOS (autorisations micro non heritees par les sous-processus).
;;
;; BARRE D'OUTILS
;; --------------
;; Pas de mode derive ni de header-line propre : le .sec reste en `org-mode'.
;; Dans un .sec, le bouton Agent 👤 de la barre Org deplie la barre de
;; l'agent, qui commence alors par le menu « Secrétaire ▼ » de la seance,
;; via `metal-agent-segments-par-document'.  Un second clic sur 👤 revient
;; aux boutons Org pour l'edition manuelle.
;;
;; CLE API
;; -------
;; Jamais dans le code : variable d'environnement GLADIA_API_KEY, ou
;; auth-source (machine api.gladia.io).  La commande
;; `metal-secretaire-configurer-cle' ecrit la cle dans ~/.authinfo
;; (permissions 600) et l'active immediatement dans la session courante.
;;
;; MODELE GLADIA
;; -------------
;; M-x metal-secretaire-choisir-modele regle `metal-secretaire-modele' :
;; solaria-3 (defaut ; plus
;; precis et moins cher, mais seulement en/fr/de/es/it, une langue par
;; requete) ou solaria-1 (100+ langues, changement de langue possible).

;;; Code:

(require 'subr-x)
(eval-when-compile (require 'cl-lib))
;; metal-toolbar fournit les primitives de barre ; chargement souple.
(require 'metal-toolbar nil t)

;; metal-agent est charge a la demande (bouton 📋).  Ces variables y sont
;; definies par defcustom/defvar : on les declare speciales ici pour que
;; les `let' qui les lient soient dynamiques, meme avant le chargement.
(defvar metal-agent-provider)
(defvar metal-agent-timeout)
(defvar metal-agent--process-courant)
(defvar metal-agent--source-buffer)
(declare-function metal-agent--run-codex "metal-agent"
                  (prompt title callback &optional texte-progression))
(declare-function metal-agent-disponible-p "metal-agent" ())
(declare-function metal-agent--current-label "metal-agent" ())
(declare-function metal-agent--current-buffer-name "metal-agent" ())
(declare-function metal-agent--current-prompt-via-stdin-p "metal-agent" ())

;;;; ------------------------------------------------------------------
;;;; Groupe de personnalisation
;;;; ------------------------------------------------------------------

(defgroup metal-secretaire nil
  "Agent secretaire d'assemblee deliberante pour MetalEmacs."
  :group 'tools
  :prefix "metal-secretaire-")

(defcustom metal-secretaire-python nil
  "Interpreteur Python pour le worker de transcription.
Si nil (defaut), il est resolu dynamiquement par
`metal-secretaire--python' : d'abord le Python de l'installation Conda
detectee par le module conda (`conda-env-home-directory'), puis
`executable-find', puis \"python3\".  Mettez ici un chemin absolu pour
forcer un interpreteur precis."
  :type '(choice (const :tag "Detection automatique" nil) (file :tag "Chemin"))
  :group 'metal-secretaire)

(defun metal-secretaire--python ()
  "Renvoie le chemin de l'interpreteur Python a utiliser.
Priorite : `metal-secretaire-python' s'il est defini ; sinon le Python de
l'installation Conda (`conda-env-home-directory' + bin/python3|python sous
macOS/Linux, python.exe a la racine sous Windows) ; sinon `executable-find' ;
sinon \"python3\" (\"python\" sous Windows).  Emacs lance depuis le Dock
n'heritant pas du PATH du shell, on s'appuie sur la detection Conda du
module python plutot que sur le seul PATH."
  (let ((windows (eq system-type 'windows-nt)))
    (or
     ;; 1. Valeur explicite de l'utilisateur.
     (and metal-secretaire-python
          (file-exists-p metal-secretaire-python)
          metal-secretaire-python)
     ;; 2. Python de l'installation Conda detectee par metal-python.
     (and (boundp 'conda-env-home-directory)
          conda-env-home-directory
          (seq-find #'file-executable-p
                    (mapcar (lambda (rel)
                              (expand-file-name rel conda-env-home-directory))
                            (if windows
                                '("python.exe")
                              '("bin/python3" "bin/python")))))
     ;; 3. PATH d'Emacs.  Sous Windows, « python3 » est souvent le faux
     ;; Python du Microsoft Store : on cherche d'abord « python ».
     (if windows
         (executable-find "python")
       (executable-find "python3"))
     ;; 4. Dernier recours.
     (if windows "python" "python3"))))

(defcustom metal-secretaire-worker
  (expand-file-name "metal-secretaire-transcribe.py"
                    (file-name-directory (or load-file-name buffer-file-name "")))
  "Chemin du worker Python de transcription."
  :type 'file
  :group 'metal-secretaire)

(defcustom metal-secretaire-langue "fr"
  "Code de langue principal de l'assemblee (ISO 639-1)."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-modele "solaria-3"
  "Modele Gladia utilise pour la transcription.
\"solaria-3\" : le plus precis sur l'audio europeen reel et le moins cher,
mais limite a l'anglais, au francais, a l'allemand, a l'espagnol et a
l'italien, une seule langue par requete (`metal-secretaire-langue').
\"solaria-1\" : plus de 100 langues ; a choisir si l'assemblee change de
langue en cours de seance ou pour une langue hors de cette liste."
  :type '(choice (const :tag "Solaria-3 (precision, 5 langues)" "solaria-3")
                 (const :tag "Solaria-1 (100+ langues)" "solaria-1"))
  :group 'metal-secretaire)

;;;###autoload
(defun metal-secretaire-choisir-modele (modele)
  "Choisit le MODELE Gladia de transcription.
Le choix est conserve d'une session a l'autre."
  (interactive
   (list (completing-read
          (format "Modèle Gladia (actuel : %s) : " metal-secretaire-modele)
          '("solaria-3" "solaria-1") nil t nil nil metal-secretaire-modele)))
  (customize-save-variable 'metal-secretaire-modele modele)
  (message "Modèle de transcription : %s" modele))

(defcustom metal-secretaire-max-locuteurs 40
  "Borne superieure du nombre de locuteurs pour la diarisation."
  :type 'integer
  :group 'metal-secretaire)

(defcustom metal-secretaire-agent-pv nil
  "Agent IA utilise pour la redaction du PV (bouton 📋).
nil (defaut) : l'agent actif de MetalEmacs (`metal-agent-provider', choisi
dans l'Assistant).  Sinon, l'identifiant d'un agent installe : `claude',
`codex' (ChatGPT) ou `agy' (Antigravity).  La requete passe par le
moteur de `metal-agent' (`metal-agent--run-codex'), donc par la meme
configuration que les autres agents, sous macOS comme sous Windows."
  :type '(choice (const :tag "Agent actif de MetalEmacs" nil)
                 (const :tag "Claude" claude)
                 (const :tag "ChatGPT (codex)" codex)
                 (const :tag "Antigravity (agy)" agy)
                 (symbol :tag "Autre identifiant"))
  :group 'metal-secretaire)

(defcustom metal-secretaire-delai-pv 1200
  "Delai maximal (secondes) accorde a l'agent pour rediger le PV.
Un verbatim d'assemblee est long : on depasse le delai ordinaire de
`metal-agent-timeout'."
  :type 'integer
  :group 'metal-secretaire)

(defcustom metal-secretaire-extensions-audio
  '("m4a" "wav" "mp3" "aac" "flac" "ogg" "opus" "mp4" "mov")
  "Extensions reconnues comme fichiers audio dans le dossier d'un .sec."
  :type '(repeat string)
  :group 'metal-secretaire)

(defcustom metal-secretaire-titre-ordre-du-jour "Ordre du jour"
  "Intitule de la section (niveau 1) contenant l'ordre du jour."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-titre-pv "Procès-verbal"
  "Intitule de la section (niveau 1) du proces-verbal insere."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-lieu "Québec"
  "Lieu inscrit sous la signature du procès-verbal (« Québec, le … »).
Remplace par le mot-cle #+LIEU: du .sec s'il est present."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-titre-verbatim "Verbatim"
  "Intitule de la section (niveau 1) du verbatim insere."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-couleur "#16a085"
  "Couleur de l'icone 🗒️ du segment secretaire dans la barre."
  :type 'color
  :group 'metal-secretaire)

;;;; ------------------------------------------------------------------
;;;; Etat du module
;;;; ------------------------------------------------------------------

(defvar-local metal-secretaire-active nil
  "Obsolete : toujours nil.  La barre du secretaire s'ouvre desormais par
le bouton Agent (`metal-agent-active') ; la variable reste definie pour
les appels `metal-toolbar-build' :secretaire t qui la consultent.")

(defvar metal-secretaire--process-courant nil
  "Processus de transcription en cours, ou nil.")

(defvar metal-secretaire--interruption-volontaire nil
  "Drapeau : t lorsque l'arret du processus est demande par l'utilisateur.")

(defvar metal-secretaire--debut-traitement nil
  "Horodatage (float-time) du debut du traitement courant.")

(defvar metal-secretaire--derniere-duree nil
  "Duree (secondes) du dernier traitement termine, pour affichage persistant.")

(defvar metal-secretaire--audio-courant nil
  "Fichier audio de la transcription en cours.")

(defvar metal-secretaire--buffer-cible nil
  "Buffer .sec destinataire de la transcription en cours.")

(defconst metal-secretaire--tampon-transcription "*Secretaire — transcription*"
  "Nom du tampon de progression de la transcription.")

;;;; ------------------------------------------------------------------
;;;; Gestion de la cle API
;;;; ------------------------------------------------------------------

(defun metal-secretaire-cle-gladia ()
  "Renvoie la cle API Gladia, ou nil.
Cherche dans l'ordre : la variable d'environnement GLADIA_API_KEY, puis
auth-source (machine api.gladia.io), puis une lecture directe du fichier
`metal-secretaire-fichier-authinfo' (utile si ce fichier n'est pas dans
`auth-sources')."
  (or
   ;; 1. Variable d'environnement.
   (let ((v (getenv "GLADIA_API_KEY")))
     (and v (not (string-empty-p (string-trim v))) (string-trim v)))
   ;; 2. auth-source standard.
   (ignore-errors
     (require 'auth-source)
     (when-let* ((found (car (auth-source-search :host "api.gladia.io"
                                                 :max 1 :require '(:secret))))
                 (secret (plist-get found :secret)))
       (if (functionp secret) (funcall secret) secret)))
   ;; 3. Lecture directe du fichier authinfo configure (repli robuste).
   (ignore-errors
     (let ((f (expand-file-name metal-secretaire-fichier-authinfo)))
       (when (and (file-readable-p f) (not (string-suffix-p ".gpg" f)))
         (with-temp-buffer
           (insert-file-contents f)
           (goto-char (point-min))
           (when (re-search-forward
                  "machine[ \t]+api\\.gladia\\.io.*password[ \t]+\\([^ \t\n]+\\)"
                  nil t)
             (match-string 1))))))))

(defcustom metal-secretaire-fichier-authinfo "~/.authinfo"
  "Fichier auth-source ou enregistrer la cle Gladia.
Par defaut ~/.authinfo (non chiffre), avec permissions 600 (lecture pour
le proprietaire seul).  Fonctionne quel que soit le mode de lancement
d'Emacs (Dock ou terminal), contrairement a ~/.zshrc qui n'est lu que par
les shells interactifs.  Pour un fichier chiffre, utilisez
\"~/.authinfo.gpg\" — mais cela exige une configuration GnuPG/pinentry
fonctionnelle sous Emacs (sur macOS, pinentry-mac via Homebrew)."
  :type 'file
  :group 'metal-secretaire)

(defun metal-secretaire--valider-cle (cle)
  "Verifie sommairement que CLE ressemble a une cle API plausible."
  (let ((c (string-trim (or cle ""))))
    (cond
     ((string-empty-p c)
      (user-error "Cle vide : configuration annulee"))
     ((string-match-p "[ \t\"\n]" c)
      (user-error "La cle contient une espace ou un guillemet : verifiez le collage"))
     (t c))))

;;;###autoload
(defun metal-secretaire-configurer-cle (cle)
  "Enregistre CLE comme cle API Gladia.
Ecrit (ou remplace) une ligne pour la machine \"api.gladia.io\" dans
`metal-secretaire-fichier-authinfo' (defaut ~/.authinfo), avec permissions
600.  Fonctionne meme si Emacs est lance depuis le Dock.  Pose aussi
GLADIA_API_KEY dans la session courante pour un usage immediat, sans
redemarrage.  La cle est saisie de facon masquee.

L'ecriture se fait directement (write-region), sans passer par un buffer
visitant le fichier — ce qui evite les deboires de chiffrement EPG/pinentry.
Si vous configurez un fichier .gpg, assurez-vous d'avoir pinentry-mac
installe et fonctionnel."
  (interactive
   (list (read-passwd "Cle API Gladia (collez puis Entree) : ")))
  (let* ((cle (metal-secretaire--valider-cle cle))
         (fichier (expand-file-name metal-secretaire-fichier-authinfo))
         (ligne (format "machine api.gladia.io login gladia password %s" cle))
         (motif "^.*machine[ \t]+api\\.gladia\\.io.*$")
         (chiffre (string-suffix-p ".gpg" fichier))
         (contenu (if (file-readable-p fichier)
                      (with-temp-buffer
                        (insert-file-contents fichier)
                        (buffer-string))
                    "")))
    (when (file-exists-p fichier)
      (copy-file fichier (concat fichier ".metal-secretaire-bak") t))
    ;; Construire le nouveau contenu dans un buffer temporaire, puis ecrire
    ;; d'un coup.  Pour un .gpg, write-region declenche le chiffrement EPG ;
    ;; pour un fichier simple, ecriture directe sans interaction.
    (let ((nouveau
           (with-temp-buffer
             (insert contenu)
             (goto-char (point-min))
             (if (re-search-forward motif nil t)
                 (replace-match ligne t t)
               (goto-char (point-max))
               (unless (or (bobp) (eq (char-before) ?\n)) (insert "\n"))
               (insert ligne "\n"))
             (buffer-string))))
      (with-temp-buffer
        (insert nouveau)
        (write-region (point-min) (point-max) fichier)))
    ;; Restreindre les permissions a 600 pour un fichier non chiffre.
    (unless chiffre
      (ignore-errors (set-file-modes fichier #o600)))
    ;; Forcer auth-source a relire le fichier au prochain acces.
    (when (fboundp 'auth-source-forget-all-cached)
      (auth-source-forget-all-cached))
    ;; Session courante : utilisable immediatement.
    (setenv "GLADIA_API_KEY" cle)
    (message "Cle Gladia enregistree dans %s (permissions 600) et active."
             (abbreviate-file-name fichier))))

;;;; ------------------------------------------------------------------
;;;; Lecture de l'ordre du jour DEPUIS le buffer .sec courant
;;;; ------------------------------------------------------------------
;;
;; L'ordre du jour vit dans le document .sec, sous la section de niveau 1
;; nommee `metal-secretaire-titre-ordre-du-jour'.  On en extrait :
;;   * le lexique : #+LEXIQUE: global + toutes les proprietes :LEXIQUE: ;
;;   * le contexte : titre du document + intitules des points.

(defun metal-secretaire--buffer-sec-p (&optional buffer)
  "Renvoie non nil si BUFFER (defaut courant) visite un fichier .sec."
  (with-current-buffer (or buffer (current-buffer))
    (and buffer-file-name (string-suffix-p ".sec" buffer-file-name))))

(defun metal-secretaire--assert-sec ()
  "Erreur si le buffer courant n'est pas un fichier .sec."
  (unless (metal-secretaire--buffer-sec-p)
    (user-error "Cette commande s'utilise dans un fichier .sec")))

(defun metal-secretaire--extraire-lexique ()
  "Extrait la liste dedupliquee des termes de lexique du buffer courant.
Lit #+LEXIQUE: (global), #+PRESENTS: (noms des membres presents, que
Gladia reconnait mieux une fois amorces) et les proprietes :LEXIQUE:."
  (let ((termes '()))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^[ \t]*#\\+\\(?:LEXIQUE\\|PRESENTS\\):[ \t]*\\(.*\\)$" nil t)
        (dolist (terme (split-string (match-string 1) "[,;]" t "[ \t]+"))
          (push terme termes))))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^[ \t]*:LEXIQUE:[ \t]*\\(.*\\)$" nil t)
        (dolist (terme (split-string (match-string 1) "[,;]" t "[ \t]+"))
          (push terme termes))))
    (let ((vus (make-hash-table :test 'equal))
          (resultat '()))
      (dolist (terme (nreverse termes))
        (let ((cle (downcase (string-trim terme))))
          (unless (or (string-empty-p cle) (gethash cle vus))
            (puthash cle t vus)
            (push (string-trim terme) resultat))))
      (nreverse resultat))))

(defun metal-secretaire--titre-document ()
  "Renvoie le #+TITLE du buffer courant, ou le nom de base du fichier."
  (or (save-excursion
        (goto-char (point-min))
        (when (re-search-forward "^[ \t]*#\\+TITLE:[ \t]*\\(.*\\)$" nil t)
          (string-trim (match-string 1))))
      (and buffer-file-name (file-name-base buffer-file-name))
      "Seance sans titre"))

(defun metal-secretaire--mot-cle (nom)
  "Valeur du mot-cle #+NOM: du buffer courant, ou nil si absent ou vide."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t))
      (when (re-search-forward
             (format "^[ \t]*#\\+%s:[ \t]*\\(.*?\\)[ \t]*$" (regexp-quote nom))
             nil t)
        (let ((v (match-string-no-properties 1)))
          (unless (string-empty-p v) v))))))

(defun metal-secretaire--liste-mot-cle (nom)
  "Liste des noms du mot-cle #+NOM: (separes par des virgules), ou nil."
  (let ((v (metal-secretaire--mot-cle nom)))
    (and v (split-string v "[,;]" t "[ \t]+"))))

(defconst metal-secretaire--mois
  ["janvier" "février" "mars" "avril" "mai" "juin" "juillet" "août"
   "septembre" "octobre" "novembre" "décembre"])

(defun metal-secretaire--date-longue ()
  "Date de la seance en toutes lettres (« 1er mai 2026 »), ou nil.
Lue dans #+DATE: au format AAAA-MM-JJ."
  (let ((d (metal-secretaire--mot-cle "DATE")))
    (when (and d (string-match "\\`\\([0-9]\\{4\\}\\)-\\([0-9]\\{2\\}\\)-\\([0-9]\\{2\\}\\)" d))
      (let ((an (match-string 1 d))
            (mois (string-to-number (match-string 2 d)))
            (jour (string-to-number (match-string 3 d))))
        (when (<= 1 mois 12)
          (format "%s %s %s"
                  (if (= jour 1) "1er" (number-to-string jour))
                  (aref metal-secretaire--mois (1- mois))
                  an))))))

(defun metal-secretaire--entete-pv ()
  "Liste des presences placee en tete du PV.
D'apres #+PRESENTS:, #+ABSENTS: et #+VISIO: (presents a distance) : si
#+VISIO: est rempli, les presents sont repartis entre « En présentiel »
et « Par visioconférence », comme dans les PV de l'Unite."
  (let* ((presents (metal-secretaire--liste-mot-cle "PRESENTS"))
         (visio (metal-secretaire--liste-mot-cle "VISIO"))
         (sur-place (seq-remove (lambda (n) (member n visio)) presents))
         (absents (metal-secretaire--liste-mot-cle "ABSENTS")))
    ;; Structure Org : etiquettes en gras, un paragraphe par ligne de
    ;; presences, saut de ligne (\\\\) avant les absents, comme dans les PV.
    (concat "*Étaient présent.e.s :*\n\n"
            (cond
             ((null presents) "[à préciser]")
             ((null visio) (string-join presents ", "))
             (t (concat
                 (when sur-place
                   (format "En présentiel : %s\n\n" (string-join sur-place ", ")))
                 (format "Par visioconférence : %s" (string-join visio ", ")))))
            "\n\n*Étaient absent.e.s / excusé.e.s :* \\\\\n"
            (if absents (string-join absents ", ") "[à préciser]")
            "\n\n")))

(defun metal-secretaire--signature-pv ()
  "Signature placee a la fin du PV, d'apres #+SECRETAIRE:, #+LIEU: et #+DATE:."
  (format "\n%s, secrétaire de séance \\\\\n%s, le %s\n"
          (or (metal-secretaire--mot-cle "SECRETAIRE") "[nom à préciser]")
          (or (metal-secretaire--mot-cle "LIEU") metal-secretaire-lieu)
          (or (metal-secretaire--date-longue) "[date à préciser]")))

(defun metal-secretaire--region-section (titre)
  "Renvoie (DEBUT . FIN) de la section de niveau 1 intitulee TITRE, ou nil.
DEBUT est le debut de la ligne de titre ; FIN est le debut du prochain
titre de niveau 1 (ou `point-max')."
  (save-excursion
    (goto-char (point-min))
    (let ((motif (format "^\\*[ \t]+%s[ \t]*$"
                         (regexp-quote (string-trim titre)))))
      (when (re-search-forward motif nil t)
        (let ((debut (line-beginning-position))
              (fin (if (re-search-forward "^\\*[ \t]+" nil t)
                       (line-beginning-position)
                     (point-max))))
          (cons debut fin))))))

(defun metal-secretaire--texte-ordre-du-jour ()
  "Renvoie le texte de la section ordre du jour, ou tout le buffer en repli."
  (let ((region (metal-secretaire--region-section
                 metal-secretaire-titre-ordre-du-jour)))
    (if region
        (buffer-substring-no-properties (car region) (cdr region))
      (buffer-substring-no-properties (point-min) (point-max)))))

(defun metal-secretaire--contexte ()
  "Construit une chaine de contexte (sujet/registre) pour amorcer Gladia."
  (let ((titre (metal-secretaire--titre-document))
        (points '()))
    (let ((region (metal-secretaire--region-section
                   metal-secretaire-titre-ordre-du-jour)))
      (when region
        (save-excursion
          (goto-char (car region))
          (forward-line 1)
          (while (re-search-forward "^\\*\\*+[ \t]+\\(.*\\)$" (cdr region) t)
            (let ((intitule (string-trim (match-string 1))))
              (unless (string-empty-p intitule)
                (push intitule points)))))))
    (string-join
     (delq nil
           (list
            "Reunion : assemblee departementale universitaire."
            (unless (string-empty-p titre) (format "Sujet : %s." titre))
            (when points
              (format "Points a l'ordre du jour : %s."
                      (string-join (nreverse points) " ; ")))))
     " ")))

;;;; ------------------------------------------------------------------
;;;; Creation du .sec a partir de l'ordre du jour (PDF ou Word)
;;;; ------------------------------------------------------------------
;;
;; L'ordre du jour est lu par un petit script Python sans dependance
;; obligatoire (metal-secretaire-odj.py) : Word .docx lu directement, PDF
;; par pdftotext (poppler) ou, a defaut, pypdf/pdfminer.  Le .sec porte le
;; nom de l'ordre du jour et se cree dans le meme dossier.

(defcustom metal-secretaire-lecteur-odj
  (expand-file-name "metal-secretaire-odj.py"
                    (file-name-directory (or load-file-name buffer-file-name "")))
  "Chemin du script qui lit un ordre du jour PDF ou Word."
  :type 'file
  :group 'metal-secretaire)

(defvar metal-secretaire-nom-presences)  ; defini plus bas (liste de presence)
(declare-function treemacs-get-local-window "treemacs")
(declare-function treemacs-node-at-point "treemacs")
(declare-function treemacs--nearest-path "treemacs")

(defun metal-secretaire--odj-p (fichier)
  "Non nil si FICHIER est un ordre du jour lisible (PDF ou .docx)."
  (and fichier (string-match-p "\\.\\(pdf\\|docx\\)\\'" (downcase fichier))))

(defun metal-secretaire--fichier-treemacs ()
  "Fichier selectionne dans l'explorateur (Treemacs), ou nil."
  (when-let* (((fboundp 'treemacs-get-local-window))
              (win (treemacs-get-local-window)))
    (with-selected-window win
      (when-let* ((node (ignore-errors (treemacs-node-at-point)))
                  (chemin (ignore-errors (treemacs--nearest-path node))))
        (and (file-regular-p chemin) chemin)))))

;; Variables de json.el, liees dynamiquement dans le repli ci-dessous.
(defvar json-object-type)
(defvar json-array-type)
(defvar json-key-type)
(declare-function json-read-from-string "json" (string))

(defun metal-secretaire--lire-odj (fichier)
  "Lire l'ordre du jour FICHIER ; renvoie une alist (titre, date, points…)."
  (unless (file-readable-p metal-secretaire-lecteur-odj)
    (user-error "Script introuvable : %s" metal-secretaire-lecteur-odj))
  (let ((erreurs (make-temp-file "metal-secretaire-odj-"))
        (process-environment (append '("PYTHONIOENCODING=utf-8" "PYTHONUTF8=1")
                                     process-environment))
        (coding-system-for-read 'utf-8))
    (unwind-protect
        (with-temp-buffer
          (let ((code (call-process (metal-secretaire--python) nil
                                    (list t erreurs) nil
                                    metal-secretaire-lecteur-odj
                                    (expand-file-name fichier))))
            (unless (eq code 0)
              (user-error "Lecture de l'ordre du jour impossible : %s"
                          (string-trim
                           (with-temp-buffer
                             (insert-file-contents erreurs)
                             (buffer-string)))))
            ;; json.el en repli : Emacs 29 sans libjansson n'a pas
            ;; `json-parse-string' fonctionnel.
            (if (and (fboundp 'json-available-p) (json-available-p))
                (json-parse-string (buffer-string)
                                   :object-type 'alist :array-type 'list
                                   :null-object nil)
              (require 'json)
              (let ((json-object-type 'alist)
                    (json-array-type 'list)
                    (json-key-type 'symbol))
                (json-read-from-string (buffer-string))))))
      (ignore-errors (delete-file erreurs)))))

;;;###autoload
(defun metal-secretaire-creer-depuis-odj (fichier)
  "Créer le .sec de la séance à partir de l'ordre du jour FICHIER (PDF ou Word).
FICHIER est par defaut celui qui est selectionne dans l'explorateur.  Le
.sec prend le nom de l'ordre du jour et se cree dans le meme dossier,
avec le titre, la date, l'heure, l'ordre du jour et un lexique (sigles,
noms des points, signataire).  Si une liste de presence est trouvee
(voir `metal-secretaire-remplir-presences'), #+PRESENTS, #+VISIO et
#+ABSENTS en sont remplis ; reste alors #+SECRETAIRE."
  (interactive
   (let ((sel (metal-secretaire--fichier-treemacs)))
     (list (if (metal-secretaire--odj-p sel)
               sel
             (read-file-name "Ordre du jour (PDF ou Word) : " nil nil t nil
                             (lambda (f) (or (file-directory-p f)
                                             (metal-secretaire--odj-p f))))))))
  (unless (metal-secretaire--odj-p fichier)
    (user-error "Choisissez un ordre du jour en PDF ou en Word (.docx)"))
  (let* ((sec (concat (file-name-sans-extension (expand-file-name fichier))
                      ".sec")))
    (if (and (file-exists-p sec)
             (not (y-or-n-p (format "%s existe déjà. Le recréer (son contenu sera perdu) ? "
                                    (file-name-nondirectory sec)))))
        (find-file sec)
      (let* ((odj (metal-secretaire--lire-odj fichier))
             (val (lambda (cle) (alist-get cle odj)))
             (points (funcall val 'points))
             (lexique (delete-dups
                       (append (funcall val 'sigles)
                               (funcall val 'noms)
                               (let ((s (funcall val 'signataire)))
                                 (and s (list s)))))))
        (unless points
          (user-error "Aucun point numéroté trouvé dans %s"
                      (file-name-nondirectory fichier)))
        (with-temp-file sec
          (set-buffer-file-coding-system 'utf-8)
          (insert (format "#+TITLE: %s\n"
                          (or (funcall val 'titre) (file-name-base fichier)))
                  (format "#+DATE: %s\n"
                          (string-join (delq nil (list (funcall val 'date)
                                                       (funcall val 'heure)))
                                       " "))
                  "#+PRESENTS:\n#+VISIO:\n#+ABSENTS:\n#+SECRETAIRE:\n"
                  (format "#+LEXIQUE: %s\n" (string-join lexique ", "))
                  "\n* " metal-secretaire-titre-ordre-du-jour "\n"
                  (mapconcat #'identity points "\n") "\n"))
        (find-file sec)
        (let ((membres (and (metal-secretaire--localiser-presences)
                            (metal-secretaire-remplir-presences))))
          (when membres (save-buffer))
          (goto-char (point-min))
          (when (re-search-forward
                 (if membres "^#\\+SECRETAIRE:" "^#\\+PRESENTS:") nil t)
            (end-of-line))
          (message (if membres
                       "%s créé : %d points, présences remplies (%d membres).  Complétez #+SECRETAIRE."
                     "%s créé : %d points.  Aucune liste %s : complétez #+PRESENTS, #+ABSENTS et #+SECRETAIRE.")
                   (file-name-nondirectory sec) (length points)
                   (if membres (length membres) metal-secretaire-nom-presences)))))))

;;;; ------------------------------------------------------------------
;;;; Liste de presence -> #+PRESENTS / #+VISIO / #+ABSENTS
;;;; ------------------------------------------------------------------
;;
;; Fichier de presence (Org) : chaque element a case a cocher est un membre.
;;     - [X] Lynne Bowker :: visio     -> present, par visioconference
;;     - [X] Patrick Duffley           -> present, en presentiel
;;     - [ ] Suzie Beaulieu            -> absent / excuse
;; L'ordre du fichier est conserve dans les mots-cles du .sec.

(defcustom metal-secretaire-nom-presences "presences.org"
  "Nom du fichier de presence cherche dans le dossier du .sec et ses parents."
  :type 'string
  :group 'metal-secretaire)

(defcustom metal-secretaire-fichier-presences nil
  "Fichier de presence de repli, utilise si aucun n'est trouve pres du .sec."
  :type '(choice (const :tag "Aucun" nil) (file :tag "Fichier"))
  :group 'metal-secretaire)

(defcustom metal-secretaire-motif-visio
  "\\`\\(?:visio\\|distance\\|à distance\\|en ligne\\|zoom\\|teams\\)"
  "Regexp reconnaissant, apres « :: », une presence a distance."
  :type 'regexp
  :group 'metal-secretaire)

(defun metal-secretaire--localiser-presences ()
  "Renvoie le fichier de presence du .sec courant, ou nil.
Ordre : #+PRESENCES: du .sec ; `metal-secretaire-nom-presences' dans le
dossier du .sec ou un parent ; `metal-secretaire-fichier-presences'."
  (let* ((dossier (and buffer-file-name (file-name-directory buffer-file-name)))
         (explicite (let ((v (metal-secretaire--mot-cle "PRESENCES")))
                      (and v (expand-file-name v dossier))))
         (racine (and dossier
                      (locate-dominating-file dossier metal-secretaire-nom-presences))))
    (when (and explicite (not (file-readable-p explicite)))
      (user-error "#+PRESENCES: fichier illisible : %s" explicite))
    (seq-find #'file-readable-p
              (delq nil
                    (list explicite
                          (and racine (expand-file-name
                                       metal-secretaire-nom-presences racine))
                          (and metal-secretaire-fichier-presences
                               (expand-file-name
                                metal-secretaire-fichier-presences)))))))

(defun metal-secretaire--lire-presences (fichier)
  "Lit FICHIER ; renvoie une liste de (NOM . ETAT) dans l'ordre du fichier.
ETAT vaut `present', `visio' ou `absent'."
  (with-temp-buffer
    ;; Si la liste est ouverte, on lit le tampon : les cases cochees a la
    ;; souris comptent meme avant l'enregistrement.
    (let ((ouvert (find-buffer-visiting fichier)))
      (if ouvert
          (insert-buffer-substring-no-properties ouvert)
        (insert-file-contents fichier)))
    (goto-char (point-min))
    (let ((membres '())
          (case-fold-search t))
      (while (re-search-forward
              "^[ \t]*\\(?:[-+]\\|[0-9]+[.)]\\)[ \t]+\\[\\([ xX-]\\)\\][ \t]+\\(.+?\\)[ \t]*$"
              nil t)
        (let* ((coche (member (match-string 1) '("X" "x")))
               (texte (match-string-no-properties 2))
               (sep (string-match "[ \t]*::\\(?:[ \t]+\\|\\'\\)" texte))
               (nom (string-trim (if sep (substring texte 0 sep) texte)))
               (note (string-trim (if sep (substring texte (match-end 0)) ""))))
          (unless (string-empty-p nom)
            (push (cons nom
                        (cond ((not coche) 'absent)
                              ((string-match-p metal-secretaire-motif-visio note)
                               'visio)
                              (t 'present)))
                  membres))))
      (nreverse membres))))

(defun metal-secretaire--noms-etat (membres &rest etats)
  "Noms des MEMBRES dont l'etat est l'un des ETATS, dans l'ordre."
  (mapcar #'car (seq-filter (lambda (m) (memq (cdr m) etats)) membres)))

;;;###autoload
(defun metal-secretaire-remplir-presences ()
  "Remplir #+PRESENTS, #+VISIO et #+ABSENTS du .sec d'apres la liste de presence.
Les valeurs existantes sont remplacees.  Renvoie la liste des membres lus."
  (interactive)
  (metal-secretaire--assert-sec)
  (let ((fichier (metal-secretaire--localiser-presences)))
    (unless fichier
      (user-error "Aucune liste de présence (%s) dans ce dossier ni ses parents"
                  metal-secretaire-nom-presences))
    (let* ((membres (metal-secretaire--lire-presences fichier))
           (presents (metal-secretaire--noms-etat membres 'present 'visio))
           (visio (metal-secretaire--noms-etat membres 'visio))
           (absents (metal-secretaire--noms-etat membres 'absent)))
      (unless membres
        (user-error "Aucun membre à case à cocher dans %s" fichier))
      ;; Toujours dans l'ordre PRESENTS, VISIO, ABSENTS, meme dans un .sec
      ;; plus ancien ou les deux derniers manquaient ou etaient ailleurs.
      (metal-secretaire--definir-mot-cle "PRESENTS" (string-join presents ", "))
      (metal-secretaire--placer-mot-cle-apres
       "VISIO" (string-join visio ", ") "PRESENTS")
      (metal-secretaire--placer-mot-cle-apres
       "ABSENTS" (string-join absents ", ") "VISIO")
      (message "Présences : %d sur place, %d en visio, %d absent·e·s (%s)"
               (- (length presents) (length visio)) (length visio)
               (length absents) (abbreviate-file-name fichier))
      membres)))

;;;###autoload
(defun metal-secretaire-ouvrir-presences ()
  "Ouvrir la liste de presence du .sec courant (la creer dans son dossier sinon)."
  (interactive)
  (find-file-other-window
   (or (and (metal-secretaire--buffer-sec-p)
            (metal-secretaire--localiser-presences))
       (expand-file-name metal-secretaire-nom-presences
                         (if buffer-file-name
                             (file-name-directory buffer-file-name)
                           default-directory))))
  ;; Un fichier designe par #+PRESENCES: peut porter un autre nom.
  (when (derived-mode-p 'org-mode)
    (metal-secretaire-presences-mode 1)))

;;;; Cases a cocher cliquables dans la liste de presence
;;
;; Un clic sur la case ou sur le nom d'un membre coche ou decoche sa case
;; (`org-toggle-checkbox', qui met aussi a jour le compteur [n/m]).  Un
;; Alt-clic ajoute ou retire « :: visio » (et coche la case a l'ajout).  La
;; partie « :: visio » n'est pas cliquable : elle reste modifiable.  Le mode
;; s'active de lui-meme dans un fichier nomme `metal-secretaire-nom-presences'.

(declare-function org-toggle-checkbox "org-list" (&optional toggle-presence))
(declare-function org-update-checkbox-count "org-list" (&optional all))

(defvar metal-secretaire--carte-case
  (let ((carte (make-sparse-keymap)))
    (define-key carte [mouse-1] #'metal-secretaire-basculer-case-souris)
    ;; Alt-clic (Option sur Mac) : visio.  Le Ctrl-clic reste au menu
    ;; contextuel.  M-down-mouse-1 lancerait sinon une selection secondaire.
    (define-key carte [M-down-mouse-1] #'ignore)
    (define-key carte [M-mouse-1] #'metal-secretaire-basculer-visio-souris)
    carte)
  "Carte posee sur les cases et les noms de la liste de presence.")

(defun metal-secretaire-basculer-case-souris (evenement)
  "Cocher ou decocher la case du membre clique (EVENEMENT souris)."
  (interactive "e")
  (let* ((posn (event-start evenement))
         (fenetre (posn-window posn))
         (pos (posn-point posn)))
    (when (and (windowp fenetre) pos)
      (with-current-buffer (window-buffer fenetre)
        (save-excursion
          (goto-char pos)
          (org-toggle-checkbox))))))

(defun metal-secretaire--basculer-visio ()
  "Ajouter ou retirer « visio » dans la note « :: » du membre a la ligne.
A l'ajout, la case est aussi cochee : une presence a distance est une
presence.  Les autres notes eventuelles sont conservees."
  (save-excursion
    (beginning-of-line)
    (unless (looking-at "[ \t]*\\(?:[-+]\\|[0-9]+[.)]\\)[ \t]+\\[\\([ xX-]\\)\\]")
      (user-error "Pas de membre à case à cocher sur cette ligne"))
    (let* ((case-fold-search t)
           (coche (member (match-string 1) '("X" "x")))
           (fin (line-end-position))
           (sep (save-excursion
                  (and (re-search-forward "[ \t]*::\\(?:[ \t]+\\|$\\)" fin t)
                       (cons (match-beginning 0) (match-end 0)))))
           (note (if sep (buffer-substring-no-properties (cdr sep) fin) "")))
      (cond
       ;; Visio present : le retirer (et « :: » si la note devient vide).
       ((string-match (concat metal-secretaire-motif-visio "[ \t]*,?[ \t]*") note)
        (let ((reste (string-trim (replace-match "" t t note))))
          (delete-region (car sep) fin)
          (goto-char (car sep))
          (unless (string-empty-p reste)
            (insert " :: " reste))))
       ;; Autre note : y ajouter visio en tete.
       (sep
        (delete-region (car sep) fin)
        (goto-char (car sep))
        (insert " :: visio"
                (if (string-empty-p (string-trim note)) ""
                  (concat ", " (string-trim note)))))
       (t
        (goto-char fin)
        (skip-chars-backward " \t")
        (delete-region (point) fin)
        (insert " :: visio")))
      ;; A l'ajout, cocher la case si elle ne l'est pas.
      (when (and (not coche)
                 (save-excursion
                   (beginning-of-line)
                   (re-search-forward ":: visio" (line-end-position) t)))
        (beginning-of-line)
        (org-toggle-checkbox)))))

(defun metal-secretaire-basculer-visio-souris (evenement)
  "Ajouter ou retirer « :: visio » au membre Alt-clique (EVENEMENT souris)."
  (interactive "e")
  (let* ((posn (event-start evenement))
         (fenetre (posn-window posn))
         (pos (posn-point posn)))
    (when (and (windowp fenetre) pos)
      (with-current-buffer (window-buffer fenetre)
        (save-excursion
          (goto-char pos)
          (metal-secretaire--basculer-visio))))))

;;;###autoload
(defun metal-presence-reinitialiser ()
  "Preparer la liste de presence pour une nouvelle seance.
Decoche toutes les cases et retire les mentions « visio » (les autres
notes « :: » sont gardees).  Agit sur le tampon courant s'il s'agit d'une
liste de presence, sinon, depuis un .sec, sur la liste qu'il utilise.
Les compteurs [n/m] sont mis a jour ; `undo' annule l'operation."
  (interactive)
  (let ((tampon
         (cond
          ((bound-and-true-p metal-secretaire-presences-mode) (current-buffer))
          ((metal-secretaire--buffer-sec-p)
           (let ((f (metal-secretaire--localiser-presences)))
             (unless f
               (user-error "Aucune liste de présence (%s) pour ce .sec"
                           metal-secretaire-nom-presences))
             (find-file-noselect f)))
          (t (user-error "Ouvrez la liste de présence ou un .sec")))))
    (with-current-buffer tampon
      (unless (derived-mode-p 'org-mode) (org-mode))
      (when (y-or-n-p (format "Tout décocher et retirer les « visio » dans %s ? "
                              (buffer-name)))
        (let ((case-fold-search t)
              (n 0))
          (save-excursion
            (goto-char (point-min))
            (while (re-search-forward
                    "^[ \t]*\\(?:[-+]\\|[0-9]+[.)]\\)[ \t]+\\[\\([ xX-]\\)\\]" nil t)
              (setq n (1+ n))
              (replace-match " " t t nil 1)
              ;; Retirer « visio » de la note, et « :: » si elle devient vide.
              (let ((fin (line-end-position)))
                (when (re-search-forward "[ \t]*::\\(?:[ \t]+\\|$\\)" fin t)
                  (let* ((debut (match-beginning 0))
                         (note (buffer-substring-no-properties (match-end 0) fin)))
                    (when (string-match (concat metal-secretaire-motif-visio
                                                "[ \t]*,?[ \t]*")
                                        note)
                      (let ((reste (string-trim (replace-match "" t t note))))
                        (delete-region debut fin)
                        (goto-char debut)
                        (unless (string-empty-p reste)
                          (insert " :: " reste)))))))))
          (org-update-checkbox-count t)
          (message "Liste de présence réinitialisée : %d membres décochés." n))))
    (unless (eq tampon (current-buffer))
      (pop-to-buffer tampon))))

(defconst metal-secretaire--motif-membre
  (concat "^[ \t]*\\(?:[-+]\\|[0-9]+[.)]\\)[ \t]+"
          "\\(\\[[ xX-]\\][ \t]+\\(?:[^:\n]\\|:[^:\n]\\)*?\\)"
          "[ \t]*\\(?:::\\|$\\)")
  "Element a case a cocher ; groupe 1 : la case et le nom (sans « :: … »).")

(defconst metal-secretaire--font-lock-presences
  `((,metal-secretaire--motif-membre
     1 '(face default
              mouse-face highlight
              pointer hand
              keymap ,metal-secretaire--carte-case
              help-echo "Clic : présent / absent — Alt-clic : en visio ou non")
     append))
  "Mots-cles font-lock rendant cliquables les membres de la liste.")

;;;###autoload
(define-minor-mode metal-secretaire-presences-mode
  "Liste de presence : un clic sur la case ou le nom coche ou decoche."
  :lighter " Présences"
  (if metal-secretaire-presences-mode
      (progn
        (setq-local font-lock-extra-managed-props
                    (append '(mouse-face pointer keymap help-echo)
                            font-lock-extra-managed-props))
        (font-lock-add-keywords nil metal-secretaire--font-lock-presences 'append))
    (font-lock-remove-keywords nil metal-secretaire--font-lock-presences))
  (when font-lock-mode (font-lock-flush)))

(defun metal-secretaire--activer-presences ()
  "Activer `metal-secretaire-presences-mode' dans un fichier de presence."
  (when (and buffer-file-name
             (string= (file-name-nondirectory buffer-file-name)
                      metal-secretaire-nom-presences))
    (metal-secretaire-presences-mode 1)))

(add-hook 'org-mode-hook #'metal-secretaire--activer-presences)

;;;; ------------------------------------------------------------------
;;;; Detection du fichier audio dans le dossier du .sec
;;;; ------------------------------------------------------------------

(defun metal-secretaire--trouver-audio ()
  "Choisit le fichier audio de la seance dans le dossier du .sec courant.
Un seul fichier audio : il est pris d'office.  Plusieurs : on demande
lequel, du plus recent au plus ancien, celui qui porte le nom du .sec
(sinon le plus recent) etant propose par defaut.  Renvoie le chemin, ou
nil s'il n'y en a aucun."
  (let* ((dossier (file-name-directory buffer-file-name))
         (base (file-name-base buffer-file-name))
         (regexp (concat "\\." (regexp-opt metal-secretaire-extensions-audio)
                         "\\'"))
         (date (lambda (f) (file-attribute-modification-time
                            (file-attributes f))))
         (candidats (sort (directory-files dossier t regexp t)
                          (lambda (a b)
                            (time-less-p (funcall date b) (funcall date a))))))
    (cond
     ((null candidats) nil)
     ((null (cdr candidats)) (car candidats))
     (t
      (let* ((choix (mapcar
                     (lambda (f)
                       (cons (format "%s   (%s)"
                                     (file-name-nondirectory f)
                                     (format-time-string "%Y-%m-%d %H:%M"
                                                         (funcall date f)))
                             f))
                     candidats))
             (defaut (car (or (seq-find (lambda (c) (string= (file-name-base (cdr c))
                                                              base))
                                        choix)
                              (car choix))))
             ;; Garder l'ordre chronologique dans la liste de complétion.
             (table (lambda (chaine pred action)
                      (if (eq action 'metadata)
                          '(metadata (display-sort-function . identity)
                                     (cycle-sort-function . identity))
                        (complete-with-action action (mapcar #'car choix)
                                              chaine pred))))
             (lu (completing-read
                  (format "Fichier audio à transcrire (défaut %s) : "
                          (car (split-string defaut "   ")))
                  table nil t nil nil defaut)))
        (cdr (assoc lu choix)))))))

;;;; ------------------------------------------------------------------
;;;; Enregistrement : ouverture d'une app native d'enregistrement
;;;; ------------------------------------------------------------------
;;
;; La capture directe depuis Emacs via ffmpeg est impossible de maniere
;; fiable sur macOS : un sous-processus (ffmpeg) lance par Emacs n'herite
;; pas des autorisations « Microphone » (mecanisme TCC / ports Mach), et
;; capte donc du silence sans jamais declencher la demande d'autorisation.
;;
;; On confie donc l'enregistrement a une APP NATIVE qui, elle, detient la
;; permission micro : QuickTime Player (defaut) ou Dictaphone sur macOS.
;; L'utilisateur enregistre la seance, puis depose le fichier audio dans le
;; dossier du .sec (au nom de base du .sec, de preference) ; la transcription
;; la transcription le detectera automatiquement.

(defcustom metal-secretaire-app-enregistrement
  (cond
   ((eq system-type 'darwin) 'quicktime)
   (t nil))
  "Application d'enregistrement ouverte par le bouton ⏺️.
Sur macOS : `quicktime' (defaut, permet de choisir l'emplacement de
sauvegarde) ou `dictaphone' (Voice Memos, plus simple mais fichiers ranges
dans la bibliotheque de l'app).  Sur Linux, definissez plutot
`metal-secretaire-commande-enregistrement'.  nil = aucune app connue."
  :type '(choice (const :tag "QuickTime Player (macOS)" quicktime)
                 (const :tag "Dictaphone / Voice Memos (macOS)" dictaphone)
                 (const :tag "Aucune (voir commande personnalisee)" nil))
  :group 'metal-secretaire)

(defcustom metal-secretaire-commande-enregistrement nil
  "Commande shell lancant un enregistreur audio (prioritaire si non nil).
Utile sous Linux/ChromeOS : par exemple \"gnome-sound-recorder\" ou
\"audacity\".  Sur macOS, laisser nil et utiliser
`metal-secretaire-app-enregistrement'.  La commande est lancee de maniere
asynchrone, sans argument."
  :type '(choice (const :tag "Aucune" nil) (string :tag "Commande"))
  :group 'metal-secretaire)

;;;###autoload
(defun metal-secretaire-enregistrer ()
  "Ouvre une application d'enregistrement audio pour capter la seance.
N'enregistre pas directement (macOS bloque la capture par sous-processus) :
ouvre QuickTime/Dictaphone (macOS) ou la commande configuree (Linux), puis
rappelle ou deposer le fichier ensuite."
  (interactive)
  (metal-secretaire--assert-sec)
  (let* ((dossier (file-name-directory buffer-file-name))
         (base (file-name-base buffer-file-name))
         (cible (expand-file-name (concat base ".m4a") dossier)))
    (cond
     ;; 1. Commande personnalisee (Linux/ChromeOS, ou override macOS).
     (metal-secretaire-commande-enregistrement
      (start-process-shell-command
       "metal-secretaire-enregistreur" nil
       metal-secretaire-commande-enregistrement)
      (metal-secretaire--rappel-depot cible
       (format "Enregistreur lance (%s)."
               metal-secretaire-commande-enregistrement)))
     ;; 2. macOS : ouvrir l'app native choisie.
     ((eq system-type 'darwin)
      (pcase metal-secretaire-app-enregistrement
        ('quicktime
         ;; AppleScript : ouvrir QuickTime ET creer une fenetre « Nouvel
         ;; enregistrement audio » prete (sans demarrer : l'utilisateur
         ;; verifie le micro et le niveau, puis clique le bouton rouge).
         ;; `new audio recording' est un Apple Event : la 1re fois, macOS
         ;; demande l'autorisation « Emacs souhaite controler QuickTime » —
         ;; a accorder.  En cas d'echec, repli sur une simple ouverture.
         (let ((script (concat
                        "tell application \"QuickTime Player\"\n"
                        "  activate\n"
                        "  if not (exists document 1) then new audio recording\n"
                        "end tell")))
           (unless (zerop (call-process "osascript" nil nil nil "-e" script))
             ;; Repli : ouverture simple si l'Apple Event echoue.
             (start-process "metal-secretaire-enregistreur" nil
                            "open" "-a" "QuickTime Player")))
         (metal-secretaire--rappel-depot cible
          "QuickTime : fenêtre d'enregistrement prête. Vérifiez le micro (▾ à côté du bouton rouge), puis cliquez ⏺ pour démarrer."))
        ('dictaphone
         (start-process "metal-secretaire-enregistreur" nil
                        "open" "-a" "Dictaphone")
         (metal-secretaire--rappel-depot cible
          "Dictaphone ouvert : enregistrez, puis exportez le fichier."))
        (_
         (user-error
          "Aucune app d'enregistrement configuree (voir metal-secretaire-app-enregistrement)"))))
     ;; 3. Autres systemes sans configuration.
     (t
      (user-error
       "Configurez metal-secretaire-commande-enregistrement pour votre systeme")))))

(defun metal-secretaire--rappel-depot (cible message-prefixe)
  "Affiche un rappel indiquant ou deposer le fichier audio (CIBLE).
MESSAGE-PREFIXE precede le rappel.  Le message reste affiche dans un
tampon d'aide pour que l'utilisateur retienne le chemin attendu."
  (let ((buf (get-buffer-create "*Secretaire — enregistrement*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert message-prefixe "\n\n")
        (insert "Quand l'enregistrement est terminé, sauvegardez (ou exportez)\n")
        (insert "le fichier audio dans le dossier de la séance.\n\n")
        (insert "Emplacement idéal (même nom que le .sec) :\n")
        (insert "    " cible "\n\n")
        (insert "N'importe quel nom dans ce dossier convient aussi :\n")
        (insert "    " (file-name-directory cible) "\n\n")
        (insert "Puis : Secrétaire ▼ → Transcrire l'audio.\n")
        (goto-char (point-min))))
    (display-buffer buf)
    (message "%s  Déposez l'audio dans le dossier du .sec, puis Secrétaire ▼ → Transcrire." message-prefixe)))

;;;; ------------------------------------------------------------------
;;;; Transcription asynchrone (worker Gladia) -> section Verbatim
;;;; ------------------------------------------------------------------

(defun metal-secretaire--suffixe-duree ()
  "Renvoie un suffixe lisible avec la derniere duree mesuree, ou \"\"."
  (if metal-secretaire--derniere-duree
      (let* ((s (round metal-secretaire--derniere-duree))
             (m (/ s 60)) (r (% s 60)))
        (format " (%d min %02d s)" m r))
    ""))

(defun metal-secretaire--ecrire-fichier-temp (contenu suffixe)
  "Ecrit CONTENU dans un fichier temporaire avec SUFFIXE, renvoie son chemin."
  (let ((f (make-temp-file "metal-secretaire-" nil suffixe)))
    (with-temp-file f (insert (or contenu "")))
    f))

;;;###autoload
(defun metal-secretaire-transcrire ()
  "Transcrit l'audio de la seance et insere le verbatim en fin du .sec.
L'audio est cherche dans le dossier du fichier .sec courant."
  (interactive)
  (metal-secretaire--assert-sec)
  (when (process-live-p metal-secretaire--process-courant)
    (user-error "Une transcription est deja en cours (interrompez-la d'abord)"))
  (unless (metal-secretaire-cle-gladia)
    (user-error "Cle API Gladia introuvable (lancez metal-secretaire-configurer-cle)"))
  (unless (file-readable-p metal-secretaire-worker)
    (user-error "Worker Python introuvable : %s" metal-secretaire-worker))
  (let ((audio (metal-secretaire--trouver-audio)))
    (if (not audio)
        ;; Pas d'audio : proposer d'enregistrer, puis s'arreter (l'utilisateur
        ;; relancera la transcription apres l'arret de l'enregistrement).
        (if (y-or-n-p
             (format "Aucun audio dans %s. Enregistrer la seance maintenant ? "
                     (file-name-directory buffer-file-name)))
            (metal-secretaire-enregistrer)
          (message "Transcription annulee (aucun fichier audio)."))
      ;; Audio present : derouler la transcription.
      (metal-secretaire--lancer-transcription audio))))

(defun metal-secretaire--lancer-transcription (audio)
  "Lance la transcription Gladia sur le fichier AUDIO (deja localise)."
    (when (and (buffer-modified-p)
               (y-or-n-p "Enregistrer le .sec avant de transcrire ? "))
      (save-buffer))
    (let* ((titre (metal-secretaire--titre-document))
           (lexique (metal-secretaire--extraire-lexique))
           (contexte (metal-secretaire--contexte))
           (sortie (metal-secretaire--ecrire-fichier-temp "" ".org"))
           (f-vocab (and lexique
                         (metal-secretaire--ecrire-fichier-temp
                          (string-join lexique "\n") ".txt")))
           (f-ctx (and contexte
                       (metal-secretaire--ecrire-fichier-temp contexte ".txt")))
           (tampon (get-buffer-create metal-secretaire--tampon-transcription))
           (process-environment
            (cons (format "GLADIA_API_KEY=%s" (metal-secretaire-cle-gladia))
                  process-environment))
           (args (append
                  (list metal-secretaire-worker
                        "--audio" audio
                        "--sortie" sortie
                        "--fragment"
                        "--langue" metal-secretaire-langue
                        "--modele" metal-secretaire-modele
                        "--max-locuteurs"
                        (number-to-string metal-secretaire-max-locuteurs)
                        "--titre" titre)
                  (when f-vocab (list "--vocabulaire" f-vocab))
                  (when f-ctx (list "--contexte" f-ctx)))))
      (setq metal-secretaire--buffer-cible (current-buffer))
      (setq metal-secretaire--audio-courant audio)
      (with-current-buffer tampon
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert (format "Transcription de « %s »\nAudio : %s\n" titre audio))
          (insert (format "Modele : %s\nLexique amorce : %d termes\nSortie : %s\n\n"
                          metal-secretaire-modele (length lexique) sortie))))
      (display-buffer tampon)
      (setq metal-secretaire--interruption-volontaire nil
            metal-secretaire--debut-traitement (float-time))
      (setq metal-secretaire--process-courant
            (make-process
             :name "metal-secretaire-transcription"
             :buffer tampon
             :command (cons (metal-secretaire--python) args)
             :connection-type 'pipe
             :stderr tampon
             :sentinel (metal-secretaire--faire-sentinelle sortie)))
      (metal-secretaire--rafraichir-toolbar)
      (message "Transcription lancee — suivez %s"
               metal-secretaire--tampon-transcription)))

(defun metal-secretaire--faire-sentinelle (fichier-sortie)
  "Renvoie une sentinelle qui inserera FICHIER-SORTIE dans le .sec a la fin."
  (lambda (proc _evenement)
    (when (memq (process-status proc) '(exit signal))
      (let* ((code (process-exit-status proc))
             (duree (when metal-secretaire--debut-traitement
                      (- (float-time) metal-secretaire--debut-traitement))))
        (setq metal-secretaire--derniere-duree duree
              metal-secretaire--process-courant nil
              metal-secretaire--debut-traitement nil)
        (cond
         (metal-secretaire--interruption-volontaire
          (setq metal-secretaire--interruption-volontaire nil)
          (message "Transcription interrompue%s" (metal-secretaire--suffixe-duree)))
         ((eq code 0)
          (metal-secretaire--inserer-verbatim fichier-sortie)
          (message "Verbatim insere%s" (metal-secretaire--suffixe-duree)))
         (t
          (message "Echec de la transcription (code %d)%s — voir %s"
                   code (metal-secretaire--suffixe-duree)
                   metal-secretaire--tampon-transcription)
          (display-buffer metal-secretaire--tampon-transcription)))
        (metal-secretaire--rafraichir-toolbar)))))

(defun metal-secretaire--inserer-section-fin (titre contenu)
  "Insere une section niveau 1 TITRE avec CONTENU en fin de buffer.
Si une section TITRE existe deja, son corps est remplace."
  (let ((region (metal-secretaire--region-section titre)))
    (save-excursion
      (if region
          (progn
            (delete-region (car region) (cdr region))
            (goto-char (car region)))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (unless (eq (char-before) ?\n) (insert "\n")))
      (insert (format "* %s\n%s" titre contenu))
      (unless (string-suffix-p "\n" contenu) (insert "\n")))))

(defun metal-secretaire--definir-mot-cle (nom valeur)
  "Donner VALEUR au mot-cle #+NOM: du buffer courant (ajoute s'il manque)."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t))
      (if (re-search-forward (format "^[ \t]*#\\+%s:.*$" (regexp-quote nom)) nil t)
          (replace-match (format "#+%s: %s" nom valeur) t t)
        ;; Apres la derniere ligne #+ de l'en-tete.
        (goto-char (point-min))
        (while (looking-at "^[ \t]*#\\+")
          (forward-line 1))
        (insert (format "#+%s: %s\n" nom valeur))))))

(defun metal-secretaire--placer-mot-cle-apres (nom valeur apres)
  "Donner VALEUR au mot-cle #+NOM:, place sur la ligne qui suit #+APRES:.
Toute ligne #+NOM: existante est retiree avant.  Sans #+APRES:, se
comporte comme `metal-secretaire--definir-mot-cle'."
  (save-excursion
    (let ((case-fold-search t))
      (goto-char (point-min))
      (if (not (re-search-forward
                (format "^[ \t]*#\\+%s:" (regexp-quote apres)) nil t))
          (metal-secretaire--definir-mot-cle nom valeur)
        (goto-char (point-min))
        (while (re-search-forward
                (format "^[ \t]*#\\+%s:.*\n?" (regexp-quote nom)) nil t)
          (replace-match "" t t))
        (goto-char (point-min))
        (re-search-forward (format "^[ \t]*#\\+%s:" (regexp-quote apres)))
        (forward-line 1)
        (unless (bolp) (insert "\n"))
        (insert (format "#+%s: %s\n" nom valeur))))))

(defun metal-secretaire--inserer-verbatim (fichier)
  "Insere le contenu de FICHIER comme section Verbatim du buffer cible."
  (when (and metal-secretaire--buffer-cible
             (buffer-live-p metal-secretaire--buffer-cible)
             (file-readable-p fichier))
    (let ((contenu (with-temp-buffer
                     (insert-file-contents fichier)
                     (buffer-string))))
      (with-current-buffer metal-secretaire--buffer-cible
        (metal-secretaire--inserer-section-fin
         metal-secretaire-titre-verbatim contenu)
        ;; Retenir l'audio transcrit : l'ecoute des intervenants s'en sert.
        (when metal-secretaire--audio-courant
          (metal-secretaire--definir-mot-cle
           "AUDIO" (file-relative-name metal-secretaire--audio-courant
                                       (file-name-directory buffer-file-name))))
        (when buffer-file-name (save-buffer)))
      (pop-to-buffer metal-secretaire--buffer-cible))))

;;;###autoload
(defun metal-secretaire-interrompre ()
  "Interrompt la transcription en cours, le cas echeant."
  (interactive)
  (if (process-live-p metal-secretaire--process-courant)
      (progn
        (setq metal-secretaire--interruption-volontaire t)
        (interrupt-process metal-secretaire--process-courant)
        (message "Interruption demandee..."))
    (message "Aucune transcription en cours.")))

;;;; ------------------------------------------------------------------
;;;; Redaction du PV -> insertion APRES la section ordre du jour
;;;; ------------------------------------------------------------------

;; Marqueurs qui encadrent le corps du PV dans la reponse de l'agent.  Ils
;; permettent d'ignorer tout ce que la CLI ecrit autour (en-tete, bilan) et,
;; si une CLI reprend le prompt dans sa sortie, de ne garder que la reponse :
;; on lit la DERNIERE paire de marqueurs.
(defconst metal-secretaire--marqueur-debut "===PV-DEBUT===")
(defconst metal-secretaire--marqueur-fin "===PV-FIN===")

(defun metal-secretaire--prompt-pv (titre odj-texte verbatim-texte
                                         &optional presents absents secretaire)
  "Construit le prompt de redaction du PV, selon la forme des PV de l'Unite.
PRESENTS et ABSENTS sont des listes de noms complets ; SECRETAIRE est le
nom de la personne secretaire de seance, s'il est connu."
  (concat
   "Tu es secrétaire d'une assemblée départementale universitaire. "
   "À partir du verbatim horodaté ci-dessous et de l'ordre du jour fourni, "
   "rédige le corps du procès-verbal en français, au format Org-mode, "
   "en suivant EXACTEMENT la forme habituelle des procès-verbaux de l'Unité "
   "décrite ci-dessous.\n\n"
   "Séance : " titre "\n"
   "Membres présents : " (if presents (string-join presents ", ") "[liste non fournie]") "\n"
   "Membres absents ou excusés : " (if absents (string-join absents ", ") "[liste non fournie]") "\n"
   "Secrétaire de séance : " (or secretaire "[non indiqué]") "\n\n"
   "FORME DU PROCÈS-VERBAL :\n"
   "- Un sous-titre de niveau 2 (**) par point de l'ordre du jour, avec le numéro et l'intitulé "
   "exacts de l'ordre du jour.  Les sous-points (4.1, a), b)…) sont des sous-titres de niveau 3 (***).\n"
   "- Sous chaque titre : une synthèse en prose, au présent de l'indicatif, en phrases complètes, "
   "formelle et concise.  Une courte liste à tirets est permise seulement pour énumérer les éléments "
   "d'une présentation.\n"
   "- Désigne les membres par l'initiale du prénom suivie du nom : « K. Hummel », "
   "et pour un prénom composé « J.-P. Roy ».  Appuie-toi sur la liste des membres présents "
   "pour l'orthographe des noms.  Une personne externe est présentée à sa première mention "
   "par « M. » ou « Mme » suivi du prénom et du nom (« M. Marc Desrochers »), puis par "
   "« M. Desrochers ».\n"
   "- N'utilise JAMAIS les étiquettes « Intervenant N » du verbatim : identifie la personne par "
   "le contexte (noms prononcés, rôle) ; si c'est impossible, écris « [nom à préciser] ».\n"
   "- Point 1 (désignation du ou de la secrétaire) : « X accepte d'être la secrétaire de "
   "l'Assemblée. » (ou « le secrétaire »).\n"
   "- Propositions et votes, avec ces formules : « L'ordre du jour est proposé par X et appuyé "
   "par Y.  L'ordre du jour est adopté sans opposition. » ; « Le projet … est proposé par X et "
   "appuyé par Y.  Le projet est adopté sans opposition. » ; selon le cas « adopté à "
   "l'unanimité », « adopté sur division » ou le décompte des voix.  Pour une élection : "
   "« X est nominé et élu sans opposition. »  Une décision brève peut s'écrire « Adopté sans "
   "opposition pour une durée du … au … ».\n"
   "- Une correction demandée à un procès-verbal antérieur est mentionnée avant son adoption "
   "(« X souligne que … Le procès-verbal corrigé est proposé par … »).\n"
   "- Les questions posées et les réponses données sont rapportées en style indirect "
   "(« X demande à Y … ; Y n'a pas la réponse mais va la fournir. »).\n"
   "- Un point tenu à huis clos ne comporte que son titre suivi de « (huis clos) », sans aucun contenu.\n"
   "- Si les questions diverses sont sans objet : « Aucune. »\n"
   "- Termine par le sous-titre « ** Levée de l'assemblée » : « X propose la levée de "
   "l'Assemblée, appuyé par Y.  La séance est levée à HH h MM. »\n"
   "- Ne produis NI l'en-tête, NI la liste des présences, NI la signature : ils sont ajoutés "
   "automatiquement.  Ne produis pas de titre de niveau 1.  Pas de section « Mandats confiés ».\n\n"
   "EXACTITUDE :\n"
   "- N'invente jamais de nom, de chiffre, d'heure ni de décision.  Si le verbatim est ambigu ou "
   "visiblement mal transcrit, écris « [à préciser] » à l'endroit concerné.\n"
   "- Un point de l'ordre du jour absent du verbatim (enregistrement incomplet) reçoit la mention "
   "« [à préciser — point non capté par l'enregistrement] ».\n"
   "- N'écris aucun fichier et n'exécute rien : retourne seulement le texte.\n\n"
   "FORMAT DE LA RÉPONSE :\n"
   "Encadre le corps du PV entre les deux marqueurs suivants, seuls sur leur ligne, "
   "et n'écris rien en dehors :\n"
   metal-secretaire--marqueur-debut "\n(corps du PV ici)\n" metal-secretaire--marqueur-fin "\n\n"
   "=== ORDRE DU JOUR ===\n" odj-texte "\n\n"
   "=== VERBATIM ===\n" verbatim-texte "\n\n"
   "=== FIN DES DONNÉES ===\n"))

(defun metal-secretaire--extraire-pv (raw)
  "Corps du PV entre la DERNIERE paire de marqueurs de RAW, ou nil."
  (when (stringp raw)
    (let ((d nil) (pos 0))
      (while (setq pos (string-search metal-secretaire--marqueur-debut raw pos))
        (setq d pos
              pos (+ pos (length metal-secretaire--marqueur-debut))))
      (when d
        (let* ((apres (+ d (length metal-secretaire--marqueur-debut)))
               (f (string-search metal-secretaire--marqueur-fin raw apres))
               (corps (and f (string-trim (substring raw apres f)))))
          (unless (or (null corps)
                      (string-empty-p corps)
                      (string= corps "(corps du PV ici)"))
            ;; Retirer une enveloppe ``` eventuelle ajoutee par l'agent.
            (when (string-prefix-p "```" corps)
              (setq corps (string-trim
                           (replace-regexp-in-string
                            "\\````[^\n]*\n\\|\n```\\'" "" corps))))
            (concat corps "\n")))))))

(defun metal-secretaire--agent-pv ()
  "Identifiant de l'agent qui redige le PV (symbole), ou nil."
  (let ((a metal-secretaire-agent-pv))
    (cond ((null a) (and (boundp 'metal-agent-provider) metal-agent-provider))
          ((stringp a) (intern a))   ; ancienne valeur \"claude\" en chaine
          (t a))))

;;;###autoload
(defun metal-secretaire-rediger-pv ()
  "Genere le PV a partir de l'ordre du jour et du verbatim du .sec courant.
La requete passe par le moteur d'agents de MetalEmacs (`metal-agent'),
avec l'agent `metal-secretaire-agent-pv' (par defaut l'agent actif).  Le
resultat est insere sous une section « Procès-verbal » placee juste apres
la section ordre du jour ; un PV existant est remplace."
  (interactive)
  (metal-secretaire--assert-sec)
  (unless (require 'metal-agent nil t)
    (user-error "Module metal-agent introuvable : le PV ne peut pas être rédigé"))
  (let ((verbatim-region (metal-secretaire--region-section
                          metal-secretaire-titre-verbatim))
        (agent (metal-secretaire--agent-pv)))
    (unless verbatim-region
      (user-error "Aucune section « %s » : transcrivez d'abord la séance"
                  metal-secretaire-titre-verbatim))
    (unless agent
      (user-error "Aucun agent IA sélectionné — voir l'Assistant (M-x metal-deps-afficher-etat)"))
    (when (and metal-agent--process-courant
               (process-live-p metal-agent--process-courant))
      (user-error "Une requête agent est déjà en cours ; attendez sa fin"))
    (when (and (metal-secretaire--region-section metal-secretaire-titre-pv)
               (not (y-or-n-p "Un procès-verbal existe déjà. Le remplacer ? ")))
      (user-error "Rédaction annulée"))
    (let* ((titre (metal-secretaire--titre-document))
           (odj-texte (metal-secretaire--texte-ordre-du-jour))
           (verbatim-texte (buffer-substring-no-properties
                            (car verbatim-region) (cdr verbatim-region)))
           (prompt (metal-secretaire--prompt-pv
                    titre odj-texte verbatim-texte
                    (metal-secretaire--liste-mot-cle "PRESENTS")
                    (metal-secretaire--liste-mot-cle "ABSENTS")
                    (metal-secretaire--mot-cle "SECRETAIRE")))
           (entete (metal-secretaire--entete-pv))
           (signature (metal-secretaire--signature-pv))
           (cible (current-buffer))
           (metal-agent-provider agent)
           (metal-agent-timeout (max metal-agent-timeout
                                     metal-secretaire-delai-pv)))
      (unless (metal-agent-disponible-p)
        (user-error "Agent « %s » introuvable — voir l'Assistant MetalEmacs" agent))
      ;; Un agent qui recoit son prompt en argument (agy) est limite par la
      ;; longueur de la ligne de commande sous Windows.
      (when (and (eq system-type 'windows-nt)
                 (not (metal-agent--current-prompt-via-stdin-p))
                 (> (length prompt) 30000))
        (user-error "Verbatim trop long pour %s sous Windows : choisissez Claude ou ChatGPT"
                    (metal-agent--current-label)))
      ;; Le tampon .sec sert de source : dossier de travail et, pour les
      ;; agents isoles, fichier copie dans le dossier temporaire.
      (setq metal-agent--source-buffer cible)
      (metal-agent--run-codex
       prompt
       (format "procès-verbal — %s" titre)
       (lambda (code raw)
         (let ((corps (and (= code 0) (metal-secretaire--extraire-pv raw)))
               (sortie (let ((metal-agent-provider agent))
                         (metal-agent--current-buffer-name))))
           (cond
            ((and corps (buffer-live-p cible))
             (with-current-buffer cible
               (metal-secretaire--inserer-pv (concat entete corps signature)))
             (message "Procès-verbal inséré dans %s — à relire avant diffusion."
                      (buffer-name cible)))
            ((not (buffer-live-p cible))
             (message "Le .sec a été fermé : PV non inséré (réponse dans %s)." sortie))
            (t
             (when (get-buffer sortie) (display-buffer sortie))
             (message (if (= code 0)
                          "Réponse de l'agent sans PV exploitable — voir %s."
                        "Erreur de l'agent — voir %s.")
                      sortie)))))
       (format "Rédaction du PV (%s)"
               (or (metal-agent--current-label) agent)))
      (message "Rédaction du PV lancée avec %s…"
               (or (metal-agent--current-label) agent)))))

(defun metal-secretaire--inserer-pv (corps)
  "Insere CORPS comme section « Proces-verbal » apres l'ordre du jour."
  (let* ((odj (metal-secretaire--region-section
               metal-secretaire-titre-ordre-du-jour))
         (pv-existant (metal-secretaire--region-section
                       metal-secretaire-titre-pv))
         (bloc (format "* %s\n%s%s"
                       metal-secretaire-titre-pv
                       corps
                       (if (string-suffix-p "\n" corps) "" "\n"))))
    (save-excursion
      (cond
       (pv-existant
        (delete-region (car pv-existant) (cdr pv-existant))
        (goto-char (car pv-existant))
        (insert bloc "\n"))
       (odj
        (goto-char (cdr odj))
        (insert bloc "\n"))
       (t
        (goto-char (point-min))
        (forward-line 0)
        (insert bloc "\n"))))
    (when buffer-file-name (save-buffer))))

;;;; ------------------------------------------------------------------
;;;; PDF du proces-verbal (Quarto + LuaLaTeX), forme des PV de l'Unite
;;;; ------------------------------------------------------------------
;;
;; La section « Procès-verbal » du .sec, une fois revisee, est convertie
;; d'Org en Markdown (`quarto pandoc'), puis rendue en PDF par `quarto
;; render' dans un dossier temporaire (a l'abri des _quarto.yml et
;; _metadata.yml des dossiers de cours).  Mise en page : lettre US, Times
;; 12 pt, logo en haut a gauche de chaque page, reference a droite, titre
;; centre en gras souligne, points numerotes en retrait negatif.  Le PDF
;; est depose a cote du .sec sous le nom BASE-pv.pdf.

(defcustom metal-secretaire-noms-logo-pv '("logo-pv.png" "logo-pv.jpg" "logo-pv.pdf")
  "Noms du logo cherche dans le dossier du .sec et ses parents (#+LOGO: prime)."
  :type '(repeat string)
  :group 'metal-secretaire)

(defcustom metal-secretaire-police-pv
  (if (memq system-type '(darwin windows-nt)) "Times New Roman" "TeX Gyre Termes")
  "Police du PDF du proces-verbal (nom systeme, via fontspec).
Times New Roman sous macOS et Windows ; ailleurs, son clone libre."
  :type 'string
  :group 'metal-secretaire)

(defconst metal-secretaire--tampon-pdf "*Secrétaire — PDF*")

(defconst metal-secretaire--filtre-pv-lua
  "-- Points du PV : « 7. Titre » -> \\pvpoint{7.}{Titre} (numero en retrait).
function Header(h)
  if not FORMAT:match('latex') then return nil end
  local num = ''
  local c = h.content
  if #c >= 2 and c[1].t == 'Str' and c[2].t == 'Space'
     and c[1].text:match('^%d[%d%.]*[%.%)]?$') or
     (#c >= 2 and c[1].t == 'Str' and c[2].t == 'Space'
      and c[1].text:match('^%a%)$')) then
    num = c[1].text
    local reste = pandoc.List({})
    for i = 3, #c do reste:insert(c[i]) end
    c = reste
  end
  local cmd = h.level == 1 and '\\\\pvpoint' or '\\\\pvsouspoint'
  local out = pandoc.List({pandoc.RawInline('latex', cmd .. '{' .. num .. '}{')})
  out:extend(c)
  out:insert(pandoc.RawInline('latex', '}'))
  return pandoc.Plain(out)
end
"
  "Filtre Lua qui met en forme les points numerotes du PV.")

(defun metal-secretaire--entete-tex-pv (logo)
  "Preambule LaTeX du PV ; LOGO est le nom du fichier logo (ou nil)."
  (concat
   "\\usepackage{needspace}\n"
   "\\newcommand{\\pvpoint}[2]{\\par\\Needspace{4\\baselineskip}\\addvspace{1.4ex}"
   "\\noindent\\llap{\\makebox[0.75cm][l]{\\bfseries #1}}{\\bfseries #2}\\par\\nopagebreak\\smallskip}\n"
   "\\newcommand{\\pvsouspoint}[2]{\\par\\Needspace{3\\baselineskip}\\addvspace{1ex}"
   "\\noindent{\\bfseries #1\\ifx&#1&\\else~\\fi #2}\\par\\nopagebreak\\smallskip}\n"
   "\\AtBeginDocument{\\pagestyle{empty}\\thispagestyle{empty}}\n"
   (if logo
       (concat
        "\\usepackage{eso-pic}\n"
        "\\AddToShipoutPictureBG{\\AtPageUpperLeft{\\put(\\LenToUnit{1.75cm},\\LenToUnit{-2.75cm})"
        "{\\includegraphics[width=6.6cm]{" logo "}}}}\n")
     "")))

(defun metal-secretaire--latex-echapper (texte)
  "Echapper les caracteres speciaux LaTeX de TEXTE."
  (replace-regexp-in-string
   "[\\\\{}$&#^_%~]"
   (lambda (c)
     (pcase c
       ("\\" "\\textbackslash{}") ("~" "\\textasciitilde{}")
       ("^" "\\textasciicircum{}") (_ (concat "\\" c))))
   texte t t))

(defun metal-secretaire--date-heure-longue ()
  "« 29 juin 2026 à 13h00 » d'apres #+DATE:, ou nil."
  (let ((jour (metal-secretaire--date-longue))
        (d (metal-secretaire--mot-cle "DATE")))
    (when jour
      (if (and d (string-match "\\([0-9]\\{1,2\\}\\):\\([0-9]\\{2\\}\\)" d))
          (format "%s à %dh%s" jour (string-to-number (match-string 1 d))
                  (match-string 2 d))
        jour))))

(defun metal-secretaire--reference-pv ()
  "Reference du PV : #+REFERENCE:, sinon tiree du titre (« ULLT (26) 365 »)."
  (or (metal-secretaire--mot-cle "REFERENCE")
      (let ((titre (metal-secretaire--titre-document))
            (case-fold-search nil))
        (and (string-match "[[:upper:]]\\{2,\\} ([0-9]+) [0-9]+" titre)
             (match-string 0 titre)))))

(defun metal-secretaire--logo-pv ()
  "Fichier logo du PV : #+LOGO:, sinon un des `metal-secretaire-noms-logo-pv'."
  (let ((dossier (file-name-directory buffer-file-name))
        (explicite (metal-secretaire--mot-cle "LOGO")))
    (if explicite
        (let ((f (expand-file-name explicite dossier)))
          (unless (file-readable-p f) (user-error "#+LOGO: fichier illisible : %s" f))
          f)
      (seq-some (lambda (nom)
                  (let ((racine (locate-dominating-file dossier nom)))
                    (and racine (expand-file-name nom racine))))
                metal-secretaire-noms-logo-pv))))

(defun metal-secretaire--format-image (fichier)
  "Extension reelle de l'image FICHIER (.png, .jpg, .pdf ou .webp), ou nil.
Lue dans les premiers octets : un fichier telecharge peut porter une
extension qui ne correspond pas a son contenu."
  (let ((debut (with-temp-buffer
                 (set-buffer-multibyte nil)
                 (insert-file-contents-literally fichier nil 0 12)
                 (buffer-string))))
    (cond ((string-prefix-p "\x89PNG" debut) ".png")
          ((string-prefix-p "\xff\xd8\xff" debut) ".jpg")
          ((string-prefix-p "%PDF" debut) ".pdf")
          ((and (string-prefix-p "RIFF" debut)
                (string= (substring debut 8 (min 12 (length debut))) "WEBP"))
           ".webp"))))

(defun metal-secretaire--convertir-en-png (source cible)
  "Convertir l'image SOURCE (WebP…) en PNG CIBLE ; non nil si reussi.
Outils essayes : sips (macOS), magick (ImageMagick), ffmpeg."
  (seq-some
   (lambda (cmd)
     (and (executable-find (car cmd))
          (eq 0 (apply #'call-process (car cmd) nil nil nil (cdr cmd)))
          (file-exists-p cible)))
   (list (list "sips" "-s" "format" "png" source "--out" cible)
         (list "magick" source cible)
         (list "ffmpeg" "-y" "-loglevel" "error" "-i" source cible))))

(defun metal-secretaire--corps-pv-org ()
  "Corps Org de la section Proces-verbal, titres remontes d'un niveau."
  (let ((region (metal-secretaire--region-section metal-secretaire-titre-pv)))
    (unless region
      (user-error "Aucune section « %s » dans ce .sec" metal-secretaire-titre-pv))
    (let ((texte (buffer-substring-no-properties (car region) (cdr region))))
      ;; Retirer la ligne « * Procès-verbal », puis remonter les titres.
      (setq texte (substring texte (min (length texte)
                                        (1+ (or (string-search "\n" texte)
                                                (length texte))))))
      (replace-regexp-in-string "^\\*\\(\\*+\\)[ \t]" "\\1 " texte t))))

(defun metal-secretaire--qmd-pv (corps-md)
  "Document Quarto du PV autour de CORPS-MD (Markdown)."
  (let ((ref (metal-secretaire--reference-pv))
        (titre (metal-secretaire--titre-document))
        (date (metal-secretaire--date-heure-longue)))
    (concat
     "---\n"
     "format:\n"
     "  pdf:\n"
     "    pdf-engine: lualatex\n"
     "    documentclass: article\n"
     "    papersize: letter\n"
     "    fontsize: 12pt\n"
     (format "    mainfont: \"%s\"\n" metal-secretaire-police-pv)
     "    linestretch: 1.1\n"
     "    lang: fr-CA\n"
     "    geometry:\n"
     "      - top=3.1cm\n      - bottom=2cm\n      - left=3.1cm\n      - right=1.9cm\n"
     "    include-in-header: entete.tex\n"
     "    filters: [pv.lua]\n"
     "---\n\n"
     "```{=latex}\n"
     (if ref (format "\\begin{flushright}%s\\end{flushright}\n"
                     (metal-secretaire--latex-echapper ref))
       "")
     "\\vspace*{1.5em}\n\\begin{center}\\bfseries\n"
     "\\underline{" (metal-secretaire--latex-echapper titre) "}\\\\\n"
     (if date (concat "\\underline{" (metal-secretaire--latex-echapper date) "}\\\\\n") "")
     "\\underline{Procès-verbal}\n\\end{center}\n\\vspace{2em}\n"
     "```\n\n"
     corps-md "\n")))

;;;###autoload
(defun metal-secretaire-produire-pdf ()
  "Produire le PDF du proces-verbal du .sec courant (BASE-pv.pdf).
La section « Procès-verbal » est mise en forme selon les PV de l'Unite :
logo (fichier logo-pv.png pres du .sec, ou #+LOGO:), reference
(#+REFERENCE:, sinon tiree du titre), titre, date et heure (#+DATE:)."
  (interactive)
  (metal-secretaire--assert-sec)
  (unless (executable-find "quarto")
    (user-error "Quarto introuvable : voir l'Assistant MetalEmacs"))
  (when (buffer-modified-p) (save-buffer))
  (let ((logo (metal-secretaire--logo-pv)))
    (when (and logo (not (metal-secretaire--format-image logo)))
      (user-error "Logo illisible (ni PNG, ni JPEG, ni PDF, ni WebP) : %s" logo)))
  (let* ((corps-org (metal-secretaire--corps-pv-org))
         (logo (metal-secretaire--logo-pv))
         (format-logo (and logo (metal-secretaire--format-image logo)))
         ;; LaTeX ne lit pas le WebP : il sera converti en PNG.
         (nom-logo (and logo (concat "logo" (if (equal format-logo ".webp")
                                                 ".png"
                                               format-logo))))
         (dossier (make-temp-file "metal-pv-" t))
         (pdf-final (expand-file-name
                     (concat (file-name-base buffer-file-name) "-pv.pdf")
                     (file-name-directory buffer-file-name)))
         (tampon (get-buffer-create metal-secretaire--tampon-pdf))
         (coding-system-for-write 'utf-8)
         (coding-system-for-read 'utf-8)
         (default-directory (file-name-as-directory dossier)))
    (when logo
      (if (equal format-logo ".webp")
          (unless (metal-secretaire--convertir-en-png
                   logo (expand-file-name nom-logo dossier))
            (user-error "Logo WebP : conversion en PNG impossible (sips, magick ou ffmpeg requis)"))
        (copy-file logo (expand-file-name nom-logo dossier) t)))
    (with-temp-file "pv.org"
      (insert "#+OPTIONS: ^:{}\n\n" corps-org))
    (with-temp-file "entete.tex" (insert (metal-secretaire--entete-tex-pv nom-logo)))
    (with-temp-file "pv.lua" (insert metal-secretaire--filtre-pv-lua))
    (with-current-buffer tampon
      (let ((inhibit-read-only t)) (erase-buffer)))
    ;; Org -> Markdown, par le pandoc embarque dans Quarto.
    (unless (eq 0 (call-process "quarto" nil tampon nil
                                "pandoc" "pv.org" "-f" "org"
                                "-t" "markdown-smart" "--wrap=none" "-o" "corps.md"))
      (display-buffer tampon)
      (user-error "Conversion Org → Markdown impossible — voir %s"
                  metal-secretaire--tampon-pdf))
    ;; Construire le qmd DANS le tampon .sec (titre, date, reference).
    (let ((qmd (metal-secretaire--qmd-pv
                (with-temp-buffer
                  (insert-file-contents "corps.md")
                  (buffer-string)))))
      (with-temp-file "pv.qmd" (insert qmd)))
    (message "Production du PDF du procès-verbal…")
    (make-process
     :name "metal-secretaire-pdf"
     :buffer tampon
     :command '("quarto" "render" "pv.qmd" "--to" "pdf")
     :sentinel
     (lambda (proc _evenement)
       (when (memq (process-status proc) '(exit signal))
         (let ((pdf (expand-file-name "pv.pdf" dossier)))
           (if (and (zerop (process-exit-status proc)) (file-exists-p pdf))
               (progn
                 (copy-file pdf pdf-final t)
                 (ignore-errors (delete-directory dossier t))
                 ;; Recharger un PDF deja ouvert, sinon l'ouvrir.
                 (let ((ouvert (find-buffer-visiting pdf-final)))
                   (if ouvert
                       (with-current-buffer ouvert (revert-buffer t t))
                     (find-file-other-window pdf-final)))
                 (message "PDF du procès-verbal : %s"
                          (abbreviate-file-name pdf-final)))
             (display-buffer tampon)
             (message "Échec de la production du PDF — voir %s (fichiers : %s)"
                      metal-secretaire--tampon-pdf dossier))))))))

;;;; ------------------------------------------------------------------
;;;; Re-etiquetage des intervenants
;;;; ------------------------------------------------------------------

(defun metal-secretaire--renommer (ancien nouveau)
  "Remplacer ANCIEN par NOUVEAU dans tout le buffer courant ; renvoie le nombre.
Le remplacement porte sur des mots entiers : « Intervenant 1 » ne touche
pas « Intervenant 10 »."
  (let* ((mot (lambda (c) (and c (memq (char-syntax c) '(?w ?_)))))
         (re (concat (if (funcall mot (aref ancien 0)) "\\b" "")
                     (regexp-quote ancien)
                     (if (funcall mot (aref ancien (1- (length ancien)))) "\\b" "")))
         (n 0)
         (case-fold-search nil))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward re nil t)
        (replace-match nouveau t t)
        (setq n (1+ n))))
    n))

;;;###autoload
(defun metal-secretaire-renommer-intervenant (ancien nouveau)
  "Remplace toutes les occurrences d'ANCIEN par NOUVEAU dans le buffer."
  (interactive
   (list (read-string "Etiquette a remplacer (ex. Intervenant 1) : "
                      "Intervenant ")
         (read-string "Nouveau nom : ")))
  (when (string-empty-p (string-trim ancien))
    (user-error "Etiquette source vide"))
  (message "%d occurrence(s) de « %s » remplacee(s) par « %s »"
           (metal-secretaire--renommer ancien nouveau) ancien nouveau))

;;;; ------------------------------------------------------------------
;;;; Liste des intervenants, avec extraits a ecouter
;;;; ------------------------------------------------------------------
;;
;; Chaque etiquette du verbatim (« Intervenant 3 », ou un nom deja donne)
;; est listee avec quelques extraits : les tours de parole les plus longs,
;; ou la voix s'entend le mieux.  ▶ joue l'extrait avec ffplay (ffmpeg) ou
;; mpv, a partir du debut du tour de parole (voir
;; `metal-secretaire-extrait-avance' pour commencer un peu avant).

(defcustom metal-secretaire-extrait-avance 0
  "Secondes ecoutees avant le debut d'un tour de parole (0 : aucune)."
  :type 'integer
  :group 'metal-secretaire)

(defcustom metal-secretaire-extrait-duree 10
  "Secondes ecoutees a partir du debut du tour de parole."
  :type 'integer
  :group 'metal-secretaire)

(defcustom metal-secretaire-extraits-par-intervenant 3
  "Nombre d'extraits proposes pour chaque intervenant."
  :type 'integer
  :group 'metal-secretaire)

(defconst metal-secretaire--tampon-intervenants "*Secrétaire — intervenants*")

(defvar metal-secretaire--lecture nil
  "Processus de lecture audio en cours, ou nil.")

(defvar-local metal-secretaire--intervenants-source nil
  "Buffer .sec decrit par le tampon des intervenants.")

(defun metal-secretaire--secondes (horodatage)
  "Convertir « HH:MM:SS » en secondes."
  (let ((p (mapcar #'string-to-number (split-string horodatage ":"))))
    (+ (* 3600 (nth 0 p)) (* 60 (nth 1 p)) (nth 2 p))))

(defun metal-secretaire--tours-de-parole ()
  "Liste (ETIQUETTE SECONDES HORODATAGE TEXTE) des tours du verbatim courant."
  (let ((region (metal-secretaire--region-section metal-secretaire-titre-verbatim))
        (tours '()))
    (when region
      (save-excursion
        (goto-char (car region))
        (while (re-search-forward
                "^\\*\\*[ \t]+\\[\\([0-9]+:[0-9]+:[0-9]+\\)\\][ \t]+\\(.+?\\)[ \t]*$"
                (cdr region) t)
          (let* ((hd (match-string-no-properties 1))
                 (etiquette (match-string-no-properties 2))
                 (debut (1+ (line-end-position)))
                 (fin (save-excursion
                        (if (re-search-forward "^\\*" (cdr region) t)
                            (line-beginning-position)
                          (cdr region)))))
            (push (list etiquette (metal-secretaire--secondes hd) hd
                        (string-trim (buffer-substring-no-properties
                                      (min debut fin) fin)))
                  tours)))))
    (nreverse tours)))

(defun metal-secretaire--audio-de-la-seance ()
  "Fichier audio de la seance : #+AUDIO: s'il existe, sinon choisi dans le dossier."
  (let ((a (metal-secretaire--mot-cle "AUDIO")))
    (or (and a
             (let ((f (expand-file-name a (file-name-directory buffer-file-name))))
               (and (file-readable-p f) f)))
        (metal-secretaire--trouver-audio))))

(defun metal-secretaire--commande-lecture (audio debut duree)
  "Commande de lecture de AUDIO de DEBUT a DEBUT+DUREE secondes, ou nil."
  (cond
   ((executable-find "ffplay")
    (list "ffplay" "-nodisp" "-autoexit" "-loglevel" "quiet"
          "-ss" (number-to-string debut) "-t" (number-to-string duree) audio))
   ((executable-find "mpv")
    (list "mpv" "--no-video" "--really-quiet"
          (format "--start=%d" debut) (format "--length=%d" duree) audio))))

(defun metal-secretaire-arreter-lecture ()
  "Arreter l'extrait en cours d'ecoute."
  (interactive)
  (when (process-live-p metal-secretaire--lecture)
    (delete-process metal-secretaire--lecture))
  (setq metal-secretaire--lecture nil))

(defun metal-secretaire--ecouter (audio secondes)
  "Ecouter AUDIO autour de SECONDES (avance comprise)."
  (let* ((debut (max 0 (- secondes metal-secretaire-extrait-avance)))
         (duree (+ (- secondes debut) metal-secretaire-extrait-duree))
         (cmd (metal-secretaire--commande-lecture audio debut duree)))
    (unless cmd
      (user-error "Lecteur introuvable : installez ffmpeg (macOS : brew install ffmpeg ; Windows : scoop install ffmpeg)"))
    (metal-secretaire-arreter-lecture)
    (setq metal-secretaire--lecture
          (make-process :name "metal-secretaire-lecture" :command cmd
                        :noquery t :connection-type 'pipe))
    (message "Écoute à partir de %s (s : arrêter)"
             (format-seconds "%.2h:%.2m:%.2s" debut))))

(defun metal-secretaire--extraits (tours n)
  "Les N tours les plus longs de TOURS, remis dans l'ordre chronologique."
  (sort (seq-take (sort (copy-sequence tours)
                        (lambda (a b) (> (length (nth 3 a)) (length (nth 3 b)))))
                  n)
        (lambda (a b) (< (nth 1 a) (nth 1 b)))))

(defvar metal-secretaire-intervenants-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map special-mode-map)
    (define-key map (kbd "s") #'metal-secretaire-arreter-lecture)
    (define-key map (kbd "g") #'metal-secretaire-intervenants-rafraichir)
    (define-key map (kbd "TAB") #'forward-button)
    (define-key map (kbd "<backtab>") #'backward-button)
    map)
  "Touches du tampon des intervenants.")

(define-derived-mode metal-secretaire-intervenants-mode special-mode
  "Secrétaire-Intervenants"
  "Liste des intervenants du verbatim, avec extraits a ecouter.
\\{metal-secretaire-intervenants-mode-map}"
  (setq-local truncate-lines t)
  (setq-local header-line-format
              (propertize " Intervenants — ▶ écouter · [Nommer] · s : arrêter · g : actualiser · q : fermer"
                          'face '(:weight bold))))

(defun metal-secretaire--nommer-depuis-liste (etiquette)
  "Demander un nom pour ETIQUETTE et le remplacer dans le .sec source."
  (let* ((source metal-secretaire--intervenants-source)
         (noms (with-current-buffer source
                 (delete-dups
                  (append (metal-secretaire--liste-mot-cle "PRESENTS")
                          (let ((s (metal-secretaire--mot-cle "SECRETAIRE")))
                            (and s (list s)))))))
         (nom (string-trim (completing-read
                            (format "Nom pour « %s » : " etiquette) noms))))
    (unless (string-empty-p nom)
      (let ((n (with-current-buffer source
                 (prog1 (metal-secretaire--renommer etiquette nom)
                   (when buffer-file-name (save-buffer))))))
        (message "« %s » → « %s » (%d occurrence(s))" etiquette nom n)
        (metal-secretaire-intervenants-rafraichir)))))

(defun metal-secretaire-intervenants-rafraichir ()
  "Redessiner la liste des intervenants."
  (interactive)
  (let* ((buf (get-buffer metal-secretaire--tampon-intervenants))
         (source (and buf (buffer-local-value
                           'metal-secretaire--intervenants-source buf))))
    (when (buffer-live-p source)
      (let* ((tours (with-current-buffer source (metal-secretaire--tours-de-parole)))
             (audio (with-current-buffer source (metal-secretaire--audio-de-la-seance)))
             (etiquettes (delete-dups (mapcar #'car tours))))
        (with-current-buffer buf
          (let ((inhibit-read-only t)
                (ligne (line-number-at-pos)))
            (erase-buffer)
            (insert (format "Audio : %s\n"
                            (if audio (file-name-nondirectory audio) "aucun")))
            (dolist (et etiquettes)
              (let ((siens (seq-filter (lambda (tr) (equal (car tr) et)) tours))
                    (etiquette et))
                (insert "\n" (propertize et 'face '(:weight bold :height 1.1))
                        (format "   %d tour(s) de parole   " (length siens)))
                (insert-button "[Nommer]"
                               'action (lambda (_b)
                                         (metal-secretaire--nommer-depuis-liste etiquette))
                               'follow-link t
                               'help-echo "Remplacer cette étiquette par un nom dans tout le .sec")
                (insert "\n")
                (dolist (tr (metal-secretaire--extraits
                             siens metal-secretaire-extraits-par-intervenant))
                  (let ((sec (nth 1 tr))
                        (texte (replace-regexp-in-string "[\n\t]+" " " (nth 3 tr))))
                    (insert "  ")
                    (if audio
                        (insert-button "▶"
                                       'action (lambda (_b)
                                                 (metal-secretaire--ecouter audio sec))
                                       'follow-link t
                                       'help-echo "Écouter cet extrait")
                      (insert " "))
                    (insert (format " %s  « %s »\n" (nth 2 tr)
                                    (truncate-string-to-width texte 90 nil nil "…")))))))
            (goto-char (point-min))
            (forward-line (1- ligne))))))))

;;;###autoload
(defun metal-secretaire-intervenants ()
  "Lister les intervenants du verbatim, avec extraits a ecouter et a nommer."
  (interactive)
  (metal-secretaire--assert-sec)
  (unless (metal-secretaire--region-section metal-secretaire-titre-verbatim)
    (user-error "Aucune section « %s » : transcrivez d'abord la séance"
                metal-secretaire-titre-verbatim))
  (let ((source (current-buffer))
        (buf (get-buffer-create metal-secretaire--tampon-intervenants)))
    (with-current-buffer buf
      (metal-secretaire-intervenants-mode)
      (setq metal-secretaire--intervenants-source source)
      (add-hook 'kill-buffer-hook #'metal-secretaire-arreter-lecture nil t))
    (metal-secretaire-intervenants-rafraichir)
    (pop-to-buffer buf)))

;;;; ------------------------------------------------------------------
;;;; Barre d'outils : boutons du secretaire dans la barre de l'agent
;;;; ------------------------------------------------------------------
;;
;; Dans un .sec, il n'y a plus de bouton propre au secretaire : le bouton
;; Agent 👤 de la barre Org deplie la barre de l'agent, ou metal-agent
;; insere, juste apres 👤, le menu « Secrétaire ▼ » de la seance, suivi
;; des boutons habituels de l'agent.  Le lien passe par
;; `metal-agent-segments-par-document', ou ce module s'inscrit.

(defvar metal-agent-segments-par-document)
(declare-function metal-agent-toggle-active "metal-agent" ())

(defun metal-secretaire--bouton (icon tooltip command)
  "Bouton de barre via la primitive publique `metal-toolbar-button'.
Memes emplacements de clic que les boutons de metal-agent."
  (metal-toolbar-button
   (metal-toolbar-emoji icon) tooltip command
   '(header-line mode-line nil-event)))

(defun metal-secretaire--menu-carte ()
  "Carte du menu Secrétaire (construite a chaque ouverture)."
  (let ((carte (make-sparse-keymap "Secrétaire"))
        (entrees
         (append
          '(("Importer l'ordre du jour…" . metal-secretaire-creer-depuis-odj)
            ("Remplir les présences" . metal-secretaire-remplir-presences)
            ("Ouvrir la liste de présence" . metal-secretaire-ouvrir-presences)
            ("Réinitialiser la liste de présence" . metal-presence-reinitialiser)
            ("--")
            ("Ouvrir l'enregistreur" . metal-secretaire-enregistrer)
            ("Transcrire l'audio" . metal-secretaire-transcrire)
            ("Nommer les intervenants…" . metal-secretaire-intervenants)
            ("Rédiger le procès-verbal" . metal-secretaire-rediger-pv)
            ("Produire le PDF du procès-verbal" . metal-secretaire-produire-pdf)
            ("--")
            ("Modèle de transcription…" . metal-secretaire-choisir-modele)
            ("Aide" . metal-secretaire-aide))
          (and (process-live-p metal-secretaire--process-courant)
               '(("--")
                 ("Interrompre la transcription" . metal-secretaire-interrompre))))))
    ;; `define-key' empile : on insere a l'envers pour garder l'ordre.
    (let ((i 0))
      (dolist (e (reverse entrees))
        (setq i (1+ i))
        (define-key carte (vector (intern (format "e%d" i)))
                    (if (null (cdr e))
                        '(menu-item "--")
                      `(menu-item ,(car e) ,(cdr e))))))
    carte))

;;;###autoload
(defun metal-secretaire-menu ()
  "Ouvrir le menu Secrétaire (importer, transcrire, nommer, rédiger…)."
  (interactive)
  (if (display-popup-menus-p)
      (popup-menu (metal-secretaire--menu-carte)
                  (and (mouse-event-p last-input-event) last-input-event))
    ;; Terminal : choix au minibuffer.
    (let* ((carte (metal-secretaire--menu-carte))
           (choix '()))
      (map-keymap (lambda (_k def)
                    (when (and (consp def) (eq (car def) 'menu-item)
                               (nth 2 def))
                      (push (cons (nth 1 def) (nth 2 def)) choix)))
                  carte)
      (let ((cmd (cdr (assoc (completing-read "Secrétaire : " (nreverse choix) nil t)
                             choix))))
        (when cmd (call-interactively cmd))))))

(defun metal-secretaire-toolbar-segment ()
  "Entree « Secrétaire ▾ » inseree dans la barre de l'agent d'un .sec."
  (concat
   (metal-toolbar-button
    (concat (metal-toolbar-emoji "🗒️" :color metal-secretaire-couleur)
            " Secrétaire "
            (metal-toolbar-char "▼"))
    "Secrétaire : importer l'ordre du jour, transcrire, nommer les intervenants, rédiger le procès-verbal"
    #'metal-secretaire-menu
    '(header-line mode-line nil-event))
   (if (process-live-p metal-secretaire--process-courant)
       (concat "   "
               (metal-secretaire--bouton "❌" "Interrompre la transcription"
                                         #'metal-secretaire-interrompre))
     "")
   " "
   (metal-toolbar-separator)
   "  "))

(defun metal-secretaire-toolbar-buttons ()
  "Ancien segment 🗒️ de la barre Org : desormais vide.
Les boutons de la seance s'affichent dans la barre de l'agent (bouton 👤) ;
cette fonction reste definie pour les appels `metal-toolbar-build'
:secretaire t."
  "")

;;;###autoload
(defun metal-secretaire-toggle-active ()
  "Deplier ou replier la barre de l'agent (comme le bouton 👤)."
  (interactive)
  (if (fboundp 'metal-agent-toggle-active)
      (metal-agent-toggle-active)
    (user-error "Module metal-agent non chargé")))

;; La liste n'existe que dans les versions recentes de metal-agent : avec
;; une version plus ancienne, on ne fait rien plutot que de signaler une erreur.
(with-eval-after-load 'metal-agent
  (when (boundp 'metal-agent-segments-par-document)
    (add-to-list 'metal-agent-segments-par-document
                 '(metal-secretaire--buffer-sec-p
                   . metal-secretaire-toolbar-segment))))

(defun metal-secretaire--rafraichir-toolbar ()
  "Force le rafraichissement des header-lines des buffers .sec."
  (force-mode-line-update t)
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and header-line-format (metal-secretaire--buffer-sec-p))
        (setq header-line-format header-line-format)))))

;;;; ------------------------------------------------------------------
;;;; Association .sec -> org-mode
;;;; ------------------------------------------------------------------
;;
;; Les fichiers .sec ne sont pas un mode derive : ils s'ouvrent en `org-mode'
;; ordinaire (la barre Org, qui greffe le segment secretaire 🗒️ pour les .sec
;; via `metal-org.el', s'affiche alors normalement).  Sans cette ligne, un
;; .sec s'ouvrirait en `fundamental-mode' et n'aurait AUCUNE barre.

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.sec\\'" . org-mode))

(provide 'metal-secretaire)
;;; metal-secretaire.el ends here
