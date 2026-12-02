"""Tout ce que le tutoriel dessine : une prairie, des bêtes, et l'automate de l'artisan.

  img/tuto/ciel.png       ciel presque uni et plaine lointaine (320 x 180, affiché x4, fixe)
  img/tuto/collines.png   collines et bosquets (480 x 70, se répète, défile lentement)
  img/tuto/herbe.png      sol : herbe et terre (64 x 48, se répète)
  img/tuto/souche.png     tronc couché à sauter (40 x 18)
  img/tuto/automate.png   automate de fer (9 images de 64 x 72)
  img/tuto/rouage.png     rouage de laiton (9 x 9)
  img/tuto/poteau.png     poteau de bois d'une pancarte (8 x 46)
  img/tuto/fleche.png     panneau en forme de flèche rouge, contour noir, pointe à droite (31 x 21, le clou en 11, 10)
  img/enemies/boar.png    sanglier (4 images de 44 x 40, pieds à y = 37)
  img/enemies/bird.png    rapace (4 images de 44 x 40)
Usage : python tools/make_tuto_sprites.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
TUTO = ROOT / "img" / "tuto"
TUTO.mkdir(parents=True, exist_ok=True)
OUT = (18, 16, 22, 255)
CLEAR = (0, 0, 0, 0)


def lerp(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


# ---------------------------------------------------------------- décor
def sky():
    w, h = 320, 180
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    top, low = (126, 186, 232, 255), (214, 236, 240, 255)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, low, min(1.0, y / 120.0)))
    rnd = random.Random(11)
    for _ in range(5):                                   # quelques nuages plats, très pâles
        cx, cy = rnd.randint(10, w - 10), rnd.randint(14, 70)
        for i in range(rnd.randint(3, 5)):
            rx = rnd.randint(10, 22)
            x = cx + i * 12 - 24
            d.ellipse([x - rx, cy - 4, x + rx, cy + 4], fill=(238, 246, 250, 255))
        d.rectangle([cx - 34, cy + 1, cx + 34, cy + 4], fill=(238, 246, 250, 255))
    far = (150, 196, 170, 255)                           # plaine lointaine, bleutée par l'air
    for x in range(w):
        y = 118 + int(3 * math.sin(x / 37.0) + 2 * math.sin(x / 13.0 + 1.0))
        d.line([(x, y), (x, h)], fill=far)
    near = (128, 186, 120, 255)
    for x in range(w):
        y = 132 + int(4 * math.sin(x / 51.0 + 2.0) + 1.5 * math.sin(x / 9.0))
        d.line([(x, y), (x, h)], fill=near)
    img.save(TUTO / "ciel.png")


def hills():
    w, h = 480, 70
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    green, dark, light = (96, 164, 84, 255), (62, 122, 66, 255), (132, 190, 98, 255)
    tops = []
    for x in range(w):
        a = 2 * math.pi * x / w                            # périodique : la bande se répète sans couture
        y = 30 + int(9 * math.sin(a) + 5 * math.sin(3 * a + 1.0) + 2 * math.sin(7 * a))
        tops.append(y)
        d.line([(x, y), (x, h)], fill=green)
        img.putpixel((x, y), light)
    rnd = random.Random(4)
    for _ in range(9):                                   # bosquets : boules de feuillage sur un tronc
        x = rnd.randint(12, w - 12)
        base = tops[x] + 2
        size = rnd.randint(6, 10)
        d.rectangle([x - 1, base - size, x, base], fill=(84, 60, 44, 255))
        d.ellipse([x - size, base - size * 2 - 2, x + size, base - size + 2], fill=dark)
        d.ellipse([x - size + 2, base - size * 2 - 1, x + 2, base - size - 2], fill=green)
    for _ in range(60):                                  # touffes plus claires
        x = rnd.randint(0, w - 1)
        y = rnd.randint(tops[x] + 3, h - 1)
        img.putpixel((x, y), light)
    img.save(TUTO / "collines.png")


def grass():
    w, h = 64, 48
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    rnd = random.Random(8)
    earth, earth_dark, earth_light = (118, 84, 58, 255), (88, 62, 46, 255), (146, 108, 74, 255)
    g, g_dark, g_light = (92, 168, 70, 255), (58, 124, 60, 255), (140, 204, 92, 255)
    d.rectangle([0, 6, w, h], fill=earth)
    for _ in range(46):                                  # cailloux et mottes
        x, y = rnd.randint(0, w - 2), rnd.randint(16, h - 2)
        d.rectangle([x, y, x + rnd.randint(0, 2), y], fill=rnd.choice((earth_dark, earth_light)))
    d.rectangle([0, 4, w, 11], fill=g)
    d.line([(0, 4), (w, 4)], fill=g_light)
    for x in range(w):                                   # frange d'herbe qui descend sur la terre
        drop = 11 + (1 if (x * 7) % 5 < 2 else 0) + (2 if (x * 3) % 11 == 0 else 0)
        d.line([(x, 11), (x, drop)], fill=g_dark)
    for x in range(1, w, 4):                             # brins au-dessus
        height = 1 + (x * 5) % 4
        d.line([(x, 4 - height), (x, 4)], fill=g_light if x % 8 else g)
    for x in (9, 30, 51):                                # petites fleurs
        img.putpixel((x, 2), (250, 240, 150, 255))
        img.putpixel(((x + 13) % w, 3), (240, 240, 250, 255))
    img.save(TUTO / "herbe.png")


def log():
    w, h = 40, 18
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    bark, bark_dark, wood = (112, 78, 52, 255), (78, 54, 40, 255), (206, 170, 116, 255)
    d.rounded_rectangle([0, 1, w - 1, h - 1], radius=6, fill=bark, outline=OUT)
    for y in (5, 9, 13):
        d.line([(4, y), (w - 12, y)], fill=bark_dark)
    d.line([(4, 3), (w - 12, 3)], fill=(146, 106, 70, 255))
    d.ellipse([w - 13, 1, w - 1, h - 1], fill=wood, outline=OUT)        # coupe du tronc, avec ses cernes
    d.ellipse([w - 10, 4, w - 4, h - 4], outline=(170, 132, 88, 255))
    img.putpixel((w - 7, h // 2), (170, 132, 88, 255))
    d.rectangle([8, 0, 10, 1], fill=(92, 168, 70, 255))                 # mousse
    d.rectangle([17, 0, 21, 1], fill=(92, 168, 70, 255))
    img.save(TUTO / "souche.png")


# ---------------------------------------------------------------- bêtes
def boar_frame(step):
    img = Image.new("RGBA", (44, 40), CLEAR)
    d = ImageDraw.Draw(img)
    fur, fur_dark, fur_light = (112, 76, 52, 255), (74, 50, 40, 255), (150, 108, 72, 255)
    bob = (0, -1, 0, -1)[step]
    legs = ((0, 2, 2, 0), (2, 0, 0, 2), (0, 2, 2, 0), (2, 0, 0, 2))[step]     # pattes levées (px)
    swing = ((-1, 1, -1, 1), (1, -1, 1, -1), (-1, 1, -1, 1), (1, -1, 1, -1))[step]
    for i, x in enumerate((11, 15, 26, 30)):                                  # pattes, derrière puis devant
        x += swing[i]
        d.rectangle([x, 29 + bob, x + 2, 37 - legs[i]], fill=fur_dark, outline=OUT)
    d.ellipse([6, 15 + bob, 34, 33 + bob], fill=fur, outline=OUT)              # corps trapu
    d.ellipse([9, 24 + bob, 30, 32 + bob], fill=fur_dark)
    d.ellipse([8, 16 + bob, 31, 26 + bob], fill=fur)
    for x in range(9, 30, 3):                                                  # crinière hérissée
        d.polygon([(x, 17 + bob), (x + 1, 12 + bob + (x % 2)), (x + 3, 17 + bob)], fill=fur_dark, outline=OUT)
    d.arc([1, 16 + bob, 9, 24 + bob], 90, 300, fill=OUT)                       # queue en tire-bouchon
    d.ellipse([25, 16 + bob, 40, 31 + bob], fill=fur, outline=OUT)             # tête
    d.polygon([(28, 17 + bob), (30, 11 + bob), (33, 17 + bob)], fill=fur_dark, outline=OUT)   # oreille
    d.rectangle([37, 22 + bob, 43, 28 + bob], fill=(196, 140, 126, 255), outline=OUT)         # groin
    img.putpixel((41, 24 + bob), OUT)
    img.putpixel((41, 26 + bob), OUT)
    d.line([(35, 30 + bob), (37, 26 + bob)], fill=(250, 246, 230, 255), width=2)              # défense
    d.rectangle([33, 20 + bob, 34, 21 + bob], fill=(255, 232, 120, 255))                      # œil mauvais
    d.line([(31, 18 + bob), (35, 19 + bob)], fill=OUT)
    d.line([(12, 18 + bob), (26, 17 + bob)], fill=fur_light)
    return img


def bird_frame(step):
    img = Image.new("RGBA", (44, 40), CLEAR)
    d = ImageDraw.Draw(img)
    body, dark, belly = (116, 84, 58, 255), (70, 50, 42, 255), (226, 208, 172, 255)
    wing = (-13, -6, 9, -6)[step]                         # hauteur du bout de l'aile par rapport au dos
    bob = (1, 0, -1, 0)[step]
    cy = 20 + bob
    d.polygon([(3, cy - 3), (13, cy - 1), (13, cy + 4), (2, cy + 4)], fill=dark, outline=OUT)   # queue
    if wing < 0:                                          # aile du fond
        d.polygon([(15, cy - 2), (9, cy + wing + 3), (22, cy - 3)], fill=dark, outline=OUT)
    d.ellipse([10, cy - 6, 30, cy + 6], fill=body, outline=OUT)
    d.ellipse([15, cy, 28, cy + 5], fill=belly)
    d.ellipse([25, cy - 9, 36, cy + 1], fill=body, outline=OUT)                # tête
    d.polygon([(35, cy - 5), (42, cy - 2), (35, cy - 1)], fill=(244, 196, 70, 255), outline=OUT)   # bec crochu
    img.putpixel((40, cy - 1), OUT)
    d.rectangle([31, cy - 6, 32, cy - 5], fill=(255, 238, 130, 255))
    d.line([(29, cy - 8), (34, cy - 7)], fill=OUT)
    d.polygon([(13, cy - 2), (20, cy + wing), (27, cy + wing + (4 if wing < 0 else -4)), (26, cy - 1)], fill=dark, outline=OUT)   # aile
    for i in range(3):                                    # rémiges
        x = 17 + i * 3
        d.line([(x, cy - 1), (x + 2, cy + wing + (2 if wing < 0 else -2))], fill=body)
    d.line([(20, cy + 6), (21, cy + 9)], fill=(244, 196, 70, 255))             # serres
    d.line([(24, cy + 6), (25, cy + 9)], fill=(244, 196, 70, 255))
    return img


def strip(frames, path):
    w, h = frames[0].size
    sheet = Image.new("RGBA", (w * len(frames), h), CLEAR)
    for i, frame in enumerate(frames):
        sheet.paste(frame, (i * w, 0))
    sheet.save(path)


# ---------------------------------------------------------------- automate
IRON, IRON_LIGHT, IRON_DARK = (150, 154, 162, 255), (206, 210, 214, 255), (92, 96, 110, 255)
BRASS, BRASS_DARK = (204, 158, 62, 255), (138, 98, 44, 255)
GLOW, GLOW_HOT = (255, 150, 50, 255), (255, 230, 150, 255)
RUST, VINE = (150, 96, 66, 255), (86, 150, 70, 255)


def limb(d, points, width, fill):
    d.line(points, fill=OUT, width=width + 2, joint="curve")
    d.line(points, fill=fill, width=width, joint="curve")


def fist(d, x, y):
    d.rectangle([x - 6, y - 6, x + 6, y + 6], fill=IRON, outline=OUT)
    d.line([(x - 5, y - 5), (x + 5, y - 5)], fill=IRON_LIGHT)
    d.line([(x - 4, y + 1), (x + 5, y + 1)], fill=IRON_DARK)
    d.line([(x - 4, y + 4), (x + 5, y + 4)], fill=IRON_DARK)


def automaton_frame(pose):
    img = Image.new("RGBA", (64, 72), CLEAR)
    d = ImageDraw.Draw(img)
    if pose == "broken":
        return automaton_broken(img, d)
    dy = {"idle2": 1, "crouch": 7, "walk_a": 0, "walk_b": 1, "air": -2}.get(pose, 0)
    leg_a, leg_b = {"walk_a": (-3, 3), "walk_b": (3, -3), "air": (-2, 2)}.get(pose, (0, 0))
    eye = GLOW_HOT if pose in ("windup", "punch", "crouch", "air") else GLOW
    # bras du fond (côté dos)
    if pose == "air":
        limb(d, [(17, 27 + dy), (8, 16 + dy), (6, 8 + dy)], 7, IRON_DARK)
        fist(d, 7, 7 + dy)
    else:
        limb(d, [(17, 27 + dy), (11, 40 + dy), (12, 52 + dy)], 7, IRON_DARK)
        fist(d, 12, 55 + dy)
    # jambes
    for x, off in ((21, leg_a), (35, leg_b)):
        top = 50 + dy
        d.rectangle([x + off, top, x + off + 8, 66], fill=IRON_DARK, outline=OUT)
        d.line([(x + off + 2, top + 2), (x + off + 2, 64)], fill=IRON)
        d.rectangle([x + off - 2, 65, x + off + 11, 70], fill=IRON, outline=OUT)
        d.line([(x + off - 1, 66), (x + off + 10, 66)], fill=IRON_LIGHT)
    # clé de remontoir dans le dos : c'est un jouet d'artisan
    d.rectangle([9, 32 + dy, 15, 34 + dy], fill=BRASS, outline=OUT)
    d.ellipse([2, 27 + dy, 10, 39 + dy], outline=OUT, fill=BRASS)
    d.ellipse([4, 30 + dy, 8, 36 + dy], fill=CLEAR, outline=BRASS_DARK)
    # torse : large aux épaules, plaques rivetées
    d.polygon([(13, 21 + dy), (51, 21 + dy), (48, 52 + dy), (17, 52 + dy)], fill=IRON, outline=OUT)
    d.line([(15, 23 + dy), (49, 23 + dy)], fill=IRON_LIGHT)
    d.line([(18, 50 + dy), (47, 50 + dy)], fill=IRON_DARK)
    d.line([(16, 36 + dy), (20, 36 + dy)], fill=IRON_DARK)
    d.line([(44, 36 + dy), (49, 36 + dy)], fill=IRON_DARK)
    for x, y in ((17, 26), (47, 26), (19, 47), (45, 47)):
        img.putpixel((x, y + dy), IRON_DARK)
    d.rectangle([14, 40 + dy, 19, 46 + dy], fill=RUST)                 # rouille
    d.line([(15, 22 + dy), (18, 29 + dy)], fill=VINE)                  # un brin de lierre
    img.putpixel((19, 30 + dy), VINE)
    # chaudière : la grille du poitrail rougeoie
    d.rectangle([25, 29 + dy, 41, 45 + dy], fill=(40, 26, 26, 255), outline=OUT)
    d.rectangle([27, 31 + dy, 39, 43 + dy], fill=GLOW)
    d.rectangle([30, 34 + dy, 36, 40 + dy], fill=GLOW_HOT)
    for x in (30, 34, 38):
        d.line([(x, 30 + dy), (x, 44 + dy)], fill=OUT)
    d.rectangle([24, 27 + dy, 42, 29 + dy], fill=BRASS, outline=OUT)
    # tête : petit heaume carré, une fente pour l'œil, une cheminée
    d.rectangle([24, 6 + dy, 44, 21 + dy], fill=IRON, outline=OUT)
    d.line([(25, 7 + dy), (43, 7 + dy)], fill=IRON_LIGHT)
    d.rectangle([30, 12 + dy, 43, 15 + dy], fill=OUT)
    d.rectangle([37, 12 + dy, 41, 15 + dy], fill=eye)
    d.rectangle([32, 17 + dy, 44, 20 + dy], fill=IRON_DARK, outline=OUT)        # mâchoire
    d.rectangle([26, 1 + dy, 30, 6 + dy], fill=BRASS, outline=OUT)
    if pose in ("idle2", "windup", "crouch"):                                  # vapeur
        d.rectangle([27, max(0, dy - 3), 28, max(0, dy - 1)], fill=(236, 236, 240, 255))
        d.rectangle([29, max(0, dy - 5), 31, max(0, dy - 3)], fill=(236, 236, 240, 200))
    # bras de devant
    if pose == "windup":
        limb(d, [(47, 27 + dy), (53, 14 + dy), (46, 5 + dy)], 8, IRON)
        fist(d, 45, 6 + dy)
    elif pose == "punch":
        limb(d, [(47, 28 + dy), (54, 32 + dy), (57, 33 + dy)], 8, IRON)
        fist(d, 57, 33 + dy)
        d.line([(60, 26 + dy), (63, 24 + dy)], fill=GLOW_HOT)
        d.line([(60, 40 + dy), (63, 42 + dy)], fill=GLOW_HOT)
    elif pose == "air":
        limb(d, [(47, 27 + dy), (56, 17 + dy), (57, 9 + dy)], 8, IRON)
        fist(d, 57, 8 + dy)
    else:
        swing = {"walk_a": 3, "walk_b": -3}.get(pose, 0)
        limb(d, [(47, 27 + dy), (53, 40 + dy), (52 + swing, 52 + dy)], 8, IRON)
        fist(d, 52 + swing, 55 + dy)
    d.ellipse([42, 21 + dy, 54, 32 + dy], fill=IRON_LIGHT, outline=OUT)         # épaulière
    img.putpixel((48, 26 + dy), IRON_DARK)
    return img


def automaton_broken(img, d):
    # Effondré : un tas de plaques, la tête de travers, la chaudière éteinte.
    d.polygon([(8, 70), (12, 50), (30, 44), (50, 48), (58, 70)], fill=IRON, outline=OUT)
    d.line([(14, 52), (30, 46)], fill=IRON_LIGHT)
    d.rectangle([24, 52, 40, 66], fill=(40, 26, 26, 255), outline=OUT)
    for x in (29, 33, 37):
        d.line([(x, 53), (x, 65)], fill=OUT)
    d.rectangle([28, 60, 31, 63], fill=(150, 70, 40, 255))
    d.polygon([(40, 30), (58, 34), (55, 49), (38, 45)], fill=IRON, outline=OUT)   # tête de travers
    d.line([(44, 37), (55, 40)], fill=OUT, width=3)
    fist(d, 8, 64)
    fist(d, 58, 64)
    d.rectangle([14, 40, 20, 42], fill=BRASS, outline=OUT)
    d.ellipse([18, 34, 28, 46], outline=OUT, fill=BRASS)
    d.ellipse([21, 37, 25, 43], fill=CLEAR, outline=BRASS_DARK)
    return img


def gear():
    img = Image.new("RGBA", (9, 9), CLEAR)
    d = ImageDraw.Draw(img)
    d.ellipse([1, 1, 7, 7], fill=BRASS, outline=BRASS_DARK)
    for x, y in ((4, 0), (4, 8), (0, 4), (8, 4)):
        img.putpixel((x, y), BRASS)
    img.putpixel((4, 4), OUT)
    img.save(TUTO / "rouage.png")


def signs():
    """La pancarte : un poteau, et un panneau en flèche rouge cloué dessus (il pivote autour du clou)."""
    wood, wood_light, wood_dark = (143, 97, 56, 255), (184, 133, 79, 255), (92, 60, 36, 255)
    post = Image.new("RGBA", (8, 46), CLEAR)
    for y in range(46):
        for x in range(8):
            c = wood
            if x in (0, 7) or y == 0:
                c = OUT
            elif x == 1:
                c = wood_light
            elif x >= 5:
                c = wood_dark
            elif (y * 7 + x * 3) % 17 == 0:
                c = wood_dark                              # veines du bois
            post.putpixel((x, y), c)
    post.save(TUTO / "poteau.png")

    red, red_light, red_dark = (214, 38, 44, 255), (244, 96, 84, 255), (150, 20, 36, 255)
    w, h = 31, 21
    inside = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            dy = abs(y - 10)
            shaft = 1 <= x <= 15 and dy <= 4
            head = 15 <= x <= 29 and dy <= 29 - x - (1 if x > 26 else 0) and dy <= 9
            inside[y][x] = shaft or head
    arrow = Image.new("RGBA", (w, h), CLEAR)
    for y in range(h):
        for x in range(w):
            if inside[y][x]:
                edge = any(not (0 <= y + j < h and 0 <= x + i < w and inside[y + j][x + i]) for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                up = not inside[y - 2][x] if y >= 2 else True
                down = not inside[y + 2][x] if y + 2 < h else True
                c = OUT if edge else red_light if up else red_dark if down else red
                arrow.putpixel((x, y), c)
    for x, y in ((11, 10), (4, 10)):                       # les clous
        arrow.putpixel((x, y), (228, 226, 214, 255))
        arrow.putpixel((x, y + 1), red_dark)
    arrow.save(TUTO / "fleche.png")


if __name__ == "__main__":
    signs()
    sky()
    hills()
    grass()
    log()
    gear()
    strip([boar_frame(i) for i in range(4)], ROOT / "img" / "enemies" / "boar.png")
    strip([bird_frame(i) for i in range(4)], ROOT / "img" / "enemies" / "bird.png")
    poses = ["idle", "idle2", "walk_a", "walk_b", "windup", "punch", "crouch", "air", "broken"]
    strip([automaton_frame(p) for p in poses], TUTO / "automate.png")
    print("OK tutoriel :", ", ".join(poses))
