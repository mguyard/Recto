# Recto — instructions pour Claude Code

App macOS de barre des menus : transforme un texte sélectionné (signature, carte de visite, liste de participants) en fiche Contacts. Analyse locale par règles, puis Apple Intelligence (FoundationModels) en flux. Swift 6, SwiftUI + AppKit, macOS 26 minimum, Mac avec puce Apple.

## Documents du dépôt

| Fichier | Public | Contenu |
|---|---|---|
| `README.md` (anglais) + `README.fr.md` (français) | utilisateurs | installation (.dmg et Homebrew), usage, réglages, confidentialité, dépannage. **Rien sur le développement.** |
| `CONTRIBUTING.md` | contributeurs | préparer son Mac, signature, Recto Dev, Xcode, tests, build, organisation du code, règles, PR |
| `docs/RELEASING.md` | mainteneur | publication d'une version, .dmg, Homebrew, certificat, notarisation |
| `docs/ICON.md` | contributeurs | icône Liquid Glass et calques |
| `SECURITY.md` | tous | signalement privé des failles (GitHub « Report a vulnerability ») |
| `CODE_OF_CONDUCT.md` | tous | Contributor Covenant 2.1, texte officiel : ne pas réécrire ; contact en message privé sur X (@mguyard), jamais l'e-mail du mainteneur |
| `.github/` | GitHub | formulaires de tickets, modèle de PR, labels, notes de Release classées, Dependabot, workflows, FUNDING |

**Langues.** Toute la documentation publique et les fichiers `.github/` sont en **anglais**, sauf `README.fr.md`. `README.md` et `README.fr.md` disent la même chose : toute modification de l'un se reporte dans l'autre, dans le même changement, avec les libellés exacts de l'interface dans chaque langue (`Packaging/Localization/*.lproj`). Les commentaires du code restent en français. Tickets et PR sont acceptés en anglais ou en français.

Une modification visible par l'utilisateur (fonction, réglage, raccourci, autorisation) met à jour les deux README dans le même changement. Une modification de l'outillage met à jour CONTRIBUTING.md ou docs/.

