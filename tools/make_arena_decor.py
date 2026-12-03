"""Le décor des arènes de boss : chaque colosse a aménagé la salle à sa façon, à la va-vite.

  img/arene/banniere.png  bannière déchirée, en gris (à teinter dans la couleur de la gemme)   16 x 44
  img/arene/gravats.png   tas de pierres                                                       28 x 12
  img/arene/griffes.png   trois coups de griffes dans le mur                                   18 x 18
  img/arene/brulure.png   mur noirci par le feu                                                44 x 36
  img/arene/poutre.png    poutre calcinée, encore rouge par endroits                           48 x 10
  img/arene/fissure.png   lézarde                                                              26 x 44
  img/arene/horloge.png   cadran d'horloge fêlé                                                36 x 36
  img/arene/pendule.png   balancier (il pivote autour de son sommet)                           10 x 34
  img/arene/nid.png       nid de branches, deux œufs                                           30 x 14
  img/arene/miroir.png    grand miroir fêlé dans son cadre doré                                20 x 46
  img/arene/cible.png     cible peinte sur le mur                                              24 x 24
  img/arene/os.png        os rongé                                                             18 x 9
  img/arene/chaine.png    maillons de chaîne (se répète en hauteur)                            5 x 8
  img/arene/entaille.png  longue entaille de faux                                              46 x 22
  img/arene/lierre.png    lierre qui pend                                                      22 x 50
Usage : python tools/make_arena_decor.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parent.parent / "img" / "arene"
OUT_DIR.mkdir(parents=True, exist_ok=True)
OUT = (14, 12, 18, 255)
CLEAR = (0, 0, 0, 0)


def new(w, h):
    img = Image.new("RGBA", (w, h), CLEAR)
    return img, ImageDraw.Draw(img)


def outline(img, color=OUT):
    px = img.load()
    w, h = img.size
    edge = [(x, y) for y in range(h) for x in range(w) if px[x, y][3] == 0 and any(
        0 <= x + i < w and 0 <= y + j < h and px[x + i, y + j][3] == 255 for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    for x, y in edge:
        px[x, y] = color


def banner():
    img, d = new(16, 44)
    d.rectangle([0, 1, 15, 2], fill=(92, 60, 36, 255))                       # la hampe
    for x in range(2, 14):
        length = 38 - (3 if x % 4 in (1, 2) else 0) - (5 if x in (6, 7) else 0)     # bas déchiré
        for y in range(3, length):
            c = 226 if x in (3, 4) else 168 if x in (8, 12) else 200
            img.putpixel((x, y), (c, c, c, 255))
    for x0 in (4, 7, 10):                                                     # trois griffes, peintes à la hâte
        for i in range(12):
            img.putpixel((x0 + (1 if i > 6 else 0), 10 + i), (40, 34, 44, 255))
    outline(img)
    img.save(OUT_DIR / "banniere.png")


def rubble():
    img, d = new(28, 12)
    rnd = random.Random(4)
    for _ in range(9):
        x, w, h = rnd.randint(1, 20), rnd.randint(4, 8), rnd.randint(3, 6)
        tone = rnd.choice([(103, 95, 77), (144, 133, 109), (171, 158, 132)])
        d.rectangle([x, 11 - h, x + w, 10], fill=tone + (255,))
        d.line([(x, 11 - h), (x + w, 11 - h)], fill=(205, 193, 166, 255))
    outline(img)
    img.save(OUT_DIR / "gravats.png")


def claws():
    img, d = new(18, 18)
    for x0 in (2, 7, 12):
        for i in range(14):
            x, y = x0 + i // 4, 2 + i
            img.putpixel((x, y), (16, 12, 16, 235))
            img.putpixel((x + 1, y), (16, 12, 16, 235) if 3 < i < 11 else (16, 12, 16, 120))
            if x + 2 < 18:
                img.putpixel((x + 2, y), (240, 226, 196, 90))
    img.save(OUT_DIR / "griffes.png")


def scorch():
    w, h = 44, 36
    img, _ = new(w, h)
    rnd = random.Random(8)
    for y in range(h):
        for x in range(w):
            dx, dy = (x + 0.5 - w / 2) / (w / 2), (y + 0.5 - h * 0.62) / (h * 0.62)
            d = math.hypot(dx, dy) + rnd.uniform(-0.12, 0.12)
            if d < 1.0:
                a = 215 if d < 0.45 else 165 if d < 0.72 else 90
                img.putpixel((x, y), (16, 10, 12, a))
    img.save(OUT_DIR / "brulure.png")


def beam():
    img, d = new(48, 10)
    d.rectangle([1, 2, 46, 8], fill=(34, 24, 22, 255))
    d.line([(1, 2), (46, 2)], fill=(64, 44, 36, 255))
    rnd = random.Random(2)
    for _ in range(14):
        x, y = rnd.randint(2, 45), rnd.randint(4, 7)
        img.putpixel((x, y), rnd.choice([(255, 150, 50, 255), (240, 90, 30, 255), (255, 214, 120, 255)]))
    for x in (0, 47):
        for y in range(3, 8):
            if (x + y) % 2:
                img.putpixel((x, y), (34, 24, 22, 255))
    outline(img)
    img.save(OUT_DIR / "poutre.png")


def crack():
    img, _ = new(26, 44)
    rnd = random.Random(12)
    x = 13
    for y in range(44):
        x = max(2, min(23, x + rnd.choice([-1, 0, 0, 1])))
        for i in range(2 if y < 30 else 1):
            img.putpixel((x + i, y), (14, 10, 14, 240))
        img.putpixel((x + 2, y), (244, 234, 207, 80))
        if y in (12, 26):                                                     # une branche
            bx = x
            for j in range(9):
                bx += 1 if y == 12 else -1
                if 0 <= bx < 26 and y + j // 2 < 44:
                    img.putpixel((bx, y + j // 2), (14, 10, 14, 220))
    img.save(OUT_DIR / "fissure.png")


def clock():
    img, d = new(36, 36)
    d.ellipse([1, 1, 34, 34], fill=(150, 116, 52, 255))
    d.ellipse([4, 4, 31, 31], fill=(232, 222, 196, 255))
    d.ellipse([6, 6, 29, 29], fill=(244, 238, 216, 255))
    for i in range(12):
        a = math.radians(i * 30)
        x, y = 17.5 + math.sin(a) * 11.5, 17.5 - math.cos(a) * 11.5
        d.rectangle([int(x), int(y), int(x) + (1 if i % 3 == 0 else 0), int(y) + (1 if i % 3 == 0 else 0)], fill=(40, 34, 44, 255))
    d.line([(17, 18), (17, 9)], fill=(40, 34, 44, 255), width=2)             # arrêtée à minuit moins dix
    d.line([(17, 18), (11, 13)], fill=(40, 34, 44, 255))
    d.line([(20, 5), (23, 14), (21, 19), (26, 29)], fill=(60, 50, 56, 255))  # la fêlure
    outline(img)
    img.save(OUT_DIR / "horloge.png")
    rod, d = new(10, 34)
    d.rectangle([4, 0, 5, 26], fill=(150, 116, 52, 255))
    d.ellipse([1, 24, 8, 32], fill=(204, 158, 62, 255))
    d.point((3, 26), fill=(255, 236, 160, 255))
    outline(rod)
    rod.save(OUT_DIR / "pendule.png")


def nest():
    img, d = new(30, 14)
    rnd = random.Random(6)
    d.ellipse([2, 4, 27, 16], fill=(96, 66, 40, 255))
    d.ellipse([7, 4, 22, 10], fill=(60, 40, 28, 255))
    for _ in range(22):
        x, y = rnd.randint(2, 26), rnd.randint(6, 12)
        d.line([(x, y), (x + rnd.randint(-3, 3), y + rnd.randint(-2, 1))], fill=rnd.choice([(140, 100, 60, 255), (74, 50, 32, 255)]))
    for x in (10, 16):
        d.ellipse([x, 3, x + 4, 8], fill=(236, 230, 212, 255))
    outline(img)
    img.save(OUT_DIR / "nid.png")


def mirror():
    img, d = new(20, 46)
    d.rectangle([1, 3, 18, 44], fill=(170, 126, 48, 255))
    d.polygon([(1, 3), (10, 0), (18, 3)], fill=(204, 158, 62, 255))
    for y in range(6, 42):
        for x in range(4, 16):
            t = (x - 4 + (y - 6) * 0.5) / 30.0
            c = (168, 206, 224) if 0.3 < t % 1.0 < 0.42 else (112, 156, 186) if t < 0.5 else (86, 126, 160)
            img.putpixel((x, y), c + (255,))
    d.line([(6, 8), (10, 20), (7, 26), (12, 40)], fill=(30, 40, 60, 255))    # fêlé
    d.line([(10, 20), (15, 24)], fill=(30, 40, 60, 255))
    d.line([(1, 3), (18, 3)], fill=(240, 200, 96, 255))
    outline(img)
    img.save(OUT_DIR / "miroir.png")


def target():
    img, _ = new(24, 24)
    rnd = random.Random(9)
    for y in range(24):
        for x in range(24):
            d = math.hypot(x + 0.5 - 12, y + 0.5 - 12)
            if d < 11.5 and rnd.random() > 0.08:                              # peinture qui s'écaille
                c = (176, 34, 40) if d < 2.5 or 5.5 <= d < 8.5 else (230, 222, 204)
                img.putpixel((x, y), c + (235,))
    img.save(OUT_DIR / "cible.png")


def bone():
    img, d = new(18, 9)
    d.rectangle([4, 3, 13, 5], fill=(232, 226, 204, 255))
    for x, y in ((2, 1), (2, 5), (13, 1), (13, 5)):
        d.rectangle([x, y, x + 2, y + 2], fill=(232, 226, 204, 255))
    d.line([(5, 5), (12, 5)], fill=(182, 172, 150, 255))
    outline(img)
    img.save(OUT_DIR / "os.png")
    link, d = new(5, 8)
    d.rectangle([1, 0, 3, 5], outline=(120, 124, 138, 255))
    d.rectangle([2, 4, 2, 7], fill=(70, 72, 86, 255))
    link.save(OUT_DIR / "chaine.png")


def gash():
    img, _ = new(46, 22)
    for x in range(1, 45):
        y = 19 - int(x * 0.38)
        thick = 3 if 10 < x < 36 else 2 if 4 < x < 42 else 1
        for i in range(thick):
            img.putpixel((x, y - i), (12, 8, 14, 240))
        img.putpixel((x, y + 1), (244, 234, 207, 110))
    img.save(OUT_DIR / "entaille.png")


def ivy():
    img, d = new(22, 50)
    rnd = random.Random(15)
    for stem in (6, 14):
        x = stem
        length = 48 if stem == 6 else 34
        for y in range(length):
            x = max(2, min(19, x + rnd.choice([-1, 0, 0, 1])))
            img.putpixel((x, y), (40, 84, 44, 255))
            if y % 4 == 1:
                side = rnd.choice([-1, 1])
                lx = x + side * 2
                d.rectangle([lx - 1, y - 1, lx + 1, y + 1], fill=(74, 142, 66, 255))
                img.putpixel((lx, y - 1), (132, 196, 96, 255))
    outline(img, (20, 40, 24, 255))
    img.save(OUT_DIR / "lierre.png")


if __name__ == "__main__":
    for make in (banner, rubble, claws, scorch, beam, crack, clock, nest, mirror, target, bone, gash, ivy):
        make()
    print("OK decor des arenes")
