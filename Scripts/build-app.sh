#!/bin/bash
# Compile Recto et assemble Recto.app.
#
#   ./Scripts/build-app.sh                  → dist/Recto.app
#   ./Scripts/build-app.sh --install        → déplace l'app dans ~/Applications et la lance
#   ./Scripts/build-app.sh --dmg            → crée dist/Recto-<version>.dmg (sans garder dist/Recto.app)
#   ./Scripts/build-app.sh --dmg --install  → les deux
#
# Avec --install ou --dmg, aucune copie de Recto.app ne reste dans dist/ : macOS inscrit
# chaque copie qu'il repère, et chacune ajouterait son entrée dans le menu Services.
#
# Variables facultatives :
#   BUNDLE_ID=com.exemple.recto          identifiant de l'app (défaut : com.mguyard.recto)
#   SIGN_IDENTITY="Developer ID Application: …"   certificat (détecté automatiquement sinon)
#   NOTARY_PROFILE=recto                 profil notarytool : notarise le .dmg (Developer ID requis)
#   RECTO_PRERELEASE=beta.2              préversion (release.sh --beta) : l'app affiche « 1.4.0 bêta 2 »
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="Recto"
BUNDLE_ID="${BUNDLE_ID:-com.mguyard.recto}"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
INSTALL=0
MAKE_DMG=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --dmg) MAKE_DMG=1 ;;
        *) echo "Option inconnue : $arg"; exit 1 ;;
    esac
done

step() { printf "\n\033[1;34m▸ %s\033[0m\n" "$1"; }
warn() { printf "\033[1;33m  ! %s\033[0m\n" "$1"; }
fail() { printf "\n\033[1;31m✗ %s\033[0m\n" "$1"; exit 1; }

# --- Vérifications -----------------------------------------------------------
[[ "$(uname)" == "Darwin" ]] || fail "Ce script se lance sur un Mac."
[[ "$(uname -m)" == "arm64" ]] || fail "Apple Intelligence demande un Mac avec puce Apple (M1 ou plus récent)."
MACOS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
(( MACOS_MAJOR >= 26 )) || fail "macOS 26 (Tahoe) ou plus récent est nécessaire."
xcrun --find swift >/dev/null 2>&1 || fail "Installez Xcode 26 (App Store), puis lancez : sudo xcode-select -s /Applications/Xcode.app"

# --- Compilation ---------------------------------------------------------------
step "Compilation (première fois : téléchargement de PhoneNumberKit)…"
swift build -c release --product "$APP_NAME"
# Serveur MCP, rangé à côté de l'app (Contents/MacOS/recto-mcp) : l'assistant le lance.
swift build -c release --product recto-mcp
BIN_DIR="$(swift build -c release --show-bin-path)"

# --- Assemblage du paquet .app --------------------------------------------------
step "Assemblage de $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp "$BIN_DIR/recto-mcp" "$APP/Contents/MacOS/recto-mcp"

# Version : celle de project.yml (MARKETING_VERSION), source unique avec le projet Xcode.
VERSION="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9][0-9.]*\)"\{0,1\}.*/\1/p' project.yml | head -1)"
VERSION="${VERSION:-1.0}"
# Préversion facultative (« beta.2 ») : lettres minuscules, chiffres et points seulement.
RECTO_PRERELEASE="${RECTO_PRERELEASE:-}"
[[ -z "$RECTO_PRERELEASE" || "$RECTO_PRERELEASE" =~ ^[a-z0-9]+(\.[a-z0-9]+)*$ ]] \
    || fail "RECTO_PRERELEASE invalide : $RECTO_PRERELEASE (exemple : beta.2)."
FULL_VERSION="$VERSION${RECTO_PRERELEASE:+-$RECTO_PRERELEASE}"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
sed -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$BUNDLE_ID/" \
    -e "s/\$(CURRENT_PROJECT_VERSION)/$BUILD_NUMBER/" \
    -e "s/\$(MARKETING_VERSION)/$VERSION/" \
    -e "s/\$(RECTO_PRERELEASE)/$RECTO_PRERELEASE/" \
    -e "s/\$(RECTO_DISPLAY_NAME)/$APP_NAME/g" \
    -e "s/\$(EXECUTABLE_NAME)/$APP_NAME/" \
    Packaging/Info.plist > "$APP/Contents/Info.plist"
if grep -q '\$(' "$APP/Contents/Info.plist"; then
    fail "Variable non remplacée dans Info.plist : $(grep -o '\$([A-Z_]*)' "$APP/Contents/Info.plist" | head -1)"