**Homebrew.** La formule est dans un dépôt séparé, [mguyard/homebrew-tap](https://github.com/mguyard/homebrew-tap) (`Casks/recto.rb`, et `Casks/recto@beta.rb` pour les bêta ; clone local : `../homebrew-tap`). `release.sh` y reporte version et SHA-256 à chaque Release publiée (`Scripts/homebrew-cask.sh`).

## Priorité des règles ECC

`.claude/rules/ecc/` (`common`, `swift`) vient du plugin ECC et reste identique à l'original, pour pouvoir le mettre à jour sans fusion. Ce sont des conseils génériques. **En cas de désaccord, ce fichier l'emporte.** Divergences connues :

| Une règle ECC dit | Recto fait |
|---|---|
| Concurrence stricte Swift 6, `Sendable`, `throws` typés | Mode Swift 6 (`swiftLanguageMode(.v6)`, `SWIFT_VERSION: 6.0`) : la concurrence est vérifiée à la compilation. L'app vit sur le fil principal : classes d'interface et singletons en `@MainActor`, rappels système (Carbon, AppKit) relayés vers le fil principal. Pas d'acteurs ni de `throws` typés ajoutés sans besoin. PhoneNumberKit garde son propre mode. |
| SwiftFormat / SwiftLint, hooks de formatage | Aucun outil configuré. Suivre le style du fichier modifié ; ne jamais reformater un fichier entier. |
| TDD, 80 % de couverture, tests E2E | Swift Testing via SwiftPM (`swift test`, `Tests/RectoTests/`), limité à la logique pure de l'analyse (`TextTools`, `RuleExtractor`, `AIMerge`, `ContactCode`, `ContactsAppScript`, `AppVersion`, `PhoneNormalizer`, `CountryResolver`, `LinkedCardPicker`, `UnifiedCard`) et de la file des fiches en attente (`PendingStore`, `PendingCaptureConversion`, `PendingCards`, `ApprovalCheck`, `ContactFingerprint`, `QueueFiles`, `MCPQueueClient`). Pas d'objectif de couverture, pas de tests d'interface ni de tests touchant Contacts : ceux-là se vérifient à la main dans l'app. Une correction de bug dans l'analyse ajoute un test qui le reproduit. |
| Signaler les `print()` | Les deux `print` d'`AIExtractor.swift` sont des mesures sous `#if DEBUG`. Rien n'est journalisé en Release. |
| Immutabilité partout, `struct` par défaut | AppKit et SwiftUI imposent des contrôleurs `final class` à état mutable (`AppController.shared`, `AppSettings.shared`, fenêtres). Les modèles (`ContactDraft`…) restent des `struct`. |
| Repository, enveloppe d'API, SQL, XSS, CSRF, rate limiting | Hors sujet : ni serveur, ni base de données. Les données vivent dans Contacts (framework `Contacts`). |
| Fichiers de 800 lignes maximum | Respecté. Une vue qui grossit s'extrait dans son propre fichier (`CardMergeViews`, `CardFooterBar`, `ContactSearchModel`, `PanelMenu` sont sortis de `CardWindowView` et `SearchView`). |
| Recherche GitHub, PRD et documents de conception avant de coder | Disproportionné ici. Lire le code existant suffit ; proposer un plan pour un changement important. |

## Carte du code

```
Sources/Recto/
├── App/
│   ├── main.swift              # point d'entrée ; app sans Dock (LSUIElement)
│   ├── AppDelegate.swift       # lancement, premier démarrage, ouverture de fichiers, service « createContact »
│   ├── AppController.swift     # point central : captures, fiches, fenêtres, réglages
│   ├── AppSettings.swift       # réglages (UserDefaults) et raccourcis par défaut
│   ├── PendingCards.swift      # file des fiches en attente (bouton jaune, ⌘M) : fichiers sur le disque, résumés en mémoire
│   ├── AppController+Pending.swift # mise en attente, réouverture, rejet, file d'analyse sans fenêtre, approbation en lot
│   ├── AppController+Cleanup.swift # nettoyage des doublons : fiche réunie, suppression des autres fiches (confirmation, annulation)
│   ├── AppController+MCP.swift # serveur MCP côté Recto : inbox, demandes de l'assistant, pause d'Apple Intelligence, notification groupée
│   ├── CardNotifications.swift # notification de fin d'analyse d'une fiche en attente
│   ├── ShortcutIntents.swift   # actions de l'app Raccourcis (AppIntents)
│   ├── UpdateChecker.swift     # nouvelles versions (GitHub), AppVersion (comparaison, testée)
│   └── L10n.swift              # traductions : L10n.t / L10n.f
├── Analysis/
│   ├── AnalysisEngine.swift    # orchestration : règles locales immédiates, puis IA en flux
│   ├── AIMerge.swift           # fusion IA + règles avec garde-fous (logique pure, testée)
│   ├── RuleExtractor.swift     # analyse locale (e-mails, numéros, adresses, noms, postes)
│   ├── AIExtractor.swift       # Apple Intelligence (FoundationModels), schéma de sortie
│   ├── TextTools.swift         # normalisation, isGrounded (garde-fou de l'IA)
│   ├── PhoneNormalizer.swift   # PhoneNumberKit : pays, type de ligne, format international
│   ├── CountryResolver.swift   # pays ↔ codes ISO, drapeaux, domaines nationaux
│   └── ContactCode.swift       # codes QR de contact : vCard, MeCard, liens
├── Capture/                    # HotKeyCenter (Carbon), SelectionReader (Accessibilité), TextRecognizer (Vision : texte et codes QR)
├── Contacts/                   # ContactsService (comptes, groupes, doublons, annulation), ContactsAppBridge (mise à jour par l'app Contacts), SaveHistory (dernier enregistrement), MergePlanner (fusion), LogoFetcher, ApprovalCheck et ContactFingerprint (approbation en lot), LinkedCards (fiches liées d'une personne dans plusieurs comptes : celle à mettre à jour), UnifiedCard (fiche réunie du nettoyage des doublons)
├── Model/                      # ContactDraft (brouillon de fiche), FieldKind, Labels, CaptureSession, PendingCaptureConversion (fiche ↔ fichier de la file)
└── UI/                         # CardWindowView (fiche) + CardMergeViews, UnifiedSection (fiche réunie), CardFooterBar ; SearchView + ContactSearchModel, PanelMenu, PendingSection ; PendingCardsWindow ; SettingsView (barre latérale) + SettingsPanes, SettingsMCPPane, StatusItemController, HUD, Previews…
    └── Onboarding/             # présentation du premier lancement : OnboardingWindow (état, fenêtre), Pages, Assistant (page du serveur MCP), Demos, Style
Sources/RectoExchange/          # fichiers de la file, partagés par Recto et recto-mcp (Foundation seule) : PendingCapture, PendingStore, QueueFiles (inbox, demandes, résultats, traces), MCPQueueClient (logique des outils MCP)
Sources/RectoMCP/main.swift     # recto-mcp : serveur MCP en stdio (SDK officiel), rangé dans Recto.app/Contents/MacOS
Tests/RectoTests/               # Swift Testing, @testable import Recto (SwiftPM uniquement, pas dans project.yml)
└── Signatures/                 # jeu de signatures fictives (un .txt chacune), attendus dans SignatureCorpusTests.swift
```

Dépendances : [PhoneNumberKit](https://github.com/PhoneNumberKit/PhoneNumberKit) pour l'app, et le [SDK MCP officiel](https://github.com/modelcontextprotocol/swift-sdk) pour `recto-mcp` seulement (version figée, 0.12.1). Toutes deux déclarées dans `Package.swift` et `project.yml`.

## Invariants

- **Sobriété.** L'app tourne en permanence : rien ne tourne au repos (pas de minuteur, pas de surveillance, pas d'observation du presse-papiers, pas de réseau). Ce qui sert à une analyse (modèle IA, métadonnées PhoneNumberKit, détecteurs, liste de contacts de la recherche) est créé à la demande et libéré à la fermeture de la fiche. Seule exception, bornée : tant qu'une fiche est ouverte, `SessionWindowController` (`WindowControllers.swift`) vérifie le presse-papiers toutes les 0,8 s pour proposer un lien LinkedIn copié ; le minuteur s'arrête à la fermeture de la fiche. Tout nouveau minuteur doit suivre ce modèle. La présentation (`UI/Onboarding`) n'est créée qu'au premier lancement ou depuis Réglages › Général, et libérée à la fermeture de sa fenêtre, fond animé compris (`AppController.openOnboarding`).
- **Fiches en attente.** Le bouton jaune (⌘M) écrit la fiche dans un fichier (`PendingCards`, `Application Support/<identifiant>/Queue/cards`, `0600`) et libère sa fenêtre ; seul un résumé (titre, état) reste en mémoire. Une fiche dont l'analyse IA n'est pas finie garde son moteur (`parkedEngines`) jusqu'à la fin, puis il est libéré. La fiche n'est relue qu'à l'ouverture ou à l'approbation, et son fichier est supprimé à l'enregistrement ou au rejet (bouton rouge, ⌘W, Annuler). Le format (`RectoExchange`) est versionné : un fichier d'une version inconnue est ignoré, jamais supprimé.
- **Serveur MCP** (désactivé par défaut, Réglages › MCP). `recto-mcp` est lancé par l'assistant et lui parle en stdio : rien d'autre ne doit être écrit sur sa sortie standard, aucun port n'est ouvert. Il n'analyse rien et n'accède pas à Contacts : il dépose des textes (`Queue/inbox`) et des demandes (`Queue/requests`), lit les fiches, attend au plus 15 s une réponse (`Queue/results`), puis réveille Recto par une notification distribuée et `open -g`. Désactivé, tout est refusé, lectures comprises. Côté Recto, la notification n'est écoutée que si le serveur est activé ; un observateur de retour au premier plan (`didBecomeActive`, sans coût au repos) relance une file en pause. Un seul écrivain par fichier ; les demandes sont traitées une à la fois, jamais pendant « Tout approuver », et une demande de plus d'une minute est ignorée. L'assistant ne modifie jamais un champ ; il approuve ou rejette des fiches entières, et une personne déjà dans Contacts reste à revoir dans Recto (`ApprovalCheck`). Les textes reçus sont analysés un par un, sans fenêtre (`analyzeNextInQueue`). Si Apple Intelligence limite les demandes (`rateLimited`), la file s'arrête et reprend après une attente croissante (1 à 15 min) ou au retour au premier plan : ce minuteur est la seule autre exception bornée à la sobriété, et n'existe que pendant la pause.
- **L'IA n'invente rien.** Toute valeur proposée par le modèle passe par `TextTools.isGrounded` contre le texte source avant d'être retenue.
- **Tout reste sur le Mac.** Deux accès réseau seulement :
  - `LogoFetcher` : option désactivée par défaut, session éphémère, HTTPS, uniquement le site de l'entreprise (domaine de l'e-mail, ou le site vers lequel il redirige ; les icônes hébergées sur un autre domaine sont ignorées), jamais un service tiers, domaines personnels ignorés.
  - `UpdateChecker` (demandé par le mainteneur) : une requête à l'API publique GitHub (dernière Release de Recto ; avec « Recevoir les versions bêta », ou sur une bêta installée, les 10 dernières Releases, préversions comprises), session éphémère, `User-Agent` générique, au lancement puis au plus une fois par jour à l'ouverture du panneau ou des réglages, sans minuteur. Désactivable (Réglages › À propos).

  N'ajouter aucun autre appel réseau (ni télémétrie) sans demande explicite.
