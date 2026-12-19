//! Personnalisation DSS-Informatique.
//!
//! - Deux versions du programme, choisies à la compilation (variable DSS_VARIANTE) :
//!   « client » (par défaut), où les réglages inutiles pour un client sont masqués,
//!   et « technicien », où tous les réglages restent visibles.
//! - Les réglages par défaut DSS, communs aux deux versions.
//! - Les bulles d'aide « ? » des réglages : en français, en allemand, ou en anglais
//!   pour toutes les autres langues.

use hbb_common::config;
use serde_json::json;

/// Version compilée : "client" ou "technicien".
pub fn variante() -> &'static str {
    match option_env!("DSS_VARIANTE") {
        Some("technicien") => "technicien",
        _ => "client",
    }
}

#[inline]
pub fn est_technicien() -> bool {
    variante() == "technicien"
}

/// Réglages masqués dans la version client (clé de l'option).
/// Le côté Flutter lit « dss-masquer-<clé> » dans les réglages intégrés.
const MASQUES_CLIENT: &[&str] = &[
    "enable-ipv6-punch",
    "enable-webrtc",
    "enable-port-forward-mux",
    "allow-multi-edge-toolbar-dock",
    "allow-ask-for-note",
    "allow-sync-clipboard-between-sessions",
];

/// Réglages masqués dans les deux versions.
const MASQUES_TOUS: &[&str] = &[
    // La mise à jour automatique installerait RustDesk officiel à la place de DSS-Assistance.
    "allow-auto-update",
];

/// Appelé au démarrage de chaque processus (interface, service, ligne de commande).
pub fn appliquer() {
    // Valeurs par défaut, modifiables par l'utilisateur.
    crate::common::appliquer_reglages_dss(
        json!({
            // Cacher le fond d'écran pendant une prise en main de ce PC.
            "allow-remove-wallpaper": "Y",
            // Bouton de changement d'écran dans la barre d'outils.
            "allow-monitor-switch-main-toolbar": "Y",
            // Enregistrement automatique désactivé (données personnelles).
            "allow-auto-record-incoming": "N",
            "allow-auto-record-outgoing": "N",
        }),
        false,
    );

    // Valeurs imposées, non modifiables.
    let mut imposes = json!({
        "allow-auto-update": "N",
    });
    if !est_technicien() {
        if let Some(m) = imposes.as_object_mut() {
            m.insert("allow-sync-clipboard-between-sessions".into(), json!("N"));
            m.insert("enable-ipv6-punch".into(), json!("N"));
            m.insert("enable-webrtc".into(), json!("N"));
            m.insert("allow-ask-for-note".into(), json!("N"));
        }
    }
    crate::common::appliquer_reglages_dss(imposes, true);

    let mut integres = config::BUILTIN_SETTINGS.write().unwrap();
    integres.insert("dss-variante".to_owned(), variante().to_owned());
    for cle in MASQUES_TOUS {
        integres.insert(format!("dss-masquer-{cle}"), "Y".to_owned());
    }
    if !est_technicien() {
        for cle in MASQUES_CLIENT {
            integres.insert(format!("dss-masquer-{cle}"), "Y".to_owned());
        }
    }
}

/// Texte d'une bulle d'aide DSS (clé « dss-aide:<libellé> »).
/// Français si la langue est le français, allemand si c'est l'allemand, anglais sinon.
pub fn traduction(lang: &str, cle: &str) -> Option<&'static str> {
    let libelle = cle.strip_prefix("dss-aide:")?;
    let (fr, de, en) = aide(libelle)?;
    Some(match lang {
        "fr" => fr,
        "de" => de,
        _ => en,
    })
}

