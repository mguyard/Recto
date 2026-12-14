#!/bin/bash
# Modifications des casks Homebrew de Recto (dépôt mguyard/homebrew-tap), utilisées par release.sh.
#
#   Casks/recto.rb       version stable
#   Casks/recto@beta.rb  versions bêta : suit la plus récente des deux (une version stable
#                        publiée après une bêta y est aussi reportée)
#
# Les deux installent le même Recto.app : chacun déclare l'autre en conflit.
# Fichier à inclure (source), pas à lancer.

# Reporte la version et l'empreinte du .dmg dans un cask.
#   cask_set_version <fichier.rb> <version> <sha256>
cask_set_version() {
    sed -i '' -e "s/^  version \".*\"/  version \"$2\"/" \
              -e "s/^  sha256 \".*\"/  sha256 \"$3\"/" "$1"
}

# Déclare un cask en conflit, s'il ne l'est pas déjà (après la ligne « depends_on macos: »).
#   cask_add_conflict <fichier.rb> <autre cask>
cask_add_conflict() {
    grep -q "conflicts_with cask: \"$2\"" "$1" && return 0
    sed -i '' "/^  depends_on macos:/a\\
  conflicts_with cask: \"$2\"
" "$1"
}

# Crée le cask bêta à partir du cask stable : autre nom, pas de livecheck (il suivrait les
# versions stables), conflit avec le cask stable.
#   cask_make_beta <recto.rb> <recto@beta.rb>
cask_make_beta() {
    sed -e 's/^cask "recto" do/cask "recto@beta" do/' \
        -e '/^  livecheck do/,/^  end/d' \
        -e '/conflicts_with cask:/d' "$1" | cat -s > "$2"
    cask_add_conflict "$2" "recto"
}
