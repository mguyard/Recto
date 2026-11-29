#!/bin/bash
# Publie une Release GitHub de Recto, avec le .dmg en pièce jointe.
#
#   ./Scripts/release.sh            → crée le tag v<version> et publie la Release
#   ./Scripts/release.sh --draft    → la prépare en brouillon, à relire sur GitHub avant publication
#
# La version vient de MARKETING_VERSION dans project.yml : l'augmenter avant chaque Release.
# Le .dmg est construit par build-app.sh --dmg et signé avec le certificat disponible
# (« Recto Code Signing » sur ce Mac). Sans Developer ID, il n'est pas notarisé : les notes
# expliquent comment l'ouvrir sur un autre Mac.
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
    || fail "Aucun certificat de signature trouvé (voir le README, « Signature »)."

# --- Construction ---------------------------------------------------------------
./Scripts/build-app.sh --dmg
[[ -f "$DMG" ]] || fail "$DMG n'a pas été créé."
SHA256="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"

# --- Publication ----------------------------------------------------------------
step "Publication de la Release $TAG"
NOTES="$(mktemp)"
trap 'rm -f "$NOTES"' EXIT
cat > "$NOTES" <<EOF
## Installation

1. Téléchargez \`Recto-$VERSION.dmg\`, ouvrez-le et glissez **Recto** sur le dossier **Applications**.
2. Au premier lancement, macOS bloque l'app, car elle n'est pas notarisée par Apple. Ouvrez **Réglages Système › Confidentialité et sécurité**, puis cliquez sur **Ouvrir quand même** en bas de la page. C'est à faire une seule fois.
3. Autorisez l'accès **Accessibilité** et **Contacts** quand Recto le demande.

**Prérequis :** Mac avec puce Apple (M1 ou plus récent), macOS 26 Tahoe ou plus récent. Apple Intelligence est recommandé ; sans lui, Recto se limite à son analyse locale.

SHA-256 de \`Recto-$VERSION.dmg\` : \`$SHA256\`

EOF
gh release create "$TAG" "$DMG" --target main --title "Recto $VERSION" \
    --notes-file "$NOTES" --generate-notes "${DRAFT[@]+"${DRAFT[@]}"}"

printf "\n\033[1;32m✓ %s\033[0m\n" "$(gh release view "$TAG" --json url -q .url)"
