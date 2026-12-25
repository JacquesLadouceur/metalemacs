#!/usr/bin/env python3
"""Correction en lot des rapports de vérification de MetalEmacs.

Les étudiants produisent leur rapport avec M-x metal-verifier-installation
(metal-verification.el) et le déposent dans la boîte de dépôt du cours.
Placer tous les fichiers reçus (.pdf, ou .txt quand Quarto a échoué)
dans un dossier, y copier ce script, puis le lancer :

    python3 corriger_installations.py            (le code est demandé)
    python3 corriger_installations.py --code CODEDUJOUR
    python3 corriger_installations.py AUTRE-DOSSIER --code CODEDUJOUR

Sans DOSSIER, le script corrige le dossier où il se trouve.

Produit notes-installation.csv dans ce dossier (séparateur « ; »,
lisible par Excel) : une ligne par rapport, un point par composante,
total sur 5.

    Miniconda  MINICONDA OK, PYTHON OK et jeton Python exact
    Quarto     rapport en PDF et QUARTO OK
    Poppler    POPPLER OK et jeton de la sonde relu
    pdf-tools  PDF-TOOLS OK
    epdfinfo   EPDFINFO OK et jeton de la sonde relu

Sans sonde (Quarto en échec), Poppler et epdfinfo ont été éprouvés sur
un PDF livré avec MetalEmacs : le point est accordé, avec une remarque.

Sur un Mac antérieur à macOS 14, l'Assistant n'offre ni Poppler ni
pdf-tools : ces trois composantes sont « sans objet » et comptées
comme réussies, avec une remarque.

Requiert pdftotext (Poppler) pour lire les PDF.
"""

import argparse
import csv
import hashlib
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

FORMAT_CONNU = "1"
LIGNE = re.compile(r"^\s*([A-Z][A-Z-]+)\s*:\s*(.*?)\s*$")
COMPOSANTES = ["Miniconda", "Quarto", "Poppler", "pdf-tools", "epdfinfo"]


def jeton(sel: str, idul: str, code: str) -> str:
    """Même calcul que metal-verification--jeton et le Python de l'étudiant."""
    return hashlib.sha256(f"{sel}:{idul}:{code}".encode("utf-8")).hexdigest()[:10]


def lire(fichier: Path) -> str:
    if fichier.suffix.lower() == ".pdf":
        r = subprocess.run(["pdftotext", "-layout", str(fichier), "-"],
                           capture_output=True, text=True, encoding="utf-8",
                           errors="replace")
        return r.stdout
    return fichier.read_text(encoding="utf-8", errors="replace")


def champs(texte: str) -> dict:
    d = {}
    for ligne in texte.splitlines():
        m = LIGNE.match(ligne)
        if m and m.group(1) not in d:
            d[m.group(1)] = m.group(2)
    return d


def ok(valeur: str) -> bool:
    return valeur.startswith("OK")


