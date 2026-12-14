;;; metal-pdf-version.el --- Version pdf-tools -*- lexical-binding: t -*-
;;; -*- coding: utf-8 -*-

;; Author: Jacques Ladouceur
;; Keywords: tools, pdf

;;; Commentary:
;;
;; Source unique de vérité pour la version de pdf-tools retenue par
;; MetalEmacs.  Lue par init.el (le `:commit' de la recette
;; straight.el), par metal-deps.el (affichage) et par
;; metal-pdf-serveur.el (comparaison).
;;
;; Pour changer de version de pdf-tools : mettre à jour les deux
;; premières constantes, puis refaire l'archive Windows du serveur
;; (`M-x metal-pdf-serveur-fabriquer-archive', sur un poste Windows) et
;; reporter son empreinte dans la troisième.

;;; Code:

(defconst metal-pdf-version-attendue "1.3.0"
  "Version de pdf-tools épinglée pour toute la distribution.
Le serveur `epdfinfo' installé doit porter cette version, sinon le
Lisp et le binaire se désaccordent.")

(defconst metal-pdf-commit-attendu "5245f092e35712df6559a7782a93bb61896175dd"
  "Commit git correspondant à la balise v`metal-pdf-version-attendue'.
Utilisé comme `:commit' dans la recette straight.el de pdf-tools.")

(defconst metal-pdf-archive-windows-sha256 "adb36155b213aa3b23f160a197e86596cf121759a594e941337ec5688d1f0db6"
  "Empreinte SHA-256 de l'archive Windows du serveur epdfinfo.
L'archive epdfinfo-VERSION-windows-x64.zip est publiée comme release
GitHub du dépôt MetalEmacs, sous la balise epdfinfo-VERSION.  L'Assistant
la télécharge et refuse de l'installer si son empreinte diffère.

Vide : aucune archive n'est publiée pour cette version, et l'Assistant
s'en remet à MSYS2 (paquet, ou compilation).")

(provide 'metal-pdf-version)
;;; metal-pdf-version.el ends here
