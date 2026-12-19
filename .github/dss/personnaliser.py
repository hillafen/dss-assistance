"""Personnalisation DSS-Informatique : nom de l'application, serveur et clé publique intégrés au client."""
import pathlib
import sys

SERVEUR = "rustdesk.dss-informatique.com"
CLE = "c5jeyQCcQMtiwS+MuwQjsGPIGYiM7t7J1YBFsTuz+2U="
# Lettres, chiffres et tiret seulement (contrainte RustDesk, voir src/lang.rs).
NOM = "DSS-Assistance"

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
