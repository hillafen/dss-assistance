# DSS-Assistance : modifications apportées à RustDesk

DSS-Assistance est une version modifiée de [RustDesk](https://github.com/rustdesk/rustdesk),
logiciel libre © Purslane Tech Pte. Ltd. et ses contributeurs, publié sous la licence
GNU AGPL-3.0 (fichier `LICENCE`). Les modifications sont publiées sous la même licence.

Modifié par DSS-Informatique (Sébastien Dos Santos, EI, Soucht, France).
Base : branche `master` de RustDesk au 18 décembre 2026. L'historique détaillé et daté
est celui des commits de la branche `dss` de ce dépôt.

| Date | Modification | Fichiers principaux |
|---|---|---|
| 19/12/2026 | Serveur DSS et clé publique intégrés, nom, icônes et couleurs DSS-Informatique, installateur en français | `.github/dss/`, `.github/workflows/dss-windows.yml`, `flutter/` |
| 19/12/2026 | Deux versions : DSS-Assistance (client) et DSS-Technicien ; réglages par défaut et imposés | `src/dss.rs`, `src/common.rs` |
| 19/12/2026 | Bulles d'aide « ? » en français, allemand et anglais sur chaque réglage | `src/dss.rs`, `src/lang.rs`, `flutter/lib/desktop/pages/desktop_setting_page.dart` |
| 19/12/2026 | Version client en réception seule, mot de passe à usage unique uniquement, onglets Compte et Imprimante masqués | `src/dss.rs`, `desktop_setting_page.dart` |
| 19/12/2026 | Mise à jour automatique désactivée (elle remplacerait DSS-Assistance par RustDesk) | `src/updater.rs` |
| 19/12/2026 | Contrat et conditions du service en FR/DE/EN, à lire au premier lancement ; MSI sans imprimante virtuelle | `res/dss/`, `flutter/lib/desktop/widgets/dss_contrat.dart`, `res/msi/` |
| 19/12/2026 | À propos : sources de la version exacte, licence AGPL complète, relecture des conditions ; licence et liste des modifications installées avec le programme | `desktop_setting_page.dart`, `.github/workflows/dss-windows.yml` |
| 19/12/2026 | Paquets Linux .deb et AppImage | `.github/dss/linux/` |
| 19/12/2026 | Version technicien : n° de dossier à chaque appel (vérifié dans DSS Gestion), onglet « Privé » | `flutter/lib/common/widgets/dss_dossier.dart`, `flutter/lib/common.dart`, `flutter/lib/common/widgets/peer*.dart` |
| 19/12/2026 | Version technicien en rouge (logo et couleurs), pour ne pas la confondre avec la version client | `.github/dss/technicien/`, `.github/dss/personnaliser.py` |
| 19/12/2026 | Fenêtre d'accueil remise à la bonne taille après le contrat | `flutter/lib/desktop/pages/desktop_home_page.dart` |
| 19/12/2026 | Installateur client multilingue : français, allemand, sinon anglais, selon la langue de Windows (contrat dans la même langue) ; installateur technicien en français | `.github/dss/msi/`, `.github/workflows/dss-windows.yml` |
| 19/12/2026 | Mises à jour DSS (pas RustDesk) : fiche de version signée (ed25519), proposée à l'ouverture puis chaque jour, jamais pendant une session ; publication après approbation | `src/dss_maj.rs`, `flutter/lib/desktop/widgets/dss_maj.dart`, `.github/workflows/dss-publier.yml`, `.github/dss/maj/`, `res/dss/version.txt` |
| 20/12/2026 | DSS-Technicien jamais publié : version GitHub publique = client seul (Windows et Linux) ; technicien dans un brouillon privé. Linux : annonce de la nouvelle version et ouverture de la page (installation automatique prévue en V2) | `src/dss_maj.rs`, `src/dss.rs`, `flutter/lib/desktop/widgets/dss_maj.dart`, `.github/workflows/dss-publier.yml`, `.github/dss/maj/fiche.py` |
| 20/12/2026 | Version technicien : envoi automatique du journal des appels au serveur DSS par SSH (clé dédiée, réseau local) ; scripts serveur de réception et de purge du registre (3 ans, litiges, effacements demandés) | `flutter/lib/common/widgets/dss_dossier.dart`, `.github/dss/serveur/` |
| 20/12/2026 | Pages GitHub du dépôt : politique de sécurité, contribution, code de conduite et modèle de pull request propres à DSS (dans `.github/`, prioritaires sur ceux de RustDesk dans `docs/`) ; bouton de dons RustDesk retiré | `.github/SECURITY.md`, `.github/CONTRIBUTING.md`, `.github/CODE_OF_CONDUCT.md`, `.github/pull_request_template.md`, `.github/FUNDING.yml` (supprimé) |
| 20/12/2026 | Inversion des rôles : plus d'attente d'un échange de clés que le serveur libre (hbbs) ne fait pas (échec « Failed to secure tcp » au bout de 18 s) | `src/client.rs` |
| 20/12/2026 | Mise à jour Windows (MSI) : le service et les fenêtres DSS sont fermés avant msiexec, pour éviter la fenêtre « fichiers en cours d'utilisation, redémarrage nécessaire » | `src/platform/windows/verified_update.rs` |
| 20/12/2026 | DSS-Technicien : « Accepter par clic » par défaut (aucune connexion entrante par mot de passe), modifiable dans Sécurité | `src/dss.rs` |
| 21/12/2026 | Client : réglages modifiables par le technicien pendant une séance (la page Paramètres n'est plus verrouillée), valeurs imposées inchangées | `src/dss.rs` |
| 21/12/2026 | « Muet » coupe le son du PC mais plus l'appel vocal (des deux côtés) | `src/server/connection.rs`, `src/client/io_loop.rs` |
| 21/12/2026 | Sonnerie Windows (« Notification.Looping.Call », 30 s au plus) chez la personne aidée quand un appel vocal arrive, arrêtée à la réponse | `src/dss_sonnerie.rs`, `src/ui_cm_interface.rs`, `src/lib.rs`, `Cargo.toml` |
| 21/12/2026 | Installation MSI : le programme démarre au clic sur « Terminer » au lieu de cacher la dernière page (mises à jour silencieuses inchangées) | `res/msi/Package/Components/RustDesk.wxs`, `res/msi/Package/UI/MyInstallDlg.wxs` |
| 21/12/2026 | Appel vocal : bouton Accepter rouge vif dans DSS-Technicien, vert DSS chez le client | `flutter/lib/desktop/pages/server_page.dart` |
| 21/12/2026 | Après une mise à jour, la fenêtre relancée passe au premier plan | `flutter/lib/desktop/widgets/dss_maj.dart`, `flutter/lib/desktop/pages/desktop_home_page.dart` |
| 21/12/2026 | Caméra distante : bouton « Retourner l'image » (haut/bas, miroir) dans la barre d'outils, gardé par ordinateur | `flutter/lib/desktop/widgets/dss_camera.dart`, `flutter/lib/desktop/widgets/remote_toolbar.dart`, `flutter/lib/desktop/pages/view_camera_page.dart` |
| 21/12/2026 | Contrat 1.1 (journal des interventions, sauvegardes) : version de contrat 2, nouvelle acceptation demandée | `res/dss/contrat-*.txt`, `src/dss.rs` |
| 21/12/2026 | Version 1.0.3 | `res/dss/version.txt` |
| 21/12/2026 | Liste blanche d'ID gérée par DSS Gestion : DSS-Assistance relit au démarrage et chaque jour la liste des PC technicien validés, l'impose dans « id-whitelist » et la garde sur le disque ; une liste vide ou invalide (joker, plus de 20 ID) est ignorée. DSS-Technicien s'inscrit dans Gestion avec son jeton dsst_ et affiche son état | `src/dss_liste_blanche.rs`, `src/dss.rs`, `src/lib.rs`, `src/server.rs`, `flutter/lib/common/widgets/dss_dossier.dart`, `flutter/lib/desktop/pages/desktop_home_page.dart` |
| 21/12/2026 | Version 1.0.4 | `res/dss/version.txt` |
| 21/12/2026 | Journal des séances envoyé à DSS Gestion (HTTPS, jeton dsst_) au lieu de serveur01 par SSH : ligne au début de la séance, puis même uid avec la durée à la fin ; PC technicien noté ; séances refusées par Gestion signalées dans Paramètres | `flutter/lib/common/widgets/dss_dossier.dart`, `flutter/lib/desktop/pages/remote_tab_page.dart`, `src/dss.rs` |
| 21/12/2026 | serveur01 : récupération nocturne du journal dans DSS Gestion (`dss-journal-gestion`) ; la purge prévient Gestion des ordinateurs effacés | `.github/dss/serveur/` |
| 22/12/2026 | Contrat 1.2 (journal : durée, PC du technicien, passage par DSS Gestion, séances notées dans le dossier) : version de contrat 3, nouvelle acceptation | `res/dss/contrat-*.txt`, `src/dss.rs` |
| 22/12/2026 | Version 1.0.5 | `res/dss/version.txt` |
| 25/12/2026 | « Montrer ma caméra » : bouton de DSS-Technicien pendant une séance ; ticket à usage unique (30 s, lié à l'ID du client) ; DSS-Assistance ouvre seule une fenêtre caméra vers le technicien, acceptée sans clic pour le type caméra seulement. Un client plus ancien ignore la demande | `src/dss_camera.rs`, `libs/base/protos/message.proto`, `src/server/connection.rs`, `src/client.rs`, `src/ipc.rs`, `src/flutter_ffi.rs`, `flutter/lib/desktop/widgets/remote_toolbar.dart`, `flutter/lib/desktop/pages/view_camera_*.dart`, `flutter/lib/common.dart` |
| 25/12/2026 | ID : DSS-Technicien quitte l'ID calculé depuis l'adresse MAC (le même que DSS-Assistance sur le même PC, d'où des connexions « non chiffrées ») pour un ID aléatoire ; clé publique renvoyée au serveur à chaque démarrage ; « Modifier l'ID » fonctionne avec le serveur libre (nouvel ID inscrit directement, ancien ID repris s'il est pris ou sans réponse) ; nouvelle inscription dans Gestion après un changement d'ID | `src/dss_id.rs`, `src/server.rs`, `src/rendezvous_mediator.rs`, `src/ipc.rs`, `src/ui_interface.rs`, `flutter/lib/common/widgets/dss_dossier.dart` |
| 25/12/2026 | Liste blanche relue toutes les heures (au lieu d'une fois par jour), 15 min après une erreur | `src/dss_liste_blanche.rs` |
| 25/12/2026 | Version 1.0.6 | `res/dss/version.txt` |
| 27/12/2026 | Pendant une séance sur dossier, la caméra, les fichiers ou le terminal ouverts vers le même PC ne redemandent plus de n° de dossier (même intervention, pas de nouvelle ligne au journal) | `flutter/lib/common/widgets/dss_dossier.dart`, `flutter/lib/common.dart` |
| 28/12/2026 | Version 1.0.7 | `res/dss/version.txt` |
