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
- [App Raccourcis](#app-raccourcis)
- [Serveur MCP](#serveur-mcp)
- [Réglages](#réglages)
- [Autorisations](#autorisations)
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
brew update                           # met à jour la liste des apps de Homebrew
brew tap mguyard/tap
brew trust --cask mguyard/tap/recto   # Homebrew demande de faire confiance aux formules hors de son dépôt officiel
brew install --cask recto
```

L'étape 2 reste nécessaire au premier lancement.

> [!NOTE]
> Recto est signé, mais pas notarisé par Apple (la notarisation demande un abonnement payant). C'est ce qui déclenche l'avertissement au premier lancement.

### Version bêta

Pour essayer les prochaines fonctions avant leur sortie, installez une bêta à la place de la version stable. Elle peut contenir des bugs ; voir [Versions bêta](#versions-bêta) pour les mises à jour, les retours et le retour à la version stable.

- **.dmg :** sur la [page des versions](https://github.com/mguyard/Recto/releases), ouvrez la dernière version marquée « Pre-release », téléchargez son `Recto.dmg` et installez-le comme ci-dessus. Elle remplace la version stable, avec les mêmes réglages et autorisations.
- **Homebrew :**

  ```bash
  brew uninstall --cask recto                # seulement si la version stable est installée avec Homebrew
  brew update
  brew tap mguyard/tap
  brew trust --cask mguyard/tap/recto@beta
  brew install --cask recto@beta
  ```

- **Recto déjà installé :** activez **Recevoir les versions bêta** dans **Réglages › À propos** ; Recto annonce alors les bêta.

## Premiers pas

Au premier lancement, Recto affiche une courte présentation : ce qu'il sait faire, les autorisations à donner et les principaux réglages, chacun avec une démonstration. Les réglages modifiés s'appliquent aussitôt. Vous pouvez la passer, et la revoir depuis **Réglages › Général › Présentation**. Si Recto quitte pendant la présentation (par exemple quand macOS demande de le rouvrir après l'autorisation d'Enregistrement de l'écran), elle reprend à la même page au lancement suivant. Quatre accès sont utiles (détails dans [Autorisations](#autorisations)) :

| Autorisation | À quoi elle sert | Quand |
|---|---|---|
| **Accessibilité** | Lire le texte sélectionné dans les autres apps quand vous appuyez sur le raccourci. | Indispensable |
| **Contacts** | Enregistrer les fiches, lister vos comptes et groupes, repérer les doublons. | Indispensable |
| **Enregistrement de l'écran** | Lire une zone de l'écran (OCR). Après l'avoir autorisé, quittez et relancez Recto. | Seulement pour la capture de zone |
| **Automatisation › Contacts** | Mettre à jour, par l'app Contacts, une fiche qui a une note (c'est le cas de toutes les fiches Exchange). macOS le demande la première fois. | Seulement pour mettre à jour une telle fiche |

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
- **Codes QR** : quand une carte, une image ou un PDF porte un code QR de contact (vCard ou MeCard), Recto reprend ses valeurs exactes, sans analyse. Un code QR contenant un lien (profil LinkedIn, site) est ajouté au texte.
- **Presse-papiers**, et **glisser-déposer** de texte, d'une image, d'un PDF ou d'une vCard sur l'icône de la barre des menus.

### Analyse

- Une analyse locale instantanée trouve d'abord e-mails, numéros, liens et adresses.
- Apple Intelligence affine ensuite noms, postes, services, sociétés et adresses : les champs se remplissent en direct.
- **Garde-fou :** une valeur proposée par l'IA n'est retenue que si elle figure vraiment dans le texte. Recto n'invente rien.
- **Plusieurs personnes** dans une même sélection (fil d'e-mails, liste de participants) : une fiche par personne, à cocher ou décocher avant l'enregistrement.
- **Plus tard :** le bouton jaune d'une fiche (ou ⌘M) la garde pour plus tard, même si vous quittez Recto ou redémarrez le Mac ; une analyse en cours continue. Le panneau de la barre des menus montre les cinq dernières fiches en attente de validation, et une notification prévient quand l'une d'elles est prête. Au-delà de cinq, **Tout afficher** ouvre la fenêtre **Fiches en attente** : filtres, **Rejeter la sélection…**, et **Tout approuver (sans doublon)**, qui enregistre d'un coup (et annule d'un coup) toutes les fiches prêtes dont la personne n'est pas déjà dans Contacts, ou dont vous avez déjà tranché le doublon dans la fiche. Sélectionnez plusieurs fiches (⌘-clic, ⇧-clic) pour les rejeter ensemble, ou pour n'approuver qu'elles avec **Approuver la sélection** : les mêmes règles s'appliquent. Un double-clic ouvre une fiche pour la relire. Le bouton rouge d'une fiche la rejette.

### Fiche et enregistrement

- **Téléphones** reconnus (mobile ou fixe), avec le pays déduit de l'indicatif, de l'adresse, du domaine (.fr, .de…) ou de votre pays par défaut. Format international (+33 6 12 34 56 78) en option.
- **Champs** affichés selon un modèle que vous choisissez ; « Ajouter un champ » ajoute n'importe quel autre champ de Contacts.
- **Compte et groupe** par défaut, modifiables sur chaque fiche. Seuls les comptes déjà configurés dans Contacts sont proposés.
- **Doublons** repérés par e-mail, téléphone ou nom. La fusion montre chaque changement (ancien → nouveau), à valider case par case. Quand la personne a des fiches liées dans plusieurs comptes (iCloud et Exchange, par exemple), la fiche affiche **Fiches liées dans …** et le menu **Compte**, en bas, choisit la fiche à mettre à jour, marquée **(fiche existante)** : par défaut celle qui contient l'e-mail ou le numéro reconnu, sinon celle de votre compte. Choisir un compte sans fiche y crée une nouvelle fiche. Les numéros de standard et de fax, partagés par toute une entreprise, sont ignorés ; quand seul le numéro correspond et que le nom diffère, Recto propose une nouvelle fiche plutôt que de mettre à jour l'existante. Le logo de l'entreprise complète une fiche sans photo ; une photo existante n'est remplacée que si vous cliquez sur **Remplacer la photo par le logo**, et **Rétablir la photo d'origine** la remet tant que la fiche n'est pas enregistrée.
- **Nettoyage des doublons** (désactivé par défaut, **Réglages › Contacts › Fiches de la même personne dans d'autres comptes**). Quand vous enregistrez une personne qui a aussi des fiches dans d'autres comptes (fiches liées, ou autre contact avec le même e-mail ou numéro ; jamais d'après le nom seul), Recto peut supprimer ces autres fiches pour ne garder que celle que vous enregistrez : **Demander** les liste d'abord, avec **Ouvrir dans Contacts** ; **Supprimer** le fait aussitôt ; **Garder** (par défaut) ne supprime jamais rien. La fiche affiche alors une **Fiche réunie** avec toutes les valeurs de toutes les fiches et du texte analysé, chacune avec sa provenance : décochez ce que vous ne gardez pas, valeurs de la fiche gardée comprises, et choisissez dans un menu la valeur à garder quand un champ diffère. Choisir dans le menu **Compte** un compte où la personne n'a pas de fiche l'y déplace. Rien n'est supprimé avant l'enregistrement. Les notes ne peuvent pas être reprises (Apple les réserve). **Annuler** rend à la fiche gardée ses valeurs et recrée les fiches supprimées, sans leur note et sans les lier. Jamais pour les fiches de l'assistant, **Tout approuver** ni Raccourcis.
- **Annuler :** après l'enregistrement, la confirmation propose **Annuler** quelques secondes, et le menu de Recto garde le dernier enregistrement jusqu'au suivant. Les contacts créés sont supprimés, les fiches mises à jour retrouvent leurs valeurs d'avant ; une fiche modifiée entre-temps dans Contacts n'est pas touchée.
- **Extras :** nettoyage des noms en majuscules et des civilités, date « Ajouté depuis… » avec l'app d'origine, logo de l'entreprise comme photo (désactivé par défaut), bouton « Chercher sur LinkedIn ».

### Recherche rapide

**⌃⌘K**, ou un clic sur l'icône, ouvre une recherche dans vos contacts, avec les actions appeler, message, e-mail et copier.

## Raccourcis

| Action | Raccourci par défaut |
|---|---|
| Analyser la sélection | **⌃⌘C** |
| Capturer une zone de l'écran | **⌃⌘X** |
| Rechercher dans les contacts | **⌃⌘K** |

Les trois raccourcis se changent dans **Réglages › Raccourcis**.

Sur l'icône de la barre des menus : un **clic** ouvre la recherche, un **clic droit** ouvre le menu (scanner avec l'iPhone, analyser le presse-papiers, nouvelle fiche vide, réglages…), et on peut y **déposer** un texte, une image, un PDF ou une vCard.

## App Raccourcis

Recto ajoute quatre actions à l'app Raccourcis (cherchez « Recto » dans la liste des actions) :

| Action | Ce qu'elle fait |
|---|---|
| **Créer un contact à partir d'un texte** | Ouvre une fiche Recto remplie à partir du texte, à relire avant d'enregistrer. |
| **Créer un contact à partir d'une image ou d'un fichier** | Lit une photo de carte de visite, une capture d'écran, un PDF ou une vCard (texte et codes QR, lus sur le Mac), puis ouvre une fiche. |
| **Extraire les coordonnées** | Renvoie les noms, postes, sociétés, e-mails, numéros et adresses trouvés dans le texte, un résultat par personne, sans rien enregistrer. |
| **Enregistrer les contacts d'un texte** | Crée directement les contacts dans votre compte par défaut, sans fiche à relire. Groupe facultatif ; les personnes déjà dans Contacts sont ignorées par défaut. Ne met jamais à jour une fiche existante. |

Quelques idées :

- **Depuis le menu Partager.** Un raccourci qui reçoit du texte et lance *Créer un contact à partir d'un texte*, affiché dans le menu Partager : sélectionnez une signature dans Mail, Notes ou Safari, puis **Partager › votre raccourci**.
- **Cartes de visite de Photos.** *Sélectionner des photos* → *Répéter avec chaque élément* → *Créer un contact à partir d'une image ou d'un fichier* : une fiche par photo, à relire.
- **Après un salon.** Pour un album de cartes de visite photographiées : *Rechercher des photos* (cet album) → *Répéter avec chaque élément* → *Extraire le texte de l'image* → *Enregistrer les contacts d'un texte* avec le groupe « Salon ». Tout le monde rejoint le groupe sans ouvrir de fenêtre, et le menu de Recto permet encore d'annuler le dernier lot.
- **Participants d'une réunion.** Collez la liste des participants d'une invitation dans *Enregistrer les contacts d'un texte* avec un groupe : un contact par personne, en ignorant ceux déjà dans Contacts.
- **Relance sans contact.** *Extraire les coordonnées* → *Ajouter un nouveau rappel* « Relancer *Nom complet* », ou une ligne dans un tableau Numbers : les coordonnées servent sans créer de contact.
- **Avec Siri.** Un raccourci nommé « Nouveau contact du presse-papiers » (*Obtenir le presse-papiers* → *Créer un contact à partir d'un texte*) se lance en disant son nom à Siri.

L'analyse est la même que pour une fiche : règles locales, puis Apple Intelligence si elle est activée. Rien ne quitte le Mac.

## Serveur MCP

Recto peut recevoir des signatures d'un assistant IA qui tourne sur ce Mac (Claude Desktop, Claude Code, Codex, Cursor…), par le [Model Context Protocol](https://modelcontextprotocol.io). L'assistant lit vos e-mails, envoie les signatures à Recto, vous montre les fiches que Recto en a tirées et enregistre celles que vous acceptez. Recto analyse chaque texte sur le Mac, comme n'importe quelle fiche, et l'assistant ne peut jamais modifier un champ.

**Mise en place :**

1. Activez **Réglages › MCP › Activer le serveur MCP**.
2. Dans le même panneau, sous **Configurer votre assistant**, choisissez votre assistant (JSON pour Claude Desktop, Cursor et la plupart des autres ; Claude Code ; Codex), copiez la configuration avec le bouton, ajoutez-la à l'assistant, puis relancez-le.

**Ce que l'assistant peut faire :**

| Outil | Ce qu'il fait |
|---|---|
| `submit_signatures` | Envoie jusqu'à 200 textes bruts. Recto les analyse un par un, sans fenêtre, et garde les fiches en attente de validation. |
| `list_cards` | Liste les fiches en attente de validation (envoyées par l'assistant ou gardées pour plus tard par vous), les textes en cours d'analyse, et les fiches enregistrées ou rejetées depuis 7 jours. |
| `get_card` | Lit une fiche telle que Recto l'a produite, avec le contact existant si la personne est déjà dans Contacts. |
| `approve_cards` | Enregistre les fiches telles que Recto les a produites, en un seul enregistrement annulable depuis le menu de Recto. Une fiche dont la personne est déjà dans Contacts est refusée tant que vous ne l'avez pas tranchée dans Recto. |
| `reject_cards` | Supprime des fiches. |

Vous pouvez aussi relire vous-même les fiches de l'assistant : elles apparaissent dans **En attente de validation** avec la marque de l'assistant, et une notification prévient quand un lot est analysé.

**Options :** **Approuver automatiquement** enregistre les fiches de l'assistant dès leur analyse, sauf les personnes déjà dans Contacts, qui attendent toujours votre validation. **Compte** et **Groupe** choisissent où vont ces contacts (les comptes Exchange n'ont pas de groupes sur macOS).

**Confidentialité :** l'assistant parle à `recto-mcp`, un petit programme rangé dans Recto.app, par son entrée et sa sortie standard : aucun port n'est ouvert et Recto n'envoie rien sur le réseau. Les textes sont gardés dans le dossier de Recto jusqu'à votre décision (voir [Confidentialité](#confidentialité)). L'assistant, lui, peut envoyer vos e-mails à son fournisseur : vérifiez ses propres réglages.

## Réglages

La fenêtre de réglages a une barre latérale, une section par thème :

| Section | Ce qu'on y règle |
|---|---|
| **Général** | Ouverture au démarrage du Mac, langue de l'interface (français ou anglais), présentation. |
| **Raccourcis** | Les trois raccourcis clavier, et le menu Services. |
| **Analyse** | Apple Intelligence et sa durée maximale d'analyse. |
| **Contacts** | Compte par défaut, nettoyage des doublons dans d'autres comptes, et groupe par défaut de chaque compte. |
| **Numéros de téléphone** | Format international et pays par défaut. |
| **Nettoyage et compléments** | Noms en majuscules, date d'ajout, logo de l'entreprise. |
| **Champs** | Les champs toujours affichés sur une nouvelle fiche. |
| **MCP** | Le serveur MCP, l'approbation automatique, le compte et le groupe des contacts de l'assistant, la configuration à copier dans votre assistant. |
| **Autorisations** | L'état de chaque accès macOS, avec un bouton pour l'accorder. |
| **À propos** | La version installée, les nouvelles versions, la recherche automatique des mises à jour et **Recevoir les versions bêta**. |

## Autorisations

Recto demande quatre autorisations à macOS. Chacune ne sert qu'à ce qui est décrit ici, au moment où vous utilisez la fonction correspondante. Vous pouvez les vérifier et les modifier dans **Réglages › Autorisations** de Recto, ou dans **Réglages Système › Confidentialité et sécurité**.

| Autorisation | Ce que Recto en fait | Ce que Recto ne fait pas | Sans elle |
|---|---|---|---|
| **Accessibilité** | Lit le texte sélectionné dans l'app au premier plan, seulement quand vous appuyez sur le raccourci. | Lire autre chose, enregistrer les touches, surveiller l'écran. | Le raccourci ne peut pas lire la sélection. Le menu Services, le glisser-déposer et le presse-papiers fonctionnent toujours. |
| **Contacts** | Enregistre les fiches que vous validez, liste vos comptes et groupes, repère les doublons, affiche les contacts récents dans la recherche. | Lire le champ Note (Apple le réserve), envoyer des contacts ailleurs, modifier une fiche sans votre clic. | Recto ne peut rien enregistrer. |
| **Enregistrement de l'écran** | Lit la zone que vous tracez lors d'une capture d'écran. | Faire des captures de lui-même ou garder une image. | La capture de zone donne une image vide. Le reste fonctionne. |
| **Automatisation › Contacts** | Met à jour, par l'app Contacts, une fiche qui a une note (c'est le cas de toutes les fiches Exchange). | Lire ou modifier la note, toucher à d'autres fiches, piloter une autre app. | Les fiches avec une note ne peuvent pas être mises à jour. Les nouvelles fiches s'enregistrent normalement. |

macOS demande l'Accessibilité, Contacts et l'Enregistrement de l'écran la première fois que Recto en a besoin, depuis **Réglages › Autorisations**. Il demande l'Automatisation la première fois que vous mettez à jour une fiche qui a une note.

### Pourquoi Recto passe par l'app Contacts

Depuis macOS 26, macOS refuse qu'une app modifie un contact qui a une note, **même vide, et même si l'app ne la lit jamais**, sauf si elle a une autorisation spéciale qu'Apple n'accorde que sur demande. L'enregistrement échoue avec « Cocoa erreur 134092 ». Exchange ajoute une note à chaque contact qu'il synchronise : sans détour, aucune fiche Exchange ne pourrait être complétée.

L'app Contacts, elle, a cette autorisation. Quand macOS refuse une mise à jour, Recto demande à l'app Contacts d'appliquer les mêmes changements (en AppleScript, d'où l'autorisation Automatisation). La note reste telle quelle. L'app Contacts s'ouvre en arrière-plan le temps de la mise à jour, et Recto la referme si elle n'était pas déjà ouverte.

Ce chemin a deux limites. L'app Contacts n'accepte que sa propre liste de messageries : un compte Teams, Slack ou WhatsApp ne peut pas être ajouté ainsi. La prononciation du nom de la société ne peut pas non plus être écrite. Dans ce cas, la confirmation indique ce qui a été laissé de côté.

Le bug a été trouvé et documenté par [takaaki024](https://blog.takaaki024.com/posts/2026-10-20-contacts-with-a-note-cant-be-saved/). Il est signalé à Apple (FB23452026, [discussion sur les forums développeurs](https://developer.apple.com/forums/thread/847426)). Recto le suit dans le [ticket n° 4](https://github.com/mguyard/Recto/issues/4), pour retirer ce détour quand Apple l'aura corrigé.

## Confidentialité

- **Tout reste sur le Mac.** L'analyse utilise le modèle Apple Intelligence embarqué et la reconnaissance de texte de macOS. Aucun texte, aucun contact n'est envoyé ailleurs.
- **Réseau : deux usages, rien d'autre.**
  - L'option « logo de l'entreprise », désactivée par défaut, télécharge un logo, et uniquement depuis le site de l'entreprise (le domaine de son e-mail, ou le site vers lequel ce domaine redirige). Les domaines personnels comme gmail.com sont ignorés.
  - La recherche des mises à jour lit la liste publique des versions de Recto sur GitHub, au lancement puis au plus une fois par jour, quand vous ouvrez le menu ou les réglages. Rien n'est envoyé à part la requête elle-même. Désactivable dans **Réglages › À propos**. Avec **Recevoir les versions bêta**, la même requête lit les dernières versions, bêta comprises.
- **Serveur MCP :** désactivé par défaut. Un assistant du Mac parle à `recto-mcp` par son entrée et sa sortie standard ; aucun port n'est ouvert. Pour chaque fiche traitée, Recto garde 7 jours une trace sans coordonnées (identifiant, issue, nom), pour que l'assistant sache ce qu'elle est devenue.
- **Pas de statistiques, pas de télémétrie.**
- **Sobre :** au repos, Recto n'a ni minuteur ni surveillance. Ce qui sert à une analyse est créé à la demande et libéré à la fermeture de la fiche.
- **Fiches en attente de validation** : elles sont gardées sur le Mac, dans le dossier de Recto (`~/Library/Application Support/com.mguyard.recto/Queue`), lisibles par votre seul compte utilisateur. Chacune est supprimée dès qu'elle est enregistrée ou rejetée.
- **Contacts :** Recto ne lit que les champs dont il a besoin. Le champ Note n'est pas accessible (Apple le réserve aux apps disposant d'une autorisation spéciale). Depuis macOS 26, macOS refuse aussi à ces apps de modifier une fiche qui a une note, et Exchange en ajoute une à chaque fiche : Recto demande alors à l'app Contacts d'appliquer les changements. La note n'est ni lue ni modifiée.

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

Vérifiez que Recto est autorisé dans **Réglages Système › Confidentialité et sécurité › Accessibilité**. Après une mise à jour, macOS peut demander cette autorisation à nouveau : retirez Recto de la liste avec « − », puis ajoutez-le de nouveau. Vérifiez aussi qu'aucune autre app n'utilise le même raccourci ; vous pouvez le changer dans **Réglages › Raccourcis**.
</details>

<details>
<summary><strong>Les noms et les postes sont moins bien reconnus</strong></summary>

Apple Intelligence est probablement indisponible : vérifiez qu'il est activé dans **Réglages Système › Apple Intelligence et Siri**, et que son modèle a fini de se télécharger. L'onglet **Général** des réglages de Recto indique s'il est disponible. Sans lui, e-mails, numéros et adresses restent fiables.
</details>

<details>
<summary><strong>La capture de zone affiche un écran vide</strong></summary>

Autorisez Recto dans **Réglages Système › Confidentialité et sécurité › Enregistrement de l'écran**, puis quittez et relancez Recto.
</details>

<details>
<summary><strong>La mise à jour d'une fiche existante échoue</strong></summary>

Les fiches qui ont une note (toutes les fiches Exchange) sont mises à jour par l'app Contacts. Autorisez Recto à piloter Contacts dans **Réglages Système › Confidentialité et sécurité › Automatisation**. L'app Contacts n'accepte que sa propre liste de messageries : un compte Teams ou Slack, par exemple, n'est pas ajouté, et la confirmation le signale.
</details>

Un autre problème ? [Ouvrez un ticket](https://github.com/mguyard/Recto/issues/new/choose).

## Mettre à jour ou désinstaller

**Mettre à jour :** avec Homebrew, lancez `brew update && brew upgrade` (sans `brew update`, Homebrew peut ne pas encore voir la nouvelle version). Sinon, téléchargez la [dernière version](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), quittez Recto (menu › Quitter Recto) et remplacez l'app dans Applications. Quand une nouvelle version sort, le menu de Recto l'annonce, et **Réglages › À propos** propose de la télécharger (ou la commande `brew update && brew upgrade recto`, avec un bouton pour la copier, si vous avez installé avec Homebrew). La version installée est affichée en bas du menu et dans **Réglages › À propos**.

**Désinstaller :** avec Homebrew, `brew uninstall --zap --cask recto` retire l'app et ses réglages ; faites ensuite l'étape 3 ci-dessous. Sinon :

1. Dans les réglages de Recto, décochez **Ouvrir au démarrage du Mac**, puis quittez Recto.
2. Mettez `Recto.app` à la corbeille.
3. Retirez Recto de **Réglages Système › Confidentialité et sécurité** : Accessibilité, Contacts, Enregistrement de l'écran et Automatisation.
4. Pour effacer aussi ses réglages, lancez dans le Terminal : `defaults delete com.mguyard.recto`

Les contacts enregistrés restent dans Contacts.

### Versions bêta

Les bêta permettent d'essayer les prochaines fonctions avant tout le monde. Elles peuvent contenir des bugs : signalez-les dans un [retour sur la bêta](https://github.com/mguyard/Recto/issues/new?template=beta_feedback.yml). Une bêta remplace la version stable et garde vos réglages et vos autorisations.

- **Recevoir les bêta :** activez **Recevoir les versions bêta** dans **Réglages › À propos** : Recto annonce alors aussi les bêta. Pour installer une bêta (.dmg ou Homebrew), voir [Version bêta](#version-bêta) dans Installation ; avec Homebrew, `brew update && brew upgrade` la met ensuite à jour comme d'habitude.
- **Pendant que vous utilisez une bêta,** Recto propose les bêta suivantes et la version stable qui les suit, même réglage désactivé. Avec Homebrew, `recto@beta` passe lui aussi à la version stable.
- **Revenir à la version stable :** désactivez le réglage, puis installez la [dernière version stable](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg) par-dessus la bêta. Avec Homebrew : `brew uninstall --cask recto@beta && brew install --cask recto`. Les données qu'une bêta a enregistrées dans un format plus récent sont ignorées par une version plus ancienne, jamais supprimées.

## Contribuer

Les signalements de bugs et les idées sont les bienvenus : [ouvrir un ticket](https://github.com/mguyard/Recto/issues/new/choose), en français ou en anglais. Pour compiler l'app ou proposer une modification, lisez le [guide de contribution](CONTRIBUTING.md) (en anglais). Les échanges suivent le [code de conduite](CODE_OF_CONDUCT.md).

## Licence

Recto est distribué sous licence [GNU GPL v3](LICENSE).
