<p align="center">
  <img src="flutter/assets/icon.svg" alt="DSS-Assistance" width="128"><br>
  <b>DSS-Assistance</b><br>
  Assistance à distance de <a href="https://dss-informatique.fr">DSS-Informatique</a>, basée sur <a href="https://github.com/rustdesk/rustdesk">RustDesk</a>
</p>

## Présentation

DSS-Assistance est le logiciel d'assistance à distance de DSS-Informatique, dépannage informatique à Soucht (Moselle).
C'est une version personnalisée de [RustDesk](https://github.com/rustdesk/rustdesk), un logiciel libre de bureau à distance.

Il existe en deux versions :

- **DSS-Assistance** (version client, en vert) : installée chez le client. Elle permet seulement d'**être aidé** : le client donne au technicien l'identifiant et le mot de passe à usage unique affichés à l'écran. Les réglages inutiles sont masqués.
- **DSS-Technicien** (version technicien, en rouge) : utilisée par DSS-Informatique pour intervenir.

## Sécurité et vie privée

- Les connexions passent par le serveur de DSS-Informatique, hébergé en France. Elles n'utilisent pas les serveurs publics de RustDesk.
- Les échanges sont chiffrés de bout en bout, et la clé du serveur est intégrée au programme.
- Côté client, le mot de passe est **à usage unique** : il change après chaque connexion réussie et à chaque redémarrage.
- Le client voit la session en cours et peut l'arrêter à tout moment.
- Les conditions du service sont présentées au premier lancement, en français, en allemand ou en anglais. La [politique de confidentialité](https://dss-informatique.fr/politique-de-confidentialite/) détaille les données conservées et leur durée.

Ce logiciel ne doit servir qu'avec l'accord de la personne aidée.

## Téléchargement

Les installateurs officiels seront proposés sur le site [dss-informatique.fr](https://dss-informatique.fr).
Ils sont compilés à partir de ce dépôt (branche `dss`) par GitHub Actions, qui calcule aussi l'empreinte SHA-256 de chaque fichier.

## Code source et licence

- DSS-Assistance est distribué sous la licence **GNU AGPL-3.0**, comme RustDesk : voir [LICENCE](LICENCE).
- Les modifications apportées à RustDesk sont listées et datées dans [DSS-MODIFICATIONS.md](DSS-MODIFICATIONS.md). Le détail complet se trouve dans l'historique de la branche `dss`.
- Les personnalisations (nom, serveur, couleurs, installateur) sont appliquées à la compilation par les fichiers de [`.github/dss/`](.github/dss/) et le workflow [`dss-windows.yml`](.github/workflows/dss-windows.yml).
- La page « À propos » du programme renvoie vers le code source exact de la version installée.

## Remerciements

Merci à l'équipe et aux contributeurs de [RustDesk](https://github.com/rustdesk/rustdesk), dont le travail rend ce projet possible.
DSS-Assistance n'est ni produit ni soutenu par RustDesk. La présentation d'origine de RustDesk est disponible [sur son dépôt](https://github.com/rustdesk/rustdesk#readme).

## Contact

DSS-Informatique : [dss-informatique.fr](https://dss-informatique.fr), contact@dss-informatique.fr
