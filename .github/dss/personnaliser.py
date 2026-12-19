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
    for chemin in ["flutter/windows/runner/Runner.rc", ".github/dss/msi/Package.fr-fr.wxl"]:
        fichier = pathlib.Path(chemin)
        contenu = fichier.read_text(encoding="utf-8")
        if NOM_CLIENT not in contenu:
            sys.exit(f"{NOM_CLIENT} introuvable dans {chemin}")
        fichier.write_text(contenu.replace(NOM_CLIENT, NOM), encoding="utf-8")
        print(f"{chemin} : {NOM_CLIENT} remplacé par {NOM}")
