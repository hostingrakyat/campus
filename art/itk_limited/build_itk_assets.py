"""Builds the ITK limited uniform decals from the official ITK logo (crop, scale, blur only).

    py -3.14 art/itk_limited/build_itk_assets.py
Outputs game/assets/itk/itk_emblem.png (emblem on a white round badge, for the chest pocket and
sleeve patch) and game/assets/itk/name_tag.png (white name tag with unreadable blurred text).
"""
from pathlib import Path
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
LOGO = Path(r"C:\xampp2\htdocs\magicauction\Lambang + Logo Branding ITK.png")
OUT = ROOT / "game" / "assets" / "itk"


def emblem() -> None:
    logo = Image.open(LOGO).convert("RGBA")
    left = logo.crop((0, 0, 6000, logo.height))  # emblem only, without the "itk" wordmark
    left = left.crop(left.getbbox())
    size = 256
    badge = Image.new("RGBA", (size * 4, size * 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(badge)
    d.ellipse((8, 8, size * 4 - 8, size * 4 - 8), fill=(255, 255, 255, 255), outline=(244, 183, 88, 255), width=40)
    art = left.copy()
    art.thumbnail((int(size * 4 * 0.70), int(size * 4 * 0.70)), Image.LANCZOS)
    badge.alpha_composite(art, ((size * 4 - art.width) // 2, (size * 4 - art.height) // 2))
    badge.resize((size, size), Image.LANCZOS).save(OUT / "itk_emblem.png")


def name_tag() -> None:
    w, h = 384, 120
    tag = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(tag)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=14, fill=(250, 250, 248, 255), outline=(150, 150, 160, 255), width=4)
    text = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    td = ImageDraw.Draw(text)
    try:
        font = ImageFont.truetype("arialbd.ttf", 54)
    except OSError:
        font = ImageFont.load_default()
    rng = random.Random(26)
    gib = "".join(rng.choice("ABDEGHKMNRSTUWXZ") for _ in range(9))
    td.text((w // 2, h // 2), gib, font=font, fill=(30, 36, 60, 255), anchor="mm")
    text = text.filter(ImageFilter.GaussianBlur(7))  # unreadable on purpose
    tag.alpha_composite(text)
    tag.save(OUT / "name_tag.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    emblem()
    name_tag()
    print("ok", sorted(p.name for p in OUT.glob("*.png")))
