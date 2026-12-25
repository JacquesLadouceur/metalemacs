;;; metal-quarto-reglages.el --- Panneau des réglages de mise en page Quarto -*- coding: utf-8; lexical-binding: t; -*-

;; Author: Jacques Ladouceur
;; Keywords: quarto, yaml, beamer, pdf

;;; Commentary:
;;
;; Un panneau « *Réglages — X.qmd* » pour faire la mise en forme détaillée
;; d'un document ou d'une présentation sans toucher au YAML.
;;
;; Les réglages sont rangés en sections repliables (clic sur ▸/▾) :
;;
;;   Document PDF   : Page, Texte et polices, Titres et structure, Table
;;                    des matières, Liens et couleurs, Figures et tableaux,
;;                    Code, Langue et bibliographie, Avancé.
;;   Présentation   : Thème et format, Structure, Code, Diaporama HTML,
;;                    Avancé.
;;
;; Tout se choisit dans des listes ou des cases à cocher : aucune saisie
;; libre, donc aucune valeur invalide possible.  Le choix « Par défaut »
;; RETIRE la clé de l'en-tête (Quarto applique alors sa valeur par
;; défaut) : l'en-tête ne se remplit pas de clés inutiles.
;;
;; Les polices se choisissent dans une liste à deux groupes : polices
;; portables (livrées avec TeX Live et MiKTeX, donc disponibles chez tous
;; les étudiants) et polices du système (non portables).  Des « familles
;; assorties » règlent d'un coup les polices du texte, sans empattement et
;; du code.
;;
;; « Appliquer » écrit les valeurs dans l'en-tête en un seul pas
;; d'annulation (C-/ revient en arrière) ; les clés absentes sont
;; ajoutées à leur place, les autres lignes de l'en-tête ne sont jamais
;; touchées.  Les changements non appliqués survivent au repli et au
;; dépli des sections ; « Rétablir » les abandonne.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'wid-edit)

(declare-function metal-quarto--beamer-p "metal-quarto-barre")
(declare-function metal-quarto--theme-html "metal-quarto-barre")
(declare-function metal-quarto--ecrire-theme-html "metal-quarto-barre")
(declare-function metal-quarto--ecrire-theme-beamer "metal-quarto-barre")
(declare-function metal-quarto-entete-afficher-yaml "metal-quarto-entete")
(declare-function metal-quarto-entete-yaml-affiche-p "metal-quarto-entete")
(defvar metal-quarto-themes-beamer)
(defvar metal-quarto-themes-revealjs)

;;; ─── Lecture et écriture ciblées du YAML ────────────────────────────
;;
;; Pas d'analyseur YAML complet : l'en-tête des modèles MetalEmacs est un
;; arbre de clés indentées de 2 en 2.  On localise un bloc par son chemin
;; de clés (("format" "pdf") …) et on n'édite que la ligne visée.

(defun metal-quarto--fm-bornes ()
  "Bornes (DÉBUT-CORPS . FIN) du front matter, ou nil."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (when (looking-at "---[ \t]*$")
        (forward-line 1)
        (let ((debut (point)))
          (when (re-search-forward "^\\(---\\|\\.\\.\\.\\)[ \t]*$" nil t)
            (cons debut (match-beginning 0))))))))

