# Réveil Combat

App Android (Flutter) qui sonne quand le combat choisi est sur le point de commencer.

- `lib/card.dart` : carte, combattants, déroulé de la soirée
- `lib/look.dart` : couleurs, portraits, drapeaux
- `lib/main.dart` : écrans
- `tool/fetch_card.mjs` : récupère la prochaine carte à la fabrication
- `android/.../*.kt` : réveil natif (AlarmManager, service, écran plein écran)
- `.github/workflows/build.yml` : analyse, tests et fabrication de l'APK

Sans le secret `UFCALENDAR_API_KEY`, l'app affiche une carte fictive. Le déroulé en direct reste simulé.
L'offre gratuite d'UFCalendar est réservée à un usage non commercial : il faut une offre payante avant la pub.

Polices : Anton et Fira Sans (SIL Open Font License).

`ci/debug.keystore` est une clé de TEST publique : elle permet seulement d'installer
une mise à jour de test par-dessus la précédente. Ne jamais l'utiliser pour le Play Store.
