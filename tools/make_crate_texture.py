"""Génère img/caisse.png (face) + img/caisse_relief.png (dessus + côté) : caisse en bois vue de 3/4 (face + dessus + côté droit).

Face avant 18 x 18 pixels (= la collision 48 x 48 du jeu à ~2,67x),
profondeur 4 pixels pour le dessus et le côté. Contour et coins métal
repris de la palette du pont (img/sol.png).
Usage : python tools/make_crate_texture.py
"""
import random
from pathlib import Path
from PIL import Image

OUT = (7, 7, 6, 255)
METAL_D = (103, 95, 77, 255)
METAL_L = (171, 158, 132, 255)
# Bois
W_SHADOW = (52, 36, 24, 255)
W_DARK = (84, 58, 36, 255)
W_MID = (118, 84, 52, 255)
W_LIGHT = (150, 110, 70, 255)
W_HIGH = (186, 144, 96, 255)
CLEAR = (0, 0, 0, 0)

F = 18   # côté de la face avant
D = 4    # profondeur (dessus / côté)
W, H = F + D, F + D
rnd = random.Random(3)
img = Image.new("RGBA", (W, H), CLEAR)
px = img.load()


def put(x, y, c):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = c


# --- Dessus (parallélogramme éclairé), planches dans la profondeur ---
for y in range(0, D):
    shift = D - y                 # décalage vers la droite en montant
    for x in range(shift, shift + F):
        col = W_HIGH if (x - shift) % 6 not in (0,) else W_LIGHT
        if y == 0:
            col = OUT
        put(x, y, col)
    put(shift, y, OUT)
    put(shift + F - 1, y, OUT)

# --- Côté droit (ombré) ---
for x in range(F, F + D):
    top = D - (x - F) - 1         # suit la pente du dessus
    for y in range(top, top + F + 1):
        col = W_DARK if (y - top) % 6 else W_SHADOW
        put(x, y, col)
    put(x, top, OUT)
    put(x, top + F, OUT)
for y in range(0, F + 1):
    put(W - 1, y, OUT)

# --- Face avant ---
y0 = D
for y in range(y0, y0 + F):
    for x in range(0, F):
        ly = y - y0
        # planches horizontales de 4 px avec une ligne de jointure sombre
        if ly % 4 == 3:
            col = W_DARK
        else:
            col = W_MID if rnd.random() > 0.15 else W_LIGHT
        put(x, y, col)

# cadre (planches du bord, plus claires, 2 px)
for i in range(F):
    for t in (0, 1):
        put(i, y0 + t, W_LIGHT if t else W_HIGH)              # haut
        put(i, y0 + F - 1 - t, W_DARK if t else W_SHADOW)      # bas
        put(t, y0 + i, W_HIGH if t == 0 else W_LIGHT)          # gauche
        put(F - 1 - t, y0 + i, W_DARK if t == 0 else W_MID)    # droite

# renfort en diagonale (bas-gauche -> haut-droit)
for k in range(2, F - 2):
    x = k
    y = y0 + F - 1 - k
    put(x, y, W_HIGH)
    put(x + 1, y, W_LIGHT)
    put(x, y + 1, W_DARK)

# contour de la face
for i in range(F):
    put(i, y0, OUT)
    put(i, y0 + F - 1, OUT)
    put(0, y0 + i, OUT)
    put(F - 1, y0 + i, OUT)

# coins en métal (face avant)
for cx, cy in ((1, y0 + 1), (F - 4, y0 + 1), (1, y0 + F - 4), (F - 4, y0 + F - 4)):
    for dx in range(3):
        for dy in range(3):
            put(cx + dx, cy + dy, METAL_L if (dx + dy) < 2 else METAL_D)
    put(cx + 1, cy + 1, OUT)  # rivet

# Deux images : la face avant (devant les persos) et le relief dessus + côté
# (dessiné derrière les persos, z_index plus bas dans le jeu).
folder = Path(__file__).resolve().parent.parent / "img"
front = Image.new("RGBA", (W, H), CLEAR)
front.paste(img.crop((0, D, F, D + F)), (0, D))
depth = img.copy()
dpx = depth.load()
for x in range(F):
    for y in range(D, D + F):
        dpx[x, y] = CLEAR
front.save(folder / "caisse.png")
depth.save(folder / "caisse_relief.png")
print("OK", folder / "caisse.png", folder / "caisse_relief.png")
