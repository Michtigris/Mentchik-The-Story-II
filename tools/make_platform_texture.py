"""Génère img/plateforme.png : dalle de pierre flottante, palette du pont (img/sol.png).

Texture 64 x 9 pixels (dallage fin), pensée pour un NinePatchRect :
  - 8 px à gauche / à droite = bouts arrondis (fixes)
  - 48 px au milieu = motif qui se répète
Usage : python tools/make_platform_texture.py
"""
import random
from pathlib import Path
from PIL import Image

# Palette reprise de img/sol.png
OUT = (7, 7, 6, 255)          # contour
SHADOW = (43, 41, 36, 255)    # ombre profonde
DARK = (103, 95, 77, 255)
MIDDARK = (144, 133, 109, 255)
MID = (171, 158, 132, 255)
LIGHT = (205, 193, 166, 255)
HIGH = (244, 234, 207, 255)
CLEAR = (0, 0, 0, 0)

W, H = 64, 9
CAP = 8
rnd = random.Random(7)
img = Image.new("RGBA", (W, H), CLEAR)
px = img.load()


def put(x, y, c):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = c


# --- Rangées (y) ---
DECK_TOP, DECK_BOTTOM = 0, 6       # dallage clair du dessus

# Dallage du dessus
for x in range(W):
    put(x, DECK_TOP, OUT)
    put(x, DECK_TOP + 1, HIGH if rnd.random() < 0.35 else LIGHT)
    for y in range(DECK_TOP + 2, DECK_BOTTOM):
        r = rnd.random()
        put(x, y, MID if r < 0.10 else (HIGH if r < 0.14 else LIGHT))
    put(x, DECK_BOTTOM, MID)
# petites fissures du dallage (dans la zone répétée uniquement, sans toucher les bords du motif)
for cx in (CAP + 5, CAP + 21, CAP + 37):
    y = DECK_TOP + 2
    x = cx
    for _ in range(3):
        put(x, y, MIDDARK)
        x += rnd.choice((-1, 1))
        y += 1
# Fine tranche sous le dallage (pas de dessous épais)
for x in range(W):
    put(x, DECK_BOTTOM + 1, MIDDARK)
    put(x, DECK_BOTTOM + 2, OUT)

# Bouts arrondis : contour vertical + coins coupés
for side in (0, 1):
    for y in range(0, H):
        x = 0 if side == 0 else W - 1
        put(x, y, OUT)
        inner = 1 if side == 0 else W - 2
        if DECK_TOP < y < DECK_BOTTOM:
            put(inner, y, MID)
    corner = 0 if side == 0 else W - 1
    put(corner, 0, CLEAR)
    put(corner + (1 if side == 0 else -1), 0, OUT)
    put(corner, 1, OUT)
    put(corner, H - 1, CLEAR)
    put(corner + (1 if side == 0 else -1), H - 1, OUT)
    put(corner, H - 2, OUT)

out = Path(__file__).resolve().parent.parent / "img" / "plateforme.png"
img.save(out)
print("OK", out)
