# Recto

Sélectionnez une signature, une carte de visite ou une liste de participants n'importe où sur le Mac : Recto en tire une fiche contact prête à vérifier, puis l'enregistre dans Contacts.

L'analyse se fait entièrement sur le Mac, avec Apple Intelligence (modèle embarqué) et Vision pour la lecture des images.

## Ce que fait l'app

- **Captures**
  - Sélection de texte dans n'importe quelle app, via un raccourci global (⌃⌘C par défaut) ou le menu Services du clic droit.
  - Zone de l'écran, lue par OCR (⌃⌘X).
  - Carte de visite photographiée avec l'iPhone (Caméra de continuité).
  - Presse-papiers, et glisser-déposer de texte, d'une image, d'un PDF ou d'une vCard sur l'icône de la barre des menus.
- **Analyse**
  - Une analyse locale instantanée trouve les e-mails, numéros, liens et adresses.
  - Apple Intelligence affine ensuite noms, postes, services, sociétés et adresses. Les champs se remplissent en direct, sous un halo animé.
  - Garde-fou : une valeur proposée par l'IA n'est retenue que si elle figure vraiment dans le texte.
- **Plusieurs personnes** dans une même sélection (fil d'e-mails, liste de participants) : une fiche par personne, à cocher ou décocher avant l'enregistrement.
- **Téléphones**
  - Format international (+33 6 12 34 56 78) en option.
  - Pays déduit, dans l'ordre : indicatif présent, pays de l'adresse, domaine (.fr, .de…), puis pays par défaut.
  - Le type de ligne (mobile ou fixe) est reconnu.
- **Fiche**
  - Les champs affichés suivent un modèle modifiable dans les Réglages, parmi tous les champs de Contacts.
  - « Ajouter un champ » ajoute n'importe quel autre champ à la volée.
- **Destination**
  - Compte par défaut (uniquement ceux déjà configurés dans Contacts), modifiable sur chaque fiche.
  - Groupe par défaut pour chaque compte qui gère les groupes. Ce n'est pas le cas d'Exchange sur macOS : l'option y est grisée.
- **Doublons** : un contact existant est repéré par son e-mail, son téléphone ou son nom. La fusion détaillée montre chaque changement (ancien → nouveau) avec une case à cocher.
- **Extras**
  - Date « Ajouté depuis Outlook » sur la fiche.
  - Logo de l'entreprise comme photo, récupéré uniquement sur son propre site (désactivé par défaut).
  - Bouton « Chercher sur LinkedIn » : quand vous copiez ensuite le lien du profil, Recto propose de l'ajouter.
  - Nettoyage des noms en majuscules et des civilités.
- **Recherche rapide** : un clic sur l'icône (ou ⌃⌘K) ouvre la recherche dans vos contacts, avec actions appeler, message, e-mail et copier.
- **Langues** : interface en anglais et en français, qui suit la langue du système ou celle choisie dans les Réglages.

## Sobriété

Au repos, Recto n'a ni minuteur, ni surveillance, ni accès réseau : seulement l'icône et les raccourcis en attente.

Tout ce qui sert à une analyse est créé à la demande et libéré à la fermeture de la fiche : modèle IA, métadonnées téléphoniques, détecteurs, liste de contacts de la recherche, fenêtres et animations.

## Prérequis

- Mac avec puce Apple (M1 ou plus récent), macOS 26 Tahoe ou plus récent.
- Apple Intelligence activé (Réglages Système › Apple Intelligence et Siri). Sans lui, Recto fonctionne avec ses seules règles locales.
- Xcode 26, ou plus récent, installé depuis l'App Store. Une fois installé, lancez :
  ```bash
  sudo xcode-select -s /Applications/Xcode.app
  ```

## Compiler et installer

```bash
cd Recto
./Scripts/build-app.sh --install
```

Le script compile, assemble `Recto.app`, la signe, l'installe dans `~/Applications`, puis la lance. Au premier lancement, la fenêtre des autorisations s'ouvre :

1. **Accessibilité** : pour lire le texte sélectionné dans les autres apps.
2. **Contacts** : pour enregistrer les fiches, lister comptes et groupes, et repérer les doublons.
3. **Enregistrement de l'écran** : demandé seulement à la première capture de zone.

### Signature et autorisations

Sans certificat, l'app est signée localement (ad hoc). macOS peut alors redemander l'accès Accessibilité après chaque recompilation : retirez Recto de la liste dans Réglages Système, puis ajoutez-le à nouveau.

Avec un certificat **Apple Development**, l'autorisation est conservée d'un build à l'autre. Il est gratuit : Xcode › Réglages › Comptes, ajoutez votre compte Apple, puis « Manage Certificates » › « + ». Le script le détecte automatiquement.

### Menu Services

Si « Créer un contact avec Recto » n'apparaît pas dans le clic droit › Services, activez-le dans Réglages Système › Clavier › Raccourcis clavier › Services › Texte.

## Créer un .dmg d'installation

```bash
./Scripts/build-app.sh --dmg
```

Le script produit `dist/Recto-1.0.dmg`. À l'ouverture, la fenêtre montre `Recto.app` à côté d'un raccourci vers Applications : on installe en glissant l'app dessus, comme n'importe quelle app Mac. Le numéro de version vient de `CFBundleShortVersionString` dans `Packaging/Info.plist`. Les options se combinent : `--dmg --install` crée le .dmg et installe l'app sur ce Mac.

**Sur un autre Mac**, tout dépend du certificat utilisé pour signer :

- **Sans certificat, ou avec Apple Development** : macOS bloque l'app au premier lancement. Pour l'autoriser, il faut ouvrir Réglages Système › Confidentialité et sécurité, puis cliquer sur « Ouvrir quand même ». C'est suffisant pour vos propres Mac.
- **Avec Developer ID** (Apple Developer Program, 99 €/an) et notarisation : l'app s'ouvre sans aucun avertissement, sur n'importe quel Mac.

Pour notariser, enregistrez une seule fois vos identifiants dans le trousseau :

```bash
xcrun notarytool store-credentials recto --apple-id vous@exemple.com --team-id ABCDE12345
```

Puis lancez :

```bash
NOTARY_PROFILE=recto ./Scripts/build-app.sh --dmg
```

Le script signe alors avec le certificat Developer ID, envoie le .dmg à Apple, attend la validation et y agrafe le ticket de notarisation.

### Publier une Release GitHub

1. Augmentez `MARKETING_VERSION` dans `project.yml`, puis commitez et poussez sur `main`.
2. Lancez :

   ```bash
   ./Scripts/release.sh            # ou --draft pour relire la Release avant de la publier
   ```

Le script vérifie que `main` est propre et à jour, et qu'un certificat est disponible. Il construit le .dmg avec `build-app.sh --dmg`, crée le tag `v<version>` et publie la Release avec le .dmg en pièce jointe. Les notes contiennent les instructions d'installation (« Ouvrir quand même », puisque l'app n'est pas notarisée), l'empreinte SHA-256 du .dmg et la liste des changements générée par GitHub. Il faut [GitHub CLI](https://cli.github.com) connecté (`gh auth login`).

## Icône Liquid Glass (Icon Composer)

L'icône existe en deux versions :

- **`Packaging/AppIcon.icon`** : la version Liquid Glass, avec les reflets et les variantes sombre, teintée et transparente de macOS 26. Le script la compile avec `actool` (fourni avec Xcode) et l'intègre à l'app dans `Assets.car`.
- **`Packaging/AppIcon.icns`** : la version classique, toujours incluse en secours.

Pour retoucher l'icône Liquid Glass, ouvrez `Packaging/AppIcon.icon` dans Icon Composer. L'outil est livré avec Xcode 26 ; on le trouve aussi dans Xcode › Open Developer Tool. Enregistrez, puis relancez le script.

Les calques séparés sont dans `Packaging/Icon/Layers/`. Ils servent si vous préférez repartir de zéro dans Icon Composer. Chaque SVG fait 1024 × 1024 et place déjà son dessin au bon endroit : importez-les sans les déplacer.

| Groupe (de haut en bas) | Calques | Réglages conseillés |
|---|---|---|
| Sparkles | `sparkles.svg` | Liquid Glass activé, ombre chromatique, translucidité 40 % |
| Card | `selection.svg`, `details.svg`, `card.svg` | éclairage combiné, ombre naturelle, translucidité 15 % |
| Background text | `text-lines.svg` | opacité 16 %, sans ombre |

Fond :

- **Clair** : dégradé linéaire de `#5A86FF` (en haut à gauche) à `#9B49DD` (en bas à droite).
- **Sombre** : dégradé de `#26306E` à `#4A2366`.

Pour regénérer les calques et `AppIcon.icon` depuis le code, lancez `python3 Scripts/make_icon_layers.py`. Le dessin source complet est `Packaging/Icon/AppIcon.svg`.

## Tester dans Xcode

Le projet Xcode est décrit dans `project.yml` et généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

```bash
brew install xcodegen      # une seule fois
cd Recto
xcodegen                   # crée Recto.xcodeproj
open Recto.xcodeproj
```

Ensuite, ⌘R compile et lance l'app sous le débogueur. Points d'arrêt, console et Instruments (mémoire, CPU) fonctionnent comme pour n'importe quelle app.

- **Schéma « Recto »** : l'interface suit la langue du système.
- **Schéma « Recto EN »** : l'interface est forcée en anglais, pour vérifier les traductions.
- **Aperçus** : ouvrez `Sources/Recto/UI/Previews.swift`, puis le canvas (⌥⌘↩). Chaque écran s'affiche avec des données d'exemple, sans lancer l'app ni toucher à vos contacts : fiche analysée, analyse en cours, plusieurs personnes, doublon, LinkedIn, recherche, réglages, iPhone.

Bon à savoir :

- **Identifiant distinct.** La version lancée depuis Xcode s'appelle `com.mguyard.recto.debug`. Elle a ses propres réglages et ses propres autorisations macOS. Elle ne s'inscrit pas non plus à l'ouverture de session. Quittez la version installée pendant vos tests : deux Recto ouverts se disputent les mêmes raccourcis clavier.
- **Pas d'icône dans le Dock.** C'est une app de barre des menus : cherchez son icône en haut de l'écran. Le bouton Stop de Xcode la quitte.
- **Signature.** Par défaut, l'app est signée localement. Elle se lance sans compte développeur, mais macOS redemande l'accès Accessibilité après chaque compilation. Pour garder les autorisations, signez avec un certificat et déclarez-le dans `Packaging/Local.xcconfig` (ignoré par git), puis relancez `xcodegen` :

  ```
  CODE_SIGN_STYLE = Manual
  CODE_SIGN_IDENTITY = Recto Code Signing
  DEVELOPMENT_TEAM =
  ```

  `Recto Code Signing` est un certificat auto-signé, gratuit, rangé dans le trousseau de session. `Scripts/build-app.sh` l'utilise aussi, à défaut d'un certificat Developer ID ou Apple Development.

  - **Sa clé privée ne va jamais dans git**, même privé : toute app signée avec elle hériterait de l'autorisation Accessibilité donnée à Recto.
  - **Sauvegarde et changement de Mac** : Trousseaux d'accès › « Mes certificats » › clic droit sur « Recto Code Signing » › Exporter, au format `.p12` avec un mot de passe solide. Rangez ce fichier dans un gestionnaire de mots de passe. Sur un autre Mac : double-clic sur le `.p12`, puis dans Trousseaux d'accès, double-clic sur le certificat › Se fier › Signature de code : « Toujours approuver ».
  - **Perdu ?** Un nouveau certificat donne une nouvelle identité : chacun devra autoriser à nouveau l'Accessibilité, une fois.
- **Modifier le projet.** Changez `project.yml`, pas `Recto.xcodeproj`, puis relancez `xcodegen`. Les fichiers Swift ajoutés dans `Sources/Recto` sont repris automatiquement.

Pour une simple vérification de compilation, sans XcodeGen, vous pouvez aussi ouvrir `Package.swift` dans Xcode. Le binaire obtenu n'est toutefois pas une vraie app (ni Info.plist, ni traductions, ni icône) : l'accès à Contacts et le menu Services ne marcheront pas. Pour tester l'app complète, utilisez `Recto.xcodeproj` ou `./Scripts/build-app.sh --install`.

## Développement

```
Sources/Recto/
  App/        lancement, contrôleur central, réglages, traductions
  Analysis/   règles locales, Apple Intelligence, téléphones, pays
  Capture/    raccourcis globaux, lecture de la sélection, OCR
  Contacts/   comptes, groupes, doublons, fusion, logo
  Model/      brouillon de fiche, catalogue de champs
  UI/         fiche, recherche, réglages, effets, aperçus Xcode
Packaging/    Info.plist, droits, signature (.xcconfig), icônes (.icon et .icns), traductions
Scripts/      build-app.sh, check-l10n.py, make_icon_layers.py
project.yml   description du projet Xcode (XcodeGen)
Package.swift paquet Swift, utilisé par build-app.sh
```

La version de l'app se règle à un seul endroit : `MARKETING_VERSION` dans `project.yml`. Xcode comme `build-app.sh` la reprennent.

### Traductions

Les textes de l'interface sont dans `Packaging/Localization/<langue>.lproj/Localizable.strings`. La clé est le texte anglais du code (`L10n.t("…")`). Après avoir ajouté un texte, vérifiez qu'il est bien traduit :

```bash
python3 Scripts/check-l10n.py --fix-en
```

Pour ajouter une langue, copiez `fr.lproj` (par exemple en `de.lproj`), traduisez les valeurs, puis ajoutez le code de la langue dans `CFBundleLocalizations` de `Packaging/Info.plist`.

### Note sur les notes

Le champ Note de Contacts n'est pas géré : Apple le réserve aux apps disposant d'une autorisation spéciale (`com.apple.developer.contacts.notes`).
