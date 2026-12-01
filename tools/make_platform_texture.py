"""Génère img/plateforme.png : dalle de pierre flottante, palette du pont (img/sol.png).

Texture 64 x 20 pixels, pensée pour un NinePatchRect :
  - 8 px à gauche / à droite = bouts arrondis (fixes)
  - 48 px au milieu = motif qui se répète (blocs de 12 px)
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

W, H = 64, 20
CAP = 8
BLOCK = 12
rnd = random.Random(7)
img = Image.new("RGBA", (W, H), CLEAR)
px = img.load()


def put(x, y, c):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = c


# --- Rangées (y) ---
DECK_TOP, DECK_BOTTOM = 0, 6       # dallage clair du dessus
COURSE_TOP, COURSE_BOTTOM = 7, 13  # rangée de blocs (comme la corniche du pont)
UNDER_TOP = 14                     # dessous en encorbellement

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
# joint entre dallage et blocs
for x in range(W):
    put(x, COURSE_TOP, OUT)

# Rangée de blocs
for x in range(W):
    local = (x - CAP) % BLOCK
    for y in range(COURSE_TOP + 1, COURSE_BOTTOM):
        if local == 0:
            c = OUT                                 # joint vertical
        elif y == COURSE_TOP + 1:
            c = LIGHT                               # arête éclairée
        elif y == COURSE_BOTTOM - 1:
            c = MIDDARK                             # bas ombré
        elif local == BLOCK - 1:
            c = MIDDARK                             # côté droit ombré
        else:
            c = MID if rnd.random() > 0.12 else MIDDARK
        put(x, y, c)
    put(x, COURSE_BOTTOM, OUT)

# Dessous en encorbellement (se rétrécit, ombré)
for i, y in enumerate(range(UNDER_TOP, H)):
    inset = 1 + i  # le rétrécissement reste dans les bouts (< CAP) pour que le milieu se répète proprement
    for x in range(inset, W - inset):
        if y == H - 1 or x in (inset, W - inset - 1):
            c = OUT
        elif i == 0:
            c = DARK
        else:
            c = SHADOW if (x - CAP) % BLOCK in (0, 1) else DARK
        put(x, y, c)

# Bouts arrondis : contour vertical + coins coupés
for side in (0, 1):
    for y in range(0, UNDER_TOP):
        x = 0 if side == 0 else W - 1
        put(x, y, OUT)
        inner = 1 if side == 0 else W - 2
        if DECK_TOP < y < DECK_BOTTOM:
            put(inner, y, MID)
    corner = 0 if side == 0 else W - 1
    put(corner, 0, CLEAR)
    put(corner + (1 if side == 0 else -1), 0, OUT)
    put(corner, 1, OUT)

out = Path(__file__).resolve().parent.parent / "img" / "plateforme.png"
img.save(out)
print("OK", out)
