#!/usr/bin/env python3
"""Cuts the title bar buttons out of the round six sheet that drew them.

    uv run --with pillow python scripts/badge-images.py

Writes Resources/BadgeFlying.png and BadgePerched.png, each with an @2x copy,
at the exact size the button is drawn so nothing is rescaled on screen. To
change a button, point it at another sheet or cell. See docs/branding.
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SHEET = ROOT / "docs/branding/archive/sources/sheets/round6-colour-gpt-5.4-image-2-1.jpg"
SIDE = 22    # points, BadgePanel.side
MARGIN = 1   # points left clear around the disc
# Name: (column, row) on the sheet, which is two columns by three rows.
BUTTONS = {"BadgeFlying": (0, 0), "BadgePerched": (1, 1)}  # C6O4, C6O5


def disc(sheet, column, row):
    """One button, cropped to its circle and clear outside it."""
    w, h = sheet.width // 2, sheet.height // 3
    cell = sheet.crop((column * w, row * h, (column + 1) * w, (row + 1) * h))
    # The ring is far from the sheet's pale grey; the paper's grain and the
    # soft shadow round each disc are not.
    paper = Image.new("RGB", cell.size, cell.getpixel((8, 8)))
    difference = ImageChops.difference(cell, paper).convert("L")
    left, top, right, bottom = difference.point(lambda v: 255 * (v > 60)).getbbox()
    # The discs are drawn up to 3% oval; scaling to a square rounds them.
    assert abs((right - left) - (bottom - top)) <= 10, "that is not a circle"
    cell = cell.crop((left, top, right, bottom)).convert("RGBA")
    # Masked at four times the size, and a pixel in, so no paper shows.
    big = Image.new("L", (cell.width * 4, cell.height * 4))
    ImageDraw.Draw(big).ellipse((6, 6, big.width - 7, big.height - 7), fill=255)
    cell.putalpha(big.resize(cell.size, Image.LANCZOS))
    return cell


sheet = Image.open(SHEET).convert("RGB")
for name, (column, row) in BUTTONS.items():
    art = disc(sheet, column, row)
    print(name, art.size)
    for scale, suffix in ((1, ""), (2, "@2x")):
        inner = (SIDE - 2 * MARGIN) * scale
        image = Image.new("RGBA", (SIDE * scale, SIDE * scale))
        image.paste(art.resize((inner, inner), Image.LANCZOS), (MARGIN * scale, MARGIN * scale))
        image.save(ROOT / f"Resources/{name}{suffix}.png")
