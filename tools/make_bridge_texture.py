"""Génère le second pont, pour les niveaux 5 à 8 : même gabarit que img/sol.png (500 x 120, le tablier
aux mêmes lignes), mais dans une autre pierre et un autre style.

  img/sol_2.png                 pont gothique en ardoise gris-bleu : arches brisées, contreforts,
                                parapet plein percé de meurtrières, tablier en grandes dalles
  img/plateforme_2.png          les dalles, socles et dalles fragiles du pont clair, reteints dans
  img/socle_2.png               la même ardoise (même dessin, autre pierre)
  img/socle_dessus_2.png
  img/plateforme_fragile_2.png
  img/trou_2.png                la grille des bouches à feu, bord en ardoise

Lancer :  python tools/make_bridge_texture.py
"""
import math
import random
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
W, H = 500, 120

# Du plus sombre au plus clair. OLD : la pierre du premier pont (img/sol.png). SLATE : l'ardoise.
OLD = [(7, 7, 6), (43, 41, 36), (103, 95, 77), (144, 133, 109), (171, 158, 132), (205, 193, 166), (244, 234, 207)]
SLATE = [(8, 10, 14), (26, 38, 48), (50, 70, 86), (74, 100, 118), (98, 128, 146), (134, 166, 180), (186, 214, 222)]
MOSS = (74, 98, 84)

RAIL_TOP, DECK_TOP, DECK_BOTTOM, WALL_TOP = 9, 24, 47, 59
PIER_STEP = 125                    # un contrefort tous les 125 px : quatre arches par tuile
PIER_HALF = 11
ARCH_HALF = 43                     # demi-ouverture de l'arche
ARCH_RADIUS = 62.0                 # rayon des deux arcs de l'ogive (plus grand que la demi-ouverture)
ARCH_SPRING = 128.0                # ligne de naissance, sous le bas de l'image
RING = 8                           # épaisseur des claveaux


def tone(i):
    return SLATE[max(0, min(len(SLATE) - 1, i))] + (255,)


def in_ogive(dx, y, half, radius):
    """Vrai si le point est sous une ogive de demi-ouverture `half` (dx : écart au centre de l'arche)."""
    if abs(dx) >= half or y >= ARCH_SPRING + 40:
        return abs(dx) < half
    shift = radius - half                       # chaque arc est centré de l'autre côté de l'axe
    ex = abs(dx) + shift
    return ex * ex + (y - ARCH_SPRING) ** 2 < radius * radius


