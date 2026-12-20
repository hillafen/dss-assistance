//! DSS : mise à jour de DSS-Assistance et de DSS-Technicien (jamais de RustDesk officiel).
//!
//! Chaque version publiée sur GitHub (étiquette « dss-vX.Y.Z ») contient une fiche
//! `dss-maj.json` et sa signature `dss-maj.json.sig` (ed25519, en base64). Le programme
//! ne croit la fiche que si elle est signée par la clé dont la partie publique est
//! compilée ici (`res/dss/cle-maj-publique.txt`). La fiche donne, pour le client et chaque
//! format (msi, exe), le nom, la taille et l'empreinte SHA-256 du fichier : un fichier
//! téléchargé qui ne correspond pas est refusé. DSS-Technicien n'est jamais publié.
//!
//! - Programme installé par le MSI : le MSI est téléchargé, vérifié puis installé
//!   avec la seule barre de progression (Windows demande l'autorisation).
//! - Programme installé depuis l'exe : l'exe est téléchargé, vérifié et lancé en mise à jour.
//! - Version portable (non installée) : on propose seulement d'ouvrir la page de téléchargement.
//! - DSS-Technicien : on signale la nouvelle version et on ouvre la page des versions GitHub,
//!   où son brouillon privé n'est visible qu'après connexion ; aucune installation automatique.
//! - Jamais pendant une session d'assistance.

#![cfg_attr(not(any(windows, target_os = "linux")), allow(dead_code))]

use hbb_common::{
    anyhow::{anyhow, Context},
    base64::{engine::general_purpose::STANDARD, Engine as _},
    bail, log,
    sodiumoxide::crypto::sign::{verify_detached, PublicKey, Signature},
    ResultType,
};
use serde_derive::Deserialize;
use std::collections::HashMap;

/// Version DSS du programme (indépendante de la version de RustDesk).
const VERSION_DSS: &str = include_str!("../res/dss/version.txt");
/// Clé publique de signature des mises à jour (32 octets en base64). Vide : mises à jour désactivées.
const CLE_PUBLIQUE: &str = include_str!("../res/dss/cle-maj-publique.txt");
/// Préfixe signé avec la fiche, pour qu'une signature faite pour autre chose ne puisse pas servir ici.
pub const CONTEXTE: &[u8] = b"DSS-Assistance mise a jour v1\n";
const APP: &str = "dss-assistance";
const SCHEMA: u32 = 1;
const DEPOT: &str = "https://github.com/hillafen/dss-assistance/releases";
const PAGE: &str = "https://dss-informatique.fr/";
const FICHE_MAX: u64 = 64 * 1024;
const SIGNATURE_MAX: u64 = 1024;
const FICHIER_MAX: u64 = 400 * 1024 * 1024;

pub fn version() -> &'static str {
    VERSION_DSS.trim()
}

#[derive(Deserialize)]
struct Fiche {
    schema: u32,
    app: String,
    version: String,
    etiquette: String,
    page: String,
    fichiers: HashMap<String, HashMap<String, Fichier>>,
}

#[derive(Deserialize, Clone, Debug, PartialEq)]
pub struct Fichier {
    pub nom: String,
    pub taille: u64,
    pub sha256: String,
}

#[derive(Clone, Debug, PartialEq)]
pub struct MajDispo {
    pub version: String,
    pub page: String,
    /// Fichier à installer (absent pour la version portable).
    pub fichier: Option<Fichier>,
    pub url: Option<String>,
}

/// « 1.2.3 » → [1, 2, 3]. Exactement trois nombres, chiffres seulement.
fn numeros(v: &str) -> Option<[u64; 3]> {
    let mut n = [0u64; 3];
    let mut parties = v.split('.');
    for x in n.iter_mut() {
        let p = parties.next()?;
        if p.is_empty() || p.len() > 9 || !p.bytes().all(|c| c.is_ascii_digit()) {
            return None;
        }
        *x = p.parse().ok()?;
    }
    if parties.next().is_some() {
        return None;
    }
    Some(n)
}

/// Vrai si `nouvelle` est strictement plus récente que `actuelle`.
pub fn plus_recente(nouvelle: &str, actuelle: &str) -> bool {
    match (numeros(nouvelle), numeros(actuelle)) {
        (Some(a), Some(b)) => a > b,
        _ => false,
    }
}

