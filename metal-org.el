;; -*- coding: utf-8; lexical-binding: t; -*-

;; Copyright (C) 2026 Jacques Ladouceur
;; Auteur: Jacques Ladouceur
;; Version: 1.1

;; ============================================================
;; METAL-ORG — Configuration Org-mode pour MetalEmacs
;; ============================================================

;; ============================================================
;;  1. APPARENCE ET DÉMARRAGE
;; ============================================================

;; Faces des titres Org
(eval-after-load 'org
  '(progn
     (set-face-attribute 'org-level-1 nil :foreground "dark blue" :weight 'bold :height 1.3 :family "Arial")
     (set-face-attribute 'org-level-2 nil :foreground "dark green" :weight 'bold :height 1.3 :family "Arial")
     (set-face-attribute 'org-level-3 nil :foreground "dark red" :weight 'bold :height 1.2 :family "Arial")))

;; Options de démarrage
(setq org-startup-folded 'overview)
(setq org-cycle-global-at-bob t)
(setq org-cycle-separator-lines 0)

;; Style bloc-note (OneNote)
(setq-default org-startup-indented t
              org-pretty-entities t
              org-use-sub-superscripts "{}"
              org-startup-with-inline-images t
              org-image-actual-width '(300)
              org-startup-folded 'overview)

;; Espacement des lignes en Org
(add-hook 'org-mode-hook (lambda () (setq line-spacing 0.3)))

;; ;; Replier toutes les sections à l'ouverture
;; (add-hook 'org-mode-hook
;;           (lambda ()
;;             (org-overview)))

;; Ouvrir les liens dans la même fenêtre
(setq org-link-frame-setup
   '((vm . vm-visit-folder-other-frame)
     (vm-imap . vm-visit-imap-folder-other-frame)
     (gnus . org-gnus-no-new-news)
     (file . find-file)
     (wl . wl-other-frame)))

;; ============================================================
;;  2. EXPORT LATEX / BEAMER / ODT
;; ============================================================

;; Sauvegarde automatique avant export
(defun metal-org-save-before-any-export (&rest _args)
  "Save current Org buffer if modified, before any export-to-file."
  (when (and (derived-mode-p 'org-mode)
             (buffer-file-name)
             (buffer-modified-p))
    (save-buffer)))

(with-eval-after-load 'ox
  (advice-add 'org-export-to-file :before #'metal-org-save-before-any-export))

;; Chemin TeX sur macOS
(if (eq system-type 'darwin)
    (progn
      (setenv "PATH" (concat "/Library/TeX/texbin:/opt/local/bin:" (getenv "PATH")))
      (add-to-list 'exec-path "/Library/TeX/texbin")
      (add-to-list 'exec-path "/opt/local/bin")))

;; Compilateur LaTeX
(setq org-latex-compiler "xelatex")
(setq org-latex-pdf-process
      '("xelatex -interaction nonstopmode -output-directory %o %f"
        "xelatex -interaction nonstopmode -output-directory %o %f"))

;; Listings pour les blocs de code
(setq org-latex-src-block-backend 'listings)

;; AUCTeX
(use-package auctex
  :ensure t)

(require 'ox-latex)
(require 'ox-beamer)
(require 'ox-odt)

;; Reveal.js
(use-package ox-reveal
  :ensure t
  :after org
  :config
  (setq org-reveal-root
        (concat "file://" (expand-file-name "~/.emacs.d/reveal.js"))))

;; PDF dans Org
(use-package org-pdfview
  :config
  (add-to-list 'org-file-apps '("\\.pdf\\'" . (lambda (file link)
                                                 (org-pdfview-open link)))))

;; Classes LaTeX personnalisées
(seq-map (apply-partially #'add-to-list 'org-latex-classes)
         '(("koma-letter"
            "\\documentclass{scrlttr2}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("koma-article"
            "\\documentclass{scrartcl}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("koma-book"
            "\\documentclass{scrbook}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("koma-book-chapters"
            "\\documentclass{scrbook}"
            ("\\chapter{%s}" . "\\chapter*{%s}")
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("koma-report"
            "\\documentclass{scrreprt}"
            ("\\chapter{%s}" . "\\chapter*{%s}")
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("memoir"
            "\\documentclass{memoir}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("hitec"
            "\\documentclass{hitec}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("paper"
            "\\documentclass{paper}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("letter"
            "\\documentclass{letter}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("tufte-handout"
            "\\documentclass{tufte-handout}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("tufte-book"
            "\\documentclass{tufte-book}"
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("tufte-book-chapters"
            "\\documentclass{tufte-book}"
            ("\\chapter{%s}" . "\\chapter*{%s}")
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\subsection*{%s}")
            ("\\subsubsection{%s}" . "\\subsubsection*{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}"))
           ("labbook"
            "\\documentclass{labbook}"
            ("\\chapter{%s}" . "\\chapter*{%s}")
            ("\\section{%s}" . "\\section*{%s}")
            ("\\subsection{%s}" . "\\labday{%s}")
            ("\\subsubsection{%s}" . "\\experiment{%s}")
            ("\\paragraph{%s}" . "\\paragraph*{%s}")
            ("\\subparagraph{%s}" . "\\subparagraph*{%s}")
            ("beamer"
                ,(concat "\\documentclass[presentation]{beamer}\n"
                         "[DEFAULT-PACKAGES]"
                         "[PACKAGES]"
                         "[EXTRA]\n")
                ("\\section{%s}" . "\\section*{%s}")
                ("\\subsection{%s}" . "\\subsection*{%s}")
                ("\\subsubsection{%s}" . "\\subsubsection*{%s}")))))

;; (defun org-cree-pdf ()
;;   (interactive)
;;   (save-buffer)
;;   (org-beamer-export-to-pdf))

(defun my/org-compile ()
  "Compile le fichier org selon la directive #+OUTPUT_TYPE.
Sans directive, le fichier est produit comme un document (article),
pas comme une présentation."
  (interactive)
  (save-buffer)
  (let ((output-type (save-excursion
                       (goto-char (point-min))
                       (when (re-search-forward
                              "^#\\+OUTPUT_TYPE:\\s-*\\(.+\\)" nil t)
                         (string-trim (match-string 1))))))
    (pcase output-type
      ("presentation"     (org-beamer-export-to-pdf))
      ((or "document" 'nil) (org-latex-export-to-pdf))
      (_                  (message "OUTPUT_TYPE non reconnu : %s" output-type)))))

;; ============================================================
;;  3. TAB / SHIFT-TAB DANS ORG
;; ============================================================

(with-eval-after-load 'org
  (define-key org-mode-map (kbd "<tab>") #'org-cycle)
  (define-key org-mode-map (kbd "TAB")   #'org-cycle)
  (define-key org-mode-map [backtab]     #'org-shifttab))

;; ============================================================
;;  4. RACCOURCIS CLAVIER ORG
;; ============================================================

(global-set-key (kbd "C-c c") 'org-capture)

(add-hook 'org-mode-hook
          (lambda ()
            (define-key org-mode-map (kbd "<f5>") #'org-insert-structure-template)
            ;; (define-key org-mode-map (kbd "M-<f8>") #'my/org-compile)
            ;; (define-key org-mode-map (kbd "S-<f8>") #'org-latex-export-to-pdf)
            (define-key org-mode-map (kbd "<f8>") #'my/org-compile)))

;; ============================================================
;;  5. FORMATAGE GRAS / ITALIQUE / SOULIGNÉ / BARRÉ / CODE
;; ============================================================

(defun trim-selection-to-word-boundaries ()
  "Ajuste la sélection pour qu'elle commence et se termine aux limites des mots,
en excluant les espaces au début et à la fin."
  (interactive)
  (if (use-region-p)
      (let* ((beg (region-beginning))
             (end (region-end))
             (text (buffer-substring-no-properties beg end))
             (trimmed (string-trim text))
             (new-beg (progn (goto-char beg)
                             (re-search-forward "[^\s,.:;]" nil t)
                             (backward-char)
                             (point)))
             (new-end (progn (goto-char end)
                             (re-search-backward "[^\s,.:;]" nil t)
                             (forward-char)
                             (point))))
        (goto-char new-beg)
        (set-mark new-end)
        (activate-mark))
    (message "Aucune sélection active.")))

(defun my/org-toggle-wrap-with (delim)
  "Bascule l'encadrement de la région ou du mot/segment autour du point avec DELIM.

Sans région :
- Si le point est entre deux DELIM sur la même ligne, on les enlève
  (sauf cas spécial du gras quand DELIM est \"*\").
- Sinon, on bascule sur le mot au point."
  (let ((len (length delim)))
    (if (use-region-p)
        ;; ----- CAS REGION -----
        (let* ((beg (region-beginning))
               (end (region-end)))
          (save-excursion
            ;; Si la région est déjà exactement entourée par DELIM, on les enlève
            (if (and (<= (+ beg len) end)
                     (string= (buffer-substring-no-properties beg (+ beg len)) delim)
                     (string= (buffer-substring-no-properties (- end len) end) delim))
                (progn
                  (delete-region (- end len) end)
                  (delete-region beg (+ beg len)))
              ;; Sinon, on resserre éventuellement aux mots et on ajoute DELIM
              (when (fboundp 'trim-selection-to-word-boundaries)
                (trim-selection-to-word-boundaries))
              (setq beg (region-beginning)
                    end (region-end))
              (goto-char end)
              (insert delim)
              (goto-char beg)
              (insert delim))))

      ;; ----- CAS SANS REGION -----
      (let* ((pos (point))
             (line-beg (line-beginning-position))
             (line-end (line-end-position))
             ;; délimiteur ouvrant le plus proche avant le point (sur la ligne)
             (open (save-excursion
                     (goto-char pos)
                     (when (search-backward delim line-beg t)
                       (point))))
             ;; délimiteur fermant le plus proche après le point (sur la ligne)
             (close (save-excursion
                      (goto-char pos)
                      (when (search-forward delim line-end t)
                        (- (point) len)))))
        (cond
         ;; 1) On est entre deux DELIM sur la même ligne
         ((and open close (< open pos) (> close pos)
               ;; Cas spécial : si DELIM = "*" et on est dans **...** ou ***...***,
               ;; NE PAS retirer les délimiteurs (laisser l'italique gérer ça).
               (let ((ok t))
                 (when (string= delim "*")
                   (save-excursion
                     (let ((run-left 1)
                           (run-right 1))
                       ;; Longueur de la "course" de * à gauche (run-left)
                       (goto-char open)
                       (while (and (> (point) line-beg)
                                   (eq (char-before) ?*))
                         (setq run-left (1+ run-left))
                         (backward-char))
                       ;; Longueur de la "course" de * à droite (run-right)
                       (goto-char close)
                       (while (and (< (point) line-end)
                                   (eq (char-after (1+ (point))) ?*))
                         (setq run-right (1+ run-right))
                         (forward-char))
                       ;; Si on a plus d'un * de chaque côté (gras ou gras+italique),
                       ;; on ne retire pas ici : on laisse metal-quarto-italic décider.
                       (unless (and (= run-left 1) (= run-right 1))
                         (setq ok nil)))))
                 ok))
          (save-excursion
            (delete-region close (+ close len))   ; fermer
            (delete-region open (+ open len))))   ; ouvrir

         ;; 2) Sinon, on bascule sur le mot au point comme avant
         (t
          (let ((bounds (bounds-of-thing-at-point 'word)))
            (if bounds
                (let ((beg (car bounds))
                      (end (cdr bounds)))
                  (save-excursion
                    (if (and (>= beg len)
                             (<= (+ end len) (point-max))
                             (string=
                              (buffer-substring-no-properties (- beg len) beg) delim)
                             (string=
                              (buffer-substring-no-properties end (+ end len)) delim))
                        ;; DELIM mot DELIM -> on enlève
                        (progn
                          (delete-region end (+ end len))
                          (delete-region (- beg len) beg))
                      ;; Sinon on ajoute
                      (goto-char end)
                      (insert delim)
                      (goto-char beg)
                      (insert delim))))
              (message "Aucun mot trouve.")))))))

    ;; Si on vient de poser les DELIM sans région (cas mot), replacer le point dedans
    (when (and (not (use-region-p))
               (> len 0))
      (backward-char len))))

(defun select-style ()
  "Sélectionne la région si le curseur est sur du texte mis en forme
(gras, italique, souligné, barré ou code).
Si aucun texte mis en forme n'est trouvé, ne sélectionne rien."
  (interactive)
  (let ((bounds nil))
    (cond
     ;; Org-mode
     ((derived-mode-p 'org-mode)
      (let* ((element (org-element-context))
             (type (org-element-type element)))
        (when (memq type '(bold italic underline strike-through verbatim code))
          (setq bounds (cons (org-element-property :begin element)
                             (org-element-property :end element))))))
     ;; Markdown
     ((derived-mode-p 'markdown-mode)
      (setq bounds (markdown-get-enclosing-delimiters)))
     ;; reStructuredText
     ((derived-mode-p 'rst-mode)
      (setq bounds (rst-get-enclosing-delimiters)))
     ;; Texte enrichi (face properties)
     ((or (derived-mode-p 'text-mode) (derived-mode-p 'fundamental-mode))
      (let ((faces '(bold italic underline strike-through font-lock-variable-name-face
                    font-lock-keyword-face font-lock-function-name-face)))
        (when (cl-some (lambda (face) (get-text-property (point) 'face)) faces)
          (setq bounds (bounds-of-thing-at-point 'word))))))
    (if bounds
        (progn
          (goto-char (car bounds))
          (set-mark (cdr bounds))
          (message "Région stylisée sélectionnée"))
      (message "Pas de texte mis en forme trouvé"))))

(defun gras ()
  "Basculer la mise en forme gras (en entourant avec *) en org-mode."
  (interactive)
  (my/org-toggle-wrap-with "*"))

(defun italique ()
  "Basculer la mise en forme italique (en entourant avec /) en org-mode."
  (interactive)
  (my/org-toggle-wrap-with "/"))

(defun souligne ()
  "Basculer la mise en forme souligné (en entourant avec _) en org-mode."
  (interactive)
  (my/org-toggle-wrap-with "_"))

(defun barre ()
  "Basculer la mise en forme barré (en entourant avec +) en org-mode."
  (interactive)
  (my/org-toggle-wrap-with "+"))

(defun code ()
  "Basculer la mise en forme code (en entourant avec ~) en org-mode."
  (interactive)
  (my/org-toggle-wrap-with "~"))

;; Raccourcis formatage
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "M-g") 'gras)))
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "M-i") 'italique)))
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "M-s") 'souligne)))

;; ============================================================
;;  6. EXTRACTION GRAS / ITALIQUE / SOULIGNÉ
;; ============================================================



(defun extraire-gras ()
  "Extraire les mots/expressions en gras (*...*) du buffer courant."
  (interactive)
  (let ((gras-words '())
        (buffer-name "*GRAS*")
        (texte (buffer-substring-no-properties (point-min) (point-max)))
        (pos 0))
    (while (string-match "\\*\\([^*\n]\\{1,300\\}\\)\\*" texte pos)
      (let ((mot (string-trim (match-string 1 texte))))
        (when (and (> (length mot) 0)
                   (string-match-p "[[:alpha:]]" mot))
          (push mot gras-words)))
      (setq pos (match-end 0)))
    (with-current-buffer (get-buffer-create buffer-name)
      (erase-buffer)
      (dolist (word (reverse gras-words))
        (insert word "\n"))
      (goto-char (point-min))
      (tab-line-mode 1))
    (switch-to-buffer-other-window buffer-name)
    (message "Mots en gras extraits dans le buffer '%s'." buffer-name)))

(defun extraire-italique ()
  "Extraire les mots/expressions en italique (/.../) du buffer courant."
  (interactive)
  (let ((ital-words '())
        (buffer-name "*ITALIQUES*")
        (texte (buffer-substring-no-properties (point-min) (point-max)))
        (pos 0))
    (while (string-match "/\\([^/\n]\\{1,1200\\}\\)/" texte pos)
      (let ((mot (string-trim (match-string 1 texte))))
        (when (and (> (length mot) 0)
                   (string-match-p "[[:alpha:]]" mot))
          (push mot ital-words)))
      (setq pos (match-end 0)))
    (with-current-buffer (get-buffer-create buffer-name)
      (erase-buffer)
      (dolist (word (reverse ital-words))
        (insert word "\n"))
      (goto-char (point-min))
      (tab-line-mode 1))
    (switch-to-buffer-other-window buffer-name)
    (message "Mots en italique extraits dans le buffer '%s'." buffer-name)))
   

(defun extraire-souligne ()
  "Extraire les mots/expressions soulignés (_..._) du buffer courant."
  (interactive)
  (let ((soul-words '())
        (buffer-name "*SOULIGNÉS*")
        (texte (buffer-substring-no-properties (point-min) (point-max)))
        (pos 0))
    (while (string-match "_\\([^_\n]\\{1,300\\}\\)_" texte pos)
      (let ((mot (string-trim (match-string 1 texte))))
        (when (and (> (length mot) 0)
                   (string-match-p "[[:alpha:]]" mot))
          (push mot soul-words)))
      (setq pos (match-end 0)))
    (with-current-buffer (get-buffer-create buffer-name)
      (erase-buffer)
      (dolist (word (reverse soul-words))
        (insert word "\n"))
      (goto-char (point-min))
      (tab-line-mode 1))
    (switch-to-buffer-other-window buffer-name)
    (message "Mots soulignés extraits dans le buffer '%s'." buffer-name)))


(defun extraire-barre ()
  "Extraire les mots/expressions barrés (+...+) du buffer courant."
  (interactive)
  (let ((barre-words '())
        (buffer-name "*BARRÉS*")
        (texte (buffer-substring-no-properties (point-min) (point-max)))
        (pos 0))
    (while (string-match "\\+\\([^+\n]\\{1,300\\}\\)\\+" texte pos)
      (let ((mot (string-trim (match-string 1 texte))))
        (when (and (> (length mot) 0)
                   (string-match-p "[[:alpha:]]" mot))
          (push mot barre-words)))
      (setq pos (match-end 0)))
    (with-current-buffer (get-buffer-create buffer-name)
      (erase-buffer)
      (dolist (word (reverse barre-words))
        (insert word "\n"))
      (goto-char (point-min))
      (tab-line-mode 1))
    (switch-to-buffer-other-window buffer-name)
    (message "Mots barrés extraits dans le buffer '%s'." buffer-name)))

;; Raccourcis extraction
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "C-c g") 'extraire-gras)))
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "C-c i") 'extraire-italique)))
(add-hook 'org-mode-hook (lambda () (local-set-key (kbd "C-c s") 'extraire-souligne)))

;; ============================================================
;;  7. CONVERSION LISTE → TABLE ORG
;; ============================================================


(defun metal-liste-a-table-sep--decouper-cellule (texte largeur)
  "Découpe TEXTE en une liste de chaînes, chacune ≤ LARGEUR caractères.
La coupure se fait à la frontière des mots (après un espace).
Si un mot seul dépasse LARGEUR, il est laissé tel quel sur sa
propre ligne."
  (let ((mots (split-string (string-trim texte) "\\s-+" t))
        (lignes nil)
        (ligne ""))
    (dolist (mot mots)
      (cond
       ;; Premier mot de la ligne : on le pose.
       ((string-empty-p ligne)
        (setq ligne mot))
       ;; Le mot rentre encore dans la ligne courante.
       ((<= (+ (length ligne) 1 (length mot)) largeur)
        (setq ligne (concat ligne " " mot)))
       ;; Le mot ne rentre plus : on ferme la ligne et on
       ;; recommence avec le mot courant.
       (t
        (push ligne lignes)
        (setq ligne mot))))
    (unless (string-empty-p ligne)
      (push ligne lignes))
    (nreverse lignes)))

(defun metal-liste-a-table-sep (beg end separator)
  "Convertit la région en table Org multilignes.

Demande un SEPARATOR (par exemple « , », « ; » ou « \\t »).

Chaque ligne de la région est découpée selon SEPARATOR pour
produire une rangée de la table. La largeur de chaque colonne
est calculée automatiquement à partir de la largeur de la
fenêtre divisée par le nombre de colonnes. Les cellules trop
longues sont **éclatées sur plusieurs lignes physiques** en
respectant la frontière des mots. Les autres cellules de la
même rangée restent vides sur les lignes supplémentaires. Un
séparateur horizontal `|---|` est inséré entre chaque rangée
originale pour distinguer visuellement les rangées.

Si le buffer courant n'est pas en `org-mode` (par exemple un
buffer d'extraction comme `*ITALIQUES*`), la fonction y active
`org-mode` pour que la table soit alignée correctement."
  (interactive "r\nsSéparateur : ")
  (let* ((sep (if (string= separator "\\t") "\t" separator))
         (text  (buffer-substring-no-properties beg end))
         (lignes-source (split-string text "\n" t))
         (ncols (when lignes-source
                  (length (split-string (car lignes-source) sep))))
         ;; Largeur disponible : largeur de la fenêtre moins les
         ;; caractères de séparation entre cellules.
         (window-width (window-body-width))
         (overhead (+ (1+ ncols) (* 2 ncols)))
         (col-width (max 6 (ceiling (- window-width overhead) ncols))))
    (delete-region beg end)
    (goto-char beg)
    (when (and ncols (> ncols 0))
      ;; Séparateur horizontal initial.
      (insert "|" (mapconcat (lambda (_) "--") (number-sequence 1 ncols) "+") "|\n")
      ;; Traiter chaque ligne source : la découper en cellules,
      ;; éclater chaque cellule longue, puis composer les lignes
      ;; physiques de la table.
      (dolist (ligne-source lignes-source)
        (let* ((cellules (split-string ligne-source sep))
               ;; Pour chaque cellule, calculer la liste de ses
               ;; lignes éclatées (1 ou plusieurs selon la
               ;; longueur).
               (cellules-eclatees
                (mapcar (lambda (c)
                          (metal-liste-a-table-sep--decouper-cellule
                           c col-width))
                        cellules))
               ;; Nombre de lignes physiques nécessaires pour
               ;; cette rangée (= max sur toutes les cellules).
               (nb-lignes (apply #'max
                                 (mapcar #'length cellules-eclatees))))
          ;; Émettre les nb-lignes lignes physiques.
          (dotimes (i nb-lignes)
            (insert "|"
                    (mapconcat
                     (lambda (cell-lignes)
                       (let ((contenu (or (nth i cell-lignes) "")))
                         (concat " " contenu " ")))
                     cellules-eclatees
                     "|")
                    "|\n"))
          ;; Séparateur horizontal entre rangées originales.
          (insert "|" (mapconcat (lambda (_) "--") (number-sequence 1 ncols) "+") "|\n"))))
    ;; Si le buffer n'est pas en org-mode (typiquement un buffer
    ;; d'extraction comme *ITALIQUES*), l'activer pour permettre
    ;; l'alignement de la table.
    (unless (derived-mode-p 'org-mode)
      (org-mode))
    ;; Réaligner la table : se positionner DANS la table.
    (save-excursion
      (goto-char beg)
      (forward-line 1)  ; sauter le premier séparateur horizontal
      (when (looking-at "|")
        (org-table-align)))))


(defun metal-liste-a-table-ncol (beg end n)
  "Convert a plain list (one item per line) in region to an N-column Org table."
  (interactive "r\nnColumns: ")
  (let* ((text  (buffer-substring-no-properties beg end))
         (items (split-string text "\n" t))
         (i 0))
    (delete-region beg end)
    (goto-char beg)
    (while items
      (let ((row '()))
        (dotimes (_ n)
          (push (if items (pop items) "") row))
        (insert "|" (mapconcat (lambda (c) (concat " " c " ")) (nreverse row) "|") "|\n")
        (setq i (1+ i))))
    (when (or (derived-mode-p 'org-mode)
              (bound-and-true-p orgtbl-mode))
      (save-excursion (goto-char beg) (org-table-align)))))

;; ------------------------------------------------------------
;;  Créer une table : `metal-org-table-creer' (bouton de la barre)
;; ------------------------------------------------------------
;;
;; Avec une sélection, chaque ligne devient une rangée, découpée selon un
;; séparateur ; sans sélection, on insère une table vide.  Les rangées
;; restent sur une seule ligne : `metal-org-table-ajuster' les répartit
;; ensuite au besoin.

(defun metal-org-table--deviner-separateur (lignes)
  "Séparateur présent dans toutes les LIGNES, ou nil."
  (seq-find (lambda (sep)
              (seq-every-p (lambda (l) (string-search sep l)) lignes))
            '("\t" ";" "|" ",")))

(defun metal-org-table--lire-separateur (lignes)
  "Demander le séparateur de colonnes, en proposant celui des LIGNES."
  (let* ((defaut (metal-org-table--deviner-separateur lignes))
         (saisie (read-string
                  (if defaut
                      (format "Séparateur de colonnes (défaut : %s) : "
                              (if (string= defaut "\t") "tabulation" defaut))
                    "Séparateur de colonnes (\\t pour une tabulation) : ")
                  nil nil defaut)))
    (cond ((string-empty-p saisie) (user-error "Aucun séparateur indiqué"))
          ((member (downcase saisie) '("\\t" "tab" "tabulation")) "\t")
          (t saisie))))

(defun metal-org-table--decouper-ligne (ligne sep)
  "Découper LIGNE en cellules selon SEP (une espace vaut une suite d'espaces)."
  (let ((ligne (string-trim ligne "[ \r]+" "[ \r]+")))
    (when (string= sep "|")
      ;; Barres extérieures éventuelles : « | a | b | »
      (setq ligne (string-remove-suffix "|" (string-remove-prefix "|" ligne))))
    (mapcar (lambda (cellule)
              ;; Une barre dans une cellule couperait la colonne en deux
              (string-replace "|" "\\vert{}" (string-trim cellule)))
            (split-string ligne
                          (if (string= sep " ") " +" (regexp-quote sep))))))

(defun metal-org-table--inserer (rangees &optional filet)
  "Insérer au point une table faite des RANGEES (listes de cellules).
Avec FILET, placer un filet sous la première.  Le point finit dans la
première cellule."
  (let ((debut (point-marker))
        (ncols (apply #'max (mapcar #'length rangees))))
    ;; Ne pas fusionner avec une table voisine
    (when (save-excursion
            (and (zerop (forward-line -1)) (looking-at-p "[ \t]*|")))
      (insert "\n")
      (set-marker debut (point)))
    (dolist (rangee rangees)
      (insert "| "
              (string-join (append rangee
                                   (make-list (- ncols (length rangee)) ""))
                           " | ")
              " |\n")
      (when filet
        (insert "|" (string-join (make-list ncols "---") "+") "|\n")
        (setq filet nil)))
    (when (looking-at-p "[ \t]*|")
      (insert "\n"))
    (goto-char debut)
    (org-table-align)
    (goto-char debut)
    (forward-char 2)
    (set-marker debut nil)))

(defun metal-org-table--depuis-region (beg end)
  "Convertir en table les lignes comprises entre BEG et END."
  (let* ((beg (save-excursion (goto-char beg) (line-beginning-position)))
         (end (save-excursion
                (goto-char end)
                (if (and (bolp) (> end beg)) (1- end) (line-end-position))))
         (lignes (seq-remove #'string-blank-p
                             (split-string (buffer-substring beg end) "\n"))))
    (unless lignes
      (user-error "La sélection est vide"))
    (when (save-excursion
            (goto-char beg)
            (re-search-forward org-table-line-regexp end t))
      (user-error "La sélection contient déjà une table"))
    (let ((sep (metal-org-table--lire-separateur lignes)))
      (unless (seq-some (lambda (l) (string-search sep l)) lignes)
        (user-error "Séparateur « %s » absent de la sélection" sep))
      (let ((rangees (mapcar (lambda (l) (metal-org-table--decouper-ligne l sep))
                             lignes)))
        (deactivate-mark)
        (atomic-change-group
          (goto-char beg)
          (delete-region beg (min (1+ end) (point-max)))
          (metal-org-table--inserer rangees))
        (message "Table créée : %d rangées, %d colonnes"
                 (length rangees) (apply #'max (mapcar #'length rangees)))))))

(defun metal-org-table--vide (ncols)
  "Insérer une table vide de NCOLS colonnes : un en-tête et une rangée.
Si la ligne courante contient du texte, la table est placée dessous."
  (unless (and (integerp ncols) (<= 1 ncols 50))
    (user-error "Indiquez un nombre de colonnes entre 1 et 50"))
  (when (org-at-heading-p)
    (org-fold-show-entry))
  (atomic-change-group
    (if (save-excursion (beginning-of-line) (looking-at-p "[ \t]*$"))
        (delete-region (line-beginning-position)
                       (min (1+ (line-end-position)) (point-max)))
      (unless (zerop (forward-line 1))
        (goto-char (point-max)))
      (unless (bolp) (insert "\n")))
    (metal-org-table--inserer
     (list (make-list ncols "") (make-list ncols "")) t))
  (message "Tab : cellule suivante (ajoute une rangée à la fin)"))

(defun metal-org-table-creer (&optional event)
  "Créer une table Org.
Si du texte est sélectionné, demander le séparateur de colonnes : chaque
ligne de la sélection devient une rangée.  Sinon, demander le nombre de
colonnes et insérer une table vide.  EVENT est le clic sur le bouton,
s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (unless (derived-mode-p 'org-mode)
    (user-error "Cette commande s'utilise dans un fichier Org"))
  (cond ((use-region-p)
         (metal-org-table--depuis-region (region-beginning) (region-end)))
        ((org-at-table-p)
         (user-error "Le curseur est déjà dans une table"))
        (t (metal-org-table--vide (read-number "Nombre de colonnes : " 3)))))

;; ------------------------------------------------------------
;;  Aligner les colonnes : F6, et automatiquement pendant la frappe
;; ------------------------------------------------------------
;;
;; Org n'aligne une table qu'avec Tab, Entrée ou C-c C-c.  Ici, elle est
;; aussi réalignée après une courte pause dans la frappe, sans déplacer
;; le curseur dans le texte de la cellule.

(defcustom metal-org-table-alignement-auto t
  "Si non nil, réaligner la table au point après une pause dans la frappe."
  :type 'boolean
  :group 'metal-org)

(defcustom metal-org-table-alignement-delai 0.4
  "Pause, en secondes, avant le réalignement automatique d'une table."
  :type 'number
  :group 'metal-org)

(defconst metal-org-table--alignement-max 30000
  "Taille (en caractères) au-delà de laquelle une table n'est plus
réalignée pendant la frappe, pour ne pas ralentir la saisie.")

;; Défini par term/ns-win (macOS seulement)
(defvar ns-working-overlay)

(defvar metal-org-table--minuterie nil
  "Minuterie du réalignement en attente.")

(defvar-local metal-org-table--tick nil
  "État du texte (`buffer-chars-modified-tick') à la dernière commande.")

(defun metal-org-table--dans-cellule-p ()
  "Non-nil si le point est dans une cellule d'une rangée complète.
Une rangée en cours de frappe, sans barre finale, ne compte pas."
  (and (org-at-table-p)
       (not (org-at-table-hline-p))
       (string-search "|" (buffer-substring-no-properties
                           (line-beginning-position) (point)))
       (looking-at-p ".*|[ \t]*$")))

(defun metal-org-table--aligner-sur-place ()
  "Aligner la table au point en gardant le curseur au même endroit du texte."
  (if (not (metal-org-table--dans-cellule-p))
      (org-table-align)
    (let* ((colonne (org-table-current-column))
           (ligne (count-lines (org-table-begin) (line-beginning-position)))
           ;; Caractères de la cellule situés avant le curseur
           (decalage (length (string-trim-left
                              (buffer-substring-no-properties
                               (save-excursion (search-backward "|") (1+ (point)))
                               (point))))))
      (org-table-align)
      (goto-char (org-table-begin))
      (forward-line ligne)
      (search-forward "|" (line-end-position) t colonne)
      (let* ((debut (point))
             (fin (save-excursion
                    (if (search-forward "|" (line-end-position) t)
                        (1- (point))
                      (line-end-position))))
             (texte (progn (skip-chars-forward " " fin) (point))))
        (goto-char (if (= texte fin)
                       (min fin (1+ debut)) ; cellule vide
                     (min fin (+ texte decalage))))))))

(defun metal-org-table-aligner ()
  "Aligner les colonnes de la table Org au point."
  (interactive)
  (unless (org-at-table-p)
    (user-error "Placez le curseur dans une table Org"))
  (metal-org-table--aligner-sur-place))

(defun metal-org-table--aligner-auto (tampon)
  "Réaligner la table au point si TAMPON est toujours le tampon courant."
  (setq metal-org-table--minuterie nil)
  (when (and (buffer-live-p tampon)
             (eq tampon (window-buffer (selected-window))))
    (with-current-buffer tampon
      (when (and metal-org-table-alignement-auto
                 (not buffer-read-only)
                 (not (use-region-p))
                 ;; Accent en cours de composition (macOS)
                 (not (and (boundp 'ns-working-overlay)
                           (overlayp ns-working-overlay)
                           (overlay-buffer ns-working-overlay)))
                 (metal-org-table--dans-cellule-p)
                 (< (- (org-table-end) (org-table-begin))
                    metal-org-table--alignement-max))
        (metal-org-table--aligner-sur-place)
        (setq metal-org-table--tick (buffer-chars-modified-tick))))))

(defun metal-org-table--apres-commande ()
  "Planifier le réalignement si la dernière commande a modifié une table."
  (let ((tick (buffer-chars-modified-tick)))
    (unless (eql tick metal-org-table--tick)
      (setq metal-org-table--tick tick)
      (when (timerp metal-org-table--minuterie)
        (cancel-timer metal-org-table--minuterie)
        (setq metal-org-table--minuterie nil))
      (when (and metal-org-table-alignement-auto
                 ;; Réaligner après une annulation la contrarierait
                 (not (memq this-command '(undo undo-only undo-redo
                                           undo-tree-undo undo-tree-redo)))
                 (org-at-table-p))
        (setq metal-org-table--minuterie
              (run-with-idle-timer metal-org-table-alignement-delai nil
                                   #'metal-org-table--aligner-auto
                                   (current-buffer)))))))

(defun metal-org-table--activer-alignement ()
  "Activer l'alignement automatique des tables dans le tampon courant."
  (setq metal-org-table--tick (buffer-chars-modified-tick))
  (add-hook 'post-command-hook #'metal-org-table--apres-commande nil t))

(add-hook 'org-mode-hook #'metal-org-table--activer-alignement)

(with-eval-after-load 'org
  (define-key org-mode-map (kbd "<f6>") #'metal-org-table-aligner))

;; ------------------------------------------------------------
;;  Ajuster une table Org à la largeur de la fenêtre
;; ------------------------------------------------------------
;;
;;   C-c l      `metal-org-table-ajuster'   adapter la table à la fenêtre
;;   C-c L      `metal-org-table-retablir'  revenir à une ligne par rangée
;;
;; Les cellules trop longues sont réparties sur plusieurs lignes, et un
;; filet sépare les rangées. La ligne « #+ATTR_METAL: :ajuste t », placée
;; juste au-dessus de la table, indique que chaque bloc entre deux filets
;; est une seule rangée : on peut donc réajuster la table après un
;; changement de fenêtre, ou la rétablir. « :filets » garde la position
;; des filets d'origine (nombre de rangées situées au-dessus de chacun).

(defconst metal-org-table--marque-re
  "^[ \t]*#\\+ATTR_METAL:.*:ajuste t.*$"
  "Ligne qui signale une table ajustée par `metal-org-table-ajuster'.")

(defconst metal-org-table--insecable-re
  (concat "\\(?:\\[\\[[^]\n]+\\]\\(?:\\[[^]\n]+\\]\\)?\\]"  ; lien
          "\\|\\\\(.+?\\\\)"                                ; formule \(...\)
          "\\|~[^~ \n]\\(?:[^~\n]*[^~ \n]\\)?~"             ; code
          "\\|=[^= \n]\\(?:[^=\n]*[^= \n]\\)?=\\)")         ; verbatim
  "Éléments Org qui doivent rester entiers sur une même ligne.")

(defconst metal-org-table--emphase-re
  (concat "\\(?:\\*[^* \n]\\(?:[^*\n]*[^* \n]\\)?\\*"       ; gras
          "\\|/[^/ \n]\\(?:[^/\n]*[^/ \n]\\)?/"             ; italique
          "\\|_[^_ \n]\\(?:[^_\n]*[^_ \n]\\)?_"             ; souligné
          "\\|\\+[^+ \n]\\(?:[^+\n]*[^+ \n]\\)?\\+\\)"      ; barré
          "\\(?:[^[:alnum:]*/_+]\\|\\'\\)")
  "Passage mis en forme, suivi d'un caractère qui n'est pas une lettre.")

(defun metal-org-table--largeur-texte (texte)
  "Largeur affichée de TEXTE ; un lien compte pour sa description."
  (string-width
   (if (bound-and-true-p org-link-descriptive)
       (replace-regexp-in-string
        "\\[\\[\\([^]\n]+\\)\\]\\(?:\\[\\([^]\n]+\\)\\]\\)?\\]"
        (lambda (m) (or (match-string 2 m) (match-string 1 m)))
        texte t t)
     texte)))

(defun metal-org-table--mots (texte)
  "Découper TEXTE en mots ; un lien ou un extrait de code compte pour un mot.
Dans un passage mis en forme, chaque mot reçoit ses propres marques :
« *un deux* » donne « *un* » et « *deux* ». La propriété `metal-suite'
du second permet à `metal-org-table--joindre' de les réunir."
  (let ((mots nil) (pos 0) (fin (length texte)))
    (while (string-match "[^ \t\n]" texte pos)
      (let* ((debut (match-beginning 0)) (p debut) (prefixe "") (suite nil))
        (while (and (< p fin) (not (memq (aref texte p) '(?\s ?\t ?\n))))
          (let ((ouvrant (or (= p debut)
                             (memq (aref texte (1- p))
                                   '(?\( ?' ?\" ?{ ?- ?’ ?«)))))
            (cond
             ;; Lien, formule, code : un seul bloc.
             ((and (or ouvrant (memq (aref texte p) '(?\[ ?\\)))
                   (eq (string-match metal-org-table--insecable-re texte p) p))
              (setq p (match-end 0)))
             ;; Mise en forme : un morceau par mot (ou par lien).
             ((and ouvrant
                   (eq (string-match metal-org-table--emphase-re texte p) p))
              (let* ((marque (substring texte p (1+ p)))
                     (f (string-match (regexp-quote marque) texte (1+ p)))
                     (morceaux (metal-org-table--mots
                                (substring texte (1+ p) f))))
                (setq prefixe (substring texte debut p))
                (while (cdr morceaux)
                  (push (metal-org-table--morceau
                         prefixe marque (pop morceaux) suite)
                        mots)
                  (setq prefixe "" suite t))
                (setq prefixe (metal-org-table--morceau
                               prefixe marque (car morceaux) suite)
                      p (1+ f)
                      debut p)))
             (t (setq p (1+ p))))))
        (push (concat prefixe (substring texte debut p)) mots)
        (setq pos p)))
    ;; Deux passages voisins de même marque (« *a* *b* ») restent
    ;; ensemble : séparés, ils seraient confondus avec un seul passage.
    (let ((resultat nil))
      (dolist (mot (nreverse mots))
        (if (and resultat
                 (not (get-text-property 0 'metal-suite mot))
                 (metal-org-table--meme-marque-p (car resultat) mot))
            (setcar resultat (concat (car resultat) " " mot))
          (push mot resultat)))
      (nreverse resultat))))

(defun metal-org-table--morceau (prefixe marque mot suite)
  "Entourer MOT de MARQUE après PREFIXE ; SUITE s'il continue un passage."
  (let ((m (concat prefixe marque mot marque)))
    (if suite (propertize m 'metal-suite t) m)))

(defun metal-org-table--meme-marque-p (a b)
  "Non-nil si A se termine et si B commence par la même marque Org."
  (and (not (string-empty-p a)) (not (string-empty-p b))
       (eq (aref a (1- (length a))) (aref b 0))
       (memq (aref b 0) '(?* ?/ ?_ ?+))))

(defun metal-org-table--joindre (a b fusion)
  "Joindre A et B par une espace ; si FUSION, réunir le passage mis en forme."
  (if (and fusion (metal-org-table--meme-marque-p a b))
      (concat (substring a 0 -1) " " (substring b 1))
    (concat a " " b)))

(defun metal-org-table--decouper (texte largeur)
  "Répartir TEXTE sur des lignes d'au plus LARGEUR colonnes affichées.
Un mot plus long que LARGEUR reste entier. Retourne au moins une ligne."
  (let ((lignes nil) (ligne nil))
    (dolist (mot (metal-org-table--mots texte))
      (let ((essai (if ligne
                       (metal-org-table--joindre
                        ligne mot (get-text-property 0 'metal-suite mot))
                     mot)))
        (if (or (null ligne)
                (<= (metal-org-table--largeur-texte essai) largeur))
            (setq ligne essai)
          (push ligne lignes)
          (setq ligne mot))))
    (mapcar #'substring-no-properties
            (nreverse (cons (or ligne "") lignes)))))

(defun metal-org-table--largeurs (rangees disponible)
  "Largeur de chaque colonne de RANGEES pour tenir dans DISPONIBLE colonnes.
Les colonnes étroites gardent leur largeur ; les plus larges se
partagent le reste. Aucune n'est plus étroite que son mot le plus long."
  (let* ((colonnes (apply #'cl-mapcar #'list rangees))
         (naturelles (mapcar (lambda (col)
                               (apply #'max 1 (mapcar #'metal-org-table--largeur-texte col)))
                             colonnes))
         (minimales (mapcar
                     (lambda (col)
                       (apply #'max 1
                              (mapcar #'metal-org-table--largeur-texte
                                      (mapcan #'metal-org-table--mots
                                              (copy-sequence col)))))
                     colonnes))
         (plafond (apply #'max naturelles))
         (calcul (lambda (p)
                   (cl-mapcar (lambda (n m) (max m (min n p)))
                              naturelles minimales)))
         (largeurs (funcall calcul plafond)))
    (while (and (> plafond 1) (> (apply #'+ largeurs) disponible))
      (setq plafond (1- plafond)
            largeurs (funcall calcul plafond)))
    ;; Distribuer les quelques colonnes perdues par l'arrondi.
    (let ((reste (- disponible (apply #'+ largeurs))))
      (cl-mapcar (lambda (l n)
                   (if (and (> reste 0) (< l n))
                       (progn (setq reste (1- reste)) (1+ l))
                     l))
                 largeurs naturelles))))

(defun metal-org-table--lire (par-blocs)
  "Lire la table au point. Retourner (RANGEES . FILETS).
RANGEES est une liste de listes de cellules, toutes de même longueur.
FILETS donne, pour chaque filet, le nombre de rangées au-dessus de lui.
Si PAR-BLOCS est non-nil, les lignes situées entre deux filets sont
réunies en une seule rangée ; la valeur `ajustee' indique une table
répartie par `metal-org-table-ajuster'."
  (let ((rangees nil) (filets nil) (bloc nil))
    (cl-flet ((fermer ()
                (when bloc
                  (let* ((lignes (nreverse bloc))
                         (n (apply #'max (mapcar #'length lignes))))
                    (push (cl-loop for i below n collect
                                   (let ((parties
                                          (delete "" (mapcar
                                                      (lambda (l)
                                                        (or (nth i l) ""))
                                                      lignes))))
                                     (if parties
                                         (cl-reduce
                                          (lambda (a b)
                                            (metal-org-table--joindre
                                             a b (eq par-blocs 'ajustee)))
                                          parties)
                                       "")))
                          rangees))
                  (setq bloc nil))))
      (dolist (ligne (org-table-to-lisp
                      (buffer-substring-no-properties
                       (org-table-begin) (org-table-end))))
        (cond ((eq ligne 'hline)
               (fermer)
               (cl-pushnew (length rangees) filets))
              (par-blocs (push ligne bloc))
              (t (push ligne rangees))))
      (fermer))
    (let ((n (apply #'max 0 (mapcar #'length rangees))))
      (cons (mapcar (lambda (r)
                      (append r (make-list (- n (length r)) "")))
                    (nreverse rangees))
            (nreverse filets)))))

(defun metal-org-table--marque ()
  "Position de la ligne #+ATTR_METAL de la table au point, ou nil.
Elle peut être séparée de la table par d'autres lignes #+ (légende…)."
  (save-excursion
    (goto-char (org-table-begin))
    (let ((trouvee nil))
      (while (and (not trouvee)
                  (zerop (forward-line -1))
                  (looking-at-p "[ \t]*#\\+"))
        (when (looking-at-p metal-org-table--marque-re)
          (setq trouvee (point))))
      trouvee)))

(defun metal-org-table--filets-origine (marque)
  "Lire la liste :filets de la ligne située à MARQUE."
  (save-excursion
    (goto-char marque)
    (when (re-search-forward ":filets \\([0-9,]+\\)" (line-end-position) t)
      (mapcar #'string-to-number (split-string (match-string 1) "," t)))))

(defun metal-org-table--ecrire (rangees filets largeurs)
  "Remplacer la table au point par RANGEES, avec un filet après chaque FILETS.
Si LARGEURS est non-nil, répartir les cellules sur plusieurs lignes et
séparer toutes les rangées ; la ligne #+ATTR_METAL est tenue à jour."
  (let* ((marque (metal-org-table--marque))
         (debut (copy-marker (org-table-begin)))
         (fin (copy-marker (org-table-end)))
         (marge (save-excursion (goto-char debut)
                                (buffer-substring-no-properties
                                 (point) (progn (skip-chars-forward " \t")
                                                (point)))))
         (n (length rangees))
         (i 0)
         (filet (concat marge "|-\n"))
         (texte
          (with-temp-buffer
            (when (memq 0 filets) (insert filet))
            (dolist (rangee rangees)
              (setq i (1+ i))
              (let* ((cellules (if largeurs
                                   (cl-mapcar #'metal-org-table--decouper
                                              rangee largeurs)
                                 (mapcar #'list rangee))))
                (dotimes (k (apply #'max (mapcar #'length cellules)))
                  (insert marge "| "
                          (mapconcat (lambda (c) (or (nth k c) ""))
                                     cellules " | ")
                          " |\n")))
              (when (or (memq i filets) (and largeurs (< i n)))
                (insert filet)))
            (buffer-string))))
    (when marque
      (save-excursion
        (goto-char marque)
        (delete-region (point) (line-beginning-position 2))))
    (goto-char debut)
    (delete-region debut fin)
    (when largeurs
      (insert marge "#+ATTR_METAL: :ajuste t"
              (if filets
                  (concat " :filets " (mapconcat #'number-to-string filets ","))
                "")
              "\n"))
    (save-excursion (insert texte))
    (org-table-align)
    (set-marker debut nil)
    (set-marker fin nil)))

(defun metal-org-table--verifier ()
  "Signaler une erreur si la table au point ne peut pas être ajustée."
  (unless (and (derived-mode-p 'org-mode) (org-at-table-p))
    (user-error "Placez le curseur dans une table Org"))
  (when (save-excursion
          (goto-char (org-table-end))
          (looking-at-p "[ \t]*#\\+TBLFM:"))
    (user-error "Table avec formules (#+TBLFM) : l'ajuster fausserait les calculs")))

(defun metal-org-table--largeur-disponible (ncols)
  "Largeur que peuvent occuper les cellules d'une table de NCOLS colonnes."
  (save-excursion
    (goto-char (org-table-begin))
    (let ((prefixe (get-text-property (point) 'line-prefix)))
      (- (window-max-chars-per-line)
         1                              ; garder une colonne libre à droite
         (current-indentation)
         (if (stringp prefixe) (string-width prefixe) 0) ; org-indent-mode
         (1+ (* 3 ncols))))))           ; « | » et espaces

(defun metal-org-table-ajuster (&optional par-blocs)
  "Ajuster la table Org au point à la largeur de la fenêtre.
Les cellules trop longues sont réparties sur plusieurs lignes, sans
couper les mots ni les liens ; le gras, l'italique, le souligné et le
barré sont conservés d'une ligne à l'autre. Relancer la
commande après un changement de fenêtre recalcule la répartition ; si
la table tient au complet, elle retrouve une ligne par rangée.

Avec un argument PAR-BLOCS (\\[universal-argument]), considérer que la
table est déjà répartie : les lignes entre deux filets forment une seule
rangée. Utile pour une table produite par `metal-liste-a-table-sep'."
  (interactive "P")
  (metal-org-table--verifier)
  (let* ((marque (metal-org-table--marque))
         (table (metal-org-table--lire (if marque 'ajustee par-blocs)))
         (rangees (car table))
         (filets (if marque
                     (metal-org-table--filets-origine marque)
                   (cdr table))))
    (unless (and rangees (car rangees))
      (user-error "Table vide"))
    (let* ((disponible (metal-org-table--largeur-disponible
                        (length (car rangees))))
           (naturelle (apply #'+ (metal-org-table--largeurs
                                  rangees most-positive-fixnum))))
      (if (<= naturelle disponible)
          (progn
            (metal-org-table--ecrire rangees filets nil)
            (message "La table tient dans la fenêtre"))
        (let ((largeurs (metal-org-table--largeurs rangees disponible)))
          (metal-org-table--ecrire rangees filets largeurs)
          (if (> (apply #'+ largeurs) disponible)
              (message "Table réduite au minimum, mais encore trop large : trop de colonnes ou mots trop longs")
            (message "Table ajustée à la fenêtre (C-c L pour rétablir)")))))))

(defun metal-org-table-retablir ()
  "Rétablir une ligne par rangée dans une table ajustée.
À utiliser avant de trier la table ou de l'exporter."
  (interactive)
  (metal-org-table--verifier)
  (let ((marque (metal-org-table--marque)))
    (unless marque
      (user-error "Cette table n'a pas été ajustée"))
    (metal-org-table--ecrire (car (metal-org-table--lire 'ajustee))
                             (metal-org-table--filets-origine marque)
                             nil)
    (message "Table rétablie")))

(with-eval-after-load 'org
  (define-key org-mode-map (kbd "C-c l") #'metal-org-table-ajuster)
  (define-key org-mode-map (kbd "C-c L") #'metal-org-table-retablir))

;; ============================================================
;;  8. HEADER-LINE / TOOLBAR ORG
;; ============================================================

(require 'metal-toolbar)

(defun my-header-line-menu ()
  "Affiche un menu déroulant pour extraire du contenu mis en forme."
  (interactive)
  (let ((choice (x-popup-menu
                 t
                 '("Choisir une option"
                   ("Options"
                    ("Extraire ce qui est en gras"      . extraire-gras)
                    ("Extraire ce qui est en italique"  . extraire-italique)
                    ("Extraire ce qui est souligné"     . extraire-souligne)
                    ("Extraire ce qui est barré"        . extraire-barre))))))
    (when choice
      (if (fboundp choice)
          (funcall choice)
        (message "Fonction non définie : %s" choice)))))

(defun aide-memoire-org ()
  "Ouvre l'aide-mémoire orgcard.pdf."
  (interactive)
  (find-file "~/.emacs.d/orgcard.pdf"))

;; --- Retour à la ligne automatique ---

(defun metal-org--icone-retour-ligne (couleur)
  "Pictogramme SVG du retour à la ligne automatique, tracé en COULEUR."
  (concat "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 36 36'>"
          "<g fill='none' stroke='" couleur "' stroke-width='3'"
          " stroke-linecap='round' stroke-linejoin='round'>"
          "<path d='M5 9H31M5 18H26A5 5 0 0 1 26 28H19M5 28H11'/>"
          "<path d='M23 24L19 28L23 32'/></g></svg>"))

;; Un clic dans la barre d'une fenêtre ne sélectionne pas cette fenêtre.
(defun metal-org--selectionner-fenetre-cliquee (event)
  "Sélectionner la fenêtre où EVENT s'est produit, si c'est un clic."
  (when (mouse-event-p event)
    (let ((fenetre (posn-window (event-start event))))
      (when (window-live-p fenetre)
        (select-window fenetre)))))

(defconst metal-org-icone-creer-table
  (concat
   "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 36 36'>"
   "<rect x='3' y='5' width='30' height='24' rx='2.5' fill='#E1E8ED'"
   " stroke='#66757F' stroke-width='2'/>"
   "<path d='M4 13H32M13 6V28M23 6V28M4 21H32' fill='none'"
   " stroke='#66757F' stroke-width='1.8'/>"
   "<circle cx='27' cy='26' r='8.5' fill='#3E9B4F'/>"
   "<path d='M27 21.5V30.5M22.5 26H31.5' fill='none' stroke='#FFFFFF'"
   " stroke-width='2.8' stroke-linecap='round'/></svg>")
  "Pictogramme « créer une table ».")

(defconst metal-org-icone-ajuster-table
  (concat
   "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 36 36'>"
   "<rect x='3' y='3' width='30' height='19' rx='2.5' fill='#E1E8ED'"
   " stroke='#66757F' stroke-width='2'/>"
   "<path d='M4 9.5H32M13 4V21M23 4V21M4 15.5H32' fill='none'"
   " stroke='#66757F' stroke-width='1.8'/>"
   "<path d='M4 29.5H32M8.5 25.5L4 29.5L8.5 33.5M27.5 25.5L32 29.5L27.5 33.5'"
   " fill='none' stroke='#2980b9' stroke-width='2.8'"
   " stroke-linecap='round' stroke-linejoin='round'/></svg>")
  "Pictogramme « ajuster la table à la largeur de la fenêtre ».")

(defun metal-org-table-ajuster-bouton (&optional event)
  "Ajuster la table au curseur, dans la fenêtre où EVENT s'est produit.
Commande du bouton de la barre ; voir `metal-org-table-ajuster'."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (metal-org-table-ajuster))

(defun metal-org-basculer-retour-ligne (&optional event)
  "Activer ou désactiver le retour à la ligne automatique dans ce tampon.
Désactivé, chaque ligne reste d'un seul tenant et déborde à droite de la
fenêtre, ce qui convient aux tables larges.  Le texte du fichier n'est
pas modifié.  EVENT est le clic sur le bouton, s'il y a lieu : on agit
alors sur la fenêtre cliquée."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (if (bound-and-true-p visual-line-mode)
      (progn
        (visual-line-mode -1)
        (setq-local truncate-lines t))
    (visual-line-mode 1)
    ;; Revenir au bord gauche si la fenêtre avait défilé vers la droite
    (dolist (fenetre (get-buffer-window-list nil nil t))
      (set-window-hscroll fenetre 0)))
  (force-mode-line-update)
  (message "Retour à la ligne automatique : %s"
           (if visual-line-mode "activé" "désactivé")))

(defun metal-org-toolbar-format ()
  "Construit la barre d'outils Org via `metal-toolbar-build'.
Formatage typographique en lettres stylées (G/I/S/B), reste en emoji.
Dans un fichier .sec (séance d'assemblée), greffe aussi le segment
Secrétaire via `:secretaire t' : le bouton 🗒️ apparaît à côté de 🤖, et
bascule vers la barre du secrétaire (qui remplace alors les boutons Org)."
  (let ((sec-p (and buffer-file-name
                    (string-suffix-p ".sec" buffer-file-name))))
    (metal-toolbar-build
     `((:char "G" :style bold      :color "#2c3e50"
              :tooltip "Gras" :command gras)
       (:char "I" :style italic    :color "#2c3e50"
              :tooltip "Italique" :command italique)
       (:char "S" :style underline :color "#2980b9"
              :tooltip "Souligné" :command souligne)
       (:char "B" :style strike    :color "#c0392b"
              :tooltip "Barré" :command barre)
       (:char "</>" :color "#8e44ad"
              :tooltip "Code inline" :command code)
       (:sep)
       (:char "PDF" :color "#c0392b" :scale 0.9
              :tooltip "Produire le PDF" :command my/org-compile)
       ;; Un mot plutôt qu'une loupe : le chevron ▾ (:menu t) signale
       ;; que le bouton ouvre une liste de choix.
       (:char "Extraire" :color "black" :scale 0.9 :menu t
              :tooltip "Extraire (gras / italique / souligné / barré)"
              :command my-header-line-menu)
       ;; Bleu : lignes repliées ; gris : lignes d'un seul tenant.
       (:svg ,(metal-org--icone-retour-ligne
               (if (bound-and-true-p visual-line-mode) "#2980b9" "#8a8a8a"))
             :repli "↩"
             :tooltip ,(if (bound-and-true-p visual-line-mode)
                           "Retour à la ligne : activé (cliquer pour désactiver)"
                         "Retour à la ligne : désactivé (cliquer pour activer)")
             :command metal-org-basculer-retour-ligne)
       (:svg ,metal-org-icone-creer-table :repli "▦"
             :tooltip "Créer une table (à partir de la sélection, sinon vide)"
             :command metal-org-table-creer)
       (:svg ,metal-org-icone-ajuster-table :repli "↔"
             :tooltip "Ajuster la table à la fenêtre (C-c l) — rétablir : C-c L"
             :command metal-org-table-ajuster-bouton)
       (:sep)
       (:emoji "📖" :tooltip "Wiktionnaire" :command search-wiktionary)
       (:emoji "🌐" :tooltip "Wikipédia" :command search-wikipedia)
       (:emoji "❓" :tooltip "Aide-mémoire (orgcard)" :command aide-memoire-org))
     :agent t
     :secretaire sec-p)))

(defun metal-org-header-line ()
  "Active la barre d'outils dans le tampon Org courant."
  (metal-toolbar-setup-header-line-style)
  (setq-local header-line-format
              '(:eval (metal-org-toolbar-format))))

;; Activer la header-line dans org-mode
(add-hook 'org-mode-hook #'metal-org-header-line)

;; ============================================================
;;  8 bis. AIDE-MÉMOIRE (METAL.org)
;; ============================================================
;;
;; Le bouton METAL du tableau de bord affiche METAL.org en lecture seule,
;; mis en page : touches en relief, barres des tables masquées, titres
;; cliquables.  Tout passe par des overlays : le fichier n'est pas modifié
;; et reste un fichier Org ordinaire (touche « e » pour l'éditer).
;; Conventions du fichier : tables à deux colonnes, touches puis action ;
;; « / » sépare deux raccourcis dans une même cellule ; sous un titre
;; « Vocabulaire… », la première colonne contient des mots, pas des touches.

(declare-function metal-apparence-couleur "metal-apparence")

(defcustom metal-aide-memoire-fichier
  (expand-file-name "METAL.org" user-emacs-directory)
  "Fichier Org de l'aide-mémoire de MetalEmacs."
  :type 'file
  :group 'metal-org)

(defvar-local metal-aide-memoire--remappages nil
  "Remappages de faces posés par `metal-aide-memoire-mode'.")

(defconst metal-aide-memoire--fleches
  '(("<left>" . "←") ("<right>" . "→") ("<up>" . "↑") ("<down>" . "↓"))
  "Affichage des touches fléchées.")

(defun metal-aide-memoire--couleur (nom repli-clair repli-sombre)
  "Couleur NOM du thème, sinon REPLI-CLAIR ou REPLI-SOMBRE."
  (let ((repli (if (if (fboundp 'metal-apparence-sombre-p)
                       (metal-apparence-sombre-p)
                     (eq (frame-parameter nil 'background-mode) 'dark))
                   repli-sombre repli-clair)))
    (if (fboundp 'metal-apparence-couleur)
        (metal-apparence-couleur nom repli)
      repli)))

(defun metal-aide-memoire--overlay (debut fin &rest proprietes)
  "Poser entre DEBUT et FIN un overlay portant PROPRIETES."
  (let ((ov (make-overlay debut fin)))
    (overlay-put ov 'metal-aide-memoire t)
    (overlay-put ov 'evaporate t)
    (while proprietes
      (overlay-put ov (pop proprietes) (pop proprietes)))
    ov))

(defun metal-aide-memoire--decorer-touches (debut fin face)
  "Mettre en relief, avec FACE, les raccourcis situés entre DEBUT et FIN."
  (save-excursion
    (goto-char debut)
    (while (< (point) fin)
      (let* ((d (point))
             (sep (save-excursion (search-forward " / " fin t)))
             (f (if sep (- sep 3) fin))
             (brut (buffer-substring-no-properties d f))
             (texte (seq-reduce (lambda (s x) (string-replace (car x) (cdr x) s))
                                metal-aide-memoire--fleches brut)))
        (metal-aide-memoire--overlay
         d f 'display (propertize (concat " " texte " ") 'face face))
        (when sep
          (metal-aide-memoire--overlay f sep 'display "  "))
        (goto-char (or sep fin))))))

(defun metal-aide-memoire--decorer-table (face)
  "Mettre en page la table au point ; FACE est celle des touches."
  (let ((debut (point)) (largeur 0) rangees)
    (while (looking-at "[ \t]*| *\\(.*?\\) *| *\\(.*?\\)\\( *|[ \t]*\\)$")
      (setq largeur (max largeur (- (match-end 1) (match-beginning 1))))
      (push (list (line-beginning-position)
                  (match-beginning 1) (match-end 1)
                  (match-beginning 2) (match-end 2) (line-end-position))
            rangees)
      (forward-line 1))
    ;; Table d'une autre forme (filet, trois colonnes…) : la laisser telle quelle
    (if (null rangees)
        (forward-line 1)
      (let ((colonne (+ 6 (max 21 largeur))))
        (pcase-dolist (`(,bol ,d1 ,f1 ,d2 ,f2 ,eol) rangees)
          (metal-aide-memoire--overlay
           bol eol 'wrap-prefix `(space :align-to ,colonne))
          (metal-aide-memoire--overlay bol d1 'display '(space :width 2))
          (metal-aide-memoire--decorer-touches d1 f1 face)
          (metal-aide-memoire--overlay
           f1 d2 'display `(space :align-to ,colonne))
          (metal-aide-memoire--overlay f2 eol 'invisible t))))
    (max debut (point))))

(defun metal-aide-memoire--decorer ()
  "Mettre en page l'aide-mémoire du tampon courant."
  (remove-overlays nil nil 'metal-aide-memoire t)
  (remove-overlays nil nil 'my/org-header t)
  (let* ((fond (metal-aide-memoire--couleur 'bg-inactive "#e6e6e6" "#404040"))
         ;; Un cadre de la couleur de la page, tracé vers l'intérieur,
         ;; sépare les touches d'une ligne à l'autre.
         (page (or (face-background 'default nil t) "white"))
         (face-touche `(:inherit fixed-pitch :height 0.9 :background ,fond
                        :box (:line-width (1 . -2) :color ,page)))
         (face face-touche)
         (carte (let ((m (make-sparse-keymap)))
                  (define-key m [mouse-1] #'metal-aide-memoire-plier)
                  m)))
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-min))
        ;; En-tête #+… : remplacé par le titre
        (let ((titre (when (re-search-forward "^#\\+TITLE:[ \t]*\\(.+\\)$" nil t)
                       (match-string-no-properties 1))))
          (goto-char (point-min))
          (when (and titre (re-search-forward "^\\*+ " nil t))
            (metal-aide-memoire--overlay
             (point-min) (line-beginning-position)
             'display (concat "\n"
                              (propertize titre 'face
                                          `(:inherit variable-pitch
                                            :height 1.8 :weight bold
                                            :foreground
                                            ,(face-foreground 'default nil t)))
                              "\n\n"))))
        (goto-char (point-min))
        (while (not (eobp))
          (cond
           ((looking-at "\\*+ ")
            (metal-aide-memoire--overlay (match-beginning 0) (match-end 0)
                                         'invisible t)
            (metal-aide-memoire--overlay
             (match-end 0) (line-end-position)
             'keymap carte 'mouse-face 'highlight 'pointer 'hand
             'help-echo "Cliquer pour plier ou déplier")
            ;; Sous « Vocabulaire… », la première colonne contient des mots
            ;; et non des touches
            (setq face (if (looking-at-p "\\*+ Vocabulaire")
                           '(:inherit variable-pitch :weight bold)
                         face-touche))
            (forward-line 1))
           ((looking-at "[ \t]*|")
            (metal-aide-memoire--decorer-table face))
           (t (forward-line 1))))))))

(defun metal-aide-memoire-plier (&optional event)
  "Plier ou déplier la section au point, ou celle du clic EVENT."
  (interactive (list last-nonmenu-event))
  (when (mouse-event-p event)
    (metal-org--selectionner-fenetre-cliquee event)
    (when-let* ((pos (posn-point (event-start event))))
      (when (number-or-marker-p pos) (goto-char pos))))
  (if (org-before-first-heading-p)
      (metal-aide-memoire-plier-tout)
    (org-back-to-heading t)
    ;; Sous un titre déjà plié : agir sur ce titre
    (while (and (org-invisible-p (point)) (org-up-heading-safe)))
    (if (org-fold-folded-p (line-end-position))
        (org-fold-show-subtree)
      (org-fold-hide-subtree))))

(defun metal-aide-memoire-plier-tout (&optional event)
  "Ne montrer que les titres principaux, ou tout déplier.
EVENT est le clic sur le bouton, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (if (save-excursion
        (goto-char (point-min))
        (let (plie)
          (while (and (not plie) (re-search-forward "^\\* " nil t))
            (setq plie (org-fold-folded-p (line-end-position))))
          plie))
      (org-fold-show-all)
    (org-overview))
  (message nil))

(defun metal-aide-memoire-fermer (&optional event)
  "Fermer l'aide-mémoire.  EVENT est le clic, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (quit-window))

(defun metal-aide-memoire-modifier (&optional event)
  "Quitter l'affichage mis en page pour modifier le fichier Org.
EVENT est le clic, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (metal-aide-memoire-mode -1)
  (message "Modification de l'aide-mémoire ; le bouton METAL rétablit l'affichage"))

(defun metal-aide-memoire--barre ()
  "Barre d'outils de l'aide-mémoire."
  (concat
   "  "
   (mapconcat
    (lambda (x)
      (metal-toolbar-button (propertize (nth 0 x) 'face 'variable-pitch)
                            (nth 1 x) (nth 2 x)))
    '(("Tout plier" "Titres seulement, ou tout (S-TAB)"
       metal-aide-memoire-plier-tout)
      ("Chercher" "Chercher dans l'aide-mémoire (C-s)"
       metal-aide-memoire-chercher)
      ("Modifier" "Modifier le fichier METAL.org (e)"
       metal-aide-memoire-modifier)
      ("Fermer" "Fermer (q)" metal-aide-memoire-fermer))
    "    ")))

(defun metal-aide-memoire-chercher (&optional event)
  "Chercher dans l'aide-mémoire.  EVENT est le clic, s'il y a lieu."
  (interactive (list last-nonmenu-event))
  (metal-org--selectionner-fenetre-cliquee event)
  (org-fold-show-all)
  (call-interactively (if (fboundp 'consult-line) #'consult-line
                        #'isearch-forward)))

(defvar metal-aide-memoire-mode-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "TAB") #'metal-aide-memoire-plier)
    (define-key m (kbd "<tab>") #'metal-aide-memoire-plier)
    (define-key m (kbd "RET") #'metal-aide-memoire-plier)
    (define-key m [backtab] #'metal-aide-memoire-plier-tout)
    (define-key m (kbd "C-s") #'metal-aide-memoire-chercher)
    (define-key m (kbd "e") #'metal-aide-memoire-modifier)
    (define-key m (kbd "q") #'metal-aide-memoire-fermer)
    m)
  "Touches de l'affichage de l'aide-mémoire.")

(define-minor-mode metal-aide-memoire-mode
  "Affichage en lecture seule, mis en page, de l'aide-mémoire METAL.org."
  :lighter nil
  :keymap metal-aide-memoire-mode-map
  (mapc #'face-remap-remove-relative metal-aide-memoire--remappages)
  (setq metal-aide-memoire--remappages nil)
  (if metal-aide-memoire-mode
      (let ((titre (metal-aide-memoire--couleur 'blue "#0031a9" "#79a8ff")))
        (when (bound-and-true-p org-indent-mode) (org-indent-mode -1))
        (setq metal-aide-memoire--remappages
              (list (face-remap-add-relative 'default 'variable-pitch)
                    (face-remap-add-relative
                     'org-level-1 `(:inherit variable-pitch :height 1.3
                                    :weight bold :foreground ,titre))
                    (face-remap-add-relative
                     'org-level-2 `(:inherit (shadow variable-pitch) :height 1.0
                                    :weight bold
                                    :foreground ,(face-foreground 'shadow nil t)))
                    (face-remap-add-relative
                     'header-line `(:background
                                    ,(face-background 'default nil t)
                                    :foreground ,titre))
                    ;; Org met les tables en bleu et en chasse fixe
                    (face-remap-add-relative
                     'org-table `(:inherit variable-pitch
                                  :foreground ,(face-foreground 'default nil t)))))
        (setq-local buffer-read-only t
                    line-prefix '(space :width 3)
                    wrap-prefix '(space :width 3)
                    line-spacing 0.35
                    global-hl-line-mode nil
                    header-line-format '(:eval (metal-aide-memoire--barre)))
        (when (fboundp 'global-hl-line-unhighlight)
          (global-hl-line-unhighlight))
        (when (bound-and-true-p hl-line-mode) (hl-line-mode -1))
        (metal-aide-memoire--decorer))
    (remove-overlays nil nil 'metal-aide-memoire t)
    (mapc #'kill-local-variable
          '(line-prefix wrap-prefix global-hl-line-mode))
    (setq buffer-read-only (and buffer-file-name
                                (not (file-writable-p buffer-file-name))))
    (setq-local line-spacing 0.3)
    (when org-startup-indented (org-indent-mode 1))
    (metal-org-header-line)))

;; Suivre le passage du thème clair au thème sombre
(defun metal-aide-memoire--suivre-theme ()
  "Refaire la mise en page de l'aide-mémoire après un changement de thème."
  (when-let* ((tampon (find-buffer-visiting metal-aide-memoire-fichier)))
    (with-current-buffer tampon
      (when metal-aide-memoire-mode (metal-aide-memoire-mode 1)))))
(add-hook 'metal-apparence-apres-changement-hook
          #'metal-aide-memoire--suivre-theme)

;;;###autoload
(defun metal-aide-memoire-ouvrir ()
  "Afficher l'aide-mémoire de MetalEmacs (METAL.org), mis en page."
  (interactive)
  (unless (file-readable-p metal-aide-memoire-fichier)
    (user-error "Aide-mémoire introuvable : %s" metal-aide-memoire-fichier))
  ;; Après une mise à jour, relire le fichier sans poser de question
  (when-let* ((tampon (find-buffer-visiting metal-aide-memoire-fichier)))
    (with-current-buffer tampon
      (unless (or (buffer-modified-p) (verify-visited-file-modtime))
        (revert-buffer t t))))
  (find-file metal-aide-memoire-fichier)
  (metal-aide-memoire-mode 1))

;; ============================================================
;;  9. DRAG & DROP DE LIENS WEB DANS UN FICHIER ORG
;; ============================================================

(defcustom metal-org-signets-dir
  (expand-file-name "~/Documents/MetalEmacs/Signets/")
  "Dossier contenant les fichiers de signets (`.org').
Calque de `metal-dashboard-notes-dir' : plusieurs fichiers thématiques
de signets peuvent coexister dans ce dossier. Placé dans
~/Documents/MetalEmacs/ pour survivre aux mises à jour de MetalEmacs."
  :type 'directory
  :group 'metal-org)

(defvar metal-org-links-file
  (expand-file-name "Signets.org" metal-org-signets-dir)
  "Fichier de signets actif où les liens web sont classés par section.
Pointe par défaut vers `Signets.org' dans `metal-org-signets-dir'.
`metal-org-selectionner-signets' change ce fichier actif.")

;; Cache des sections — évite de relire le fichier à chaque drop
(defvar metal-org--sections-cache nil
  "Cache : (MODTIME . SECTIONS).")

(defcustom metal-org-dnd-demander-fichier t
  "Si non-nil, le drop demande d'abord dans quel fichier de signets classer.
À nil, le lien est classé directement dans le fichier actif
`metal-org-links-file\=' et le glisser-déposer n'affiche plus qu'un seul
menu ; on change alors de fichier avec `metal-org-selectionner-signets\='
ou depuis le tableau de bord."
  :type 'boolean
  :group 'metal-org)

(defcustom metal-org-dnd-chrono nil
  "Si non-nil, journaliser la durée de chaque étape du drop dans *Messages*.
Sert à situer une lenteur : latence entre le dépôt et l'affichage du
premier menu, lecture du dossier, lecture des sections, écriture."
  :type 'boolean
  :group 'metal-org)

(defmacro metal-org--chrono (etiquette &rest corps)
  "Exécuter CORPS et journaliser sa durée sous ETIQUETTE si le chrono est actif."
  (declare (indent 1))
  `(if (not metal-org-dnd-chrono)
       (progn ,@corps)
     (let ((metal-org--chrono-debut (current-time)))
       (prog1 (progn ,@corps)
         (message "⏱ %s : %.3f s" ,etiquette
                  (float-time (time-since metal-org--chrono-debut)))))))

(defun metal-org--migrer-signets-si-besoin ()
  "Déplacer l'ancien `Signets.org' unique vers le nouveau dossier.
Migration unique : l'ancien emplacement était un fichier unique
`~/Documents/MetalEmacs/Signets.org' à côté du nouveau dossier
`Signets/'. Le fichier est déplacé tel quel comme un fichier de
signets parmi d'autres."
  (let* ((ancien (expand-file-name "~/Documents/MetalEmacs/Signets.org"))
         (cible (expand-file-name "Signets.org" metal-org-signets-dir)))
    (when (and (file-exists-p ancien)
               (not (file-exists-p cible)))
      (make-directory metal-org-signets-dir t)
      (rename-file ancien cible)
      (message "🔖 Signets.org déplacé : %s → %s" ancien cible))))

(metal-org--migrer-signets-si-besoin)

(defun metal-org-links-ensure-file ()
  "Crée le dossier et le fichier de signets actif s'ils n'existent pas."
  (let ((dir (file-name-directory metal-org-links-file)))
    (unless (file-exists-p dir)
      (make-directory dir t))
    (unless (file-exists-p metal-org-links-file)
      (with-temp-file metal-org-links-file
        (insert (format "#+TITLE: %s\n\n* Général\n"
                        (file-name-base metal-org-links-file)))))))

(defun metal-org-selectionner-signets (filepath)
  "Définir FILEPATH comme fichier de signets actif.
Invalide le cache des sections pour forcer une relecture."
  (setq metal-org-links-file (expand-file-name filepath))
  (setq metal-org--sections-cache nil))

(defun metal-org--signets-fichiers ()
  "Liste des fichiers de signets (`.org') du dossier, l'actif en tête.
Retourne une liste de chemins absolus. Le fichier actif
`metal-org-links-file' apparaît toujours en premier (dernier utilisé),
suivi des autres fichiers triés par nom.

La comparaison se fait sur les noms développés et non avec
`file-equal-p', qui appelle `file-truename' sur chaque candidat : sur un
dossier dont les fichiers sont liés vers iCloud, cela traverse un lien
symbolique par fichier et peut déclencher la matérialisation d'un
fichier non téléchargé."
  (let* ((actif (expand-file-name metal-org-links-file))
         (dir (file-name-directory actif))
         (tous (when (file-directory-p dir)
                 (directory-files dir t "\\.org\\'" t)))
         (autres (sort (seq-remove (lambda (f) (string= f actif)) tous)
                       #'string<)))
    (if (file-exists-p actif)
        (cons actif autres)
      autres)))

;;;###autoload
(defun metal-org-ouvrir-signets ()
  "Ouvre le fichier de signets actif."
  (interactive)
  (metal-org-links-ensure-file)
  (find-file metal-org-links-file))

(defun metal-org-get-sections ()
  "Retourne la liste des sections niveau 1, avec cache par date de modification."
  (when (file-exists-p metal-org-links-file)
    (let ((modtime (file-attribute-modification-time
                    (file-attributes metal-org-links-file))))
      ;; Retourner le cache si le fichier n'a pas changé
      (if (and metal-org--sections-cache
               (equal modtime (car metal-org--sections-cache)))
          (cdr metal-org--sections-cache)
        ;; Sinon, relire (toujours en mode brut, jamais org-mode)
        (let (sections)
          (with-temp-buffer
            (insert-file-contents metal-org-links-file)
            (goto-char (point-min))
            (while (re-search-forward "^\\* \\(.+\\)$" nil t)
              (push (match-string 1) sections)))
          (setq sections (nreverse sections))
          (setq metal-org--sections-cache (cons modtime sections))
          sections)))))

(defun metal-org--inserer-sous-section (section ligne)
  "Insérer LIGNE à la fin de SECTION dans le tampon courant.
SECTION est créée à la fin du tampon si elle n'existe pas. LIGNE ne
comporte pas de saut de ligne final. Le titre de section est ancré en
fin de ligne : sans cela, « Cours » se serait inséré dans « Cours
avancés »."
  (goto-char (point-min))
  (if (re-search-forward
       (format "^\\* +%s[ \t]*$" (regexp-quote section)) nil t)
      (progn
        (forward-line 1)
        (if (re-search-forward "^\\* " nil t)
            (goto-char (match-beginning 0))
          (goto-char (point-max)))
        (skip-chars-backward " \t\n")
        (insert "\n" ligne))
    (goto-char (point-max))
    (skip-chars-backward " \t\n")
    (insert (format "\n\n* %s\n%s" section ligne)))
  (goto-char (point-max))
  (unless (bolp) (insert "\n")))

(defun metal-org--insert-link (section title url)
  "Insère le lien URL avec TITLE sous SECTION dans le fichier de signets.
Écriture directe en mode brut — ne charge jamais org-mode.

Le tampon éventuel est retrouvé par `find-buffer-visiting' et non par
`get-buffer' sur le nom de base : ce dernier manquait les tampons
renommés par uniquify (« Signets.org<2> ») et pouvait viser un tampon
homonyme visitant un tout autre fichier, laissant alors coexister une
écriture par `write-region' et un tampon périmé."
  (let ((ligne (format "- [[%s][%s]]" url title))
        (buf (find-buffer-visiting metal-org-links-file)))
    (metal-org--chrono "écriture"
      (if buf
          ;; Tampon déjà ouvert — modifier en place
          (with-current-buffer buf
            (let ((inhibit-read-only t))
              (save-excursion
                (metal-org--inserer-sous-section section ligne))
              (save-buffer)))
        ;; Tampon pas ouvert — écriture rapide
        (with-temp-buffer
          (insert-file-contents metal-org-links-file)
          (metal-org--inserer-sous-section section ligne)
          (write-region (point-min) (point-max)
                        metal-org-links-file nil 'silence))))
    ;; Invalider le cache
    (setq metal-org--sections-cache nil)
    (message "✓ Lien ajouté sous « %s » : %s" section title)))

(defvar metal-org--drop-en-attente nil
  "URL déposée, en attente de traitement par `metal-org--drop-traiter'.")

(defvar metal-org--drop-instant nil
  "Instant du dépôt, pour mesurer la latence jusqu'au premier menu.")

(defun metal-org--drop-traiter ()
  "Traiter le drop en attente, une fois la commande courante terminée.
Si une lecture au minibuffer est en cours au moment du dépôt, le
traitement est reporté à la commande suivante plutôt que d'ouvrir un
minibuffer récursif."
  (remove-hook 'post-command-hook #'metal-org--drop-traiter)
  (let ((url metal-org--drop-en-attente))
    (when url
      (if (minibufferp)
          (add-hook 'post-command-hook #'metal-org--drop-traiter)
        (setq metal-org--drop-en-attente nil)
        (metal-org--prompt-and-save url)))))

(defun metal-org-handle-url-drop (url _action)
  "Intercepte le drop d'une URL instantanément.
Le menu n'est pas affiché depuis le gestionnaire lui-même : rendre la
main tout de suite laisse la session de glisser se terminer côté
système. La suite est programmée sur `post-command-hook', c'est-à-dire
à la fin de la commande qui traite l'événement `drag-n-drop'.

Elle ne l'est plus sur `run-at-time' : le rappel d'un minuteur
s'exécute hors du contexte d'événement, et un menu natif posté depuis là
n'apparaît qu'au prochain événement reçu par l'application — d'où
l'impression que le dépôt ne répond pas tant qu'on ne bouge pas la
souris. Un minuteur de repos subsiste comme filet, au cas où le drop
serait traité hors de la boucle de commandes ; il ne fait rien si le
`post-command-hook' a déjà servi."
  (setq metal-org--drop-instant (current-time))
  (setq metal-org--drop-en-attente
        (string-trim (replace-regexp-in-string "[\n\r]" "" url)))
  (add-hook 'post-command-hook #'metal-org--drop-traiter)
  (run-with-idle-timer 0.3 nil #'metal-org--drop-traiter)
  ;; Retourner 'private pour signaler à Emacs que le drop est géré
  'private)

(defun metal-org--prompt-and-save (url)
  "Affiche les menus popup de classement du lien URL.
D'abord le fichier de signets — sauf si `metal-org-dnd-demander-fichier'
est nil, auquel cas le fichier actif est retenu sans rien demander —
puis la section. Le fichier actif (dernier utilisé) est proposé en
premier. Une option permet de créer un nouveau fichier de signets."
  (metal-org-links-ensure-file)
  (when (and metal-org-dnd-chrono metal-org--drop-instant)
    (message "⏱ dépôt → menu : %.3f s"
             (float-time (time-since metal-org--drop-instant))))
  ;; --- Étape 1 : choisir le fichier de signets ---------------------------
  ;; Sautée si `metal-org-dnd-demander-fichier' est nil : le lien va alors
  ;; dans le fichier actif et le dépôt n'affiche qu'un seul menu.
  (let* ((fichiers (when metal-org-dnd-demander-fichier
                     (metal-org--chrono "liste des fichiers"
                       (metal-org--signets-fichiers))))
         (fichier-items (append
                         (mapcar (lambda (f)
                                   (cons (file-name-nondirectory f) f))
                                 fichiers)
                         '(("---")  ;; séparateur
                           ("✚ Nouveau fichier de signets..." . __new-file__))))
         (choix-fichier (if metal-org-dnd-demander-fichier
                            (x-popup-menu
                             (list '(300 300) (selected-frame))
                             (list "🔖 Classer dans quel fichier ?"
                                   (cons "" fichier-items)))
                          (expand-file-name metal-org-links-file))))
    (when choix-fichier
      (let ((fichier
             (if (eq choix-fichier '__new-file__)
                 (let* ((dir (file-name-directory
                              (expand-file-name metal-org-links-file)))
                        (nom (read-string "Nom du nouveau fichier de signets : "))
                        (nom-ext (if (string-suffix-p ".org" nom)
                                     nom
                                   (concat nom ".org"))))
                   (when (string-empty-p nom)
                     (user-error "Nom de fichier vide"))
                   (expand-file-name nom-ext dir))
               choix-fichier)))
        ;; Activer le fichier choisi (crée le fichier au besoin)
        (metal-org-selectionner-signets fichier)
        (metal-org-links-ensure-file)
        ;; --- Étape 2 : choisir la section -------------------------------
        (let* ((sections (metal-org--chrono "lecture des sections"
                           (metal-org-get-sections)))
               (menu-items (append
                            (mapcar (lambda (s) (cons s s)) sections)
                            '(("---")  ;; séparateur
                              ("✚ Nouvelle section..." . __new__))))
               (choix (x-popup-menu
                       (list '(300 300) (selected-frame))
                       (list (format "📎 Section dans %s"
                                     (file-name-nondirectory fichier))
                             (cons "" menu-items)))))
          (when choix
            (let* ((section (if (eq choix '__new__)
                                (read-string "Nom de la nouvelle section : ")
                              choix))
                   (title (read-string "Titre du lien : "
                                       (metal-org--extract-domain url)
                                       nil url)))
              (when (and section (not (string-empty-p section)))
                (metal-org--insert-link section title url)))))))))

(defun metal-org--extract-domain (url)
  "Extrait le nom de domaine d'une URL pour suggestion de titre."
  (if (string-match "https?://\\(?:www\\.\\)?\\([^/]+\\)" url)
      (match-string 1 url)
    url))

;; Enregistrer le handler en TÊTE — court-circuite tout handler par défaut
(setq dnd-protocol-alist
      (cons '("^https?://" . metal-org-handle-url-drop)
            (cons '("^www\\." . metal-org-handle-url-drop)
                  (seq-remove (lambda (e)
                                (and (stringp (car e))
                                     (string-match-p "^\\^https\\|^\\^www" (car e))))
                              dnd-protocol-alist))))

;; ============================================================
;;  10. SYNCHRONISATION iCloud Drive (dossier MetalEmacs)
;; ============================================================
;;
;; Principe :
;;   1. Le fichier .org est DÉPLACÉ vers un dossier iCloud choisi par
;;      l'utilisateur : iCloud Drive, ou le dossier iCloud d'une application
;;      (ex. beorg, qui exige que ses fichiers soient dans son propre dossier)
;;   2. Un lien symbolique est créé à l'emplacement original
;;   3. Emacs suit le symlink → édition transparente
;;   4. iCloud synchronise le vrai fichier → accessible sur iOS
;;
;; Choix du dossier (au minibuffer) :
;;   a. Emplacement : « iCloud Drive » ou une application (beorg, …)
;;   b. Dossier dans cet emplacement ; un nom inexistant est créé
;;
;; Usage :
;;   - Dans Treemacs : C-c b sur un fichier .org → lier vers iCloud
;;   - Depuis un buffer org : C-c b s
;;   - Délier : C-c b u ou M-x metal-icloud-delier-fichier
;;   - État   : C-c b i ou M-x metal-icloud-afficher-etat

(require 'treemacs nil t)

(defgroup metal-icloud nil
  "Synchronisation bidirectionnelle de fichiers org via iCloud Drive."
  :group 'metal
  :prefix "metal-icloud-")

(defcustom metal-icloud-path
  (expand-file-name
   "~/Library/Mobile Documents/com~apple~CloudDocs/MetalEmacs")
  "Chemin du dossier MetalEmacs dans iCloud Drive.
Créé automatiquement au chargement du module s'il n'existe pas."
  :type 'directory
  :group 'metal-icloud)

(defcustom metal-icloud-sous-dossier nil
  "Sous-dossier optionnel où stocker les fichiers org.
Mettre nil ou \"\" pour utiliser la racine du dossier MetalEmacs."
  :type '(choice (const :tag "Racine (pas de sous-dossier)" nil)
                 string)
  :group 'metal-icloud)

(defcustom metal-icloud-racine
  (expand-file-name "~/Library/Mobile Documents")
  "Racine de tous les conteneurs iCloud (iCloud Drive et applications).
iCloud Drive est le sous-dossier com~apple~CloudDocs ; chaque application
synchronisée (ex. iCloud~com~appsonthemove~beorg) y a son conteneur, dont
le sous-dossier Documents est visible sur iOS."
  :type 'directory
  :group 'metal-icloud)

(defvar metal-icloud--dernier-dossier nil
  "Dernier dossier iCloud choisi pour une liaison (proposé par défaut).")

(defcustom metal-icloud-confirm t
  "Si non-nil, demander confirmation avant chaque opération."
  :type 'boolean
  :group 'metal-icloud)

(defun metal-icloud--dossier-destination ()
  "Retourne le chemin complet de destination (avec sous-dossier si configuré)."
  (if (and metal-icloud-sous-dossier
           (not (string-empty-p metal-icloud-sous-dossier)))
      (expand-file-name metal-icloud-sous-dossier metal-icloud-path)
    metal-icloud-path))

(defun metal-icloud--assurer-dossier ()
  "Crée le dossier de destination iCloud s'il n'existe pas.
Retourne le chemin du dossier de destination."
  (let ((dest (metal-icloud--dossier-destination)))
    (unless (file-directory-p dest)
      (make-directory dest t))
    dest))

(defun metal-icloud--disponible-p ()
  "Vérifie si le dossier iCloud Drive existe (le crée au besoin)."
  (condition-case nil
      (file-directory-p (metal-icloud--assurer-dossier))
    (error nil)))

(defun metal-icloud--deja-lie-p (file)
  "Vérifie si FILE est déjà un symlink vers un dossier iCloud quelconque."
  (and (file-symlink-p file)
       (string-prefix-p (file-name-as-directory
                         (file-truename metal-icloud-racine))
                        (file-truename file))))

(defun metal-icloud--emplacements ()
  "Alist (ÉTIQUETTE . DOSSIER) des emplacements iCloud disponibles.
En tête « iCloud Drive », puis chaque application dont le conteneur a un
sous-dossier Documents (étiquette = dernier segment du nom, ex. beorg)."
  (let ((drive (expand-file-name "com~apple~CloudDocs" metal-icloud-racine))
        (apps nil))
    (when (file-directory-p metal-icloud-racine)
      (dolist (c (directory-files metal-icloud-racine t "\\`[^.]"))
        (let ((docs (expand-file-name "Documents" c))
              (nom  (file-name-nondirectory c)))
          (when (and (not (string= nom "com~apple~CloudDocs"))
                     (file-directory-p docs))
            (push (cons (car (last (split-string nom "~"))) docs) apps)))))
    (append (and (file-directory-p drive) (list (cons "iCloud Drive" drive)))
            (sort apps (lambda (a b) (string< (downcase (car a))
                                              (downcase (car b))))))))

(defun metal-icloud--choisir-dossier ()
  "Demander au minibuffer le dossier iCloud de destination.
1. l'emplacement (iCloud Drive ou une application, ex. beorg) ;
2. le dossier dans cet emplacement — un nom inexistant est créé après
   confirmation.  Retourne le chemin absolu du dossier."
  (let* ((emplacements (or (metal-icloud--emplacements)
                           (user-error "Aucun dossier iCloud trouvé sous %s"
                                       metal-icloud-racine)))
         (defaut-etiq
          (or (and metal-icloud--dernier-dossier
                   (car (seq-find (lambda (e)
                                    (string-prefix-p
                                     (file-name-as-directory (cdr e))
                                     (file-name-as-directory
                                      metal-icloud--dernier-dossier)))
                                  emplacements)))
              (caar emplacements)))
         (etiq (completing-read
                (format-prompt "Emplacement iCloud" defaut-etiq)
                emplacements nil t nil nil defaut-etiq))
         (racine (file-name-as-directory (cdr (assoc etiq emplacements))))
         ;; Point de départ : dernier dossier s'il est dans cet emplacement,
         ;; sinon le dossier MetalEmacs pour iCloud Drive, sinon la racine.
         (depart (cond
                  ((and metal-icloud--dernier-dossier
                        (string-prefix-p racine (file-name-as-directory
                                                 metal-icloud--dernier-dossier)))
                   metal-icloud--dernier-dossier)
                  ((and (string= etiq "iCloud Drive")
                        (string-prefix-p racine (file-name-as-directory
                                                 (metal-icloud--dossier-destination))))
                   (metal-icloud--dossier-destination))
                  (t racine)))
         (dossier (directory-file-name
                   (expand-file-name
                    (read-directory-name "Dossier : "
                                         (file-name-as-directory depart)
                                         nil nil)))))
    (unless (string-prefix-p racine (file-name-as-directory dossier))
      (user-error "Le dossier doit se trouver dans %s"
                  (abbreviate-file-name racine)))
    (unless (file-directory-p dossier)
      (if (y-or-n-p (format "Créer le dossier %s ? "
                            (abbreviate-file-name dossier)))
          (make-directory dossier t)
        (user-error "Opération annulée")))
    (setq metal-icloud--dernier-dossier dossier)))

(defun metal-icloud--lier-fichier (src-file)
  "Déplace SRC-FILE vers iCloud Drive et crée un symlink à sa place.

Opération :
  1. src-file → déplacé vers le dossier iCloud choisi au minibuffer
  2. symlink créé : src-file → fichier dans iCloud
  3. Recharge le buffer si le fichier était ouvert"
  (unless (and src-file (file-exists-p src-file))
    (user-error "Fichier introuvable : %s" src-file))
  (unless (string-suffix-p ".org" src-file t)
    (user-error "Seuls les fichiers .org peuvent être liés à iCloud"))
  (unless (file-directory-p metal-icloud-racine)
    (user-error "iCloud introuvable : %s" metal-icloud-racine))

  (let ((real-src (file-truename src-file)))

    (when (metal-icloud--deja-lie-p src-file)
      (user-error "Déjà lié à iCloud : %s → %s"
                  (abbreviate-file-name src-file)
                  (abbreviate-file-name real-src)))

    (let* ((dest-root (metal-icloud--choisir-dossier))
           (src-name  (file-name-nondirectory src-file))
           (dest-file (expand-file-name src-name dest-root))
           (buf       (find-buffer-visiting src-file)))

      ;; Collision dans le dossier iCloud
      (when (file-exists-p dest-file)
        (unless (y-or-n-p
                 (format "⚠ %s existe déjà dans iCloud. Remplacer ?" src-name))
          (user-error "Opération annulée"))
        (delete-file dest-file))

      ;; Confirmation
      (when metal-icloud-confirm
        (unless (y-or-n-p
                 (format "Lier %s vers %s ?" src-name
                         (abbreviate-file-name dest-root)))
          (user-error "Opération annulée")))

      ;; 1. Copier le fichier vers iCloud
      (copy-file real-src dest-file t)

      ;; 2. Supprimer l'original
      (sleep-for 0.5)
      (delete-file real-src)

      ;; 3. Créer le symlink à l'emplacement original
      (sleep-for 0.5)
      (make-symbolic-link dest-file src-file)

      ;; 4. Recharger le buffer si ouvert
      (when buf
        (with-current-buffer buf
          (revert-buffer t t t)))

      (message "✓ %s lié à iCloud : %s" src-name
               (abbreviate-file-name dest-root)))))

(defun metal-icloud--delier-fichier (src-file)
  "Rapatrie le fichier depuis iCloud et supprime le symlink."
  (unless (file-symlink-p src-file)
    (user-error "Ce fichier n'est pas un lien symbolique : %s" src-file))

  (let* ((target   (file-truename src-file))
         (src-name (file-name-nondirectory src-file))
         (buf      (find-buffer-visiting src-file)))

    (unless (file-exists-p target)
      (user-error "Le fichier cible n'existe plus : %s" target))

    (when metal-icloud-confirm
      (unless (y-or-n-p
               (format "Délier %s d'iCloud ? (rapatrier le fichier)" src-name))
        (user-error "Opération annulée")))

    ;; 1. Supprimer le symlink
    (delete-file src-file)

    ;; 2. Ramener le vrai fichier
    (rename-file target src-file)

    ;; 3. Recharger le buffer si ouvert
    (when buf
      (with-current-buffer buf
        (revert-buffer t t t)))

    (message "✓ %s délié d'iCloud — fichier rapatrié" src-name)))

;; Commandes interactives

(defun metal-icloud--fichier-sous-curseur ()
  "Retourne le fichier sous le curseur (Treemacs ou buffer courant)."
  (or (when (eq major-mode 'treemacs-mode)
        (treemacs--prop-at-point :path))
      (buffer-file-name)
      (read-file-name "Fichier .org : " nil nil t nil
                      (lambda (f) (string-suffix-p ".org" f t)))))

;;;###autoload
(defun metal-icloud-lier-fichier (&optional file)
  "Lie FILE à iCloud Drive (symlink bidirectionnel)."
  (interactive)
  (metal-icloud--lier-fichier (or file (metal-icloud--fichier-sous-curseur))))

;;;###autoload
(defun metal-icloud-delier-fichier (&optional file)
  "Délie FILE d'iCloud : rapatrie le fichier, supprime le symlink."
  (interactive)
  (metal-icloud--delier-fichier (or file (metal-icloud--fichier-sous-curseur))))

;;;###autoload
(defun metal-icloud-afficher-etat ()
  "Affiche l'état de la synchronisation iCloud."
  (interactive)
  (let ((available (metal-icloud--disponible-p)))
    (with-help-window "*iCloud Status*"
      (with-current-buffer "*iCloud Status*"
        (insert "MetalEmacs ↔ iCloud Drive\n")
        (insert (make-string 30 ?─) "\n\n")
        (insert (format "%s iCloud Drive : %s\n"
                        (if available "✓" "✗")
                        (abbreviate-file-name metal-icloud-path)))
        (insert (format "  Sous-dossier  : %s\n\n"
                        (or metal-icloud-sous-dossier "(racine)")))
        (if (not available)
            (insert "⚠ Dossier iCloud introuvable ou non créable.\n")
          (let* ((dest (metal-icloud--dossier-destination))
                 (org-files (and (file-directory-p dest)
                                 (directory-files dest nil "\\.org$"))))
            (if org-files
                (progn
                  (insert (format "Fichiers dans iCloud (%d) :\n" (length org-files)))
                  (dolist (f org-files)
                    (insert (format "  📄 %s\n" f))))
              (insert "Aucun fichier .org dans iCloud.\n"))))))))

;; Création automatique du dossier au chargement du module
(ignore-errors (metal-icloud--assurer-dossier))

;; Intégration Treemacs
(with-eval-after-load 'treemacs
  (define-key treemacs-mode-map (kbd "C-c b") #'metal-icloud-lier-fichier)

  (easy-menu-define metal-icloud-treemacs-menu treemacs-mode-map
    "Menu iCloud dans Treemacs."
    '("iCloud"
      ["Lier à iCloud…" metal-icloud-lier-fichier
       :help "Déplace le fichier .org vers un dossier iCloud à choisir"]
      ["Délier d'iCloud" metal-icloud-delier-fichier
       :help "Rapatrie le fichier et supprime le lien symbolique"]
      ["État iCloud" metal-icloud-afficher-etat
       :help "Affiche les fichiers synchronisés avec iCloud"])))

(defun my/org-hide-header ()
  "Cache les lignes #+KEYWORD en début de fichier org."
  (save-excursion
    (goto-char (point-min))
    ;; Sauter les lignes vides éventuelles
    (while (and (not (eobp)) (looking-at "^$"))
      (forward-line 1))
    (let ((start (point))
          (end (point)))
      (while (and (not (eobp)) (looking-at "^#\\+"))
        (forward-line 1)
        (setq end (point)))
      (when (> end start)
        ;; Supprimer un ancien overlay s'il existe
        (dolist (ov (overlays-in (point-min) (point-max)))
          (when (overlay-get ov 'my/org-header)
            (delete-overlay ov)))
        (let ((ov (make-overlay start end)))
          (overlay-put ov 'invisible t)
          (overlay-put ov 'my/org-header t)
          (overlay-put ov 'before-string
                       (propertize "▶ En-tête\n"
                                   'face '(:foreground "#999999" :slant italic)
                                   'mouse-face 'highlight
                                   'pointer 'hand
                                   'keymap (let ((map (make-sparse-keymap)))
                                             (define-key map [mouse-1] #'my/org-toggle-header)
                                             (define-key map (kbd "RET") #'my/org-toggle-header)
                                             map))))))))

(defun my/org-toggle-header ()
  "Affiche/cache l'en-tête org."
  (interactive)
  (dolist (ov (overlays-in (point-min) (point-max)))
    (when (overlay-get ov 'my/org-header)
      (if (overlay-get ov 'invisible)
          (progn
            (overlay-put ov 'invisible nil)
            (overlay-put ov 'before-string
                         (propertize "▼ En-tête\n"
                                     'face '(:foreground "#999999" :slant italic)
                                     'mouse-face 'highlight
                                     'pointer 'hand
                                     'keymap (let ((map (make-sparse-keymap)))
                                               (define-key map [mouse-1] #'my/org-toggle-header)
                                               (define-key map (kbd "RET") #'my/org-toggle-header)
                                               map))))
        (overlay-put ov 'invisible t)
        (overlay-put ov 'before-string
                     (propertize "▶ En-tête\n"
                                 'face '(:foreground "#999999" :slant italic)
                                 'mouse-face 'highlight
                                 'pointer 'hand
                                 'keymap (let ((map (make-sparse-keymap)))
                                           (define-key map [mouse-1] #'my/org-toggle-header)
                                           (define-key map (kbd "RET") #'my/org-toggle-header)
                                           map)))))))

(add-hook 'find-file-hook
          (lambda ()
            (when (derived-mode-p 'org-mode)
              (run-with-idle-timer 0.1 nil
                (lambda (buf)
                  (when (buffer-live-p buf)
                    (with-current-buffer buf
                      ;; L'aide-mémoire a déjà son propre en-tête
                      (unless (bound-and-true-p metal-aide-memoire-mode)
                        (my/org-hide-header)))))
                (current-buffer)))))

;; Raccourcis iCloud
(global-set-key (kbd "C-c b s") #'metal-icloud-lier-fichier)
(global-set-key (kbd "C-c b u") #'metal-icloud-delier-fichier)
(global-set-key (kbd "C-c b i") #'metal-icloud-afficher-etat)


(use-package org-table-wrap-functions
  :straight (:host github :repo "analyticd/org-table-wrap-functions")
  :bind (:map org-mode-map
              ("C-|" . org-table-column-wrap-to-point)))

;; ============================================================
;;  FIN METAL-ORG
;; ============================================================

(provide 'metal-org)
