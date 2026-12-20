"""Fiche de mise à jour DSS (dss-maj.json), lue et vérifiée par le programme (src/dss_maj.rs).

Usage : python3 fiche.py <version> <page> <commit> <dossier des artefacts> <dossier de sortie>

Le dossier des artefacts contient le sous-dossier du client (DSS-Technicien n'est jamais
publié), avec son SHA256SUMS.txt produit par la compilation. Chaque fichier attendu est recompté
(taille, SHA-256) et comparé à SHA256SUMS.txt, puis copié dans le dossier de sortie avec
la fiche. Seule la bibliothèque standard est utilisée.
"""
import hashlib
import json
import pathlib
import re
import shutil
import sys
from datetime import datetime, timezone

# DSS-Technicien n'est jamais publié : la fiche et la version GitHub ne portent que le client.
VARIANTES = {"client": "dss-assistance"}
FORMATS = ("msi", "exe")


def sha256(chemin):
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for bloc in iter(lambda: f.read(1 << 20), b""):
            h.update(bloc)
    return h.hexdigest()


def sommes(dossier):
    resultat = {}
    for ligne in (dossier / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines():
        m = re.fullmatch(r"([0-9a-f]{64}) [ *]?(\S+)", ligne.strip())
        if m:
            resultat[m.group(2)] = m.group(1)
    return resultat


def main():
    version, page, commit, artefacts, sortie = sys.argv[1:6]
    if not re.fullmatch(r"\d{1,9}\.\d{1,9}\.\d{1,9}", version):
        sys.exit(f"version invalide : {version}")
    if not page.startswith("https://dss-informatique.fr/") or re.search(r"\s", page):
        sys.exit(f"page refusée : {page}")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        sys.exit(f"commit invalide : {commit}")
    artefacts, sortie = pathlib.Path(artefacts), pathlib.Path(sortie)
    sortie.mkdir(parents=True, exist_ok=True)

    fichiers = {}
    for variante, prefixe in VARIANTES.items():
        dossier = artefacts / f"{prefixe}-windows-x64"
        attendues = sommes(dossier)
        fichiers[variante] = {}
        for fmt in FORMATS:
            nom = f"{prefixe}-{version}-x86_64.{fmt}"
            chemin = dossier / nom
            if not chemin.is_file():
                sys.exit(f"fichier manquant : {chemin}")
            empreinte = sha256(chemin)
            if attendues.get(nom) != empreinte:
                sys.exit(f"SHA-256 différent de SHA256SUMS.txt : {nom}")
            fichiers[variante][fmt] = {
                "nom": nom,
                "taille": chemin.stat().st_size,
                "sha256": empreinte,
            }
            shutil.copy2(chemin, sortie / nom)

    fiche = {
        "schema": 1,
        "app": "dss-assistance",
        "version": version,
        "etiquette": f"dss-v{version}",
        "page": page,
        "commit": commit,
        "publie_le": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "fichiers": fichiers,
    }
    texte = json.dumps(fiche, ensure_ascii=False, indent=2) + "\n"
    (sortie / "dss-maj.json").write_text(texte, encoding="utf-8")
    print(texte)


if __name__ == "__main__":
    main()
