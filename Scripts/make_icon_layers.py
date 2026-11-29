#!/usr/bin/env python3
"""Génère les calques de l'icône pour Icon Composer (Packaging/Icon/Layers),
le paquet Packaging/AppIcon.icon prêt à l'emploi et l'icône de la barre des menus
(Packaging/MenuBarIcon/MenuBarIcon.svg).

Le dessin d'origine (AppIcon.svg) place l'icône dans un carré de 824 px décalé
de 100 px (grille macOS classique). Icon Composer, lui, travaille sur un canevas
de 1024 pt où la forme occupe tout l'espace : on agrandit donc chaque calque.
"""
import json, pathlib, shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICON = ROOT / "Packaging" / "Icon"
LAYERS = ICON / "Layers"
PACKAGE = ROOT / "Packaging" / "AppIcon.icon"
MENU_BAR = ROOT / "Packaging" / "MenuBarIcon" / "MenuBarIcon.svg"

SCALE = 1024 / 824
WRAP = f'<g transform="scale({SCALE:.6f}) translate(-100 -100)">{{}}</g>'
CARD_ROT = 'transform="rotate(-6 512 530)"'

def svg(body, defs=""):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
            f"<defs>{defs}</defs>" + WRAP.format(body) + "</svg>\n")

LAYER_SVG = {
    # Lignes de texte estompées en arrière-plan (le texte d'origine).
    "text-lines.svg": svg("""
      <g fill="#FFFFFF">
        <rect x="170" y="196" width="420" height="22" rx="11"/>
        <rect x="170" y="240" width="300" height="22" rx="11"/>
        <rect x="170" y="808" width="520" height="22" rx="11"/>
        <rect x="170" y="852" width="360" height="22" rx="11"/>
      </g>"""),
    # Le support de la fiche.
    "card.svg": svg(f"""
      <g {CARD_ROT}><rect x="212" y="330" width="600" height="410" rx="58" fill="#FFFFFF"/></g>"""),
    # Avatar, poste et coordonnées.
    "details.svg": svg(f"""
      <g {CARD_ROT}>
        <circle cx="350" cy="470" r="82" fill="url(#avatar)"/>
        <circle cx="350" cy="446" r="30" fill="#FFFFFF"/>
        <path d="M296 518 C302 482 324 470 350 470 C376 470 398 482 404 518 Z" fill="#FFFFFF"/>
        <rect x="478" y="496" width="180" height="20" rx="10" fill="#8C91AB"/>
        <rect x="272" y="598" width="440" height="20" rx="10" fill="#C9CCDE"/>
        <rect x="272" y="640" width="330" height="20" rx="10" fill="#C9CCDE"/>
      </g>""", defs="""
      <linearGradient id="avatar" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#6F92FF"/><stop offset="1" stop-color="#A06BFF"/>
      </linearGradient>"""),
    # Le nom sélectionné : surlignage, texte et poignées de sélection.
    "selection.svg": svg(f"""
      <g {CARD_ROT}>
        <rect x="462" y="414" width="290" height="58" rx="12" fill="#FFE68B"/>
        <rect x="478" y="430" width="250" height="26" rx="13" fill="#262A40"/>
        <line x1="462" y1="404" x2="462" y2="482" stroke="#4F6BFF" stroke-width="7" stroke-linecap="round"/>
        <circle cx="462" cy="398" r="13" fill="#4F6BFF"/>
        <line x1="752" y1="404" x2="752" y2="482" stroke="#4F6BFF" stroke-width="7" stroke-linecap="round"/>
        <circle cx="752" cy="488" r="13" fill="#4F6BFF"/>
      </g>"""),
    # Les étincelles d'Apple Intelligence.
    "sparkles.svg": svg("""
      <g fill="#FFFFFF" transform="translate(-45 18)">
        <path d="M772 186 C780 236 798 254 848 262 C798 270 780 288 772 338 C764 288 746 270 696 262 C746 254 764 236 772 186 Z"/>
        <path d="M866 318 C870 340 878 348 900 352 C878 356 870 364 866 386 C862 364 854 356 832 352 C854 348 862 340 866 318 Z"/>
      </g>"""),
}

# Icône de la barre des menus : la même fiche, en silhouette d'une seule couleur.
# macOS la teinte lui-même (noir ou blanc selon la barre) : avatar, nom sélectionné
# et lignes sont des trous dans la fiche, aux traits épaissis pour rester lisibles à 18 pt.
# Fiche réduite et étincelle agrandie : à cette taille, une petite étincelle aux branches
# fines ne se lit plus que comme un point. Un liseré vide la sépare de la fiche.
def menu_bar_star(cx, cy, r, k=0.38):
    """Étincelle à 4 branches ; k règle l'épaisseur des branches."""
    c = r * k
    return (f"M{cx} {cy - r} C{cx + c * 0.35:g} {cy - c:g} {cx + c:g} {cy - c * 0.35:g} {cx + r} {cy} "
            f"C{cx + c:g} {cy + c * 0.35:g} {cx + c * 0.35:g} {cy + c:g} {cx} {cy + r} "
            f"C{cx - c * 0.35:g} {cy + c:g} {cx - c:g} {cy + c * 0.35:g} {cx - r} {cy} "
            f"C{cx - c:g} {cy - c * 0.35:g} {cx - c * 0.35:g} {cy - c:g} {cx} {cy - r} Z")