(defun metal-quarto--indentation ()
  "Indentation de la ligne courante, ou nil pour une ligne vide/commentaire."
  (save-excursion
    (beginning-of-line)
    (unless (looking-at "[ \t]*\\(#.*\\)?$")
      ;; Compter les espaces, pas les colonnes : `current-column' donne
      ;; une largeur nulle au texte masqué (en-tête replié par
      ;; metal-quarto-entete, balisage caché de markdown-mode), et tout
      ;; l'en-tête paraîtrait alors au premier niveau.
      (- (progn (skip-chars-forward " ") (point))
         (line-beginning-position)))))

(defun metal-quarto--yaml-bloc (chemin)
  "Bornes (EN-TÊTE DÉBUT FIN INDENT-ENFANTS) du bloc désigné par CHEMIN.
EN-TÊTE est la fin de la ligne « clé: » ; DÉBUT…FIN couvre ses lignes
enfants.  Nil si le bloc n'existe pas (ou n'est pas un bloc)."
  (let ((fm (metal-quarto--fm-bornes)))
    (when fm
      (save-excursion
        (let ((debut (car fm)) (fin (cdr fm)) (indent 0) entete)
          (catch 'absent
            (dolist (cle chemin)
              (goto-char debut)
              (unless (re-search-forward
                       (format "^%s%s:[ \t]*\\(#.*\\)?$" (make-string indent ?\s)
                               (regexp-quote cle))
                       fin t)
                (throw 'absent nil))
              (setq entete (line-end-position))
              (forward-line 1)
              (setq debut (point))
              ;; Le bloc s'étend tant que les lignes sont plus indentées.
              (while (and (< (point) fin)
                          (let ((i (metal-quarto--indentation)))
                            (or (null i) (> i indent))))
                (forward-line 1))
              ;; Ne pas avaler les lignes vides de fin.
              (while (and (> (point) debut)
                          (save-excursion (forward-line -1)
                                          (null (metal-quarto--indentation))))
                (forward-line -1))
              (setq fin (point))
              ;; Retrait des enfants : celui de la première ligne non
              ;; vide du bloc (2 espaces si le bloc est vide).  Un en-tête
              ;; indenté de 4 en 4 est ainsi lu correctement.
              (goto-char debut)
              (let ((i nil))
                (while (and (< (point) fin)
                            (null (setq i (metal-quarto--indentation))))
                  (forward-line 1))
                (setq indent (if (and i (> i indent)) i (+ indent 2)))))
            (list entete debut fin indent)))))))

(defun metal-quarto--yaml-lire (chemin cle)
  "Valeur scalaire de CLE dans le bloc CHEMIN (chaîne sans guillemets), ou nil."
  (save-restriction
    (widen)
    (metal-quarto--yaml-lire-1 chemin cle)))

(defun metal-quarto--yaml-lire-1 (chemin cle)
  "Corps de `metal-quarto--yaml-lire', tampon élargi."
  (let ((bloc (metal-quarto--yaml-bloc chemin)))
    (when bloc
      (save-excursion
        (goto-char (nth 1 bloc))
        (when (re-search-forward
               (format "^%s%s:[ \t]*\"?\\([^\"\n#]*?\\)\"?[ \t]*\\(#.*\\)?$"
                       (make-string (nth 3 bloc) ?\s) (regexp-quote cle))
               (nth 2 bloc) t)
          (let ((v (match-string-no-properties 1)))
            (unless (string-empty-p v) v)))))))

(defun metal-quarto--yaml-assurer-bloc (chemin)
  "Créer au besoin le bloc CHEMIN (ex. (\"format\" \"pdf\")) et le retourner."
  (or (metal-quarto--yaml-bloc chemin)
      (metal-quarto--yaml-creer-bloc chemin)
      (user-error "En-tête illisible : bloc « %s » introuvable"
                  (mapconcat #'identity chemin " ▸ "))))

(defun metal-quarto--yaml-creer-bloc (chemin)
  "Créer le bloc CHEMIN absent de l'en-tête et le retourner (nil si échec)."
  (progn
      (let ((parent (butlast chemin))
            (cle (car (last chemin))))
        (if parent
            (let ((bloc (metal-quarto--yaml-assurer-bloc parent)))
              (save-excursion
                (goto-char (nth 0 bloc))
                ;; Forme abrégée « pdf: default » : la convertir en bloc.
                (if (re-search-forward
                     (format "^%s%s:.*$" (make-string (nth 3 bloc) ?\s)
                             (regexp-quote cle))
                     (nth 2 bloc) t)
                    (replace-match (format "%s%s:" (make-string (nth 3 bloc) ?\s)
                                           cle)
                                   t t)
                  (insert "\n" (make-string (nth 3 bloc) ?\s) cle ":"))))
          (let ((fm (metal-quarto--fm-bornes)))
            (save-excursion
              (goto-char (cdr fm))
              (insert cle ":\n"))))
        (metal-quarto--yaml-bloc chemin))))

(defun metal-quarto--yaml-ecrire (chemin cle valeur)
  "Donner VALEUR (chaîne) à CLE dans le bloc CHEMIN, créé au besoin."
  (let* ((bloc (metal-quarto--yaml-assurer-bloc chemin))
         (retrait (make-string (nth 3 bloc) ?\s)))
    (save-excursion
      (goto-char (nth 1 bloc))
      (if (re-search-forward (format "^%s%s:.*$" retrait (regexp-quote cle))
                             (nth 2 bloc) t)
          (replace-match (format "%s%s: %s" retrait cle valeur) t t)
        (if (nth 0 bloc)
            (progn (goto-char (nth 0 bloc))
                   (insert "\n" retrait cle ": " valeur))
          ;; Clé de premier niveau : l'ajouter à la fin de l'en-tête.
          (goto-char (nth 2 bloc))
          (insert cle ": " valeur "\n"))))))


(defun metal-quarto--yaml-valeur (valeur)
  "VALEUR mise en forme pour le YAML : entre guillemets si nécessaire."
  (if (string-match-p "\\`[-A-Za-z0-9_. /]*\\'" valeur)
      valeur
    (format "\"%s\"" (replace-regexp-in-string "\"" "\\\\\"" valeur))))

(defun metal-quarto--yaml-ligne-cle (bloc cle)
  "Bornes (DÉBUT . FIN) de la ligne de CLE dans BLOC et de ses enfants, ou nil.
FIN est le début de la première ligne qui ne lui appartient plus."
  (save-excursion
    (goto-char (nth 1 bloc))
    (when (re-search-forward
           (format "^%s%s:" (make-string (nth 3 bloc) ?\s) (regexp-quote cle))
           (nth 2 bloc) t)
      (let ((debut (line-beginning-position)))
        (forward-line 1)
        (while (and (< (point) (nth 2 bloc))
                    (let ((i (metal-quarto--indentation)))
                      (and i (> i (nth 3 bloc)))))
          (forward-line 1))
        (cons debut (point))))))

(defun metal-quarto--yaml-retirer (chemin cle)
  "Retirer CLE (et ses éventuels enfants) du bloc CHEMIN."
  (let ((bloc (metal-quarto--yaml-bloc chemin)))
    (when bloc
      (let ((lignes (metal-quarto--yaml-ligne-cle bloc cle)))
        (when lignes
          (delete-region (car lignes) (cdr lignes))
          ;; Les blocs propres à MetalEmacs ne restent pas vides.
          (when (equal chemin '("metal-diaporama"))
            (let ((b (metal-quarto--yaml-bloc chemin)))
              (when (and b (= (nth 1 b) (nth 2 b)))
                (save-excursion
                  (goto-char (nth 0 b))
                  (delete-region (line-beginning-position)
                                 (min (point-max) (1+ (point)))))))))))))

(defun metal-quarto--yaml-liste-lire (chemin cle)
  "Éléments (chaînes) de la liste CLE du bloc CHEMIN.
Accepte la forme bloc (« - a »), la forme [a, b] et un scalaire « a,b »."
  (let ((bloc (metal-quarto--yaml-bloc chemin)))
    (when bloc
      (let ((lignes (metal-quarto--yaml-ligne-cle bloc cle)))
        (when lignes
          (save-excursion
            (goto-char (car lignes))
            (re-search-forward ":[ \t]*\\(.*\\)$" (line-end-position) t)
            (let ((reste (string-trim (match-string-no-properties 1)))
                  elements)
              (if (and (not (string-empty-p reste))
                       (not (string-prefix-p "#" reste)))
                  (setq elements
                        (split-string (string-trim reste "\\[" "\\]")
                                      "," t "[ \t\"']+"))
                (forward-line 1)
                (while (< (point) (cdr lignes))
                  (when (looking-at "[ \t]*-[ \t]+\"?\\([^\"\n#]*?\\)\"?[ \t]*\\(#.*\\)?$")
                    (push (match-string-no-properties 1) elements))
                  (forward-line 1))
                (setq elements (nreverse elements)))
              elements)))))))

(defun metal-quarto--yaml-liste-ecrire (chemin cle elements)
  "Donner à CLE du bloc CHEMIN la liste ELEMENTS (forme bloc).
Une liste vide retire la clé."
  (if (null elements)
      (metal-quarto--yaml-retirer chemin cle)
    (let* ((bloc (metal-quarto--yaml-assurer-bloc chemin))
           (retrait (make-string (nth 3 bloc) ?\s))
           (texte (concat retrait cle ":\n"
                          (mapconcat (lambda (e) (concat retrait "  - " e "\n"))
                                     elements "")))
           (lignes (metal-quarto--yaml-ligne-cle bloc cle)))
      (save-excursion
        (if lignes
            (progn (goto-char (car lignes))
                   (delete-region (car lignes) (cdr lignes))
                   (insert texte))
          (if (nth 0 bloc)
              (progn (goto-char (nth 0 bloc))
                     (insert "\n" (string-trim-right texte "\n")))
            (goto-char (nth 2 bloc))
            (insert texte)))))))

;;; Options d'une liste (geometry, classoption)
;;
;; « margin=2cm » est une option à valeur (nom « margin ») ; « landscape »
;; est un drapeau.  Les autres éléments de la liste sont conservés.

(defun metal-quarto--option-lire (chemin cle option drapeau)
  "Valeur de OPTION dans la liste CLE du bloc CHEMIN, ou nil.
Pour un DRAPEAU, retourne OPTION s'il est présent."
  (let ((elements (metal-quarto--yaml-liste-lire chemin cle)))
    (if drapeau
        (car (member option elements))
      (cl-some (lambda (e)
                 (and (string-match (format "\\`%s[ \t]*=[ \t]*\\(.*\\)\\'"
                                            (regexp-quote option))
                                    e)
                      (match-string 1 e)))
               elements))))

(defun metal-quarto--option-ecrire (chemin cle option drapeau valeur)
  "Fixer OPTION de la liste CLE du bloc CHEMIN à VALEUR (nil : la retirer)."
  (let* ((elements (metal-quarto--yaml-liste-lire chemin cle))
         (motif (if drapeau
                    (format "\\`%s\\'" (regexp-quote option))
                  (format "\\`%s[ \t]*=" (regexp-quote option))))
         (pos (cl-position-if (lambda (e) (string-match-p motif e)) elements))
         (nouveau (and valeur (if drapeau option (format "%s=%s" option valeur)))))
    (setq elements
          (cond
           ((and pos nouveau)
            (let ((copie (copy-sequence elements)))
              (setf (nth pos copie) nouveau) copie))
           (pos (append (cl-subseq elements 0 pos)
                        (nthcdr (1+ pos) elements)))
           ;; « margin » d'abord : geometry lit ses options dans l'ordre et
           ;; une marge globale placée après « top= » l'annulerait.
           ((and nouveau (equal option "margin")) (cons nouveau elements))
           (nouveau (append elements (list nouveau)))
           (t elements)))
    (metal-quarto--yaml-liste-ecrire chemin cle elements)))

;;; Police du texte d'une présentation
;;
;; Le modèle de présentation fixe la police dans `header-includes' par
;; « \setsansfont{Fira Sans}[…] », qui l'emporte sur `sansfont:'.  C'est
;; donc cette ligne que l'on lit et modifie quand elle existe.

(defconst metal-quarto--motif-setsansfont
  "^\\([ \t]*\\)\\\\setsansfont{\\([^}\n]*\\)}.*$")

(defun metal-quarto--police-beamer-lire ()
  "Police du texte de la présentation, ou nil."
  (let ((fm (metal-quarto--fm-bornes)))
    (or (and fm
             (save-excursion
               (goto-char (car fm))
               (and (re-search-forward metal-quarto--motif-setsansfont (cdr fm) t)
                    (match-string-no-properties 2))))
        (metal-quarto--yaml-lire '("format" "beamer") "sansfont"))))

(defun metal-quarto--police-beamer-ecrire (police)
  "Fixer la police du texte de la présentation à POLICE (nil : celle du thème)."
  (let ((fm (metal-quarto--fm-bornes)))
    (if (and fm
             (save-excursion
               (goto-char (car fm))
               (re-search-forward metal-quarto--motif-setsansfont (cdr fm) t)))
        (save-excursion
          (goto-char (car fm))
          (re-search-forward metal-quarto--motif-setsansfont (cdr fm) t)
          (if police
              (replace-match
               (concat (match-string 1) "\\setsansfont{" police "}"
                       (if (equal police "Fira Sans")
                           "[BoldFont={Fira Sans SemiBold}]" ""))
               t t)
            (delete-region (match-beginning 0)
                           (min (point-max) (1+ (match-end 0)))))
          (metal-quarto--yaml-retirer '("format" "beamer") "sansfont"))
      (if police
          (metal-quarto--yaml-ecrire '("format" "beamer") "sansfont"
                                     (metal-quarto--yaml-valeur police))
        (metal-quarto--yaml-retirer '("format" "beamer") "sansfont")))))

;;; ─── Polices ────────────────────────────────────────────────────────
;;
;; Polices « portables » : livrées avec TeX Live (donc TinyTeX, que Quarto
;; installe) et MiKTeX.  Sous TinyTeX, le paquet d'une police peut manquer
;; au premier rendu ; Quarto tente alors de l'installer (connexion
;; requise).  Chaque entrée : (LIBELLÉ NOM-FONTSPEC GENRE).

(defconst metal-quarto-polices-portables
  '(("Latin Modern Roman"  "Latin Modern Roman"  texte)
    ("Libertinus Serif"    "Libertinus Serif"    texte)
    ("TeX Gyre Pagella (Palatino)" "TeX Gyre Pagella" texte)
    ("TeX Gyre Termes (Times)"     "TeX Gyre Termes"  texte)
    ("TeX Gyre Bonum (Bookman)"    "TeX Gyre Bonum"   texte)
    ("TeX Gyre Schola (Century)"   "TeX Gyre Schola"  texte)
    ("EB Garamond"         "EB Garamond"         texte)
    ("Noto Serif"          "Noto Serif"          texte)
    ("Latin Modern Sans"   "Latin Modern Sans"   sans)
    ("Libertinus Sans"     "Libertinus Sans"     sans)
    ("TeX Gyre Heros (Helvetica)"  "TeX Gyre Heros"   sans)
    ("TeX Gyre Adventor (Avant Garde)" "TeX Gyre Adventor" sans)
    ("Fira Sans"           "Fira Sans"           sans)
    ("Noto Sans"           "Noto Sans"           sans)
    ("Latin Modern Mono"   "Latin Modern Mono"   code)
    ("Libertinus Mono"     "Libertinus Mono"     code)
    ("TeX Gyre Cursor (Courier)"   "TeX Gyre Cursor"  code)
    ("JetBrains Mono"      "JetBrains Mono"      code)
    ("Fira Mono"           "Fira Mono"           code)
    ("Inconsolata"         "Inconsolatazi4"      code)
    ("Noto Sans Mono"      "Noto Sans Mono"      code))
  "Polices disponibles dans toute distribution TeX (TeX Live, MiKTeX).")

(defconst metal-quarto-familles-assorties
  '(("Famille Latin Modern (texte, sans, code)"
     "Latin Modern Roman" "Latin Modern Sans" "Latin Modern Mono")
    ("Famille Libertinus (texte, sans, code)"
     "Libertinus Serif" "Libertinus Sans" "Libertinus Mono")
    ("Famille TeX Gyre (Pagella, Heros, Cursor)"
     "TeX Gyre Pagella" "TeX Gyre Heros" "TeX Gyre Cursor")
    ("Famille Noto (texte, sans, code)"
     "Noto Serif" "Noto Sans" "Noto Sans Mono"))
  "Trios de polices pensées pour aller ensemble : (LIBELLÉ TEXTE SANS CODE).")

;;; ─── Description des réglages ───────────────────────────────────────
;;
;; Une liste de sections (TITRE OUVERTE-AU-DÉPART RÉGLAGE…).
;; Chaque réglage est une plist :
;;   :etiquette  libellé affiché
;;   :chemin     bloc YAML (("format" "pdf"), nil = premier niveau)
;;   :cle        clé YAML
;;   :type       `choix' (liste :choix de (LIBELLÉ . VALEUR)), `bool',
;;               `oui-non' (Par défaut / Oui / Non), `police' (:genre),
;;               `fichier' (:extension) ou `special' (:special)
;;   :defaut     choix : libellé ajouté à « Par défaut » ; bool : valeur
;;               quand la clé est absente
;;   :fixe       choix : pas de « Par défaut » (la clé est toujours écrite)
;;   :option, :drapeau, :liste  option d'une liste (geometry, classoption)
;;   :note       ligne d'explication affichée sous le réglage

(defconst metal-quarto--choix-cm
  (mapcar (lambda (v) (cons (concat (subst-char-in-string ?. ?, v) " cm")
                            (concat v "cm")))
          '("1" "1.25" "1.5" "1.75" "2" "2.25" "2.5" "2.75" "3" "3.5" "4"
            "4.5" "5"))
  "Marges proposées.")

(defconst metal-quarto--choix-coloration
  '(("GitHub" . "github") ("Tango" . "tango") ("Pygments" . "pygments")
    ("Kate" . "kate") ("Monochrome" . "monochrome") ("Arrow" . "arrow")
    ("Atom One" . "atom-one") ("Espresso (fond sombre)" . "espresso")
    ("Zenburn (fond sombre)" . "zenburn") ("Nord" . "nord")
    ("Dracula (fond sombre)" . "dracula"))
  "Styles de coloration syntaxique.")

(defconst metal-quarto--choix-couleurs
  '(("Bleu" . "blue") ("Bleu foncé" . "blue!60!black") ("Sarcelle" . "teal")
    ("Violet" . "violet") ("Pourpre" . "purple") ("Rouge" . "red")
    ("Rouge foncé" . "red!60!black") ("Brun" . "brown") ("Olive" . "olive")
    ("Gris foncé" . "darkgray") ("Noir" . "black"))
  "Couleurs xcolor de base (aucune extension à charger).")

(defconst metal-quarto--choix-profondeur
  '(("1 niveau" . "1") ("2 niveaux" . "2") ("3 niveaux" . "3")
    ("4 niveaux" . "4") ("5 niveaux" . "5")))

(defconst metal-quarto--reglage-format-date
  '(:etiquette "Format de la date" :chemin nil :cle "date-format" :type choix
    :choix (("20 décembre 2026" . "long")
            ("dimanche 20 décembre 2026" . "full")
            ("20 déc. 2026" . "medium")
            ("20/12/2026" . "short")
            ("2026-12-20" . "iso"))
    :note "L'auteur et la date se modifient dans l'en-tête, au début du document.")
  "Réglage du format de la date, commun aux documents et aux présentations.")

(defun metal-quarto--taille-code (chemin)
  "Réglage de la taille du code pour le bloc CHEMIN."
  (list :etiquette "Taille du code" :chemin chemin :cle "monofontoptions"
        :type 'choix :option "Scale" :liste t :special 'taille-code
        :defaut "100 %"
        :choix '(("95 %" . "0.95") ("90 %" . "0.9") ("85 %" . "0.85")
                 ("80 %" . "0.8") ("75 %" . "0.75") ("70 %" . "0.7"))
        :note "Réduit tout le texte à chasse fixe (blocs de code et `code` en ligne)."))

(defun metal-quarto--marge-cote (etiquette option)
  "Réglage de la marge OPTION (top, bottom…) sous le libellé ETIQUETTE."
  (list :etiquette etiquette :chemin '("format" "pdf") :cle "geometry"
        :type 'choix :option option :liste t
        :choix metal-quarto--choix-cm :defaut "comme les marges"))

(defconst metal-quarto-reglages-document
  `(("Titre et date" t
     ,metal-quarto--reglage-format-date)

    ("Page" t
     (:etiquette "Format du papier" :chemin ("format" "pdf") :cle "papersize"
      :type choix :defaut "Lettre US"
      :choix (("Lettre US" . "letter") ("A4" . "a4") ("Légal US" . "legal")
              ("A5" . "a5") ("B5" . "b5")))
     (:etiquette "Orientation" :chemin ("format" "pdf") :cle "geometry"
      :type choix :option "landscape" :drapeau t :liste t :defaut "portrait"
      :choix (("Paysage" . "landscape")))
     (:etiquette "Marges" :chemin ("format" "pdf") :cle "geometry"
      :type choix :option "margin" :liste t :choix ,metal-quarto--choix-cm
      :defaut "LaTeX, larges")
     ,(metal-quarto--marge-cote "Marge du haut" "top")
     ,(metal-quarto--marge-cote "Marge du bas" "bottom")
     ,(metal-quarto--marge-cote "Marge de gauche" "left")
     ,(metal-quarto--marge-cote "Marge de droite" "right")
     (:etiquette "Colonnes" :chemin ("format" "pdf") :cle "classoption"
      :type choix :option "twocolumn" :drapeau t :liste t :defaut "une"
      :choix (("Deux colonnes" . "twocolumn")))
     (:etiquette "Recto verso" :chemin ("format" "pdf") :cle "classoption"
      :type bool :option "twoside" :drapeau t :liste t :defaut nil
      :note "Marges intérieure et extérieure alternées, pour l'impression reliée.")
     (:etiquette "En-tête et pied de page" :chemin ("format" "pdf")
      :cle "pagestyle" :type choix :defaut "numéro de page"
      :choix (("Numéro de page seulement" . "plain")
              ("Titre courant en haut" . "headings")
              ("Aucun (pages nues)" . "empty"))))

    ("Texte et polices" t
     (:etiquette "Police du texte" :chemin ("format" "pdf") :cle "mainfont"
      :type police :genre texte :defaut "Latin Modern Roman")
     (:etiquette "Police sans empattement" :chemin ("format" "pdf")
      :cle "sansfont" :type police :genre sans :defaut "Latin Modern Sans"
      :note "Sert aux titres des classes KOMA (article, rapport, livre).")
     (:etiquette "Police du code" :chemin ("format" "pdf") :cle "monofont"
      :type police :genre code :defaut "Latin Modern Mono")
     ;; Les classes KOMA (scrartcl, scrreprt, scrbook) acceptent toute taille.
     (:etiquette "Taille du texte" :chemin ("format" "pdf") :cle "fontsize"
      :type choix :defaut "11 pt"
      :choix (("9 pt" . "9pt") ("9,5 pt" . "9.5pt") ("10 pt" . "10pt")
              ("10,5 pt" . "10.5pt") ("11 pt" . "11pt") ("11,5 pt" . "11.5pt")
              ("12 pt" . "12pt") ("13 pt" . "13pt") ("14 pt" . "14pt")
              ("16 pt" . "16pt")))
     (:etiquette "Interligne" :chemin ("format" "pdf") :cle "linestretch"
      :type choix :defaut "simple"
      :choix (("Simple" . "1") ("1,1" . "1.1") ("1,15" . "1.15")
              ("1,25" . "1.25") ("1,5" . "1.5") ("1,75" . "1.75")
              ("Double" . "2")))
     (:etiquette "Paragraphes" :chemin ("format" "pdf") :cle "indent"
      :type choix :defaut "espacés, sans retrait"
      :choix (("Retrait de première ligne" . "true")
              ("Espacés, sans retrait" . "false"))))

    ("Titres et structure" nil
     (:etiquette "Type de document" :chemin ("format" "pdf")
      :cle "documentclass" :type choix :defaut "article"
      :choix (("Article" . "scrartcl") ("Rapport (chapitres)" . "scrreprt")
              ("Livre" . "scrbook")))
     (:etiquette "Division principale" :chemin ("format" "pdf")
      :cle "top-level-division" :type choix :defaut "selon le type"
      :choix (("Section" . "section") ("Chapitre" . "chapter")
              ("Partie" . "part"))
      :note "Ce que devient un titre « # » : section, chapitre ou partie.")
     (:etiquette "Sections numérotées" :chemin ("format" "pdf")
      :cle "number-sections" :type bool :defaut nil)
     (:etiquette "Profondeur de numérotation" :chemin ("format" "pdf")
      :cle "number-depth" :type choix :defaut "tous les niveaux"
      :choix ,metal-quarto--choix-profondeur))

    ("Table des matières" nil
     (:etiquette "Table des matières" :chemin ("format" "pdf") :cle "toc"
      :type bool :defaut nil)
     (:etiquette "Profondeur de la table" :chemin ("format" "pdf")
      :cle "toc-depth" :type choix :defaut "3 niveaux"
      :choix ,metal-quarto--choix-profondeur)
     (:etiquette "Liste des figures" :chemin ("format" "pdf") :cle "lof"
      :type bool :defaut nil)
     (:etiquette "Liste des tableaux" :chemin ("format" "pdf") :cle "lot"
      :type bool :defaut nil))

    ("Liens et couleurs" nil
     (:etiquette "Liens en couleur" :chemin ("format" "pdf")
      :cle "colorlinks" :type oui-non)
     (:etiquette "Renvois internes" :chemin ("format" "pdf") :cle "linkcolor"
      :type choix :choix ,metal-quarto--choix-couleurs)
     (:etiquette "Adresses web" :chemin ("format" "pdf") :cle "urlcolor"
      :type choix :choix ,metal-quarto--choix-couleurs)
     (:etiquette "Citations" :chemin ("format" "pdf") :cle "citecolor"
      :type choix :choix ,metal-quarto--choix-couleurs))

    ("Figures et tableaux" nil
     (:etiquette "Placement des figures" :chemin ("format" "pdf")
      :cle "fig-pos" :type choix :defaut "flottant"
      :choix (("Ici exactement" . "H") ("Flottant (LaTeX décide)" . "htbp")
              ("En haut de page" . "t")))
     (:etiquette "Alignement des figures" :chemin ("format" "pdf")
      :cle "fig-align" :type choix :defaut "centré"
      :choix (("Centré" . "center") ("À gauche" . "left")
              ("À droite" . "right")))
     (:etiquette "Légende des figures" :chemin ("format" "pdf")
      :cle "fig-cap-location" :type choix :defaut "en dessous"
      :choix (("En dessous" . "bottom") ("Au-dessus" . "top")
              ("Dans la marge" . "margin")))
     (:etiquette "Légende des tableaux" :chemin ("format" "pdf")
      :cle "tbl-cap-location" :type choix :defaut "au-dessus"
      :choix (("Au-dessus" . "top") ("En dessous" . "bottom")
              ("Dans la marge" . "margin"))))

    ("Code" nil
     (:etiquette "Fond gris du code" :chemin ("format" "pdf")
      :cle "code-block-bg" :type oui-non)
     (:etiquette "Filet à gauche du code" :chemin ("format" "pdf")
      :cle "code-block-border-left" :type oui-non)
     (:etiquette "Coloration du code" :chemin ("format" "pdf")
      :cle "highlight-style" :type choix :choix ,metal-quarto--choix-coloration)
     ,(metal-quarto--taille-code '("format" "pdf"))
     (:etiquette "Exécuter le code" :chemin ("execute") :cle "enabled"
      :type bool :defaut t)
     (:etiquette "Afficher le code exécuté" :chemin ("execute") :cle "echo"
      :type bool :defaut t)
     (:etiquette "Afficher les avertissements" :chemin ("execute")
      :cle "warning" :type bool :defaut t))

    ("Langue et bibliographie" nil
     (:etiquette "Langue du document" :chemin nil :cle "lang" :type choix
      :defaut "anglais"
      :choix (("Français" . "fr") ("Français (Canada)" . "fr-CA")
              ("Français (France)" . "fr-FR") ("Anglais" . "en")
              ("Anglais (États-Unis)" . "en-US")
              ("Anglais (Royaume-Uni)" . "en-GB"))
      :note "Règle la césure et les libellés (« Table des matières », « Figure »…).")
     (:etiquette "Fichier de références" :chemin nil :cle "bibliography"
      :type fichier :extension "bib" :defaut "aucun")
     (:etiquette "Style de citation" :chemin nil :cle "csl"
      :type fichier :extension "csl" :defaut "Chicago auteur-date")
     (:etiquette "Moteur des citations" :chemin ("format" "pdf")
      :cle "cite-method" :type choix :defaut "citeproc"
      :choix (("Citeproc (style CSL)" . "citeproc") ("BibLaTeX" . "biblatex")
              ("Natbib" . "natbib")))
     (:etiquette "Citations cliquables" :chemin nil :cle "link-citations"
      :type oui-non))

    ("Avancé" nil
     (:etiquette "Garder le fichier .tex" :chemin ("format" "pdf")
      :cle "keep-tex" :type bool :defaut nil)))
  "Réglages proposés pour un document PDF, par section.")

(defconst metal-quarto-reglages-presentation
  `(("Titre et date" t
     ,metal-quarto--reglage-format-date)

    ("Thème et format" t
     (:etiquette "Thème (PDF)" :chemin ("format" "beamer") :cle "theme"
      :type special :special theme-beamer)
     (:etiquette "Couleurs du thème" :chemin ("format" "beamer")
      :cle "colortheme" :type choix :defaut "celles du thème"
      :choix (("Albatross (sombre)" . "albatross") ("Beaver" . "beaver")
              ("Beetle" . "beetle") ("Crane" . "crane")
              ("Dolphin" . "dolphin") ("Fly" . "fly") ("Orchid" . "orchid")
              ("Rose" . "rose") ("Seagull" . "seagull") ("Whale" . "whale")
              ("Wolverine" . "wolverine"))
      :note "Peu d'effet avec metropolis, qui a ses propres couleurs.")
     (:etiquette "Style des polices" :chemin ("format" "beamer")
      :cle "fonttheme" :type choix :defaut "celui du thème"
      :choix (("Sans empattement" . "default") ("Avec empattement" . "serif")
              ("Titres en gras" . "structurebold")
              ("Titres en italique" . "structureitalicserif")
              ("Titres en petites capitales" . "structuresmallcapsserif")))
     (:etiquette "Format d'écran" :chemin ("format" "beamer")
      :cle "aspectratio" :type choix :defaut "4:3"
      :choix (("16:9" . "169") ("16:10" . "1610") ("4:3" . "43")))
     ;; Beamer n'accepte que ces tailles (options de la classe).
     (:etiquette "Taille du texte" :chemin ("format" "beamer")
      :cle "fontsize" :type choix :defaut "11 pt"
      :choix (("8 pt" . "8pt") ("9 pt" . "9pt") ("10 pt" . "10pt")
              ("11 pt" . "11pt") ("12 pt" . "12pt") ("14 pt" . "14pt")
              ("17 pt" . "17pt") ("20 pt" . "20pt")))
     (:etiquette "Police du texte" :chemin ("format" "beamer")
      :cle "sansfont" :type police :genre sans :special police-beamer
      :defaut "celle du thème"
      :note "Beamer compose le texte sans empattement : c'est cette police qui compte.")
     (:etiquette "Police du code" :chemin ("format" "beamer") :cle "monofont"
      :type police :genre code :defaut "Latin Modern Mono"))

    ("Options de metropolis" nil
     (:etiquette "Numéro des diapositives" :chemin ("format" "beamer")
      :cle "themeoptions" :type choix :option "numbering" :liste t
      :defaut "numéro seul"
      :choix (("Numéro seul (3)" . "counter") ("Numéro sur total (3/12)" . "fraction")
              ("Aucun" . "none"))
      :note "Ces options n'agissent qu'avec le thème metropolis.")
     (:etiquette "Barre de progression" :chemin ("format" "beamer")
      :cle "themeoptions" :type choix :option "progressbar" :liste t
      :defaut "aucune"
      :choix (("Aucune" . "none") ("Sous le titre" . "frametitle")
              ("En haut" . "head") ("En bas" . "foot")))
     (:etiquette "Diapositives de section" :chemin ("format" "beamer")
      :cle "themeoptions" :type choix :option "sectionpage" :liste t
      :defaut "avec barre de progression"
      :choix (("Avec barre de progression" . "progressbar")
              ("Titre seul" . "simple") ("Aucune" . "none")))
     (:etiquette "Fond" :chemin ("format" "beamer")
      :cle "themeoptions" :type choix :option "background" :liste t
      :defaut "clair"
      :choix (("Clair" . "light") ("Sombre" . "dark")))
     (:etiquette "Blocs" :chemin ("format" "beamer")
      :cle "themeoptions" :type choix :option "block" :liste t
      :defaut "transparents"
      :choix (("Transparents" . "transparent") ("Fond coloré" . "fill"))))

    ("Structure" nil
     (:etiquette "Niveau des diapositives" :chemin ("format" "beamer")
      :cle "slide-level" :type choix :defaut "selon le document"
      :choix (("# (titre 1)" . "1") ("## (titre 2)" . "2")
              ("### (titre 3)" . "3"))
      :note "Le niveau de titre qui ouvre une nouvelle diapositive.")
     (:etiquette "Diapositives de section" :chemin ("format" "beamer")
      :cle "section-titles" :type bool :defaut t)
     (:etiquette "Table des matières" :chemin ("format" "beamer") :cle "toc"
      :type bool :defaut nil)
     (:etiquette "Sections numérotées" :chemin ("format" "beamer")
      :cle "number-sections" :type bool :defaut nil)
     (:etiquette "Listes progressives" :chemin ("format" "beamer")
      :cle "incremental" :type bool :defaut nil)
     (:etiquette "Langue" :chemin nil :cle "lang" :type choix
      :defaut "anglais"
      :choix (("Français" . "fr") ("Français (Canada)" . "fr-CA")
              ("Anglais" . "en") ("Anglais (États-Unis)" . "en-US"))))

    ("Code" nil
     (:etiquette "Coloration du code" :chemin ("format" "beamer")
      :cle "highlight-style" :type choix :choix ,metal-quarto--choix-coloration)
     ,(metal-quarto--taille-code '("format" "beamer"))
     (:etiquette "Exécuter le code" :chemin ("execute") :cle "enabled"
      :type bool :defaut t)
     (:etiquette "Afficher le code exécuté" :chemin ("execute") :cle "echo"
      :type bool :defaut t))

    ("Diaporama HTML" nil
     (:etiquette "Thème" :chemin nil :cle "metal-theme-html"
      :type special :special theme-html)
     (:etiquette "Transition" :chemin ("metal-diaporama") :cle "transition"
      :type choix :defaut "aucune"
      :choix (("Aucune" . "none") ("Fondu" . "fade") ("Glissement" . "slide")
              ("Convexe" . "convex") ("Concave" . "concave")
              ("Zoom" . "zoom")))
     (:etiquette "Numéro des diapositives" :chemin ("metal-diaporama")
      :cle "slide-number" :type bool :defaut t)
     (:etiquette "Flèches de navigation" :chemin ("metal-diaporama")
      :cle "controls" :type bool :defaut t)
     (:etiquette "Barre de progression" :chemin ("metal-diaporama")
      :cle "progress" :type bool :defaut t)
     (:etiquette "Contenu centré verticalement" :chemin ("metal-diaporama")
      :cle "center" :type bool :defaut t)
     (:etiquette "Listes progressives" :chemin ("metal-diaporama")
      :cle "incremental" :type bool :defaut nil))

    ("Avancé" nil
     (:etiquette "Garder le fichier .tex" :chemin ("format" "beamer")
      :cle "keep-tex" :type bool :defaut nil)))
  "Réglages proposés pour une présentation, par section.")

;;; ─── Lecture et écriture d'un réglage ───────────────────────────────

(defvar-local metal-quarto--reglages-source nil
  "Tampon .qmd édité par ce panneau.")

(defun metal-quarto--reglage-choix (r)
  "Liste (LIBELLÉ . VALEUR) du réglage R, « Par défaut » compris."
  (let ((choix
         (pcase (plist-get r :type)
           ('special
            (pcase (plist-get r :special)
              ('theme-beamer (mapcar (lambda (x) (cons x x))
                                     metal-quarto-themes-beamer))
              ('theme-html (mapcar (lambda (x) (cons x x))
                                   metal-quarto-themes-revealjs))))
           ('oui-non '(("Oui" . "true") ("Non" . "false")))
           ('fichier
            (let* ((ext (plist-get r :extension))
                   (dir (and (buffer-file-name metal-quarto--reglages-source)
                             (file-name-directory
                              (buffer-file-name metal-quarto--reglages-source))))
                   (fichiers (and dir (directory-files
                                       dir nil (format "\\.%s\\'" ext)))))
              (or (mapcar (lambda (f) (cons f f)) fichiers)
                  (list (cons (format "(aucun fichier .%s dans le dossier)" ext)
                              nil)))))
           (_ (plist-get r :choix)))))
    (if (or (plist-get r :fixe) (eq (plist-get r :type) 'special))
        choix
      (cons (cons (if (plist-get r :defaut)
                      (format "Par défaut (%s)" (plist-get r :defaut))
                    "Par défaut")
                  nil)
            ;; Un fichier absent n'a qu'un seul choix nil : pas de doublon.
            (cl-remove-if-not #'cdr choix)))))

(defun metal-quarto--reglage-brut (r)
  "Valeur écrite dans l'en-tête pour le réglage R (chaîne), ou nil."
  (let ((chemin (plist-get r :chemin))
        (cle (plist-get r :cle)))
    (cond
     ((eq (plist-get r :special) 'theme-beamer)
      (or (metal-quarto--yaml-lire chemin "theme") "default"))
     ((eq (plist-get r :special) 'theme-html) (metal-quarto--theme-html))
     ((eq (plist-get r :special) 'police-beamer)
      (metal-quarto--police-beamer-lire))
     ((plist-get r :liste)
      (metal-quarto--option-lire chemin cle (plist-get r :option)
                                 (plist-get r :drapeau)))
     (t (metal-quarto--yaml-lire chemin cle)))))

(defun metal-quarto--reglage-lire (r)
  "Valeur actuelle du réglage R dans le tampon courant.
Pour une case à cocher : t ou nil (la valeur par défaut si la clé est
absente).  Pour une liste : la chaîne de l'en-tête, ou nil si absente."
  (let ((v (save-restriction
             ;; Polymode restreint le tampon au bloc courant : l'en-tête
             ;; peut se trouver hors de la zone visible.
             (widen)
             (metal-quarto--reglage-brut r))))
    (pcase (plist-get r :type)
      ('bool (cond ((plist-get r :drapeau) (and v t))
                   (v (and (member v '("true" "yes" "on")) t))
                   (t (plist-get r :defaut))))
      ('oui-non (and v (if (member v '("true" "yes" "on")) "true" "false")))
      (_ v))))

(defun metal-quarto--reglage-ecrire (r valeur)
  "Écrire VALEUR du réglage R dans le tampon courant (nil : retirer la clé)."
  (save-restriction
    (widen)                             ; voir `metal-quarto--reglage-lire'
    (metal-quarto--reglage-ecrire-1 r valeur)))

(defun metal-quarto--reglage-ecrire-1 (r valeur)
  "Corps de `metal-quarto--reglage-ecrire', tampon élargi."
  (let ((chemin (plist-get r :chemin))
        (cle (plist-get r :cle))
        (bool (eq (plist-get r :type) 'bool)))
    (cond
     ((eq (plist-get r :special) 'theme-beamer)
      (metal-quarto--ecrire-theme-beamer valeur))
     ((eq (plist-get r :special) 'theme-html)
      (metal-quarto--ecrire-theme-html valeur))
     ((eq (plist-get r :special) 'police-beamer)
      (metal-quarto--police-beamer-ecrire valeur))
     ((eq (plist-get r :special) 'taille-code)
      (metal-quarto--option-ecrire chemin cle "Scale" nil valeur)
      ;; Les options de police ne s'appliquent qu'à une police nommée :
      ;; sans `monofont', on nomme celle que LaTeX utilise déjà.
      (when (and valeur (null (metal-quarto--yaml-lire chemin "monofont")))
        (metal-quarto--yaml-ecrire chemin "monofont" "Latin Modern Mono")))
     ((plist-get r :liste)
      (metal-quarto--option-ecrire chemin cle (plist-get r :option)
                                   (plist-get r :drapeau)
                                   (if bool (and valeur (plist-get r :option))
                                     valeur)))
     (bool (metal-quarto--yaml-ecrire chemin cle (if valeur "true" "false")))
     ((null valeur) (metal-quarto--yaml-retirer chemin cle))
     (t (metal-quarto--yaml-ecrire chemin cle
                                   (metal-quarto--yaml-valeur valeur))))))

;;; ─── Auteur et date ─────────────────────────────────────────────────
;;
;; L'auteur et la date sont du texte : ils se modifient directement dans
;; l'en-tête visible du document.  Le panneau se contente d'ajouter les
;; lignes absentes d'un document créé avant qu'elles fassent partie des
;; modèles.

(declare-function metal-quarto--auteur "metal-quarto")

(defun metal-quarto--champs-absents ()
  "Champs « author » et « date » absents de l'en-tête du tampon courant."
  (save-restriction
    (widen)
    (cl-remove-if (lambda (cle) (metal-quarto--yaml-ligne-cle
                                 (metal-quarto--yaml-bloc nil) cle))
                  '("author" "date"))))

(defun metal-quarto--ajouter-champs (champs)
  "Ajouter les CHAMPS (« author », « date ») à l'en-tête, sous le titre."
  (save-restriction
    (widen)
    (let* ((bloc (metal-quarto--yaml-bloc nil))
           (apres (or (metal-quarto--yaml-ligne-cle bloc "subtitle")
                      (metal-quarto--yaml-ligne-cle bloc "title"))))
      (save-excursion
        (goto-char (if apres (cdr apres) (nth 1 bloc)))
        (dolist (cle champs)
          (insert (if (equal cle "author")
                      (format "author: \"%s\"\n"
                              (if (fboundp 'metal-quarto--auteur)
                                  (metal-quarto--auteur)
                                "Auteur"))
                    "date: today\n")))))))

(defun metal-quarto--inserer-champs-absents (source)
  "Proposer, dans le panneau, d'ajouter l'auteur et la date absents de SOURCE."
  (let ((absents (with-current-buffer source (metal-quarto--champs-absents))))
    (when absents
      (widget-insert "    "
                     (propertize
                      (format "%s absent%s de l'en-tête  "
                              (if (cdr absents) "Auteur et date"
                                (if (equal (car absents) "author") "Auteur" "Date"))
                              (if (cdr absents) "s" ""))
                      'face 'shadow))
      (widget-create 'push-button
                     :notify (lambda (&rest _)
                               (with-current-buffer source
                                 (metal-quarto--ajouter-champs absents))
                               (message "Ajouté à l'en-tête : %s — modifiez-le directement dans le document"
                                        (mapconcat #'identity absents ", "))
                               (metal-quarto--reglages-redessiner))
                     " Ajouter ")
      (widget-insert "\n"))))

;;; ─── Choix d'une police ─────────────────────────────────────────────

(defun metal-quarto--police-installee-p (famille)
  "Non nil si FAMILLE est une police du système (aperçu possible)."
  (and (display-graphic-p)
       (member famille (metal-quarto--polices-systeme))))

(defvar metal-quarto--polices-systeme-cache nil)

(defun metal-quarto--polices-systeme ()
  "Familles de polices installées sur le système (liste triée, sans doublons)."
  (or metal-quarto--polices-systeme-cache
      (setq metal-quarto--polices-systeme-cache
            (and (display-graphic-p)
                 (sort (delete-dups
                        (cl-remove-if
                         (lambda (f) (string-match-p "\\`[.@]" f))
                         (mapcar (lambda (f) (if (symbolp f) (symbol-name f) f))
                                 (font-family-list))))
                       #'string-collate-lessp)))))

(defun metal-quarto--police-libelle (valeur r)
  "Libellé de la police VALEUR pour le réglage R, avec aperçu si possible."
  (if (null valeur)
      (format "Par défaut (%s)" (plist-get r :defaut))
    (let* ((portable (cl-find valeur metal-quarto-polices-portables
                              :key #'cadr :test #'equal))
           (libelle (if portable (car portable)
                      (format "%s — police du système, non portable" valeur))))
      (if (metal-quarto--police-installee-p valeur)
          (propertize libelle 'face (list :family valeur))
        libelle))))

(defun metal-quarto--police-candidats (r)
  "Candidats (LIBELLÉ . VALEUR) pour choisir la police du réglage R.
VALEUR est un nom de police, nil (défaut) ou (:famille TEXTE SANS CODE)."
  (let* ((genre (plist-get r :genre))
         (groupe (lambda (s g) (propertize s 'metal-groupe g)))
         (apercu (lambda (s famille)
                   (if (metal-quarto--police-installee-p famille)
                       (propertize s 'face (list :family famille)) s)))
         (portables (cl-remove-if-not
                     (lambda (p)
                       (or (eq (nth 2 p) genre)
                           ;; Le texte peut aussi être sans empattement, et
                           ;; celui d'une présentation, avec empattement.
                           (and (eq genre 'texte) (eq (nth 2 p) 'sans))
                           (and (plist-get r :special) (eq (nth 2 p) 'texte))))
                     metal-quarto-polices-portables))
         (cands (list (cons (funcall groupe
                                     (format "Par défaut (%s)" (plist-get r :defaut))
                                     "Défaut")
                            nil))))
    (when (and (eq genre 'texte) (not (plist-get r :special)))
      (dolist (f metal-quarto-familles-assorties)
        (push (cons (funcall groupe (car f) "Familles assorties (texte, sans, code)")
                    (cons :famille (cdr f)))
              cands)))
    (dolist (p portables)
      (push (cons (funcall groupe (funcall apercu (car p) (cadr p))
                           "Polices portables (TeX Live, MiKTeX)")
                  (cadr p))
            cands))
    (let ((connues (mapcar #'cadr metal-quarto-polices-portables)))
      (dolist (f (metal-quarto--polices-systeme))
        (unless (member f connues)
          (push (cons (funcall groupe (funcall apercu f f)
                               "Polices du système (non portables)")
                      f)
                cands))))
    (nreverse cands)))

(defun metal-quarto--police-choisir (r)
  "Demander une police pour le réglage R ; retourne (VALEUR) ou nil si abandon."
  (let* ((cands (metal-quarto--police-candidats r))
         (table (lambda (chaine pred action)
                  (if (eq action 'metadata)
                      `(metadata
                        (group-function
                         . ,(lambda (c transformer)
                              (if transformer c
                                (get-text-property 0 'metal-groupe c))))
                        (display-sort-function . identity)
                        (cycle-sort-function . identity))
                    (complete-with-action action cands chaine pred))))
         (choix (completing-read (format "%s : " (plist-get r :etiquette))
                                 table nil t)))
    (let ((c (assoc choix cands)))
      (and c (list (cdr c))))))

;;; ─── Le panneau ─────────────────────────────────────────────────────

(defvar-local metal-quarto--reglages-widgets nil
  "Liste (RÉGLAGE . WIDGET) des réglages visibles du panneau.")

(defvar-local metal-quarto--reglages-attente nil
  "Table RÉGLAGE → VALEUR des choix faits dans le panneau, pas encore appliqués.")

(defvar metal-quarto-reglages-sections-etat (make-hash-table :test #'equal)
  "Sections ouvertes (t) ou fermées (:ferme), par titre, pour la session.")

(defface metal-quarto-reglages-titre
  '((t :inherit bold :height 1.25))
  "Titre du panneau des réglages."
  :group 'metal-quarto)

(defface metal-quarto-reglages-section
  '((t :inherit bold :height 1.1))
  "Titre d'une section du panneau des réglages."
  :group 'metal-quarto)

(defface metal-quarto-reglages-etiquette
  '((t :inherit default))
  "Étiquette d'un réglage."
  :group 'metal-quarto)

(defun metal-quarto--reglages-sections ()
  "Sections de réglages applicables au document courant."
  (if (metal-quarto--beamer-p)
      metal-quarto-reglages-presentation
    metal-quarto-reglages-document))

(defun metal-quarto--section-ouverte-p (section)
  "Non nil si SECTION (TITRE OUVERTE . RÉGLAGES) est dépliée."
  (let ((etat (gethash (car section) metal-quarto-reglages-sections-etat)))
    (if etat (eq etat t) (nth 1 section))))

(defun metal-quarto--widget-valeur (w)
  "Valeur choisie dans le widget W."
  (if (widget-get w :metal-police)
      (widget-get w :metal-valeur)
    (widget-value w)))

(defun metal-quarto--reglages-recolter ()
  "Ranger dans la table d'attente les valeurs des widgets visibles."
  (dolist (rw metal-quarto--reglages-widgets)
    (puthash (car rw) (metal-quarto--widget-valeur (cdr rw))
             metal-quarto--reglages-attente)))

(defun metal-quarto--reglages-valeur (r)
  "Valeur à montrer pour R : celle choisie dans le panneau, sinon l'actuelle."
  (let ((v (gethash r metal-quarto--reglages-attente 'absent)))
    (if (eq v 'absent)
        (with-current-buffer metal-quarto--reglages-source
          (metal-quarto--reglage-lire r))
      v)))

(defun metal-quarto--reglages-en-suspens ()
  "Nombre de choix du panneau qui diffèrent de l'en-tête."
  (metal-quarto--reglages-recolter)
  (let ((n 0) (source metal-quarto--reglages-source))
    (maphash (lambda (r v)
               (unless (equal v (with-current-buffer source
                                  (metal-quarto--reglage-lire r)))
                 (cl-incf n)))
             metal-quarto--reglages-attente)
    n))

(defun metal-quarto--reglages-redessiner ()
  "Redessiner le panneau (choix en attente et position gardés), en différé.
Le redessin est appelé depuis l'action d'un bouton : effacer le tampon
pendant que `widget-button-click' manipule encore ce bouton provoque des
erreurs.  On laisse donc le clic se terminer avant de redessiner."
  (run-at-time 0 nil #'metal-quarto--reglages-redessiner-maintenant
               (current-buffer)))

(defun metal-quarto--reglages-redessiner-maintenant (tampon)
  "Redessiner le panneau TAMPON tout de suite."
  (when (buffer-live-p tampon)
    (with-current-buffer tampon
      (let* ((fenetre (get-buffer-window tampon))
             (pos (if fenetre (window-point fenetre) (point)))
             (ligne (line-number-at-pos pos))
             (colonne (save-excursion (goto-char pos) (current-column))))
        (metal-quarto--reglages-recolter)
        (metal-quarto--reglages-dessiner)
        (goto-char (point-min))
        (forward-line (1- ligne))
        (move-to-column colonne)
        (when fenetre (set-window-point fenetre (point)))))))

(defun metal-quarto--basculer-section (titre)
  "Replier ou déplier la section TITRE."
  (let ((section (assoc titre (with-current-buffer metal-quarto--reglages-source
                                (metal-quarto--reglages-sections)))))
    (puthash titre (if (metal-quarto--section-ouverte-p section) :ferme t)
             metal-quarto-reglages-sections-etat)
    (metal-quarto--reglages-redessiner)))

(defun metal-quarto--toutes-sections (ouvrir)
  "Ouvrir (OUVRIR non nil) ou fermer toutes les sections."
  (dolist (s (with-current-buffer metal-quarto--reglages-source
               (metal-quarto--reglages-sections)))
    (puthash (car s) (if ouvrir t :ferme) metal-quarto-reglages-sections-etat))
  (metal-quarto--reglages-redessiner))

(defun metal-quarto--police-action (w r)
  "Choisir une nouvelle police pour le réglage R (widget W)."
  (let ((choix (metal-quarto--police-choisir r)))
    (when choix
      (metal-quarto--reglages-recolter)
      (let ((v (car choix)))
        (if (eq (car-safe v) :famille)
            ;; Une famille règle les trois polices du document.
            (let ((sections (with-current-buffer metal-quarto--reglages-source
                              (metal-quarto--reglages-sections))))
              (cl-loop for cle in '("mainfont" "sansfont" "monofont")
                       for police in (cdr v)
                       do (dolist (s sections)
                            (dolist (x (cddr s))
                              (when (and (equal (plist-get x :cle) cle)
                                         (eq (plist-get x :type) 'police))
                                (puthash x police
                                         metal-quarto--reglages-attente))))))
          (puthash r v metal-quarto--reglages-attente)))
      (ignore w)
      ;; Les widgets portent les anciennes valeurs : ne pas les récolter.
      (setq metal-quarto--reglages-widgets nil)
      (metal-quarto--reglages-redessiner))))

(defun metal-quarto--inserer-reglage (r largeur)
  "Insérer la ligne du réglage R (étiquettes alignées sur LARGEUR)."
  (let ((valeur (metal-quarto--reglages-valeur r))
        (etiquette (plist-get r :etiquette)))
    (widget-insert
     "    " (propertize etiquette 'face 'metal-quarto-reglages-etiquette)
     (make-string (max 1 (- (+ largeur 3) (string-width etiquette))) ?\s))
    (push
     (cons r
           (pcase (plist-get r :type)
             ('bool
              (prog1 (widget-create 'checkbox (and valeur t))
                (widget-insert "\n")))
             ('police
              (prog1 (widget-create
                      'link
                      :metal-police t :metal-valeur valeur
                      :button-prefix "" :button-suffix ""
                      :button-face 'widget-button
                      :format "%[%t%]"
                      :tag (concat (metal-quarto--police-libelle valeur r) " ▾")
                      :help-echo "Choisir une police"
                      :notify (lambda (w &rest _) (metal-quarto--police-action w r)))
                (widget-insert "\n")))
             (_
              (let* ((choix (metal-quarto--reglage-choix r))
                     (connu (rassoc valeur choix))
                     (choix (if (or connu (null valeur)) choix
                              (append choix
                                      (list (cons (format "%s (actuel)" valeur)
                                                  valeur))))))
                (apply #'widget-create 'menu-choice
                       :tag "" :format "%[%v%]\n"
                       :value valeur
                       (mapcar (lambda (c)
                                 (list 'const :tag (car c) :format "%t" (cdr c)))
                               choix))))))
     metal-quarto--reglages-widgets)
    (when (plist-get r :note)
      (widget-insert (make-string (+ largeur 7) ?\s)
                     (propertize (plist-get r :note) 'face 'shadow) "\n"))))

(defun metal-quarto--reglages-dessiner ()
  "Dessiner le contenu du panneau courant."
  (let* ((source metal-quarto--reglages-source)
         (sections (with-current-buffer source (metal-quarto--reglages-sections)))
         (presentation (with-current-buffer source (metal-quarto--beamer-p)))
         (largeur (apply #'max
                         (mapcar (lambda (r) (string-width (plist-get r :etiquette)))
                                 (apply #'append (mapcar #'cddr sections))))))
    (let ((inhibit-read-only t))
      (remove-overlays)
      (erase-buffer))
    (setq metal-quarto--reglages-widgets nil)
    (widget-insert (propertize (if presentation "Réglages de la présentation"
                                 "Réglages du document")
                               'face 'metal-quarto-reglages-titre)
                   "\n"
                   (propertize (buffer-name source) 'face 'shadow)
                   "\n\n  ")
    (widget-create 'push-button
                   :notify (lambda (&rest _) (metal-quarto-reglages-appliquer))
                   " Appliquer ")
    (widget-insert " ")
    (widget-create 'push-button
                   :notify (lambda (&rest _) (metal-quarto-reglages-retablir))
                   " Rétablir ")
    (widget-insert " ")
    (widget-create 'push-button
                   :notify (lambda (&rest _) (metal-quarto-reglages-fermer))
                   " Fermer ")
    (widget-insert "      ")
    (widget-create 'link :button-prefix "" :button-suffix "" :format "%[%t%]"
                   :tag "Tout ouvrir"
                   :notify (lambda (&rest _) (metal-quarto--toutes-sections t)))
    (widget-insert " · ")
    (widget-create 'link :button-prefix "" :button-suffix "" :format "%[%t%]"
                   :tag "Tout fermer"
                   :notify (lambda (&rest _) (metal-quarto--toutes-sections nil)))
    (widget-insert "\n")
    (dolist (s sections)
      (let ((ouverte (metal-quarto--section-ouverte-p s))
            (titre (car s)))
        (widget-insert "\n")
        (widget-create 'link :button-prefix "" :button-suffix ""
                       :format "%[%t%]"
                       :button-face 'metal-quarto-reglages-section
                       :tag (concat (if ouverte "▾ " "▸ ") titre)
                       :help-echo (if ouverte "Replier la section"
                                    "Déplier la section")
                       :notify (lambda (&rest _)
                                 (metal-quarto--basculer-section titre)))
        (widget-insert "\n")
        (when ouverte
          (when (equal titre "Titre et date")
            (metal-quarto--inserer-champs-absents source))
          (dolist (r (cddr s))
            (metal-quarto--inserer-reglage r largeur))
          (when (equal titre "Avancé")
            (widget-insert "    ")
            ;; Effet immédiat, sans « Appliquer » : ne change que l'affichage.
            (widget-create 'checkbox
                           :notify (lambda (w &rest _)
                                     (when (buffer-live-p source)
                                       (with-current-buffer source
                                         (metal-quarto-entete-afficher-yaml
                                          (widget-value w)))))
                           (with-current-buffer source
                             (metal-quarto-entete-yaml-affiche-p)))
            (widget-insert
             " Afficher l'en-tête YAML complet dans le document\n"
             (propertize
              "        Pour l'utilisateur expérimenté qui édite le YAML lui-même,\n        à ses risques : une erreur d'indentation ou de syntaxe peut\n        empêcher la production du document."
              'face 'shadow)
             "\n")))))
    (setq metal-quarto--reglages-widgets (nreverse metal-quarto--reglages-widgets))
    (widget-insert
     "\n"
     (propertize
      "  Cliquez sur une valeur pour la changer ; « Par défaut » retire la clé\n  de l'en-tête.  « Appliquer » écrit les réglages (C-/ dans le document\n  pour annuler).  Les polices « portables » sont livrées avec TeX Live\n  et MiKTeX : un document qui n'utilise qu'elles se produit partout."
      'face 'shadow)
     "\n")
    (widget-setup)))

;;;###autoload
(defun metal-quarto-reglages ()
  "Ouvrir le panneau des réglages de mise en page du document courant."
  (interactive)
  (let ((source (or (buffer-base-buffer) (current-buffer))))
    (unless (with-current-buffer source (metal-quarto--fm-bornes))
      (user-error "Ce document n'a pas d'en-tête : insérez-en un (➕ ▸ En-tête YAML)"))
    (let ((panneau (get-buffer-create (format "*Réglages — %s*"
                                              (buffer-name source)))))
      (with-current-buffer panneau
        (let ((inhibit-read-only t))
          (kill-all-local-variables)
          (remove-overlays)
          (erase-buffer))
        (setq metal-quarto--reglages-source source
              metal-quarto--reglages-widgets nil
              metal-quarto--reglages-attente (make-hash-table :test #'eq))
        (metal-quarto--reglages-dessiner)
        (use-local-map (let ((m (make-sparse-keymap)))
                         (set-keymap-parent m widget-keymap)
                         (define-key m (kbd "q") #'metal-quarto-reglages-fermer)
                         m))
        (goto-char (point-min))
        (widget-forward 1))
      (pop-to-buffer panneau '((display-buffer-reuse-window
                                display-buffer-below-selected)
                               (window-height . 0.6))))))

(defun metal-quarto-reglages-appliquer ()
  "Écrire les réglages du panneau dans l'en-tête du document."
  (interactive)
  (let ((source metal-quarto--reglages-source)
        (attente metal-quarto--reglages-attente)
        (changes 0))
    (unless (buffer-live-p source)
      (user-error "Le document n'est plus ouvert"))
    (metal-quarto--reglages-recolter)
    (with-current-buffer source
      ;; Un seul pas d'annulation pour l'ensemble ; en cas d'erreur, le
      ;; groupe est annulé et l'en-tête revient intact.
      (let ((groupe (prepare-change-group))
            (ok nil))
        (unwind-protect
            (progn
              (activate-change-group groupe)
              (maphash (lambda (r v)
                         (unless (equal (metal-quarto--reglage-lire r) v)
                           (condition-case err
                               (metal-quarto--reglage-ecrire r v)
                             (error
                              (error "Réglage « %s » non appliqué (%s) — aucun changement fait"
                                     (plist-get r :etiquette)
                                     (error-message-string err))))
                           (cl-incf changes)))
                       attente)
              (setq ok t))
          (if ok
              (progn (accept-change-group groupe)
                     (undo-amalgamate-change-group groupe))
            (cancel-change-group groupe)))))
    (clrhash metal-quarto--reglages-attente)
    (metal-quarto--reglages-redessiner)
    (message (if (zerop changes) "Aucun changement"
               (format "%d réglage%s appliqué%s — produisez le document pour voir le résultat"
                       changes (if (> changes 1) "s" "") (if (> changes 1) "s" ""))))))

(defun metal-quarto-reglages-retablir ()
  "Abandonner les choix non appliqués et relire l'en-tête."
  (interactive)
  (clrhash metal-quarto--reglages-attente)
  (setq metal-quarto--reglages-widgets nil)
  (metal-quarto--reglages-redessiner)
  (message "Réglages relus dans l'en-tête"))

(defun metal-quarto-reglages-fermer ()
  "Fermer le panneau des réglages (en prévenant des choix non appliqués)."
  (interactive)
  (let ((n (metal-quarto--reglages-en-suspens)))
    (when (or (zerop n)
              (y-or-n-p (format "%d réglage%s non appliqué%s : fermer quand même ? "
                                n (if (> n 1) "s" "") (if (> n 1) "s" ""))))
      (quit-window t))))

(provide 'metal-quarto-reglages)
;;; metal-quarto-reglages.el ends here
