;;; metal-signets.el --- Sous-listes et tri des signets -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur

;;; Commentaires:
;; Une liste de signets est un fichier Org.  Ses titres forment des
;; sous-listes, à autant de niveaux que voulu :
;;
;;   * Cours
;;   - [[…][Plan de cours]]
;;   ** TAL
;;   - [[…][spaCy]]
;;
;; Une sous-liste est désignée par son CHEMIN : la liste des titres qui y
;; mènent, ex. ("Cours" "TAL"), affichée « Cours › TAL ».  Les liens de
;; chaque sous-liste sont tenus en ordre alphabétique.
;;
;; Module commun à `metal-dashboard.el' (ajout du lien copié) et à
;; `metal-org.el' (glisser-déposer).  Tout se fait sur le texte brut, sans
;; jamais activer org-mode.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'ucs-normalize)

(declare-function metal-securite--copier-vers-corbeille "metal-securite" (chemin))

(defconst metal-signets--titre-re "^\\(\\*+\\)[ \t]+\\(.*\\)$"
  "Expression reconnaissant un titre Org.")

(defconst metal-signets--separateur " › "
  "Séparateur affiché entre les niveaux d'un chemin.")

;;; ── Arborescence ───────────────────────────────────────────────────

(defun metal-signets-clef (chaine)
  "Retourner la clef de tri de CHAINE.
Casse, accents et ponctuation initiale sont ignorés."
  (replace-regexp-in-string
   "\\`[^[:alnum:]]+" ""
   (replace-regexp-in-string
    "[\u0300-\u036f]" ""
    (ucs-normalize-NFD-string (downcase chaine)))))

(defun metal-signets--avant-p (a b)
  "Non nil si la chaîne A se classe avant B (« 2 » avant « 10 »)."
  (string-version-lessp (metal-signets-clef a) (metal-signets-clef b)))