/// (français, allemand, anglais) pour chaque libellé de réglage.
fn aide(libelle: &str) -> Option<(&'static str, &'static str, &'static str)> {
    Some(match libelle {
        // ----- Onglet Général : cartes -----
        "Service" => (
            "Démarre ou arrête le service d'assistance de ce PC. Quand il est arrêté, personne ne peut s'y connecter à distance.",
            "Startet oder stoppt den Fernwartungsdienst dieses PCs. Ist er gestoppt, kann sich niemand aus der Ferne verbinden.",
            "Starts or stops the remote support service on this PC. While it is stopped, nobody can connect to it remotely.",
        ),
        "Theme" => (
            "Couleurs de la fenêtre : claires, sombres, ou les mêmes que Windows.",
            "Farben des Fensters: hell, dunkel oder wie im System eingestellt.",
            "Window colours: light, dark, or the same as your system.",
        ),
        "Language" => (
            "Langue du programme. « Par défaut » suit la langue de l'ordinateur.",
            "Sprache des Programms. „Standard“ übernimmt die Sprache des Computers.",
            "Language of the program. \"Default\" follows the computer's language.",
        ),
        "Hardware Codec" | "Enable hardware codec" => (
            "Utilise la carte graphique pour compresser l'image : moins de charge pour le processeur. À décocher si l'image est noire ou saccadée.",
            "Nutzt die Grafikkarte zum Komprimieren des Bildes und entlastet so den Prozessor. Deaktivieren, wenn das Bild schwarz bleibt oder ruckelt.",
            "Uses the graphics card to compress the picture, which takes load off the processor. Untick it if the picture is black or choppy.",
        ),
        "Audio Input Device" => (
            "Micro ou source sonore utilisé pendant une session.",
            "Mikrofon oder Tonquelle, die während einer Sitzung verwendet wird.",
            "Microphone or sound source used during a session.",
        ),
        "Recording" => (
            "Enregistrement des sessions en vidéo sur ce PC. Les vidéos montrent l'écran : ce sont des données personnelles, à conserver dans un dossier local (pas dans OneDrive).",
            "Aufzeichnung der Sitzungen als Video auf diesem PC. Die Videos zeigen den Bildschirm: Das sind personenbezogene Daten, bitte in einem lokalen Ordner speichern (nicht in OneDrive).",
            "Records sessions as video on this PC. The videos show the screen, so they are personal data: keep them in a local folder, not in a cloud folder.",
        ),
        "Automatically record incoming sessions" => (
            "Enregistre en vidéo chaque prise en main de ce PC. Décoché par défaut, car l'écran peut montrer des données personnelles.",
            "Zeichnet jede Fernsteuerung dieses PCs als Video auf. Standardmäßig aus, da der Bildschirm personenbezogene Daten zeigen kann.",
            "Records a video of every session in which someone controls this PC. Off by default, because the screen can show personal data.",
        ),
        "Automatically record outgoing sessions" => (
            "Enregistre en vidéo chaque session où ce PC prend la main sur un autre PC.",
            "Zeichnet jede Sitzung als Video auf, in der dieser PC einen anderen PC steuert.",
            "Records a video of every session in which this PC controls another PC.",
        ),
        // ----- Onglet Général : Divers -----
        "Enable Unicode input" => (
            "Transmet au PC distant le texte tapé automatiquement par un logiciel, comme la saisie automatique de KeePassXC. Nécessite la source d'entrée 1.",
            "Überträgt Text, den ein Programm automatisch eingibt (z. B. Auto-Type von KeePassXC), an den entfernten PC. Erfordert Eingabequelle 1.",
            "Sends text typed automatically by a program, such as KeePassXC Auto-Type, to the remote PC. Requires input source 1.",
        ),
        "Confirm before closing multiple tabs" => (
            "Demande une confirmation avant de fermer une fenêtre qui contient plusieurs sessions, pour ne pas en couper deux par erreur.",
            "Fragt nach, bevor ein Fenster mit mehreren Sitzungen geschlossen wird, damit nicht versehentlich mehrere getrennt werden.",
            "Asks for confirmation before closing a window that holds several sessions, so you don't end two by mistake.",
        ),
        "allow-remote-toolbar-docking-any-edge" => (
            "Permet de placer la barre d'outils de la session sur n'importe quel bord de la fenêtre, pas seulement en haut.",
            "Erlaubt, die Symbolleiste der Sitzung an jedem Fensterrand zu platzieren, nicht nur oben.",
            "Lets you place the session toolbar on any edge of the window, not only at the top.",
        ),
        "Adaptive bitrate" => (
            "Adapte automatiquement la qualité de l'image à la vitesse de la connexion. Indispensable avec une connexion lente.",
            "Passt die Bildqualität automatisch an die Verbindungsgeschwindigkeit an. Unverzichtbar bei langsamen Verbindungen.",
            "Adjusts the picture quality to the connection speed automatically. Essential on slow connections.",
        ),
        "Remove wallpaper during incoming sessions" => (
            "Pendant une prise en main de ce PC, le fond d'écran est remplacé par un fond uni : l'affichage est plus rapide et vos photos restent privées.",
            "Während dieser PC ferngesteuert wird, wird das Hintergrundbild ausgeblendet: Die Anzeige ist schneller und Ihre Fotos bleiben privat.",
            "While someone controls this PC, the wallpaper is hidden: the display is faster and your photos stay private.",
        ),
        "Open connection in new tab" => (
            "Ouvre chaque nouvelle session dans un onglet de la même fenêtre, plutôt que dans une nouvelle fenêtre.",
            "Öffnet jede neue Sitzung als Tab im selben Fenster statt in einem neuen Fenster.",
            "Opens each new session as a tab in the same window instead of a new window.",
        ),
        "Reuse one connection for port forwarding" => (
            "Pour la redirection de ports (usage avancé) : toutes les connexions passent par un seul lien, sans se reconnecter à chaque fois.",
            "Für Portweiterleitungen (fortgeschritten): Alle Verbindungen laufen über eine einzige Verbindung, ohne jedes Mal neu anzumelden.",
            "For port forwarding (advanced): every connection goes through a single link instead of logging in again each time.",
        ),
        "Always use software rendering" => (
            "Affiche l'image sans utiliser la carte graphique. À cocher seulement si l'image reste noire ou si le programme se ferme tout seul.",
            "Zeigt das Bild ohne Grafikkarte an. Nur aktivieren, wenn das Bild schwarz bleibt oder das Programm abstürzt.",
            "Draws the picture without the graphics card. Tick it only if the picture stays black or the program crashes.",
        ),
        "Use texture rendering" => (
            "Méthode d'affichage plus fluide de l'image reçue. À décocher seulement en cas d'image noire ou saccadée.",
            "Flüssigere Darstellung des empfangenen Bildes. Nur deaktivieren, wenn das Bild schwarz bleibt oder ruckelt.",
            "Smoother way to display the received picture. Untick it only if the picture is black or choppy.",
        ),
        "Use D3D rendering" => (
            "Affiche l'image reçue avec Direct3D (Windows). Peut rendre l'image plus fluide ; à décocher en cas de problème d'affichage.",
            "Zeigt das empfangene Bild mit Direct3D an (Windows). Kann flüssiger sein; bei Anzeigeproblemen deaktivieren.",
            "Displays the received picture with Direct3D (Windows). It can be smoother; untick it if the display misbehaves.",
        ),
        "Capture screen using DirectX" => (
            "Capture plus rapide de l'écran de ce PC quand quelqu'un en prend le contrôle (Windows).",
            "Schnellere Bildschirmaufnahme dieses PCs, wenn er ferngesteuert wird (Windows).",
            "Faster capture of this PC's screen while someone controls it (Windows).",
        ),
        "Enable TCP hole punching" => (
            "Essaie de relier les deux PC en direct, sans passer par le serveur relais : la session est plus fluide.",
            "Versucht, die beiden PCs direkt zu verbinden, ohne den Relay-Server: Die Sitzung läuft flüssiger.",
            "Tries to link the two PCs directly, without going through the relay server, so the session is smoother.",
        ),
        "Enable UDP hole punching" => (
            "Autre méthode de connexion directe. À essayer si une session passe par le relais et reste lente.",
            "Weitere Methode für eine Direktverbindung. Ausprobieren, wenn eine Sitzung über das Relay läuft und langsam bleibt.",
            "Another direct connection method. Try it if a session goes through the relay and stays slow.",
        ),
        "Enable IPv6 P2P connection" => (
            "Connexion directe par IPv6. Inutile avec le serveur DSS-Informatique, qui fonctionne en IPv4.",
            "Direktverbindung über IPv6. Mit dem Server von DSS-Informatique, der IPv4 nutzt, nicht erforderlich.",
            "Direct connection over IPv6. Not needed with the DSS-Informatique server, which uses IPv4.",
        ),
        "Enable WebRTC P2P connection" => (
            "Connexion directe expérimentale par WebRTC. À laisser décoché, sauf demande de DSS-Informatique.",
            "Experimentelle Direktverbindung über WebRTC. Deaktiviert lassen, außer DSS-Informatique bittet darum.",
            "Experimental direct connection over WebRTC. Leave it unticked unless DSS-Informatique asks you to.",
        ),
        "Sync clipboard between sessions" => (
            "Ce qui est copié dans une session est aussi envoyé aux autres sessions ouvertes. Risque de mélanger les données de deux clients : à laisser décoché.",
            "Was in einer Sitzung kopiert wird, geht auch an die anderen offenen Sitzungen. Daten verschiedener Kunden könnten vermischt werden: deaktiviert lassen.",
            "Whatever you copy in one session is also sent to your other open sessions. Data from different customers could get mixed up, so leave it unticked.",
        ),
        "keep-awake-during-outgoing-sessions-label" => (
            "Empêche l'écran de ce PC de se mettre en veille pendant que vous prenez la main sur un autre PC.",
            "Verhindert, dass der Bildschirm dieses PCs in den Ruhezustand geht, während Sie einen anderen PC steuern.",
            "Stops this PC's screen from going to sleep while you control another PC.",
        ),
        "note-at-conn-end-tip" => (
            "Propose d'écrire une note à la fin de chaque session. La note est enregistrée sur le serveur de comptes : un compte connecté est nécessaire.",
            "Bietet am Ende jeder Sitzung an, eine Notiz zu schreiben. Sie wird auf dem Kontoserver gespeichert: Eine Anmeldung ist erforderlich.",
            "Offers to write a note at the end of each session. The note is stored on the account server, so you need to be signed in.",
        ),
        "Show monitor switch button on the main toolbar" => (
            "Ajoute dans la barre d'outils un bouton pour passer d'un écran à l'autre quand le PC distant en a plusieurs.",
            "Fügt der Symbolleiste eine Schaltfläche hinzu, um zwischen den Bildschirmen des entfernten PCs zu wechseln.",
            "Adds a toolbar button to switch between screens when the remote PC has several.",
        ),
        "Show on the minimized toolbar" => (
            "Garde ce bouton visible même quand la barre d'outils est réduite.",
            "Zeigt diese Schaltfläche auch bei minimierter Symbolleiste an.",
            "Keeps this button visible even when the toolbar is minimised.",
        ),
        "Enable keyboard shortcuts in remote session" => (
            "Active les raccourcis clavier du programme pendant une session (plein écran, changer d'écran…). Ils se règlent avec « Configurer ».",
            "Aktiviert die Tastenkürzel des Programms während einer Sitzung (Vollbild, Bildschirmwechsel …). Einstellbar über „Konfigurieren“.",
            "Turns on the program's own keyboard shortcuts during a session (full screen, switch screen…). Set them up with \"Configure\".",
        ),
        "Pass-through to remote" => (
            "Les combinaisons de touches réglées sont envoyées au PC distant au lieu d'être utilisées par le programme. Utile si un raccourci gêne sur le PC distant.",
            "Die belegten Tastenkombinationen werden an den entfernten PC weitergeleitet, statt vom Programm verwendet zu werden. Nützlich bei Konflikten.",
            "The bound key combinations are sent to the remote PC instead of being used by the program. Useful when a shortcut clashes with the remote.",
        ),
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn langue_de_la_bulle() {
        let cle = "dss-aide:Adaptive bitrate";
        assert!(traduction("fr", cle).unwrap().starts_with("Adapte"));
        assert!(traduction("de", cle).unwrap().starts_with("Passt"));
        assert!(traduction("it", cle).unwrap().starts_with("Adjusts"));
        assert!(traduction("fr", "dss-aide:inconnu").is_none());
        assert!(traduction("fr", "Adaptive bitrate").is_none());
    }
}
