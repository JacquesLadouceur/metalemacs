;;; metal-verification.el --- Rapport de vérification de l'installation -*- lexical-binding: t -*-
;;; -*- coding: utf-8 -*-

;; Author: Jacques Ladouceur
;; Keywords: tools

;;; Commentary:
;;
;; M-x metal-verifier-installation
;;
;; Produit un rapport PDF qui prouve que l'installation de MetalEmacs
;; fonctionne sur le poste de l'étudiant.  L'étudiant le dépose dans la
;; boîte de dépôt du cours ; le professeur corrige l'ensemble des
;; rapports avec le script corriger_installations.py, sans toucher aux
;; ordinateurs.
;;
;; Chaque composante est mise à l'épreuve, et non simplement cherchée :
;;
;;   Miniconda  — conda répond, et le Python de son environnement de base
;;                calcule un jeton à partir de l'IDUL et du code du jour.
;;   Quarto     — rend en PDF (LuaLaTeX) une sonde qui contient un jeton.
;;   Poppler    — pdftotext relit le jeton dans la sonde.
;;   pdf-tools  — paquet Lisp présent, clone épinglé sur le commit visé.
;;   epdfinfo   — serveur accordé au Lisp, et relit le jeton dans la sonde.
;;
;; Sur un Mac antérieur à macOS 14, l'Assistant n'offre ni Poppler ni
;; pdf-tools (doc-view et Ghostscript en tiennent lieu) : ces trois
;; composantes y sont notées « OK sans objet » et comptées comme réussies.
;;
;; Le rapport final est lui-même rendu par Quarto : s'il existe en PDF,
;; c'est que toute la chaîne fonctionne.  Si Quarto échoue, un rapport
;; texte (.txt) est déposé à la place ; il vaut alors 0 pour Quarto.
;;
;; Les jetons tiennent compte du code du jour donné en classe : un
;; rapport d'une autre session ou d'un autre étudiant ne concorde pas.
;; Le calcul est public (dépôt GitHub) ; un faux reste possible, mais
;; il demande plus d'effort que l'installation elle-même.
;;
;; Format du jeton (à garder identique dans corriger_installations.py) :
;;   les 10 premiers caractères hexadécimaux de
;;   SHA-256("SEL:IDUL:CODE"), SEL valant « python » ou « sonde ».

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(declare-function metal-deps--nom-systeme "metal-deps")
(declare-function metal-deps--miniconda-present-p "metal-deps")
(declare-function metal-deps--quarto-present-p "metal-deps")
(declare-function metal-deps--poppler-present-p "metal-deps")
(declare-function metal-deps--pdftotext-msys2 "metal-deps")
(declare-function metal-conda--get-conda-exe "metal-python")
(declare-function metal-conda--envs "metal-python")
(declare-function metal-pdf-serveur--commit-clone "metal-pdf-serveur")
(declare-function metal-pdf-serveur-accorde-p "metal-pdf-serveur")
(declare-function metal-pdf-serveur-etat-ligne "metal-pdf-serveur")
(declare-function metal-pdf-serveur-invalider-etat "metal-pdf-serveur")
(declare-function pdf-info-number-of-pages "pdf-info")
(declare-function pdf-info-gettext "pdf-info")
(declare-function pdf-info-close "pdf-info")
(defvar metal-pdf-commit-attendu)
(defvar metal-pdf-version-attendue)

;;; --- Réglages ------------------------------------------------------------

