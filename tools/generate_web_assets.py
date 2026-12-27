#!/usr/bin/env python3
"""Generate web/og-card.png (1200x630) Open Graph social preview card for LoreConquest."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT_DIR = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT_DIR / "web" / "og-card.png"

WIDTH = 1200
HEIGHT = 630

BG_OBSIDIAN = (17, 16, 15)
GOLD = (200, 162, 82)
GOLD_LIGHT = (232, 200, 122)
GOLD_DIM = (110, 88, 46)
IVORY = (242, 236, 225)
MUTED_IVORY = (212, 203, 184)


def _load_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def generate_og_card(out_path: Path = OUT_PATH) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGB", (WIDTH, HEIGHT), BG_OBSIDIAN)
    draw = ImageDraw.Draw(img, "RGBA")

    # Subtle radial warm gold glow in the center
    cx, cy = WIDTH // 2, HEIGHT // 2 - 20
    for r in range(440, 20, -12):
        alpha = int(18 * (1.0 - r / 440.0) ** 1.6)
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(200, 162, 82, alpha))

    # Faint chessboard pattern accents on left & right margins
    sq = 44
    for row in range(0, HEIGHT // sq + 1):
        for col in range(0, WIDTH // sq + 1):
            if (row + col) % 2 == 0:
                edge_dist = min(col, (WIDTH // sq) - col)
                if edge_dist <= 4:
                    alpha = max(3, 14 - edge_dist * 3)
                    x0, y0 = col * sq, row * sq
                    draw.rectangle((x0, y0, x0 + sq, y0 + sq), fill=(200, 162, 82, alpha))

    # Double antique gold frame border
    draw.rounded_rectangle((28, 28, WIDTH - 28, HEIGHT - 28), radius=18, outline=(*GOLD, 210), width=3)
    draw.rounded_rectangle((42, 42, WIDTH - 42, HEIGHT - 42), radius=12, outline=(*GOLD, 85), width=1)

    # Vector-drawn antique gold chess crown emblem centered near the top
    crown_y = 140
    # Cross finial
    draw.rectangle((cx - 4, crown_y - 46, cx + 4, crown_y - 18), fill=(*GOLD_LIGHT, 255))
    draw.rectangle((cx - 14, crown_y - 38, cx + 14, crown_y - 30), fill=(*GOLD_LIGHT, 255))
    # Crown body
    crown_pts = [
        (cx - 56, crown_y + 28),
        (cx - 68, crown_y - 16),
        (cx - 32, crown_y + 2),
        (cx, crown_y - 26),
        (cx + 32, crown_y + 2),
        (cx + 68, crown_y - 16),
        (cx + 56, crown_y + 28),
    ]
    draw.polygon(crown_pts, fill=(*GOLD, 255), outline=(*GOLD_LIGHT, 255))
    # Crown tip orbs
    for px, py in [(cx - 68, crown_y - 19), (cx, crown_y - 28), (cx + 68, crown_y - 19)]:
        draw.ellipse((px - 6, py - 6, px + 6, py + 6), fill=(*GOLD_LIGHT, 255))
    # Pedestal
    draw.rounded_rectangle((cx - 58, crown_y + 34, cx + 58, crown_y + 45), radius=4, fill=(*GOLD, 255))
    draw.rounded_rectangle((cx - 66, crown_y + 50, cx + 66, crown_y + 62), radius=5, fill=(*GOLD_DIM, 255))

    serif_bold = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
        "/usr/share/fonts/dejavu/DejaVuSerif-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
    ]
    sans_reg = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    sans_bold = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ]

    font_title = _load_font(serif_bold, 74)
    font_sub = _load_font(sans_bold, 30)
    font_footer = _load_font(sans_reg, 22)

    # Title: LORECONQUEST
    title_text = "LORECONQUEST"
    draw.text((cx, 286), title_text, font=font_title, fill=(*IVORY, 255), anchor="mm")

    # Gold accent rule
    draw.rectangle((cx - 120, 342, cx + 120, 346), fill=(*GOLD, 255))

    # Subtitle
    sub_text = "3v3 Knowledge & Chess Strategy"
    draw.text((cx, 392), sub_text, font=font_sub, fill=(*MUTED_IVORY, 255), anchor="mm")

    # Footer tagline
    footer_text = "Conquer Every Square with Knowledge  •  loreconquest.com"
    draw.text((cx, 535), footer_text, font=font_footer, fill=(*GOLD, 240), anchor="mm")

    img.save(out_path, format="PNG", optimize=True)
    print(f"Generated {out_path} ({WIDTH}x{HEIGHT}, {out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    generate_og_card()
