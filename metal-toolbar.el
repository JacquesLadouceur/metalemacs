;;; metal-toolbar.el --- Primitives pour barres d'outils header-line -*- coding: utf-8; lexical-binding: t; -*-

;; Author: Jacques Ladouceur
;; Keywords: tools, header-line, gui

;;; Commentary:
;;
;; Primitives réutilisables pour construire des barres d'outils en
;; header-line dans MetalEmacs.  Les modules `metal-pdf', `metal-python',
;; etc. composent ces primitives avec leurs boutons spécifiques.
;;
;; API publique :
;;
;;   (metal-toolbar-vpadding)
;;       Caractère invisible créant le padding vertical de la barre.
;;       À placer au début ET à la fin de la chaîne header-line.
;;
;;   (metal-toolbar-separator [CHAR])
;;       Séparateur visuel entre groupes de boutons (défaut "|").
;;
;;   (metal-toolbar-emoji EMOJI &key HEIGHT COLOR RAISE)
;;       Emoji Unicode dimensionné et aligné pour la barre.
;;
;;   (metal-toolbar-char TEXTE &key STYLE COLOR HEIGHT RAISE)
;;       Lettre portant son style (G gras, I italique, S souligné, B barré),
;;       quand aucun emoji ne convient (formatage typographique).
;;
;;   (metal-toolbar-button ICON TOOLTIP COMMAND)
;;       Bouton cliquable, infobulle au survol, action au clic-gauche.
;;
;;   (metal-toolbar-snippets-button [CONTEXT])
;;       Bouton « modèles » (🧩).  Greffé automatiquement par
;;       `metal-toolbar-build' dans les modes qui ont des modèles YASnippet.
;;
;; Exemple :
;;
;;   (defun ma-barre ()
;;     (concat
;;      (metal-toolbar-vpadding) " "
;;      (metal-toolbar-button
;;       (metal-toolbar-emoji "▶️")
;;       "Démarrer" #'demarrer)
;;      (metal-toolbar-separator)
;;      (metal-toolbar-button
;;       (metal-toolbar-emoji "⏹️")
;;       "Arrêter" #'arreter)
;;      " " (metal-toolbar-vpadding)))

;;; Code:

(require 'cl-lib)
(require 'metal-icones nil t)

(defgroup metal-toolbar nil
  "Primitives partagées pour barres d'outils header-line."
  :group 'convenience
  :prefix "metal-toolbar-")

;;; --- Variables de configuration ------------------------------------------

;;; --- Emojis Unicode (parallèle au pattern metal-font) ---

(defconst metal-toolbar-emoji-base 160
  "Hauteur de base des emojis (× 100).  160 = multiplicateur 1.60.
Cohérent avec `metal-font-base' : on travaille en entiers, et la fonction
`metal-toolbar-emoji-size' divise par 100 pour produire le multiplicateur
`:height' attendu par Emacs.")

