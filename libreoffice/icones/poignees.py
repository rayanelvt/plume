"""Refait les poignées des objets choisis : des pastilles blanches cerclées, comme dans Keynote. poignees.py <markers.png d'origine> <sortie>"""
import sys
from PIL import Image, ImageDraw
im = Image.open(sys.argv[1]).convert("RGBA"); E = 8
TONS = [(0, 113, 227)] * 3 + [(40, 150, 70), (215, 0, 21), (0, 113, 227)] # même ordre que les six rangées ; pleines : ce qui est choisi
im.paste((0, 0, 0, 0), (0, 0, 117, 66))
def rond(x, y, l, h, n, plein=False, plus=False):
    c = Image.new("RGBA", (l * E, h * E), (0, 0, 0, 0)); d = ImageDraw.Draw(c); k = TONS[n]; t = E * 1.15; b = E * .35
    d.ellipse([b, b, l * E - b - 1, h * E - b - 1], fill=k + (255,))
    if not plein: d.ellipse([b + t, b + t, l * E - b - t - 1, h * E - b - t - 1], fill=(255, 255, 255, 255))
    if plus:
        m, w, r = l * E / 2, E * .5, l * E * .2; d.rectangle([m - r, h * E / 2 - w, m + r, h * E / 2 + w], fill=k); d.rectangle([m - w, h * E / 2 - r, m + w, h * E / 2 + r], fill=k)
    im.paste(c.resize((l, h), Image.LANCZOS), (x, y))
for n in range(6):
    for x, l, h in ((0, 7, 7), (7, 9, 9), (16, 11, 11), (27, 7, 7), (34, 9, 9), (43, 11, 11), (54, 7, 9), (61, 9, 11), (70, 9, 7), (79, 11, 9)): rond(x, n * 11, l, h, n, n in (1, 3))
    for x, l in ((90, 7), (97, 9), (106, 11)): rond(x, n * 11, l, l, n, plus=True)
for n, (x, y) in enumerate(((72, 66), (85, 66), (72, 79), (85, 79), (98, 79), (98, 66))): rond(x, y, 13, 13, n, n in (1, 3))
im.save(sys.argv[2])