/// Nom de fichier simple : lettres, chiffres, « - », « _ », « . », sans chemin.
fn nom_simple(nom: &str) -> bool {
    !nom.is_empty()
        && nom.len() <= 100
        && !nom.starts_with('.')
        && !nom.contains("..")
        && nom
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, b'-' | b'_' | b'.'))
}

fn sha256_valide(s: &str) -> bool {
    s.len() == 64 && s.bytes().all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
}

pub fn cle_publique(texte: &str) -> Option<PublicKey> {
    let texte = texte.trim();
    if texte.is_empty() {
        return None;
    }
    let octets = STANDARD.decode(texte).ok()?;
    PublicKey::from_slice(&octets)
}

fn signature(texte: &[u8]) -> ResultType<Signature> {
    let texte = std::str::from_utf8(texte)
        .context("signature illisible")?
        .trim();
    let octets = STANDARD.decode(texte).context("signature : base64 invalide")?;
    if octets.len() != 64 {
        bail!("signature : longueur invalide");
    }
    let mut s = [0u8; 64];
    s.copy_from_slice(&octets);
    Signature::from_bytes(&s).map_err(|_| anyhow!("signature invalide"))
}

/// Vérifie la fiche signée et dit s'il y a une version plus récente que `actuelle`.
/// `format` : "msi", "exe", ou None (version portable : seule la page est utile).
pub fn lire_fiche(
    fiche: &[u8],
    sig: &[u8],
    cle: &PublicKey,
    actuelle: &str,
    variante: &str,
    format: Option<&str>,
) -> ResultType<Option<MajDispo>> {
    let sig = signature(sig)?;
    hbb_common::sodiumoxide::init().map_err(|_| anyhow!("sodiumoxide indisponible"))?;
    let mut message = Vec::with_capacity(CONTEXTE.len() + fiche.len());
    message.extend_from_slice(CONTEXTE);
    message.extend_from_slice(fiche);
    if !verify_detached(&sig, &message, cle) {
        bail!("fiche de mise à jour : signature refusée");
    }
    let f: Fiche = serde_json::from_slice(fiche).context("fiche de mise à jour illisible")?;
    if f.schema != SCHEMA || f.app != APP {
        bail!("fiche de mise à jour : format ou application inattendus");
    }
    if numeros(&f.version).is_none() || f.etiquette != format!("dss-v{}", f.version) {
        bail!("fiche de mise à jour : version ou étiquette invalide");
    }
    if !f.page.starts_with(PAGE)
        || f.page.len() > 200
        || f.page.chars().any(|c| c.is_whitespace() || c.is_control())
    {
        bail!("fiche de mise à jour : page de téléchargement refusée");
    }
    if !plus_recente(&f.version, actuelle) {
        return Ok(None);
    }
    let (fichier, url) = match format {
        None => (None, None),
        Some(format) => {
            let x = f
                .fichiers
                .get(variante)
                .and_then(|m| m.get(format))
                .ok_or_else(|| anyhow!("fiche de mise à jour : pas de fichier {variante}/{format}"))?
                .clone();
            if !nom_simple(&x.nom)
                || !x.nom.ends_with(&format!(".{format}"))
                || x.taille == 0
                || x.taille > FICHIER_MAX
                || !sha256_valide(&x.sha256)
            {
                bail!("fiche de mise à jour : fichier {variante}/{format} invalide");
            }
            let url = format!("{DEPOT}/download/{}/{}", f.etiquette, x.nom);
            (Some(x), Some(url))
        }
    };
    Ok(Some(MajDispo {
        version: f.version,
        page: f.page,
        fichier,
        url,
    }))
}

// ---------------------------------------------------------------------------
// Windows : recherche, téléchargement et installation. Linux : recherche et annonce seules
// (la page de téléchargement est ouverte ; installation automatique prévue en V2).
// ---------------------------------------------------------------------------

/// Page où récupérer DSS-Technicien : ses fichiers ne sont jamais publiés, ils sont dans un
/// brouillon de version GitHub, visible seulement du propriétaire du dépôt une fois connecté.
pub const PAGE_TECHNICIEN: &str = "https://github.com/hillafen/dss-assistance/releases";

