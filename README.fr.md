<p align="center">
  <img src="Packaging/Icon/AppIcon.svg" width="160" alt="Icône de Recto" />
</p>

<h1 align="center">Recto</h1>

<p align="center">
  <strong>Sélectionnez une signature, une carte de visite ou une liste de participants :<br />
  Recto en fait une fiche Contacts, prête à vérifier.</strong>
</p>

<p align="center">
  🇬🇧 <a href="README.md">English</a> · 🇫🇷 <strong>Français</strong>
</p>

<p align="center">
  <a href="https://github.com/mguyard/Recto/releases/latest"><img src="https://img.shields.io/github/v/release/mguyard/Recto?label=version&color=6D55F0" alt="Dernière version" /></a>
  <a href="https://github.com/mguyard/Recto/releases/latest"><img src="https://img.shields.io/github/release-date/mguyard/Recto?label=publi%C3%A9e%20le&color=6D55F0" alt="Date de la dernière version" /></a>
  <a href="https://github.com/mguyard/Recto/releases"><img src="https://img.shields.io/github/downloads/mguyard/Recto/total?label=t%C3%A9l%C3%A9chargements&color=6D55F0" alt="Téléchargements" /></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%20Tahoe%2B-5A86FF?logo=apple&logoColor=white" alt="macOS 26 Tahoe ou plus récent" />
  <img src="https://img.shields.io/badge/puce-Apple%20Silicon-5A86FF" alt="Mac avec puce Apple" />
  <img src="https://img.shields.io/github/languages/top/mguyard/Recto?color=F05138&logo=swift&logoColor=white" alt="Langage principal" />
  <img src="https://img.shields.io/badge/IA-100%20%25%20sur%20le%20Mac-A447D6" alt="Analyse entièrement locale" />
  <a href="LICENSE"><img src="https://img.shields.io/github/license/mguyard/Recto?color=A447D6" alt="Licence GPL-3.0" /></a>
</p>
<p align="center">
  <a href="https://github.com/mguyard/Recto/issues?q=is%3Aissue+is%3Aopen+label%3Abug"><img src="https://img.shields.io/github/issues-search/mguyard/Recto?query=is%3Aissue%20is%3Aopen%20label%3Abug&label=bugs%20ouverts&color=d73a4a" alt="Bugs ouverts" /></a>
  <a href="https://github.com/mguyard/Recto/issues"><img src="https://img.shields.io/github/issues/mguyard/Recto?label=tickets" alt="Tickets ouverts" /></a>
  <a href="https://github.com/mguyard/Recto/pulls"><img src="https://img.shields.io/github/issues-pr/mguyard/Recto?label=PR" alt="Pull requests ouvertes" /></a>
  <a href="https://github.com/mguyard/Recto/commits/main"><img src="https://img.shields.io/github/last-commit/mguyard/Recto?label=dernier%20commit" alt="Dernier commit" /></a>
</p>

<p align="center">
  <a href="https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg">
    <img src="https://img.shields.io/badge/T%C3%A9l%C3%A9charger-Recto.dmg-6D55F0?style=for-the-badge&logo=apple&logoColor=white" alt="Télécharger Recto.dmg" />
  </a>
  <br />
  <sub>Dernière version · <a href="https://github.com/mguyard/Recto/releases">Toutes les versions et leurs nouveautés</a></sub>
</p>

---

Recto vit dans la barre des menus. Sélectionnez du texte dans n'importe quelle app (un e-mail, une page web, un PDF), appuyez sur **⌃⌘C** : une fiche contact s'ouvre, déjà remplie. Vous vérifiez, vous enregistrez, c'est dans Contacts.

L'analyse se fait **entièrement sur votre Mac**, avec Apple Intelligence et la reconnaissance de texte de macOS. Rien n'est envoyé sur internet.

<p align="center">
  <img src="docs/images/card-fr.png" width="380" alt="Une fiche contact remplie par Recto à partir d'une signature d'e-mail : nom, poste, service et société, prête à enregistrer dans Contacts" />
  <img src="docs/images/people-fr.png" width="380" alt="Un en-tête d'e-mail avec quatre personnes : Recto trouve quatre personnes et propose d'enregistrer quatre contacts" />
</p>

## Sommaire

