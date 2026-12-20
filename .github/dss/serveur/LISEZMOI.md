# Serveur DSS (dss-server-01) : journal des appels et purge du registre

Fichiers installés sur le serveur RustDesk, pas dans le programme :

- `dss-journal-recevoir` : reçoit par SSH (compte `dssjournal`, clé dédiée limitée à cette seule commande)
  le journal « date, ID, n° de dossier » de DSS-Technicien, dans `/var/lib/dss-journal/journal.sqlite`.
- `dss-purge-registre` (+ `.service`, `.timer`) : chaque nuit, efface du registre hbbs et du journal les ordinateurs
  dont la dernière intervention a plus de 3 ans (contrat, article 6), d'après le journal et DSS Gestion (jeton `dssa_`).
  Les dossiers en litige sont gardés, et les effacements demandés sont faits tout de suite. Si Gestion ne répond pas, rien n'est effacé.
