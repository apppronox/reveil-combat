# Réveil Combat

App Android (Flutter) qui prévient avant les combats UFC choisis. Aucun service payant.

- `lib/calendar.dart` : soirées, combats, estimation des horaires
- `lib/store.dart` : données, choix d'alertes, réglages
- `lib/picks.dart` : pronostics, gardés sur le téléphone
- `lib/results.dart` : résultats du dernier mois et score, cachés jusqu'au toucher
- `lib/look.dart` : couleurs, portraits, drapeaux
- `lib/main.dart`, `lib/pages.dart` : écrans
- `android/.../*.kt` : réveil natif
- `lib/art.dart` : combattants dessinés et leurs animations
- `tool/combattants.py` : crée les dessins (`assets/fighters.json`)
- `tool/calendrier.mjs` : calendrier, toutes les 6 h, publié dans la branche `data`
- `data/horaires.json` : horaires à corriger à la main si besoin

Pas de serveur, pas de compte, pas de base de données : les choix restent sur le téléphone.

**Direct** : pendant une soirée où une alerte est choisie, le téléphone cherche toutes les 2 min 30 les messages
publics Bluesky qui citent les deux combattants et une fin de combat (`LiveCore.kt`). Il ne garde que le nombre de
combats finis. Sans signal, l'alerte part à l'heure **estimée**.
Rejeu sur de vraies soirées : `node tool/rejeu/posts.mjs`, puis `LiveCore.kt` + `tool/rejeu/Rejeu.kt`.

**Le dépôt doit rester public** : l'app lit la branche `data` sans clé.

Données : Wikipédia (CC BY-SA 4.0) et Wikidata (CC0). Les combattants sont des dessins originaux et génériques.
Polices : Anton et Fira Sans (SIL Open Font License). Projet indépendant, sans lien avec l'UFC.

`ci/debug.keystore` est une clé de TEST publique, à ne jamais utiliser pour le Play Store.
