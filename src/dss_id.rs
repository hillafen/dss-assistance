//! Identifiant (ID) DSS : trois corrections de la version 1.0.6.
//!
//! 1. DSS-Technicien a son propre ID. L'ID automatique de RustDesk est calculé à partir de
//!    l'adresse MAC : sur un PC qui a les deux programmes, DSS-Assistance et DSS-Technicien
//!    obtenaient le même ID avec deux clés différentes. Le serveur gardait la clé de l'un ou
//!    de l'autre, d'où des connexions « non chiffrées », voire arrivant sur le mauvais
//!    programme. Au démarrage du service, si DSS-Technicien a encore l'ID calculé depuis
//!    l'adresse MAC, il prend un ID aléatoire à 10 chiffres (une seule fois).
//! 2. La clé publique est renvoyée au serveur à chaque démarrage du service, pour corriger
//!    une clé erronée restée sur le serveur (cas du point 1).
//! 3. « Modifier l'ID » fonctionne avec le serveur gratuit. Celui-ci refuse de renommer un
//!    ID (réponse NOT_SUPPORT), mais il accepte l'inscription d'un ID nouveau. Le service
//!    prend donc le nouvel ID et s'inscrit avec. Si l'ID appartient déjà à un autre PC
//!    (UUID_MISMATCH) ou si le serveur ne répond pas, il reprend l'ancien ID.
//!
//! Tout se passe dans le processus du service, seul à écrire l'ID. L'interface passe par
//! l'IPC : « dss-changer-id » pour demander, « dss-etat-changement-id » pour suivre.

use hbb_common::{config::Config, log, rand::Rng};
use std::sync::Mutex;
use std::time::{Duration, Instant};

/// Délai laissé au serveur pour accepter le nouvel ID.
const DELAI_INSCRIPTION: Duration = Duration::from_secs(20);

#[derive(Clone, Copy, PartialEq, Debug)]
enum Etat {
    EnCours,
    Ok,
    Pris,
    Delai,
}

impl Etat {
    fn texte(self) -> &'static str {
        match self {
            Etat::EnCours => "en-cours",
            Etat::Ok => "ok",
            Etat::Pris => "pris",
            Etat::Delai => "delai",
        }
    }
}

struct Changement {
    ancien: String,
    nouveau: String,
    debut: Instant,
    etat: Etat,
}

static CHANGEMENT: Mutex<Option<Changement>> = Mutex::new(None);

/// ID calculé depuis l'adresse MAC, comme le fait RustDesk (Config::get_auto_id).
fn id_depuis_mac() -> Option<String> {
    let ma = hbb_common::mac_address::get_mac_address().ok()??;
    let mut id = 0u32;
    for x in &ma.bytes()[2..] {
        id = (id << 8) | (*x as u32);
    }
    id &= 0x1FFFFFFF;
    Some(id.to_string())
}

fn id_aleatoire() -> String {
    hbb_common::rand::thread_rng()
        .gen_range(1_000_000_000u32..2_000_000_000u32)
        .to_string()
}

/// À appeler dans le service, juste avant l'inscription auprès du serveur.
pub fn preparer_au_demarrage() {
    let id = Config::get_id();
    if crate::dss::est_technicien() && !id.is_empty() && id_depuis_mac().as_deref() == Some(&id)
    {
        let nouveau = id_aleatoire();
        log::info!(
            "DSS : DSS-Technicien quitte l'ID calculé depuis l'adresse MAC ({}) pour {}",
            id,
            nouveau
        );
        Config::set_id(&nouveau);
    }
    // Renvoi de la clé publique au serveur à chaque démarrage.
    Config::set_key_confirmed(false);
}

/// Demande de changement d'ID (venue de l'interface par l'IPC).
pub fn demarrer_changement(nouveau: &str) -> bool {
    let nouveau = nouveau.trim();
    if !hbb_common::is_valid_custom_id(nouveau) {
        log::warn!("DSS : changement d'ID refusé, format invalide");
        return false;
    }
    let ancien = Config::get_id();
    let mut c = CHANGEMENT.lock().unwrap();
    if let Some(en_cours) = c.as_ref() {
        if en_cours.etat == Etat::EnCours && en_cours.debut.elapsed() < DELAI_INSCRIPTION {
            log::warn!("DSS : changement d'ID déjà en cours");
            return false;
        }
    }
    if ancien == nouveau {
        *c = Some(Changement {
            ancien: ancien.clone(),
            nouveau: nouveau.to_owned(),
            debut: Instant::now(),
            etat: Etat::Ok,
        });
        return true;
    }
    log::info!("DSS : changement d'ID de {} vers {}", ancien, nouveau);
    *c = Some(Changement {
        ancien,
        nouveau: nouveau.to_owned(),
        debut: Instant::now(),
        etat: Etat::EnCours,
    });
    drop(c);
    Config::set_key_confirmed(false);
    Config::set_id(nouveau);
    crate::rendezvous_mediator::RendezvousMediator::restart();
    true
}

