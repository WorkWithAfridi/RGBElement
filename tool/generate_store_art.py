"""Compose RGB Element Play Store screenshots, feature graphic and README cover.

Inputs are raw device captures in assets/screenshots/ (1080 px wide, taken on
a phone with the release build). Output follows ZORA: grayscale canvas,
Manrope headlines, Inter body; only the app's own light colors carry hue.

Usage (from the repo root):
  python tool/generate_store_art.py [extra_output_dir]

Writes assets/store/*.png and assets/cover.png. When extra_output_dir is given,
the Play Console set (screenshots, feature graphic, 512 icon) is copied there.
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from generate_branding import on_canvas, rgb_mark  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / "assets" / "screenshots"
STORE = ROOT / "assets" / "store"
FONTS = ROOT / "assets" / "fonts"
STATUS_BAR = 118  # px of system status bar in a 1080-wide capture

DARK = {"bg": (8, 8, 8), "fg": (245, 245, 245), "muted": (168, 168, 168), "rim": (46, 46, 46)}
LIGHT = {"bg": (245, 245, 245), "fg": (12, 12, 12), "muted": (88, 88, 88), "rim": (214, 214, 214)}

# (output name, capture, headline, supporting line, theme)
SLIDES = [
    ("01-control", "control", "Every color,\none ring.", "Pick a color and set brightness in a tap.", DARK),
    ("02-effects", "effects", "Effects for\nevery mood.", "Search, filter and tune the speed.", DARK),
    ("03-lights", "lights", "All your lights,\ntogether.", "Connect up to six controllers at once.", DARK),
    ("04-studio", "studio", "Save the mood.", "Color, brightness and effect as one-tap looks.", DARK),
    ("05-controllers", "settings", "Works with popular\ncontrollers.", "LEDDMX, ELK-BLEDOM, MELK, Triones, SP110E.", DARK),
    ("06-light", "control-light", "Light or dark,\nyour call.", "A calm interface that lets your colors lead.", LIGHT),
]


def font(name: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / f"{name}.ttf"), size)


def rounded(img: Image.Image, radius: int) -> Image.Image:
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *img.size), radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def device(capture: Image.Image, width: int, theme: dict) -> Image.Image:
    """Screenshot inside a thin grayscale bezel with rounded corners."""
    # Drop the system status bar (clock, battery) so only the app shows.
    capture = capture.crop((0, STATUS_BAR, capture.width, capture.height))
    scale = width / capture.width
    shot = capture.convert("RGB").resize((width, round(capture.height * scale)), Image.LANCZOS)
    bezel = max(6, width // 70)
    radius = width // 11
    frame = Image.new("RGBA", (shot.width + bezel * 2, shot.height + bezel * 2), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle(
        (0, 0, frame.width - 1, frame.height - 1), radius + bezel, fill=(*theme["rim"], 255)
    )
    frame.alpha_composite(rounded(shot, radius), (bezel, bezel))
    return frame


def paste_shadowed(canvas: Image.Image, item: Image.Image, xy: tuple[int, int], dark: bool) -> None:
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    alpha = item.split()[3].point(lambda a: int(a * (0.55 if dark else 0.18)))
    blob = Image.new("RGBA", item.size, (0, 0, 0, 255))
    blob.putalpha(alpha)
    shadow.alpha_composite(blob, (xy[0], xy[1] + 24))
    shadow = shadow.filter(ImageFilter.GaussianBlur(36))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(item, xy)


def slide(capture: Image.Image, headline: str, line: str, theme: dict) -> Image.Image:
    w, h = 1080, 1920
    canvas = Image.new("RGBA", (w, h), (*theme["bg"], 255))
    d = ImageDraw.Draw(canvas)
    d.multiline_text((88, 128), headline, font=font("Manrope-800", 92), fill=theme["fg"], spacing=10)
    lines = headline.count("\n") + 1
    d.text((90, 128 + lines * 104 + 36), line, font=font("Inter-500", 38), fill=theme["muted"])
    phone = device(capture, 820, theme)
    top = 128 + lines * 104 + 150
    paste_shadowed(canvas, phone, ((w - phone.width) // 2, top), theme is DARK)
    return canvas.convert("RGB")


def wordmark(d: ImageDraw.ImageDraw, xy: tuple[int, int], size: int, theme: dict) -> int:
    bold, light = font("Manrope-800", size), font("Manrope-500", size)
    d.text(xy, "RGB", font=bold, fill=theme["fg"])
    w1 = d.textlength("RGB ", font=bold)  # name is "RGB Element"
    d.text((xy[0] + w1, xy[1]), "ELEMENT", font=light, fill=theme["muted"])
    return int(w1 + d.textlength("ELEMENT", font=light))


def banner(size: tuple[int, int], captures: list[Image.Image], tagline: str) -> Image.Image:
    """Mark, wordmark and tagline on the left; overlapping phones on the right."""
    w, h = size
    canvas = Image.new("RGBA", size, (*DARK["bg"], 255))
    d = ImageDraw.Draw(canvas)
    u = h / 500  # layout unit relative to the 1024x500 feature graphic
    mark_size = int(96 * u)
    mark = on_canvas(rgb_mark(mark_size * 2, 0.9)).resize((mark_size, mark_size), Image.LANCZOS)
    x0 = int(64 * u * (w / h) / (1024 / 500))
    canvas.paste(mark, (x0, int(118 * u)))
    wordmark(d, (x0, int(236 * u)), int(56 * u), DARK)
    d.text((x0 + 2, int(318 * u)), tagline, font=font("Inter-500", int(22 * u)), fill=DARK["muted"])
    d.text(
        (x0 + 2, int(354 * u)),
        "LEDDMX · ELK-BLEDOM · Triones · SP110E",
        font=font("Inter-500", int(17 * u)),
        fill=(120, 120, 120),
    )
    phone_w = int(210 * u)
    right = w - int(40 * u)
    for i, cap in enumerate(captures):
        phone = device(cap, phone_w, DARK)
        x = right - phone.width - (len(captures) - 1 - i) * int(150 * u)
        y = int((70 if i % 2 == 0 else 40) * u)
        paste_shadowed(canvas, phone, (x, y), True)
    return canvas.convert("RGB")


def main() -> None:
    STORE.mkdir(parents=True, exist_ok=True)
    caps = {p.stem: Image.open(p) for p in SHOTS.glob("*.png")}
    outputs: list[Path] = []
    for name, cap, headline, line, theme in SLIDES:
        path = STORE / f"phone-{name}.png"
        slide(caps[cap], headline, line, theme).save(path, optimize=True)
        outputs.append(path)

    trio = [caps["effects"], caps["control"], caps["lights"]]
    feature = STORE / "feature-graphic.png"
    banner((1024, 500), trio, "Bluetooth LED light control").save(feature, optimize=True)
    outputs.append(feature)
    banner((1600, 782), trio, "Bluetooth LED light control").crop((0, 0, 1600, 782)).save(
        ROOT / "assets" / "cover.png", optimize=True
    )

    icon = ROOT / "assets" / "branding" / "play_store_icon.png"
    outputs.append(icon)
    if len(sys.argv) > 1:
        dest = Path(sys.argv[1])
        dest.mkdir(parents=True, exist_ok=True)
        for p in outputs:
            target = "app-icon-512.png" if p == icon else p.name
            shutil.copy2(p, dest / target)
    for p in outputs:
        print(p.relative_to(ROOT))


if __name__ == "__main__":
    main()