(defgroup metal-verification nil
  "Rapport de vérification de l'installation de MetalEmacs."
  :group 'tools)

(defcustom metal-verification-environnement "base"
  "Environnement Conda dont le Python est mis à l'épreuve."
  :type 'string
  :group 'metal-verification)

(defcustom metal-verification-dossier-sortie nil
  "Dossier où déposer le rapport.
nil : le dossier Documents s'il existe, sinon le dossier personnel."
  :type '(choice (const :tag "Documents ou dossier personnel" nil) directory)
  :group 'metal-verification)

(defcustom metal-verification-delai 900
  "Délai maximal, en secondes, accordé à chaque rendu Quarto.
Le premier rendu LuaLaTeX d'un poste peut être long (cache des polices,
paquets LaTeX installés à la volée)."
  :type 'integer
  :group 'metal-verification)

(defconst metal-verification-format "1"
  "Version du format du rapport, lue par le script de correction.")

;;; --- État ----------------------------------------------------------------

(defvar metal-verification--lignes nil
  "Lignes du rapport, en ordre inverse : (CLÉ . VALEUR).")

(defvar metal-verification--contexte nil
  "Plist de la vérification en cours : :idul :code :dossier :sonde.")

(defvar metal-verification--processus nil
  "Processus Quarto en cours, s'il y en a un.")

(defvar metal-verification--minuterie nil
  "Minuterie qui interrompt un rendu Quarto trop long.")

(defconst metal-verification--tampon "*Vérification MetalEmacs*")

;;; --- Outils --------------------------------------------------------------

(defun metal-verification--jeton (sel idul code)
  "Jeton de SEL pour IDUL et CODE (voir le commentaire du module)."
  (substring (secure-hash 'sha256
                          (encode-coding-string
                           (format "%s:%s:%s" sel idul code) 'utf-8))
             0 10))

(defun metal-verification--ascii (texte)
  "Remplace dans TEXTE les signes absents des polices à chasse fixe."
  (let ((s (or texte "")))
    (dolist (paire '(("—" . "-") ("–" . "-") ("…" . "...")
                     ("’" . "'") ("«" . "\"") ("»" . "\"")
                     ("\n" . " ") ("\r" . "")))
      (setq s (string-replace (car paire) (cdr paire) s)))
    ;; Tout ce qui dépasse le Latin-1 disparaît (emoji, flèches...).
    (replace-regexp-in-string "[^\u0000-\u00ff]" "" s)))

(defun metal-verification--noter (cle valeur)
  "Ajoute la ligne CLÉ : VALEUR au rapport."
  (push (cons cle (metal-verification--ascii valeur))
        metal-verification--lignes))

(defun metal-verification--statut (cle ok detail)
  "Ajoute la ligne CLÉ avec le statut OK ou ECHEC selon OK, puis DETAIL."
  (metal-verification--noter
   cle (concat (if ok "OK" "ECHEC")
               (if (and detail (not (string-empty-p detail)))
                   (concat " " detail) ""))))

(defun metal-verification--executer (programme &rest args)
  "Exécute PROGRAMME avec ARGS ; retourne (CODE . SORTIE).
La sortie réunit stdout et stderr.  CODE vaut -1 si PROGRAMME n'a pas
pu être lancé."
  (let ((coding-system-for-read 'utf-8)
        (coding-system-for-write 'utf-8))
    (with-temp-buffer
      (let ((code (condition-case err
                      (apply #'call-process programme nil t nil args)
                    (error (insert (error-message-string err)) -1))))
        (cons (if (integerp code) code -1)
              (string-trim (buffer-string)))))))

(defun metal-verification--premiere-ligne (texte)
  "Première ligne non vide de TEXTE."
  (or (cl-find-if (lambda (l) (not (string-empty-p (string-trim l))))
                  (split-string (or texte "") "\n"))
      ""))

(defun metal-verification--progres (fmt &rest args)
  "Affiche une étape de la vérification dans l'écho et le tampon."
  (let ((texte (apply #'format fmt args)))
    (message "Vérification MetalEmacs : %s" texte)
    (with-current-buffer (get-buffer-create metal-verification--tampon)
      (let ((inhibit-read-only t))
        (goto-char (point-max))
        (insert "  " texte "\n")))
    (redisplay t)))

(defun metal-verification--dossier-sortie ()
  "Dossier où déposer le rapport."
  (file-name-as-directory
   (or metal-verification-dossier-sortie
       (let ((docs (expand-file-name "Documents" "~")))
         (if (file-directory-p docs) docs (expand-file-name "~"))))))

;;; --- Renseignements généraux ---------------------------------------------

(defun metal-verification--commit-metalemacs ()
  "Commit court du dépôt MetalEmacs, ou « inconnu »."
  (let ((r (metal-verification--executer
            "git" "-C" (expand-file-name user-emacs-directory)
            "rev-parse" "--short=10" "HEAD")))
    (if (and (zerop (car r))
             (string-match-p "\\`[0-9a-f]+\\'" (cdr r)))
        (cdr r)
      "inconnu")))

(defun metal-verification--renseignements ()
  "Lignes d'identification du poste."
  (metal-verification--noter
   "SYSTEME" (format "%s, %s"
                     (if (fboundp 'metal-deps--nom-systeme)
                         (metal-deps--nom-systeme)
                       (symbol-name system-type))
                     system-configuration))
  (metal-verification--noter "EMACS" emacs-version)
  (metal-verification--noter "METALEMACS"
                             (metal-verification--commit-metalemacs)))

;;; --- Miniconda et Python -------------------------------------------------

(defconst metal-verification--code-python
  ;; Pas de guillemets doubles ni de saut de ligne : l'argument doit
  ;; traverser intact la citation des arguments sous Windows.
  (concat "import sys,hashlib,platform;"
          "s='python:'+sys.argv[1]+':'+sys.argv[2];"
          "print(platform.python_version(),"
          "hashlib.sha256(s.encode('utf-8')).hexdigest()[:10])")
  "Programme Python qui calcule le jeton « python ».")

(defun metal-verification--python-de (prefixe)
  "Exécutable Python de l'environnement Conda de PREFIXE, ou nil."
  (let ((exe (if (eq system-type 'windows-nt)
                 (expand-file-name "python.exe" prefixe)
               (expand-file-name "bin/python" prefixe))))
    (and (file-executable-p exe) exe)))

(defun metal-verification--prefixe-env (conda)
  "Préfixe de l'environnement visé, d'après CONDA, ou nil."
  (or (cdr (assoc metal-verification-environnement
                  (and (fboundp 'metal-conda--envs) (metal-conda--envs))))
      ;; Repli pour « base » : conda connaît sa propre racine.
      (and (string= metal-verification-environnement "base")
           (let ((r (metal-verification--executer conda "info" "--base")))
             (and (zerop (car r))
                  (let ((d (car (last (split-string (cdr r) "\n" t)))))
                    (and d (file-directory-p d) d)))))))

(defun metal-verification--miniconda (idul code)
  "Met à l'épreuve Miniconda et le Python de l'environnement visé."
  (metal-verification--progres "Miniconda et Python...")
  (let* ((present (if (fboundp 'metal-deps--miniconda-present-p)
                      (metal-deps--miniconda-present-p)
                    t))
         (conda (or (and (fboundp 'metal-conda--get-conda-exe)
                         (metal-conda--get-conda-exe))
                    (executable-find "conda")))
         (version (and conda (metal-verification--executer conda "--version"))))
    (if (not (and present conda version (zerop (car version))))
        (progn
          (metal-verification--statut "MINICONDA" nil "conda introuvable")
          (metal-verification--statut "PYTHON" nil "non vérifié")
          (metal-verification--noter "JETON-PYTHON" "-"))
      (metal-verification--statut
       "MINICONDA" t (metal-verification--premiere-ligne (cdr version)))
      (let* ((prefixe (metal-verification--prefixe-env conda))
             (python (and prefixe (metal-verification--python-de prefixe)))
             (r (and python
                     (metal-verification--executer
                      python "-c" metal-verification--code-python idul code)))
             (mots (and r (zerop (car r))
                        (split-string
                         (car (last (split-string (cdr r) "\n" t))) " " t))))
        (cond
         ((null prefixe)
          (metal-verification--statut
           "PYTHON" nil (format "environnement %s absent"
                                metal-verification-environnement))
          (metal-verification--noter "JETON-PYTHON" "-"))
         ((not (= (length mots) 2))
          (metal-verification--statut
           "PYTHON" nil (format "Python de %s ne répond pas"
                                metal-verification-environnement))
          (metal-verification--noter "JETON-PYTHON" "-"))
         (t
          (metal-verification--statut
           "PYTHON" t (format "%s, environnement %s"
                              (car mots) metal-verification-environnement))
          (metal-verification--noter "JETON-PYTHON" (cadr mots))))))))

;;; --- Quarto --------------------------------------------------------------

(defun metal-verification--quarto-exe ()
  "Chemin de quarto, ou nil."
  (when (or (not (fboundp 'metal-deps--quarto-present-p))
            (metal-deps--quarto-present-p))
    (or (executable-find "quarto")
        (and (file-executable-p "/Applications/quarto/bin/quarto")
             "/Applications/quarto/bin/quarto"))))

(defun metal-verification--entete (titre &optional auteur)
  "Front matter Quarto minimal de TITRE, avec AUTEUR (PDF par LuaLaTeX)."
  (concat "---\n"
          (format "title: \"%s\"\n" titre)
          (if auteur
              (format "author: \"%s\"\n"
                      (replace-regexp-in-string "[\"\\\\]" "" auteur))
            "")
          "format:\n"
          "  pdf:\n"
          "    pdf-engine: lualatex\n"
          "---\n\n"))

(defun metal-verification--arreter ()
  "Arrête le rendu en cours et sa minuterie."
  (when (timerp metal-verification--minuterie)
    (cancel-timer metal-verification--minuterie))
  (setq metal-verification--minuterie nil)
  (when (process-live-p metal-verification--processus)
    (delete-process metal-verification--processus))
  (setq metal-verification--processus nil))

(defun metal-verification--rendre (quarto qmd suite)
  "Rend QMD en PDF avec QUARTO, sans bloquer Emacs.
Appelle ensuite SUITE avec le chemin du PDF, ou nil en cas d'échec.
Le succès se juge à la présence du PDF et non au code de sortie : sous
Windows, Quarto peut échouer au nettoyage après avoir produit le PDF."
  (let* ((default-directory (file-name-directory qmd))
         (pdf (concat (file-name-sans-extension qmd) ".pdf"))
         (journal (get-buffer-create "*Vérification - Quarto*"))
         (fini nil)
         (conclure (lambda ()
                     (unless fini
                       (setq fini t)
                       (metal-verification--arreter)
                       (funcall suite (and (file-exists-p pdf) pdf))))))
    (with-current-buffer journal
      (let ((inhibit-read-only t)) (erase-buffer)))
    (setq metal-verification--processus
          (make-process
           :name "metal-verification-quarto"
           :buffer journal
           :command (list quarto "render" (file-name-nondirectory qmd)
                          "--to" "pdf")
           :connection-type 'pipe
           :noquery t
           :sentinel (lambda (proc _evenement)
                       (unless (process-live-p proc)
                         (funcall conclure)))))
    (setq metal-verification--minuterie
          (run-at-time metal-verification-delai nil
                       (lambda ()
                         (metal-verification--progres
                          "rendu Quarto interrompu (délai dépassé)")
                         (funcall conclure))))))

;;; --- Poppler, pdf-tools, epdfinfo ----------------------------------------

(defun metal-verification--pdf-sans-objet-p ()
  "Non-nil sur un Mac antérieur à macOS 14.
L'Assistant n'y offre ni Poppler ni pdf-tools : les PDF passent par
doc-view et Ghostscript."
  (and (eq system-type 'darwin)
       (fboundp 'metal-deps--macos-moderne-p)
       (not (metal-deps--macos-moderne-p))))

(defun metal-verification--sans-objet ()
  "Note Poppler, pdf-tools et epdfinfo comme sans objet."
  (metal-verification--progres "Support PDF : sans objet avant macOS 14")
  (dolist (cle '("POPPLER" "PDF-TOOLS" "EPDFINFO"))
    (metal-verification--statut cle t "sans objet (macOS < 14)")
    (unless (string= cle "PDF-TOOLS")
      (metal-verification--noter (concat "JETON-" cle) "sans-objet"))))

(defun metal-verification--pdf-repli ()
  "Un PDF livré avec MetalEmacs, pour tester sans sonde."
  (cl-find-if #'file-exists-p
              (mapcar (lambda (f) (expand-file-name f user-emacs-directory))
                      '("orgcard.pdf" "MetalEmacs-Guide.pdf" "METAL.pdf"))))

(defun metal-verification--poppler (pdf jeton)
  "Met Poppler à l'épreuve sur PDF ; JETON est attendu s'il est non nil."
  (metal-verification--progres "Poppler...")
  (let* ((present (if (fboundp 'metal-deps--poppler-present-p)
                      (metal-deps--poppler-present-p)
                    t))
         (pdftotext (or (executable-find "pdftotext")
                        (and (fboundp 'metal-deps--pdftotext-msys2)
                             (metal-deps--pdftotext-msys2))))
         (version (and pdftotext
                       (metal-verification--premiere-ligne
                        (cdr (metal-verification--executer pdftotext "-v")))))
         (lu (and pdftotext pdf
                  (metal-verification--executer pdftotext pdf "-"))))
    (cond
     ((not (and present pdftotext))
      (metal-verification--statut "POPPLER" nil "pdftotext introuvable")
      (metal-verification--noter "JETON-POPPLER" "-"))
     ((null pdf)
      (metal-verification--statut "POPPLER" nil "aucun PDF à lire")
      (metal-verification--noter "JETON-POPPLER" "-"))
     ((not (zerop (car lu)))
      (metal-verification--statut "POPPLER" nil "pdftotext a échoué")
      (metal-verification--noter "JETON-POPPLER" "-"))
     ((null jeton)
      (metal-verification--statut "POPPLER" t (concat version " (sans sonde)"))
      (metal-verification--noter "JETON-POPPLER" "sans-sonde"))
     ((string-match-p (regexp-quote jeton) (cdr lu))
      (metal-verification--statut "POPPLER" t version)
      (metal-verification--noter "JETON-POPPLER" jeton))
     (t
      (metal-verification--statut "POPPLER" nil "jeton illisible")
      (metal-verification--noter "JETON-POPPLER" "introuvable")))))

(defun metal-verification--pdf-tools ()
  "Vérifie le paquet pdf-tools et son épinglage."
  (metal-verification--progres "pdf-tools...")
  (let ((lib (locate-library "pdf-tools"))
        (clone (and (fboundp 'metal-pdf-serveur--commit-clone)
                    (ignore-errors (metal-pdf-serveur--commit-clone))))
        (attendu (and (boundp 'metal-pdf-commit-attendu)
                      metal-pdf-commit-attendu))
        (version (and (boundp 'metal-pdf-version-attendue)
                      metal-pdf-version-attendue)))
    (cond
     ((null lib)
      (metal-verification--statut "PDF-TOOLS" nil "paquet absent"))
     ((and attendu (null clone))
      (metal-verification--statut "PDF-TOOLS" nil "clone straight introuvable"))
     ((and attendu (not (string= clone attendu)))
      (metal-verification--statut
       "PDF-TOOLS" nil (format "commit %s au lieu de %s"
                               (substring clone 0 10) (substring attendu 0 10))))
     (t
      (metal-verification--statut
       "PDF-TOOLS" t (string-trim
                      (format "%s %s" (or version "")
                              (if clone (substring clone 0 10) ""))))))))

(defun metal-verification--epdfinfo (pdf jeton)
  "Met le serveur epdfinfo à l'épreuve sur PDF ; JETON attendu s'il est non nil."
  (metal-verification--progres "Serveur epdfinfo...")
  (when (fboundp 'metal-pdf-serveur-invalider-etat)
    (metal-pdf-serveur-invalider-etat))
  (let* ((accorde (and (fboundp 'metal-pdf-serveur-accorde-p)
                       (ignore-errors (metal-pdf-serveur-accorde-p))))
         (etat (if (fboundp 'metal-pdf-serveur-etat-ligne)
                   (or (ignore-errors (metal-pdf-serveur-etat-ligne)) "")
                 "module metal-pdf-serveur absent"))
         (essai
          (and pdf (require 'pdf-info nil t)
               (condition-case err
                   (prog1
                       (cons (pdf-info-number-of-pages pdf)
                             (pdf-info-gettext 1 '(0 0 1 1) nil pdf))
                     (ignore-errors (pdf-info-close pdf)))
                 (error (cons nil (error-message-string err)))))))
    (cond
     ((null pdf)
      (metal-verification--statut "EPDFINFO" nil "aucun PDF à lire")
      (metal-verification--noter "JETON-EPDFINFO" "-"))
     ((not (and essai (integerp (car essai)) (> (car essai) 0)))
      (metal-verification--statut
       "EPDFINFO" nil (concat "serveur muet : "
                              (if essai (format "%s" (cdr essai))
                                "pdf-info absent")))
      (metal-verification--noter "JETON-EPDFINFO" "-"))
     ((not accorde)
      (metal-verification--statut "EPDFINFO" nil etat)
      (metal-verification--noter "JETON-EPDFINFO" "-"))
     ((null jeton)
      (metal-verification--statut "EPDFINFO" t (concat etat " (sans sonde)"))
      (metal-verification--noter "JETON-EPDFINFO" "sans-sonde"))
     ((and (stringp (cdr essai))
           (string-match-p (regexp-quote jeton) (cdr essai)))
      (metal-verification--statut "EPDFINFO" t etat)
      (metal-verification--noter "JETON-EPDFINFO" jeton))
     (t
      (metal-verification--statut "EPDFINFO" nil "jeton illisible")
      (metal-verification--noter "JETON-EPDFINFO" "introuvable")))))

;;; --- Rapport -------------------------------------------------------------

(defun metal-verification--texte-rapport ()
  "Le rapport sous forme de lignes « CLÉ : VALEUR »."
  (mapconcat (lambda (paire)
               (format "%-15s: %s" (car paire) (cdr paire)))
             (reverse metal-verification--lignes)
             "\n"))

(defun metal-verification--qmd-rapport (idul nom)
  "Source Quarto du rapport final de NOM (IDUL)."
  (concat (metal-verification--entete
           "Vérification de l'installation de MetalEmacs" nom)
          (format (concat "Rapport produit par `M-x metal-verifier-installation` "
                          "pour l'IDUL **%s**.\n\n")
                  idul)
          "À déposer tel quel dans la boîte de dépôt du cours.\n\n"
          "```{.text}\n"
          (metal-verification--texte-rapport)
          "\n```\n"))

(defun metal-verification--echecs ()
  "Clés des composantes en échec."
  (cl-loop for (cle . valeur) in (reverse metal-verification--lignes)
           when (string-prefix-p "ECHEC" valeur) collect cle))

(defun metal-verification--bilan (fichier pdf-p)
  "Affiche le bilan ; FICHIER est le rapport déposé, PDF-P s'il est en PDF."
  (let ((echecs (metal-verification--echecs)))
    (with-current-buffer (get-buffer-create metal-verification--tampon)
      (let ((inhibit-read-only t))
        (goto-char (point-max))
        (insert "\n" (metal-verification--texte-rapport) "\n\n")
        (insert (format "Rapport déposé : %s\n" fichier))
        (unless pdf-p
          (insert "\nQuarto n'a pas pu produire le PDF : le rapport est en "
                  "texte.\nIl peut être remis, mais la composante Quarto "
                  "vaudra 0.\nLe journal du rendu est dans le tampon "
                  "*Vérification - Quarto*.\n"))
        (if echecs
            (insert (format "\nÀ corriger : %s.\n"
                            (string-join echecs ", "))
                    "Ouvrez l'Assistant (M-x metal-deps-afficher-etat), "
                    "réparez, puis relancez\nM-x metal-verifier-installation "
                    "avant de remettre le rapport.\n")
          (insert "\nTout est en place. Déposez le rapport dans la boîte "
                  "de dépôt du cours.\n"))))
    (pop-to-buffer metal-verification--tampon)
    (message "Vérification terminée : %s" fichier)))

(defun metal-verification--deposer-texte (idul)
  "Dépose le rapport en texte ; retourne son chemin."
  (let ((fichier (expand-file-name
                  (format "Verification-MetalEmacs-%s.txt" idul)
                  (metal-verification--dossier-sortie))))
    (let ((coding-system-for-write 'utf-8))
      (write-region (concat (metal-verification--texte-rapport) "\n")
                    nil fichier nil 'silencieux))
    fichier))

(defun metal-verification--finir (quarto)
  "Rend le rapport final avec QUARTO (s'il existe) et le dépose."
  (let* ((idul (plist-get metal-verification--contexte :idul))
         (dossier (plist-get metal-verification--contexte :dossier))
         (qmd (expand-file-name "rapport.qmd" dossier))
         (sortie (expand-file-name
                  (format "Verification-MetalEmacs-%s.pdf" idul)
                  (metal-verification--dossier-sortie))))
    (if (not (plist-get metal-verification--contexte :sonde))
        ;; Quarto a déjà échoué sur la sonde : inutile de recommencer.
        (metal-verification--bilan
         (metal-verification--deposer-texte idul) nil)
      (metal-verification--progres "Rendu du rapport final...")
      (with-temp-file qmd
        (insert (metal-verification--qmd-rapport
                 idul (plist-get metal-verification--contexte :nom))))
      (metal-verification--rendre
       quarto qmd
       (lambda (pdf)
         (if pdf
             (progn
               (copy-file pdf sortie t)
               (metal-verification--bilan sortie t))
           (metal-verification--bilan
            (metal-verification--deposer-texte idul) nil)))))))

(defun metal-verification--apres-sonde (quarto jeton sonde)
  "Suite de la vérification, une fois la SONDE rendue (ou non)."
  (setq metal-verification--contexte
        (plist-put metal-verification--contexte :sonde sonde))
  (if sonde
      (metal-verification--statut
       "QUARTO" t (plist-get metal-verification--contexte :quarto-version))
    (metal-verification--statut
     "QUARTO" nil (if quarto "le rendu PDF a échoué" "quarto introuvable")))
  ;; Sans sonde, Poppler et epdfinfo sont éprouvés sur un PDF livré avec
  ;; MetalEmacs : moins probant, mais l'étudiant n'est pas pénalisé deux
  ;; fois pour la même panne.
  (if (metal-verification--pdf-sans-objet-p)
      (metal-verification--sans-objet)
    (let ((pdf (or sonde (metal-verification--pdf-repli)))
          (attendu (and sonde jeton)))
      (metal-verification--poppler pdf attendu)
      (metal-verification--pdf-tools)
      (metal-verification--epdfinfo pdf attendu)))
  (metal-verification--finir quarto))

;;; --- Commande ------------------------------------------------------------

;;;###autoload
(defun metal-verifier-installation (nom idul code)
  "Produit le rapport de vérification de l'installation de NOM (IDUL).
CODE est le code de vérification donné en classe.  Le rapport est
déposé dans le dossier Documents (voir `metal-verification-dossier-sortie')."
  (interactive
   (list (read-string "Votre nom complet (prénom et nom) : ")
         (read-string "Votre IDUL : ")
         (read-string "Code de vérification donné en classe : ")))
  (setq nom (string-join (split-string (metal-verification--ascii nom)) " ")
        idul (downcase (string-trim idul))
        code (downcase (string-trim code)))
  (when (< (length (split-string nom)) 2)
    (user-error "Indiquez votre prénom et votre nom"))
  (when (or (string-empty-p idul) (string-match-p "[^a-z0-9]" idul))
    (user-error "IDUL invalide : lettres et chiffres seulement"))
  (when (or (string-empty-p code) (string-match-p "[^a-z0-9]" code))
    (user-error "Code invalide : lettres et chiffres seulement"))
  (when (process-live-p metal-verification--processus)
    (user-error "Une vérification est déjà en cours"))
  (setq metal-verification--lignes nil
        metal-verification--contexte
        (list :nom nom :idul idul :code code
              :dossier (make-temp-file "metal-verification-" t)))
  (with-current-buffer (get-buffer-create metal-verification--tampon)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert "Vérification de l'installation de MetalEmacs\n\n"))
    (special-mode))
  (display-buffer metal-verification--tampon)
  (metal-verification--noter "METAL-VERIF" metal-verification-format)
  (metal-verification--noter "NOM" nom)
  (metal-verification--noter "IDUL" idul)
  (metal-verification--noter "CODE" code)
  (metal-verification--noter "DATE" (format-time-string "%Y-%m-%d %H:%M"))
  (metal-verification--renseignements)
  (metal-verification--miniconda idul code)
  (let ((quarto (metal-verification--quarto-exe))
        (jeton (metal-verification--jeton "sonde" idul code)))
    (if (not quarto)
        (progn
          (metal-verification--progres "Quarto introuvable")
          (metal-verification--apres-sonde nil jeton nil))
      (let ((version (metal-verification--executer quarto "--version"))
            (qmd (expand-file-name
                  "sonde.qmd"
                  (plist-get metal-verification--contexte :dossier))))
        (setq metal-verification--contexte
              (plist-put metal-verification--contexte :quarto-version
                         (metal-verification--premiere-ligne (cdr version))))
        (with-temp-file qmd
          (insert (metal-verification--entete "Sonde MetalEmacs")
                  "Jeton de la sonde : SONDE" jeton "\n"))
        (metal-verification--progres
         "Quarto : rendu de la sonde (le premier rendu peut être long)...")
        (metal-verification--rendre
         quarto qmd
         (lambda (pdf)
           (metal-verification--apres-sonde quarto jeton pdf)))))))

(provide 'metal-verification)
;;; metal-verification.el ends here
