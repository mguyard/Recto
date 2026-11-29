# Logos des comptes

Logos affichés à côté des comptes Contacts (réglages › Contacts, choix du compte sur une fiche).

| Fichier | Compte |
|---|---|
| `gmail.pdf` (ou `.svg`, `.png`) | Comptes Google / Gmail (CardDAV dont le nom contient « Google » ou « Gmail ») |
| `exchange.pdf` (ou `.svg`, `.png`) | Comptes Exchange / Microsoft 365 |

- Format vectoriel de préférence (PDF ou SVG), carré, sans marge excessive : il est affiché en 16 pt.
- PNG accepté s'il n'existe pas de version vectorielle : carré, fond transparent, au moins
  64 × 64 px (256 × 256 idéalement) pour rester net sur écran Retina.
- Utiliser les fichiers officiels des kits presse de Google et Microsoft, dans le respect
  de leurs conditions d'utilisation.
- Fichier absent : l'app garde le symbole système (iCloud garde toujours le sien).

Après ajout ou retrait d'un fichier : relancer `xcodegen`.
