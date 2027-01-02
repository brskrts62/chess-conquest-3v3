#!/usr/bin/env python3
"""Assemble LoreConquest v3.1.2 Web distribution in build/web/.

Expects Godot WebGL export to already be generated at build/web/game.html
(with game.js, game.wasm, game.pck), then copies the editorial Web Portal
(web_portal/) and its static fonts/icons into build/web/ so index.html
serves the instant HTML/CSS/JS portal and game.html serves the 3D arena.
"""

from pathlib import Path
import shutil
import sys

ROOT_DIR = Path(__file__).resolve().parent.parent
PORTAL_DIR = ROOT_DIR / "web_portal"
WEB_STATIC_DIR = ROOT_DIR / "web"
ICONS_DIR = ROOT_DIR / "assets" / "icons"
FONTS_DIR = ROOT_DIR / "assets" / "fonts"
BUILD_WEB_DIR = ROOT_DIR / "build" / "web"

STALE_INDEX_ARTIFACTS = (
    "index.js",
    "index.wasm",
    "index.pck",
    "index.png",
    "index.icon.png",
    "index.apple-touch-icon.png",
    "index.audio.worklet.js",
    "index.audio.position.worklet.js",
)

REQUIRED_GODOT_OUTPUTS = (
    "game.html",
    "game.js",
    "game.wasm",
    "game.pck",
)

REQUIRED_PORTAL_OUTPUTS = (
    "index.html",
    "portal.css",
    "portal.js",
    "assets/icons/loreconquest_emblem.svg",
    "fonts/STIXTwoText-Bold.otf",
    "fonts/Inter-Regular.ttf",
    "favicon.svg",
    "og-card.png",
)


def _require_nonempty(path: Path, label: str) -> None:
    if not path.is_file() or path.stat().st_size == 0:
        raise FileNotFoundError(f"Missing or empty {label}: {path}")


def main() -> int:
    BUILD_WEB_DIR.mkdir(parents=True, exist_ok=True)

    for fname in REQUIRED_GODOT_OUTPUTS:
        _require_nonempty(BUILD_WEB_DIR / fname, f"Godot export output ({fname})")

    # Remove legacy Godot index.* files and stray .import metadata inside build/web/
    for fname in STALE_INDEX_ARTIFACTS:
        stale = BUILD_WEB_DIR / fname
        if stale.exists():
            stale.unlink()
    for imp in BUILD_WEB_DIR.rglob("*.import"):
        imp.unlink()

    # Copy Web Portal files
    for fname in ("index.html", "portal.css", "portal.js"):
        src = PORTAL_DIR / fname
        _require_nonempty(src, f"portal source ({fname})")
        shutil.copy2(src, BUILD_WEB_DIR / fname)

    # Copy original SVG icons (excluding .import)
    dest_icons = BUILD_WEB_DIR / "assets" / "icons"
    dest_icons.mkdir(parents=True, exist_ok=True)
    for svg in sorted(ICONS_DIR.glob("*.svg")):
        shutil.copy2(svg, dest_icons / svg.name)

    # Copy SIL OFL 1.1 fonts (excluding .import)
    dest_fonts = BUILD_WEB_DIR / "fonts"
    dest_fonts.mkdir(parents=True, exist_ok=True)
    for font in sorted(FONTS_DIR.iterdir()):
        if font.is_file() and font.suffix.lower() in (".ttf", ".otf"):
            shutil.copy2(font, dest_fonts / font.name)

    # Copy favicon & Open Graph card
    for fname in ("favicon.svg", "og-card.png"):
        src = WEB_STATIC_DIR / fname
        _require_nonempty(src, f"web static asset ({fname})")
        shutil.copy2(src, BUILD_WEB_DIR / fname)

    # Verify final bundle
    for rel in REQUIRED_PORTAL_OUTPUTS + REQUIRED_GODOT_OUTPUTS:
        _require_nonempty(BUILD_WEB_DIR / rel, f"assembled artifact ({rel})")

    print(
        f"OK: Assembled LoreConquest Web Portal + 3D Arena in {BUILD_WEB_DIR} "
        f"(index.html={(BUILD_WEB_DIR / 'index.html').stat().st_size}B, "
        f"game.html={(BUILD_WEB_DIR / 'game.html').stat().st_size}B, "
        f"game.pck={(BUILD_WEB_DIR / 'game.pck').stat().st_size}B)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise SystemExit(1)
