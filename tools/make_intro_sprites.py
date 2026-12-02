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
    green=[(104, 150, 84), (72, 116, 66)],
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
    green=[(50, 66, 60), (36, 50, 50)],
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
        for x in range(w):
            px[x, y] = rgba(bands[i + 1] if (BAYER[y % 4][x % 4] + 0.5) / 16 < f else bands[i])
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
    """Maison en volume : façade, pignon, côté droit dans l'ombre, toit. Renvoie un calque."""
    rnd = random.Random(seed)
    roof_h = max(8, int(w * rnd.uniform(0.5, 0.75)))
    lw, lh = w + depth + 6, h + roof_h + 10
    img = Image.new("RGBA", (lw, lh), CLEAR)
    d = ImageDraw.Draw(img)
    x0, y0 = 2, lh - 1 - h              # coin haut-gauche de la façade
    out = rgba(P["out"])
    roofc = P["slate"] if style == "slate" else P["roof"]
    # côté droit (ombre), fuyant vers le haut
    side = [(x0 + w, y0), (x0 + w + depth, y0 - depth // 2), (x0 + w + depth, lh - 1 - depth // 2), (x0 + w, lh - 1)]
    d.polygon(side, fill=rgba(P["wall"][2]), outline=out)
    # façade + pignon
    d.rectangle([x0, y0, x0 + w, lh - 1], fill=rgba(P["wall"][0]), outline=out)
    apex = (x0 + w // 2, y0 - roof_h)
    d.polygon([(x0, y0), apex, (x0 + w, y0)], fill=rgba(P["wall"][1]), outline=out)
    # toit : pan qui fuit vers la droite
    d.polygon([apex, (apex[0] + depth, apex[1] - depth // 2), (x0 + w + depth, y0 - depth // 2), (x0 + w, y0)], fill=rgba(roofc[1]), outline=out)
    d.line([apex, (x0 - 2, y0 + 2)], fill=rgba(roofc[0]), width=2)                     # rive gauche du toit
    d.line([apex, (x0 + w + 2, y0 + 2)], fill=rgba(roofc[2]), width=2)
    for k in range(2, roof_h, 3):                                                      # rangs de tuiles
        t = k / roof_h
        xa = apex[0] + (x0 + w - apex[0]) * t
        d.line([(xa + 1, apex[1] + k), (xa + depth - 1, apex[1] + k - depth // 2)], fill=rgba(roofc[2]))
    # colombages
    tim = rgba(P["timber"])
    floors = max(1, h // 14)
    for f in range(1, floors + 1):
        y = lh - 1 - int(h * f / floors)
        d.line([(x0, y), (x0 + w, y)], fill=tim)
    for k in range(1, max(2, w // 8)):
        x = x0 + int(w * k / max(2, w // 8))
        d.line([(x, y0), (x, lh - 1)], fill=tim)
    d.line([(x0 + 1, lh - 2), (x0 + w // 3, y0 + 1)], fill=tim)
    d.line([(x0 + w - 1, lh - 2), (x0 + w - w // 3, y0 + 1)], fill=tim)
    d.line([(apex[0], apex[1] + 3), (apex[0], y0)], fill=tim)
    # fenêtres et porte
    for f in range(floors):
        y = lh - 1 - int(h * (f + 0.72) / floors)
        for k in range(max(1, w // 12)):
            x = x0 + 4 + k * 11
            if x + 5 < x0 + w - 2:
                lit = rnd.random() < 0.55
                d.rectangle([x, y, x + 5, y + 6], fill=rgba(P["lit"] if lit else P["window"]), outline=out)
                d.line([(x + 2, y + 1), (x + 2, y + 5)], fill=out)
    d.rectangle([x0 + w // 2 - 3, lh - 10, x0 + w // 2 + 3, lh - 1], fill=rgba(P["timber"]), outline=out)
    # cheminée
    cxm = x0 + w + depth // 2
    d.rectangle([cxm, y0 - roof_h // 2 - 8, cxm + 4, y0 - roof_h // 2 + 1], fill=rgba(P["stone"][2]), outline=out)
    if ruined:
        # toit éventré, coin arraché, fissures
        px = img.load()
        hole = [(apex[0] + rnd.randint(-4, 6), apex[1] + rnd.randint(4, 8)) for _ in range(1)]
        for hx, hy in hole:
            for _ in range(60):
                x, y = int(hx + rnd.gauss(0, w * 0.16)), int(hy + rnd.gauss(0, roof_h * 0.22))
                if 0 <= x < lw and 0 <= y < y0 + 2:
                    px[x, y] = CLEAR
        cut = rnd.choice(("left", "right"))
        for y in range(0, y0 + rnd.randint(2, 8)):
            for x in range(lw):
                edge = (x0 + rnd.randint(3, 6) - (y0 - y) * 0.2) if cut == "left" else (x0 + w + depth - rnd.randint(3, 6) + (y0 - y) * 0.2)
                if (cut == "left" and x < edge) or (cut == "right" and x > edge):
                    px[x, y] = CLEAR
        for _ in range(3):
            x, y = rnd.randint(x0 + 3, x0 + w - 3), y0 + rnd.randint(2, 8)
            for _ in range(rnd.randint(6, 12)):
                if 0 <= x < lw and 0 <= y < lh:
                    px[x, y] = out
                x += rnd.choice((-1, 0, 1))
                y += 1
    return img


def paste_bottom(scene, layer, x, base_y):
    scene.alpha_composite(layer, (int(x), int(base_y - layer.height + 1)))


def rosace_small(d, cx, cy, r, broken):
    d.ellipse([cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1], fill=rgba((80, 70, 70)))
    if broken:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(8, 8, 14, 255))
        return
    for k in range(18):
        a = k / 18 * math.tau
        col = GEM_COLORS[k % 9]
        d.point((cx + math.cos(a) * (r - 1), cy + math.sin(a) * (r - 1)), fill=rgba(col))
        d.point((cx + math.cos(a) * (r - 3), cy + math.sin(a) * (r - 3)), fill=rgba(GEM_COLORS[(k + 4) % 9]))
    d.point((cx, cy), fill=(255, 248, 210, 255))


def cathedral(P, ruined=False):
    """Cathédrale vue de trois quarts : façade à deux flèches, nef qui fuit vers la droite, toit vert."""
    w, h = 132, 128
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    out = rgba(P["out"])
    s = P["stone"]
    base = h - 1
    # nef (côté droit) et son toit
    d.polygon([(52, base), (52, 62), (126, 52), (126, base - 6)], fill=rgba(s[2]), outline=out)
    d.polygon([(34, 46), (52, 62), (126, 52), (108, 38)], fill=rgba(P["copper"][1]), outline=out)
    d.line([(34, 46), (108, 38)], fill=rgba(P["copper"][0]), width=2)
    for k in range(6):                                           # contreforts et baies de la nef
        x = 60 + k * 11
        y_top = 62 - k * 1.35
        d.rectangle([x, y_top + 6, x + 3, base - 2 - k * 0.6], fill=rgba(s[1]), outline=out)
        d.rectangle([x + 5, y_top + 14, x + 8, y_top + 34], fill=rgba(P["window"]))
        d.point((x + 6, y_top + 16), fill=rgba(GEM_COLORS[k % 9]) if not ruined else rgba(P["window"]))
    # façade
    d.rectangle([14, 58, 52, base], fill=rgba(s[0]), outline=out)
    d.polygon([(14, 58), (33, 40), (52, 58)], fill=rgba(s[1]), outline=out)
    for x in (20, 30, 40):                                       # trois portails
        d.rectangle([x, base - 16, x + 6, base], fill=rgba(P["window"]), outline=out)
        d.pieslice([x, base - 21, x + 6, base - 11], 180, 360, fill=rgba(P["window"]), outline=out)
    for x in (19, 26, 33, 40, 47):                               # galerie des rois
        d.line([(x, 86), (x, 92)], fill=rgba(s[3]))
    rosace_small(d, 33, 73, 8, ruined)
    # tour gauche (flèche simple) et tour droite (flèche ouvragée, plus haute)
    for x, top, spire, fancy in ((4, 52, 8, False), (44, 46, 0, True)):
        d.rectangle([x, top, x + 16, base], fill=rgba(s[0]), outline=out)
        d.rectangle([x + 13, top, x + 16, base], fill=rgba(s[2]))
        d.line([(x + 16, top), (x + 16, base)], fill=out)
        for yy in (top + 8, top + 26, top + 44):
            d.rectangle([x + 5, yy, x + 8, yy + 10], fill=rgba(P["window"]))
        d.polygon([(x - 1, top), (x + 8, spire), (x + 17, top)], fill=rgba(s[1]), outline=out)
        d.line([(x + 8, spire), (x + 14, top - 1)], fill=rgba(s[3]))
        if fancy:
            for yy in range(spire + 8, top - 2, 6):
                d.point((x + 8, yy), fill=out)
            d.line([(x + 8, spire - 4), (x + 8, spire)], fill=out)
    if ruined:
        px = img.load()
        rnd = random.Random(8)
        for _ in range(220):                                     # flèche gauche brisée, toit crevé
            x, y = int(12 + rnd.gauss(0, 5)), int(14 + rnd.gauss(0, 8))
            if 0 <= x < w and 0 <= y < 34:
                px[x, y] = CLEAR
        for _ in range(260):
            x, y = int(88 + rnd.gauss(0, 12)), int(46 + rnd.gauss(0, 4))
            if 0 <= x < w and 0 <= y < 62:
                px[x, y] = (10, 10, 18, 255) if rnd.random() < 0.5 else CLEAR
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


def city(ruined):
    """Vue d'ensemble : la cathédrale au centre, les maisons de part et d'autre, le pont et la rivière."""
    P = DARK if ruined else DAY
    scene = sky(P)
    clouds(scene, P, 3 if not ruined else 11, count=7 if not ruined else 12, y_max=64 if not ruined else 80)
    d = ImageDraw.Draw(scene)
    if not ruined:                                                # soleil
        d.ellipse([250, 16, 270, 36], fill=(255, 246, 200, 255))
        d.ellipse([253, 19, 267, 33], fill=(255, 255, 236, 255))
    skyline(scene, P, 112, 5, 1)
    skyline(scene, P, 118, 6, 0)
    d.polygon([(0, 126), (70, 114), (150, 108), (240, 114), (W, 124), (W, H), (0, H)], fill=rgba(P["green"][1]))   # colline
    paste_bottom(scene, cathedral(P, ruined), 96, 121)
    rnd = random.Random(21)
    # rangée du fond
    for x in (2, 30, 58, 220, 250, 282):
        paste_bottom(scene, house(P, rnd.randint(20, 26), rnd.randint(20, 30), 7, rnd.choice(("tile", "slate")), x, ruined), x, 132)
    river(d, P, 138, 2)
    bridge(d, P, 84, 236, 140)
    # rangée de devant, sur les berges
    d.polygon([(0, 150), (78, 144), (84, 180), (0, 180)], fill=rgba(P["green"][0]))
    d.polygon([(W, 150), (242, 144), (236, 180), (W, 180)], fill=rgba(P["green"][0]))
    for x, w, h in ((-8, 34, 40), (30, 30, 30), (236, 32, 34), (274, 38, 44)):
        paste_bottom(scene, house(P, w, h, 10, "tile" if x % 3 else "slate", 100 + x, ruined), x, 164)
    if ruined:                                                    # fumées
        for fx, fy in ((40, 96), (262, 92), (150, 30)):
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
    d.ellipse([133, 96, 187, 150], fill=rgba(s[3]), outline=out)   # logement du vitrail (le vitrail est un sprite)
    for x in (112, 148, 184):                                     # lancettes
        d.rectangle([x, 162, x + 24, 180], fill=rgba(P["window"]), outline=out)
        if not ruined:
            for k in range(3):
                d.rectangle([x + 3 + k * 7, 165, x + 7 + k * 7, 179], fill=rgba(GEM_COLORS[(x + k) % 9]))
    # tours
    for x in (56, 224):
        d.rectangle([x, 0, x + 40, 180], fill=rgba(s[0]), outline=out)
        d.rectangle([x + 32, 0, x + 40, 180], fill=rgba(s[2]))
        d.line([(x + 40, 0), (x + 40, 180)], fill=out)
        for y in (14, 62, 118):
            d.rectangle([x + 10, y, x + 18, y + 34], fill=rgba(P["window"]), outline=out)
            d.pieslice([x + 10, y - 8, x + 18, y + 8], 180, 360, fill=rgba(P["window"]), outline=out)
        for y in range(8, 180, 12):
            d.line([(x + 1, y), (x + 31, y)], fill=rgba(s[1]))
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
    paste_bottom(scene, cathedral(P, True).resize((99, 96), Image.NEAREST), 196, 122)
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


def rosace(size=52, broken=False):
    img = Image.new("RGBA", (size, size), CLEAR)
    px = img.load()
    c = size / 2 - 0.5
    radius = size / 2 - 1
    rnd = random.Random(4)
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            dist = math.hypot(dx, dy)
            if dist > radius:
                continue
            if dist > radius - 2.5:
                px[x, y] = (150, 144, 132, 255) if dist < radius - 1 else OUT
                continue
            if broken:
                jag = radius * 0.68 + radius * 0.16 * math.sin(math.atan2(dy, dx) * 7) + rnd.uniform(-1.5, 1.5)
                if dist < jag:
                    px[x, y] = (8, 8, 14, 255)
                    continue
            ang = (math.atan2(dy, dx) + math.pi) / math.tau
            petal = int(ang * 9) % 9
            r1, r2 = radius * 0.32, radius * 0.66
            on_lead = abs((ang * 9) % 1 - 0.5) > 0.45 or abs(dist - r1) < 0.8 or abs(dist - r2) < 0.8
            if on_lead:
                px[x, y] = LEAD
                continue
            ring = 0 if dist < r1 else (1 if dist < r2 else 2)
            col = GEM_COLORS[(petal + ring * 3) % 9]
            shade = 1.0 if (x + y) % 3 else 0.82
            if dist < radius * 0.14:
                col, shade = (255, 248, 210), 1.0
            px[x, y] = tuple(int(v * shade) for v in col) + (255,)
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
    shapes = [[(0, 2), (4, 0), (6, 5), (2, 6)], [(1, 0), (6, 2), (3, 6)], [(0, 0), (5, 1), (6, 6), (1, 4)], [(3, 0), (6, 4), (0, 6)]]
    sheet = Image.new("RGBA", (9 * 4, 9), CLEAR)
    d = ImageDraw.Draw(sheet)
    for i, pts in enumerate(shapes):
        ox = i * 9 + 1
        d.polygon([(ox + x, 1 + y) for x, y in pts], fill=(255, 255, 255, 255), outline=(60, 60, 80, 255))
        d.point((ox + 2, 3), fill=(210, 220, 240, 255))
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
        "portrait": portrait(), "eyes": eyes(), "faces": faces(), "demon_face": demon_face(),
    }
    for name, img in images.items():
        img.save(OUT_DIR / f"{name}.png")
    print("OK", len(images), "images de l'intro")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        sheet = Image.new("RGBA", (W * 2, H * 3), (0, 0, 0, 255))
        for i, name in enumerate(("city_day", "city_dark", "cathedral_day", "cathedral_dark", "bridge_dark")):
            sheet.alpha_composite(images[name].crop((0, images[name].height - H, W, images[name].height)), ((i % 2) * W, (i // 2) * H))
        sheet.alpha_composite(images["portrait"], (W + 10, H * 2 + 10))
        sheet.alpha_composite(images["eyes"], (W + 140, H * 2 + 20))
        cartoon = Image.new("RGBA", (112 * 3 + 128 * 3, 124), (90, 60, 140, 255))
        cartoon.alpha_composite(images["faces"], (0, 6))
        cartoon.alpha_composite(images["demon_face"], (336, 0))
        cartoon.resize((cartoon.width * 3, cartoon.height * 3), Image.NEAREST).save(target.replace(".png", "_cartoon.png"))
        sheet.resize((W * 4, H * 6), Image.NEAREST).save(target)


if __name__ == "__main__":
    main()
