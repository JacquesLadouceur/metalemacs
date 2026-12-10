#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
metal-secretaire-odj.py
=======================

Lecture d'un ordre du jour (PDF ou Word .docx) pour `metal-secretaire.el`.

Usage :
    metal-secretaire-odj.py /chemin/ordre-du-jour.docx

Ecrit sur la sortie standard un objet JSON (UTF-8) :
    {"titre": "Assemblée de l'Unité ULLT (26) 366",
     "date": "2026-09-14", "heure": "13:00",
     "points": ["1. Désignation …", "2. Adoption …", …],
     "signataire": "Johanna-Pascale Roy",
     "noms": ["Suzie Beaulieu", …], "sigles": ["PECC", "DID-3001", …]}

Aucune dependance obligatoire :
  - .docx : lu directement (zip + XML), numerotation automatique de Word
    reconstituee a partir de numbering.xml ;
  - .pdf  : pdftotext (poppler) s'il est installe, sinon pypdf ou
    pdfminer s'ils sont importables.

Codes de sortie : 0 succes ; 2 fichier illisible ou format non pris en charge.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import zipfile
import xml.etree.ElementTree as ET

W = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"

MOIS = {"janvier": 1, "février": 2, "fevrier": 2, "mars": 3, "avril": 4,
        "mai": 5, "juin": 6, "juillet": 7, "août": 8, "aout": 8,
        "septembre": 9, "octobre": 10, "novembre": 11, "décembre": 12,
        "decembre": 12}


def erreur(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)


# ---------------------------------------------------------------- Word (.docx)

