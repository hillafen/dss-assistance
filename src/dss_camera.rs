//! DSS : « Montrer ma caméra » (version 1.0.6).
//!
//! Pendant une séance, le technicien montre sa webcam au client. Même principe que
//! l'inversion des rôles, mais limité à la caméra :
//! 1. DSS-Technicien demande à son propre service un ticket à usage unique, valable
//!    30 secondes et lié à l'ID du client.
//! 2. Il l'envoie au client par la séance en cours (message DssCameraRequest).
//! 3. DSS-Assistance ouvre seule une fenêtre « caméra » vers le PC du technicien avec ce
//!    ticket. Le technicien n'a pas à cliquer sur Accepter.
//! 4. Le service du technicien n'accepte le ticket que pour une connexion de type caméra :
//!    ni écran, ni clavier, ni souris, ni fichiers.
//!
//! Un client plus ancien que la 1.0.6 ignore le message : il ne se passe rien.

use hbb_common::log;
#[cfg(feature = "flutter")]
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use hbb_common::tokio;
use std::{
    collections::HashMap,
    sync::Mutex,
    time::{Duration, Instant},
};

/// Préfixe de la demande de ticket envoyée au service par l'IPC (suivi de l'ID du client).
pub const PREFIXE_TICKET: &str = "dss-ticket-camera:";
const DUREE_TICKET: Duration = Duration::from_secs(30);

lazy_static::lazy_static! {
    static ref TICKETS: Mutex<HashMap<String, (Instant, uuid::Uuid)>> = Default::default();
}

fn id_valide(id: &str) -> bool {
    (6..=32).contains(&id.len())
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// Service du technicien : nouveau ticket pour l'ID du client. Refusé dans DSS-Assistance,
/// qui ne montre jamais sa caméra de cette façon.
pub fn creer_ticket(id_client: &str) -> Option<String> {
    if !crate::dss::est_technicien() || !id_valide(id_client) {
        return None;
    }
    let ticket = uuid::Uuid::new_v4();
    let mut tickets = TICKETS.lock().unwrap();
    tickets.retain(|_, (debut, _)| debut.elapsed() < DUREE_TICKET);
    tickets.insert(id_client.to_owned(), (Instant::now(), ticket));
    log::info!("DSS : ticket caméra créé pour {}", id_client);
    Some(ticket.to_string())
}

/// Service du technicien : le ticket présenté est-il valable pour cet ID ? Il est retiré
/// dans tous les cas où il correspond : un seul usage.
pub fn consommer_ticket(id_client: &str, ticket: &[u8]) -> bool {
    let Ok(ticket) = uuid::Uuid::from_slice(ticket) else {
        return false;
    };
    let mut tickets = TICKETS.lock().unwrap();
    tickets.retain(|_, (debut, _)| debut.elapsed() < DUREE_TICKET);
    if tickets.get(id_client).map(|(_, t)| *t == ticket) == Some(true) {
        tickets.remove(id_client);
        log::info!("DSS : ticket caméra utilisé par {}", id_client);
        return true;
    }
    false
}

/// Service du client : le technicien (déjà connecté et autorisé) demande à montrer sa caméra.
#[cfg(feature = "flutter")]
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn sur_demande(id_technicien: &str, ticket: &[u8]) {
    let Ok(ticket) = uuid::Uuid::from_slice(ticket) else {
        return;
    };
    if !id_valide(id_technicien) {
        return;
    }
    if crate::server::insert_pending_switch_sides_uuid(id_technicien.to_owned(), ticket) {
        log::info!("DSS : ouverture de la caméra de {}", id_technicien);
        let ticket = ticket.to_string();
        if let Err(e) = crate::run_me(vec![
            "--view-camera",
            id_technicien,
            "--switch_uuid",
            ticket.as_str(),
        ]) {
            log::error!("DSS : fenêtre caméra non ouverte : {}", e);
        }
    }
}

/// Interface du technicien : bouton « Montrer ma caméra ». Renvoie "ok", ou "service"
/// si le service DSS-Technicien n'a pas donné de ticket.
#[cfg(feature = "flutter")]
#[cfg(not(any(target_os = "android", target_os = "ios")))]
#[tokio::main(flavor = "current_thread")]
pub async fn envoyer_demande<T: crate::ui_session_interface::InvokeUiSession>(
    session: &crate::ui_session_interface::Session<T>,
) -> String {
    use crate::client::{Data, Interface};
    use base::message_proto::{DssCameraRequest, Message, Misc};

    let id = session.get_id();
    let demande = format!("{}{}", PREFIXE_TICKET, id);
    let ticket = match crate::ipc::get_config_dss(&demande).await {
        Ok(Some(t)) => t,
        _ => return "service".to_owned(),
    };
    let Ok(ticket) = uuid::Uuid::parse_str(&ticket) else {
        return "service".to_owned();
    };
    let mut misc = Misc::new();
    misc.set_dss_camera_request(DssCameraRequest {
        uuid: bytes::Bytes::from(ticket.as_bytes().to_vec()),
        ..Default::default()
    });
    let mut msg = Message::new();
    msg.set_misc(misc);
    session.send(Data::Message(msg));
    "ok".to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ticket_a_usage_unique_et_lie_a_l_id() {
        // Le test tourne avec la variante compilée : sans DSS_VARIANTE=technicien, pas de
        // ticket ; on remplit alors la table directement.
        let id = "123456789";
        let ticket = uuid::Uuid::new_v4();
        TICKETS
            .lock()
            .unwrap()
            .insert(id.to_owned(), (Instant::now(), ticket));
        assert!(!consommer_ticket("987654321", ticket.as_bytes()));
        assert!(!consommer_ticket(id, uuid::Uuid::new_v4().as_bytes()));
        assert!(consommer_ticket(id, ticket.as_bytes()));
        assert!(!consommer_ticket(id, ticket.as_bytes()));
    }

    #[test]
    fn pas_de_ticket_dans_la_version_client() {
        if !crate::dss::est_technicien() {
            assert!(creer_ticket("123456789").is_none());
        }
    }
}
