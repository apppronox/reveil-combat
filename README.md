# Réveil Combat

App Android (Flutter) qui sonne quand le combat choisi est sur le point de commencer.

- `lib/fight_night.dart` : déroulé de la soirée, règles d'alerte
- `lib/main.dart` : interface
- `android/.../*.kt` : réveil natif (AlarmManager, service, écran plein écran)
- `.github/workflows/build.yml` : analyse, tests et fabrication de l'APK

Version 0.1 : carte fictive, événements simulés. Le flux de données en direct n'est pas branché.

`ci/debug.keystore` est une clé de TEST publique : elle permet seulement d'installer
une mise à jour de test par-dessus la précédente. Ne jamais l'utiliser pour le Play Store.
