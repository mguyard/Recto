#!/bin/bash
# Publie une Release GitHub de Recto, avec le .dmg en pièce jointe.
#
#   ./Scripts/release.sh            → crée le tag v<version> et publie la Release
#   ./Scripts/release.sh --beta     → publie la bêta suivante (v<version>-beta.N) en préversion
#   ./Scripts/release.sh --draft    → la prépare en brouillon, à relire sur GitHub avant publication
#
# La version vient de MARKETING_VERSION dans project.yml : l'augmenter avant chaque version
# stable. Les bêta d'une version portent le même numéro, suivi de « -beta.N » (N calculé
# d'après les tags existants) ; la version stable vient après elles.
# Le .dmg est construit par build-app.sh --dmg : l'app y est signée avec le certificat
# disponible (« Recto Code Signing » sur ce Mac), le .dmg lui-même ne l'est qu'avec un
# Developer ID. Sans Developer ID, rien n'est notarisé : les notes expliquent comment
# ouvrir l'app sur un autre Mac.
set -euo pipefail

cd "$(dirname "$0")/.."
source Scripts/homebrew-cask.sh
DRAFT=()
BETA=0
for arg in "$@"; do
    case "$arg" in
        --draft) DRAFT=(--draft) ;;
        --beta) BETA=1 ;;
        *) echo "Option inconnue : $arg"; exit 1 ;;
    esac
done

step() { printf "\n\033[1;34m▸ %s\033[0m\n" "$1"; }
fail() { printf "\n\033[1;31m✗ %s\033[0m\n" "$1"; exit 1; }

VERSION="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9][0-9.]*\)"\{0,1\}.*/\1/p' project.yml | head -1)"
[[ -n "$VERSION" ]] || fail "MARKETING_VERSION introuvable dans project.yml."

# --- Vérifications -----------------------------------------------------------
step "Vérifications pour Recto $VERSION"
command -v gh >/dev/null || fail "Installez GitHub CLI : brew install gh"
gh auth status >/dev/null 2>&1 || fail "Connectez GitHub CLI : gh auth login"
[[ "$(git branch --show-current)" == "main" ]] || fail "Placez-vous sur la branche main."
[[ -z "$(git status --porcelain)" ]] || fail "Des modifications ne sont pas commitées."
git fetch --quiet --tags origin
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] \
    || fail "main n'est pas à jour avec origin/main : poussez ou récupérez les commits."
tag_exists() { git rev-parse -q --verify "refs/tags/$1" >/dev/null || gh release view "$1" >/dev/null 2>&1; }

# Dernière version stable publiée (tags sans préversion), pour les notes.
LAST_STABLE="$(git tag -l 'v[0-9]*' | grep -v -e '-' | sort -V | tail -1 || true)"

if (( BETA )); then
    tag_exists "v$VERSION" && fail "Recto $VERSION est déjà publiée : augmentez MARKETING_VERSION dans project.yml."
    LAST_BETA="$(git tag -l "v$VERSION-beta.*" | sed 's/.*-beta\.//' | grep -E '^[0-9]+$' | sort -n | tail -1 || true)"
    BETA_NUMBER=$(( ${LAST_BETA:-0} + 1 ))
    PRERELEASE="beta.$BETA_NUMBER"
    FULL_VERSION="$VERSION-$PRERELEASE"
    TITLE="Recto $VERSION beta $BETA_NUMBER"
    # Notes : depuis la bêta précédente de cette version, sinon depuis la dernière version stable.
    PREVIOUS="${LAST_BETA:+v$VERSION-beta.$LAST_BETA}"
    PREVIOUS="${PREVIOUS:-$LAST_STABLE}"
else
    PRERELEASE=""
    FULL_VERSION="$VERSION"
    TITLE="Recto $VERSION"
    # Notes : depuis la dernière version stable, bêta comprises.
    PREVIOUS="$LAST_STABLE"
fi
TAG="v$FULL_VERSION"
DMG="dist/Recto-$FULL_VERSION.dmg"
tag_exists "$TAG" && fail "$TAG existe déjà : augmentez MARKETING_VERSION dans project.yml."
# Une Release ne doit pas partir en signature ad hoc : l'identité changerait à chaque version.
security find-identity -v -p codesigning \
    | grep -qE '"(Developer ID Application|Apple Development|Recto Code Signing)' \
    || fail "Aucun certificat de signature trouvé : lancez ./Scripts/create-signing-cert.sh (voir CONTRIBUTING.md)."

# --- Construction ---------------------------------------------------------------
RECTO_PRERELEASE="$PRERELEASE" ./Scripts/build-app.sh --dmg
[[ -f "$DMG" ]] || fail "$DMG n'a pas été créé."
# Nom stable sur GitHub : le lien …/releases/latest/download/Recto.dmg du README
# mène ainsi toujours à la dernière version stable (les préversions n'en font pas partie).
ASSET="dist/Recto.dmg"
cp "$DMG" "$ASSET"
SHA256="$(shasum -a 256 "$ASSET" | cut -d' ' -f1)"

# --- Publication ----------------------------------------------------------------
step "Publication de la Release $TAG"
if (( BETA )); then
    CASK="recto@beta"
    BREW_EN="\`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto@beta && brew install --cask recto@beta\`, or \`brew update && brew upgrade\` to update. Homebrew installs one Recto at a time: if your stable version came from Homebrew, run \`brew uninstall --cask recto\` first; your settings and permissions are kept"
    BREW_FR="\`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto@beta && brew install --cask recto@beta\`, ou \`brew update && brew upgrade\` pour mettre à jour. Homebrew n'installe qu'un Recto à la fois : si votre version stable vient de Homebrew, lancez d'abord \`brew uninstall --cask recto\` ; vos réglages et vos autorisations sont conservés"
