# Icon

The icon comes in two versions:

- **`Packaging/AppIcon.icon`**: the Liquid Glass version, with the highlights and the dark, tinted and clear variants of macOS 26. `build-app.sh` compiles it with `actool` (shipped with Xcode) and embeds it in the app in `Assets.car`.
- **`Packaging/AppIcon.icns`**: the classic version, always included as a fallback.

`Packaging/Icon/AppIcon.svg` is the full source drawing; it is also the image shown at the top of the README.

## Edit the Liquid Glass icon

Open `Packaging/AppIcon.icon` in Icon Composer, shipped with Xcode 26 (Xcode › Open Developer Tool). Save, then rebuild the app.

## Start from scratch

The separate layers are in `Packaging/Icon/Layers/`. Each SVG is 1024 × 1024 and already places its drawing in the right spot: import them into Icon Composer without moving them.

| Group (top to bottom) | Layers | Recommended settings |
|---|---|---|
| Sparkles | `sparkles.svg` | Liquid Glass on, chromatic shadow, 40% translucency |
| Card | `selection.svg`, `details.svg`, `card.svg` | combined lighting, neutral shadow, 15% translucency |
| Background text | `text-lines.svg` | 16% opacity, no shadow |

Background:

- **Light**: linear gradient from `#5A86FF` (top left) to `#9B49DD` (bottom right).
- **Dark**: gradient from `#26306E` to `#4A2366`.

To regenerate the layers and `AppIcon.icon` from code:

```bash
python3 Scripts/make_icon_layers.py
```