- **Contacts.** Ne lire que les clés de `ContactsService.keys`. Le champ Note est inaccessible (autorisation `com.apple.developer.contacts.notes` réservée par Apple). Conséquence depuis macOS 26 : toute mise à jour d'une fiche qui a une note échoue (erreur 134092), et Exchange ajoute une note à chaque fiche. `ContactsService` confie alors la mise à jour à l'app Contacts en AppleScript (`ContactsAppBridge`, autorisation Automatisation, `com.apple.security.automation.apple-events`). Le script est composé par `ContactsAppScript` (logique pure, testée) ; l'app Contacts n'accepte que sa liste de messageries (pas Teams, Slack, WhatsApp). Une recherche renvoie un contact *unifié* (fiches liées d'une même personne dans plusieurs comptes), dont l'identifiant ne désigne aucune fiche réelle : toute écriture (mise à jour, annulation) vise une fiche réelle (`DuplicateMatch.cards`, `CardModel.updateTarget`), relue sans unification ; `unifiedContact(withIdentifier:)` ne sert qu'à l'affichage et à la détection. macOS refuse aussi (erreur 134092) de créer une fiche qu'il lierait aussitôt à une fiche Exchange qui a une note : `ContactsService.add` la crée alors sous un nom provisoire, puis la complète. Le nettoyage des doublons (désactivé par défaut) ne supprime des fiches qu'après un enregistrement réussi depuis la fenêtre d'une fiche (`save(_:openAfter:)`), jamais pour « Tout approuver », l'assistant ou Raccourcis, ni pour un doublon trouvé par le seul nom.
- **Textes d'interface.** Toujours `L10n.t("Texte anglais")` ou `L10n.f(...)` ; la clé est le texte anglais. Les textes des actions Raccourcis s'écrivent `LocalizedStringResource("Texte anglais")` (même table, vérifiés par le même script). Après tout ajout : traduire dans `Packaging/Localization/fr.lproj/Localizable.strings`, puis `python3 Scripts/check-l10n.py --fix-en` doit afficher 0 problème.
- **Commentaires du code en français.**
- **App non sandboxée** (`Packaging/Recto.entitlements`) : nécessaire pour lire la sélection des autres apps.
- **Recto et Recto Dev.** Release : « Recto », `com.mguyard.recto`. Debug (Xcode) : « Recto Dev », `com.mguyard.recto.debug`, conçue pour tourner en même temps que la version installée : réglages et autorisations séparés, service « Create Contact with Recto Dev » sur son propre port (`NSPortName`, enregistré par `NSRegisterServicesProvider` dans `AppDelegate`), raccourcis par défaut avec ⌥ en plus (`#if DEBUG` dans `AppSettings`), marteau sur l'icône (`StatusItemController`), pas d'inscription à l'ouverture de session. Le nom vient de `RECTO_DISPLAY_NAME` (`project.yml`) ; `build-app.sh` le remplace par « Recto ». Tout nouveau nom d'app dans `Info.plist` passe par cette variable. Le fichier Debug est `Recto Dev.app` (`PRODUCT_NAME`, module toujours `Recto`, exécutable `$(EXECUTABLE_NAME)`) : deux `Recto.app` se confondaient dans Réglages Système, et autoriser Recto Dev retirait l'autorisation de Recto.
- **Menu Services.** macOS inscrit chaque copie de `Recto.app` qu'il repère, et chacune ajoute son entrée « Créer un contact avec Recto ». `build-app.sh` ne laisse donc aucune copie dans `dist/` avec `--install` ou `--dmg` : ne pas revenir sur ce comportement. Ne pas laisser traîner de build dans un dossier parcouru par le Finder ou Spotlight.
- **Version** : uniquement `MARKETING_VERSION` dans `project.yml`, en trois nombres (`1.1.0`). Les bêta (`v1.4.0-beta.N`, préversions GitHub, cask `recto@beta`) sont numérotées par `release.sh --beta` d'après les tags ; la préversion passe par `RECTO_PRERELEASE` → clé `RectoPrerelease` d'Info.plist, jamais par `MARKETING_VERSION`. Une bêta remplace la version stable (même identifiant, même signature). Elle est affichée en bas du panneau et dans Réglages › À propos. Elle suit le versionnage sémantique, d'après le type des PR fusionnées depuis la dernière Release : au moins une `feat` augmente le deuxième nombre et remet le dernier à zéro (1.1.2 → 1.2.0) ; sans `feat` (corrections `fix`…), seul le dernier augmente (1.2.0 → 1.2.1).
- **Projet Xcode** : `Recto.xcodeproj` est généré par `xcodegen` depuis `project.yml` et ignoré par git. Ne jamais le modifier à la main.

## Commandes

```bash
xcodegen                                                    # régénère Recto.xcodeproj
xcodebuild -project Recto.xcodeproj -scheme Recto -configuration Debug build
./Scripts/check.sh [--no-build]                             # tests, traductions, README, compilation Release (hook pre-push)
swift test                                                  # tests de l'analyse
python3 Scripts/check-l10n.py --fix-en                      # 0 problème attendu
./Scripts/build-app.sh [--install] [--dmg]                  # app complète (Release)
./Scripts/release.sh [--beta] [--draft]                     # publication (stable ou bêta) : voir docs/RELEASING.md
python3 Scripts/make_icon_layers.py                         # calques de l'icône
swift Scripts/make_dmg_background.swift                     # fond du .dmg (Packaging/dmg-background.tiff)
./Scripts/create-signing-cert.sh                            # certificat « Recto Code Signing »
```

Pour une compilation de vérification, utiliser un `-derivedDataPath` dans le dossier temporaire de session, puis le supprimer : un `Recto.app` laissé sur le disque ajoute une entrée au menu Services.

Schémas : `Recto` (langue du système) et `Recto EN` (interface en anglais). Aperçus SwiftUI : `Sources/Recto/UI/Previews.swift` (`#if DEBUG`).

## Signature et secrets

- La signature locale se déclare dans `Packaging/Local.xcconfig`, **ignoré par git** : ne jamais le commiter ni recopier son contenu (Team ID, identité) dans un fichier suivi.
- Le certificat « Recto Code Signing » et sa clé privée vivent dans le trousseau du mainteneur. Ne jamais exporter la clé dans le dépôt, un ticket ou un fichier temporaire conservé.
- Les données d'exemple (`Previews.swift`, documentation, tickets) sont **fictives**. Ne jamais publier un vrai nom, e-mail ou numéro, ni un chemin de la machine du mainteneur.

## Git et GitHub

- **Ne pas commiter ni pousser sans demande.** L'utilisateur relit les changements d'abord.
- Branche unique : `main`. Les contributions externes arrivent par pull request vers `main`.
- Messages de commit et titres de PR en **anglais**, au format Conventional Commits (les titres de PR deviennent les lignes des notes de Release) : `<type>: <description>`, types `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `chore`, `ci`. `semantic-prs.yml` vérifie le titre des PR et pose le label du type ; `.github/release.yml` classe les notes de Release d'après ces labels.
- Pas de CI de compilation, par choix du mainteneur : ne pas en ajouter sans demande. La vérification est locale : `.githooks/pre-push` lance `Scripts/check.sh` (activé par `git config core.hooksPath .githooks`). Les workflows existants ne gèrent que les labels, les titres de PR et les tickets inactifs.
- **Aucune auto-référence** : pas de `Co-Authored-By: Claude`, pas de mention de l'assistant, dans les commits, PR, tickets ou Releases.
- `gh` est installé et connecté : c'est le moyen d'accéder à GitHub (tickets, PR, Releases).
- Demander avant toute action visible de l'extérieur : push, Release, tag, ticket, commentaire, modification d'une Release existante.

## Vérifier

Les affirmations se vérifient, elles ne s'énoncent pas : lire le code, lancer la commande. Avant de dire qu'un changement est terminé : `./Scripts/check.sh` passe (compilation sans avertissement, `swift test`, traductions, sections des README), et le README est à jour si le changement est visible par l'utilisateur. Ce qui n'a pas pu être testé dans l'app se dit explicitement.
