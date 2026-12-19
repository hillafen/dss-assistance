"""Personnalisation DSS-Informatique : nom de l'application, serveur et clé publique intégrés au client."""
import os
import pathlib
import re
import sys

SERVEUR = "rustdesk.dss-informatique.com"
CLE = "c5jeyQCcQMtiwS+MuwQjsGPIGYiM7t7J1YBFsTuz+2U="
# Lettres, chiffres et tiret seulement (contrainte RustDesk, voir src/lang.rs).
# Version client : DSS-Assistance ; version technicien : DSS-Technicien (variable DSS_APP_NAME).
NOM_CLIENT = "DSS-Assistance"
NOM = os.environ.get("DSS_APP_NAME") or NOM_CLIENT
if not re.fullmatch(r"[A-Za-z0-9-]+", NOM):
    sys.exit(f"Nom d'application invalide : {NOM}")

config = pathlib.Path("libs/hbb_common/src/config.rs")
texte = config.read_text(encoding="utf-8")
remplacements = {
    'pub const RENDEZVOUS_SERVERS: &[&str] = &["rs-ny.rustdesk.com"];':
        f'pub const RENDEZVOUS_SERVERS: &[&str] = &["{SERVEUR}"];',
    'pub const RS_PUB_KEY: &str = "OeVuKk5nlHiXp+APNn0Y3pC1Iwpwn44JGqrQCsWqmBw=";':
        f'pub const RS_PUB_KEY: &str = "{CLE}";',
    'pub static ref APP_NAME: RwLock<String> = RwLock::new("RustDesk".to_owned());':
        f'pub static ref APP_NAME: RwLock<String> = RwLock::new("{NOM}".to_owned());',
}
for ancien, nouveau in remplacements.items():
    if texte.count(ancien) != 1:
        sys.exit(f"Ligne introuvable ou en double dans {config} : {ancien}")
    texte = texte.replace(ancien, nouveau)
config.write_text(texte, encoding="utf-8")
print(f"Nom {NOM}, serveur {SERVEUR} et clé intégrés dans {config}")

# Autre nom que DSS-Assistance : on renomme aussi l'exécutable Windows (propriétés du fichier)
# et les textes de l'installateur MSI.
if NOM != NOM_CLIENT:
    for chemin in ["flutter/windows/runner/Runner.rc", ".github/dss/msi/Package.fr-fr.wxl",
                   ".github/dss/msi/Package.de-de.wxl", ".github/dss/msi/Package.en-us.wxl"]:
        fichier = pathlib.Path(chemin)
        contenu = fichier.read_text(encoding="utf-8")
        if NOM_CLIENT not in contenu:
            sys.exit(f"{NOM_CLIENT} introuvable dans {chemin}")
        fichier.write_text(contenu.replace(NOM_CLIENT, NOM), encoding="utf-8")
        print(f"{chemin} : {NOM_CLIENT} remplacé par {NOM}")

# Version technicien : logo et couleurs rouges (logo rouge de DSS Gestion), pour ne jamais
# confondre les deux applications. Le bleu marine #000457 ne change pas.
if os.environ.get("DSS_VARIANTE") == "technicien":
    import shutil

    rouges = pathlib.Path(".github/dss/technicien")
    copies = {
        "flutter/assets/icon.svg": "flutter/assets/icon.svg",
        "flutter/windows/runner/resources/app_icon.ico": "flutter/windows/runner/resources/app_icon.ico",
        "msi/WixUIBannerBmp.bmp": ".github/dss/msi/WixUIBannerBmp.bmp",
        "msi/WixUIDialogBmp.bmp": ".github/dss/msi/WixUIDialogBmp.bmp",
    }
    for nom in ["32x32.png", "64x64.png", "128x128.png", "128x128@2x.png", "icon.png",
                "mac-icon.png", "icon.ico", "tray-icon.ico"]:
        copies[f"res/{nom}"] = f"res/{nom}"
    for source, cible in copies.items():
        if not pathlib.Path(cible).exists():
            sys.exit(f"Fichier vert introuvable : {cible}")
        shutil.copyfile(rouges / source, cible)
    print(f"{len(copies)} icônes et images rouges copiées")

    # Vert DSS #1F7A2E (accent, boutons, dégradés) et #2E9E44 (ID) deviennent le rouge #C0392B
    # de DSS Gestion (contraste 5,4 sur blanc). Les transparences 77 et AA sont gardées.
    couleurs = {"1F7A2E": "C0392B", "2E9E44": "C0392B"}
    total = 0
    for fichier in pathlib.Path("flutter/lib").rglob("*.dart"):
        contenu = fichier.read_text(encoding="utf-8")
        nouveau = contenu
        for vert, rouge in couleurs.items():
            nouveau = re.sub(vert, rouge, nouveau, flags=re.IGNORECASE)
        if nouveau != contenu:
            total += sum(len(re.findall(v, contenu, flags=re.IGNORECASE)) for v in couleurs)
            fichier.write_text(nouveau, encoding="utf-8")
            print(f"{fichier} : couleurs passées en rouge")
    if total < 7:
        sys.exit(f"Seulement {total} couleurs vertes trouvées, 7 attendues : vérifier personnaliser.py")
