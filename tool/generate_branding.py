"""Generate RGB Element launcher, Play Store, and splash artwork.

ZORA mark: three overlapping discs on the dark canvas, in grayscale only.
Each disc adds a third of white light, so one disc reads dark gray, two
overlapping read light gray, and the center where all three meet is pure
white: additive light mixing, the way an RGB strip works, without hue.

Usage (from the repo root):  python tool/generate_branding.py
Requires Pillow. Afterwards run:
  dart run flutter_launcher_icons
  dart run flutter_native_splash:create
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "branding"
CANVAS = (8, 8, 8)  # ZORA dark canvas #080808
SS = 4  # supersampling factor for anti-aliasing


LEVEL = 85  # 3 x 85 = 255: all three discs together reach pure white.


def _disc_layer(size: int, center, radius: float) -> Image.Image:
    big = size * SS
    mask = Image.new("L", (big, big), 0)
    cx, cy = center[0] * SS, center[1] * SS
    r = radius * SS
    ImageDraw.Draw(mask).ellipse((cx - r, cy - r, cx + r, cy + r), fill=LEVEL)
    mask = mask.resize((size, size), Image.LANCZOS)
    return Image.merge("RGB", [mask, mask, mask])


def rgb_mark(size: int, scale: float) -> Image.Image:
    """Additive grayscale mark on black. `scale` is mark diameter / size."""
    c = size / 2
    radius = size * scale * 0.30
    offset = radius * 0.62
    # Red top, green bottom-right, blue bottom-left.
    centers = [
        (c + offset * math.cos(math.radians(a)), c + offset * math.sin(math.radians(a)))
        for a in (-90, 30, 150)
    ]
    light = Image.new("RGB", (size, size), (0, 0, 0))
    for center in centers:
        light = ImageChops.add(light, _disc_layer(size, center, radius))
    return light


def on_canvas(mark: Image.Image) -> Image.Image:
    base = Image.new("RGB", mark.size, CANVAS)
    return ImageChops.lighter(base, mark)


def to_alpha(mark: Image.Image) -> Image.Image:
    """Use luminance-max as alpha so the mark composites on any background."""
    r, g, b = mark.split()
    alpha = ImageChops.lighter(ImageChops.lighter(r, g), b)
    rgba = Image.new("RGBA", mark.size)
    px_m, px_a, out = mark.load(), alpha.load(), rgba.load()
    for y in range(mark.size[1]):
        for x in range(mark.size[0]):
            a = px_a[x, y]
            if a == 0:
                out[x, y] = (0, 0, 0, 0)
                continue
            rr, gg, bb = px_m[x, y]
            out[x, y] = (rr * 255 // a, gg * 255 // a, bb * 255 // a, a)
    return rgba


def monochrome(size: int, scale: float) -> Image.Image:
    """Single-color silhouette for Android themed icons."""
    c = size / 2
    radius = size * scale * 0.30
    offset = radius * 0.62
    stroke = radius * 0.16
    big = size * SS
    mask = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(mask)
    for a in (-90, 30, 150):
        cx = (c + offset * math.cos(math.radians(a))) * SS
        cy = (c + offset * math.sin(math.radians(a))) * SS
        r = radius * SS
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=255, width=int(stroke * SS))
    mask = mask.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    img.putalpha(mask)
    return img


def wordmark(width: int, height: int) -> Image.Image:
    img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    font_dir = ROOT / "assets" / "fonts"
    bold = ImageFont.truetype(str(font_dir / "Manrope-800.ttf"), int(height * 0.34))
    light = ImageFont.truetype(str(font_dir / "Manrope-500.ttf"), int(height * 0.34))
    d = ImageDraw.Draw(img)
    w1 = d.textlength("RGB ", font=bold)  # name is "RGB Element"
    w2 = d.textlength("ELEMENT", font=light)
    x = (width - (w1 + w2)) / 2
    y = height * 0.30
    d.text((x, y), "RGB", font=bold, fill=(245, 245, 245, 255))
    d.text((x + w1, y), "ELEMENT", font=light, fill=(184, 184, 184, 255))
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    # Full-bleed legacy/iOS icon and Play Store listing icon.
    full = on_canvas(rgb_mark(1024, 0.74))
    full.save(OUT / "app_icon.png")
    full.resize((512, 512), Image.LANCZOS).save(OUT / "play_store_icon.png")
    # Adaptive foreground: keep the mark inside the 66% safe zone.
    to_alpha(rgb_mark(1024, 0.60)).save(OUT / "app_icon_foreground.png")
    monochrome(1024, 0.60).save(OUT / "app_icon_monochrome.png")
    # Splash: Android 12 masks the splash icon to a circle (inner ~2/3).
    to_alpha(rgb_mark(512, 0.62)).save(OUT / "splash_mark.png")
    wordmark(800, 320).save(OUT / "splash_wordmark.png")
    # Play feature graphic 1024x500.
    feature = Image.new("RGB", (1024, 500), CANVAS)
    mark = on_canvas(rgb_mark(500, 0.70))
    feature.paste(mark, (40, 0))
    wm = wordmark(560, 220)
    feature.paste(wm, (470, 90), wm)
    sub = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "Inter-500.ttf"), 30)
    ImageDraw.Draw(feature).text(
        (750, 300), "Bluetooth LED light control", font=sub, fill=(184, 184, 184), anchor="mm"
    )
    feature.save(OUT / "play_feature_graphic.png")
    print("wrote branding to", OUT)


if __name__ == "__main__":
    main()
