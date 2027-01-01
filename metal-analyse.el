;;; metal-analyse.el --- Analyse de texte dans Org : concordance, fréquences -*- coding: utf-8; lexical-binding: t; -*-

;; Copyright (C) 2027 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.0

;;; Commentary:

;; Le bouton « Analyse » de la barre Org remplace les boutons de prise de
;; notes par ceux de l'analyse de texte.  Un nouveau clic sur « Org »
;; ramène la barre habituelle.
;;
;;   Concordance ▾   repère un phénomène (expression rationnelle, gras,
;;                   italique, souligné) et produit un tableau Org :
;;                   Nº | Contexte gauche | Occurrence | Contexte droit |
;;                   Éval. | Remarque
;;                   Contexte : la phrase, ou un nombre de mots.  « Mes
;;                   motifs » réunit les expressions que l'on enregistre
;;                   soi-même (fichier `metal-analyse-motifs-fichier') ;
;;                   aucune n'est fournie.
;;   Fréquences ▾    compte les mots du texte, ou les occurrences d'une
;;                   concordance.
;;   Modifier        (dans une concordance) corrige l'expression et relance la
;;                   recherche dans le même onglet, sans perdre les
;;                   évaluations ni les remarques.
;;   Éval.           un clic dans cette colonne (ou F9) fait alterner ✓ (juste),
;;                   ✗ (faux positif) et vide ; la précision est tenue à jour.
;;   Trier ▾         (dans un tableau produit) trie les rangées ; la colonne
;;                   Remarque suit.
;;
;; Une concordance enregistrée en .org puis rouverte garde ces fonctions.
;;
;; Le document analysé n'est jamais modifié.
;;
;; PRINCIPE.  Le document est découpé en SEGMENTS : paragraphe, titre,
;; élément de liste ou cellule de table.  Chaque segment est « nettoyé » de
;; ses marques Org (*gras*, [[lien][texte]]…), avec une table de
;; correspondance vers les positions d'origine.  La recherche se fait dans le
;; texte nettoyé : « pomme de terre » est trouvé même si le document contient
;; « *pomme* de terre » ou si l'expression est à cheval sur deux lignes.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'seq)
(require 'ucs-normalize)
(require 'easymenu)
(require 'metal-toolbar)

(declare-function org-mode "org")
(declare-function org-at-table-p "org")
(declare-function org-link-set-parameters "ol")
(declare-function org-table-align "org-table")
(declare-function org-table-end "org-table")
(declare-function metal-org-basculer-retour-ligne "metal-org")
(declare-function metal-org--icone-retour-ligne "metal-org")
(declare-function metal-org--selectionner-fenetre-cliquee "metal-org")
(declare-function metal-org-table-ajuster "metal-org")
(declare-function metal-org-table--lire "metal-org")
(declare-function metal-org-table--ecrire "metal-org")
(declare-function metal-org-table--marque "metal-org")
(declare-function metal-org-table--filets-origine "metal-org")
(defvar metal-org-icone-ajuster-table)
(defvar org-inhibit-startup)

(defgroup metal-analyse nil
  "Analyse de texte dans les documents Org."
  :group 'org)

(defcustom metal-analyse-frequences-max 500
  "Nombre maximal de formes affichées dans un tableau de fréquences."
  :type 'integer
  :group 'metal-analyse)

(defcustom metal-analyse-ajuster-max 200
  "Nombre maximal de rangées pour ajuster d'office le tableau à la fenêtre.
Au-delà, chaque rangée reste sur une seule ligne ; le bouton ↔ permet
toujours d'ajuster le tableau."
  :type 'integer
  :group 'metal-analyse)

(defcustom metal-analyse-motifs-fichier
  (expand-file-name "~/Documents/MetalEmacs/motifs-concordance.txt")
  "Fichier des motifs personnels, un par ligne : « Nom = expression ».
Il est placé hors de .emacs.d pour survivre aux mises à jour."
  :type 'file
  :group 'metal-analyse)

(defcustom metal-analyse-abreviations
  '("m" "mm" "dr" "drs" "pr" "prs" "me" "mes" "mgr" "st" "ste"
    "p" "pp" "vol" "no" "nos" "art" "chap" "fig" "éd" "cf" "ex" "c.-à-d"
    "av" "boul" "env" "vs" "tél" "janv" "févr" "juill" "sept" "oct" "nov" "déc")
  "Abréviations dont le point ne termine pas une phrase (sans le point final).
« etc. » n'y figure pas : suivi d'une majuscule, il termine la phrase."
  :type '(repeat string)
  :group 'metal-analyse)

;; ============================================================
;;  1. EXPRESSIONS RATIONNELLES : SYNTAXE PYTHON → EMACS
;; ============================================================

(defconst metal-analyse--blanc "[ \t\n\u00a0\u202f]"
  "Une espace, ordinaire ou insécable.")

(defun metal-analyse--classe (motif i)
  "Traduire la classe [...] de MOTIF qui commence à I.
Retourner (REGEXP . FIN), FIN étant la position après le crochet fermant."
  (let* ((n (length motif)) (p (1+ i)) (neg nil) (premier t) (fini nil)
         (corps nil) (crochet nil) (tiret nil) (chapeau nil))
    (when (and (< p n) (eq (aref motif p) ?^))
      (setq neg t p (1+ p)))
    (while (not fini)
      (when (>= p n) (user-error "Crochet « [ » non fermé"))
      (let ((c (aref motif p)) (litteral nil))
        (cond
         ((and (eq c ?\]) (not premier)) (setq fini t p (1+ p)))
         ;; [:alpha:] et semblables : admis tels quels
         ((and (eq c ?\[) (eq (string-match "\\[:[a-z]+:\\]" motif p) p))
          (push (match-string 0 motif) corps)
          (setq p (match-end 0)))
         ((eq c ?\\)
          (when (>= (1+ p) n) (user-error "Barre oblique inverse en fin d'expression"))
          (let ((e (aref motif (1+ p))))
            (setq p (+ p 2))
            (pcase e
              (?d (push "0-9" corps))
              (?w (push "[:alnum:]" corps))
              (?s (push " \t\n\u00a0\u202f" corps))
              (?n (setq litteral ?\n))
              (?t (setq litteral ?\t))
              ((guard (and (< e 128) (or (<= ?a e ?z) (<= ?A e ?Z) (<= ?0 e ?9))))
               (user-error "« \\%c » n'est pas accepté entre crochets" e))
              (_ (setq litteral e)))))
         (t (setq litteral c p (1+ p))))
        (when litteral
          (if (and (< (1+ p) n) (eq (aref motif p) ?-)
                   (not (eq (aref motif (1+ p)) ?\])))
              ;; Intervalle a-z
              (let ((haut (aref motif (1+ p))))
                (setq p (+ p 2))
                (when (eq haut ?\\)
                  (when (>= p n) (user-error "Crochet « [ » non fermé"))
                  (setq haut (aref motif p) p (1+ p)))
                (when (< haut litteral)
                  (user-error "Intervalle inversé : %c-%c" litteral haut))
                (push (string litteral ?- haut) corps))
            (pcase litteral
              (?\] (setq crochet t))
              (?\s (push " \u00a0\u202f" corps))
              (?- (setq tiret t))
              (?^ (setq chapeau t))
              (_ (push (string litteral) corps)))))
        (setq premier nil)))
    ;; Dans une classe Emacs, « ] » vient en tête, « - » à la fin et « ^ »
    ;; ailleurs qu'en tête.
    (let ((milieu (apply #'concat (nreverse corps))))
      (cons
       (if (and chapeau (not neg) (not crochet) (string-empty-p milieu))
           (if tiret "[-^]" "\\^")
         (when (and chapeau tiret (not neg) (not crochet) (string-empty-p milieu))
           (setq chapeau nil))
         (concat "[" (if neg "^" "") (if crochet "]" "") milieu
                 (if chapeau "^" "") (if tiret "-" "") "]"))
       p))))

(defun metal-analyse--traduire (motif)
  "Traduire MOTIF (syntaxe Python) en expression rationnelle Emacs.
Retourner (REGEXP . IGNORER-CASSE).  Une espace du motif accepte aussi une
espace insécable, et une apostrophe droite accepte l'apostrophe courbe."
  (let ((casse nil) (i 0) (n 0) (sortie nil) (prof 0) (repetable nil)
        (motif (ucs-normalize-NFC-string motif)))
    (when (string-prefix-p "(?i)" motif)
      (setq casse t motif (substring motif 4)))
    (setq n (length motif))
    (cl-flet ((emettre (s r) (push s sortie) (setq repetable r)))
      (while (< i n)
        (let ((c (aref motif i)))
          (pcase c
            (?\\
             (when (>= (1+ i) n)
               (user-error "Barre oblique inverse en fin d'expression"))
             (let ((e (aref motif (1+ i))))
               (setq i (+ i 2))
               (pcase e
                 (?d (emettre "[0-9]" t))
                 (?D (emettre "[^0-9]" t))
                 (?w (emettre "[[:alnum:]]" t))
                 (?W (emettre "[^[:alnum:]]" t))
                 (?s (emettre metal-analyse--blanc t))
                 (?S (emettre "[^ \t\n\u00a0\u202f]" t))
                 (?b (emettre "\\b" nil))
                 (?B (emettre "\\B" nil))
                 (?A (emettre "\\`" nil))
                 (?Z (emettre "\\'" nil))
                 (?n (emettre "\n" t))
                 (?t (emettre "\t" t))
                 ((guard (<= ?1 e ?9)) (emettre (format "\\%c" e) t))
                 ((guard (or (<= ?a e ?z) (<= ?A e ?Z) (eq e ?0)))
                  (user-error "« \\%c » n'est pas reconnu" e))
                 (_ (emettre (regexp-quote (string e)) t)))))
            (?\[
             (let ((r (metal-analyse--classe motif i)))
               (emettre (car r) t)
               (setq i (cdr r))))
            (?\(
             (setq prof (1+ prof))
             (cond
              ((eq (string-match "(\\?:" motif i) i)
               (emettre "\\(?:" nil) (setq i (+ i 3)))
              ((eq (string-match "(\\?P<[[:alnum:]_]+>" motif i) i)
               (emettre "\\(" nil) (setq i (match-end 0)))
              ((eq (string-match "(\\?<?[=!]" motif i) i)
               (user-error "Les assertions (?=…), (?!…), (?<=…) et (?<!…) ne sont pas offertes dans Emacs"))
              ((eq (string-match "(\\?" motif i) i)
               (user-error "Groupe spécial non reconnu ; (?i) se place au début de l'expression"))
              (t (emettre "\\(" nil) (setq i (1+ i)))))
            (?\)
             (when (zerop prof) (user-error "Parenthèse « ) » en trop"))
             (setq prof (1- prof) i (1+ i))
             (emettre "\\)" t))
            (?| (emettre "\\|" nil) (setq i (1+ i)))
            ((or ?* ?+ ??)
             (unless repetable
               (user-error "« %c » n'a rien à répéter (pour le caractère lui-même : \\%c)" c c))
             (setq i (1+ i))
             (let ((s (string c)))
               (when (and (< i n) (eq (aref motif i) ??))
                 (setq s (concat s "?") i (1+ i)))
               (emettre s nil)))
            ((and ?{ (guard (eq (string-match "{\\([0-9]*\\)\\(,?\\)\\([0-9]*\\)}" motif i) i))
                  (guard (not (string-empty-p
                               (concat (match-string 1 motif) (match-string 3 motif))))))
             (unless repetable (user-error "« { » n'a rien à répéter"))
             (let ((s (substring (match-string 0 motif) 1 -1)))
               (setq i (match-end 0))
               (when (and (< i n) (eq (aref motif i) ??))
                 (user-error "La répétition non gourmande {m,n}? n'est pas offerte dans Emacs"))
               (emettre (concat "\\{" s "\\}") nil)))
            (?^ (emettre "\\`" nil) (setq i (1+ i)))
            (?$ (emettre "\\'" nil) (setq i (1+ i)))
            (?. (emettre "." t) (setq i (1+ i)))
            (?\s (emettre metal-analyse--blanc t) (setq i (1+ i)))
            (?' (emettre "['’]" t) (setq i (1+ i)))
            (_ (emettre (regexp-quote (string c)) t) (setq i (1+ i)))))))
    (unless (zerop prof) (user-error "Parenthèse « ( » non fermée"))
    (let ((re (apply #'concat (nreverse sortie))))
      (condition-case err
          (string-match-p re "")
        (invalid-regexp
         (user-error "Expression rationnelle invalide : %s" (cadr err))))
      (cons re casse))))

(defvar metal-analyse--syntaxe
  (let ((table (make-syntax-table (standard-syntax-table))))
    ;; Limite de mot (\b) : l'apostrophe et les marques séparent les mots.
    (dolist (c '(?' ?’ ?* ?/ ?_ ?+ ?= ?~ ?$ ?% ?-))
      (modify-syntax-entry c "." table))
    table)
  "Table de syntaxe utilisée pendant la recherche.")

