# Serveur DSS (dss-server-01) : journal des appels et purge du registre

Fichiers installés sur le serveur RustDesk, pas dans le programme :

- `dss-journal-recevoir` : reçoit par SSH (compte `dssjournal`, clé dédiée limitée à cette seule commande)
  le journal « date, ID, n° de dossier » de DSS-Technicien, dans `/var/lib/dss-journal/journal.sqlite`.
- `dss-journal-gestion` (+ `.service`, `.timer`) : à partir de DSS-Assistance 1.0.5, chaque nuit à 2 h 30, récupère dans
  DSS Gestion (jeton `dssa_`) le journal envoyé par DSS-Technicien (date, ID, dossier, PC technicien, durée), l'ajoute à
  `/var/lib/dss-journal/journal.sqlite` (un uid déjà reçu qui revient avec sa durée est une mise à jour), puis confirme
  à Gestion les lignes reçues. Remplace `dss-journal-recevoir` et le compte SSH `dssjournal`, à retirer une fois la 1.0.5 en place.
- `dss-purge-registre` (+ `.service`, `.timer`) : chaque nuit, efface du registre hbbs et du journal les ordinateurs
  dont la dernière intervention a plus de 3 ans (contrat, article 6), d'après le journal et DSS Gestion (jeton `dssa_`).
  Les dossiers en litige sont gardés, et les effacements demandés sont faits tout de suite. Si Gestion ne répond pas, rien n'est effacé. Après une purge, Gestion est prévenu des ordinateurs effacés (`ordinateurs/effaces`).
- `dss-sauvegarde-distante` (+ `.service`, `.timer`) : chaque nuit vers 2 h 55, archive chiffrée avec age (clé publique seule
  sur le serveur) de la sauvegarde locale, du journal et de la configuration sans secret, envoyée en FTPS vérifié sur un
  compte o2switch limité à un dossier. 30 derniers jours + première archive de chaque mois pendant 12 mois.
- `dss-copie-gestion` (+ `.service`, `.timer`) : chaque nuit vers 4 h 30, récupère la dernière sauvegarde de DSS Gestion
  (jeton `dsss_`, fichier déjà chiffré pour Sébastien) dans `/var/backups/dss-gestion`, vérifie son SHA-256, garde 12 mois.
