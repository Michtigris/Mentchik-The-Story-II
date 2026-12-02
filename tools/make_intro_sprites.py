"""Génère les images de la cinématique d'introduction : img/intro/

Décors peints en pixel art (320 x 180, affichés x4) :
  city_day.png / city_dark.png     Chartres vue du pont : maisons à colombages en volume,
                                   cathédrale, rivière. Version paisible et version en ruine.
  cathedral_day.png / _dark.png    gros plan de la façade et du toit
  bridge_dark.png                  le pont, la ville en ruine au loin (plans de Mentchik)
Éléments :
  rosace.png, rosace_broken.png    le grand vitrail (9 couleurs = les 9 gemmes)
  beam.png, glass.png, portal.png  rayon de lumière, éclats de vitrail, portail
  portrait.png, eyes.png           Mentchik en buste, et son regard
Usage : python tools/make_intro_sprites.py [--sheet apercu.png]
"""
import math
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "intro"
W, H = 320, 180
CLEAR = (0, 0, 0, 0)
OUT = (16, 16, 22, 255)
LEAD = (34, 30, 40, 255)
GEM_COLORS = [(64, 235, 210), (255, 110, 190), (255, 70, 60), (255, 150, 40), (110, 240, 110),
              (255, 224, 70), (190, 120, 255), (240, 240, 250), (120, 90, 150)]
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

# Palettes : jour paisible / ciel assombri après le drame.
DAY = dict(
    sky=[(86, 150, 214), (140, 190, 232), (214, 226, 232), (250, 226, 190)],
    cloud=[(255, 255, 255), (226, 234, 244)],
    far=[(150, 170, 190), (176, 192, 206)],
    wall=[(236, 222, 190), (214, 196, 160), (176, 158, 126)],     # crépi : clair, moyen, ombre
    timber=(110, 74, 48),
    roof=[(196, 96, 64), (150, 66, 48), (104, 44, 40)],           # tuiles
    slate=[(108, 124, 150), (78, 92, 118), (54, 64, 86)],         # ardoise
    stone=[(232, 222, 198), (204, 192, 166), (160, 148, 126), (112, 102, 90)],
    copper=[(120, 190, 160), (84, 150, 128), (56, 110, 98)],      # toit vert de la cathédrale
    window=(60, 70, 96), lit=(255, 226, 130),
    water=[(96, 150, 196), (70, 120, 170), (150, 196, 224)],
    green=[(104, 150, 84), (72, 116, 66)], leaf=(150, 190, 100),
    out=(40, 32, 36),
)
DARK = dict(
    sky=[(22, 22, 40), (40, 38, 62), (66, 58, 84), (104, 78, 96)],
    cloud=[(70, 66, 92), (46, 44, 68)],
    far=[(46, 46, 66), (58, 56, 78)],
    wall=[(128, 122, 124), (100, 96, 104), (72, 70, 84)],
    timber=(44, 36, 40),
    roof=[(104, 62, 62), (76, 44, 52), (50, 30, 42)],
    slate=[(64, 70, 92), (46, 52, 74), (32, 36, 54)],
    stone=[(132, 128, 132), (104, 102, 112), (76, 76, 92), (50, 50, 66)],
    copper=[(60, 96, 96), (44, 74, 80), (30, 52, 62)],
    window=(18, 18, 30), lit=(18, 18, 30),
    water=[(40, 48, 78), (28, 34, 60), (70, 76, 108)],
    green=[(50, 66, 60), (36, 50, 50)], leaf=(66, 84, 70),
    out=(12, 10, 18),
)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def sky(P, w=W, h=H, horizon=118):
    """Dégradé tramé du ciel."""
    img = Image.new("RGBA", (w, h), rgba(P["sky"][-1]))
    px = img.load()
    bands = P["sky"]
    for y in range(h):
        t = min(1.0, y / horizon) * (len(bands) - 1)
        i = min(len(bands) - 2, int(t))
        f = t - i
        row = tuple(round(bands[i][k] + (bands[i + 1][k] - bands[i][k]) * f) for k in range(3))   # dégradé lisse
        for x in range(w):
            px[x, y] = rgba(row)
    return img