/// "technicien" (pas d'installation automatique : rien n'est publié pour lui),
/// "msi" (installé par le MSI), "exe" (installé depuis l'exe) ou "portable".
#[cfg(windows)]
fn mode() -> &'static str {
    if crate::dss::variante() == "technicien" {
        "technicien"
    } else if !crate::platform::is_installed() {
        "portable"
    } else if crate::platform::is_msi_installed().unwrap_or(false) {
        "msi"
    } else {
        "exe"
    }
}

/// Linux : "technicien" ou "linux" ; dans les deux cas on annonce seulement.
#[cfg(target_os = "linux")]
fn mode() -> &'static str {
    if crate::dss::variante() == "technicien" {
        "technicien"
    } else {
        "linux"
    }
}

#[cfg(any(windows, target_os = "linux"))]
fn telecharger_petit(url: &str, max: u64) -> ResultType<Vec<u8>> {
    use std::io::Read;
    let client = crate::hbbs_http::create_http_client_with_url_strict(url)?;
    let reponse = client
        .get(url)
        .timeout(std::time::Duration::from_secs(30))
        .send()?;
    if !reponse.status().is_success() {
        bail!("{url} : {}", reponse.status());
    }
    let mut octets = Vec::new();
    reponse.take(max + 1).read_to_end(&mut octets)?;
    if octets.len() as u64 > max {
        bail!("{url} : réponse trop grande");
    }
    Ok(octets)
}

#[cfg(any(windows, target_os = "linux"))]
fn chercher() -> ResultType<Option<MajDispo>> {
    let Some(cle) = cle_publique(CLE_PUBLIQUE) else {
        log::info!("DSS : pas de clé de mise à jour compilée, recherche désactivée");
        return Ok(None);
    };
    let base = format!("{DEPOT}/latest/download/dss-maj.json");
    let fiche = telecharger_petit(&base, FICHE_MAX)?;
    let sig = telecharger_petit(&format!("{base}.sig"), SIGNATURE_MAX)?;
    let format = match mode() {
        "portable" | "technicien" | "linux" => None,
        m => Some(m),
    };
    lire_fiche(&fiche, &sig, &cle, version(), crate::dss::variante(), format)
}

/// Linux : on n'annonce rien pendant une session ouverte dans cette interface.
#[cfg(target_os = "linux")]
fn session_en_cours() -> bool {
    #[cfg(feature = "flutter")]
    if crate::flutter::sessions::nombre_de_sessions() > 0 {
        return true;
    }
    false
}

/// Une session d'assistance est-elle en cours (entrante ou sortante) ?
/// Service injoignable : aucune session entrante n'est possible. Autre doute : on répond
/// oui, la mise à jour attendra.
#[cfg(windows)]
fn session_en_cours() -> bool {
    #[cfg(feature = "flutter")]
    if crate::flutter::sessions::nombre_de_sessions() > 0 {
        return true;
    }
    if mode() != "msi" && mode() != "exe" {
        return false;
    }
    let reponse = hbb_common::tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .map_err(|e| anyhow!(e))
        .and_then(|rt| {
            rt.block_on(async {
                let Ok(mut c) = crate::ipc::connect(1000, "").await else {
                    return Ok::<usize, hbb_common::anyhow::Error>(0);
                };
                c.send(&crate::ipc::Data::ControlledSessionCount(0)).await?;
                for _ in 0..5 {
                    if let Some(crate::ipc::Data::ControlledSessionCount(n)) =
                        c.next_timeout(1000).await?
                    {
                        return Ok(n);
                    }
                }
                bail!("pas de réponse du service")
            })
        });
    match reponse {
        Ok(n) => n > 0,
        Err(e) => {
            log::warn!("DSS : sessions en cours inconnues ({e}), mise à jour reportée");
            true
        }
    }
}

/// Pour l'interface : `{}` s'il n'y a rien, `{"occupe":true}` pendant une session,
/// sinon `{"version","actuelle","page","mode"}`.
pub fn verifier_json() -> String {
    #[cfg(any(windows, target_os = "linux"))]
    {
        if session_en_cours() {
            return r#"{"occupe":true}"#.to_owned();
        }
        match chercher() {
            Ok(Some(m)) => {
                let page = if mode() == "technicien" {
                    PAGE_TECHNICIEN.to_owned()
                } else {
                    m.page
                };
                return serde_json::json!({
                    "version": m.version,
                    "actuelle": version(),
                    "page": page,
                    "mode": mode(),
                })
                .to_string()
            }
            Ok(None) => {}
            Err(e) => log::warn!("DSS : recherche de mise à jour : {e:#}"),
        }
    }
    "{}".to_owned()
}

