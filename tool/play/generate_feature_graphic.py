"""Generate the Google Play feature graphic (1024x500) from the app icon.

Run from the repository root:

    python tool/play/generate_feature_graphic.py

Play requires a 1024x500 PNG or JPEG with no transparency, no device frames and
no calls to action ("Install now", ratings, Google Play badges). This draws the
brand mark, the wordmark and the tagline only.

Palette matches css/style.css (--orange-600 #e76608, --orange-900 #8f2e00).
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1024, 500

ROOT = Path(__file__).resolve().parents[2]
ICON = ROOT / "tool" / "play" / "play-store-icon-512.png"
FONT_BOLD = ROOT / "assets" / "fonts" / "Poppins-ExtraBold.ttf"
OUT = ROOT / "tool" / "play" / "play-store-feature-1024x500.png"

AMBER = (255, 226, 194)
WHITE = (255, 255, 255)


def gradient() -> Image.Image:
    """Smooth diagonal gradient from deep espresso to brand orange.

    The icon is itself a filled orange tile, so the background has to stay
    darker than it: on an orange field the white road vanishes and the mark
    reads as a stray squiggle.
    """
    corners = Image.new("RGB", (2, 2))
    corners.putpixel((0, 0), (74, 42, 20))
    corners.putpixel((1, 0), (59, 33, 15))
    corners.putpixel((0, 1), (109, 37, 3))
    corners.putpixel((1, 1), (160, 58, 0))
    return corners.resize((W, H), Image.BICUBIC)


def glow(cx: int, cy: int, radius: int) -> Image.Image:
    """Soft warm halo behind the mark, so the icon does not sit flat on the gradient."""
    layer = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(layer)
    draw.ellipse(
        [cx - radius, cy - radius, cx + radius, cy + radius],
        fill=120,
    )
    layer = layer.filter(ImageFilter.GaussianBlur(radius * 0.55))
    halo = Image.new("RGBA", (W, H), (255, 150, 60, 0))
    halo.putalpha(layer)
    return halo


def dots() -> Image.Image:
    """The faint dot grid used across the website."""
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    step = 26
    for y in range(0, H + step, step):
        for x in range(0, W + step, step):
            draw.ellipse([x, y, x + 3, y + 3], fill=(255, 255, 255, 22))
    return layer


def shadow(x: int, y: int, size: tuple[int, int], radius: int, blur: int) -> Image.Image:
    layer = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(layer)
    draw.rounded_rectangle([x, y + 6, x + size[0], y + 6 + size[1]], radius=radius, fill=120)
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    out = Image.new("RGBA", (W, H), (60, 20, 0, 0))
    out.putalpha(layer)
    return out


def centred_text(draw: ImageDraw.ImageDraw, text: str, font, y: int, fill, shadow_fill=None) -> int:
    left, top, right, bottom = draw.textbbox((0, 0), text, font=font)
    x = (W - (right - left)) // 2 - left
    if shadow_fill is not None:
        draw.text((x + 2, y + 3), text, font=font, fill=shadow_fill)
    draw.text((x, y), text, font=font, fill=fill)
    return bottom - top


def main() -> int:
    for path in (ICON, FONT_BOLD):
        if not path.exists():
            print(f"missing: {path}", file=sys.stderr)
            return 1

    canvas = gradient().convert("RGBA")
    canvas = Image.alpha_composite(canvas, dots())

    # Mark: 118 px, centred, sitting just above the wordmark.
    mark_size = 118
    mark_x = (W - mark_size) // 2
    mark_y = 62
    canvas = Image.alpha_composite(canvas, glow(W // 2, mark_y + mark_size // 2, 200))

    icon = Image.open(ICON).convert("RGBA").resize((mark_size, mark_size), Image.LANCZOS)
    canvas = Image.alpha_composite(
        canvas,
        shadow(mark_x, mark_y, (mark_size, mark_size), 28, 16),
    )
    canvas.alpha_composite(icon, (mark_x, mark_y))

    draw = ImageDraw.Draw(canvas)

    word_font = ImageFont.truetype(str(FONT_BOLD), 84)
    tag_font = ImageFont.truetype(str(FONT_BOLD), 28)
    small_font = ImageFont.truetype(str(FONT_BOLD), 21)

    word_h = centred_text(draw, "LyaiDeu", word_font, 208, WHITE, (30, 12, 0, 110))
    tag_y = 208 + word_h + 24
    centred_text(draw, "Anything you need, delivered.", tag_font, tag_y, AMBER, (30, 12, 0, 90))

    # A short amber rule keeps the lower third from feeling empty.
    rule_y = tag_y + 58
    draw.rounded_rectangle([W // 2 - 40, rule_y, W // 2 + 40, rule_y + 4], radius=2, fill=(255, 190, 130, 220))

    centred_text(draw, "Birendranagar  ·  Surkhet", small_font, rule_y + 26, (255, 226, 200))

    canvas.convert("RGB").save(OUT, "PNG", optimize=True)
    print(f"wrote {OUT}  {OUT.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
