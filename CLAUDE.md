# Recto

App macOS 26 de barre des menus (Swift 5, SwiftUI + AppKit) : transforme un texte sélectionné en fiche Contacts. Analyse locale par règles, puis Apple Intelligence (FoundationModels) en flux.

## Construire et tester

- Projet Xcode : `xcodegen` génère `Recto.xcodeproj` depuis `project.yml`. Ne jamais modifier le `.xcodeproj` à la main : changer `project.yml` puis relancer `xcodegen`.
- Schémas : `Recto` (langue du système) et `Recto EN` (interface en anglais). Configuration Debug = identifiant `com.mguyard.recto.debug`.
- Compilation en ligne de commande : `xcodebuild -project Recto.xcodeproj -scheme Recto -configuration Debug build`
- App complète (signée, avec icône et traductions) : `./Scripts/build-app.sh --install` ; `--dmg` pour l'image disque.
- Aperçus SwiftUI : `Sources/Recto/UI/Previews.swift` (données d'exemple, `#if DEBUG`).
- Pas de tests unitaires pour l'instant.

## Règles du projet

- Tous les textes d'interface passent par `L10n.t("Texte anglais")` ou `L10n.f(...)`. La clé est le texte anglais. Après tout ajout : traduire dans `Packaging/Localization/fr.lproj/Localizable.strings`, puis `python3 Scripts/check-l10n.py --fix-en` doit afficher 0 problème.
- Commentaires du code en français.
- Sobriété : l'app tourne en permanence. Rien ne doit tourner au repos (pas de minuteur, pas de surveillance, pas de réseau). Ce qui sert à une analyse est créé à la demande et libéré à la fermeture de la fiche.
- L'IA ne doit jamais inventer : toute valeur proposée par le modèle est vérifiée contre le texte source (`TextTools.isGrounded`).
- Contacts : ne lire que les clés demandées (`ContactsService.keys`) ; le champ Note n'est pas accessible.
- Icône : `Packaging/AppIcon.icon` (Icon Composer) ; calques régénérés par `python3 Scripts/make_icon_layers.py`.

## Règles ECC

Les règles génériques d'ECC sont dans `.claude/rules/ecc/` (`common` et `swift`). En cas de conflit, les règles de ce fichier priment. En particulier, le projet reste en Swift 5 avec `SWIFT_STRICT_CONCURRENCY: minimal` : ne pas imposer la concurrence stricte ni les `throws` typés de Swift 6 sans le demander.