MENU_BAR_SVG = f"""<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="177 112 670 670">
  <defs><clipPath id="gap"><path clip-rule="evenodd" d="M0 0 H1024 V1024 H0 Z {menu_bar_star(720, 270, 210)}"/></clipPath></defs>
  <g clip-path="url(#gap)" fill="#000">
    <g transform="translate(212 770) scale(0.86) translate(-212 -770)"><g {CARD_ROT}>
      <path fill-rule="evenodd" d="
        M270 330 H754 A58 58 0 0 1 812 388 V682 A58 58 0 0 1 754 740 H270 A58 58 0 0 1 212 682 V388 A58 58 0 0 1 270 330 Z
        M350 380 A90 90 0 1 0 350.01 380 Z
        M482 414 H732 A20 20 0 0 1 752 434 V452 A20 20 0 0 1 732 472 H482 A20 20 0 0 1 462 452 V434 A20 20 0 0 1 482 414 Z
        M289 580 H695 A17 17 0 0 1 695 614 H289 A17 17 0 0 1 289 580 Z
        M289 646 H585 A17 17 0 0 1 585 680 H289 A17 17 0 0 1 289 646 Z"/>
      <circle cx="350" cy="444" r="32"/>
      <path d="M292 528 C298 490 322 478 350 478 C378 478 402 490 408 528 A88 88 0 0 1 292 528 Z"/>
    </g></g>
  </g>
  <path fill="#000" d="{menu_bar_star(720, 270, 160)}"/>
</svg>
"""

def color(hex_value, alpha=1.0):
    r, g, b = (int(hex_value[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{alpha:.5f}"

BACKGROUND_LIGHT = ["#5A86FF", "#9B49DD"]
BACKGROUND_DARK = ["#26306E", "#4A2366"]

ICON_JSON = {
    "fill-specializations": [
        {"value": {"linear-gradient": [color(c) for c in BACKGROUND_LIGHT],
                   "orientation": {"start": {"x": 0.15, "y": 0.0}, "stop": {"x": 0.85, "y": 1.0}}}},
        {"appearance": "dark",
         "value": {"linear-gradient": [color(c) for c in BACKGROUND_DARK],
                   "orientation": {"start": {"x": 0.15, "y": 0.0}, "stop": {"x": 0.85, "y": 1.0}}}},
    ],
    "groups": [
        {
            "name": "Sparkles",
            "layers": [{"image-name": "sparkles.svg", "name": "sparkles", "glass": True}],
            "lighting": "individual",
            "shadow": {"kind": "layer-color", "opacity": 0.5},
            "specular": True,
            "translucency": {"enabled": True, "value": 0.4},
        },
        {
            "name": "Card",
            "layers": [
                {"image-name": "selection.svg", "name": "selection", "glass": False},
                {"image-name": "details.svg", "name": "details", "glass": False},
                {"image-name": "card.svg", "name": "card", "glass": True},
            ],
            "lighting": "combined",
            "shadow": {"kind": "neutral", "opacity": 0.55},
            "specular": True,
            "blur-material": 0.3,
            "translucency": {"enabled": True, "value": 0.15},
        },
        {
            "name": "Background text",
            "layers": [{"image-name": "text-lines.svg", "name": "text-lines", "opacity": 0.16}],
            "shadow": {"kind": "none", "opacity": 0.5},
            "specular": False,
            "translucency": {"enabled": False, "value": 0.5},
        },
    ],
    "supported-platforms": {"circles": ["watchOS"], "squares": "shared"},
}

def main():
    LAYERS.mkdir(parents=True, exist_ok=True)
    for name, content in LAYER_SVG.items():
        (LAYERS / name).write_text(content, encoding="utf-8")
    if PACKAGE.exists():
        shutil.rmtree(PACKAGE)
    (PACKAGE / "Assets").mkdir(parents=True)
    for name in LAYER_SVG:
        shutil.copy(LAYERS / name, PACKAGE / "Assets" / name)
    (PACKAGE / "icon.json").write_text(json.dumps(ICON_JSON, indent=2) + "\n", encoding="utf-8")
    print("Calques :", ", ".join(LAYER_SVG))
    print("Paquet  :", PACKAGE.relative_to(ROOT))
    MENU_BAR.parent.mkdir(parents=True, exist_ok=True)
    MENU_BAR.write_text(MENU_BAR_SVG, encoding="utf-8")
    print("Barre des menus :", MENU_BAR.relative_to(ROOT))

if __name__ == "__main__":
    main()
