#!/bin/bash
# Publie une Release GitHub de Recto, avec le .dmg en pièce jointe.
#
#   ./Scripts/release.sh            → crée le tag v<version> et publie la Release
#   ./Scripts/release.sh --draft    → la prépare en brouillon, à relire sur GitHub avant publication
#
# La version vient de MARKETING_VERSION dans project.yml : l'augmenter avant chaque Release.
# Le .dmg est construit par build-app.sh --dmg : l'app y est signée avec le certificat
# disponible (« Recto Code Signing » sur ce Mac), le .dmg lui-même ne l'est qu'avec un
# Developer ID. Sans Developer ID, rien n'est notarisé : les notes expliquent comment
# ouvrir l'app sur un autre Mac.
set -euo pipefail

cd "$(dirname "$0")/.."
DRAFT=()
for arg in "$@"; do
    case "$arg" in
        --draft) DRAFT=(--draft) ;;
        *) echo "Option inconnue : $arg"; exit 1 ;;
    esac
done

step() { printf "\n\033[1;34m▸ %s\033[0m\n" "$1"; }
fail() { printf "\n\033[1;31m✗ %s\033[0m\n" "$1"; exit 1; }

VERSION="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9][0-9.]*\)"\{0,1\}.*/\1/p' project.yml | head -1)"
[[ -n "$VERSION" ]] || fail "MARKETING_VERSION introuvable dans project.yml."
TAG="v$VERSION"
DMG="dist/Recto-$VERSION.dmg"

# --- Vérifications -----------------------------------------------------------
step "Vérifications pour $TAG"
command -v gh >/dev/null || fail "Installez GitHub CLI : brew install gh"
gh auth status >/dev/null 2>&1 || fail "Connectez GitHub CLI : gh auth login"
[[ "$(git branch --show-current)" == "main" ]] || fail "Placez-vous sur la branche main."
[[ -z "$(git status --porcelain)" ]] || fail "Des modifications ne sont pas commitées."
git fetch --quiet --tags origin
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] \
    || fail "main n'est pas à jour avec origin/main : poussez ou récupérez les commits."
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || gh release view "$TAG" >/dev/null 2>&1; then
    fail "$TAG existe déjà : augmentez MARKETING_VERSION dans project.yml."
fi
# Une Release ne doit pas partir en signature ad hoc : l'identité changerait à chaque version.
security find-identity -v -p codesigning \
    | grep -qE '"(Developer ID Application|Apple Development|Recto Code Signing)' \
    || fail "Aucun certificat de signature trouvé : lancez ./Scripts/create-signing-cert.sh (voir CONTRIBUTING.md)."

# --- Construction ---------------------------------------------------------------
./Scripts/build-app.sh --dmg
[[ -f "$DMG" ]] || fail "$DMG n'a pas été créé."
# Nom stable sur GitHub : le lien …/releases/latest/download/Recto.dmg du README
# mène ainsi toujours à la dernière version.
ASSET="dist/Recto.dmg"
cp "$DMG" "$ASSET"
SHA256="$(shasum -a 256 "$ASSET" | cut -d' ' -f1)"

# --- Publication ----------------------------------------------------------------
step "Publication de la Release $TAG"
NOTES="$(mktemp)"
trap 'rm -f "$NOTES"' EXIT
cat > "$NOTES" <<EOF
## Installation

1. Download \`Recto.dmg\` below, open it and drag **Recto** onto the **Applications** folder.
   With [Homebrew](https://brew.sh): \`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto && brew install --cask recto\`, or \`brew update && brew upgrade\` to update.
2. The first time you open it, macOS blocks the app, because it is not notarized by Apple. Open **System Settings › Privacy & Security**, then click **Open Anyway** at the bottom of the page. You only need to do this once.
3. Allow **Accessibility** and **Contacts** when Recto asks.

**Requirements:** a Mac with Apple silicon (M1 or later), macOS 26 Tahoe or later. Apple Intelligence is recommended; without it, Recto uses its local analysis only.

<details>
<summary>🇫🇷 Installation en français</summary>

1. Téléchargez \`Recto.dmg\` ci-dessous, ouvrez-le et glissez **Recto** sur le dossier **Applications**.
   Avec [Homebrew](https://brew.sh) : \`brew update && brew tap mguyard/tap && brew trust --cask mguyard/tap/recto && brew install --cask recto\`, ou \`brew update && brew upgrade\` pour mettre à jour.
2. Au premier lancement, macOS bloque l'app, car elle n'est pas notarisée par Apple. Ouvrez **Réglages Système › Confidentialité et sécurité**, puis cliquez sur **Ouvrir quand même** en bas de la page. C'est à faire une seule fois.
3. Autorisez l'accès **Accessibilité** et **Contacts** quand Recto le demande.

**Prérequis :** Mac avec puce Apple (M1 ou plus récent), macOS 26 Tahoe ou plus récent. Apple Intelligence est recommandé ; sans lui, Recto se limite à son analyse locale.
</details>

SHA-256 of \`Recto.dmg\`: \`$SHA256\`

EOF
gh release create "$TAG" "$ASSET" --target main --title "Recto $VERSION" \
    --notes-file "$NOTES" --generate-notes "${DRAFT[@]+"${DRAFT[@]}"}"

printf "\n\033[1;32m✓ %s\033[0m\n" "$(gh release view "$TAG" --json url -q .url)"

# --- Homebrew ---------------------------------------------------------------------
# La formule (mguyard/homebrew-tap, Casks/recto.rb) pointe vers le .dmg de la Release :
# on y reporte la nouvelle version et son empreinte. Pas pour un brouillon, dont le .dmg
# n'est pas encore public.
if (( ${#DRAFT[@]} )); then
    printf "\n  Brouillon : la formule Homebrew n'est pas mise à jour. Après publication, relancez\n"
    printf "  la mise à jour à la main (version %s, SHA-256 %s).\n" "$VERSION" "$SHA256"
    exit 0
fi
step "Mise à jour de la formule Homebrew"
TAP="$(mktemp -d)"
trap 'rm -f "$NOTES"; rm -rf "$TAP"' EXIT
gh repo clone mguyard/homebrew-tap "$TAP" -- --quiet --depth 1
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" \
          -e "s/^  sha256 \".*\"/  sha256 \"$SHA256\"/" "$TAP/Casks/recto.rb"
git -C "$TAP" commit --quiet --all --message "recto $VERSION"
git -C "$TAP" push --quiet
printf "\033[1;32m✓ brew update && brew upgrade proposera Recto %s\033[0m\n" "$VERSION"