- [Installation](#installation)
- [Premiers pas](#premiers-pas)
- [Fonctionnalités](#fonctionnalités)
- [Raccourcis](#raccourcis)
- [Réglages](#réglages)
- [Confidentialité](#confidentialité)
- [Dépannage](#dépannage)
- [Mettre à jour ou désinstaller](#mettre-à-jour-ou-désinstaller)
- [Contribuer](#contribuer)

## Installation

**Prérequis :** un Mac avec puce Apple (M1 ou plus récent) sous macOS 26 Tahoe ou plus récent. Apple Intelligence est recommandé (Réglages Système › Apple Intelligence et Siri) ; sans lui, Recto fonctionne avec sa seule analyse locale.

1. [Téléchargez `Recto.dmg`](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), ouvrez-le et glissez **Recto** sur le dossier **Applications**.
2. Lancez Recto. macOS le bloque la première fois, car l'app n'est pas notarisée par Apple :
   ouvrez **Réglages Système › Confidentialité et sécurité**, descendez jusqu'au message sur Recto et cliquez sur **Ouvrir quand même**. C'est à faire une seule fois.
3. L'icône de Recto apparaît dans la barre des menus, en haut de l'écran. L'app n'a pas d'icône dans le Dock.

**Avec [Homebrew](https://brew.sh) :**

```bash
brew tap mguyard/tap
brew trust --cask mguyard/tap/recto   # Homebrew demande de faire confiance aux formules hors de son dépôt officiel
brew install --cask recto
```

L'étape 2 reste nécessaire au premier lancement.

> [!NOTE]
> Recto est signé, mais pas notarisé par Apple (la notarisation demande un abonnement payant). C'est ce qui déclenche l'avertissement au premier lancement.

## Premiers pas

Au premier lancement, Recto ouvre ses réglages, sur l'onglet **Autorisations**. Trois accès sont utiles :

| Autorisation | À quoi elle sert | Quand |
|---|---|---|
| **Accessibilité** | Lire le texte sélectionné dans les autres apps quand vous appuyez sur le raccourci. | Indispensable |
| **Contacts** | Enregistrer les fiches, lister vos comptes et groupes, repérer les doublons. | Indispensable |
| **Enregistrement de l'écran** | Lire une zone de l'écran (OCR). Après l'avoir autorisé, quittez et relancez Recto. | Seulement pour la capture de zone |

Ensuite :

1. Sélectionnez une signature d'e-mail, par exemple.
2. Appuyez sur **⌃⌘C** (ou clic droit › **Services › Créer un contact avec Recto**).
3. La fiche s'ouvre et se complète en direct. Corrigez si besoin, choisissez le compte et le groupe, puis enregistrez.

Recto s'ouvre ensuite automatiquement au démarrage du Mac. Pour l'éviter, décochez **Ouvrir au démarrage du Mac** dans **Réglages › Général**.

## Fonctionnalités

### Captures

- **Texte sélectionné** dans n'importe quelle app, par raccourci ou par le menu Services du clic droit.
- **Zone de l'écran**, lue par reconnaissance de texte : idéal pour une image, une vidéo ou une app qui ne permet pas de sélectionner.
- **Carte de visite photographiée avec l'iPhone** (Caméra de continuité), depuis le menu de Recto.
- **Presse-papiers**, et **glisser-déposer** de texte, d'une image, d'un PDF ou d'une vCard sur l'icône de la barre des menus.

### Analyse

- Une analyse locale instantanée trouve d'abord e-mails, numéros, liens et adresses.
- Apple Intelligence affine ensuite noms, postes, services, sociétés et adresses : les champs se remplissent en direct.
- **Garde-fou :** une valeur proposée par l'IA n'est retenue que si elle figure vraiment dans le texte. Recto n'invente rien.
- **Plusieurs personnes** dans une même sélection (fil d'e-mails, liste de participants) : une fiche par personne, à cocher ou décocher avant l'enregistrement.

### Fiche et enregistrement

- **Téléphones** reconnus (mobile ou fixe), avec le pays déduit de l'indicatif, de l'adresse, du domaine (.fr, .de…) ou de votre pays par défaut. Format international (+33 6 12 34 56 78) en option.
- **Champs** affichés selon un modèle que vous choisissez ; « Ajouter un champ » ajoute n'importe quel autre champ de Contacts.
- **Compte et groupe** par défaut, modifiables sur chaque fiche. Seuls les comptes déjà configurés dans Contacts sont proposés.
- **Doublons** repérés par e-mail, téléphone ou nom. La fusion montre chaque changement (ancien → nouveau), à valider case par case.
- **Extras :** nettoyage des noms en majuscules et des civilités, date « Ajouté depuis… » avec l'app d'origine, logo de l'entreprise comme photo (désactivé par défaut), bouton « Chercher sur LinkedIn ».

### Recherche rapide

**⌃⌘K**, ou un clic sur l'icône, ouvre une recherche dans vos contacts, avec les actions appeler, message, e-mail et copier.

## Raccourcis

| Action | Raccourci par défaut |
|---|---|
| Analyser la sélection | **⌃⌘C** |
| Capturer une zone de l'écran | **⌃⌘X** |
| Rechercher dans les contacts | **⌃⌘K** |

Les trois raccourcis se changent dans **Réglages › Général**.

Sur l'icône de la barre des menus : un **clic** ouvre la recherche, un **clic droit** ouvre le menu (scanner avec l'iPhone, analyser le presse-papiers, nouvelle fiche vide, réglages…), et on peut y **déposer** un texte, une image, un PDF ou une vCard.

## Réglages

| Onglet | Ce qu'on y règle |
|---|---|
| **Général** | Raccourcis, Apple Intelligence et sa durée maximale d'analyse, ouverture au démarrage du Mac, langue de l'interface (français ou anglais). |
| **Contacts** | Compte et groupe par défaut, format des numéros et pays par défaut, nettoyage des noms, date d'ajout, logo de l'entreprise. |
| **Champs** | Les champs toujours affichés sur une nouvelle fiche. |
| **Autorisations** | L'état de chaque accès macOS, avec un bouton pour l'accorder. |

## Confidentialité

- **Tout reste sur le Mac.** L'analyse utilise le modèle Apple Intelligence embarqué et la reconnaissance de texte de macOS. Aucun texte, aucun contact n'est envoyé ailleurs.
- **Aucun accès réseau, sauf une option.** Seule l'option « logo de l'entreprise », désactivée par défaut, télécharge un logo, et uniquement depuis le site de l'entreprise (le domaine de son e-mail). Les domaines personnels comme gmail.com sont ignorés.
- **Pas de statistiques, pas de télémétrie**, pas de vérification de mise à jour en arrière-plan.
- **Sobre :** au repos, Recto n'a ni minuteur ni surveillance. Ce qui sert à une analyse est créé à la demande et libéré à la fermeture de la fiche.
- **Contacts :** Recto ne lit que les champs dont il a besoin. Le champ Note n'est pas accessible (Apple le réserve aux apps disposant d'une autorisation spéciale).

## Dépannage

<details>
<summary><strong>« Créer un contact avec Recto » n'apparaît pas dans le menu Services</strong></summary>

Activez-le dans **Réglages Système › Clavier › Raccourcis clavier › Services › Texte**. Si l'entrée n'y est pas non plus, relancez Recto, puis fermez et rouvrez votre session.
</details>

<details>
<summary><strong>Le service apparaît deux fois</strong></summary>

macOS ajoute une entrée pour chaque copie de `Recto.app` présente sur le disque. Supprimez les copies en trop (par exemple dans Téléchargements, ou une ancienne version restée dans le .dmg monté), puis fermez et rouvrez votre session.
</details>

<details>
<summary><strong>Le raccourci ne fait rien</strong></summary>

Vérifiez que Recto est autorisé dans **Réglages Système › Confidentialité et sécurité › Accessibilité**. Après une mise à jour, macOS peut demander cette autorisation à nouveau : retirez Recto de la liste avec « − », puis ajoutez-le de nouveau. Vérifiez aussi qu'aucune autre app n'utilise le même raccourci ; vous pouvez le changer dans **Réglages › Général**.
</details>

<details>
<summary><strong>Les noms et les postes sont moins bien reconnus</strong></summary>

Apple Intelligence est probablement indisponible : vérifiez qu'il est activé dans **Réglages Système › Apple Intelligence et Siri**, et que son modèle a fini de se télécharger. L'onglet **Général** des réglages de Recto indique s'il est disponible. Sans lui, e-mails, numéros et adresses restent fiables.
</details>

<details>
<summary><strong>La capture de zone affiche un écran vide</strong></summary>

Autorisez Recto dans **Réglages Système › Confidentialité et sécurité › Enregistrement de l'écran**, puis quittez et relancez Recto.
</details>

Un autre problème ? [Ouvrez un ticket](https://github.com/mguyard/Recto/issues/new/choose).

## Mettre à jour ou désinstaller

**Mettre à jour :** avec Homebrew, lancez `brew upgrade`. Sinon, téléchargez la [dernière version](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), quittez Recto (menu › Quitter Recto) et remplacez l'app dans Applications. Recto ne vérifie pas lui-même les mises à jour : suivez les [versions](https://github.com/mguyard/Recto/releases) (bouton *Watch › Custom › Releases* sur GitHub) pour être prévenu.

**Désinstaller :** avec Homebrew, `brew uninstall --zap --cask recto` retire l'app et ses réglages ; faites ensuite l'étape 3 ci-dessous. Sinon :

1. Dans les réglages de Recto, décochez **Ouvrir au démarrage du Mac**, puis quittez Recto.
2. Mettez `Recto.app` à la corbeille.
3. Retirez Recto de **Réglages Système › Confidentialité et sécurité** : Accessibilité, Contacts et Enregistrement de l'écran.
4. Pour effacer aussi ses réglages, lancez dans le Terminal : `defaults delete com.mguyard.recto`

Les contacts enregistrés restent dans Contacts.

## Contribuer

Les signalements de bugs et les idées sont les bienvenus : [ouvrir un ticket](https://github.com/mguyard/Recto/issues/new/choose), en français ou en anglais. Pour compiler l'app ou proposer une modification, lisez le [guide de contribution](CONTRIBUTING.md) (en anglais). Les échanges suivent le [code de conduite](CODE_OF_CONDUCT.md).

## Licence

Recto est distribué sous licence [GNU GPL v3](LICENSE).