/// Le serveur a accepté la clé (RegisterPkResponse OK).
pub fn sur_inscription_acceptee() {
    let mut c = CHANGEMENT.lock().unwrap();
    if let Some(ch) = c.as_mut() {
        if ch.etat == Etat::EnCours && Config::get_id() == ch.nouveau {
            log::info!("DSS : nouvel ID {} accepté par le serveur", ch.nouveau);
            ch.etat = Etat::Ok;
        }
    }
}

/// Le serveur refuse : l'ID appartient à un autre PC (UUID_MISMATCH).
/// Renvoie true si c'était le nouvel ID choisi : l'ancien ID est alors repris, et RustDesk
/// ne doit pas tirer un ID au hasard à la place.
pub fn sur_id_deja_pris() -> bool {
    let mut c = CHANGEMENT.lock().unwrap();
    if let Some(ch) = c.as_mut() {
        if ch.etat == Etat::EnCours && Config::get_id() == ch.nouveau {
            log::warn!(
                "DSS : l'ID {} appartient déjà à un autre PC, retour à {}",
                ch.nouveau,
                ch.ancien
            );
            ch.etat = Etat::Pris;
            Config::set_key_confirmed(false);
            Config::set_id(&ch.ancien);
            return true;
        }
    }
    false
}

/// État du dernier changement : "", "en-cours", "ok", "pris" ou "delai".
/// Sans réponse du serveur dans le délai, l'ancien ID est repris.
pub fn etat() -> String {
    let mut c = CHANGEMENT.lock().unwrap();
    let Some(ch) = c.as_mut() else {
        return String::new();
    };
    if ch.etat == Etat::EnCours && ch.debut.elapsed() >= DELAI_INSCRIPTION {
        log::warn!(
            "DSS : pas de réponse du serveur pour l'ID {}, retour à {}",
            ch.nouveau,
            ch.ancien
        );
        ch.etat = Etat::Delai;
        if Config::get_id() == ch.nouveau {
            Config::set_key_confirmed(false);
            Config::set_id(&ch.ancien);
            drop(c);
            crate::rendezvous_mediator::RendezvousMediator::restart();
            return Etat::Delai.texte().to_owned();
        }
    }
    ch.etat.texte().to_owned()
}

/// Côté interface : changement d'ID quand le serveur refuse le renommage (serveur gratuit).
/// Renvoie le même genre de résultat que change_id_shared_ : "" si c'est fait.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub async fn changer_par_le_service(nouveau: &str) -> &'static str {
    if crate::ipc::set_config_async("dss-changer-id", nouveau.to_owned())
        .await
        .is_err()
    {
        return "Failed to connect to rendezvous server";
    }
    // Le service répond en moins de DELAI_INSCRIPTION ; marge de quelques secondes.
    // Première lecture après une seconde : le service a alors remplacé l'état précédent.
    let fin = Instant::now() + DELAI_INSCRIPTION + Duration::from_secs(5);
    hbb_common::sleep(1.0).await;
    while Instant::now() < fin {
        let etat = crate::ipc::get_config_dss("dss-etat-changement-id")
            .await
            .ok()
            .flatten()
            .unwrap_or_default();
        match etat.as_str() {
            "ok" => {
                let id = crate::ipc::get_config_dss("id").await.ok().flatten();
                if id.as_deref() == Some(nouveau) {
                    return "";
                }
            }
            "pris" => return "Not available",
            "delai" => return "Failed to connect to rendezvous server",
            _ => {}
        }
        hbb_common::sleep(0.5).await;
    }
    "Failed to connect to rendezvous server"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn id_aleatoire_a_10_chiffres() {
        for _ in 0..100 {
            let id = id_aleatoire();
            assert_eq!(id.len(), 10);
            assert!(id.chars().all(|c| c.is_ascii_digit()));
        }
    }

    #[test]
    fn textes_des_etats() {
        assert_eq!(Etat::EnCours.texte(), "en-cours");
        assert_eq!(Etat::Ok.texte(), "ok");
        assert_eq!(Etat::Pris.texte(), "pris");
        assert_eq!(Etat::Delai.texte(), "delai");
    }
}
