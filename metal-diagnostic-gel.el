;;; metal-diagnostic-gel.el --- Sonde temporaire pour les blocages -*- lexical-binding: t -*-

;;; Commentary:
;;
;; À charger depuis init.el le temps d'attraper un blocage :
;;
;;   (load (expand-file-name "metal-diagnostic-gel.el" user-emacs-directory) t)
;;
;; Écrit dans ~/metal-gel/ (hors de ~/.emacs.d, pour ne pas réveiller
;; global-auto-revert-mode sur les .el ouverts) :
;;
;;   pouls.txt    — réécrit toutes les 2 secondes : heure, tampon courant,
;;                  profondeur du minibuffer, invite en attente.
;;                  S'il CESSE d'avancer pendant un blocage : le Lisp est
;;                  coincé (boucle, processus synchrone).
;;                  S'il CONTINUE : Emacs attend une réponse (voir
;;                  l'invite notée) ou c'est l'affichage qui est figé.
;;   journal.log  — la chronologie : ouverture, sauvegarde, rechargement
;;                  (auto-revert) de fichiers, questions posées et leur
;;                  réponse.
;;
;; Pour retirer la sonde : enlever la ligne de init.el et redémarrer.

;;; Code:

(defvar metal-gel-dossier (file-name-as-directory (expand-file-name "metal-gel" "~"))
  "Dossier des fichiers de la sonde.")

(defvar metal-gel--minuterie nil)
(defvar metal-gel--invite nil "Invite de la question en attente, s'il y en a une.")

(defun metal-gel--ecrire (fichier texte &optional ajouter)
  "Écrit TEXTE dans FICHIER de la sonde, à la suite si AJOUTER."
  (let ((coding-system-for-write 'utf-8)
        (inhibit-message t)
        (message-log-max nil)
        (write-region-inhibit-fsync t))
    (ignore-errors
      (make-directory metal-gel-dossier t)
      (write-region texte nil (expand-file-name fichier metal-gel-dossier)
                    ajouter 'silencieux))))

(defun metal-gel-noter (fmt &rest args)
  "Ajoute une ligne horodatée au journal."
  (metal-gel--ecrire "journal.log"
                     (concat (format-time-string "%Y-%m-%d %H:%M:%S  ")
                             (apply #'format fmt args) "\n")
                     t))

(defun metal-gel--pouls ()
  "Réécrit pouls.txt."
  (metal-gel--ecrire
   "pouls.txt"
   (format "%s  tampon=%s  minibuffer=%d  invite=%s\n"
           (format-time-string "%H:%M:%S")
           (buffer-name (window-buffer (selected-window)))
           (minibuffer-depth)
           (or metal-gel--invite "-"))))

(defun metal-gel--autour-question (nom fn &rest args)
  "Note dans le journal les questions posées par FN (appelée NOM)."
  (let* ((brut (car args))
         (invite (string-trim
                  (cond ((stringp brut) brut)
                        ((and brut (buffer-file-name))
                         (format "%s : %S" (buffer-file-name) args))
                        (t (format "%S" args)))))
         (metal-gel--invite (format "%s [%s]" invite nom))
         (fini nil))
    (metal-gel-noter "QUESTION  %s" metal-gel--invite)
    (unwind-protect
        (let ((r (apply fn args)))
          (setq fini t)
          (metal-gel-noter "  réponse : %S" r)
          r)
      (unless fini (metal-gel-noter "  question abandonnée (C-g ou erreur)")))))

(dolist (fn '(ask-user-about-supersession-threat
              ask-user-about-lock
              yes-or-no-p
              y-or-n-p))
  (advice-add fn :around
              (lambda (orig &rest args)
                (apply #'metal-gel--autour-question fn orig args))
              '((name . metal-gel))))

(add-hook 'find-file-hook
          (lambda () (metal-gel-noter "OUVERT    %s" buffer-file-name)))
(add-hook 'after-save-hook
          (lambda () (metal-gel-noter "SAUVÉ     %s" buffer-file-name)))
(add-hook 'after-revert-hook
          (lambda () (metal-gel-noter "RECHARGÉ  %s (%s)" buffer-file-name
                                      (if (bound-and-true-p auto-revert-mode)
                                          "auto-revert" "manuel"))))

(when (timerp metal-gel--minuterie) (cancel-timer metal-gel--minuterie))
(setq metal-gel--minuterie (run-at-time 2 2 #'metal-gel--pouls))
(metal-gel-noter "--- sonde démarrée (Emacs %s, %s)" emacs-version system-type)

(provide 'metal-diagnostic-gel)
;;; metal-diagnostic-gel.el ends here