def corriger(fichier: Path, code: str) -> dict:
    ligne = {"fichier": fichier.name, "nom": "", "idul": "", "systeme": "",
             "date": "", "metalemacs": ""}
    for c in COMPOSANTES:
        ligne[c] = 0
    remarques = []
    c = champs(lire(fichier))

    if "METAL-VERIF" not in c:
        ligne.update(total=0, remarques="rapport illisible ou non conforme")
        return ligne
    if c["METAL-VERIF"] != FORMAT_CONNU:
        remarques.append(f"format {c['METAL-VERIF']} inconnu")

    idul = c.get("IDUL", "").lower()
    ligne.update(nom=c.get("NOM", ""), idul=idul, systeme=c.get("SYSTEME", ""),
                 date=c.get("DATE", ""), metalemacs=c.get("METALEMACS", ""))

    if c.get("CODE", "").lower() != code:
        ligne.update(total=0, remarques="code de vérification différent")
        return ligne

    # Miniconda : conda et le Python de l'environnement TAL.
    if ok(c.get("MINICONDA", "")) and ok(c.get("PYTHON", "")):
        if c.get("JETON-PYTHON") == jeton("python", idul, code):
            ligne["Miniconda"] = 1
        else:
            remarques.append("jeton Python inexact")

    # Quarto : seul un PDF prouve le rendu.
    est_pdf = fichier.suffix.lower() == ".pdf"
    if est_pdf and ok(c.get("QUARTO", "")):
        ligne["Quarto"] = 1
    elif not est_pdf:
        remarques.append("rapport texte (Quarto en échec)")

    sonde = jeton("sonde", idul, code)
    for cle, nom in (("POPPLER", "Poppler"), ("EPDFINFO", "epdfinfo")):
        if not ok(c.get(cle, "")):
            continue
        lu = c.get(f"JETON-{cle}", "")
        if lu == sonde:
            ligne[nom] = 1
        elif lu == "sans-sonde":
            ligne[nom] = 1
            remarques.append(f"{nom} éprouvé sans sonde")
        elif lu == "sans-objet":
            ligne[nom] = 1
        else:
            remarques.append(f"jeton {nom} inexact")

    if ok(c.get("PDF-TOOLS", "")):
        ligne["pdf-tools"] = 1
    if "sans objet" in c.get("PDF-TOOLS", ""):
        remarques.append("support PDF sans objet (macOS < 14)")

    for cle in ("MINICONDA", "PYTHON", "QUARTO", "POPPLER", "PDF-TOOLS",
                "EPDFINFO"):
        v = c.get(cle, "")
        if v and not ok(v):
            remarques.append(f"{cle} : {v}")

    ligne["total"] = sum(ligne[c] for c in COMPOSANTES)
    ligne["remarques"] = " | ".join(remarques)
    return ligne


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("dossier", type=Path, nargs="?",
                   default=Path(__file__).resolve().parent,
                   help="dossier des rapports (défaut : celui du script)")
    p.add_argument("--code", help="code donné en classe (demandé s'il manque)")
    p.add_argument("--sortie", type=Path,
                   help="fichier CSV (défaut : notes-installation.csv "
                        "dans le dossier des rapports)")
    a = p.parse_args()
    if a.sortie is None:
        a.sortie = a.dossier / "notes-installation.csv"
    if not a.code:
        a.code = input("Code de vérification donné en classe : ")

    fichiers = sorted(f for f in a.dossier.iterdir()
                      if f.suffix.lower() in (".pdf", ".txt"))
    if not fichiers:
        print("Aucun rapport (.pdf ou .txt) dans", a.dossier)
        return 1

    code = a.code.strip().lower()
    if not code:
        print("Aucun code de vérification : correction annulée.")
        return 1
    lignes = [corriger(f, code) for f in fichiers]

    # Un même IDUL remis plusieurs fois : à départager à la main.
    doublons = Counter(l["idul"] for l in lignes if l["idul"])
    for l in lignes:
        if doublons[l["idul"]] > 1:
            l["remarques"] = " | ".join(
                x for x in (l["remarques"], "IDUL remis plusieurs fois") if x)

    colonnes = (["fichier", "nom", "idul"] + COMPOSANTES +
                ["total", "systeme", "date", "metalemacs", "remarques"])
    with a.sortie.open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=colonnes, delimiter=";")
        w.writeheader()
        w.writerows(lignes)

    print(f"{len(lignes)} rapports corrigés -> {a.sortie}")
    for l in lignes:
        print(f"  {l['nom'] or '?':28} {l['idul'] or '?':10} "
              f"{l['total']}/5  {l['remarques']}")
    return 0


if __name__ == "__main__":
    statut = main()
    # Lancé d'un double-clic (sans argument), garder la fenêtre ouverte.
    if len(sys.argv) == 1:
        input("\nAppuyez sur Entrée pour fermer.")
    sys.exit(statut)
