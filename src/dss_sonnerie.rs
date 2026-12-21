//! DSS : sonnerie chez la personne aidée quand le technicien lance un appel vocal.
//!
//! Le RustDesk d'origine affiche seulement « Accepter / Refuser », sans aucun son. Sous Windows,
//! on joue la sonnerie d'appel du système (« Notification.Looping.Call ») en boucle jusqu'à la
//! réponse, la fin de l'appel ou la fin de la séance, et au plus 30 secondes.
//! Ailleurs, rien ne change.
#![cfg_attr(not(windows), allow(dead_code))]

use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

/// Numéro de la sonnerie en cours : chaque arrêt l'incrémente, ce qui annule le minuteur.
static GENERATION: AtomicU64 = AtomicU64::new(0);
const DUREE_MAX: Duration = Duration::from_secs(30);

#[cfg(windows)]
fn jouer(alias: Option<&str>, boucle: bool) -> bool {
    use winapi::um::playsoundapi::{
        PlaySoundW, SND_ALIAS, SND_ASYNC, SND_LOOP, SND_NODEFAULT,
    };
    let texte: Option<Vec<u16>> = alias.map(|a| a.encode_utf16().chain(Some(0)).collect());
    let pointeur = texte.as_ref().map_or(std::ptr::null(), |t| t.as_ptr());
    let mut options = SND_ASYNC | SND_NODEFAULT;
    if texte.is_some() {
        options |= SND_ALIAS;
    }
    if boucle {
        options |= SND_LOOP;
    }
    // SND_ASYNC : Windows copie le nom avant de rendre la main.
    unsafe { PlaySoundW(pointeur, std::ptr::null_mut(), options) != 0 }
}

#[cfg(not(windows))]
fn jouer(_alias: Option<&str>, _boucle: bool) -> bool {
    false
}

/// Fait sonner jusqu'à `arreter()` ou au plus 30 secondes.
pub fn sonner() {
    let numero = GENERATION.fetch_add(1, Ordering::SeqCst) + 1;
    if !jouer(Some("Notification.Looping.Call"), true) {
        // Thème sonore sans sonnerie d'appel : un seul signal.
        jouer(Some("SystemNotification"), false);
    }
    std::thread::spawn(move || {
        std::thread::sleep(DUREE_MAX);
        if GENERATION.load(Ordering::SeqCst) == numero {
            jouer(None, false);
        }
    });
}

/// Arrête la sonnerie (appel accepté, refusé, terminé ou séance fermée).
pub fn arreter() {
    GENERATION.fetch_add(1, Ordering::SeqCst);
    jouer(None, false);
}
