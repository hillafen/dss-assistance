"""Icônes et images rouges de DSS-Technicien, à partir des fichiers verts de DSS-Assistance.

Les couleurs du logo sont celles du logo rouge de DSS Gestion (/mnt/project-files/logo/logo-dss-rouge.svg) :
#6df261 et #8fff17 deviennent #eb2828, #00006c devient #000032. Le blanc et #000032 ne changent pas.
À lancer depuis la racine du dépôt : python3 .github/dss/technicien/generer.py
Les fichiers produits sont rangés ici avec le même chemin que dans le dépôt ;
personnaliser.py les copie par-dessus les verts quand DSS_VARIANTE=technicien.
"""
import io
import pathlib
import subprocess
import sys

import cairosvg
from PIL import Image

ICI = pathlib.Path(__file__).parent
COULEURS = {"#6df261": "#eb2828", "#8fff17": "#eb2828", "#00006c": "#000032"}

svg = pathlib.Path("flutter/assets/icon.svg").read_text(encoding="utf-8")
for vert, rouge in COULEURS.items():
    if vert not in svg.lower():
        sys.exit(f"{vert} introuvable dans flutter/assets/icon.svg")
    svg = svg.replace(vert, rouge).replace(vert.upper(), rouge)
sortie = ICI / "flutter/assets/icon.svg"
sortie.parent.mkdir(parents=True, exist_ok=True)
sortie.write_text(svg, encoding="utf-8")


def rendu(taille):
    png = cairosvg.svg2png(bytestring=svg.encode(), output_width=taille, output_height=taille)
    return Image.open(io.BytesIO(png)).convert("RGBA")


(ICI / "res").mkdir(exist_ok=True)
for nom, taille in [("32x32.png", 32), ("64x64.png", 64), ("128x128.png", 128),
                    ("128x128@2x.png", 256), ("icon.png", 1024), ("mac-icon.png", 1024)]:
    rendu(taille).save(ICI / "res" / nom)
tailles = [(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (96, 96), (128, 128), (256, 256)]
grand = rendu(1024)
grand.save(ICI / "res/icon.ico", sizes=tailles)
rendu(32).save(ICI / "res/tray-icon.ico", sizes=[(32, 32)])
runner = ICI / "flutter/windows/runner/resources"
runner.mkdir(parents=True, exist_ok=True)
grand.save(runner / "app_icon.ico", sizes=tailles)

# Images de l'installateur MSI : même dessin que DSS-Assistance, en rouge.
msi = ICI / "msi"
msi.mkdir(exist_ok=True)
grand.save(msi / "icone-rouge.png")
# Installateur technicien en français seulement (décision du 19/12).
subprocess.run([sys.executable, ".github/dss/msi/generer-images.py", str(msi / "icone-rouge.png"), str(msi),
                "--technicien"], check=True)
for apercu in msi.glob("apercu*.png"):
    apercu.unlink()
(msi / "icone-rouge.png").unlink()
print("Fichiers rouges produits dans", ICI)