def _romain(n):
    vals = [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"),
            (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"),
            (5, "v"), (4, "iv"), (1, "i")]
    res = ""
    for v, s in vals:
        while n >= v:
            res += s
            n -= v
    return res


def _formater(n, fmt):
    if fmt == "lowerLetter":
        return chr(ord("a") + (n - 1) % 26)
    if fmt == "upperLetter":
        return chr(ord("A") + (n - 1) % 26)
    if fmt == "lowerRoman":
        return _romain(n)
    if fmt == "upperRoman":
        return _romain(n).upper()
    return str(n)


def _numerotation(z):
    """numId -> {ilvl: (numFmt, lvlText, start)} d'apres numbering.xml."""
    try:
        racine = ET.fromstring(z.read("word/numbering.xml"))
    except KeyError:
        return {}
    abstraits = {}
    for a in racine.findall(W + "abstractNum"):
        niveaux = {}
        for lvl in a.findall(W + "lvl"):
            il = int(lvl.get(W + "ilvl"))
            fmt = lvl.find(W + "numFmt")
            txt = lvl.find(W + "lvlText")
            st = lvl.find(W + "start")
            niveaux[il] = (fmt.get(W + "val") if fmt is not None else "decimal",
                           txt.get(W + "val") if txt is not None else "%1.",
                           int(st.get(W + "val")) if st is not None else 1)
        abstraits[a.get(W + "abstractNumId")] = niveaux
    nums = {}
    for n in racine.findall(W + "num"):
        ref = n.find(W + "abstractNumId")
        if ref is not None:
            nums[n.get(W + "numId")] = abstraits.get(ref.get(W + "val"), {})
    return nums


def lire_docx(chemin):
    try:
        z = zipfile.ZipFile(chemin)
        doc = ET.fromstring(z.read("word/document.xml"))
    except (zipfile.BadZipFile, KeyError):
        erreur("Fichier Word illisible (seul le format .docx est pris en charge).")
    nums = _numerotation(z)
    compteurs = {}
    lignes = []
    for p in doc.iter(W + "p"):
        morceaux = []
        for el in p.iter():
            if el.tag == W + "t" and el.text:
                morceaux.append(el.text)
            elif el.tag == W + "tab":
                morceaux.append(" ")
        texte = re.sub(r"\s+", " ", "".join(morceaux)).strip()
        prefixe = ""
        numpr = p.find(f"{W}pPr/{W}numPr")
        if numpr is not None and texte:
            nid = numpr.find(W + "numId")
            ilv = numpr.find(W + "ilvl")
            nid = nid.get(W + "val") if nid is not None else None
            il = int(ilv.get(W + "val")) if ilv is not None else 0
            niveaux = nums.get(nid, {})
            if niveaux and niveaux.get(il, ("bullet",))[0] != "bullet":
                c = compteurs.setdefault(nid, {})
                c[il] = c.get(il, niveaux[il][2] - 1) + 1
                for plus in [k for k in c if k > il]:
                    del c[plus]
                modele = niveaux[il][1]
                for k in range(il + 1):
                    fmt = niveaux.get(k, ("decimal", "", 1))[0]
                    val = c.get(k, niveaux.get(k, ("", "", 1))[2])
                    modele = modele.replace(f"%{k + 1}", _formater(val, fmt))
                prefixe = modele.strip() + " "
        if texte:
            lignes.append(prefixe + texte)
    return lignes


# ------------------------------------------------------------------------ PDF

def lire_pdf(chemin):
    texte = None
    exe = shutil.which("pdftotext")
    if exe:
        # -layout garde chaque numero sur la ligne de son intitule.
        r = subprocess.run([exe, "-layout", "-enc", "UTF-8", chemin, "-"],
                           capture_output=True)
        if r.returncode == 0:
            texte = r.stdout.decode("utf-8", errors="replace")
    if texte is None:
        try:
            from pypdf import PdfReader
            texte = "\n".join((pg.extract_text() or "")
                              for pg in PdfReader(chemin).pages)
        except Exception:
            pass
    if texte is None:
        try:
            from pdfminer.high_level import extract_text
            texte = extract_text(chemin)
        except Exception:
            pass
    if texte is None:
        erreur("Impossible de lire le PDF : installez poppler "
               "(macOS : brew install poppler ; Windows : scoop install poppler).")
    return [re.sub(r"\s+", " ", l).strip() for l in texte.splitlines()
            if l.strip()]


# -------------------------------------------------------------------- Analyse

RE_POINT = re.compile(r"^(\d+(?:\.\d+)*[.)]?|[a-z][.)])\s+(\S.*)$")
RE_DATE = re.compile(r"\b(1er|\d{1,2})\s+(" + "|".join(MOIS) + r")\s+(\d{4})",
                     re.IGNORECASE)
RE_HEURE = re.compile(r"\b(\d{1,2})\s*h\s*(\d{2})?", re.IGNORECASE)
RE_FIN = re.compile(r"^(la|le)\s+(responsable|direct(eur|rice)|président|"
                    r"présidente|secrétaire)\b", re.IGNORECASE)
RE_NOM = re.compile(r"\b([A-ZÀ-Ý][a-zà-ÿ]+(?:-[A-ZÀ-Ý][a-zà-ÿ]+)?"
                    r"(?:\s+[A-ZÀ-Ý][a-zà-ÿ]+(?:-[A-ZÀ-Ý][a-zà-ÿ]+)?)+)\b")
RE_SIGLE = re.compile(r"\b([A-Z]{2,}(?:-\d+[A-Z]?)?)\b")
SIGLES_EXCLUS = {"ODJ"}


def _points_en_colonne(lignes):
    """Cas d'un PDF lu sans mise en page : les numeros (« 1. », « 2. »…)
    sont groupes avant les intitules.  On les rapproche si leur nombre
    correspond, apres avoir recolle les lignes de suite qui commencent
    par une minuscule ; sinon les intitules restent sans numero."""
    nums, i = [], 0
    while i < len(lignes) and not re.fullmatch(r"\d+[.)]", lignes[i]):
        i += 1
    while i < len(lignes) and re.fullmatch(r"\d+[.)]", lignes[i]):
        nums.append(lignes[i])
        i += 1
    intitules = []
    for l in lignes[i:]:
        if intitules and l[:1].islower():
            intitules[-1] += " " + l
        else:
            intitules.append(l)
    if nums and len(intitules) > len(nums):
        # Second essai : un mot isole est la fin coupee de l'intitule precedent.
        regroupes = []
        for t in intitules:
            if regroupes and len(t.split()) == 1:
                regroupes[-1] += " " + t
            else:
                regroupes.append(t)
        intitules = regroupes
    if nums and len(nums) == len(intitules):
        return [f"{n} {t}" for n, t in zip(nums, intitules)]
    return intitules if nums else []


def analyser(lignes):
    res = {"titre": None, "date": None, "heure": None, "points": [],
           "signataire": None, "noms": [], "sigles": []}
    # Titre : premiere ligne qui nomme une assemblee, un conseil, une reunion.
    for l in lignes:
        if re.match(r"^(assemblée|conseil|réunion|comité)\b", l, re.I):
            res["titre"] = l
            break
    # Date et heure : premiere ligne qui contient une date en toutes lettres.
    for l in lignes:
        m = RE_DATE.search(l)
        if m:
            jour = 1 if m.group(1).lower() == "1er" else int(m.group(1))
            res["date"] = "%s-%02d-%02d" % (m.group(3),
                                            MOIS[m.group(2).lower()], jour)
            h = RE_HEURE.search(l[m.end():]) or RE_HEURE.search(l)
            if h:
                res["heure"] = "%02d:%s" % (int(h.group(1)), h.group(2) or "00")
            break
    # Points : du premier point numerote jusqu'a la signature.
    points, en_cours, fin = [], None, None
    for i, l in enumerate(lignes):
        if RE_FIN.match(l):
            fin = i
            break
        m = RE_POINT.match(l)
        if m:
            if en_cours:
                points.append(en_cours)
            num = m.group(1)
            if not num.endswith((".", ")")):
                num += "" if "." in num else "."
            en_cours = f"{num} {m.group(2)}"
        elif en_cours:
            # Ligne de suite d'un intitule coupe (PDF).
            en_cours += " " + l
    if en_cours:
        points.append(en_cours)
    if not points:
        points = _points_en_colonne(lignes[:fin] if fin is not None else lignes)
    res["points"] = points
    # Signataire : ligne qui suit « La responsable de l'Unité, ».
    if fin is not None and fin + 1 < len(lignes):
        cand = lignes[fin + 1].strip(" ,")
        if RE_NOM.fullmatch(cand):
            res["signataire"] = cand
    # Noms de personnes et sigles cites dans les points.
    noms, sigles = [], []
    for p in points:
        for n in RE_NOM.findall(p):
            if n not in noms:
                noms.append(n)
        for s in RE_SIGLE.findall(p):
            if s not in sigles and s not in SIGLES_EXCLUS:
                sigles.append(s)
    res["noms"] = noms
    res["sigles"] = sigles
    return res


def main():
    if len(sys.argv) != 2:
        erreur("Usage : metal-secretaire-odj.py FICHIER.pdf|FICHIER.docx")
    chemin = sys.argv[1]
    if not os.path.isfile(chemin):
        erreur(f"Fichier introuvable : {chemin}")
    ext = os.path.splitext(chemin)[1].lower()
    if ext == ".docx":
        lignes = lire_docx(chemin)
    elif ext == ".pdf":
        lignes = lire_pdf(chemin)
    else:
        erreur("Format non pris en charge : utilisez un PDF ou un Word .docx.")
    sys.stdout.buffer.write(
        json.dumps(analyser(lignes), ensure_ascii=False).encode("utf-8"))


if __name__ == "__main__":
    main()