(defcustom metal-toolbar-emoji-size-offset 0
  "Correction utilisateur ajoutée à `metal-toolbar-emoji-base'.
Incréments de 10, parallèle à `metal-font-size-offset'.  La valeur est
persistée dans `metal-prefs.el' via `metal-prefs-save'."
  :type 'integer
  :group 'metal-toolbar)

(defun metal-toolbar-emoji-size ()
  "Retourne la taille effective des emojis : base + offset (entier × 100).
160 par défaut ; modifiable via `metal-toolbar-emoji-increase' et amis."
  (+ metal-toolbar-emoji-base metal-toolbar-emoji-size-offset))

(defcustom metal-toolbar-emoji-px-ratio 0.70
  "Part de la hauteur de glyphe occupée par une icône SVG.

Une lettre rendue à `:height' H occupe H × `frame-char-height' pixels de
corps, mais son dessin — capitale sans jambage — n'en remplit qu'environ
70 %.  Une image de même hauteur que le corps paraîtrait donc nettement
plus grosse que la lettre voisine.  Ce ratio les accorde optiquement.

Valeur choisie pour la continuité : avec une hauteur de caractère de 18
pixels (12 points, cas courant) et le multiplicateur 1.60 par défaut, on
retrouve les ~20 pixels de l'ancienne conversion à constante fixe."
  :type 'number
  :group 'metal-toolbar)

(defun metal-toolbar-emoji-px (&optional multiplicateur)
  "Taille en pixels d'une icône SVG pour un MULTIPLICATEUR de hauteur.

Dérivée de `frame-char-height', afin que les icônes-images et les
boutons-lettres de la barre restent de même grandeur à toute taille de
police.  Bornée : `frame-char-height' peut renvoyer une valeur aberrante
sur un cadre non graphique ou pendant l'initialisation."
  (let* ((h (or multiplicateur (/ (metal-toolbar-emoji-size) 100.0)))
         (ch (ignore-errors (frame-char-height)))
         (ch (if (and (integerp ch) (> ch 0)) ch 18)))
    (max 12 (min 96 (round (* h ch metal-toolbar-emoji-px-ratio))))))

(defcustom metal-toolbar-emoji-raise 0.25
  "Décalage vertical par défaut des emojis dans les header-lines.
Les emojis (Apple Color Emoji, Noto, ...) n'ont pas la même ligne de
base que les lettres (police texte) : à `:height' égal,
ils « flottent » par rapport aux autres boutons.  Ce décalage les recale.
Négatif = vers le bas.  Appliqué automatiquement par `metal-toolbar-emoji'
sauf si un :raise explicite est fourni à l'appel.  Ajustez si le rendu
diffère sur votre système (macOS, Linux, ...)."
  :type 'number
  :group 'metal-toolbar)

(defcustom metal-toolbar-char-raise 0.25
  "Décalage vertical par défaut des lettres stylées (`metal-toolbar-char').
Les lettres (police texte) et les emoji (police emoji) n'ont pas la même
ligne de base ; sans ajustement, les boutons-lettres (G, I, S, B, </>)
« flottent » par rapport aux boutons-emoji voisins.  Ce décalage les
recale sur la même ligne.  Par défaut identique à `metal-toolbar-emoji-raise'
pour que lettres et emoji s'alignent.  Négatif = vers le bas.  Ajustez
finement si le rendu diffère sur votre système.

Utilisé UNIQUEMENT en mode texte (quand les icônes ne sont pas rendues
comme images).  En mode image, voir `metal-toolbar-char-raise-image'."
  :type 'number
  :group 'metal-toolbar)

(defcustom metal-toolbar-char-raise-image 0.0
  "Décalage vertical des lettres stylées quand les icônes sont des IMAGES.
Lorsque les emoji sont rendus comme images SVG couleur (via
`metal-icones'), elles sont centrées verticalement sur la ligne
(`:ascent center') et ne « flottent » plus.  Les lettres n'ont donc plus
besoin du décalage prévu pour le mode texte : ce réglage (0 par défaut)
les laisse sur la ligne de base naturelle, alignée sur le centre des
images.  Ajustez de quelques centièmes (positif = vers le haut, négatif =
vers le bas) si vos lettres restent légèrement décalées."
  :type 'number
  :group 'metal-toolbar)

(defun metal-toolbar-emoji-increase ()
  "Augmente la taille des emojis de 10 (= +0.1 du multiplicateur).
Le changement prend effet immédiatement dans toutes les header-lines
qui utilisent `metal-toolbar-emoji' (Python, Prolog, Agent/Codex, ...)
et est persisté via `metal-prefs-save-all'."
  (interactive)
  (setq metal-toolbar-emoji-size-offset (+ metal-toolbar-emoji-size-offset 10))
  (metal-toolbar-rafraichir)
  (when (fboundp 'metal-prefs-save-all)
    (metal-prefs-save-all))
  (message "Taille icônes : %d" (metal-toolbar-emoji-size)))

(defun metal-toolbar-emoji-decrease ()
  "Diminue la taille des emojis de 10 (= -0.1 du multiplicateur)."
  (interactive)
  (setq metal-toolbar-emoji-size-offset (- metal-toolbar-emoji-size-offset 10))
  (metal-toolbar-rafraichir)
  (when (fboundp 'metal-prefs-save-all)
    (metal-prefs-save-all))
  (message "Taille icônes : %d" (metal-toolbar-emoji-size)))

(defun metal-toolbar-emoji-reset ()
  "Réinitialise la taille des emojis à la base (`metal-toolbar-emoji-base')."
  (interactive)
  (setq metal-toolbar-emoji-size-offset 0)
  (metal-toolbar-rafraichir)
  (when (fboundp 'metal-prefs-save-all)
    (metal-prefs-save-all))
  (message "Taille icônes réinitialisée : %d" (metal-toolbar-emoji-size)))

(defun metal-toolbar-rafraichir ()
  "Forcer le redessin des barres dans tous les buffers concernés.
Les header-lines ne se rafraîchissent pas toujours sur un simple
`force-mode-line-update'.  On parcourt les buffers et on retouche leur
état d'affichage pour déclencher la réévaluation des `:eval' de barre."
  ;; Mettre à jour mode-lines et header-lines de toutes les fenêtres.
  (force-mode-line-update t)
  ;; Pour chaque buffer affichant une barre, forcer une réévaluation.
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and header-line-format
                 (derived-mode-p 'python-mode 'python-ts-mode
                                 'prolog-mode 'emacs-lisp-mode 'fundamental-mode))
        ;; Toucher header-line-format (le re-set force le redessin).
        (setq header-line-format header-line-format))))
  (redraw-display))

(defcustom metal-toolbar-vpadding-height 1.7
  "Hauteur du caractère de padding vertical (multiplicateur)."
  :type 'number
  :group 'metal-toolbar)

(defcustom metal-toolbar-vpadding-raise -0.2
  "Décalage vertical du padding (négatif = vers le bas).
Permet de répartir l'espacement de manière symétrique haut/bas."
  :type 'number
  :group 'metal-toolbar)

(defcustom metal-toolbar-hover-background "#e0e0e0"
  "Couleur de fond appliquée aux boutons au survol de la souris."
  :type 'color
  :group 'metal-toolbar)

(defcustom metal-toolbar-button-padding 1
  "Nombre d'espaces ajoutés de chaque côté de l'icône dans un bouton.
Augmenter pour aérer la barre d'outils horizontalement."
  :type 'integer
  :group 'metal-toolbar)

(defcustom metal-toolbar-left-margin 0
  "Retrait horizontal ajouté APRÈS l'alignement sur la colonne du texte.
La barre commence par défaut à l'aplomb du code (juste après la gouttière
des numéros de ligne), grâce à un espace `:align-to'.  Ce réglage ajoute,
le cas échéant, quelques espaces supplémentaires au-delà de cet alignement.
0 = la première icône démarre exactement où commence le texte."
  :type 'integer
  :group 'metal-toolbar)

(defcustom metal-toolbar-separateurs-visibles nil
  "Si non nil, les groupes de boutons sont séparés par un trait vertical.
Si nil (défaut), le séparateur devient un simple espace élargi
\(`metal-toolbar-separateur-espace' unités) : les groupes restent
distincts sans trait."
  :type 'boolean
  :group 'metal-toolbar)

(defcustom metal-toolbar-separateur-espace 2
  "Largeur, en unités d'espace, d'un séparateur sans trait.
S'ajoute à l'espace ordinaire entre deux boutons."
  :type 'integer
  :group 'metal-toolbar)

(defface metal-toolbar-separator-face
  '((t :weight bold :foreground "gray"))
  "Visage du séparateur entre groupes de boutons."
  :group 'metal-toolbar)

;;; --- Helpers internes -----------------------------------------------------

;;; --- API publique ---------------------------------------------------------

(defun metal-toolbar-vpadding ()
  "Caractère invisible de padding vertical pour la header-line.
Reproduit le mécanisme du toolbar Python : un espace doté d'une `:height'
supérieure et décalé via `display' pour donner de la hauteur à la ligne
sans étirer les glyphes des icônes.  À placer au début ET à la fin de la
chaîne `header-line-format'."
  (propertize " "
              'face `(:height ,metal-toolbar-vpadding-height)
              'display `((raise ,metal-toolbar-vpadding-raise))))

(defun metal-toolbar-left-align ()
  "Espace invisible calant la suite à l'aplomb du TEXTE du tampon.
Mesure la largeur totale de la gouttière des numéros de ligne — marges
comprises — via `(line-number-display-width 'columns)', et étend l'espace
jusque-là.  Si les numéros sont éteints, retombe sur la colonne 0.
`metal-toolbar-left-margin' ajoute, au besoin, un retrait supplémentaire."
  (let* ((gouttiere (if (bound-and-true-p display-line-numbers)
                        (line-number-display-width 'columns)
                      0))
         (cible (+ gouttiere metal-toolbar-left-margin)))
    (propertize " " 'display `(space :align-to ,cible))))

;;; --- Espaces de largeur fixe ----------------------------------------------

(defvar metal-toolbar--char-cache (make-hash-table :test 'equal)
  "Cache des images SVG des boutons-lettres des chevrons et des séparateurs.")


(defun metal-toolbar--mode-image-p ()
  "Non nil si les icônes de la barre sont rendues en images SVG."
  (and (fboundp 'metal-icones-disponible-p) (metal-icones-disponible-p)))

(defcustom metal-toolbar-espace-ratio 0.25
  "Largeur d'une unité d'espace de la barre, en fraction de la taille d'icône.
Avec des icônes de 20 pixels, une unité vaut 5 pixels ; un bouton est
entouré de `metal-toolbar-button-padding' unités, plus une entre boutons."
  :type 'number
  :group 'metal-toolbar)

(defun metal-toolbar--blanc (&optional n)
  "Espace horizontal de N unités (défaut 1) pour la barre.
En mode image, sa largeur est fixée en PIXELS d'après la taille des
icônes (`metal-toolbar-emoji-px') : un espace ordinaire suit la police du
tampon et s'élargit dès qu'un agrandissement de texte local
\(`text-scale-adjust', remappage de face) y est actif, alors que les
icônes-images gardent leur taille — la barre s'étirait.  Proportionné aux
icônes, l'espacement suit aussi `metal-toolbar-emoji-increase'.  En mode
texte, des espaces ordinaires."
  (let ((n (or n 1)))
    (if (metal-toolbar--mode-image-p)
        (propertize (make-string n ?\s)
                    'display `(space :width
                                     (,(max 1 (round (* n metal-toolbar-espace-ratio
                                                        (metal-toolbar-emoji-px)))))))
      (make-string n ?\s))))

(defun metal-toolbar--separateur-image (px)
  "Image SVG d'un séparateur vertical pour des icônes de PX pixels."
  (let* ((cle (list 'separateur px))
         (cache (gethash cle metal-toolbar--char-cache 'absent)))
    (if (not (eq cache 'absent))
        cache
      (let* ((larg (max 8 (round (* 0.7 px))))
             (haut (* 0.8 px))
             (y0 (/ (- px haut) 2.0))
             (svg (format "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><rect x='%.1f' y='%.1f' width='%.1f' height='%.1f' rx='1' fill='#a8a8a8'/></svg>"
                          larg px larg px
                          (- (/ larg 2.0) (max 1.0 (* 0.06 px))) y0
                          (max 2.0 (* 0.12 px)) haut))
             (image (ignore-errors (create-image svg 'svg t :ascent 'center))))
        (puthash cle image metal-toolbar--char-cache)
        image))))

(defun metal-toolbar-separator (&optional char)
  "Séparateur vertical entre groupes de boutons.
CHAR peut surcharger le caractère utilisé (défaut : \"|\").
Si `metal-toolbar-separateurs-visibles' est nil (défaut), le séparateur
n'est qu'un espace élargi, sans trait.
Le séparateur reçoit la même hauteur (taille des icônes) et un décalage
vertical cohérent avec les autres boutons : `metal-toolbar-char-raise-image'
quand les icônes sont des images (elles ne flottent pas), sinon
`metal-toolbar-char-raise' (mode texte)."
  (if (not metal-toolbar-separateurs-visibles)
      (metal-toolbar--blanc metal-toolbar-separateur-espace)
  (let* ((h (/ (metal-toolbar-emoji-size) 100.0))
         (mode-image (and (fboundp 'metal-icones-disponible-p)
                          (metal-icones-disponible-p)))
         (image (and mode-image (null char)
                     (metal-toolbar--separateur-image (metal-toolbar-emoji-px h))))
         (r (if mode-image
                metal-toolbar-char-raise-image
              metal-toolbar-char-raise))
         (s (propertize (format " %s " (or char "|"))
                        'face `(:weight bold :foreground "gray" :height ,h))))
    (cond
     (image (concat (metal-toolbar--blanc 1)
                    (propertize "|" 'display image)
                    (metal-toolbar--blanc 1)))
     ((and r (not (zerop r)))
      (propertize s 'display `((raise ,r))))
     (t s)))))

(cl-defun metal-toolbar-emoji (emoji &key height color raise)
  "Retourne un EMOJI Unicode propertize pour la header-line.
Convient aux emojis colorés natifs (▶️ 🐛 🔄 📋 💬 🪄 ✅ ❌ etc.).

Utilise le mécanisme `:height' standard d'Emacs.  Toutes les toolbars qui
l'utilisent (Python, Prolog, Agent/Codex, ...) partagent donc la même
taille, modifiable par l'utilisateur via `metal-toolbar-emoji-increase'
et amis.

Mots-clés :
  :height   multiplicateur de taille (float).  Si nil (défaut), calculé
            depuis `(metal-toolbar-emoji-size)' divisé par 100.
  :color    couleur :foreground (souvent ignorée par les emojis colorés).
  :raise    décalage vertical (négatif = vers le bas).  Si nil (défaut),
            utilise `metal-toolbar-emoji-raise' pour aligner l'emoji sur
            les autres boutons voisins."
  (let* ((h (or height (/ (metal-toolbar-emoji-size) 100.0)))
         (r (or raise metal-toolbar-emoji-raise))
         ;; Taille cible en pixels pour le rendu SVG.
         ;;
         ;; Elle DOIT dériver de la hauteur de caractère du cadre.  Les
         ;; boutons-lettres (`metal-toolbar-char') reçoivent `:height h',
         ;; donc une hauteur de h × `frame-char-height' ; une conversion
         ;; par constante fixe donnait aux images une taille indépendante
         ;; de la police, et les deux familles divergeaient dès que la
         ;; taille de police s'écartait de sa valeur habituelle (icônes
         ;; minuscules à côté de lettres géantes).
         (px (metal-toolbar-emoji-px h))
         (image (and (fboundp 'metal-icones-image)
                     (metal-icones-image emoji px))))
    (if image
        ;; Rendu SVG couleur (identique Windows / macOS).  L'option
        ;; `:ascent center' de l'image gère déjà l'alignement vertical sur
        ;; la ligne ; le `raise' (prévu pour recaler les emoji-texte qui
        ;; flottent) est donc inutile ici et n'est pas appliqué.
        (propertize emoji 'display image 'rear-nonsticky t)
      ;; Repli : emoji Unicode dimensionné par :height (comportement d'origine).
      (let* ((face `(:height ,h ,@(when color `(:foreground ,color))))
             (s (propertize emoji 'face face)))
        (if (and r (not (zerop r)))
            (propertize s 'display `((raise ,r)))
          s)))))

(cl-defun metal-toolbar-char (texte &key style color height raise)
  "Rendre TEXTE (souvent une lettre) comme bouton, avec un STYLE de format.
Sert quand aucun emoji ne convient (formatage typographique : gras,
italique, etc.).  La lettre PORTE le style qu'elle déclenche, pour être
auto-explicative : « G » en gras, « I » en italique, etc.

STYLE : un symbole parmi `bold', `italic', `underline', `strike', ou nil.
COLOR : couleur de premier plan optionnelle.
HEIGHT : multiplicateur de taille (défaut : taille emoji courante, pour
         rester cohérent avec les autres boutons de la barre).
RAISE : décalage vertical ; si nil, choisi automatiquement selon le mode
        d'affichage : `metal-toolbar-char-raise-image' quand les icônes
        sont des images (elles ne flottent pas), sinon
        `metal-toolbar-char-raise' (mode texte)."
  (let* ((h (or height (/ (metal-toolbar-emoji-size) 100.0)))
         (mode-image (and (fboundp 'metal-icones-disponible-p)
                          (metal-icones-disponible-p)))
         (r (or raise
                (if mode-image
                    metal-toolbar-char-raise-image
                  metal-toolbar-char-raise)))
         (attrs (pcase style
                  ('bold      '(:weight bold))
                  ('italic    '(:slant italic))
                  ('underline '(:underline t))
                  ('strike    '(:strike-through t))
                  (_          nil)))
         (face `(:height ,h
                 ,@(when color `(:foreground ,color))
                 ,@attrs))
         (s (propertize texte 'face face))
         (image (and mode-image
                     (metal-toolbar--char-image texte style color
                                                (metal-toolbar-emoji-px h)))))
    (cond
     ;; Mode image : la lettre devient elle aussi une image SVG, de même
     ;; hauteur et centrée comme les icônes Twemoji.  Sa taille et sa
     ;; position ne dépendent plus de la police du système (Menlo,
     ;; Consolas…) : rendu identique sous macOS et Windows.
     (image (propertize texte 'display image 'rear-nonsticky t))
     ((and r (not (zerop r)))
      (propertize s 'display `((raise ,r))))
     (t s))))

;;; --- Pictogrammes SVG fournis par le mode -------------------------------

(cl-defun metal-toolbar-svg (source &key repli height)
  "Bouton dessiné à partir du SVG SOURCE, à la taille des icônes.
SOURCE doit avoir un viewBox carré ; la largeur et la hauteur sont
imposées ici.  Hors mode image (ou si le SVG échoue), on affiche
l'emoji REPLI, ou un « ▣ »."
  (let* ((h (or height (/ (metal-toolbar-emoji-size) 100.0)))
         (px (metal-toolbar-emoji-px h))
         (cle (list 'svg source px))
         (image (and (metal-toolbar--mode-image-p)
                     (image-type-available-p 'svg)
                     (let ((c (gethash cle metal-toolbar--char-cache 'absent)))
                       (if (not (eq c 'absent)) c
                         (puthash cle
                                  (ignore-errors
                                    (create-image
                                     (replace-regexp-in-string
                                      "\\`<svg " (format "<svg width='%d' height='%d' " px px)
                                      source t t)
                                     'svg t :ascent 'center))
                                  metal-toolbar--char-cache))))))
    (if image
        (propertize "▣" 'display image 'rear-nonsticky t)
      (if repli
          (metal-toolbar-emoji repli :height height)
        (propertize "▣" 'face `(:height ,h))))))

;;; --- Lettres et chevrons en SVG ------------------------------------------

(defcustom metal-toolbar-char-police
  "Helvetica Neue, Helvetica, Arial, Liberation Sans, sans-serif"
  "Familles (CSS) des boutons-lettres rendus en SVG.
Une police sans empattement présente partout : Helvetica sous macOS,
Arial sous Windows, Liberation Sans sous Linux."
  :type 'string
  :group 'metal-toolbar)

(defcustom metal-toolbar-char-corps 1.0
  "Corps des boutons-lettres SVG, en fraction de la taille d'icône.
À 1.0, la hauteur des capitales (≈ 0,72 em) égale la masse visuelle
d'une icône Twemoji, qui occupe environ 72 % de son cadre."
  :type 'number
  :group 'metal-toolbar)


(defun metal-toolbar--avant-plan (color)
  "Couleur effective : COLOR, sinon l'avant-plan de la header-line."
  (or color
      (let ((c (face-attribute 'header-line :foreground nil 'default)))
        (and (stringp c) (not (string-prefix-p "unspecified" c)) c))
      "#333333"))

(defun metal-toolbar--chasse (texte)
  "Largeur approximative de TEXTE en em (police sans empattement grasse).
Une estimation suffit : le texte est centré dans son cadre, une erreur
ne fait que varier la marge."
  (let ((w 0.0))
    (dolist (c (string-to-list texte) w)
      (setq w (+ w (cond ((memq c '(?· ?. ?, ?: ?\; ?! ?| ?i ?l ?I)) 0.30)
                         ((memq c '(?/ ?\\)) 0.34)
                         ((memq c '(?< ?> ?=)) 0.60)
                         ((memq c '(?M ?W ?m ?w)) 0.86)
                         ((<= ?A c ?Z) 0.70)
                         ((<= ?0 c ?9) 0.58)
                         (t 0.58)))))))

(defun metal-toolbar--xml (texte)
  "Échapper TEXTE pour un nœud SVG."
  (replace-regexp-in-string
   "[<>&]" (lambda (m) (pcase m ("<" "&lt;") (">" "&gt;") ("&" "&amp;")))
   texte t t))

(defun metal-toolbar--char-image (texte style color px)
  "Image SVG de TEXTE (STYLE, COLOR) haute de PX pixels, ou nil."
  (when (image-type-available-p 'svg)
    (let* ((fg  (metal-toolbar--avant-plan color))
           (cle (list texte style fg px metal-toolbar-char-corps
                      metal-toolbar-char-police))
           (cache (gethash cle metal-toolbar--char-cache 'absent)))
      (if (not (eq cache 'absent))
          cache
        (let ((image (ignore-errors
                       (create-image (metal-toolbar--char-svg texte style fg px)
                                     'svg t :ascent 'center))))
          (puthash cle image metal-toolbar--char-cache)
          image)))))

(defun metal-toolbar--char-svg (texte style fg px)
  "Source SVG du bouton-lettre TEXTE (STYLE, couleur FG), haut de PX pixels."
  (let* ((fs    (* px metal-toolbar-char-corps))
         (marge (* 0.08 px))
         (larg  (max (* 0.6 px)
                     (+ (* 2 marge) (* fs (metal-toolbar--chasse texte)))))
         (larg  (ceiling larg))
         ;; Ligne de base : capitales (≈ 0,72 em) centrées dans le cadre.
         (base  (+ (/ px 2.0) (* 0.36 fs)))
         (trait (max 1.0 (* 0.075 fs)))
         (ligne (lambda (y)
                  (format "<line x1='%.1f' y1='%.1f' x2='%.1f' y2='%.1f' stroke='%s' stroke-width='%.1f'/>"
                          marge y (- larg marge) y fg trait)))
         (svg
          (concat
           (format "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>"
                   larg px larg px)
           (format "<text x='%.1f' y='%.1f' text-anchor='middle' font-family='%s' font-size='%.1f' font-weight='%s' font-style='%s' fill='%s'>%s</text>"
                   (/ larg 2.0) base metal-toolbar-char-police fs
                   (if (eq style 'bold) "bold" "normal")
                   (if (eq style 'italic) "italic" "normal")
                   fg (metal-toolbar--xml texte))
           (pcase style
             ('underline (funcall ligne (+ base (* 0.14 fs))))
             ('strike    (funcall ligne (- base (* 0.34 fs))))
             (_ ""))
           "</svg>")))
    svg))

(defun metal-toolbar--chevron-image (px)
  "Image SVG du chevron ▾ pour une icône de PX pixels, ou nil."
  (when (and (fboundp 'metal-icones-disponible-p)
             (metal-icones-disponible-p))
    (let* ((cle (list 'chevron px))
           (cache (gethash cle metal-toolbar--char-cache 'absent)))
      (if (not (eq cache 'absent))
          cache
        (let* ((larg (max 6 (round (* 0.38 px))))
               (cote (* 0.24 px))
               (x0 (/ (- larg cote) 2.0))
               (y0 (+ (* 0.62 px) (- (* 0.5 cote))))
               (svg (format
                     "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><polygon points='%.1f,%.1f %.1f,%.1f %.1f,%.1f' fill='%s'/></svg>"
                     larg px larg px
                     x0 y0 (+ x0 cote) y0 (+ x0 (/ cote 2.0)) (+ y0 (* 0.6 cote))
                     (let ((c (face-attribute 'metal-toolbar-menu-face
                                              :foreground nil t)))
                       (if (stringp c) c "#8c8c8c"))))
               (image (ignore-errors
                        (create-image svg 'svg t :ascent 'center))))
          (puthash cle image metal-toolbar--char-cache)
          image)))))

(defun metal-toolbar-button (icon tooltip command &optional context)
  "Construit un bouton cliquable pour une header-line ou une mode-line.
ICON est une chaîne (idéalement obtenue via `metal-toolbar-emoji' ou
`metal-toolbar-emoji').
TOOLTIP s'affiche au survol.
COMMAND est la commande appelée au clic-gauche.
CONTEXT détermine le ou les pseudo-événements de clic câblés :
- nil (défaut) : `header-line' seul ;
- un symbole (`header-line', `mode-line' ou `nil-event') : ce contexte seul,
  où `nil-event' câble `[mouse-1]' sans préfixe ;
- une liste de tels symboles : tous câblés (utile quand un même bouton peut
  apparaître en header-line ET en mode-line).
Un clic dans la header-line arrive comme `[header-line mouse-1]', dans la
mode-line comme `[mode-line mouse-1]', et un `[mouse-1]' nu couvre les
autres affichages (overlay, texte de buffer).

L'espacement horizontal autour de l'icône est contrôlé par
`metal-toolbar-button-padding'.

Note : `mouse-face' utilise un cons frais via `list' (et non un littéral
quoté).  Sans ça, des boutons adjacents avec une valeur `eq' identique
fusionneraient en une seule région de surbrillance."
  (let* ((ctxs (cond ((null context) '(header-line))
                     ((listp context) context)
                     (t (list context))))
         (spc (metal-toolbar--blanc metal-toolbar-button-padding))
         (map (make-sparse-keymap)))
    (dolist (ctx ctxs)
      (define-key map
                  (if (eq ctx 'nil-event)
                      [mouse-1]
                    (vector ctx 'mouse-1))
                  command))
    (propertize (concat spc icon spc)
                'mouse-face (list :background metal-toolbar-hover-background)
                'help-echo tooltip
                'keymap map)))

;;; --- Assemblage déclaratif d'une barre -----------------------------------

(defun metal-toolbar--resoudre (v)
  "Résoudre V : si c'est une fonction (symbole fboundp ou lambda), l'appeler.
Permet aux champs :icon, :color, :tooltip d'être dynamiques (évalués au
rendu) aussi bien que statiques."
  (cond
   ((functionp v) (funcall v))
   ((and (symbolp v) v (fboundp v)) (funcall v))
   (t v)))

;;; --- Indicateur de menu ----------------------------------------------------

(defface metal-toolbar-menu-face
  '((t :foreground "gray55"))
  "Visage du chevron ▾ des boutons qui ouvrent un menu."
  :group 'metal-toolbar)

(defun metal-toolbar--hauteur (item)
  "Multiplicateur de hauteur de l'élément ITEM, ou nil (taille commune).
:scale (ex. 0.7) s'applique à la taille commune des boutons : il corrige
un pictogramme qui paraît trop gros ou trop petit à côté des autres (un
mot de trois lettres, un carré plein…) sans casser l'agrandissement
global (`metal-toolbar-emoji-increase')."
  (let ((k (plist-get item :scale)))
    (and (numberp k)
         (* k (/ (metal-toolbar-emoji-size) 100.0)))))

(defun metal-toolbar--avec-menu (icon item)
  "Ajouter le chevron ▾ à ICON si l'élément ITEM porte :menu non nil.
Le chevron suit la taille commune des boutons (environ la moitié)."
  (if (plist-get item :menu)
      (let ((image (metal-toolbar--chevron-image (metal-toolbar-emoji-px))))
        (concat icon
                (if image
                    (propertize "▾" 'display image 'rear-nonsticky t)
                  (propertize "▾" 'face
                              `(:inherit metal-toolbar-menu-face
                                :height ,(* 0.55 (/ (metal-toolbar-emoji-size)
                                                    100.0)))))))
    icon))

;;; --- Segment Snippets ----------------------------------------------------

(defcustom metal-toolbar-snippets t
  "Si non nil, greffer un bouton « modeles » aux barres des modes concernes.
Le bouton n'apparait que dans les tampons ou au moins un modele YASnippet
s'applique (voir `metal-toolbar--snippets-p')."
  :type 'boolean
  :group 'metal-toolbar)

(defvar-local metal-toolbar--snippets-cache 'inconnu
  "Cache du predicat de disponibilite des modeles pour ce tampon.
Valeur `inconnu' tant que le test n'a pas ete fait.  Variable locale non
permanente : un changement de mode majeur la remet d'office a `inconnu'.")

(defun metal-toolbar--snippets-p ()
  "Retourner non nil si des modeles YASnippet s'appliquent au tampon courant.
Tient compte des tables heritees via `.yas-parents'.  Le resultat est mis
en cache : la barre est reconstruite a chaque redisplay, et interroger les
tables de YASnippet a ce rythme couterait trop cher.  Le cache est vide par
`metal-toolbar-snippets-invalider' apres un `yas-reload-all'."
  (when (eq metal-toolbar--snippets-cache 'inconnu)
    (setq metal-toolbar--snippets-cache
          (and (bound-and-true-p yas-minor-mode)
               (fboundp 'yas--get-snippet-tables)
               (ignore-errors
                 (and (yas--all-templates (yas--get-snippet-tables)) t)))))
  metal-toolbar--snippets-cache)

(defun metal-toolbar-snippets-invalider ()
  "Oublier le cache des modeles dans tous les tampons et redessiner les barres."
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (setq metal-toolbar--snippets-cache 'inconnu)))
  (metal-toolbar-rafraichir))

(with-eval-after-load 'yasnippet
  (add-hook 'yas-after-reload-hook #'metal-toolbar-snippets-invalider))

(defun metal-toolbar-snippets-button (&optional context)
  "Bouton « modeles » : ouvre la liste des modeles applicables au tampon.
CONTEXT est le contexte de clic (defaut `header-line'), comme pour
`metal-toolbar-button'."
  (metal-toolbar-button
   (metal-toolbar-emoji "🧩")
   "Inserer un snippet (F10)"
   #'yas-insert-snippet
   (or context 'header-line)))

(cl-defun metal-toolbar-build (items &key agent secretaire (snippets t)
                                    (context 'header-line))
  "Construire une chaîne de header-line à partir d'ITEMS déclaratifs.

Chaque élément d'ITEMS est une plist décrivant un bouton ou un séparateur.
Le module appelant ne décrit QUE le contenu ; la taille, le padding,
l'alignement, le style et l'espacement sont appliqués uniformément ici,
de façon identique pour tous les modules (Python, Prolog, Agent, et tout
futur module : R, etc.).

Formes reconnues dans ITEMS :
  (:emoji \"▶️\" [:color C] [:tooltip TIP] [:command CMD])
      Un bouton emoji.  :emoji, :color et :tooltip peuvent être une valeur
      OU une fonction (évaluée au rendu, pour les libellés dynamiques).
  (:char \"G\" [:style bold] [:color C] [:tooltip TIP] [:command CMD])
      Un bouton-lettre, quand aucun emoji ne convient (formatage
      typographique).  La lettre porte son :style (bold, italic,
      underline, strike) : « G » en gras, « I » en italique, etc.
  (:svg SOURCE [:repli \"🖥\"] [:tooltip TIP] [:command CMD])
      Un bouton dessiné : SOURCE est un SVG carré (viewBox 0 0 36 36,
      comme Twemoji) pour un pictogramme qu'aucun emoji n'offre.  Rendu
      à la taille des icônes ; :repli (un emoji) sert hors mode image.
  :menu t (sur :emoji, :char ou :svg)
      Ajoute un petit chevron ▾ : le bouton ouvre un menu.
  :scale K (sur :emoji ou :char)
      Taille relative du bouton (1.0 = taille commune), pour l'équilibre
      optique : un mot (« PDF ») ou un carré plein paraît plus gros.
  (:sep [CHAR])
      Un séparateur vertical (CHAR optionnel surcharge le \"|\").

Un bouton « modèles » (🧩) est greffé automatiquement, après les boutons
du mode, dans tout tampon où des modèles YASnippet s'appliquent.  Voir
`metal-toolbar-snippets' pour le désactiver globalement, ou le mot-clé
:snippets nil pour le retirer d'une seule barre.

Mots-clés de BUILD :
  :snippets   nil pour ne pas greffer le bouton 🧩 (défaut t) — utile quand
              la barre du mode expose déjà ses modèles dans ses menus.
  :agent      si non nil, greffe l'extension Metal-Agent à la fin (protégée
              par `ignore-errors' : la barre survit si metal-agent est absent).
  :secretaire si non nil, greffe l'extension Metal-Secrétaire (bouton 🗒️
              compact, ou barre secrétaire complète si active).  Parallèle
              exact de :agent.
  :context    contexte de clic transmis à `metal-toolbar-button'
              (défaut `header-line').

La barre est encadrée par `metal-toolbar-vpadding' aux deux extrémités.

Lorsque la toolbar Agent complète est active (`metal-agent-active'), ou la
toolbar Secrétaire (`metal-secretaire-active'), elle REMPLACE les boutons
spécifiques au mode : ces derniers ne sont alors pas rendus, seul le segment
spécialisé (étendu) apparaît.  À la fermeture, les boutons du mode reviennent
automatiquement."
  (let* ((parts (list (metal-toolbar-vpadding)
                      (metal-toolbar-left-align)))
         ;; L'agent « prend la barre » uniquement si ce module a demandé
         ;; l'intégration agent (:agent t) ET que l'agent est actif dans le
         ;; buffer courant.  On protège l'accès à la variable au cas où
         ;; metal-agent n'est pas chargé.
         (agent-prend-la-barre
          (and agent
               (boundp 'metal-agent-active)
               metal-agent-active))
         ;; Le secrétaire « prend la barre » selon la même logique.
         (secretaire-prend-la-barre
          (and secretaire
               (boundp 'metal-secretaire-active)
               metal-secretaire-active))
         ;; Une barre spécialisée prend le dessus → on masque les boutons mode.
         (mode-masque (or agent-prend-la-barre secretaire-prend-la-barre)))
    ;; Boutons spécifiques au mode : masqués quand une barre spécialisée
    ;; prend la barre (agent ou secrétaire).
    (unless mode-masque
      (dolist (item items)
        (let ((kind (car item)))
          (cond
           ((eq kind :sep)
            (push (metal-toolbar-separator (cadr item)) parts))
           ((eq kind :emoji)
            (let* ((glyphe  (metal-toolbar--resoudre (plist-get item :emoji)))
                   (color   (metal-toolbar--resoudre (plist-get item :color)))
                   (tooltip (metal-toolbar--resoudre (plist-get item :tooltip)))
                   (command (plist-get item :command))
                   (icon    (metal-toolbar--avec-menu
                             (metal-toolbar-emoji glyphe :color color
                                                  :height (metal-toolbar--hauteur item))
                             item)))
              (push (metal-toolbar-button icon tooltip command context) parts)
              (push (metal-toolbar--blanc) parts)))
           ((eq kind :svg)
            (let* ((tooltip (metal-toolbar--resoudre (plist-get item :tooltip)))
                   (command (plist-get item :command))
                   (icon    (metal-toolbar--avec-menu
                             (metal-toolbar-svg (plist-get item :svg)
                                                :repli (plist-get item :repli)
                                                :height (metal-toolbar--hauteur item))
                             item)))
              (push (metal-toolbar-button icon tooltip command context) parts)
              (push (metal-toolbar--blanc) parts)))
           ((eq kind :char)
            (let* ((texte   (metal-toolbar--resoudre (plist-get item :char)))
                   (style   (plist-get item :style))
                   (color   (metal-toolbar--resoudre (plist-get item :color)))
                   (tooltip (metal-toolbar--resoudre (plist-get item :tooltip)))
                   (command (plist-get item :command))
                   (icon    (metal-toolbar--avec-menu
                             (metal-toolbar-char texte :style style :color color
                                                 :height (metal-toolbar--hauteur item))
                             item)))
              (push (metal-toolbar-button icon tooltip command context) parts)
              (push (metal-toolbar--blanc) parts)))
           (t nil))))
      ;; Bouton « modèles » : présent dès qu'un modèle YASnippet s'applique
      ;; au tampon.  Placé dans le `unless' : il disparaît donc, comme les
      ;; boutons du mode, quand une barre spécialisée prend la barre.
      (when (and snippets metal-toolbar-snippets (metal-toolbar--snippets-p))
        (push (metal-toolbar-separator) parts)
        (push (metal-toolbar--blanc) parts)
        (push (metal-toolbar-snippets-button context) parts)
        (push (metal-toolbar--blanc) parts)))
    ;; Segment Secrétaire : compact (🗒️ seul) si inactif, étendu si actif.
    ;; Affiché seulement si l'agent n'a pas pris la barre (priorité simple :
    ;; deux barres spécialisées ne s'affichent jamais en même temps).
    (when (and secretaire (not agent-prend-la-barre))
      (push (or (and (fboundp 'metal-secretaire-toolbar-buttons)
                     (ignore-errors (metal-secretaire-toolbar-buttons)))
                "")
            parts))
    ;; Segment Agent : compact (👤 seul) si inactif, étendu si actif.
    ;; Masqué si le secrétaire a pris la barre.
    (when (and agent (not secretaire-prend-la-barre))
      (push (or (and (fboundp 'metal-agent-toolbar-buttons)
                     (ignore-errors (metal-agent-toolbar-buttons)))
                "")
            parts))
    (push (metal-toolbar--blanc) parts)
    (push (metal-toolbar-vpadding) parts)
    (apply #'concat (nreverse parts))))

;;; --- Bouton système (mode-line) ------------------------------------------

(declare-function ouvrir-emacs-d-dired "init" ())

(defun metal-toolbar-bouton-systeme ()
  "Bouton « SYS » pour la mode-line : ouvre `.emacs.d' dans Dired.
Construit via `metal-toolbar-button' avec le contexte `mode-line', donc
cohérent avec les boutons des header-lines.  La commande `ouvrir-emacs-d-dired'
est résolue au moment du clic."
  (metal-toolbar-button " SYS " "Ouvrir .emacs.d dans Dired"
                        #'ouvrir-emacs-d-dired 'mode-line))

;;; --- Style de la header-line ---------------------------------------------

(defun metal-toolbar--lighten-color (color percent)
  "Éclaircit COLOR de PERCENT pourcent.
Retourne COLOR inchangé si la conversion échoue."
  (let ((rgb (color-values color)))
    (if (not rgb)
        color
      (let ((factor (/ percent 100.0)))
        (format "#%02x%02x%02x"
                (min 255 (truncate (+ (/ (nth 0 rgb) 256.0)
                                      (* (- 255 (/ (nth 0 rgb) 256.0)) factor))))
                (min 255 (truncate (+ (/ (nth 1 rgb) 256.0)
                                      (* (- 255 (/ (nth 1 rgb) 256.0)) factor))))
                (min 255 (truncate (+ (/ (nth 2 rgb) 256.0)
                                      (* (- 255 (/ (nth 2 rgb) 256.0)) factor)))))))))

(defun metal-toolbar-setup-header-line-style ()
  "Éclaircit le fond de la header-line dans le tampon courant.
À appeler depuis un hook de mode quand on souhaite distinguer
visuellement la barre d'outils du reste du tampon (utile pour Org,
Quarto, Markdown).  Le PDF n'en a généralement pas besoin."
  (let* ((raw-color (face-background 'mode-line nil t))
         (base-color (if (and raw-color (color-values raw-color))
                         raw-color
                       "#d0d0d0"))
         (bg-color (metal-toolbar--lighten-color base-color 70)))
    (face-remap-add-relative 'header-line
                             :underline nil
                             :overline nil
                             :background bg-color)))

(provide 'metal-toolbar)
;;; metal-toolbar.el ends here