;; ============================================================
;;  2. DÉCOUPAGE DU DOCUMENT EN SEGMENTS
;; ============================================================

(cl-defstruct (metal-analyse-segment (:constructor metal-analyse--segment-creer)
                                     (:conc-name metal-analyse--seg-))
  texte        ; texte nettoyé de ses marques
  positions    ; vecteur : indice dans `texte' → position dans le tampon
  marques)     ; liste de (MARQUE DEBUT . FIN), indices dans `texte'

(defconst metal-analyse--adresse-re "\\b[a-z]+://[^] \t\n\u00a0>)|]+"
  "Adresse Web en clair.")

(defconst metal-analyse--puce-re
  (concat "[ \t]*\\(?:[-+]\\|[0-9]+[.)]\\)[ \t]+\\(?:\\[[ X-]\\][ \t]+\\)?"
          "\\|[ \t]+\\*[ \t]+\\(?:\\[[ X-]\\][ \t]+\\)?")
  "Début d'un élément de liste Org.")

(defun metal-analyse--zones ()
  "Découper le tampon en zones (DEBUT . FIN) : paragraphe, titre, cellule…
Les lignes #+MOT-CLÉ, les commentaires, les tiroirs et les blocs de code
sont ignorés."
  (let ((zones nil) (lignes nil) (saut nil))
    (cl-labels
        ((long (l) (- (cdr l) (car l)))
         (premier-mot (l)
           (save-excursion
             (goto-char (car l))
             (skip-chars-forward " \t" (cdr l))
             (- (progn (skip-chars-forward "^ \t" (cdr l)) (point)) (car l))))
         ;; Une fin de ligne coupe-t-elle un paragraphe, ou sépare-t-elle deux
         ;; lignes indépendantes (une phrase ou un vers par ligne) ?  Dans un
         ;; paragraphe coupé à la largeur, le premier mot de la ligne suivante
         ;; n'aurait pas tenu sur la ligne précédente.
         (vider ()
           (when lignes
             (let* ((ls (nreverse lignes))
                    (large (apply #'max (mapcar #'long ls)))
                    (possible (<= 40 large 120))
                    (coupe (and possible
                                (cl-loop for (a b) on ls while b
                                         always (> (+ (long a) 1 (premier-mot b))
                                                   large))))
                    (courant (car ls)))
               (cl-loop
                for (a b) on ls while b do
                (if (or coupe
                        (and possible
                             (save-excursion
                               (goto-char (car b))
                               (skip-chars-forward " \t")
                               (let ((case-fold-search nil))
                                 (looking-at-p "[[:lower:]]")))
                             (not (memq (char-before (cdr a))
                                        '(?. ?! ?? ?… ?: ?\;)))))
                    (setq courant (cons (car courant) (cdr b)))
                  (push courant zones)
                  (setq courant b)))
               (push courant zones))
             (setq lignes nil))))
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (let ((case-fold-search t))
            (while (not (eobp))
              (let ((fin (line-end-position)))
                (cond
                 (saut (when (looking-at-p saut) (setq saut nil)))
                 ((looking-at-p "[ \t]*$") (vider))
                 ((looking-at "[ \t]*#\\+begin_\\(src\\|comment\\)\\b")
                  (vider)
                  (setq saut (concat "[ \t]*#\\+end_" (match-string 1))))
                 ((looking-at-p "[ \t]*#\\(?:\\+\\|[ \t]\\|$\\)") (vider))
                 ((looking-at-p "[ \t]*:\\(?:PROPERTIES\\|LOGBOOK\\):[ \t]*$")
                  (vider)
                  (setq saut "[ \t]*:END:"))
                 ((looking-at-p "[ \t]*\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):")
                  (vider))
                 ((looking-at "\\*+[ \t]+")
                  (vider)
                  (push (cons (match-end 0) fin) zones))
                 ((looking-at-p "[ \t]*|-") (vider))
                 ((looking-at "[ \t]*|")
                  (vider)
                  (goto-char (match-end 0))
                  (while (< (point) fin)
                    (let ((debut (point)))
                      (skip-chars-forward "^|" fin)
                      (push (cons debut (point)) zones)
                      (when (< (point) fin) (forward-char 1)))))
                 ((looking-at metal-analyse--puce-re)
                  (vider)
                  (push (cons (match-end 0) fin) lignes))
                 (t (push (cons (point) fin) lignes))))
              (forward-line 1)))
          (vider))))
    (nreverse zones)))

(defun metal-analyse--passages (texte marque protege)
  "Passages de TEXTE mis en forme par MARQUE : liste de (OUVRANTE . FERMANTE).
PROTEGE est un vecteur booléen des caractères à ignorer (code, adresses)."
  (let ((n (length texte)) (i 0) (res nil))
    (cl-flet ((blanc-p (c) (memq c '(?\s ?\t ?\n ?\u00a0 ?\u202f)))
              (lettre-p (c) (string-match-p "[[:alnum:]]" (string c))))
      (while (< i (- n 2))
        (if (not (and (eq (aref texte i) marque)
                      (not (aref protege i))
                      (or (= i 0)
                          (let ((avant (aref texte (1- i))))
                            (and (not (eq avant marque))
                                 (not (memq avant '(?: ?. ?\\ ?< ?~)))
                                 (not (lettre-p avant)))))
                      (not (blanc-p (aref texte (1+ i))))
                      (not (eq (aref texte (1+ i)) marque))))
            (setq i (1+ i))
          ;; Marque fermante : précédée d'un non-blanc, suivie d'une
          ;; non-lettre.
          (let ((j (+ i 2)) (fin nil))
            (while (and (< j n) (not fin))
              (if (and (eq (aref texte j) marque)
                       (not (aref protege j))
                       (not (blanc-p (aref texte (1- j))))
                       (or (= (1+ j) n)
                           (let ((apres (aref texte (1+ j))))
                             (and (not (eq apres marque))
                                  (not (lettre-p apres))))))
                  (setq fin j)
                (setq j (1+ j))))
            (if fin
                (progn (push (cons i fin) res)
                       (setq i (1+ fin)))
              (setq i n))))))
    (nreverse res)))

(defun metal-analyse--segment (debut fin)
  "Construire le segment nettoyé du texte situé entre DEBUT et FIN."
  (let* ((brut (buffer-substring-no-properties debut fin))
         (n (length brut))
         (retire (make-bool-vector n nil))
         (protege (make-bool-vector n nil))
         (passages nil) (p 0))
    ;; Liens : ne garder que la description (ou l'adresse, sans description).
    (while (string-match "\\[\\[\\([^]\n]+\\)\\]\\(?:\\[\\([^]]+\\)\\]\\)?\\]" brut p)
      (let* ((g (if (match-beginning 2) 2 1))
             (a (match-beginning g)) (b (match-end g)))
        (setq p (match-end 0))
        (cl-loop for k from (match-beginning 0) below p
                 unless (and (<= a k) (< k b)) do (aset retire k t))
        (cl-loop for k from (match-beginning 0) below p
                 unless (and (= g 2) (<= a k) (< k b)) do (aset protege k t))))
    ;; Adresses Web en clair
    (setq p 0)
    (while (string-match metal-analyse--adresse-re brut p)
      (setq p (match-end 0))
      (cl-loop for k from (match-beginning 0) below p do (aset protege k t)))
    ;; Code et verbatim d'abord : ce qu'ils contiennent n'est pas mis en forme.
    (dolist (m '(?~ ?= ?* ?/ ?_ ?+))
      (dolist (pas (metal-analyse--passages brut m protege))
        (push (cons m pas) passages)
        (aset retire (car pas) t)
        (aset retire (cdr pas) t)
        (when (memq m '(?~ ?=))
          (cl-loop for k from (car pas) to (cdr pas) do (aset protege k t)))))
    (let* ((garde (- n (bool-vector-count-population retire)))
           (positions (make-vector garde 0))
           (nouveau (make-vector (1+ n) 0))
           ;; Une liste, puis une chaîne : depuis Emacs 31, `aset' refuse de
           ;; placer un caractère accentué dans une chaîne existante.
           (caracteres nil)
           (k 0))
      (dotimes (i n)
        (aset nouveau i k)
        (unless (aref retire i)
          (let* ((c (aref brut i))
                 ;; « e » suivi d'un accent combinant (texte copié d'un PDF
                 ;; ou de macOS) : ne former qu'un caractère, « é ».
                 (compose (and caracteres (<= #x300 c #x36f)
                               (ucs-normalize-NFC-string
                                (string (car caracteres) c)))))
            (if (and compose (= (length compose) 1))
                (setcar caracteres (aref compose 0))
              (push (if (memq c '(?\n ?\t ?\r)) ?\s c) caracteres)
              (aset positions k (+ debut i))
              (setq k (1+ k))))))
      (aset nouveau n k)
      (metal-analyse--segment-creer
       :texte (concat (nreverse caracteres)) :positions positions
       :marques (mapcar (lambda (x)
                          (cons (car x) (cons (aref nouveau (cadr x))
                                              (aref nouveau (cddr x)))))
                        (sort passages (lambda (a b) (< (cadr a) (cadr b)))))))))

(defun metal-analyse--segments ()
  "Liste des segments non vides du tampon courant."
  (cl-loop for (debut . fin) in (metal-analyse--zones)
           for seg = (metal-analyse--segment debut fin)
           when (string-match-p "[^ \u00a0\u202f]" (metal-analyse--seg-texte seg))
           collect seg))

;; ============================================================
;;  3. CONTEXTE : PHRASE OU NOMBRE DE MOTS
;; ============================================================

(defun metal-analyse--limites-phrases (texte)
  "Positions de début de phrase dans TEXTE, en ordre croissant (0 compris)."
  (let ((case-fold-search nil) (p 0) (limites (list 0)))
    (while (string-match
            (concat "\\([.!?…]+\\)\\(?:[ \u00a0\u202f]?»\\|[”’\"')]\\|\\]\\)*"
                    "[ \u00a0\u202f]+"
                    "\\(?:[-–—«“\"'(\\[][ \u00a0\u202f]*\\)*[[:upper:]0-9]")
            texte p)
      (let* ((ponct (match-beginning 1))
             (apres-ponct (match-end 1))
             (suite (progn
                      ;; Début de la phrase suivante : après les blancs qui
                      ;; suivent la ponctuation et ses fermants.
                      (string-match
                       "\\(?:[ \u00a0\u202f]?»\\|[”’\"')]\\|\\]\\)*[ \u00a0\u202f]+"
                       texte apres-ponct)
                      (match-end 0)))
             (avant (substring texte (car limites) ponct))
             (mot (and (string-match "[^ \u00a0\u202f('’\"«“]+\\'" avant)
                       (match-string 0 avant))))
        (unless (and (= (- apres-ponct ponct) 1)
                     (eq (aref texte ponct) ?.)
                     mot
                     (not (member mot '("J.-C")))
                     (or (member (downcase mot) metal-analyse-abreviations)
                         ;; Initiales : « J. Tremblay », « J.-P. Roy »
                         (string-match-p "\\`\\(?:[[:upper:]]\\.-?\\)*[[:upper:]]\\'" mot)
                         ;; Numéro en tête : « 1. Le… »
                         (and (string-match-p "\\`[0-9]+\\'" mot)
                              (string= (string-trim avant) mot))))
          (push suite limites))
        (setq p apres-ponct)))
    (nreverse limites)))

(defun metal-analyse--n-mots (texte n depuis-la-fin)
  "Garder les N premiers mots de TEXTE, ou les N derniers si DEPUIS-LA-FIN.
Un signe de ponctuation isolé n'est pas compté."
  (let ((morceaux (split-string texte "[ \u00a0\u202f]+" t)) (res nil))
    (when depuis-la-fin (setq morceaux (nreverse morceaux)))
    (while (and morceaux (> n 0))
      (let ((m (pop morceaux)))
        (push m res)
        (when (string-match-p "[[:alnum:]]" m) (setq n (1- n)))))
    (string-join (if depuis-la-fin res (nreverse res)) " ")))

(defun metal-analyse--contexte (texte limites debut fin contexte)
  "Contextes (GAUCHE . DROIT) de l'occurrence DEBUT-FIN de TEXTE.
CONTEXTE est `phrase' ou un nombre de mots ; LIMITES, les débuts de phrase."
  (if (eq contexte 'phrase)
      (let ((a 0) (b (length texte)))
        (dolist (l limites)
          (when (<= l debut) (setq a l)))
        (setq b (or (seq-find (lambda (l) (>= l (max fin (1+ debut)))) limites) b))
        (cons (substring texte a debut) (substring texte fin b)))
    (cons (metal-analyse--n-mots (substring texte 0 debut) contexte t)
          (metal-analyse--n-mots (substring texte fin) contexte nil))))

;; ============================================================
;;  4. RECHERCHE DES OCCURRENCES
;; ============================================================

(defun metal-analyse--occurrences (critere contexte)
  "Chercher dans le tampon courant les occurrences de CRITERE.
CRITERE est une marque Org (?*, ?/, ?_) ou un couple (REGEXP . IGNORER-CASSE).
Retourner une liste de (POSITION FIN GAUCHE OCCURRENCE DROIT)."
  (let ((res nil))
    (with-syntax-table metal-analyse--syntaxe
      (dolist (seg (metal-analyse--segments))
        (let* ((texte (metal-analyse--seg-texte seg))
               (positions (metal-analyse--seg-positions seg))
               (trouves nil))
          (if (characterp critere)
              (dolist (m (metal-analyse--seg-marques seg))
                (when (and (eq (car m) critere) (< (cadr m) (cddr m)))
                  (push (cdr m) trouves)))
            (let ((case-fold-search (cdr critere)) (p 0) (n (length texte)))
              (while (and (<= p n) (string-match (car critere) texte p))
                (let ((a (match-beginning 0)) (b (match-end 0)))
                  (if (= a b)
                      (setq p (1+ b))      ; correspondance vide : avancer
                    (push (cons a b) trouves)
                    (setq p b))))))
          (when trouves
            (let ((limites (and (eq contexte 'phrase)
                                (metal-analyse--limites-phrases texte))))
              (pcase-dolist (`(,a . ,b) (nreverse trouves))
                (let ((c (metal-analyse--contexte texte limites a b contexte)))
                  (push (list (aref positions a) (1+ (aref positions (1- b)))
                              (car c) (substring texte a b) (cdr c))
                        res))))))))
    (nreverse res)))

;; ============================================================
;;  5. TABLEAUX PRODUITS
;; ============================================================

(defvar-local metal-analyse-active nil
  "Non-nil si la barre d'analyse de texte remplace la barre Org.")
(defvar-local metal-analyse--source nil
  "Dans un tableau produit : tampon du document analysé.")
(defvar-local metal-analyse--marqueurs nil
  "Dans une concordance : vecteur de (DEBUT . FIN), marqueurs des occurrences.")
(defvar-local metal-analyse--critere nil
  "Dans une concordance : motif (chaîne, syntaxe Python) ou marque Org.")
(defvar-local metal-analyse--contexte-choisi nil
  "Dans une concordance : `phrase', ou nombre de mots de chaque côté.")
(defvar-local metal-analyse--type nil
  "Type du tableau produit : `concordance' ou `frequences'.")
(defvar metal-analyse--derniere nil
  "Tampon de la dernière concordance produite.")

(defun metal-analyse--cellule (texte)
  "Préparer TEXTE pour une cellule de table Org."
  (string-replace "|" "\\vert{}"
                  (string-trim (replace-regexp-in-string "[ \t\n]+" " " texte))))

(defun metal-analyse--confirmer-fermeture ()
  "Demander confirmation avant de perdre des remarques non enregistrées."
  (or buffer-file-name
      (not (buffer-modified-p))
      (yes-or-no-p (format "« %s » contient des modifications non enregistrées ; fermer quand même ? "
                           (buffer-name)))))

(defun metal-analyse--remplir (entete resume rangees)
  "Écrire l'en-tête ENTETE, le RESUME et le tableau RANGEES au début du tampon.
ENTETE est une liste de (MOT-CLÉ . VALEUR).  La première rangée est l'en-tête
du tableau.  Ce qui précède déjà la fin du tableau est remplacé ; ce qui le
suit est conservé."
  (let ((inhibit-read-only t) debut)
    (goto-char (point-min))
    (if (and (derived-mode-p 'org-mode)
             (re-search-forward "^[ \t]*|" nil t))
        (delete-region (point-min) (org-table-end))
      (erase-buffer))
    (goto-char (point-min))
    (pcase-dolist (`(,mot . ,valeur) entete)
      (insert "#+" mot ": " valeur "\n"))
    (insert "\n" resume "\n\n")
    (setq debut (point))
    (insert "| " (string-join (car rangees) " | ") " |\n"
            "|" (string-join (make-list (length (car rangees)) "---") "+") "|\n")
    (dolist (r (cdr rangees))
      (insert "| " (string-join r " | ") " |\n"))
    (unless (derived-mode-p 'org-mode)
      (let ((org-inhibit-startup t)) (org-mode)))
    (goto-char debut)))

(defun metal-analyse--mettre-en-page (n)
  "Aligner la table au point, de N rangées, et l'ajuster à la fenêtre."
  (org-table-align)
  (when (<= n metal-analyse-ajuster-max)
    (metal-analyse--ajuster))
  (goto-char (point-min)))

(defun metal-analyse--nom-source (source)
  "Nom du tampon SOURCE à inscrire dans un tableau produit."
  (let ((fichier (buffer-file-name source)))
    (if fichier (abbreviate-file-name fichier) (buffer-name source))))

(defun metal-analyse--nom-tampon (type nom)
  "Nom d'onglet d'un tableau de TYPE intitulé NOM."
  (format "*%s — %s*"
          (if (eq type 'concordance) "Concordance" "Fréquences")
          (truncate-string-to-width nom 30 nil nil "…")))

(defun metal-analyse--produire (type nom entete resume rangees source)
  "Créer un tampon Org contenant le tableau RANGEES et l'afficher.
TYPE est `concordance' ou `frequences' ; NOM sert au nom du tampon ; SOURCE
est le tampon analysé.  Pour ENTETE, RESUME et RANGEES, voir
`metal-analyse--remplir'."
  (let ((tampon (generate-new-buffer (metal-analyse--nom-tampon type nom)))
        (dossier (buffer-local-value 'default-directory source)))
    (with-current-buffer tampon
      (setq default-directory dossier)
      (metal-analyse--remplir entete resume rangees)
      (setq metal-analyse-active t
            metal-analyse--source source
            metal-analyse--type type)
      (when (eq type 'concordance) (metal-analyse-evaluation-mode 1))
      (add-hook 'kill-buffer-query-functions
                #'metal-analyse--confirmer-fermeture nil t))
    (switch-to-buffer tampon)
    (when (bound-and-true-p visual-line-mode) (visual-line-mode -1))
    (setq-local truncate-lines t)
    (metal-analyse--mettre-en-page (length rangees))
    (set-buffer-modified-p nil)
    tampon))

(defun metal-analyse--ajuster ()
  "Ajuster la table au point à la fenêtre, si metal-org l'offre."
  (when (fboundp 'metal-org-table-ajuster)
    (let ((inhibit-message t)) (metal-org-table-ajuster))))

;; --- Lien du numéro vers le passage d'origine ---

(defun metal-analyse--suivre (chemin &optional _prefixe)
  "Afficher l'occurrence désignée par CHEMIN (« NUMERO:POSITION »).
Tant que la concordance est ouverte, un marqueur suit les modifications du
document ; dans une concordance enregistrée puis rouverte, on se fie à la
position notée."
  (let* ((parties (mapcar #'string-to-number (split-string chemin ":")))
         (couple (and metal-analyse--marqueurs
                      (ignore-errors
                        (aref metal-analyse--marqueurs (1- (car parties))))))
         (debut (and couple (marker-buffer (car couple)) (car couple)))
         (fin (and debut (cdr couple)))
         (tampon (if debut (marker-buffer debut) (metal-analyse--ouvrir-source)))
         (pos (or debut (cadr parties)))
         (fenetre (get-buffer-window tampon)))
    (if fenetre (select-window fenetre) (switch-to-buffer tampon))
    (widen)
    (goto-char (min pos (point-max)))
    (cond ((fboundp 'org-fold-show-context) (org-fold-show-context))
          ((fboundp 'org-show-context) (org-show-context)))
    (recenter)
    (require 'pulse)
    (pulse-momentary-highlight-region
     (point) (if fin (marker-position fin) (line-end-position)) 'match)))

(declare-function org-fold-show-context "org-fold")
(declare-function org-show-context "org")
(declare-function pulse-momentary-highlight-region "pulse")

(defun metal-analyse--entete (mot)
  "Valeur de la ligne « #+MOT: » du tampon courant, ou nil."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (and (re-search-forward (format "^#\\+%s: ?\\(.+\\)$" mot) 2000 t)
           (match-string-no-properties 1)))))

(defun metal-analyse--ouvrir-source ()
  "Tampon du document nommé par la ligne #+SOURCE du tampon courant."
  (let* ((valeur (metal-analyse--entete "SOURCE"))
         (nom (and valeur (string-trim valeur))))
    (unless nom (user-error "Aucune ligne #+SOURCE dans ce document"))
    (let ((voisin (expand-file-name (file-name-nondirectory nom))))
      (cond ((get-buffer nom))
            ((file-exists-p nom) (find-file-noselect nom))
            ((file-exists-p voisin) (find-file-noselect voisin))
            (t (user-error "Document introuvable : %s" nom))))))

(with-eval-after-load 'ol
  (org-link-set-parameters
   "metal-occ"
   :follow #'metal-analyse--suivre
   :export (lambda (_chemin desc &rest _) desc)))

;; ============================================================
;;  6. CONCORDANCE
;; ============================================================

(defvar metal-analyse--historique nil "Expressions rationnelles déjà saisies.")
(defvar metal-analyse--contexte-defaut 'phrase "Dernier contexte choisi.")

(defconst metal-analyse--noms-marques
  '((?* . "gras") (?/ . "italique") (?_ . "souligné")))

(defun metal-analyse--choisir (titre choix)
  "Menu TITRE offrant CHOIX, liste de (LIBELLÉ . VALEUR) ou « -- ».
Au clavier ou sans affichage graphique, le choix se fait au minibuffer."
  (if (and (display-popup-menus-p) (mouse-event-p last-input-event))
      (x-popup-menu t (list titre (cons titre choix)))
    (let ((choix (seq-filter #'consp choix)))
      (cdr (assoc (completing-read (concat titre " : ") choix nil t) choix)))))

(defun metal-analyse--lire-contexte ()
  "Demander le contexte : la phrase, ou un nombre de mots de chaque côté."
  (let ((defaut (if (eq metal-analyse--contexte-defaut 'phrase)
                    "phrase"
                  (number-to-string metal-analyse--contexte-defaut)))
        (res nil))
    (while (not res)
      (let ((s (downcase
                (string-trim
                 (read-string
                  (format "Contexte : « phrase », ou nombre de mots de chaque côté, ex. 5 (Entrée : %s) : "
                          defaut)
                  nil nil defaut)))))
        (cond ((member s '("p" "phrase" "la phrase")) (setq res 'phrase))
              ((and (string-match-p "\\`[0-9]+\\'" s) (> (string-to-number s) 0))
               (setq res (string-to-number s)))
              (t (message "Répondez « phrase » ou un nombre de mots") (sit-for 1.5)))))
    (setq metal-analyse--contexte-defaut res)))

