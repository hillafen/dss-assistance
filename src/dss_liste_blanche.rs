//! DSS : liste blanche des PC DSS-Technicien (version client seulement).
//!
//! DSS-Assistance n'accepte que les connexions venant des ID de la liste. La liste est
//! tenue dans DSS Gestion (un PC technicien s'y inscrit, Sébastien le valide). Le
//! processus serveur la relit au démarrage puis toutes les heures, et l'impose dans le
//! réglage « id-whitelist ». Une liste vide ou invalide est ignorée : une liste vide
//! laisserait passer tout le monde. La dernière liste valide est gardée sur le disque.

use hbb_common::{config::Config, log};

/// Adresse publique de la liste (HTTPS vérifié, sans jeton).
pub const ADRESSE: &str = "https://gestion.dss-informatique.com/api/assistance/liste-blanche";
const FICHIER: &str = "dss-liste-blanche.json";
const OPTION: &str = "id-whitelist";
const MAX_IDS: usize = 20;
const MAX_OCTETS: u64 = 16 * 1024;
// Une fois par heure : un nouveau PC technicien validé dans Gestion est accepté vite.
const DELAI_OK: std::time::Duration = std::time::Duration::from_secs(3600);
const DELAI_ERREUR: std::time::Duration = std::time::Duration::from_secs(15 * 60);

/// Liste de départ, inscrite dans le programme : utilisée tant qu'aucune liste n'a été
/// reçue de DSS Gestion. Vide = pas de filtrage (comportement des versions précédentes).
const LISTE_DEPART: &[&str] = &[];

/// Un ID accepté : lettres, chiffres, « - » et « _ », de 6 à 32 caractères.
/// Aucun joker (« * », « ? ») : il ouvrirait la liste à tout le monde.
fn id_valide(id: &str) -> bool {
    (6..=32).contains(&id.len())
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// Lit une réponse de DSS Gestion : `{"format":1,"genere":"…","ids":[…]}`.
/// Renvoie la liste seulement si elle est utilisable (non vide, au plus 20 ID, tous valides).
pub fn lire_liste(texte: &str) -> Option<Vec<String>> {
    let v: serde_json::Value = serde_json::from_str(texte).ok()?;
    if v.get("format")?.as_u64()? != 1 {
        return None;
    }
    let ids = v.get("ids")?.as_array()?;
    if ids.is_empty() || ids.len() > MAX_IDS {
        return None;
    }
    let mut liste = Vec::with_capacity(ids.len());
    for id in ids {
        let id = id.as_str()?;
        if !id_valide(id) {
            return None;
        }
        if !liste.iter().any(|x: &String| x == id) {
            liste.push(id.to_owned());
        }
    }
    Some(liste)
}

fn imposer(liste: &[String]) {
    hbb_common::config::OVERWRITE_SETTINGS
        .write()
        .unwrap()
        .insert(OPTION.to_owned(), liste.join(","));
}

fn lire_cache() -> Option<Vec<String>> {
    let texte = std::fs::read_to_string(Config::path(FICHIER)).ok()?;
    lire_liste(&texte)
}

fn ecrire_cache(texte: &str) {
    let chemin = Config::path(FICHIER);
    let provisoire = chemin.with_extension("json.partiel");
    if std::fs::write(&provisoire, texte).is_ok() {
        if let Err(e) = std::fs::rename(&provisoire, &chemin) {
            log::warn!("DSS liste blanche : copie locale non enregistrée : {e}");
            let _ = std::fs::remove_file(&provisoire);
        }
    }
}

/// Appelé par `dss::appliquer()` dans chaque processus de la version client :
/// impose la dernière liste reçue, sinon la liste de départ.
pub fn appliquer_au_demarrage() {
    let liste = lire_cache().unwrap_or_else(|| {
        LISTE_DEPART.iter().map(|s| s.to_string()).collect::<Vec<_>>()
    });
    imposer(&liste);
}

#[cfg(any(windows, target_os = "linux"))]
fn telecharger() -> hbb_common::ResultType<String> {
    use std::io::Read;
    let client = crate::hbbs_http::create_http_client_with_url_strict(ADRESSE)?;
    let reponse = client
        .get(ADRESSE)
        .timeout(std::time::Duration::from_secs(30))
        .send()?;
    if !reponse.status().is_success() {
        hbb_common::bail!("{}", reponse.status());
    }
    let mut octets = Vec::new();
    reponse.take(MAX_OCTETS + 1).read_to_end(&mut octets)?;
    if octets.len() as u64 > MAX_OCTETS {
        hbb_common::bail!("réponse trop grande");
    }
    Ok(String::from_utf8(octets)?)
}

/// Une mise à jour : `true` si une liste valide a été reçue et appliquée.
#[cfg(any(windows, target_os = "linux"))]
fn rafraichir() -> bool {
    match telecharger() {
        Ok(texte) => match lire_liste(&texte) {
            Some(liste) => {
                imposer(&liste);
                ecrire_cache(&texte);
                log::info!("DSS liste blanche : {} PC technicien", liste.len());
                true
            }
            None => {
                log::warn!("DSS liste blanche : liste vide ou invalide, ignorée");
                // Réponse lue sans erreur : inutile de réessayer dans l'heure.
                true
            }
        },
        Err(e) => {
            log::warn!("DSS liste blanche : DSS Gestion injoignable : {e}");
            false
        }
    }
}

/// Lancé une fois dans le processus serveur de la version client.
pub fn demarrer() {
    if crate::dss::est_technicien() {
        return;
    }
    #[cfg(any(windows, target_os = "linux"))]
    {
        use std::sync::Once;
        static UNE_FOIS: Once = Once::new();
        UNE_FOIS.call_once(|| {
            let _ = std::thread::Builder::new()
                .name("dss-liste-blanche".into())
                .spawn(|| loop {
                    let delai = if rafraichir() { DELAI_OK } else { DELAI_ERREUR };
                    std::thread::sleep(delai);
                });
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn listes() {
        assert_eq!(
            lire_liste(r#"{"format":1,"genere":"2026-12-21T10:00:00Z","ids":["123456789","dss-tech-01"]}"#),
            Some(vec!["123456789".to_owned(), "dss-tech-01".to_owned()])
        );
        // Doublons retirés.
        assert_eq!(
            lire_liste(r#"{"format":1,"ids":["123456789","123456789"]}"#),
            Some(vec!["123456789".to_owned()])
        );
    }

    #[test]
    fn listes_refusees() {
        for t in [
            r#"{"format":1,"ids":[]}"#,
            r#"{"format":1,"ids":["*"]}"#,
            r#"{"format":1,"ids":["123456789","dss-tech*"]}"#,
            r#"{"format":1,"ids":["12345?789"]}"#,
            r#"{"format":1,"ids":["123456789@serveur"]}"#,
            r#"{"format":1,"ids":["12345"]}"#,
            r#"{"format":1,"ids":["123 456 789"]}"#,
            r#"{"format":1,"ids":[123456789]}"#,
            r#"{"format":2,"ids":["123456789"]}"#,
            r#"{"ids":["123456789"]}"#,
            r#"<html>erreur</html>"#,
            "",
        ] {
            assert_eq!(lire_liste(t), None, "{t}");
        }
        let trop: Vec<String> = (0..21).map(|i| format!("\"{:09}\"", 100000000 + i)).collect();
        assert_eq!(lire_liste(&format!(r#"{{"format":1,"ids":[{}]}}"#, trop.join(","))), None);
    }
}