def bridge():
    rng = random.Random(52)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = img.load()

    def put(x, y, i):
        if 0 <= y < H:
            px[x % W, y] = tone(i)

    # --- Mur : assises d'ardoise, hauteurs irrégulières.
    courses = []
    y = WALL_TOP
    while y < H:
        h = rng.choice([6, 7, 7, 8, 9])
        courses.append((y, h, rng.randrange(0, 20)))
        y += h
    for (y0, h, offset) in courses:
        x = -offset
        while x < W:
            w = rng.choice([12, 14, 16, 18, 22])
            base = rng.choice([2, 3, 3, 3, 4])
            for yy in range(y0, min(H, y0 + h)):
                for xx in range(max(0, x), min(W, x + w)):
                    i = base
                    if yy == y0:
                        i = base + 1                # arête du haut, éclairée
                    if yy == y0 + h - 1 or xx == x + w - 1:
                        i = 1                       # joint
                    elif rng.random() < 0.05:
                        i = base - 1
                    px[xx, yy] = tone(i)
            x += w
    # Mousse dans quelques joints, sous la corniche.
    for _ in range(46):
        x, y = rng.randrange(W), rng.randrange(WALL_TOP, WALL_TOP + 22)
        for k in range(rng.randrange(2, 6)):
            if px[(x + k) % W, y][:3] == SLATE[1]:
                px[(x + k) % W, y] = MOSS + (255,)

    # --- Contreforts : un pilier plus clair devant le mur, avec un larmier.
    for pier in range(0, W, PIER_STEP):
        for yy in range(WALL_TOP, H):
            half = PIER_HALF + (2 if yy > WALL_TOP + 26 else 0)     # le pied s'élargit
            for dx in range(-half, half + 1):
                i = 4
                if dx <= -half + 1:
                    i = 5
                elif dx >= half - 2:
                    i = 2
                if dx in (-half, half):
                    i = 0
                if (yy - WALL_TOP) % 11 == 10 and abs(dx) < half:
                    i = 2                           # joints des assises du pilier
                if yy in (WALL_TOP + 25, WALL_TOP + 26):
                    i = 5 if yy == WALL_TOP + 25 else 1     # larmier
                put(pier + dx, yy, i)

    # --- Arches brisées : claveaux, puis l'ouverture (vide), avec l'épaisseur de la voûte dans l'ombre.
    for arch in range(0, W, PIER_STEP):
        cx = arch + PIER_STEP * 0.5
        for yy in range(WALL_TOP, H):
            for xx in range(int(cx) - ARCH_HALF - RING - 2, int(cx) + ARCH_HALF + RING + 3):
                dx = xx + 0.5 - cx
                inside = in_ogive(dx, yy, ARCH_HALF, ARCH_RADIUS)
                ring = in_ogive(dx, yy, ARCH_HALF + RING, ARCH_RADIUS + RING)
                edge = in_ogive(dx, yy, ARCH_HALF + RING + 1, ARCH_RADIUS + RING + 1)
                if inside:
                    back = in_ogive(dx - 9.0, yy + 3.0, ARCH_HALF, ARCH_RADIUS)     # le fond de la voûte, décalé
                    if back:
                        px[xx % W, yy] = (0, 0, 0, 0)
                    else:
                        put(xx, yy, 1)
                    if not in_ogive(dx, yy, ARCH_HALF - 1, ARCH_RADIUS - 1):
                        put(xx, yy, 0)
                elif ring:
                    side = 1.0 if dx >= 0 else -1.0
                    centre_x = cx - side * (ARCH_RADIUS - ARCH_HALF)
                    angle = math.atan2(ARCH_SPRING - yy, (xx + 0.5 - centre_x) * side)
                    joint = (angle * 180.0 / math.pi) % 9.0 < 1.1
                    i = 5 if dx < 0 else 4
                    if joint:
                        i = 1
                    elif not in_ogive(dx, yy, ARCH_HALF + RING - 1, ARCH_RADIUS + RING - 1):
                        i = 6 if dx < 0 else 5      # arête extérieure éclairée
                    put(xx, yy, i)
                elif edge:
                    put(xx, yy, 0)
        for yy in range(int(ARCH_SPRING - 56), int(ARCH_SPRING - 44)):      # clef de voûte
            for dx in range(-3, 4):
                if not in_ogive(dx, yy, ARCH_HALF, ARCH_RADIUS):
                    put(int(cx) + dx, yy, 0 if abs(dx) == 3 else 5)

    # --- Corniche : bandeau clair, puis une rangée de modillons.
    for xx in range(W):
        put(xx, DECK_BOTTOM + 1, 0)
        put(xx, DECK_BOTTOM + 2, 6)
        put(xx, DECK_BOTTOM + 3, 5)
        for yy in range(DECK_BOTTOM + 4, DECK_BOTTOM + 8):
            put(xx, yy, 4 if rng.random() > 0.06 else 3)
        put(xx, DECK_BOTTOM + 8, 1)
        block = xx % 10
        for yy in range(DECK_BOTTOM + 9, WALL_TOP + 2):
            put(xx, yy, (0 if block in (0, 6) else 3) if block <= 6 else 1)
        if block <= 6:
            put(xx, WALL_TOP + 2, 0)
        if xx % 50 == 0:
            for yy in range(DECK_BOTTOM + 2, DECK_BOTTOM + 8):
                put(xx, yy, 2)

    # --- Tablier, vu en plongée : grandes dalles, de plus en plus hautes vers l'avant.
    rows = [(DECK_TOP, 3), (DECK_TOP + 3, 4), (DECK_TOP + 7, 5), (DECK_TOP + 12, 5), (DECK_TOP + 17, 7)]
    for n, (y0, h) in enumerate(rows):
        x = -rng.randrange(0, 20)
        step = 18 + n * 4
        while x < W:
            w = step + rng.randrange(-4, 7)
            base = rng.choice([4, 5, 5, 5])
            for yy in range(y0, y0 + h):
                for xx in range(max(0, x), min(W, x + w)):
                    i = base
                    if yy == y0 + h - 1 or xx == x + w - 1:
                        i = 3
                    elif rng.random() < 0.035:
                        i = base - 1
                    elif rng.random() < 0.008:
                        i = 6
                    px[xx, yy] = tone(i)
            x += w
    for xx in range(W):
        put(xx, DECK_TOP, 2)                        # l'ombre du parapet sur le tablier
        put(xx, DECK_TOP + 1, 3)

    # --- Parapet plein, percé de meurtrières ; un dé coiffé d'une pointe au droit de chaque contrefort.
    for xx in range(W):
        put(xx, RAIL_TOP, 0)
        put(xx, RAIL_TOP + 1, 6)
        put(xx, RAIL_TOP + 2, 5)
        put(xx, RAIL_TOP + 3, 1)
        for yy in range(RAIL_TOP + 4, DECK_TOP):
            i = 4 if (xx // 16 + yy // 5) % 3 else 3
            if (yy - RAIL_TOP - 4) % 5 == 4 or (xx + (yy // 5) * 8) % 16 == 0:
                i = 2
            put(xx, yy, i)
        put(xx, DECK_TOP - 1, 1)
    for slit in range(0, W, 25):
        cx = slit + 12
        if cx % PIER_STEP < PIER_HALF + 4 or cx % PIER_STEP > PIER_STEP - PIER_HALF - 4:
            continue
        for yy in range(RAIL_TOP + 5, DECK_TOP - 2):
            half = 0 if yy == RAIL_TOP + 5 else 1       # meurtrière en pointe
            for dx in range(-half - 1, half + 2):
                if abs(dx) <= half:
                    px[(cx + dx) % W, yy] = (0, 0, 0, 0)
                else:
                    put(cx + dx, yy, 0)
        put(cx, RAIL_TOP + 4, 0)
    for pier in range(0, W, PIER_STEP):
        for yy in range(1, DECK_TOP):
            half = 9
            if yy < 7:
                half = yy + 1                           # la pointe
            elif yy < 9:
                half = 10                               # le chapeau déborde
            for dx in range(-half, half + 1):
                i = 4
                if yy < 7:
                    i = 5 if dx < 0 else 3
                elif yy < 9:
                    i = 6 if yy == 7 else 4
                elif dx < -5:
                    i = 5
                elif dx > 5:
                    i = 3
                if abs(dx) == half or yy == 9 or yy == DECK_TOP - 1:
                    i = 0
                put(pier + dx, yy, i)
        put(pier, 0, 0)
        for (dx, yy) in [(0, 13), (-1, 14), (0, 14), (1, 14), (0, 15), (0, 16), (0, 17)]:     # croix gravée
            put(pier + dx, yy, 2)
    img.save(ROOT / "img" / "sol_2.png")


def retint(name):
    """Le même dessin, dans l'ardoise : chaque teinte de l'ancienne pierre devient celle du même rang."""
    src = Image.open(ROOT / "img" / f"{name}.png").convert("RGBA")
    out = src.copy()
    spx, opx = src.load(), out.load()
    for y in range(src.height):
        for x in range(src.width):
            r, g, b, a = spx[x, y]
            if a == 0:
                continue
            best, dist = 0, 1e9
            for i, c in enumerate(OLD):
                d = (r - c[0]) ** 2 + (g - c[1]) ** 2 + (b - c[2]) ** 2
                if d < dist:
                    best, dist = i, d
            if dist > 70 * 70:
                continue                             # pas de la pierre (braise, fissure colorée) : on garde
            opx[x, y] = SLATE[best] + (a,)
    out.save(ROOT / "img" / f"{name}_2.png")


if __name__ == "__main__":
    bridge()
    for name in ["plateforme", "socle", "socle_dessus", "plateforme_fragile", "trou"]:
        retint(name)
    print("OK pont d'ardoise, dalles et socles assortis")
