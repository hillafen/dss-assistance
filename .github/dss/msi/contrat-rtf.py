#!/usr/bin/env python3
"""Écrit le contrat de licence DSS (français, allemand, anglais) au format RTF
pour l'installateur MSI, à partir de res/dss/contrat-*.txt.

À lancer APRÈS preprocess.py, qui remplace « RustDesk » par le nom de
l'application dans License.rtf (ce qui fausserait les crédits du contrat).

Usage : contrat-rtf.py <dossier res/dss> <License.rtf à écrire> [fr|de|en]
Avec une langue : le contrat dans cette langue seulement (installateur multilingue,
une version par langue). Sans langue : les trois, l'une sous l'autre.
"""
import re
import sys
from pathlib import Path

LANGUES = [
    ("fr", "Licence libre et conditions d'utilisation du service DSS-Assistance"),
    ("de", "Freie Lizenz und Nutzungsbedingungen des Dienstes DSS-Assistance"),
    ("en", "Free licence and terms of use of the DSS-Assistance service"),
]
SOMMAIRE = "Français : ci-dessous  ·  Deutsch: weiter unten  ·  English: further below"
TITRE_ARTICLE = re.compile(r"^\d+\. ")


def rtf(texte: str) -> str:
    sortie = []
    for c in texte:
        if c in "\\{}":
            sortie.append("\\" + c)
        elif ord(c) < 128:
            sortie.append(c)
        else:
            code = ord(c)
            if code > 32767:
                code -= 65536
            sortie.append(f"\\u{code}?")
    return "".join(sortie)


def paragraphe(texte: str, gras: bool = False, taille: int = 18) -> str:
    debut = "\\b " if gras else ""
    fin = "\\b0" if gras else ""
    return f"{{\\pard\\sa120\\fs{taille} {debut}{rtf(texte)}{fin}\\par}}\n"


def main() -> None:
    dossier = Path(sys.argv[1])
    cible = Path(sys.argv[2])
    langue = sys.argv[3] if len(sys.argv) > 3 else None
    langues = [(c, t) for c, t in LANGUES if langue in (None, c)]
    if not langues:
        sys.exit(f"Langue inconnue : {langue}")
    corps = [] if langue else [paragraphe(SOMMAIRE, gras=True)]
    for code, titre in langues:
        texte = (dossier / f"contrat-{code}.txt").read_text(encoding="utf-8")
        if not langue:
            corps.append("{\\pard\\sa240\\par}\n")
        corps.append(paragraphe(titre, gras=True, taille=24))
        for bloc in re.split(r"\n\s*\n", texte.strip()):
            lignes = bloc.split("\n")
            if len(lignes) > 1 and TITRE_ARTICLE.match(lignes[0]):
                corps.append(paragraphe(lignes[0], gras=True))
                lignes = lignes[1:]
            for ligne in lignes:
                if ligne.startswith("- "):
                    ligne = "\u2022 " + ligne[2:]
                corps.append(paragraphe(ligne))
    contenu = (
        "{\\rtf1\\ansi\\ansicpg1252\\uc1\\deff0\\deflang"
        + {"fr": "1036", "de": "1031", "en": "1033"}.get(langue, "1036")
        + "{\\fonttbl{\\f0\\fswiss\\fcharset0 Arial;}}\n\\f0\n"
        + "".join(corps)
        + "}\n"
    )
    cible.write_text(contenu, encoding="ascii")
    print(f"{cible} : {len(contenu)} octets")


if __name__ == "__main__":
    main()