def clouds(img, P, seed, count=7, y_max=70):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        cx, cy = rnd.randint(0, img.width), rnd.randint(8, y_max)
        length = rnd.randint(18, 46)
        for k in range(length // 5):
            x = cx + k * 5 - length // 2
            r = rnd.randint(3, 6)
            d.ellipse([x - r, cy - r + 2, x + r, cy + r], fill=rgba(P["cloud"][1]))
            d.ellipse([x - r + 1, cy - r, x + r - 1, cy + r - 3], fill=rgba(P["cloud"][0]))
        d.rectangle([cx - length // 2, cy + 2, cx + length // 2, cy + 5], fill=rgba(P["cloud"][1]))


def house(P, w, h, depth, style, seed, ruined=False):
    """Maison à colombages vue de face : grand toit pentu au-dessus de la façade, pignon dans l'ombre
    sur la droite (volume), lucarne, cheminée, étage en encorbellement."""
    rnd = random.Random(seed)
    roof_h = rnd.randint(11, 16)
    lw, lh = w + depth + 6, h + roof_h + 10
    img = Image.new("RGBA", (lw, lh), CLEAR)
    d = ImageDraw.Draw(img)
    x0, base = 2, lh - 1
    top = base - h
    out = rgba(P["out"])
    tim = rgba(P["timber"])
    roofc = P["slate"] if style == "slate" else P["roof"]
    ridge_y = top - roof_h
    # pignon de droite, dans l'ombre
    d.polygon([(x0 + w, top), (x0 + w + depth, top - 2), (x0 + w + depth, base - 2), (x0 + w, base)], fill=rgba(P["wall"][2]), outline=out)
    d.polygon([(x0 + w, top + 1), (x0 + w + depth // 2, ridge_y), (x0 + w + depth, top - 1)], fill=rgba(P["wall"][2]), outline=out)
    d.line([(x0 + w + depth // 2, ridge_y + 4), (x0 + w + depth // 2, base - 2)], fill=tim)
    d.line([(x0 + w + 1, top + 6), (x0 + w + depth - 1, top + 4)], fill=tim)
    # façade : rez-de-chaussée, puis étage qui avance d'un pixel
    floor_y = top + h // 2
    d.rectangle([x0 + 1, floor_y, x0 + w - 1, base], fill=rgba(P["wall"][1]), outline=out)
    d.rectangle([x0, top, x0 + w, floor_y], fill=rgba(P["wall"][0]), outline=out)
    d.rectangle([x0, floor_y - 1, x0 + w, floor_y], fill=tim)
    posts = max(2, w // 8)
    for k in range(1, posts):
        x = x0 + round(w * k / posts)
        d.line([(x, top), (x, base)], fill=tim)
    d.line([(x0 + 1, floor_y - 2), (x0 + w // posts - 1, top + 1)], fill=tim)             # écharpes dans les angles
    d.line([(x0 + w - 1, floor_y - 2), (x0 + w - w // posts + 1, top + 1)], fill=tim)
    # fenêtres à volets, porte
    for row_y in (top + 4, floor_y + 4):
        for k in range(posts):
            x = x0 + round(w * k / posts) + 2
            cell = w // posts
            if cell < 6 or (row_y > floor_y and k == posts // 2):
                continue
            lit = rnd.random() < 0.5
            d.rectangle([x, row_y, x + cell - 5, row_y + 6], fill=rgba(P["lit"] if lit else P["window"]), outline=out)
            d.line([(x + (cell - 5) // 2, row_y + 1), (x + (cell - 5) // 2, row_y + 5)], fill=out)
    door_x = x0 + round(w * (posts // 2) / posts) + 1
    d.rectangle([door_x, base - 10, door_x + 5, base], fill=tim, outline=out)
    d.pieslice([door_x, base - 13, door_x + 5, base - 7], 180, 360, fill=tim, outline=out)
    # toit : grand pan de face
    roof = [(x0 - 2, top + 1), (x0 + 3, ridge_y), (x0 + w + depth // 2, ridge_y), (x0 + w + 2, top + 1)]
    d.polygon(roof, fill=rgba(roofc[1]), outline=out)
    for y in range(ridge_y + 3, top + 1, 3):                                             # rangs de tuiles
        t = (y - ridge_y) / (top + 1 - ridge_y)
        xa, xb = x0 + 3 - 5 * t, x0 + w + depth // 2 + (2 - depth // 2) * t
        d.line([(xa + 1, y), (xb - 1, y)], fill=rgba(roofc[2]))
        for x in range(int(xa) + 2 + (y % 2) * 2, int(xb) - 1, 4):
            d.point((x, y - 1), fill=rgba(roofc[0]))
    d.line([(x0 + 4, ridge_y + 1), (x0 + w + depth // 2 - 1, ridge_y + 1)], fill=rgba(roofc[0]))
    if w >= 24:                                                                           # lucarne
        lx = x0 + w // 2 - 4
        ly = top - roof_h // 2
        d.rectangle([lx, ly, lx + 7, ly + 6], fill=rgba(P["wall"][0]), outline=out)
        d.polygon([(lx - 1, ly), (lx + 3, ly - 4), (lx + 4, ly - 4), (lx + 8, ly)], fill=rgba(roofc[0]), outline=out)
        d.rectangle([lx + 2, ly + 2, lx + 5, ly + 5], fill=rgba(P["lit"] if rnd.random() < 0.5 else P["window"]))
    cxm = x0 + (w * 3) // 4                                                              # cheminée
    d.rectangle([cxm, ridge_y - 6, cxm + 4, ridge_y + 2], fill=rgba(P["stone"][2]), outline=out)
    d.line([(cxm - 1, ridge_y - 6), (cxm + 5, ridge_y - 6)], fill=out)
    if ruined:
        px = img.load()
        hx, hy = x0 + rnd.randint(w // 4, w // 2), ridge_y + roof_h // 2
        for _ in range(140):                                                              # toit crevé : on voit la charpente noire
            x, y = int(hx + rnd.gauss(0, w * 0.14)), int(hy + rnd.gauss(0, roof_h * 0.25))
            if 0 <= x < lw and ridge_y < y < top and px[x, y][3]:
                px[x, y] = (10, 9, 16, 255)
        for _ in range(3):                                                                # fissures
            x, y = rnd.randint(x0 + 3, x0 + w - 3), top + rnd.randint(1, 6)
            for _ in range(rnd.randint(7, 14)):
                if 0 <= x < lw and 0 <= y < lh and px[x, y][3]:
                    px[x, y] = out
                x += rnd.choice((-1, 0, 1))
                y += 1
    return img


def paste_bottom(scene, layer, x, base_y):
    scene.alpha_composite(layer, (int(x), int(base_y - layer.height + 1)))


def rosace_small(d, cx, cy, r, broken, plain=None):
    """Petite rose. `plain` (une couleur) : verre sans couleur, simple remplage de pierre.
    Sinon c'est LE vitrail : plein de couleurs, sans plomb noir."""
    d.ellipse([cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2], fill=(60, 52, 56, 255))
    d.ellipse([cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1], fill=(124, 112, 104, 255))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(8, 8, 14, 255) if broken else (plain if plain else (255, 200, 70, 255)))
    if broken:
        return
    if plain:
        stone = (124, 112, 104, 255)
        d.line([(cx - r, cy), (cx + r, cy)], fill=stone)
        d.line([(cx, cy - r), (cx, cy + r)], fill=stone)
        d.point((cx, cy), fill=(60, 52, 56, 255))
        return
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            dist = math.hypot(x - cx, y - cy)
            if dist > r - 0.3:
                continue
            a = (math.atan2(y - cy, x - cx) + math.tau) % math.tau
            if dist < 1.6:
                col = (255, 248, 210)
            elif dist < r * 0.58:
                col = GEM_COLORS[(int(a / math.tau * 8 + 0.5) * 3) % 8]
            else:
                col = GEM_COLORS[(int(a / math.tau * 12) * 5 + 1) % 8]
            d.point((x, y), fill=rgba(col))


def cathedral(P, ruined=False):
    """Notre-Dame de Chartres, vue du sud-ouest : la façade aux trois portails entre ses deux flèches
    inégales (la flamboyante, plus haute, à gauche), la longue nef au toit vert rythmée de contreforts
    et d'arcs-boutants, le bras du transept avec sa rose et son porche, le chevet arrondi."""
    w, h = 152, 120
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    px = img.load()
    out = rgba(P["out"])
    s = [rgba(c) for c in P["stone"]]
    cop = [rgba(c) for c in P["copper"]]
    sl = [rgba(c) for c in P["slate"]]
    win = rgba(P["window"])
    door = rgba(P["timber"])
    base = h - 1

    def glass(x, y, k):
        pass                                # seuls le grand vitrail est en couleur

    def lancet(x, y0, y1, wd, k=0, lit=True):
        """Baie en ogive : `wd` pixels de large, pointe en haut, quelques verres de couleur."""
        d.rectangle([x, y0 + (1 if wd > 2 else 0), x + wd - 1, y1], fill=win)
        if wd >= 3:
            d.line([(x + 1, y0), (x + wd - 2, y0)], fill=win)
        if lit:
            glass(x, y0 + 2 + k % 2, k)
            if y1 - y0 > 7:
                glass(x + wd - 1, y0 + 6 - k % 2, k + 3)
            if y1 - y0 > 11:
                glass(x + (wd - 1) // 2, y1 - 2, k + 5)

    def shade(x0, y0, x1, y1, amount=0.8):
        """Ombre portée : assombrit ce qui est déjà dessiné."""
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                r, g, b, a = px[x, y]
                if a and (r, g, b, a) != out:
                    px[x, y] = (int(r * amount), int(g * amount), int(b * (amount + 0.06)), a)

    def spire(cx, top, apex, half, fancy):
        """Flèche octogonale : trois pans (clair, moyen, ombre), écailles, croix au sommet."""
        for y in range(apex, top + 1):
            t = (y - apex) / float(top - apex)
            hw = int(round(half * t))
            for x in range(cx - hw, cx + hw + 1):
                rel = (x - cx) / float(max(1, hw))
                px[x, y] = s[0] if rel < -0.34 else (s[1] if rel < 0.4 else s[2])
            px[cx - hw, y] = out
            px[cx + hw, y] = out
            if hw >= 2 and (y - apex) % 3 == 0:                    # écailles
                for x in range(cx - hw + 1 + (y // 3) % 2, cx + hw, 2):
                    px[x, y] = s[2] if x <= cx else s[3]
            if fancy and hw >= 1 and (y - apex) % 4 == 2:          # crochets de la flèche flamboyante
                px[cx - hw - 1, y] = out
                px[cx + hw + 1, y] = out
        if fancy:                                                  # lucarnes ajourées
            for yy in range(top - 6, apex + 12, -9):
                d.line([(cx, yy), (cx, yy + 3)], fill=win)
        for yy in range(apex - 4, apex):
            px[cx, yy] = out
        px[cx - 1, apex - 3] = out
        px[cx + 1, apex - 3] = out

    def tower(x0, wd, top, apex, fancy, seed):
        x1 = x0 + wd - 1
        cx = x0 + wd // 2
        d.rectangle([x0, top, x1, base], fill=s[0], outline=out)
        d.rectangle([x1 - 4, top + 1, x1 - 1, base - 1], fill=s[2])            # face à l'ombre
        d.line([(x0 + 2, top + 1), (x0 + 2, base - 1)], fill=s[1])             # contreforts d'angle
        d.line([(x1 - 5, top + 1), (x1 - 5, base - 1)], fill=s[3])
        for yy in (top + 26, top + 48, base - 20):                             # bandeaux
            d.line([(x0 + 1, yy), (x1 - 1, yy)], fill=s[3])
            d.line([(x0 + 1, yy + 1), (x1 - 5, yy + 1)], fill=s[1])
        for bx in (x0 + 4, x0 + 9):                                            # beffroi : baies à abat-sons
            lancet(bx, top + 5, top + 23, 3, lit=False)
            for yy in range(top + 9, top + 23, 3):
                d.line([(bx, yy), (bx + 2, yy)], fill=s[3])
        for k, bx in enumerate((x0 + 4, x0 + 9)):                              # étage des fenêtres
            lancet(bx, top + 30, top + 45, 3, seed + k)
            if top + 52 < base - 26:
                lancet(bx, top + 52, base - 23, 3, seed + 2 + k)
        lancet(cx - 2, base - 15, base - 4, 4, seed + 6)
        # corniche, tambour octogonal, clochetons, flèche
        d.rectangle([x0 - 1, top - 1, x1 + 1, top], fill=s[1], outline=out)
        drum_top = top - (11 if fancy else 7)
        d.rectangle([x0 + 3, drum_top, x1 - 3, top - 2], fill=s[0], outline=out)
        d.rectangle([x1 - 6, drum_top + 1, x1 - 4, top - 2], fill=s[2])
        for bx in ((cx - 3, cx + 1) if fancy else (cx - 1,)):
            d.rectangle([bx, drum_top + 3, bx + (1 if fancy else 2), top - 3], fill=win)
        for ex in (x0, x1 - 2):                                                # clochetons d'angle
            tip = drum_top - (5 if fancy else 2)
            d.polygon([(ex, top - 2), (ex + 1, tip), (ex + 2, top - 2)], fill=s[0], outline=out)
            px[ex + 1, tip - 1] = out
        if fancy:                                                              # gâbles ajourés du tambour
            for gx in (cx - 5, cx + 1):
                d.polygon([(gx, drum_top), (gx + 2, drum_top - 5), (gx + 4, drum_top)], fill=s[1], outline=out)
        spire(cx, drum_top, apex, (wd - 7) // 2, fancy)

    # ------------------------------------------------------------------ nef
    n0, n1 = 62, 138
    ridge, eave, aisle = 50, 70, 94
    d.rectangle([n0, eave, n1, aisle], fill=s[1], outline=out)                 # mur des fenêtres hautes
    d.rectangle([n0, aisle + 2, n1, base], fill=s[0], outline=out)             # bas-côté
    d.rectangle([n0, aisle - 2, n1 + 1, aisle + 2], fill=sl[1], outline=out)   # son toit en appentis
    d.line([(n0 + 1, aisle - 1), (n1, aisle - 1)], fill=sl[0])
    d.line([(n0 + 1, base - 3), (n1 - 1, base - 3)], fill=s[1])                # soubassement
    d.line([(n0 + 1, base - 1), (n1 - 1, base - 1)], fill=s[2])
    # grand toit de cuivre vert
    d.polygon([(n0, eave), (n0, ridge), (n1 - 4, ridge), (n1, eave)], fill=cop[1], outline=out)
    for y in range(ridge + 1, ridge + 4):
        d.line([(n0 + 1, y), (n1 - 5 + (y - ridge) // 2, y)], fill=cop[0])
    for x in range(n0 + 3, n1 - 2, 4):                                         # joints debout
        d.line([(x, ridge + 2), (x, eave - 1)], fill=cop[2])
    d.line([(n0 + 1, eave - 1), (n1 - 1, eave - 1)], fill=cop[2])
    d.line([(n0, ridge - 1), (n1 - 4, ridge - 1)], fill=out)                   # crête de faîtage
    for x in range(n0 + 4, n1 - 4, 5):
        px[x, ridge - 2] = out
    d.line([(n0, eave), (n1, eave)], fill=out)
    d.line([(n0 + 1, eave + 1), (n1 - 1, eave + 1)], fill=s[0])                # corniche
    # travées : fenêtres hautes (deux lancettes sous un oculus), fenêtre du bas-côté,
    # culée à pinacle et ses deux arcs-boutants
    for k, xb in enumerate(range(n0 + 4, n1 - 8, 12)):
        wx = xb + 5
        lancet(wx, 78, 90, 2, k)
        lancet(wx + 3, 78, 90, 2, k + 4)
        d.rectangle([wx + 1, 73, wx + 3, 76], fill=win)
        glass(wx + 2, 74, k + 2)
        glass(wx + 2, 75, k + 6)
        lancet(wx, 101, 113, 5, k + 1)
        d.line([(wx + 2, 103), (wx + 2, 113)], fill=s[2])                      # meneau
        d.line([(wx - 1, 114), (wx + 5, 114)], fill=s[2])                      # appui
        for ya, yb in ((86, 76), (92, 82)):                                    # arcs-boutants
            d.line([(xb + 2, ya), (xb + 5, yb)], fill=s[3])
            d.line([(xb + 2, ya + 1), (xb + 5, yb + 1)], fill=s[0])
        d.rectangle([xb, 84, xb + 2, base], fill=s[0])                         # culée
        d.line([(xb + 2, 84), (xb + 2, base)], fill=s[3])
        d.line([(xb - 1, 84), (xb - 1, base)], fill=out)
        d.rectangle([xb - 1, 106, xb + 3, base], fill=s[0], outline=out)       # son empattement
        d.line([(xb + 2, 107), (xb + 2, base - 1)], fill=s[2])
        d.line([(xb - 1, 84), (xb + 3, 84)], fill=out)
        d.polygon([(xb, 83), (xb + 1, 78), (xb + 2, 83)], fill=s[1], outline=out)   # pinacle
        px[xb + 1, 77] = out
    shade(n0 + 1, eave + 1, n0 + 5, base - 1)                                  # ombre de la tour
    # ------------------------------------------------------------------ chevet arrondi
    d.polygon([(n1 - 4, ridge), (n1, ridge + 2), (148, eave), (n1, eave)], fill=cop[2], outline=out)
    d.rectangle([n1, eave, 146, aisle], fill=s[2], outline=out)
    d.line([(n1 + 1, eave + 1), (n1 + 1, aisle - 1)], fill=s[1])
    d.line([(145, eave + 1), (145, aisle - 1)], fill=s[3])
    lancet(n1 + 3, 76, 90, 2, 3)
    d.polygon([(n1, aisle - 2), (150, aisle + 2), (150, base), (n1, base)], fill=s[2], outline=out)
    d.polygon([(n1, aisle - 3), (151, aisle + 2), (n1, aisle + 2)], fill=sl[2], outline=out)
    d.line([(n1 + 1, aisle + 3), (n1 + 1, base - 1)], fill=s[1])
    d.rectangle([148, aisle + 3, 149, base - 1], fill=s[3])
    lancet(n1 + 3, 102, 113, 3, 5)
    lancet(n1 + 8, 102, 113, 2, 7)
    d.rectangle([n1 + 6, 100, n1 + 6, base], fill=s[1])
    # ------------------------------------------------------------------ bras sud du transept
    t0, t1 = 98, 122
    tc = (t0 + t1) // 2
    d.rectangle([t0, 62, t1, base], fill=s[0], outline=out)
    d.rectangle([t1 - 3, 63, t1 - 1, base - 1], fill=s[2])
    d.polygon([(t0 - 1, 62), (tc, 44), (t1 + 1, 62)], fill=s[1], outline=out)  # pignon
    d.line([(tc + 1, 47), (t1 - 1, 61)], fill=s[2])
    d.rectangle([tc - 1, 53, tc + 1, 58], fill=win)
    px[tc, 52] = win
    for yy in range(41, 44):                                                   # croix du pignon
        px[tc, yy] = out
    px[tc - 1, 42] = out
    px[tc + 1, 42] = out
    for ex in (t0, t1 - 2):                                                    # tourelles d'angle
        d.rectangle([ex, 54, ex + 2, 62], fill=s[0], outline=out)
        d.polygon([(ex, 54), (ex + 1, 48), (ex + 2, 54)], fill=s[1], outline=out)
    d.line([(t0 + 1, 63), (t1 - 4, 63)], fill=s[1])
    rosace_small(d, tc, 74, 6, ruined, plain=win)
    for k, lx in enumerate(range(t0 + 4, t1 - 4, 4)):                          # cinq lancettes sous la rose
        lancet(lx, 85, 95, 2, k * 2)
    d.line([(t0 + 1, 97), (t1 - 1, 97)], fill=s[3])
    d.line([(t0 + 1, 98), (t1 - 4, 98)], fill=s[1])
    # porche : trois portails sous gâbles, un perron
    for gx, half, top in ((t0 + 5, 3, 104), (tc, 4, 101), (t1 - 5, 3, 104)):
        d.polygon([(gx - half - 1, top + 5), (gx, top - 3), (gx + half + 1, top + 5)], fill=s[1], outline=out)
        d.rectangle([gx - half + 1, top + 5, gx + half - 1, base - 2], fill=door)
        d.line([(gx - half + 2, top + 4), (gx + half - 2, top + 4)], fill=door)
        d.line([(gx, top + 6), (gx, base - 2)], fill=out)
        d.line([(gx - half, top + 5), (gx - half, base - 2)], fill=out)
        d.line([(gx + half, top + 5), (gx + half, base - 2)], fill=out)
    d.rectangle([t0 - 2, base - 1, t1 + 2, base], fill=s[1], outline=out)
    d.line([(t0 - 1, base - 2), (t1 + 1, base - 2)], fill=s[0])
    shade(t1 + 1, eave + 1, t1 + 4, base - 2)                                  # ombre du transept
    # ------------------------------------------------------------------ façade ouest
    f0, f1, fc = 24, 46, 35
    d.rectangle([f0, 58, f1, base], fill=s[0], outline=out)
    d.polygon([(f0, 58), (fc, 45), (f1, 58)], fill=s[1], outline=out)          # pignon
    d.rectangle([fc - 1, 50, fc + 1, 55], fill=win)
    px[fc, 49] = win
    for x in range(f0 + 2, f1 - 1, 2):                                         # galerie des rois
        d.line([(x, 60), (x, 63)], fill=s[3])
    d.line([(f0 + 1, 59), (f1 - 1, 59)], fill=s[2])
    d.line([(f0 + 1, 64), (f1 - 1, 64)], fill=s[2])
    rosace_small(d, fc, 74, 7, ruined)
    d.line([(f0 + 1, 84), (f1 - 1, 84)], fill=s[2])
    for k, lx in enumerate((fc - 8, fc - 2, fc + 5)):                          # trois lancettes
        lancet(lx, 87, 98, 4 if k == 1 else 3, k * 3)
    d.line([(f0 + 1, 100), (f1 - 1, 100)], fill=s[3])
    d.line([(f0 + 1, 101), (f1 - 1, 101)], fill=s[1])
    for gx, half, top in ((fc - 7, 2, 108), (fc, 3, 105), (fc + 7, 2, 108)):   # portail royal
        d.rectangle([gx - half - 1, top, gx + half + 1, base - 1], fill=s[2])
        d.line([(gx - half, top - 1), (gx + half, top - 1)], fill=s[2])
        d.rectangle([gx - half, top + 1, gx + half, base - 1], fill=door)
        d.line([(gx - half + 1, top), (gx + half - 1, top)], fill=s[0])        # tympan
        d.line([(gx, top + 3), (gx, base - 1)], fill=out)
    d.line([(f0 + 1, base - 1), (f1 - 1, base - 1)], fill=s[1])
    # les deux tours : la flèche flamboyante (nord) à gauche, la flèche romane (sud) à droite
    tower(6, 19, 44, 5, True, 1)
    tower(46, 19, 48, 16, False, 5)
    shade(f0 + 1, 59, f0 + 3, base - 1)                                        # ombre de la tour de gauche
    # grain de la pierre : quelques assises marquées
    rnd = random.Random(5)
    for _ in range(420):
        x, y = rnd.randint(1, w - 4), rnd.randint(40, base - 2)
        if px[x, y] == s[0] and px[x + 1, y] == s[0] and px[x + 2, y] == s[0]:
            px[x, y] = s[1]
            px[x + 1, y] = s[1]
    if ruined:
        for _ in range(300):                                     # la flèche de gauche est brisée
            x, y = int(15 + rnd.gauss(0, 5)), int(16 + rnd.gauss(0, 8))
            if 0 <= x < w and 0 <= y < 32:
                px[x, y] = CLEAR
        for cx_ in (78, 130):                                    # le toit est crevé
            for _ in range(160):
                x, y = int(cx_ + rnd.gauss(0, 5)), int(60 + rnd.gauss(0, 4))
                if n0 < x < n1 and ridge + 1 <= y < eave:
                    px[x, y] = (10, 10, 18, 255)
    return img


def bridge(d, P, x0, x1, y, arches=3):
    """Pont de pierre à arches, avec parapet."""
    out = rgba(P["out"])
    s = P["stone"]
    d.rectangle([x0, y, x1, y + 16], fill=rgba(s[1]), outline=out)
    d.rectangle([x0, y - 4, x1, y], fill=rgba(s[0]), outline=out)
    span = (x1 - x0) / arches
    for k in range(arches):
        ax = x0 + span * k + 5
        d.pieslice([ax, y + 5, ax + span - 10, y + 30], 180, 360, fill=rgba(P["water"][1]), outline=out)
        d.rectangle([ax + 1, y + 17, ax + span - 11, y + 20], fill=rgba(P["water"][1]))
    for x in range(int(x0), int(x1), 9):                          # pierres
        d.point((x + 3, y + 3), fill=rgba(s[2]))
        d.line([(x, y - 3), (x, y - 1)], fill=rgba(s[2]))


def river(d, P, y0, seed):
    rnd = random.Random(seed)
    d.rectangle([0, y0, W, H], fill=rgba(P["water"][0]))
    for _ in range(90):
        x, y = rnd.randint(0, W), rnd.randint(y0 + 2, H - 1)
        length = rnd.randint(3, 12)
        d.line([(x, y), (x + length, y)], fill=rgba(P["water"][2] if rnd.random() < 0.4 else P["water"][1]))


def skyline(scene, P, y, seed, tone=0):
    """Maisons lointaines, en silhouette."""
    rnd = random.Random(seed)
    d = ImageDraw.Draw(scene)
    x = -4
    while x < W:
        w, h = rnd.randint(8, 16), rnd.randint(8, 20)
        d.rectangle([x, y - h, x + w, y], fill=rgba(P["far"][tone]))
        d.polygon([(x - 1, y - h), (x + w // 2, y - h - rnd.randint(4, 8)), (x + w + 1, y - h)], fill=rgba(P["far"][tone]))
        x += w + rnd.randint(-2, 3)


def tree(d, P, x, y, r, seed):
    """Arbre rond : tronc, feuillage en trois boules, côté éclairé."""
    rnd = random.Random(seed)
    out = rgba(P["out"])
    d.rectangle([x - 1, y - r, x + 1, y], fill=rgba(P["timber"]))
    for dx, dy, rr in ((-r * 0.5, -r * 1.2, r * 0.8), (r * 0.5, -r * 1.3, r * 0.8), (0, -r * 1.9, r * 0.9)):
        d.ellipse([x + dx - rr, y + dy - rr, x + dx + rr, y + dy + rr], fill=rgba(P["green"][1]), outline=out)
    for dx, dy, rr in ((-r * 0.6, -r * 1.4, r * 0.5), (-r * 0.1, -r * 2.1, r * 0.55)):
        d.ellipse([x + dx - rr, y + dy - rr, x + dx + rr, y + dy + rr], fill=rgba(P["leaf"]))
    for _ in range(5):
        d.point((x + rnd.randint(-r, r), y - rnd.randint(r, int(r * 2.4))), fill=rgba(P["leaf"]))


def grass(scene, P, poly, seed, density=0.09):
    """Remplit une zone d'herbe : dégradé clair en haut, touffes, fleurs."""
    mask = Image.new("L", scene.size, 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    box = mask.getbbox()
    if box is None:
        return
    rnd = random.Random(seed)
    px, mk = scene.load(), mask.load()
    for y in range(box[1], box[3]):
        t = (y - box[1]) / max(1, box[3] - box[1])
        for x in range(box[0], box[2]):
            if not mk[x, y]:
                continue
            px[x, y] = rgba(tuple(round(P["green"][0][k] + (P["green"][1][k] - P["green"][0][k]) * t) for k in range(3)))
            r = rnd.random()
            if r < density:
                px[x, y] = rgba(P["leaf"])                       # brin clair
            elif r < density * 1.25 and P is DAY:
                px[x, y] = rgba(rnd.choice([(255, 236, 120), (255, 250, 250), (240, 130, 150)]))   # fleurs


def city(ruined):
    """Chartres : la cathédrale sur sa butte, la ville basse à colombages, l'Eure et son pont.
    Le pont relie les deux quais ; une rue pavée monte de la rive gauche jusqu'au parvis."""
    P = DARK if ruined else DAY
    scene = sky(P)
    clouds(scene, P, 3 if not ruined else 11, count=7 if not ruined else 12, y_max=60 if not ruined else 80)
    d = ImageDraw.Draw(scene)
    out = rgba(P["out"])
    s = P["stone"]
    if not ruined:                                                # soleil
        d.ellipse([262, 18, 282, 38], fill=(255, 246, 200, 255))
        d.ellipse([265, 21, 279, 35], fill=(255, 255, 236, 255))
    # collines au loin, puis toits lointains
    d.polygon([(0, 108), (40, 92), (90, 100), (140, 88), (200, 98), (260, 86), (W, 100), (W, 130), (0, 130)], fill=rgba(P["far"][1]))
    d.polygon([(0, 116), (60, 104), (120, 110), (210, 102), (W, 112), (W, 134), (0, 134)], fill=rgba(P["far"][0]))
    skyline(scene, P, 122, 6, 0)
    # la butte de la cathédrale
    hill = [(40, 150), (70, 132), (100, 124), (240, 124), (268, 132), (296, 150)]
    grass(scene, P, hill, 1)
    d.line(hill, fill=out)
    paste_bottom(scene, cathedral(P, ruined), 86, 126)
    for tx, ty, tr in ((66, 138, 5), (78, 132, 4), (252, 131, 5), (266, 138, 4), (244, 127, 3)):
        tree(d, P, tx, ty, tr, tx)
    # rangée du fond, de part et d'autre de la butte
    rnd = random.Random(21)
    for x, hw, hh in ((-6, 26, 26), (22, 22, 30), (268, 24, 28), (294, 26, 24)):
        paste_bottom(scene, house(P, hw, hh, 7, rnd.choice(("tile", "slate")), x + 50, ruined), x, 144)
    # les berges et la rivière, qui vient du fond et s'élargit vers nous
    grass(scene, P, [(0, 144), (118, 144), (84, H), (0, H)], 2)
    grass(scene, P, [(W, 144), (202, 144), (236, H), (W, H)], 3)
    water = [(124, 138), (196, 138), (238, H), (82, H)]
    d.polygon(water, fill=rgba(P["water"][0]))
    wr = random.Random(2)
    for _ in range(70):
        y = wr.randint(140, H - 1)
        half = 36 + (y - 138) * 1.0
        x = 160 + wr.randint(int(-half) + 4, int(half) - 12)
        d.line([(x, y), (x + wr.randint(3, 10), y)], fill=rgba(P["water"][2] if wr.random() < 0.4 else P["water"][1]))
    for (xa, ya), (xb, yb) in (((124, 138), (82, H)), ((196, 138), (238, H))):          # quais de pierre
        for k in range(3):
            d.line([(xa + (k - 1), ya), (xb + (k - 1), yb)], fill=rgba(s[1] if k == 1 else s[3]))
    # la rue pavée : elle longe les quais, passe le pont, et monte au parvis
    road = rgba(s[1])
    d.polygon([(0, 150), (104, 146), (104, 153), (0, 158)], fill=road, outline=out)      # rive gauche
    d.polygon([(W, 150), (216, 146), (216, 153), (W, 158)], fill=road, outline=out)      # rive droite
    d.polygon([(92, 147), (104, 147), (122, 127), (114, 127)], fill=road, outline=out)   # montée au parvis
    for x in range(4, 100, 9):
        d.point((x, 152), fill=rgba(s[2]))
        d.point((W - x, 152), fill=rgba(s[2]))
    bridge(d, P, 100, 220, 148)
    # premier plan : maisons des deux rives, arbres
    for x, hw, hh, seed in ((-10, 34, 34, 91), (30, 28, 28, 92), (252, 30, 30, 93), (286, 36, 36, 94)):
        paste_bottom(scene, house(P, hw, hh, 9, "tile" if seed % 2 else "slate", seed, ruined), x, 184)
    for tx, ty, tr in ((70, 176, 5), (246, 178, 5)):
        tree(d, P, tx, ty, tr, tx)
    if ruined:                                                    # fumées
        for fx, fy in ((34, 110), (284, 108), (164, 36)):
            for k in range(14):
                r = 3 + k * 0.5
                d.ellipse([fx + k * 2 - r, fy - k * 5 - r, fx + k * 2 + r, fy - k * 5 + r], fill=rgba(P["cloud"][1] if k % 2 else P["cloud"][0]))
    return scene


def cathedral_close(ruined):
    """Gros plan : le pignon, le grand vitrail et le toit où se pose le démon."""
    P = DARK if ruined else DAY
    final = sky(P, h=240, horizon=210)                             # 60 px de ciel en plus : la caméra descend du toit au vitrail
    clouds(final, P, 7, count=8, y_max=120)
    scene = Image.new("RGBA", (W, H), CLEAR)
    d = ImageDraw.Draw(scene)
    out = rgba(P["out"])
    s = P["stone"]
    # nef et toit vert qui fuient vers la droite
    d.polygon([(160, 44), (330, 22), (330, 96), (212, 96)], fill=rgba(P["copper"][1]), outline=out)
    d.line([(160, 44), (330, 22)], fill=rgba(P["copper"][0]), width=3)
    for k in range(1, 9):
        d.line([(160 + k * 21, 46 - k * 2.6), (212 + k * 15, 96)], fill=rgba(P["copper"][2]))
    d.rectangle([212, 96, 330, 180], fill=rgba(s[2]), outline=out)
    for k in range(4):
        x = 226 + k * 26
        d.rectangle([x, 104, x + 6, 180], fill=rgba(s[1]), outline=out)
        d.rectangle([x + 10, 116, x + 18, 168], fill=rgba(P["window"]), outline=out)
        d.pieslice([x + 10, 108, x + 18, 124], 180, 360, fill=rgba(P["window"]), outline=out)
    # façade : pignon
    d.rectangle([96, 96, 224, 180], fill=rgba(s[0]), outline=out)
    d.polygon([(96, 96), (160, 44), (224, 96)], fill=rgba(s[1]), outline=out)
    for y in range(104, 180, 12):                                 # assises de pierre
        d.line([(97, y), (223, y)], fill=rgba(s[1]))
        for x in range(100 + (y // 12 % 2) * 9, 224, 18):
            d.line([(x, y), (x, y + 11)], fill=rgba(s[1]))
    d.polygon([(160, 50), (218, 96), (160, 96)], fill=rgba(s[2]))                 # pan du pignon à l'ombre
    d.polygon([(96, 96), (160, 44), (224, 96)], outline=out)
    d.line([(104, 93), (160, 49), (216, 93)], fill=rgba(s[0]))                     # rampant mouluré
    for x in range(116, 204, 8):                                                   # galerie des rois
        d.rectangle([x, 85, x + 4, 94], fill=rgba(s[3]), outline=out)
        d.point((x + 2, 84), fill=out)
        d.line([(x + 2, 88), (x + 2, 93)], fill=rgba(s[0]))
        d.point((x + 2, 87), fill=rgba(P["lit"] if not ruined else s[1]))
    d.rectangle([155, 60, 165, 78], fill=rgba(s[3]), outline=out)                  # niche et sa statue
    d.polygon([(154, 60), (160, 53), (166, 60)], fill=rgba(s[0]), outline=out)
    d.rectangle([158, 66, 162, 77], fill=rgba(s[0]))
    d.rectangle([159, 63, 161, 65], fill=rgba(s[0]))
    d.line([(96, 96), (224, 96)], fill=out)
    d.line([(97, 98), (223, 98)], fill=rgba(s[2]))                                 # corniche
    for r_, col in ((31, out), (30, s[0]), (28, s[2]), (27, out)):                 # moulures autour de la rose
        d.ellipse([160 - r_, 123 - r_, 160 + r_, 123 + r_], fill=col if col == out else rgba(col))
    d.ellipse([133, 96, 187, 150], fill=rgba(s[3]), outline=out)   # logement du vitrail (le vitrail est un sprite)
    for x in (112, 148, 184):                                     # lancettes
        d.rectangle([x, 162, x + 24, 180], fill=rgba(P["window"]), outline=out)
        d.pieslice([x, 150, x + 24, 174], 180, 360, fill=rgba(P["window"]), outline=out)
        d.line([(x + 1, 162), (x + 23, 162)], fill=rgba(P["window"]))
        for k in (1, 2):                                          # meneaux de pierre, verre sans couleur
            d.line([(x + k * 8, 160), (x + k * 8, 179)], fill=rgba(s[2]))
    # tours
    for x in (56, 224):
        d.rectangle([x, 0, x + 40, 180], fill=rgba(s[0]), outline=out)
        d.rectangle([x + 32, 0, x + 40, 180], fill=rgba(s[2]))
        d.line([(x + 40, 0), (x + 40, 180)], fill=out)
        for y in range(8, 180, 12):
            d.line([(x + 1, y), (x + 31, y)], fill=rgba(s[1]))
        d.rectangle([x + 1, 0, x + 5, 180], fill=rgba(s[0]))                       # contreforts d'angle
        d.line([(x + 6, 0), (x + 6, 180)], fill=rgba(s[2]))
        d.rectangle([x + 26, 0, x + 31, 180], fill=rgba(s[1]))
        d.line([(x + 25, 0), (x + 25, 180)], fill=rgba(s[2]))
        for y in (52, 108, 164):                                                   # bandeaux
            d.rectangle([x + 1, y, x + 39, y + 3], fill=rgba(s[1]), outline=out)
            d.line([(x + 2, y + 1), (x + 31, y + 1)], fill=rgba(s[0]))
        for y in (14, 68, 124):
            for wx in (x + 9, x + 17):
                d.rectangle([wx, y, wx + 5, y + 32], fill=rgba(P["window"]), outline=out)
                d.pieslice([wx, y - 6, wx + 5, y + 6], 180, 360, fill=rgba(P["window"]), outline=out)
                for ly in range(y + 4, y + 32, 5):                                 # abat-sons
                    d.line([(wx + 1, ly), (wx + 4, ly)], fill=rgba(s[3]))
    d.line([(160, 30), (160, 44)], fill=out, width=2)              # croix du pignon
    d.line([(155, 35), (165, 35)], fill=out, width=2)
    fd = ImageDraw.Draw(final)
    for x in (56, 224):                                           # les tours continuent vers le haut
        fd.rectangle([x, -1, x + 40, 62], fill=rgba(s[0]), outline=out)
        fd.rectangle([x + 32, 0, x + 40, 62], fill=rgba(s[2]))
        fd.line([(x + 40, 0), (x + 40, 62)], fill=out)
        fd.rectangle([x + 10, 22, x + 18, 52], fill=rgba(P["window"]), outline=out)
        for y in range(8, 60, 12):
            fd.line([(x + 1, y), (x + 31, y)], fill=rgba(s[1]))
    final.alpha_composite(scene, (0, 60))
    return final


def bridge_scene():
    """Le pont au premier plan, la ville en ruine au loin : plans de Mentchik."""
    P = DARK
    scene = sky(P, horizon=130)
    clouds(scene, P, 13, count=12, y_max=90)
    d = ImageDraw.Draw(scene)
    skyline(scene, P, 118, 31, 1)
    paste_bottom(scene, cathedral(P, True).resize((114, 90), Image.NEAREST), 190, 122)
    skyline(scene, P, 126, 33, 0)
    river(d, P, 126, 9)
    out = rgba(P["out"])
    s = P["stone"]
    d.rectangle([0, 150, W, H], fill=rgba(s[1]), outline=out)       # tablier
    for x in range(0, W, 22):
        d.line([(x, 152), (x + 8, H)], fill=rgba(s[2]))
    d.rectangle([0, 138, W, 150], fill=rgba(s[0]), outline=out)     # parapet
    for x in range(-6, W, 40):
        d.rectangle([x, 128, x + 12, 150], fill=rgba(s[0]), outline=out)
        d.rectangle([x + 9, 129, x + 12, 149], fill=rgba(s[2]))
    for x in range(8, W, 14):
        d.line([(x, 141), (x, 148)], fill=rgba(s[2]))
    return scene


def outline(img, color=OUT):
    px = img.load()
    w, h = img.size
    filled = [(x, y) for y in range(h) for x in range(w) if px[x, y][3]]
    for x, y in filled:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 0:
                px[nx, ny] = color
    return img


HAT = [(255, 232, 110), (255, 204, 50), (214, 150, 30), (150, 96, 20)]
SKIN = [(248, 206, 168), (226, 170, 132), (186, 126, 100)]
BEARD = [(255, 255, 255), (226, 230, 240), (180, 188, 206)]
ROBE = [(84, 130, 226), (56, 92, 190), (36, 60, 140)]


def portrait(mood="angry"):
    """Mentchik en buste, façon vieux dessin animé. mood : angry (décidé), shock (bouche bée),
    smirk (sourire en coin, un sourcil levé), wink (clin d'œil)."""
    w, h = 112, 112
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    lift = 7 if mood == "shock" else 0                                              # le chapeau décolle de surprise
    # robe (épaules)
    d.polygon([(8, 112), (20, 82), (44, 72), (72, 72), (96, 84), (106, 112)], fill=rgba(ROBE[1]))
    d.polygon([(8, 112), (20, 82), (34, 76), (30, 112)], fill=rgba(ROBE[0]))
    d.polygon([(84, 112), (80, 78), (96, 84), (106, 112)], fill=rgba(ROBE[2]))
    # visage
    d.ellipse([36, 40, 78, 78], fill=rgba(SKIN[1]))
    d.ellipse([36, 40, 72, 74], fill=rgba(SKIN[0]))
    d.polygon([(66, 52), (74, 60), (66, 62)], fill=rgba(SKIN[1]))                 # nez
    d.ellipse([30, 52, 38, 64], fill=rgba(SKIN[1]))                               # oreille
    # barbe
    d.polygon([(34, 62), (44, 70), (58, 66), (72, 70), (80, 62), (82, 86), (70, 108), (56, 112), (42, 106), (32, 88)], fill=rgba(BEARD[1]))
    d.polygon([(34, 62), (44, 70), (54, 68), (50, 108), (42, 106), (32, 88)], fill=rgba(BEARD[0]))
    d.polygon([(72, 70), (80, 62), (82, 86), (70, 108), (64, 110)], fill=rgba(BEARD[2]))
    for x, y0, y1 in ((46, 74, 100), (56, 72, 108), (66, 74, 102)):
        d.line([(x, y0), (x - 2, y1)], fill=rgba(BEARD[2]))
    white = (255, 255, 255, 255)
    iris = (40, 60, 120, 255)
    if mood == "shock":
        d.ellipse([51, 67, 69, 93], fill=(70, 16, 30, 255), outline=OUT)             # bouche grande ouverte
        d.ellipse([54, 82, 66, 92], fill=(236, 110, 124, 255))                      # langue
        d.rectangle([54, 68, 66, 70], fill=white)                                   # dents
        for ex in (43, 60):                                                         # yeux exorbités
            d.ellipse([ex, 46, ex + 12, 61], fill=white, outline=OUT)
            d.rectangle([ex + 5, 53, ex + 7, 55], fill=iris)
        d.line([(42, 42), (48, 39), (54, 41)], fill=rgba(BEARD[0]), width=3)        # sourcils tout en haut
        d.line([(60, 41), (66, 39), (72, 42)], fill=rgba(BEARD[1]), width=3)
        for x, y in ((28, 44), (24, 54), (86, 42), (90, 52)):                       # gouttes de sueur
            d.ellipse([x, y, x + 3, y + 5], fill=(170, 220, 255, 255))
    else:
        d.polygon([(52, 64), (62, 62), (72, 65), (62, 69)], fill=rgba(BEARD[0]))    # moustache
        for ex in (46, 62):
            if mood == "wink" and ex == 62:                                         # œil fermé : clin d'œil
                d.line([(61, 58), (65, 55), (69, 58)], fill=OUT, width=2)
                continue
            d.rectangle([ex, 54, ex + 6, 58], fill=white)
            d.rectangle([ex + 3, 54, ex + 6, 58], fill=iris)
            d.point((ex + 4, 55), fill=white)
        if mood == "angry":                                                         # sourcils froncés
            d.polygon([(42, 48), (54, 52), (54, 55), (42, 52)], fill=rgba(BEARD[0]))
            d.polygon([(72, 48), (60, 52), (60, 55), (72, 52)], fill=rgba(BEARD[1]))
        else:                                                                       # un sourcil levé, l'autre bas
            d.polygon([(42, 45), (54, 43), (54, 46), (42, 48)], fill=rgba(BEARD[0]))
            d.polygon([(72, 50), (60, 51), (60, 54), (72, 53)], fill=rgba(BEARD[1]))
            d.polygon([(54, 69), (72, 64), (71, 71), (62, 75)], fill=white, outline=OUT)   # sourire en coin
            d.line([(60, 68), (60, 73)], fill=(190, 196, 210, 255))
            d.line([(66, 66), (66, 73)], fill=(190, 196, 210, 255))
    # chapeau : bord large, cône un peu plié
    hat = Image.new("RGBA", (w, h), CLEAR)
    hd = ImageDraw.Draw(hat)
    hd.polygon([(40, 44), (52, 6), (66, 2), (60, 14), (74, 44)], fill=rgba(HAT[1]))
    hd.polygon([(40, 44), (52, 6), (58, 6), (52, 44)], fill=rgba(HAT[0]))
    hd.polygon([(64, 16), (74, 44), (66, 44)], fill=rgba(HAT[2]))
    hd.ellipse([22, 38, 92, 52], fill=rgba(HAT[1]))
    hd.ellipse([22, 38, 84, 48], fill=rgba(HAT[0]))
    hd.polygon([(40, 40), (74, 40), (74, 45), (40, 45)], fill=rgba(HAT[3]))         # ruban
    hd.rectangle([54, 40, 60, 45], fill=(255, 246, 200, 255))                       # boucle
    if lift:
        outline(hat)
    img.alpha_composite(hat.transform(hat.size, Image.AFFINE, (1, 0, 0, 0, 1, lift)))
    d = ImageDraw.Draw(img)
    # bâton
    d.line([(100, 112), (96, 30)], fill=(110, 74, 48, 255), width=4)
    d.ellipse([88, 16, 104, 32], fill=(255, 206, 60, 255))
    d.ellipse([91, 19, 101, 29], fill=(255, 246, 200, 255))
    return outline(img)


def faces():
    """Les mimiques des gros plans : bouche bée, sourire en coin, clin d'œil."""
    sheet = Image.new("RGBA", (112 * 3, 112), CLEAR)
    for i, mood in enumerate(("shock", "smirk", "wink")):
        sheet.alpha_composite(portrait(mood), (i * 112, 0))
    return sheet


def demon_face(n=3):
    """Gros plan du démon qui ricane : la mâchoire s'ouvre sur 3 images."""
    w, h = 128, 124
    stone = [(124, 112, 138), (92, 82, 108), (64, 56, 80), (44, 38, 58)]
    horn = [(226, 214, 186), (176, 160, 134)]
    sheet = Image.new("RGBA", (w * n, h), CLEAR)
    for i in range(n):
        jaw = (0, 9, 20)[i]
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        for side in (1, -1):                                                        # cornes de bélier
            fx = lambda x: 64 + side * (x - 64)
            d.polygon([(fx(36), 34), (fx(16), 14), (fx(4), 34), (fx(10), 58), (fx(26), 60), (fx(18), 44), (fx(22), 32), (fx(38), 46)],
                      fill=rgba(horn[0] if side == 1 else horn[1]))
            for k in range(4):
                d.line([(fx(10 + k * 5), 20 + k * 5), (fx(16 + k * 5), 30 + k * 5)], fill=rgba(horn[1] if side == 1 else stone[2]))
        d.polygon([(30, 28), (98, 28), (110, 62), (94, 80), (34, 80), (18, 62)], fill=rgba(stone[1]))     # crâne
        d.polygon([(30, 28), (64, 28), (60, 80), (34, 80), (18, 62)], fill=rgba(stone[0]))
        d.polygon([(58, 56), (70, 56), (74, 72), (54, 72)], fill=rgba(stone[2]))                           # museau
        d.rectangle([58, 66, 60, 69], fill=rgba(stone[3]))
        d.rectangle([68, 66, 70, 69], fill=rgba(stone[3]))
        for side in (1, -1):
            fx = lambda x: 64 + side * (x - 64)
            d.polygon([(fx(28), 38), (fx(58), 52), (fx(58), 59), (fx(28), 47)], fill=rgba(stone[3]))        # arcades
            d.polygon([(fx(34), 50), (fx(56), 59), (fx(40), 63)], fill=(255, 70, 50, 255))                  # yeux braise
            d.rectangle([min(fx(44), fx(47)), 56, max(fx(44), fx(47)), 59], fill=(255, 230, 120, 255))
        d.rectangle([38, 76, 90, 82 + jaw], fill=(60, 10, 24, 255))                                        # gueule
        if jaw > 8:
            d.ellipse([52, 76 + jaw - 8, 76, 86 + jaw], fill=(214, 70, 90, 255))                           # langue
        for x in range(40, 88, 8):                                                                          # crocs du haut
            d.polygon([(x, 76), (x + 7, 76), (x + 3, 84)], fill=(250, 246, 230, 255))
        d.polygon([(34, 80 + jaw), (94, 80 + jaw), (86, 100 + jaw), (42, 100 + jaw)], fill=rgba(stone[2]))  # mâchoire
        d.polygon([(34, 80 + jaw), (64, 80 + jaw), (62, 100 + jaw), (42, 100 + jaw)], fill=rgba(stone[1]))
        for x in (40, 82):                                                                                  # crocs du bas
            d.polygon([(x, 81 + jaw), (x + 6, 81 + jaw), (x + 3, 71 + jaw)], fill=(250, 246, 230, 255))
        sheet.alpha_composite(outline(img), (i * w, 0))
    return sheet


def eyes():
    """Très gros plan : le regard sous le bord du chapeau."""
    w, h = 160, 72
    img = Image.new("RGBA", (w, h), rgba(SKIN[0]))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 16], fill=rgba(HAT[2]))                                   # bord du chapeau et son ombre
    d.rectangle([0, 0, w, 10], fill=rgba(HAT[1]))
    d.rectangle([0, 16, w, 22], fill=rgba(SKIN[2]))
    d.polygon([(70, 30), (90, 30), (94, 72), (66, 72)], fill=rgba(SKIN[1]))         # arête du nez
    for ex, flip in ((18, 1), (98, -1)):
        d.ellipse([ex, 34, ex + 44, 60], fill=(255, 255, 255, 255), outline=OUT)
        cx = ex + (26 if flip == 1 else 18)
        d.ellipse([cx - 10, 37, cx + 10, 57], fill=(56, 92, 190, 255), outline=OUT)
        d.ellipse([cx - 5, 42, cx + 5, 52], fill=(16, 22, 50, 255))
        d.rectangle([cx - 7, 40, cx - 3, 44], fill=(255, 255, 255, 255))            # reflet
        inner, outer = (48, 41) if flip == 1 else (41, 48)                           # paupière oblique : regard dur
        d.polygon([(ex - 2, 28), (ex + 46, 28), (ex + 46, inner), (ex - 2, outer)], fill=rgba(SKIN[0]))
        d.line([(ex - 2, outer), (ex + 46, inner)], fill=OUT, width=2)
        d.rectangle([ex - 2, 57, ex + 46, 62], fill=rgba(SKIN[0]))                  # paupière du bas
        d.line([(ex + 2, 57), (ex + 42, 57)], fill=rgba(SKIN[2]))
    d.polygon([(8, 18), (70, 30), (70, 38), (8, 28)], fill=rgba(BEARD[0]), outline=OUT)      # sourcils froncés
    d.polygon([(152, 18), (90, 30), (90, 38), (152, 28)], fill=rgba(BEARD[1]), outline=OUT)
    d.rectangle([0, 66, w, 72], fill=rgba(BEARD[1]))                                # moustache
    return img


GLASS_BLUE = (30, 60, 170)
GLASS_RUBY = (190, 28, 48)


def rosace(size=104, broken=False):
    """Le grand vitrail : médaillon d'or au centre, 12 pétales en lancette aux couleurs des gemmes
    sur fond bleu de Chartres, couronne de 12 médaillons ronds, remplage de pierre."""
    img = Image.new("RGBA", (size, size), CLEAR)
    px = img.load()
    c = size / 2 - 0.5
    R = size / 2 - 1
    stone, stone_dark = (176, 168, 150, 255), (112, 104, 94, 255)
    LEAD = (70, 52, 110, 255)                                      # plomb violet sombre, pas noir
    rnd = random.Random(4)
    x = y = 0
    dx = dy = 0.0
    grain = 1.0

    def lit(base, k=1.0):
        """Un verre de couleur, avec son grain."""
        return tuple(min(255, int(v * k * grain)) for v in base) + (255,)

    def ground(base):
        """Fond en résille : petits losanges de verre, une perle dorée à chaque croisement."""
        if (x + y) % 6 == 0 and (x - y) % 6 == 0:
            return (255, 220, 130, 255)
        if (x + y) % 6 == 0 or (x - y) % 6 == 0:
            return tuple(min(255, int(v * 1.8 + 26)) for v in base) + (255,)
        return tuple(min(255, int(v * 1.3 + 14)) for v in base) + (255,)

    def spot(turn, radius):
        """Distance (en rayons) au point d'angle `turn` (en tours, 0 = en haut) et de rayon `radius`."""
        a = (turn - 0.25) * math.tau
        return math.hypot(dx - math.cos(a) * radius * R, dy - math.sin(a) * radius * R) / R

    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            dist = math.hypot(dx, dy) / R
            if dist > 1.0:
                continue
            if dist > 0.985:
                px[x, y] = OUT
                continue
            ang = (math.atan2(dy, dx) / math.tau + 0.25) % 1.0
            sector = int(ang * 12) % 12
            u = (ang * 12) % 1 - 0.5                               # écart au milieu du pétale
            if broken:
                jag = 0.66 + 0.14 * math.sin(ang * math.tau * 7) + rnd.uniform(-0.03, 0.03)
                if dist < jag:
                    px[x, y] = (8, 8, 14, 255)
                    continue
            grain = 1.0 if (x + y) % 3 else 0.86                   # grain du verre
            edge = round(ang * 12) / 12                            # la limite entre deux pétales la plus proche
            col = None
            if dist > 0.93:
                col = stone if dist < 0.96 else stone_dark
            elif dist > 0.70:                                      # couronne : 12 médaillons, 12 lunettes entre eux
                md = spot((sector + 0.5) / 12, 0.815)
                ld = spot(edge, 0.878)
                if md < 0.035:
                    col = (255, 244, 200, 255)
                elif md < 0.085:
                    col = lit(GEM_COLORS[(sector * 2 + 3) % 9])
                elif md < 0.105:
                    col = LEAD
                elif ld < 0.048:
                    col = lit((255, 206, 70) if round(ang * 12) % 2 else (255, 130, 96))
                elif ld < 0.066 or dist < 0.72:
                    col = LEAD
                else:
                    col = ground(GLASS_BLUE)
            elif dist > 0.22:                                      # pétales
                t = (dist - 0.22) / 0.48
                half = 0.44 * math.sin(math.pi * min(1.0, t * 0.92 + 0.08)) ** 0.6
                if abs(u) < half - 0.07:
                    base = GEM_COLORS[sector % 9] if sector < 9 else (GLASS_RUBY, (255, 200, 60), (120, 220, 255))[sector - 9]
                    if abs(u) < half * 0.35 and 0.25 < t < 0.8:
                        base = tuple(min(255, int(v * 1.25 + 30)) for v in base)   # cœur plus clair
                    col = lit(base)
                elif abs(u) < half - 0.02:
                    col = LEAD
                elif spot(edge, 0.6) < 0.026:                      # un cabochon entre deux pointes de pétales
                    col = (255, 248, 214, 255)
                elif spot(edge, 0.6) < 0.052:
                    col = lit((255, 206, 70))
                else:
                    col = ground(GLASS_RUBY if t < 0.56 else GLASS_BLUE)
            elif dist > 0.17:                                      # anneau de perles autour du cœur
                col = lit((255, 214, 90)) if int(ang * 24) % 2 else lit(GLASS_RUBY, 1.35)
            else:                                                  # médaillon central : étoile d'or
                star = math.cos(ang * math.tau * 8) * 0.05 + 0.1
                col = (255, 244, 200, 255) if dist < star else lit((255, 196, 60))
            px[x, y] = col
    return img


def beam():
    w, h = 140, 11
    img = Image.new("RGBA", (w, h), CLEAR)
    px = img.load()
    for y in range(h):
        for x in range(w):
            edge = abs(y - (h - 1) / 2) / ((h - 1) / 2)
            spread = 0.35 + 0.65 * x / w
            if edge > spread:
                continue
            level = 1.0 - edge / spread
            if (BAYER[y % 4][x % 4] + 0.5) / 16 < level * 0.9 + 0.1:
                px[x, y] = (255, 255, 255, 255) if level > 0.6 else (226, 232, 244, 255)
    return img


def glass():
    """Éclats de vitrail : 6 formes de 16 x 16, en gris (teintés dans le jeu) : face claire, face
    sombre, reflet blanc, sertissage de plomb."""
    shapes = [
        [(2, 5), (9, 1), (14, 7), (10, 14), (4, 12)],
        [(3, 1), (13, 4), (11, 10), (5, 14), (1, 8)],
        [(7, 0), (14, 10), (8, 15), (2, 9)],
        [(1, 3), (12, 2), (14, 9), (7, 13)],
        [(4, 1), (11, 3), (13, 13), (3, 11)],
        [(8, 1), (14, 5), (9, 14), (1, 12), (3, 5)],
    ]
    sheet = Image.new("RGBA", (16 * len(shapes), 16), CLEAR)
    d = ImageDraw.Draw(sheet)
    for i, pts in enumerate(shapes):
        ox = i * 16
        pts = [(ox + x, y) for x, y in pts]
        cx = sum(x for x, _ in pts) / len(pts)
        cy = sum(y for _, y in pts) / len(pts)
        d.polygon(pts, fill=(255, 255, 255, 255))
        k = len(pts) // 2
        d.polygon([pts[k - 1], pts[k], pts[(k + 1) % len(pts)], (cx, cy)], fill=(176, 176, 190, 255))   # face dans l'ombre
        d.polygon(pts, outline=(34, 30, 40, 255))
        d.line([(cx - 3, cy - 2), (cx - 1, cy - 4)], fill=(255, 255, 255, 255))
        d.point((cx + 1, cy + 2), fill=(210, 210, 224, 255))
    return sheet


K = (0, 0, 0, 255)
T_SKIN, T_SKIN2 = (255, 236, 196, 255), (240, 200, 160, 255)
T_ROBE, T_ROBE2 = (30, 90, 230, 255), (20, 60, 170, 255)
T_HAT, T_HAT2 = (255, 204, 0, 255), (232, 160, 0, 255)
T_WHITE, T_GREY = (255, 255, 255, 255), (196, 204, 224, 255)


def toon(frame):
    """Gros plan de Mentchik façon vieux dessin animé de console : aplats, trait noir, sourire immense,
    poing levé. frame : 0 sourire en coin, 1 et 2 bouche qui parle, 3 bouche bée, 4 clin d'œil."""
    img = Image.new("RGBA", (W, H), (128, 10, 18, 255))
    d = ImageDraw.Draw(img)
    shock, wink = frame == 3, frame == 4
    # décor : fenêtre sur le ciel, montant jaune, rideau sombre
    d.rectangle([0, 0, 44, H], fill=(70, 130, 240, 255))
    d.ellipse([-10, 120, 40, 160], fill=T_WHITE)
    d.rectangle([40, -1, 50, H], fill=(255, 216, 0, 255), outline=K)
    d.rectangle([252, -1, W, H], fill=(84, 6, 12, 255), outline=K)
    for x in (270, 292, 312):
        d.line([(x, 0), (x - 8, H)], fill=(56, 4, 8, 255))
    # robe
    d.polygon([(54, H), (72, 150), (112, 128), (196, 128), (238, 146), (258, H)], fill=T_ROBE, outline=K)
    d.polygon([(54, H), (72, 150), (96, 138), (92, H)], fill=T_ROBE2)
    d.line([(54, H), (72, 150), (112, 128)], fill=K)
    # poing levé
    lift = -10 if shock else 0
    d.polygon([(216, H), (228, 152 + lift), (262, 140 + lift), (290, 160 + lift), (286, H)], fill=T_ROBE2, outline=K)
    d.ellipse([244, 102 + lift, 290, 148 + lift], fill=T_SKIN, outline=K)
    for x in (256, 266, 276):
        d.line([(x, 106 + lift), (x - 2, 124 + lift)], fill=K)
    d.ellipse([238, 122 + lift, 262, 142 + lift], fill=T_SKIN, outline=K)
    # barbe (derrière), oreilles, visage
    d.polygon([(98, 92), (90, 122), (98, 148), (116, 164), (134, 174), (152, 179), (170, 174), (190, 162), (204, 144), (212, 118), (206, 92)], fill=T_WHITE, outline=K)
    d.ellipse([88, 76, 106, 102], fill=T_SKIN, outline=K)
    d.ellipse([198, 74, 216, 100], fill=T_SKIN2, outline=K)
    d.ellipse([98, 30, 206, 136], fill=T_SKIN, outline=K)
    d.polygon([(102, 100), (124, 116), (152, 110), (182, 116), (204, 98), (208, 126), (190, 158), (152, 176), (116, 160), (96, 128)], fill=T_WHITE, outline=K)
    d.polygon([(178, 118), (204, 98), (208, 126), (190, 158), (166, 170)], fill=T_GREY)
    for x0, x1 in ((120, 116), (138, 136), (168, 170)):
        d.line([(x0, 140), (x1, 160)], fill=T_GREY)
    # bouche
    red, pink = (150, 16, 30, 255), (255, 130, 150, 255)
    if shock:
        d.ellipse([134, 110, 172, 156], fill=red, outline=K)
        d.ellipse([142, 136, 164, 154], fill=pink, outline=K)
        d.rectangle([142, 112, 164, 117], fill=T_WHITE, outline=K)
    elif frame == 0:
        d.arc([124, 100, 184, 134], 25, 150, fill=K, width=2)
        d.line([(180, 118), (186, 112)], fill=K, width=2)
    else:
        drop = 12 if frame == 1 else 26
        d.polygon([(120, 114), (188, 110), (178, 122 + drop), (152, 128 + drop), (128, 122 + drop)], fill=red, outline=K)
        d.polygon([(124, 115), (184, 111), (180, 121), (128, 124)], fill=T_WHITE, outline=K)
        for x in range(134, 180, 9):
            d.line([(x, 115), (x, 123)], fill=T_GREY)
        if drop > 12:
            d.ellipse([138, 126 + drop - 14, 168, 126 + drop], fill=pink, outline=K)
    # moustache, nez
    d.polygon([(150, 102), (132, 98), (110, 106), (100, 122), (124, 114), (150, 114)], fill=T_WHITE, outline=K)
    d.polygon([(154, 102), (172, 98), (194, 106), (204, 122), (180, 114), (154, 114)], fill=T_GREY, outline=K)
    d.ellipse([138, 80, 168, 106], fill=T_SKIN2, outline=K)
    d.ellipse([144, 84, 152, 92], fill=T_SKIN)
    # yeux
    for cx, cy, right in ((128, 72, False), (178, 70, True)):
        if shock:
            d.ellipse([cx - 17, cy - 18, cx + 17, cy + 16], fill=T_WHITE, outline=K)
            d.ellipse([cx - 3, cy - 4, cx + 3, cy + 2], fill=K)
        elif wink and right:
            d.arc([cx - 14, cy - 6, cx + 14, cy + 14], 200, 340, fill=K, width=3)
        else:
            d.ellipse([cx - 14, cy - 10, cx + 14, cy + 10], fill=T_WHITE, outline=K)
            d.ellipse([cx - 4, cy - 8, cx + 10, cy + 8], fill=(120, 72, 20, 255), outline=K)
            d.ellipse([cx, cy - 4, cx + 6, cy + 4], fill=K)
            d.rectangle([cx + 1, cy - 4, cx + 2, cy - 3], fill=T_WHITE)
            d.rectangle([cx - 15, cy - 12, cx + 15, cy - 5], fill=T_SKIN)             # paupière lourde : air malin
            d.line([(cx - 14, cy - 5), (cx + 14, cy - 5)], fill=K, width=2)
    # sourcils broussailleux
    up = -12 if shock else 0
    d.polygon([(108, 56 + up - (0 if shock else 6)), (142, 48 + up - (0 if shock else 6)), (144, 55 + up - (0 if shock else 6)), (110, 63 + up - (0 if shock else 6))], fill=T_WHITE, outline=K)
    d.polygon([(162, 50 + up), (196, 56 + up), (196, 63 + up), (162, 57 + up)], fill=T_GREY, outline=K)
    if shock:
        for x, y in ((84, 40), (222, 44), (78, 62)):                                   # gouttes
            d.polygon([(x, y), (x + 4, y + 8), (x, y + 12), (x - 4, y + 8)], fill=(150, 220, 255, 255), outline=K)
    # chapeau : cône plié, ruban, large bord
    hy = -8 if shock else 0
    d.polygon([(104, 30 + hy), (130, -6), (198, -6), (236, 8 + hy), (226, 28 + hy), (200, 12 + hy), (198, 30 + hy)], fill=T_HAT, outline=K)
    d.polygon([(172, -6), (198, -6), (236, 8 + hy), (226, 28 + hy), (200, 12 + hy), (198, 30 + hy), (178, 30 + hy)], fill=T_HAT2)
    d.line([(198, -6), (236, 8 + hy), (226, 28 + hy), (200, 12 + hy), (198, 30 + hy)], fill=K)
    d.polygon([(105, 20 + hy), (198, 20 + hy), (198, 30 + hy), (104, 30 + hy)], fill=(200, 96, 0, 255), outline=K)
    d.rectangle([144, 19 + hy, 158, 31 + hy], fill=(255, 244, 180, 255), outline=K)
    d.ellipse([56, 22 + hy, 248, 52 + hy], fill=T_HAT, outline=K)
    d.chord([64, 24 + hy, 240, 44 + hy], 180, 360, fill=T_HAT2)
    d.arc([56, 22 + hy, 248, 52 + hy], 0, 360, fill=K)
    return img


def toon_sheet():
    sheet = Image.new("RGBA", (W * 5, H), CLEAR)
    for i in range(5):
        sheet.paste(toon(i), (i * W, 0))
    return sheet


def portal(n=6):
    size = 44
    sheet = Image.new("RGBA", (size * n, size), CLEAR)
    c = size / 2 - 0.5
    for i in range(n):
        img = Image.new("RGBA", (size, size), CLEAR)
        px = img.load()
        spin = i / n * math.tau
        for y in range(size):
            for x in range(size):
                dx, dy = x - c, (y - c) / 0.55
                dist = math.hypot(dx, dy)
                if dist > 20:
                    continue
                arm = math.sin((math.atan2(dy, dx) + spin + dist * 0.25) * 3)
                if dist > 17:
                    px[x, y] = (255, 46, 104, 255) if arm > 0 else (150, 30, 90, 255)
                elif arm > 0.3:
                    px[x, y] = (120, 40, 130, 255)
                elif arm > -0.4:
                    px[x, y] = (52, 16, 64, 255)
                else:
                    px[x, y] = (14, 6, 22, 255)
        sheet.paste(img, (i * size, 0))
    return sheet


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    images = {
        "city_day": city(False), "city_dark": city(True),
        "cathedral_day": cathedral_close(False), "cathedral_dark": cathedral_close(True),
        "bridge_dark": bridge_scene(),
        "rosace": rosace(), "rosace_broken": rosace(broken=True),
        "beam": beam(), "glass": glass(), "portal": portal(),
        "demon_face": demon_face(), "toon": toon_sheet(),
    }
    for name, img in images.items():
        img.save(OUT_DIR / f"{name}.png")
    print("OK", len(images), "images de l'intro")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        sheet = Image.new("RGBA", (W * 2, H * 3), (0, 0, 0, 255))
        for i, name in enumerate(("city_day", "city_dark", "cathedral_day", "cathedral_dark", "bridge_dark")):
            sheet.alpha_composite(images[name].crop((0, images[name].height - H, W, images[name].height)), ((i % 2) * W, (i // 2) * H))
        sheet.resize((W * 4, H * 6), Image.NEAREST).save(target)


if __name__ == "__main__":
    main()