else
    CASK="recto"
    BREW_EN="\`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto && brew install --cask recto\`, or \`brew update && brew upgrade\` to update"
    BREW_FR="\`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto && brew install --cask recto\`, ou \`brew update && brew upgrade\` pour mettre à jour"
fi
NOTES="$(mktemp)"
trap 'rm -f "$NOTES"' EXIT
: > "$NOTES"
if (( BETA )); then
    cat >> "$NOTES" <<EOF
> [!WARNING]
> **Beta version**, to try the next features before everyone else. It may contain bugs: tell us what you find in a [beta feedback](https://github.com/mguyard/Recto/issues/new?template=beta_feedback.yml).
> It replaces the stable version and keeps your settings and permissions. To go back, install the [latest stable version](https://github.com/mguyard/Recto/releases/latest).
>
> 🇫🇷 **Version bêta**, pour essayer les prochaines fonctions avant tout le monde. Elle peut contenir des bugs : signalez-les dans un [retour sur la bêta](https://github.com/mguyard/Recto/issues/new?template=beta_feedback.yml).
> Elle remplace la version stable et garde vos réglages et vos autorisations. Pour revenir en arrière, installez la [dernière version stable](https://github.com/mguyard/Recto/releases/latest).

EOF
fi
cat >> "$NOTES" <<EOF
## Installation

1. Download \`Recto.dmg\` below, open it and drag **Recto** onto the **Applications** folder.
   With [Homebrew](https://brew.sh): $BREW_EN.
2. The first time you open it, macOS blocks the app, because it is not notarized by Apple. Open **System Settings › Privacy & Security**, then click **Open Anyway** at the bottom of the page. You only need to do this once.
3. Allow **Accessibility** and **Contacts** when Recto asks.

**Requirements:** a Mac with Apple silicon (M1 or later), macOS 26 Tahoe or later. Apple Intelligence is recommended; without it, Recto uses its local analysis only.

<details>
<summary>🇫🇷 Installation en français</summary>

1. Téléchargez \`Recto.dmg\` ci-dessous, ouvrez-le et glissez **Recto** sur le dossier **Applications**.
   Avec [Homebrew](https://brew.sh) : $BREW_FR.
2. Au premier lancement, macOS bloque l'app, car elle n'est pas notarisée par Apple. Ouvrez **Réglages Système › Confidentialité et sécurité**, puis cliquez sur **Ouvrir quand même** en bas de la page. C'est à faire une seule fois.
3. Autorisez l'accès **Accessibilité** et **Contacts** quand Recto le demande.

**Prérequis :** Mac avec puce Apple (M1 ou plus récent), macOS 26 Tahoe ou plus récent. Apple Intelligence est recommandé ; sans lui, Recto se limite à son analyse locale.
</details>

SHA-256 of \`Recto.dmg\`: \`$SHA256\`

EOF
OPTIONS=(--target main --title "$TITLE" --notes-file "$NOTES" --generate-notes)
[[ -n "$PREVIOUS" ]] && OPTIONS+=(--notes-start-tag "$PREVIOUS")
(( BETA )) && OPTIONS+=(--prerelease)
gh release create "$TAG" "$ASSET" "${OPTIONS[@]}" "${DRAFT[@]+"${DRAFT[@]}"}"

printf "\n\033[1;32m✓ %s\033[0m\n" "$(gh release view "$TAG" --json url -q .url)"

# --- Homebrew ---------------------------------------------------------------------
# Les casks (mguyard/homebrew-tap) pointent vers le .dmg de la Release : on y reporte la
# nouvelle version et son empreinte. Une bêta ne met à jour que recto@beta (créé à la première
# bêta) ; une version stable met à jour recto, et recto@beta pour que les testeurs la reçoivent.
# Pas pour un brouillon, dont le .dmg n'est pas encore public.
if (( ${#DRAFT[@]} )); then
    printf "\n  Brouillon : le cask Homebrew %s n'est pas mis à jour. Après publication, reportez\n" "$CASK"
    printf "  à la main la version %s et le SHA-256 %s.\n" "$FULL_VERSION" "$SHA256"
    exit 0
fi
step "Mise à jour des casks Homebrew"
TAP="$(mktemp -d)"
trap 'rm -f "$NOTES"; rm -rf "$TAP"' EXIT
gh repo clone mguyard/homebrew-tap "$TAP" -- --quiet --depth 1
STABLE_CASK="$TAP/Casks/recto.rb"
BETA_CASK="$TAP/Casks/recto@beta.rb"
if (( BETA )); then
    [[ -f "$BETA_CASK" ]] || cask_make_beta "$STABLE_CASK" "$BETA_CASK"
    cask_set_version "$BETA_CASK" "$FULL_VERSION" "$SHA256"
else
    cask_set_version "$STABLE_CASK" "$FULL_VERSION" "$SHA256"
    if [[ -f "$BETA_CASK" ]]; then cask_set_version "$BETA_CASK" "$FULL_VERSION" "$SHA256"; fi
fi
if [[ -f "$BETA_CASK" ]]; then cask_add_conflict "$STABLE_CASK" "recto@beta"; fi
git -C "$TAP" add Casks
git -C "$TAP" commit --quiet --message "$CASK $FULL_VERSION"
git -C "$TAP" push --quiet
printf "\033[1;32m✓ brew update && brew upgrade proposera Recto %s (%s)\033[0m\n" "$FULL_VERSION" "$CASK"
