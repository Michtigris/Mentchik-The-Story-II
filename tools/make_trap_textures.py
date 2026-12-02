"""Génère les textures des pièges et des socles, dans la palette du pont (img/sol.png).

  img/socle.png               socle de pierre maçonné (64 x 32, NinePatch, marges de 8) : corniche,
                              assises de pierre, plinthe. Remplace les dalles basses.
  img/plateforme_fragile.png  dalle fissurée qui s'effondre quand on marche dessus (64 x 9)
  img/trou.png                bouche à feu dans le tablier du pont : trou grillagé (30 x 11)
Usage : python tools/make_trap_textures.py
"""
import random
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = (7, 7, 6, 255)
SHADOW = (43, 41, 36, 255)
DARK = (103, 95, 77, 255)
MIDDARK = (144, 133, 109, 255)
MID = (171, 158, 132, 255)
LIGHT = (205, 193, 166, 255)
HIGH = (244, 234, 207, 255)
CLEAR = (0, 0, 0, 0)


def socle():
    w, h = 64, 32
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    rnd = random.Random(3)
    # corniche (déborde), fût maçonné (en retrait de 3 px), plinthe (déborde)
    d.rectangle([0, 0, w - 1, 6], fill=LIGHT, outline=OUT)
    d.line([(1, 1), (w - 2, 1)], fill=HIGH)
    d.line([(1, 5), (w - 2, 5)], fill=MIDDARK)
    d.rectangle([3, 7, w - 4, 24], fill=MID)
    d.line([(3, 7), (3, 24)], fill=OUT)
    d.line([(w - 4, 7), (w - 4, 24)], fill=OUT)
    d.line([(4, 7), (w - 5, 7)], fill=SHADOW)                    # ombre portée de la corniche
    d.line([(4, 8), (w - 5, 8)], fill=DARK)
    for row, y in enumerate((16, 24)):                           # assises : joints horizontaux et verticaux décalés
        d.line([(4, y), (w - 5, y)], fill=DARK)
        for x in range(8 + row * 8, w - 5, 16):
            d.line([(x, y - 7), (x, y - 1)], fill=DARK)
    for x in range(8, w - 5, 16):
        d.line([(x, 9), (x, 15)], fill=DARK) if False else None
    for _ in range(26):                                          # grain de la pierre
        x, y = rnd.randint(5, w - 6), rnd.randint(9, 23)
        if img.getpixel((x, y)) == MID:
            img.putpixel((x, y), rnd.choice((LIGHT, MIDDARK)))
    d.line([(w - 6, 9), (w - 6, 23)], fill=MIDDARK)              # côté droit dans l'ombre
    d.line([(w - 5, 9), (w - 5, 23)], fill=DARK)
    d.line([(4, 9), (4, 23)], fill=LIGHT)                        # côté gauche éclairé
    d.rectangle([0, 25, w - 1, h - 1], fill=MIDDARK, outline=OUT)
    d.line([(1, 26), (w - 2, 26)], fill=LIGHT)
    d.line([(1, h - 2), (w - 2, h - 2)], fill=DARK)
    img.save(ROOT / "img" / "socle.png")


def socle_top():
    """Le dessus d'un socle, vu en plongée comme le tablier : dalles claires, bord du fond dans l'ombre
    (64 x 24, NinePatch, marges de 8)."""
    w, h = 64, 24
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    rnd = random.Random(8)
    d.rectangle([0, 0, w - 1, h - 1], fill=LIGHT, outline=OUT)
    d.line([(1, 1), (w - 2, 1)], fill=MIDDARK)                   # arête du fond
    d.line([(1, 2), (w - 2, 2)], fill=MID)
    d.line([(1, h - 2), (w - 2, h - 2)], fill=HIGH)              # arête avant, en pleine lumière
    d.line([(w - 2, 2), (w - 2, h - 2)], fill=MID)
    for row, y in enumerate((9, 16)):                            # joints des dalles
        d.line([(2, y), (w - 3, y)], fill=MID)
        for x in range(10 + row * 8, w - 4, 16):
            d.line([(x, y - 6), (x, y - 1)], fill=MID)
    for _ in range(22):                                          # grain
        x, y = rnd.randint(3, w - 4), rnd.randint(3, h - 4)
        if img.getpixel((x, y)) == LIGHT:
            img.putpixel((x, y), rnd.choice((HIGH, MID)))
    img.save(ROOT / "img" / "socle_dessus.png")


def fragile():
    img = Image.open(ROOT / "img" / "plateforme.png").convert("RGBA")
    px = img.load()
    w, h = img.size
    rnd = random.Random(5)
    for y in range(h):                                           # pierre plus vieille, un peu rousse
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and (r, g, b) != OUT[:3]:
                px[x, y] = (int(r * 0.9), int(g * 0.8), int(b * 0.7), a)
    for start in range(6, w - 4, 11):                            # fissures qui descendent en zigzag
        x = start + rnd.randint(-2, 2)
        for y in range(1, h - 1):
            if 0 <= x < w and px[x, y][3]:
                px[x, y] = SHADOW
            x += rnd.choice((-1, 0, 1))
    for _ in range(9):                                           # bord du bas ébréché
        x = rnd.randint(8, w - 9)
        for y in range(h - 2, h):
            px[x, y] = CLEAR
        px[x, h - 3] = OUT
    img.save(ROOT / "img" / "plateforme_fragile.png")


def trou():
    w, h = 30, 11
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, w - 1, h - 1], fill=MIDDARK, outline=OUT)   # margelle de pierre
    d.arc([0, 0, w - 1, h - 1], 180, 360, fill=LIGHT)
    d.ellipse([3, 2, w - 4, h - 3], fill=(12, 8, 8, 255), outline=OUT)   # le trou
    for x in range(8, w - 6, 5):                                 # barreaux de fer
        d.line([(x, 3), (x, h - 4)], fill=(58, 54, 58, 255))
    d.line([(5, h // 2), (w - 6, h // 2)], fill=(58, 54, 58, 255))
    img.save(ROOT / "img" / "trou.png")


if __name__ == "__main__":
    socle()
    socle_top()
    fragile()
    trou()
    print("OK socle, dalle fragile, bouche a feu")
