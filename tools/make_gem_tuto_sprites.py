"""Le tutoriel des Vitraux : une prairie au crépuscule, des villages en feu, des gargouilles géantes.

  img/tuto2/ciel.png          ciel d'incendie (320 x 180, fixe)
  img/tuto2/geantes.png       gargouilles géantes au loin, en ombres (480 x 150, se répète, défile très lentement)
  img/tuto2/villages_1..3.png villages en flammes (480 x 96, se répète ; trois images : les flammes dansent)
  img/tuto2/mur.png           pan de mur en ruine, trop haut pour un seul saut (26 x 58)
  img/enemies/imp.png         petite gargouille, faible (4 images de 44 x 40, pieds à y = 37)
Usage : python tools/make_gem_tuto_sprites.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "tuto2"
OUT_DIR.mkdir(parents=True, exist_ok=True)
OUT = (18, 12, 22, 255)
CLEAR = (0, 0, 0, 0)
NIGHT, RIM, EYE = (40, 22, 42, 255), (124, 52, 48, 255), (255, 200, 80, 255)
FIRE = [(255, 244, 170, 255), (255, 190, 60, 255), (240, 110, 36, 255), (176, 44, 30, 255)]


def lerp(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def sky():
    w, h = 320, 180
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    stops = [(0, (30, 18, 46)), (60, (78, 30, 56)), (104, (170, 62, 48)), (128, (246, 150, 60)), (140, (255, 214, 120))]
    for y in range(h):
        for i in range(len(stops) - 1):
            (y0, c0), (y1, c1) = stops[i], stops[i + 1]
            if y0 <= y <= y1:
                band = lerp(c0, c1, (y - y0) / (y1 - y0))
                band = tuple(v // 6 * 6 for v in band)            # bandes nettes, en pixels
                d.line([(0, y), (w, y)], fill=band + (255,))
        if y > 140:
            d.line([(0, y), (w, y)], fill=(255, 214, 120, 255))
    rnd = random.Random(5)
    for _ in range(9):                                           # nappes de fumée
        cx, cy = rnd.randint(0, w), rnd.randint(20, 100)
        for i in range(rnd.randint(4, 7)):
            rx = rnd.randint(12, 26)
            x = cx + i * 14 - 40
            d.ellipse([x - rx, cy - 3, x + rx, cy + 4], fill=lerp((30, 18, 46), (96, 38, 52), cy / 110.0) + (255,))
    for _ in range(40):                                          # braises
        img.putpixel((rnd.randint(0, w - 1), rnd.randint(30, 130)), FIRE[rnd.randint(0, 2)])
    for x in range(w):                                           # la plaine, noire sous le brasier
        y = 138 + int(3 * math.sin(x / 41.0) + 2 * math.sin(x / 11.0 + 1.0))
        d.line([(x, y), (x, h)], fill=(52, 26, 40, 255))
    img.save(OUT_DIR / "ciel.png")


def gargoyle(img, cx, base, s, flip):
    """Une gargouille géante accroupie, ailes déployées, en ombre ; le feu l'éclaire par en dessous."""
    layer = Image.new("RGBA", img.size, CLEAR)
    d = ImageDraw.Draw(layer)

    def p(x, y):
        return (cx + (-x if flip else x) * s, base - y * s)

    def poly(points, fill=NIGHT):
        d.polygon([p(x, y) for x, y in points], fill=fill)

    for side in (-1, 1):                                         # ailes de chauve-souris
        poly([(side * 8, 62), (side * 30, 96), (side * 62, 104), (side * 86, 84), (side * 74, 78), (side * 80, 60),
              (side * 62, 62), (side * 60, 44), (side * 44, 52), (side * 36, 36), (side * 22, 48), (side * 10, 40)])
        for rib in ((62, 104, 60, 44), (62, 104, 36, 36), (62, 104, 80, 60)):
            d.line([p(side * rib[0], rib[1]), p(side * rib[2], rib[3])], fill=(26, 14, 30, 255), width=max(1, int(s)))
    poly([(-22, 0), (-26, 30), (-18, 58), (0, 68), (18, 58), (26, 30), (22, 0)])                 # torse voûté
    poly([(-30, 0), (-34, 22), (-22, 34), (-12, 20), (-14, 0)])                                  # cuisses
    poly([(30, 0), (34, 22), (22, 34), (12, 20), (14, 0)])
    poly([(14, 52), (34, 40), (44, 14), (50, 0), (38, 0), (34, 14), (22, 34)])                   # bras qui s'abat
    poly([(-14, 52), (-30, 40), (-34, 18), (-26, 16), (-20, 34)])
    poly([(-4, 62), (8, 60), (22, 70), (30, 66), (34, 72), (26, 84), (10, 90), (-6, 84)])        # tête, museau en avant
    poly([(0, 86), (-10, 108), (6, 92)])                                                         # cornes
    poly([(12, 88), (14, 112), (20, 88)])
    poly([(-10, 8), (-40, 4), (-58, 14), (-62, 26), (-52, 16), (-38, 12), (-12, 16)])            # queue
    px = layer.load()
    w, h = layer.size
    for y in range(h):                                           # liseré de braise sur ce qui regarde le sol
        for x in range(w):
            if px[x, y][3] and y + 1 < h and not px[x, y + 1][3]:
                px[x, y] = RIM
    ex, ey = p(18, 78)
    for dx in range(max(2, int(2 * s))):
        for dy in range(max(1, int(1.4 * s))):
            xx, yy = int(ex) + (-dx if flip else dx), int(ey) + dy
            if 0 <= xx < w and 0 <= yy < h:
                px[xx, yy] = EYE
    img.alpha_composite(layer)


