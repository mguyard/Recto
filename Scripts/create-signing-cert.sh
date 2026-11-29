#!/bin/bash
# Crée le certificat auto-signé « Recto Code Signing » dans le trousseau de session.
#
#   ./Scripts/create-signing-cert.sh
#
# Avec une identité de signature stable, macOS garde les autorisations de Recto
# (Accessibilité, Contacts) d'un build à l'autre. Le certificat est valable 10 ans.
# macOS demande le mot de passe de session pour l'approuver en signature de code.
#
# La clé privée n'existe qu'en mémoire du trousseau : les fichiers intermédiaires sont créés
# dans un dossier temporaire privé, supprimé à la fin, même en cas d'erreur.
set -euo pipefail

NAME="Recto Code Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

step() { printf "\n\033[1;34m▸ %s\033[0m\n" "$1"; }
fail() { printf "\n\033[1;31m✗ %s\033[0m\n" "$1"; exit 1; }

[[ "$(uname)" == "Darwin" ]] || fail "Ce script se lance sur un Mac."

if security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
    printf "\033[1;32m✓ « %s » existe déjà et est valide : rien à faire.\033[0m\n" "$NAME"
    exit 0
fi
if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    fail "Un certificat « $NAME » existe mais n'est pas valide. Supprimez-le dans Trousseaux d'accès, puis relancez ce script."
fi

WORK="$(mktemp -d)"
chmod 700 "$WORK"
trap 'rm -rf "$WORK"' EXIT

step "Création du certificat « $NAME »"
cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
# OpenSSL de macOS (LibreSSL) : son format .p12 est celui que le trousseau sait importer.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/cert.cnf" \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
PASSWORD="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl pkcs12 -export -name "$NAME" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/cert.p12" -passout "pass:$PASSWORD"

step "Import dans le trousseau de session"
# -T : codesign peut utiliser la clé sans demander d'autorisation à chaque signature.
security import "$WORK/cert.p12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >/dev/null

step "Approbation pour la signature de code (macOS demande votre mot de passe)"
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$WORK/cert.pem"

security find-identity -v -p codesigning | grep -q "\"$NAME\"" \
    || fail "Le certificat a été importé, mais macOS ne le considère pas comme valide."

printf "\n\033[1;32m✓ « %s » est prêt.\033[0m\n" "$NAME"
cat <<EOF

Ensuite :
  1. Déclarez-le dans Packaging/Local.xcconfig, puis relancez xcodegen :
       CODE_SIGN_STYLE = Manual
       CODE_SIGN_IDENTITY = $NAME
       DEVELOPMENT_TEAM =
  2. Sauvegardez-le : Trousseaux d'accès › Mes certificats › clic droit sur « $NAME »
     › Exporter, au format .p12 avec un mot de passe solide.
EOF
