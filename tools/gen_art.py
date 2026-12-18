#!/usr/bin/env python3
"""Make the plugin's card art from CrossDeck's: the suits, the joker, the
three card backs and all 78 tarot cards, as PNGs in crossdeck.koplugin/art/.

    python3 tools/gen_art.py /path/to/crossdeck

Done the way CrossDeck's tools_local/tabletop/gen_tabletop_art.py does it, at
a larger size for bigger screens: the game-icons.net SVGs (white glyphs on a
black square) are inverted to ink on paper, hearts and diamonds are drawn as
outlines (the e-ink stand-in for red), the backs are cropped to fill a card,
and Pamela Colman Smith's drawings become clean line art at their full scan
size. Needs rsvg-convert, Pillow and numpy.
"""
import io
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageFilter, ImageOps

ART = os.path.join(sys.argv[1], "src/apps_local/tabletop/art")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "crossdeck.koplugin", "art")
os.makedirs(os.path.join(OUT, "tarot"), exist_ok=True)


def svg(name, w, h):
    png = subprocess.run(["rsvg-convert", "-w", str(w), "-h", str(h), os.path.join(ART, name + ".svg")],
                         capture_output=True, check=True).stdout
    img = Image.open(io.BytesIO(png)).convert("RGBA")
    bg = Image.new("RGBA", img.size, (255, 255, 255, 255))
    bg.paste(img, mask=img.split()[3])
    return np.array(bg.convert("L"))


def save(ink, name):
    Image.fromarray(np.where(ink, 0, 255).astype("uint8")).convert("1").save(os.path.join(OUT, name + ".png"),
                                                                              optimize=True)


def glyph(name, px=256, hollow=False):
    ink = svg(name, px, px) < 110
    if ink[0, 0] and ink[0, -1] and ink[-1, 0]:  # a game-icons square: the glyph is the white part
        ink = ~ink
    if hollow:
        w = max(2, round(px / 18))
        im = Image.fromarray((ink * 255).astype("uint8")).filter(ImageFilter.MinFilter(2 * w + 1))
        ink = ink & ~(np.array(im) > 128)
    save(ink, name)


for s in ("wands", "cups", "swords", "pentacles", "spades", "clubs", "joker"):
    glyph(s)
for s in ("hearts", "diamonds"):
    glyph(s, hollow=True)


# The Pale Motel's backs, cropped to fill a card the shape CrossDeck draws:
# 224x318 for playing cards, 224x348 for tarot; at twice that.
def cover(name, w, h):
    sh = round(w * 130 / 92)
    if sh >= h:
        lum = svg(name, w, sh)
        top, left = (sh - h) // 2, 0
    else:
        sw = round(h * 92 / 130)
        lum = svg(name, sw, h)
        top, left = 0, (sw - w) // 2
    save(lum[top:top + h, left:left + w] < 110, name)


cover("back0", 448, 636)
cover("back1", 448, 636)
cover("back2", 448, 696)

# All 78 tarot cards as line art, named by card id (00 the Fool .. 77).
RWS = os.path.join(ART, "rws")
files = sorted(f for f in os.listdir(RWS) if f[:2].isdigit())
assert len(files) == 78 and [int(f[:2]) for f in files] == list(range(78)), files
for f in files:
    g = ImageOps.autocontrast(Image.open(os.path.join(RWS, f)).convert("L"), cutoff=1)
    w, h = g.size
    ink = np.array(g) < 105
    # Lone specks of print noise read as dirt: drop any ink pixel with no inked neighbour.
    p = np.pad(ink, 1)
    n = sum(p[1 + dy:1 + dy + h, 1 + dx:1 + dx + w] for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx)
    save(ink & (n > 0), "tarot/" + f[:2])
print("art written to", os.path.normpath(OUT))