(defun metal-analyse--verifier ()
  "Signaler une erreur si le tampon courant n'est pas un document Org."
  (unless (derived-mode-p 'org-mode)
    (user-error "L'analyse de texte s'utilise dans un document Org")))

(defun metal-analyse--description (critere)
  "Description de CRITERE, motif ou marque Org."
  (if (characterp critere)
      (concat "passages en " (alist-get critere metal-analyse--noms-marques))
    critere))

(defun metal-analyse--nom-critere (critere)
  "Nom court de CRITERE, pour l'onglet."
  (if (characterp critere)
      (alist-get critere metal-analyse--noms-marques)
    critere))

(defun metal-analyse--chercher (critere contexte)
  "Occurrences de CRITERE (motif ou marque) dans le tampon courant."
  (metal-analyse--occurrences
   (if (stringp critere) (metal-analyse--traduire critere) critere)
   contexte))

(defconst metal-analyse--titres-concordance
  '("Nº" "Contexte gauche" "Occurrence" "Contexte droit" "Éval." "Remarque"))

(defun metal-analyse--rangees (occ &optional annotations)
  "Rangées du tableau des occurrences OCC, en-tête compris.
ANNOTATIONS est une table : position → (OCCURRENCE ÉVALUATION REMARQUE)."
  (let ((i 0))
    (cons metal-analyse--titres-concordance
          (mapcar
           (lambda (o)
             (setq i (1+ i))
             (let* ((texte (metal-analyse--cellule (nth 3 o)))
                    (a (and annotations (gethash (nth 0 o) annotations))))
               (list (format "[[metal-occ:%d:%d][%d]]" i (nth 0 o) i)
                     (metal-analyse--cellule (nth 2 o))
                     texte
                     (metal-analyse--cellule (nth 4 o))
                     ;; L'évaluation ne vaut que pour la même occurrence
                     (if (and a (string= (nth 0 a) texte)) (nth 1 a) "")
                     (if a (nth 2 a) ""))))
           occ))))

(defun metal-analyse--marquer-occurrences (occ)
  "Vecteur de marqueurs (DEBUT . FIN) des occurrences OCC du tampon courant."
  (vconcat (mapcar (lambda (o)
                     (cons (copy-marker (nth 0 o)) (copy-marker (nth 1 o))))
                   occ)))

(defun metal-analyse--entete-concordance (critere contexte source)
  "En-tête d'une concordance de CRITERE avec CONTEXTE dans SOURCE."
  (list (cons "TITLE" (concat "Concordance — " (metal-analyse--description critere)))
        (cons "SOURCE" (metal-analyse--nom-source source))
        (if (characterp critere)
            (cons "MARQUE" (alist-get critere metal-analyse--noms-marques))
          (cons "MOTIF" critere))
        (cons "CONTEXTE" (format "%s" contexte))))

(defun metal-analyse--pluriel (n mot)
  "« N MOT », accordé en nombre (un nom, suivi au besoin d'un adjectif)."
  (format "%d %s" n
          (if (> n 1) (concat (string-replace " " "s " mot) "s") mot)))

(defun metal-analyse--resume-concordance (rangees contexte)
  "Résumé placé au-dessus du tableau RANGEES."
  (concat (metal-analyse--pluriel (length (cdr rangees)) "occurrence")
          " ; contexte : "
          (if (eq contexte 'phrase) "la phrase"
            (concat (metal-analyse--pluriel contexte "mot") " de chaque côté"))
          "\n\n"
          (metal-analyse--bilan (mapcar (lambda (r) (nth 4 r)) (cdr rangees)))))

(defun metal-analyse--concordance (critere contexte)
  "Produire la concordance de CRITERE, motif (chaîne) ou marque Org.
CONTEXTE est `phrase' ou un nombre de mots."
  (let* ((source (current-buffer))
         (occ (metal-analyse--chercher critere contexte)))
    (if (null occ)
        (message "Aucune occurrence : %s" (metal-analyse--description critere))
      (let* ((marqueurs (metal-analyse--marquer-occurrences occ))
             (rangees (metal-analyse--rangees occ))
             (tampon (metal-analyse--produire
                      'concordance (metal-analyse--nom-critere critere)
                      (metal-analyse--entete-concordance critere contexte source)
                      (metal-analyse--resume-concordance rangees contexte)
                      rangees source)))
        (with-current-buffer tampon
          (setq metal-analyse--marqueurs marqueurs
                metal-analyse--critere critere
                metal-analyse--contexte-choisi contexte))
        (setq metal-analyse--derniere tampon)
        (message "%s ; cliquez sur un numéro pour voir le passage"
                 (metal-analyse--pluriel (length occ) "occurrence"))))))

(defun metal-analyse--lire-motif (&optional initial)
  "Lire une expression rationnelle, INITIAL étant proposée et modifiable.
Une expression mal formée est signalée, puis redemandée telle quelle."
  (let ((motif initial) (valide nil))
    (while (not valide)
      (setq motif (read-string
                   "Expression rationnelle (syntaxe Python ; (?i) au début pour ignorer la casse) : "
                   motif 'metal-analyse--historique))
      (condition-case err
          (progn
            (when (string-empty-p motif) (user-error "Aucune expression indiquée"))
            (metal-analyse--traduire motif)
            (setq valide t))
        (user-error
         (when (string-empty-p motif) (signal (car err) (cdr err)))
         (message "%s" (error-message-string err))
         (sit-for 2.5))))
    motif))

(defun metal-analyse-concordance-regexp (motif)
  "Concordance de l'expression rationnelle MOTIF (syntaxe Python)."
  (interactive (progn (metal-analyse--verifier)
                      (list (metal-analyse--lire-motif))))
  (metal-analyse--concordance motif (metal-analyse--lire-contexte)))

(defun metal-analyse-concordance-motif (motif)
  "Concordance à partir de MOTIF, que l'on peut modifier avant la recherche."
  (metal-analyse--verifier)
  (metal-analyse-concordance-regexp (metal-analyse--lire-motif motif)))

(defun metal-analyse--concordance-marque (marque)
  "Concordance des passages mis en forme par MARQUE."
  (metal-analyse--verifier)
  (metal-analyse--concordance marque (metal-analyse--lire-contexte)))

(defun metal-analyse-concordance-gras ()
  "Concordance des passages en gras."
  (interactive)
  (metal-analyse--concordance-marque ?*))

(defun metal-analyse-concordance-italique ()
  "Concordance des passages en italique."
  (interactive)
  (metal-analyse--concordance-marque ?/))

(defun metal-analyse-concordance-souligne ()
  "Concordance des passages soulignés."
  (interactive)
  (metal-analyse--concordance-marque ?_))

(defun metal-analyse--fenetre-cliquee (event)
  "Sélectionner la fenêtre où EVENT s'est produit, si c'est un clic."
  (when (mouse-event-p event)
    (let ((fenetre (posn-window (event-start event))))
      (when (window-live-p fenetre) (select-window fenetre)))))

(defun metal-analyse--motifs-personnels ()
  "Motifs du fichier `metal-analyse-motifs-fichier' : liste de (NOM . MOTIF)."
  (when (file-readable-p metal-analyse-motifs-fichier)
    (with-temp-buffer
      (insert-file-contents metal-analyse-motifs-fichier)
      (cl-loop for ligne in (split-string (buffer-string) "[\r\n]+" t)
               when (and (not (string-prefix-p "#" ligne))
                         (string-match "\\`\\(.+?\\) *= ?\\(.+\\)\\'" ligne))
               collect (cons (string-trim (match-string 1 ligne))
                             (match-string 2 ligne))))))

(defun metal-analyse--creer-fichier-motifs ()
  "Créer le fichier des motifs personnels s'il n'existe pas."
  (unless (file-exists-p metal-analyse-motifs-fichier)
    (make-directory (file-name-directory metal-analyse-motifs-fichier) t)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (concat "# Motifs personnels de la concordance (MetalEmacs)\n"
                            "# Un motif par ligne : Nom = expression (syntaxe Python)\n")
                    nil metal-analyse-motifs-fichier nil 'silencieux))))

(defun metal-analyse-enregistrer-motif (motif nom)
  "Ajouter MOTIF aux motifs personnels sous NOM."
  (interactive
   (let ((motif (or (and (stringp metal-analyse--critere) metal-analyse--critere)
                    (car metal-analyse--historique)
                    (user-error "Cherchez d'abord une expression rationnelle"))))
     (list motif (string-trim (read-string (format "Nom du motif %s : " motif))))))
  (when (string-empty-p nom) (user-error "Aucun nom indiqué"))
  (when (string-match-p "=\\|\\`#" nom)
    (user-error "Le nom ne peut pas contenir « = » ni commencer par « # »"))
  (when (assoc nom (metal-analyse--motifs-personnels))
    (user-error "Le motif « %s » existe déjà" nom))
  (metal-analyse--creer-fichier-motifs)
  (let ((ouvert (find-buffer-visiting metal-analyse-motifs-fichier))
        (coding-system-for-write 'utf-8-unix))
    (when (and ouvert (buffer-modified-p ouvert))
      (user-error "Enregistrez d'abord %s" (buffer-name ouvert)))
    (with-temp-buffer
      (insert-file-contents metal-analyse-motifs-fichier)
      (goto-char (point-max))
      (unless (bolp) (insert "\n"))
      (insert nom " = " motif "\n")
      (write-region nil nil metal-analyse-motifs-fichier nil 'silencieux))
    (when ouvert (with-current-buffer ouvert (revert-buffer t t t))))
  (message "Motif « %s » ajouté" nom))

(defun metal-analyse-modifier-motifs ()
  "Ouvrir le fichier des motifs personnels."
  (interactive)
  (metal-analyse--creer-fichier-motifs)
  (find-file metal-analyse-motifs-fichier))

(defun metal-analyse--menu (titre items)
  "Afficher le menu TITRE (ITEMS au format easy-menu) et exécuter le choix.
Au clavier ou sans affichage graphique, le choix se fait au minibuffer."
  (if (and (display-popup-menus-p) (mouse-event-p last-input-event))
      (popup-menu (cons titre items))
    (let (choix)
      (cl-labels ((aplatir (items)
                    (dolist (i items)
                      (cond ((vectorp i) (push (cons (aref i 0) (aref i 1)) choix))
                            ((consp i) (aplatir (cdr i)))))))
        (aplatir items))
      (let ((c (cdr (assoc (completing-read (concat titre " : ")
                                            (nreverse choix) nil t)
                           choix))))
        (cond ((null c))
              ((symbolp c) (call-interactively c))
              (t (eval c t)))))))

(defun metal-analyse-concordance (&optional event)
  "Menu du bouton « Concordance ».  EVENT est le clic, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (metal-analyse--verifier)
  (let ((motifs (mapcar
                 (lambda (m)
                   (vector (car m) `(metal-analyse-concordance-motif ,(cdr m)) t))
                 (metal-analyse--motifs-personnels))))
    (metal-analyse--menu
     "Concordance"
     `(["Expression rationnelle…" metal-analyse-concordance-regexp t]
       ("Mes motifs"
        ,@motifs
        ,@(and motifs '("--"))
        ["Enregistrer la dernière expression…" metal-analyse-enregistrer-motif t]
        ["Modifier mes motifs" metal-analyse-modifier-motifs t])
       "--"
       ["Gras" metal-analyse-concordance-gras t]
       ["Italique" metal-analyse-concordance-italique t]
       ["Souligné" metal-analyse-concordance-souligne t]))))

;; ============================================================
;;  6 bis. ÉVALUATION DES OCCURRENCES
;; ============================================================

(defun metal-analyse--bilan (evaluations)
  "Ligne de bilan de la liste EVALUATIONS (« ✓ », « ✗ » ou vide)."
  (let* ((justes (cl-count "✓" evaluations :test #'equal))
         (faux (cl-count "✗" evaluations :test #'equal))
         (n (+ justes faux)))
    (if (zerop n)
        "Évaluation : cliquez dans la colonne Éval. (✓ juste, ✗ faux positif), ou F9"
      (format "Évaluation : %d sur %d ; %d ✓, %d ✗ ; précision : %d %%"
              n (length evaluations) justes faux
              ;; Arrondi vers le bas : 100 % signifie « aucun faux positif »
              (floor (* 100 justes) n)))))

(defun metal-analyse--bornes-cellule (n)
  "Bornes (DEBUT . FIN) de la cellule N (à partir de 1) de la ligne courante."
  (save-excursion
    (beginning-of-line)
    (let ((fin (line-end-position)))
      (when (search-forward "|" fin t n)
        (let ((a (point)))
          (when (search-forward "|" fin t)
            (cons a (1- (point)))))))))

(defun metal-analyse--debut-rangee ()
  "Position de la première ligne de la rangée au point, ou nil.
Une rangée d'un tableau ajusté occupe plusieurs lignes, entre deux filets."
  (save-excursion
    (beginning-of-line)
    (when (and (looking-at-p "[ \t]*|") (not (looking-at-p "[ \t]*|-")))
      (let ((ici (point)))
        (when (metal-org-table--marque)
          (goto-char ici)
          (while (and (zerop (forward-line -1))
                      (looking-at-p "[ \t]*|[^-]"))
            (setq ici (point))))
        ;; Une rangée d'occurrence porte un lien ; l'en-tête, non.
        (goto-char ici)
        (and (looking-at-p "[ \t]*|[ \t]*\\[\\[metal-occ:") ici)))))

(defun metal-analyse--evaluations ()
  "Évaluations de toutes les rangées, dans l'ordre du tableau."
  (let ((res nil))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^[ \t]*|[ \t]*\\[\\[metal-occ:" nil t)
        (let ((b (metal-analyse--bornes-cellule 5)))
          (push (if b (string-trim (buffer-substring-no-properties (car b) (cdr b)))
                  "")
                res))
        (end-of-line)))
    (nreverse res)))

(defun metal-analyse--actualiser-bilan ()
  "Mettre à jour la ligne « Évaluation : » au-dessus du tableau."
  (let ((bilan (metal-analyse--bilan (metal-analyse--evaluations))))
    (save-excursion
      (goto-char (point-min))
      (when (re-search-forward "^Évaluation : .*$" nil t)
        (replace-match bilan t t)))
    bilan))

(defun metal-analyse-evaluer ()
  "Faire alterner l'évaluation de l'occurrence au point : ✓, ✗, vide."
  (interactive)
  (let ((debut (metal-analyse--debut-rangee)))
    (unless debut (user-error "Placez le curseur sur une occurrence"))
    (save-excursion
      (goto-char debut)
      (let* ((b (metal-analyse--bornes-cellule 5))
             (ancien (buffer-substring-no-properties (car b) (cdr b)))
             (nouveau (pcase (string-trim ancien)
                        ("" "✓") ("✓" "✗") ("✗" "")
                        (_ (user-error "La colonne Éval. contient autre chose que ✓ ou ✗"))))
             (texte (concat " " nouveau)))
        (goto-char (car b))
        (insert texte
                (make-string (max 1 (- (string-width ancien) (string-width texte)))
                             ?\s))
        (delete-region (point) (+ (point) (length ancien)))))
    (message "%s" (metal-analyse--actualiser-bilan))))

(defun metal-analyse-clic (event)
  "Évaluer l'occurrence si EVENT est dans la colonne Éval. ; sinon, clic ordinaire."
  (interactive "e")
  (let* ((posn (event-start event))
         (pos (posn-point posn)))
    (select-window (posn-window posn))
    (if (and (integerp pos)
             (save-excursion
               (goto-char pos)
               (and (metal-analyse--debut-rangee)
                    (let ((b (metal-analyse--bornes-cellule 5)))
                      (and b (<= (car b) pos) (< pos (cdr b)))))))
        (progn
          (deactivate-mark)
          (goto-char pos)
          (metal-analyse-evaluer)
          (goto-char pos))
      (mouse-set-point event (event-click-count event)))))

(defconst metal-analyse--couleurs
  '(("✓" 0 '(:foreground "#27ae60" :weight bold) prepend)
    ("✗" 0 '(:foreground "#c0392b" :weight bold) prepend))
  "Couleurs des évaluations.")

(define-minor-mode metal-analyse-evaluation-mode
  "Évaluer les occurrences d'une concordance à la souris ou avec F9."
  :keymap (let ((m (make-sparse-keymap)))
            (define-key m (kbd "<f9>") #'metal-analyse-evaluer)
            ;; Deux clics rapides comptent pour deux alternances
            (dolist (e '([mouse-1] [double-mouse-1] [triple-mouse-1]))
              (define-key m e #'metal-analyse-clic))
            m)
  (if metal-analyse-evaluation-mode
      (font-lock-add-keywords nil metal-analyse--couleurs 'append)
    (font-lock-remove-keywords nil metal-analyse--couleurs))
  (when font-lock-mode (font-lock-flush)))

(defun metal-analyse--reconnaitre ()
  "Rétablir les fonctions d'une concordance enregistrée puis rouverte."
  (let ((marque (metal-analyse--entete "MARQUE"))
        (motif (metal-analyse--entete "MOTIF"))
        (contexte (metal-analyse--entete "CONTEXTE")))
    (when (and contexte (or marque motif) (metal-analyse--entete "SOURCE"))
      (setq metal-analyse-active t
            metal-analyse--type 'concordance
            metal-analyse--critere
            (or motif (car (rassoc (string-trim marque)
                                   metal-analyse--noms-marques)))
            metal-analyse--contexte-choisi
            (let ((n (string-to-number contexte))) (if (> n 0) n 'phrase)))
      (metal-analyse-evaluation-mode 1))))

(add-hook 'org-mode-hook #'metal-analyse--reconnaitre)

;; ============================================================
;;  6 ter. MODIFIER L'EXPRESSION ET RELANCER
;; ============================================================

(defun metal-analyse--anciennes (marqueurs)
  "Occurrences du tableau courant : table position → (OCCURRENCE ÉVAL. REMARQUE).
MARQUEURS, s'il y en a, donne les positions à jour dans le document."
  (let ((table (make-hash-table)))
    (save-excursion
      (dolist (r (cdr (metal-analyse--lire-table)))
        (when (string-match "metal-occ:\\([0-9]+\\):\\([0-9]+\\)" (car r))
          (let* ((i (1- (string-to-number (match-string 1 (car r)))))
                 (pos (string-to-number (match-string 2 (car r))))
                 (m (and marqueurs (< i (length marqueurs))
                         (car (aref marqueurs i)))))
            (puthash (if (and m (marker-buffer m)) (marker-position m) pos)
                     (list (nth 2 r) (nth 4 r) (nth 5 r))
                     table)))))
    table))

(defun metal-analyse-modifier (&optional event)
  "Modifier l'expression ou le contexte de la concordance, puis relancer.
Les évaluations et les remarques des occurrences encore trouvées sont
conservées.  EVENT est le clic sur le bouton, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (unless (eq metal-analyse--type 'concordance)
    (user-error "Cette commande s'utilise dans une concordance"))
  (let* ((tampon (current-buffer))
         (source (if (buffer-live-p metal-analyse--source)
                     metal-analyse--source
                   (metal-analyse--ouvrir-source)))
         (critere (if (stringp metal-analyse--critere)
                      (metal-analyse--lire-motif metal-analyse--critere)
                    metal-analyse--critere))
         (contexte (let ((metal-analyse--contexte-defaut
                          metal-analyse--contexte-choisi))
                     (metal-analyse--lire-contexte)))
         (anciennes (metal-analyse--anciennes metal-analyse--marqueurs))
         (occ (with-current-buffer source
                (metal-analyse--chercher critere contexte)))
         (trouvees (make-hash-table))
         (retirees 0) (retirees-justes 0) (retirees-fausses 0)
         (nouvelles 0) (perdues 0))
    (unless occ
      (user-error "Aucune occurrence ; le tableau n'a pas été changé"))
    (dolist (o occ)
      (puthash (nth 0 o) (metal-analyse--cellule (nth 3 o)) trouvees)
      (unless (gethash (nth 0 o) anciennes) (setq nouvelles (1+ nouvelles))))
    (maphash
     (lambda (pos a)
       (pcase-let ((`(,texte ,eval ,remarque) a)
                   (trouve (gethash pos trouvees)))
         (unless trouve
           (setq retirees (1+ retirees))
           (pcase eval
             ("✓" (setq retirees-justes (1+ retirees-justes)))
             ("✗" (setq retirees-fausses (1+ retirees-fausses)))))
         ;; Une évaluation ✗ qui disparaît est le but recherché ; une
         ;; évaluation ✓ ou une remarque mérite une confirmation.
         (when (or (and (equal eval "✓") (not (equal trouve texte)))
                   (and (not trouve) (not (string-empty-p remarque))))
           (setq perdues (1+ perdues)))))
     anciennes)
    (when (and (> perdues 0)
               (not (y-or-n-p
                     (format "Perdre l'évaluation ✓ ou la remarque de %s ? "
                             (metal-analyse--pluriel perdues "occurrence")))))
      (user-error "Le tableau n'a pas été changé"))
    (let ((rangees (metal-analyse--rangees occ anciennes))
          (marqueurs (with-current-buffer source
                       (metal-analyse--marquer-occurrences occ))))
      (with-current-buffer tampon
        ;; Libérer les anciens marqueurs
        (mapc (lambda (m) (set-marker (car m) nil) (set-marker (cdr m) nil))
              metal-analyse--marqueurs)
        (metal-analyse--remplir
         (metal-analyse--entete-concordance critere contexte source)
         (metal-analyse--resume-concordance rangees contexte)
         rangees)
        (metal-analyse--mettre-en-page (length rangees))
        (setq metal-analyse--marqueurs marqueurs
              metal-analyse--source source
              metal-analyse--critere critere
              metal-analyse--contexte-choisi contexte
              metal-analyse--derniere tampon)
        (unless buffer-file-name
          (let ((nom (metal-analyse--nom-tampon
                      'concordance (metal-analyse--nom-critere critere))))
            (unless (string-prefix-p nom (buffer-name))
              (rename-buffer nom t))))))
    (message "%d → %s ; %s%s, %s"
             (hash-table-count anciennes)
             (metal-analyse--pluriel (length occ) "occurrence")
             (metal-analyse--pluriel retirees "retirée")
             (if (> (+ retirees-justes retirees-fausses) 0)
                 (format " (dont %d ✓ et %d ✗)" retirees-justes retirees-fausses)
               "")
             (metal-analyse--pluriel nouvelles "nouvelle"))))

;; ============================================================
;;  7. FRÉQUENCES
;; ============================================================

(defconst metal-analyse--mot-re
  (concat "aujourd['’]hui\\|prud['’]hommes?"
          "\\|[[:alpha:]]+['’]"                       ; l', d', qu', jusqu'
          "\\|[[:alnum:]]+\\(?:-[[:alnum:]]+\\)*")
  "Un mot : forme élidée, ou suite de lettres et de chiffres.
Le trait d'union fait partie du mot.")

(defun metal-analyse--forme (texte)
  "Forme normalisée de TEXTE pour le comptage : minuscules, apostrophe courbe."
  (string-replace "'" "’" (downcase (ucs-normalize-NFC-string texte))))

(defun metal-analyse--tableau-frequences (formes nom titre unite source)
  "Produire le tableau de fréquences de la liste FORMES.
NOM, TITRE et UNITE (« mots »…) servent à l'en-tête ; SOURCE est le tampon
analysé."
  (let ((table (make-hash-table :test 'equal)) (total 0) (liste nil) (rang 0))
    (dolist (f formes)
      (setq total (1+ total))
      (puthash f (1+ (gethash f table 0)) table))
    (when (zerop total) (user-error "Rien à compter"))
    (maphash (lambda (f n) (push (list n (metal-analyse--cle f) f) liste)) table)
    (setq liste (sort liste (lambda (a b)
                              (or (> (car a) (car b))
                                  (and (= (car a) (car b))
                                       (string< (cadr a) (cadr b)))))))
    (let* ((distinctes (length liste))
           (montrees (seq-take liste metal-analyse-frequences-max)))
      (metal-analyse--produire
       'frequences nom
       (list (cons "TITLE" titre)
             (cons "SOURCE" (metal-analyse--nom-source source)))
       (format "%d %s, %d forme%s différente%s%s"
               total unite distinctes
               (if (> distinctes 1) "s" "") (if (> distinctes 1) "s" "")
               (if (> distinctes (length montrees))
                   (format " ; les %d plus fréquentes sont affichées" (length montrees))
                 ""))
       (cons '("Rang" "Forme" "Fréquence" "%")
             (mapcar (lambda (x)
                       (setq rang (1+ rang))
                       (list (number-to-string rang)
                             (metal-analyse--cellule (nth 2 x))
                             (number-to-string (car x))
                             (string-replace
                              "." "," (format "%.2f" (/ (* 100.0 (car x)) total)))))
                     montrees))
       source))))

(defun metal-analyse-frequences-mots ()
  "Compter les mots du document, adresses Web exclues."
  (interactive)
  (metal-analyse--verifier)
  (let ((formes nil) (case-fold-search t))
    (dolist (seg (metal-analyse--segments))
      (let ((texte (replace-regexp-in-string
                    metal-analyse--adresse-re " " (metal-analyse--seg-texte seg)))
            (p 0))
        (while (string-match metal-analyse--mot-re texte p)
          (setq p (match-end 0))
          (push (match-string 0 texte) formes))))
    (metal-analyse--tableau-frequences
     (mapcar #'metal-analyse--forme formes)
     (buffer-name) (concat "Fréquence des mots — " (buffer-name))
     "mots" (current-buffer))))

(defun metal-analyse-frequences-occurrences ()
  "Compter les occurrences de la concordance courante, sinon de la dernière.
Les occurrences évaluées ✗ (faux positifs) ne sont pas comptées."
  (interactive)
  (let ((tampon (cond ((eq metal-analyse--type 'concordance) (current-buffer))
                      ((buffer-live-p metal-analyse--derniere) metal-analyse--derniere)
                      (t (user-error "Produisez d'abord une concordance")))))
    (let ((formes (with-current-buffer tampon
                    (save-excursion
                      (mapcar (lambda (r)
                                (metal-analyse--forme
                                 (string-replace "\\vert{}" "|" (nth 2 r))))
                              (seq-remove (lambda (r) (equal (nth 4 r) "✗"))
                                          (cdr (metal-analyse--lire-table)))))))
          (nom (replace-regexp-in-string
                "\\`\\*Concordance — \\|\\*\\(<[0-9]+>\\)?\\'" ""
                (buffer-name tampon)))
          (source (buffer-local-value 'metal-analyse--source tampon)))
      (metal-analyse--tableau-frequences
       formes nom (concat "Fréquence des occurrences — " nom) "occurrences (✗ exclus)"
       (if (buffer-live-p source) source tampon)))))

(defun metal-analyse-frequences (&optional event)
  "Menu du bouton « Fréquences ».  EVENT est le clic, s'il y a lieu.
Dans une concordance, compter directement ses occurrences."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (metal-analyse--verifier)
  (if (eq metal-analyse--type 'concordance)
      (metal-analyse-frequences-occurrences)
    (let ((commande
           (metal-analyse--choisir
            "Fréquences"
            '(("Mots du texte" . metal-analyse-frequences-mots)
              ("Occurrences de la dernière concordance"
               . metal-analyse-frequences-occurrences)))))
      (when commande (call-interactively commande)))))

;; ============================================================
;;  8. TRI D'UN TABLEAU PRODUIT
;; ============================================================

(defun metal-analyse--cle (texte)
  "Clé de tri de TEXTE : sans accents, sans casse, sans ponctuation initiale."
  (let ((s (replace-regexp-in-string
            "[\u0300-\u036f]" "" (ucs-normalize-NFD-string (downcase texte)))))
    (setq s (string-replace "œ" "oe" (string-replace "æ" "ae" s)))
    (replace-regexp-in-string "\\`[^[:alnum:]]+" "" s)))

(defun metal-analyse--lire-table ()
  "Aller à la table du tampon et en retourner les rangées (en-tête compris)."
  (goto-char (point-min))
  (unless (re-search-forward "^[ \t]*|" nil t)
    (user-error "Aucun tableau dans ce document"))
  (car (metal-org-table--lire (and (metal-org-table--marque) 'ajustee))))

(defun metal-analyse--trier-par (cle avant)
  "Trier le tableau selon la fonction CLE et la comparaison AVANT."
  (let* ((rangees (metal-analyse--lire-table))
         (ajustee (metal-org-table--marque)))
    (metal-org-table--ecrire
     (cons (car rangees)
           (mapcar #'cdr
                   (sort (mapcar (lambda (r) (cons (funcall cle r) r)) (cdr rangees))
                         (lambda (a b) (funcall avant (car a) (car b))))))
     '(1) nil)
    (when ajustee (metal-analyse--ajuster))
    (goto-char (point-min))))

(defun metal-analyse-trier (&optional event)
  "Menu du bouton « Trier ».  EVENT est le clic, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (let ((choix
         (metal-analyse--choisir
          "Trier"
          (if (eq metal-analyse--type 'concordance)
              '(("Ordre du texte" . texte)
                ("Occurrence" . occurrence)
                ("Mot à gauche" . gauche)
                ("Mot à droite" . droite)
                ("Évaluation (✗ d'abord)" . evaluation)
                ("Remarque" . remarque))
            '(("Fréquence" . rang) ("Ordre alphabétique" . forme))))))
    (cl-flet ((col (n) (lambda (r) (metal-analyse--cle (nth n r)))))
      (pcase choix
        ('texte (metal-analyse--trier-par
                 (lambda (r)
                   (if (string-match "metal-occ:\\([0-9]+\\)" (car r))
                       (string-to-number (match-string 1 (car r)))
                     most-positive-fixnum))
                 #'<))
        ('occurrence (metal-analyse--trier-par (col 2) #'string<))
        ('gauche (metal-analyse--trier-par
                  ;; Le mot le plus proche d'abord, puis les précédents
                  (lambda (r)
                    (mapconcat #'metal-analyse--cle
                               (nreverse (split-string (nth 1 r) "[ '’\u00a0\u202f]+" t))
                               " "))
                  #'string<))
        ('droite (metal-analyse--trier-par (col 3) #'string<))
        ('evaluation (metal-analyse--trier-par
                      (lambda (r) (pcase (nth 4 r) ("✗" 0) ("✓" 1) (_ 2))) #'<))
        ;; Les rangées sans remarque vont à la fin
        ('remarque (metal-analyse--trier-par
                    (lambda (r)
                      (let ((c (metal-analyse--cle (nth 5 r))))
                        (if (string-empty-p c) "\U0010ffff" c)))
                    #'string<))
        ('rang (metal-analyse--trier-par
                (lambda (r) (string-to-number (car r))) #'<))
        ('forme (metal-analyse--trier-par (col 1) #'string<))))))

;; ============================================================
;;  9. BARRE D'OUTILS
;; ============================================================

(defun metal-analyse-basculer (&optional event)
  "Passer de la barre Org à la barre d'analyse de texte, et inversement.
EVENT est le clic sur le bouton, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (metal-analyse--verifier)
  (setq metal-analyse-active (not metal-analyse-active))
  (force-mode-line-update))

(defun metal-analyse-toolbar-format ()
  "Construire la barre d'analyse de texte.
Dans un document : marquer, chercher, compter.  Dans un tableau produit :
trier, ajuster."
  (let ((replie (bound-and-true-p visual-line-mode)))
    (metal-toolbar-build
     `((:char "Org" :color "#2980b9" :scale 0.9
              :tooltip "Revenir à la barre Org" :command metal-analyse-basculer)
       (:sep)
       ,@(unless metal-analyse--type
           '((:char "G" :style bold      :color "#2c3e50"
                    :tooltip "Marquer en gras" :command gras)
             (:char "I" :style italic    :color "#2c3e50"
                    :tooltip "Marquer en italique" :command italique)
             (:char "S" :style underline :color "#2980b9"
                    :tooltip "Marquer en souligné" :command souligne)
             (:char "Concordance" :color "black" :scale 0.9 :menu t
                    :tooltip "Concordance : expression rationnelle, gras, italique ou souligné, avec contexte"
                    :command metal-analyse-concordance)))
       ,@(when (eq metal-analyse--type 'concordance)
           '((:char "Modifier" :color "black" :scale 0.9
                    :tooltip "Modifier l'expression ou le contexte et relancer, sans perdre les évaluations"
                    :command metal-analyse-modifier)))
       ,@(when metal-analyse--type
           '((:char "Trier" :color "black" :scale 0.9 :menu t
                    :tooltip "Trier le tableau" :command metal-analyse-trier)))
       ,@(pcase metal-analyse--type
           ('frequences nil)
           ('concordance
            '((:char "Fréquences" :color "black" :scale 0.9
                     :tooltip "Compter les occurrences de cette concordance"
                     :command metal-analyse-frequences)))
           (_
            '((:char "Fréquences" :color "black" :scale 0.9 :menu t
                     :tooltip "Compter les mots du texte ou les occurrences de la dernière concordance"
                     :command metal-analyse-frequences))))
       (:svg ,(metal-org--icone-retour-ligne (if replie "#2980b9" "#8a8a8a"))
             :repli "↩"
             :tooltip ,(if replie
                           "Retour à la ligne : activé (cliquer pour désactiver)"
                         "Retour à la ligne : désactivé (cliquer pour activer)")
             :command metal-org-basculer-retour-ligne)
       ,@(when metal-analyse--type
           `((:svg ,metal-org-icone-ajuster-table :repli "↔"
                   :tooltip "Ajuster le tableau à la fenêtre"
                   :command metal-analyse-ajuster-bouton))))
     :agent t :snippets nil)))

(defun metal-analyse-ajuster-bouton (&optional event)
  "Ajuster le tableau produit à la fenêtre où EVENT s'est produit."
  (interactive (list last-nonmenu-event))
  (metal-analyse--fenetre-cliquee event)
  (unless (org-at-table-p) (metal-analyse--lire-table))
  (metal-org-table-ajuster))

(provide 'metal-analyse)

;;; metal-analyse.el ends here