def giants():
    img = Image.new("RGBA", (480, 150), CLEAR)
    gargoyle(img, 120, 150, 1.25, False)
    gargoyle(img, 372, 150, 0.9, True)
    img.save(OUT_DIR / "geantes.png")


def flame(d, x, base, height, rnd):
    for i, k in enumerate((1.0, 0.72, 0.46, 0.24)):
        half = max(1, int(height * 0.34 * k))
        top = base - int(height * k) + rnd.randint(-1, 1)
        lean = rnd.randint(-2, 2)
        d.polygon([(x - half, base), (x - half, base - half), (x + lean, top), (x + half, base - half), (x + half, base)], fill=FIRE[3 - i])


def villages(frame):
    w, h, ground = 480, 96, 84
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    house, dark, lit = (58, 30, 44, 255), (34, 18, 32, 255), (255, 176, 70, 255)
    build = random.Random(21)
    fire = random.Random(100 + frame)
    for x in range(w):                                           # butte
        y = ground - int(4 + 3 * math.sin(x / 76.4 * math.pi * 2 / 3.14) + 2 * math.sin(x * 2 * math.pi / 120.0))
        y = min(y, ground - 6)                                   # jamais plus bas que le pied des maisons : elles ne flottent pas
        d.line([(x, y), (x, h)], fill=dark)
    x = 6
    while x < w - 30:
        bw, bh = build.randint(16, 28), build.randint(12, 24)
        kind = build.random()
        base = ground - 5
        if kind < 0.16:                                          # clocher
            d.rectangle([x, base - 44, x + 12, base], fill=house)
            d.polygon([(x - 2, base - 44), (x + 6, base - 62), (x + 14, base - 44)], fill=dark)
            d.rectangle([x + 4, base - 38, x + 8, base - 30], fill=lit)
            flame(d, x + 6, base - 56, 16, fire)
            x += 22
            continue
        ruined = kind > 0.7
        d.rectangle([x, base - bh, x + bw, base], fill=house)
        if ruined:                                               # toit effondré : pignon seul, poutres
            d.polygon([(x, base - bh), (x, base - bh - 10), (x + 8, base - bh)], fill=house)
            d.line([(x + 6, base - bh - 2), (x + bw, base - bh + 6)], fill=dark, width=2)
            flame(d, x + bw // 2, base - bh + 2, build.randint(18, 28), fire)
        else:
            d.polygon([(x - 3, base - bh), (x + bw // 2, base - bh - 12), (x + bw + 3, base - bh)], fill=dark)
            if build.random() < 0.7:
                flame(d, x + build.randint(4, bw - 4), base - bh - 6, build.randint(10, 20), fire)
        for wx in range(x + 4, x + bw - 4, 8):                   # fenêtres : ça brûle dedans
            if build.random() < 0.75:
                d.rectangle([wx, base - bh + 5, wx + 3, base - bh + 9], fill=lit if fire.random() < 0.8 else FIRE[2])
        x += bw + build.randint(4, 16)
    for _ in range(26):                                          # flammèches qui montent
        img.putpixel((fire.randint(0, w - 1), fire.randint(4, ground - 20)), FIRE[fire.randint(0, 2)])
    img.save(OUT_DIR / f"villages_{frame}.png")


def wall():
    w, h = 26, 58
    img = Image.new("RGBA", (w, h), CLEAR)
    px = img.load()
    stone = [(74, 70, 86), (104, 100, 116), (136, 132, 146), (170, 166, 178)]
    rnd = random.Random(3)
    top = [rnd.randint(0, 5) for _ in range(w)]                  # crête ébréchée
    for y in range(h):
        for x in range(w):
            if y < top[x // 4 * 4]:
                continue
            course = y // 7
            bx = x + (6 if course % 2 else 0)
            tone = 2
            if y % 7 == 6 or bx % 12 == 11:
                tone = 0
            elif y % 7 == 0:
                tone = 3
            elif (bx // 12 * 7 + course * 3) % 5 == 0:
                tone = 1
            c = stone[tone]
            if x in (0, w - 1) or y == h - 1 or y == top[x // 4 * 4]:
                c = OUT[:3]
            px[x, y] = c + (255,)
    for _ in range(26):                                          # mousse
        x, y = rnd.randint(1, w - 2), rnd.randint(6, h - 2)
        if px[x, y][3] and px[x, y][:3] != OUT[:3]:
            px[x, y] = (88, 132, 70, 255) if y % 7 in (0, 1) else px[x, y]
    img.save(OUT_DIR / "mur.png")


def imp_frame(step):
    """Petite gargouille : grosse tête, petites ailes, pattes courtes. Elle trottine vers la droite."""
    img = Image.new("RGBA", (44, 40), CLEAR)
    d = ImageDraw.Draw(img)
    body, dark, light = (128, 118, 152, 255), (80, 70, 108, 255), (178, 170, 198, 255)
    bob = (0, -1, 0, -1)[step]
    lift = ((0, 2), (2, 0), (0, 2), (2, 0))[step]
    wing = (-5, -1, 3, -1)[step]
    d.polygon([(17, 26 + bob), (9, 24 + bob + wing), (6, 28 + bob + wing), (10, 28 + bob), (8, 32 + bob), (17, 30 + bob)], fill=dark, outline=OUT)   # aile
    d.line([(13, 31 + bob), (8, 34 + bob), (6, 31 + bob)], fill=OUT)                    # queue
    img.putpixel((5, 30 + bob), OUT)
    for i, x in enumerate((17, 23)):                                                     # pattes
        d.rectangle([x, 33 + bob, x + 2, 37 - lift[i]], fill=dark, outline=OUT)
    d.ellipse([13, 24 + bob, 27, 35 + bob], fill=body, outline=OUT)                     # corps
    d.ellipse([16, 29 + bob, 25, 34 + bob], fill=dark)
    d.ellipse([19, 14 + bob, 34, 28 + bob], fill=body, outline=OUT)                     # grosse tête
    d.polygon([(21, 16 + bob), (20, 10 + bob), (24, 14 + bob)], fill=light, outline=OUT)    # cornes
    d.polygon([(29, 14 + bob), (32, 9 + bob), (32, 16 + bob)], fill=light, outline=OUT)
    d.rectangle([27, 19 + bob, 30, 22 + bob], fill=(255, 226, 110, 255), outline=OUT)   # gros œil
    img.putpixel((29, 21 + bob), OUT)
    d.line([(29, 25 + bob), (33, 25 + bob)], fill=OUT)                                   # gueule
    img.putpixel((31, 26 + bob), (250, 246, 230, 255))
    d.line([(21, 17 + bob), (26, 16 + bob)], fill=light)
    return img


def strip(frames, path):
    w, h = frames[0].size
    sheet = Image.new("RGBA", (w * len(frames), h), CLEAR)
    for i, frame in enumerate(frames):
        sheet.paste(frame, (i * w, 0))
    sheet.save(path)


if __name__ == "__main__":
    sky()
    giants()
    for i in (1, 2, 3):
        villages(i)
    wall()
    strip([imp_frame(i) for i in range(4)], ROOT / "img" / "enemies" / "imp.png")
    print("OK tutoriel des Vitraux")