(defun metal-signets-arbre ()
  "Retourner les sous-listes du tampon courant, dans l'ordre du fichier.
Chaque élément est (CHEMIN NIVEAU POSITION).  Un titre qui est lui-même un
lien est un signet, pas une sous-liste."
  (save-excursion
    (goto-char (point-min))
    (let (pile arbre)
      (while (re-search-forward metal-signets--titre-re nil t)
        (let ((niveau (length (match-string 1)))
              (pos (match-beginning 0))
              (titre (string-trim
                      (replace-regexp-in-string
                       "[ \t]+:[[:alnum:]_@#%:]+:[ \t]*\\'" ""
                       (match-string 2)))))
          (unless (or (string-empty-p titre) (string-prefix-p "[[" titre))
            (while (and pile (>= (caar pile) niveau)) (pop pile))
            (push (cons niveau titre) pile)
            (push (list (mapcar #'cdr (reverse pile)) niveau pos) arbre))))
      (nreverse arbre))))

(defun metal-signets-chemins (fichier)
  "Retourner les chemins des sous-listes de FICHIER, par ordre alphabétique.
Une sous-liste suit toujours immédiatement celle qui la contient."
  (when (file-exists-p fichier)
    (sort (delete-dups
           (mapcar #'car (with-temp-buffer
                           (insert-file-contents fichier)
                           (metal-signets-arbre))))
          #'metal-signets--chemin-avant-p)))

(defun metal-signets--chemin-avant-p (a b)
  "Non nil si le chemin A se classe avant le chemin B."
  (cond ((null b) nil)
        ((null a) t)
        ((metal-signets--avant-p (car a) (car b)) t)
        ((metal-signets--avant-p (car b) (car a)) nil)
        ;; Clefs égales, titres différents (« Été », « ete ») : départager
        ;; pour ne pas entremêler leurs sous-listes.
        ((not (string= (car a) (car b))) (string< (car a) (car b)))
        (t (metal-signets--chemin-avant-p (cdr a) (cdr b)))))

(defun metal-signets-chemin-nom (chemin)
  "Retourner CHEMIN sous forme affichable, ex. « Cours › TAL »."
  (string-join chemin metal-signets--separateur))

(defun metal-signets-lire-chemin (saisie chemins)
  "Convertir SAISIE en chemin ; CHEMINS sont ceux qui existent.
« Cours > Corpus » désigne la sous-liste Corpus de Cours."
  (or (cl-find saisie chemins :key #'metal-signets-chemin-nom :test #'string=)
      (split-string saisie "[›>]" t "[ \t]+")
      (user-error "Nom de sous-liste vide")))

;;; ── Tri des liens ──────────────────────────────────────────────────

(defun metal-signets--texte (element)
  "Retourner le texte selon lequel classer ELEMENT, un élément de liste."
  (let ((ligne (car (split-string element "\n"))))
    (cond
     ((string-match "\\[\\[[^]]*\\]\\[\\(.*?\\)\\]\\]" ligne) (match-string 1 ligne))
     ((string-match "\\[\\[\\(?:[a-z]+:/*\\)?\\(?:www\\.\\)?\\([^]]*\\)\\]\\]" ligne)
      (match-string 1 ligne))
     (t (string-trim (substring ligne 1))))))

(defun metal-signets--fin-contenu (debut)
  "Retourner la fin du contenu propre à la sous-liste, à partir de DEBUT.
Il s'arrête au titre suivant, quel que soit son niveau."
  (save-excursion
    (goto-char debut)
    (if (re-search-forward metal-signets--titre-re nil t)
        (match-beginning 0)
      (point-max))))

(defun metal-signets--groupes (debut fin)
  "Retourner les groupes d'éléments de liste situés entre DEBUT et FIN.
Chaque groupe est (DEBUT FIN ELEMENTS).  Un élément garde ses lignes
indentées ; un paragraphe non indenté sépare deux groupes."
  (save-excursion
    (goto-char debut)
    (let (groupes elements courant g-debut g-fin)
      (cl-flet ((clore-element ()
                  (when courant
                    (push (string-join (nreverse courant) "\n") elements)
                    (setq courant nil))))
        (while (< (point) fin)
          (let ((ligne (buffer-substring-no-properties
                        (point) (line-end-position))))
            (cond
             ((string-match-p "\\`[-+][ \t]" ligne)
              (clore-element)
              (unless g-debut (setq g-debut (point)))
              (setq courant (list ligne) g-fin (line-end-position)))
             ((string-match-p "\\`[ \t]*\\'" ligne))
             ((and g-debut (string-match-p "\\`[ \t]" ligne))
              (push ligne courant)
              (setq g-fin (line-end-position)))
             (g-debut
              (clore-element)
              (push (list g-debut g-fin (nreverse elements)) groupes)
              (setq g-debut nil elements nil))))
          (forward-line 1))
        (clore-element)
        (when g-debut
          (push (list g-debut g-fin (nreverse elements)) groupes))
        (nreverse groupes)))))

(defun metal-signets--ecrire-groupe (groupe elements)
  "Remplacer GROUPE par ELEMENTS triés ; retourner non nil si l'ordre change."
  (let ((tries (sort (copy-sequence elements)
                     (lambda (a b)
                       (metal-signets--avant-p (metal-signets--texte a)
                                               (metal-signets--texte b))))))
    (unless (equal tries (nth 2 groupe))
      (delete-region (nth 0 groupe) (nth 1 groupe))
      (goto-char (nth 0 groupe))
      (insert (string-join tries "\n"))
      t)))

(defun metal-signets-trier-tampon ()
  "Classer les liens de chaque sous-liste du tampon par ordre alphabétique.
Les titres ne bougent pas.  Retourner non nil si quelque chose a changé."
  (save-excursion
    (let ((debuts (list (point-min))) change)
      (goto-char (point-min))
      (while (re-search-forward metal-signets--titre-re nil t)
        (push (line-beginning-position 2) debuts))
      ;; De la fin vers le début : les positions restantes restent valides.
      (dolist (d debuts change)
        (dolist (g (reverse (metal-signets--groupes
                             d (metal-signets--fin-contenu d))))
          (when (metal-signets--ecrire-groupe g (nth 2 g))
            (setq change t)))))))

;;; ── Insertion ──────────────────────────────────────────────────────

(defun metal-signets--creer-chemin (chemin)
  "Créer dans le tampon les titres manquants de CHEMIN."
  (let* ((arbre (metal-signets-arbre))
         (connu (cl-loop for n from (1- (length chemin)) downto 1
                         thereis (assoc (cl-subseq chemin 0 n) arbre)))
         (reste (nthcdr (length (car connu)) chemin))
         (niveau (if connu (nth 1 connu) 0)))
    ;; Fin de la sous-arborescence du titre parent, ou du tampon.
    (goto-char (point-max))
    (when connu
      (goto-char (nth 2 connu))
      (forward-line 1)
      (goto-char (if (re-search-forward
                      (format "^\\*\\{1,%d\\}[ \t]" niveau) nil t)
                     (match-beginning 0)
                   (point-max))))
    (skip-chars-backward " \t\n")
    (dolist (titre reste)
      (setq niveau (1+ niveau))
      (insert (if (bobp) "" "\n") (if (= niveau 1) "\n" "")
              (make-string niveau ?*) " " titre))
    (when (eobp) (insert "\n"))))

(defun metal-signets-inserer-ligne (chemin ligne)
  "Insérer LIGNE à sa place alphabétique dans la sous-liste CHEMIN.
La sous-liste est créée au besoin, et ses liens propres sont reclassés.
Une LIGNE qui n'est pas un élément de liste est ajoutée à la fin."
  (unless (assoc chemin (metal-signets-arbre))
    (metal-signets--creer-chemin chemin))
  (goto-char (nth 2 (assoc chemin (metal-signets-arbre))))
  (end-of-line)
  (if (eobp) (insert "\n") (forward-char 1))
  (let* ((debut (point))
         (fin (metal-signets--fin-contenu debut))
         (groupe (and (string-match-p "\\`[-+][ \t]" ligne)
                      (car (last (metal-signets--groupes debut fin))))))
    (if groupe
        (metal-signets--ecrire-groupe groupe (append (nth 2 groupe) (list ligne)))
      (goto-char fin)
      (skip-chars-backward " \t\n")
      (insert "\n" ligne)))
  (goto-char (point-max))
  (unless (bolp) (insert "\n")))

(defun metal-signets--modifier (fichier fonction)
  "Appliquer FONCTION au texte de FICHIER et enregistrer s'il a changé.
Un tampon déjà ouvert sur FICHIER est modifié en place ; sinon tout se
fait dans un tampon temporaire.  Retourner non nil si le texte a changé."
  (let ((tampon (find-buffer-visiting fichier)))
    (if tampon
        (with-current-buffer tampon
          (let ((avant (buffer-chars-modified-tick))
                (inhibit-read-only t))
            (save-excursion
              (save-restriction (widen) (funcall fonction)))
            (unless (= avant (buffer-chars-modified-tick))
              (save-buffer)
              t)))
      (with-temp-buffer
        (when (file-exists-p fichier)
          (insert-file-contents fichier))
        (let ((avant (buffer-chars-modified-tick))
              ;; Toujours UTF-8, en gardant les fins de ligne du fichier.
              (coding-system-for-write
               (if (eq 1 (coding-system-eol-type
                          (or last-coding-system-used 'utf-8)))
                   'utf-8-dos
                 'utf-8-unix)))
          (funcall fonction)
          (unless (= avant (buffer-chars-modified-tick))
            (write-region (point-min) (point-max) fichier nil 'silence)
            t))))))

(defun metal-signets-inserer (fichier chemin ligne)
  "Insérer LIGNE dans la sous-liste CHEMIN de FICHIER et enregistrer."
  (metal-signets--modifier
   fichier (lambda () (metal-signets-inserer-ligne chemin ligne))))

;;;###autoload
(defun metal-signets-trier-fichier (fichier)
  "Classer par ordre alphabétique les liens de chaque sous-liste de FICHIER.
Une copie de l'ancienne version va dans la corbeille MetalEmacs."
  (interactive (list (or buffer-file-name
                         (user-error "Ce tampon ne visite aucun fichier"))))
  (when (and (fboundp 'metal-securite--copier-vers-corbeille)
             (with-temp-buffer
               (insert-file-contents fichier)
               (metal-signets-trier-tampon)))
    (metal-securite--copier-vers-corbeille fichier))
  (message (if (metal-signets--modifier fichier #'metal-signets-trier-tampon)
               "Liens de « %s » classés par ordre alphabétique"
             "Les liens de « %s » sont déjà en ordre alphabétique")
           (file-name-base fichier)))

(provide 'metal-signets)
;;; metal-signets.el ends here