/// Télécharge, vérifie et installe la nouvelle version.
/// Renvoie "ok", "occupe" (session en cours), "rien" ou "erreur:<détail>".
pub fn installer() -> String {
    #[cfg(windows)]
    {
        if session_en_cours() {
            return "occupe".to_owned();
        }
        match installer_() {
            Ok(true) => return "ok".to_owned(),
            Ok(false) => {}
            Err(e) => {
                log::error!("DSS : mise à jour : {e:#}");
                return format!("erreur:{e}");
            }
        }
    }
    "rien".to_owned()
}

#[cfg(windows)]
fn installer_() -> ResultType<bool> {
    use sha2::{Digest, Sha256};
    use std::io::{Read, Write};

    // On relit la fiche signée ici : rien de ce qui vient de l'interface n'est cru.
    let Some(maj) = chercher()? else {
        return Ok(false);
    };
    let (Some(fichier), Some(url)) = (maj.fichier, maj.url) else {
        return Ok(false);
    };
    let dossier = std::env::temp_dir().join("dss-maj");
    std::fs::create_dir_all(&dossier)?;
    let chemin = dossier.join(&fichier.nom);
    let client = crate::hbbs_http::create_http_client_with_url_strict(&url)?;
    let reponse = client
        .get(&url)
        .timeout(std::time::Duration::from_secs(30 * 60))
        .send()?;
    if !reponse.status().is_success() {
        bail!("téléchargement : {}", reponse.status());
    }
    let mut lecteur = reponse.take(fichier.taille + 1);
    let mut sortie = std::fs::File::create(&chemin)?;
    let mut empreinte = Sha256::new();
    let mut total = 0u64;
    let mut tampon = vec![0u8; 64 * 1024];
    loop {
        let n = lecteur.read(&mut tampon)?;
        if n == 0 {
            break;
        }
        total += n as u64;
        empreinte.update(&tampon[..n]);
        sortie.write_all(&tampon[..n])?;
    }
    sortie.flush()?;
    drop(sortie);
    let sha = format!("{:x}", empreinte.finalize());
    if total != fichier.taille || sha != fichier.sha256 {
        let _ = std::fs::remove_file(&chemin);
        bail!("fichier téléchargé différent de la fiche signée");
    }
    let p = chemin.to_string_lossy().to_string();
    let resultat = if fichier.nom.ends_with(".msi") {
        crate::platform::install_verified_msi_dss(&p, &fichier.sha256)
    } else {
        crate::platform::update_to_verified(&p, &fichier.sha256, fichier.taille)
    };
    let _ = std::fs::remove_file(&chemin);
    resultat?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;
    use hbb_common::sodiumoxide::crypto::sign;

    fn signer(fiche: &str, sk: &sign::SecretKey) -> String {
        let mut m = CONTEXTE.to_vec();
        m.extend_from_slice(fiche.as_bytes());
        STANDARD.encode(sign::sign_detached(&m, sk).to_bytes())
    }

    fn fiche(version: &str) -> String {
        let sha = "a".repeat(64);
        format!(
            r#"{{"schema":1,"app":"dss-assistance","version":"{version}","etiquette":"dss-v{version}",
"page":"https://dss-informatique.fr/assistance/","publie_le":"2026-12-19",
"fichiers":{{"client":{{"msi":{{"nom":"dss-assistance-{version}-x86_64.msi","taille":1000,"sha256":"{sha}"}},
"exe":{{"nom":"dss-assistance-{version}-x86_64.exe","taille":900,"sha256":"{sha}"}}}},
"technicien":{{"msi":{{"nom":"dss-technicien-{version}-x86_64.msi","taille":1000,"sha256":"{sha}"}}}}}}}}"#
        )
    }

    #[test]
    fn versions() {
        assert!(plus_recente("1.0.1", "1.0.0"));
        assert!(plus_recente("1.10.0", "1.9.9"));
        assert!(plus_recente("2.0.0", "1.99.99"));
        assert!(!plus_recente("1.0.0", "1.0.0"));
        assert!(!plus_recente("0.9.9", "1.0.0"));
        assert!(!plus_recente("1.0", "0.1.0"));
        assert!(!plus_recente("1.0.0.1", "0.1.0"));
        assert!(!plus_recente("1.0.x", "0.1.0"));
        assert!(!plus_recente("+1.0.0", "0.1.0"));
        assert!(numeros(version()).is_some(), "res/dss/version.txt : {}", version());
    }

    #[test]
    fn fiche_signee() {
        let (pk, sk) = sign::gen_keypair();
        let cle = cle_publique(&STANDARD.encode(pk.0)).unwrap();
        let f = fiche("1.0.1");
        let s = signer(&f, &sk);

        let m = lire_fiche(f.as_bytes(), s.as_bytes(), &cle, "1.0.0", "client", Some("msi"))
            .unwrap()
            .unwrap();
        assert_eq!(m.version, "1.0.1");
        assert_eq!(
            m.url.as_deref(),
            Some("https://github.com/hillafen/dss-assistance/releases/download/dss-v1.0.1/dss-assistance-1.0.1-x86_64.msi")
        );
        assert_eq!(m.fichier.unwrap().taille, 1000);

        // Portable : seulement la page.
        let m = lire_fiche(f.as_bytes(), s.as_bytes(), &cle, "1.0.0", "client", None)
            .unwrap()
            .unwrap();
        assert!(m.fichier.is_none() && m.url.is_none());
        assert_eq!(m.page, "https://dss-informatique.fr/assistance/");

        // Déjà à jour, ou plus récent : rien.
        assert!(lire_fiche(f.as_bytes(), s.as_bytes(), &cle, "1.0.1", "client", Some("msi"))
            .unwrap()
            .is_none());
        assert!(lire_fiche(f.as_bytes(), s.as_bytes(), &cle, "1.2.0", "client", Some("msi"))
            .unwrap()
            .is_none());

        // Fichier absent de la fiche.
        assert!(lire_fiche(f.as_bytes(), s.as_bytes(), &cle, "1.0.0", "technicien", Some("exe")).is_err());
    }

    #[test]
    fn fiche_refusee() {
        let (pk, sk) = sign::gen_keypair();
        let cle = cle_publique(&STANDARD.encode(pk.0)).unwrap();
        let f = fiche("1.0.1");
        let s = signer(&f, &sk);

        // Fiche modifiée après signature.
        let modifiee = f.replace("1000", "1001");
        assert!(lire_fiche(modifiee.as_bytes(), s.as_bytes(), &cle, "1.0.0", "client", Some("msi")).is_err());

        // Autre clé.
        let (_, autre) = sign::gen_keypair();
        let s2 = signer(&f, &autre);
        assert!(lire_fiche(f.as_bytes(), s2.as_bytes(), &cle, "1.0.0", "client", Some("msi")).is_err());

        // Signature sans le contexte.
        let brute = STANDARD.encode(sign::sign_detached(f.as_bytes(), &sk).to_bytes());
        assert!(lire_fiche(f.as_bytes(), brute.as_bytes(), &cle, "1.0.0", "client", Some("msi")).is_err());

        // Champs dangereux, même bien signés.
        for (avant, apres) in [
            ("https://dss-informatique.fr/assistance/", "https://exemple.com/"),
            ("https://dss-informatique.fr/assistance/", "https://dss-informatique.fr.exemple.com/"),
            ("dss-assistance-1.0.1-x86_64.msi", "../evil.msi"),
            ("dss-assistance-1.0.1-x86_64.msi", "dss-assistance.exe"),
            ("\"etiquette\":\"dss-v1.0.1\"", "\"etiquette\":\"v9\""),
            ("\"app\":\"dss-assistance\"", "\"app\":\"rustdesk\""),
            ("\"schema\":1", "\"schema\":2"),
        ] {
            let g = f.replacen(avant, apres, 1);
            assert_ne!(g, f, "{avant}");
            let sg = signer(&g, &sk);
            assert!(
                lire_fiche(g.as_bytes(), sg.as_bytes(), &cle, "1.0.0", "client", Some("msi")).is_err(),
                "{apres}"
            );
        }
        let g = f.replacen(&"a".repeat(64), &"A".repeat(64), 1);
        let sg = signer(&g, &sk);
        assert!(lire_fiche(g.as_bytes(), sg.as_bytes(), &cle, "1.0.0", "client", Some("msi")).is_err());

        assert!(cle_publique("").is_none());
        assert!(cle_publique("  \n").is_none());
        assert!(cle_publique("AAAA").is_none());
    }
}