fi

cp -R Packaging/Localization/*.lproj "$APP/Contents/Resources/"

# Icône de la barre des menus.
cp Packaging/MenuBarIcon/MenuBarIcon.svg "$APP/Contents/Resources/"

# Logos des comptes (facultatifs).
for LOGO in Packaging/AccountLogos/*.pdf Packaging/AccountLogos/*.svg Packaging/AccountLogos/*.png; do
    [[ -f "$LOGO" ]] && cp "$LOGO" "$APP/Contents/Resources/"
done

# Métadonnées téléphoniques de PhoneNumberKit, lues directement par l'app.
META="$(find "$BIN_DIR" -name PhoneNumberMetadata.json -print -quit)"
[[ -n "$META" ]] || fail "PhoneNumberMetadata.json introuvable dans le build."
cp "$META" "$APP/Contents/Resources/PhoneNumberMetadata.json"

# --- Icône ----------------------------------------------------------------------
# Icône classique (.icns) : toujours présente, sert de secours.
cp Packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Icône Liquid Glass (Icon Composer) : compilée par actool dans Assets.car.
if [[ -d Packaging/AppIcon.icon ]]; then
    step "Icône Liquid Glass (AppIcon.icon)"
    ICON_TMP="$(mktemp -d)"
    if xcrun actool Packaging/AppIcon.icon \
        --compile "$ICON_TMP" \
        --output-format human-readable-text --notices --warnings --errors \
        --output-partial-info-plist "$ICON_TMP/partial.plist" \
        --app-icon AppIcon --include-all-app-icons \
        --enable-on-demand-resources NO --development-region en \
        --target-device mac --minimum-deployment-target 26.0 --platform macosx \
        > "$ICON_TMP/actool.log" 2>&1 && [[ -f "$ICON_TMP/Assets.car" ]]; then
        cp "$ICON_TMP/Assets.car" "$APP/Contents/Resources/Assets.car"
        /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$APP/Contents/Info.plist"
        echo "  Assets.car intégré."
    else
        warn "actool n'a pas pu compiler AppIcon.icon : l'icône classique est utilisée."
        warn "Détails : $ICON_TMP/actool.log"
    fi
fi
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# --- Signature ------------------------------------------------------------------
# Ordre de préférence : SIGN_IDENTITY, puis Developer ID (diffusion), puis
# Apple Development, puis le certificat auto-signé « Recto Code Signing » (voir le
# README), sinon signature locale (ad hoc).
find_identity() {
    security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o "\"$1[^\"]*\"" | tr -d '"' || true
}
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(find_identity "Developer ID Application")"
    [[ -n "$SIGN_IDENTITY" ]] || SIGN_IDENTITY="$(find_identity "Apple Development")"
    [[ -n "$SIGN_IDENTITY" ]] || SIGN_IDENTITY="$(find_identity "Recto Code Signing")"
fi
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    step "Signature avec « $SIGN_IDENTITY »"
    TIMESTAMP="--timestamp=none"
    [[ "$SIGN_IDENTITY" == Developer\ ID* ]] && TIMESTAMP="--timestamp"
    # recto-mcp d'abord (code imbriqué), sans les autorisations de l'app : il n'en utilise aucune.
    codesign --force --options runtime $TIMESTAMP --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/recto-mcp"
    codesign --force --options runtime $TIMESTAMP \
        --entitlements Packaging/Recto.entitlements --sign "$SIGN_IDENTITY" "$APP"
else
    step "Signature locale (ad hoc)"
    echo "  Astuce : avec un certificat (voir le README, « Signature »), macOS ne"
    echo "  redemandera pas l'autorisation Accessibilité après chaque recompilation."
    codesign --force --sign - "$APP/Contents/MacOS/recto-mcp"
    codesign --force --entitlements Packaging/Recto.entitlements --sign - "$APP"
fi
codesign --verify --strict "$APP"

printf "\n\033[1;32m✓ %s\033[0m\n" "$APP"

# --- Image disque (.dmg) ----------------------------------------------------------
if (( MAKE_DMG )); then
    DMG="$DIST/$APP_NAME-$FULL_VERSION.dmg"
    step "Création de $(basename "$DMG")"
    VOLUME="/Volumes/$APP_NAME"
    # Le Finder désigne le volume par son nom : un autre « Recto » monté (un ancien .dmg
    # ouvert) recevrait la mise en page à sa place.
    [[ ! -e "$VOLUME" ]] || fail "Un volume « $APP_NAME » est déjà monté : éjectez-le, puis relancez."
    WORK="$(mktemp -d)"
    STAGING="$WORK/$APP_NAME"
    mkdir -p "$STAGING/.background"
    cp -R "$APP" "$STAGING/"
    # Raccourci vers Applications : on installe en glissant l'app dessus.
    ln -s /Applications "$STAGING/Applications"
    # Fond de la fenêtre : Scripts/make_dmg_background.swift (positions ci-dessous identiques).
    cp Packaging/dmg-background.tiff "$STAGING/.background/background.tiff"

    # diskutil affiche sa progression : sa sortie n'est montrée qu'en cas d'échec.
    disk_image() {
        diskutil image "$@" >"$WORK/diskutil.log" 2>&1 || { cat "$WORK/diskutil.log"; fail "diskutil image $1 a échoué."; }
    }
    # Image modifiable (RAW), le temps que le Finder y enregistre la mise en page (.DS_Store).
    disk_image create from --format RAW --volumeName "$APP_NAME" "$STAGING" "$WORK/rw.dmg"
    disk_image attach "$WORK/rw.dmg"
    [[ -d "$VOLUME" ]] || fail "Le volume $VOLUME n'a pas été monté."
    # Pilote le Finder : macOS demande une fois l'autorisation (Automatisation › Finder).
    osascript <<EOF >/dev/null
tell application "Finder"
    tell disk "$APP_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        -- 660 × 420 de contenu, plus la barre de titre.
        set the bounds of container window to {200, 120, 860, 572}
        set opts to the icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 128
        set text size of opts to 12
        set background picture of opts to (POSIX file "$VOLUME/.background/background.tiff" as alias)
        set position of item "$APP_NAME.app" of container window to {180, 190}
        set position of item "Applications" of container window to {480, 190}
        close
        open
        update without registering applications
        delay 2
        close
    end tell
end tell
EOF
    # Copie de l'app sur le volume : pas d'entrée en double dans le menu Services.
    "$LSREGISTER" -u "$VOLUME/$APP_NAME.app" 2>/dev/null || true
    sync
    diskutil eject "$VOLUME" >/dev/null

    # Image finale compressée (LZFSE), en lecture seule.
    rm -f "$DMG"
    disk_image create from --format ULFO "$WORK/rw.dmg" "$DMG"
    "$LSREGISTER" -u "$STAGING/$APP_NAME.app" 2>/dev/null || true
    rm -rf "$WORK"

    # Signé seulement avec un certificat Developer ID, avant la notarisation. Signé avec
    # « Recto Code Signing », le .dmg téléchargé était refusé dès l'ouverture (« Apple n'a pas
    # pu confirmer… ») ; non signé, il s'ouvre, et seule l'app demande « Ouvrir quand même ».
    if [[ "${SIGN_IDENTITY:-}" == Developer\ ID* ]]; then
        codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
    fi
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        [[ "${SIGN_IDENTITY:-}" == Developer\ ID* ]] || fail "La notarisation exige un certificat « Developer ID Application »."
        step "Notarisation par Apple (quelques minutes)…"
        xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG"
    fi
    printf "\n\033[1;32m✓ %s\033[0m\n" "$DMG"
fi

# --- Une seule copie de l'app -----------------------------------------------------
# macOS construit le menu Services à partir de toutes les copies qu'il a repérées : une
# copie oubliée dans dist/ ferait apparaître « Créer un contact avec Recto » en double.
if (( MAKE_DMG && ! INSTALL )); then
    # Le .dmg est le livrable : l'app assemblée ne sert plus.
    "$LSREGISTER" -u "$APP" 2>/dev/null || true
    rm -rf "$APP"
fi

# --- Installation ---------------------------------------------------------------
if (( INSTALL )); then
    TARGET_DIR="$HOME/Applications"
    mkdir -p "$TARGET_DIR"
    step "Installation dans $TARGET_DIR"
    pkill -x "$APP_NAME" 2>/dev/null || true
    sleep 0.5
    rm -rf "$TARGET_DIR/$APP_NAME.app"
    # Déplacée, pas copiée : il ne reste que l'exemplaire installé.
    "$LSREGISTER" -u "$APP" 2>/dev/null || true
    mv "$APP" "$TARGET_DIR/"
    "$LSREGISTER" -f "$TARGET_DIR/$APP_NAME.app" || true
    /System/Library/CoreServices/pbs -update || true   # menu Services
    open "$TARGET_DIR/$APP_NAME.app"
    printf "\n\033[1;32m✓ Recto est lancé : son icône est dans la barre des menus.\033[0m\n"
fi
