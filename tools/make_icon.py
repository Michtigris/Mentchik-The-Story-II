"""Icône de l'application : Mentchik devant la rosace, en pixel art (dessin 64 x 64 agrandi x8).

  img/icon.png (512), img/icon.ico (16 à 256) : coins transparents, pour Windows et le jeu.
  img/icon_180.png, img/icon_144.png : version « écran d'accueil » (web, iPhone) sans transparence,
  cadre arrondi comme les apps iOS (rayon ~22 %) et coins remplis de pierre : iOS découpe lui-même
  l'icône et remplit le transparent en noir, ce qui la faisait paraître carrée.
Usage : python tools/make_icon.py   (après tools/make_intro_sprites.py, qui fait la rosace)
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = (10, 9, 14, 255)
NIGHT_TOP = (22, 20, 52, 255)
NIGHT_LOW = (52, 34, 88, 255)
STONE = (120, 112, 104, 255)
STONE_LIGHT = (176, 166, 150, 255)
STONE_DARK = (62, 56, 60, 255)


def build(phone: bool = False) -> Image.Image:
    s = 64
    r = 14 if phone else 10                                            # 14/64 ≈ 22 % : arrondi des apps iOS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Fond : nuit violette, dans un cadre de pierre aux coins arrondis.
    for y in range(s):
        t = y / (s - 1)
        d.line([(0, y), (s - 1, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(NIGHT_TOP, NIGHT_LOW)))
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, s - 1, s - 1], radius=r, fill=255)
    img.putalpha(mask)
    d = ImageDraw.Draw(img)
    if phone:
        # Pas de liseré noir ni de coins vides : la pierre va jusqu'au bord, iOS fait la découpe.
        frame = Image.new("RGBA", (s, s), STONE_LIGHT)
        frame.alpha_composite(img)
        img = frame
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=r, outline=STONE_LIGHT)
    else:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=r, outline=OUT)
    d.rounded_rectangle([1, 1, s - 2, s - 2], radius=r - 1, outline=STONE_LIGHT)
    d.rounded_rectangle([2, 2, s - 3, s - 3], radius=r - 2, outline=STONE)
    d.rounded_rectangle([3, 3, s - 4, s - 4], radius=r - 3, outline=STONE_DARK)
    # Rosace : halo de lumière puis le vitrail.
    rose = Image.open(ROOT / "img" / "intro" / "rosace.png").convert("RGBA").resize((46, 46), Image.NEAREST)
    cx, cy = 32, 26
    for radius, alpha in ((27, 26), (25, 44)):
        glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=(255, 214, 120, alpha))
        glow.putalpha(Image.composite(glow.getchannel("A"), Image.new("L", (s, s), 0), mask))
        img.alpha_composite(glow)
    img.alpha_composite(rose, (cx - 23, cy - 23))
    # Mentchik, deux fois plus gros, les pieds sur le bord du bas.
    hero = Image.open(ROOT / "animation" / "mench_wait" / "courir_hero_right_1.png").convert("RGBA")
    hero = hero.crop(hero.getbbox())
    hero = hero.resize((hero.width * 2, hero.height * 2), Image.NEAREST)
    hx, hy = (s - hero.width) // 2 - 1, s - 4 - hero.height
    shadow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):                 # liseré sombre pour le détacher du vitrail
        sil = Image.new("RGBA", hero.size, OUT)
        sil.putalpha(hero.getchannel("A"))
        shadow.alpha_composite(sil, (hx + ox, hy + oy))
    img.alpha_composite(shadow)
    img.alpha_composite(hero, (hx, hy))
    if not phone:
        img.putalpha(Image.composite(img.getchannel("A"), Image.new("L", (s, s), 0), mask))
    return img


if __name__ == "__main__":
    small = build()
    big = small.resize((512, 512), Image.NEAREST)
    big.save(ROOT / "img" / "icon.png")
    phone = build(phone=True).resize((512, 512), Image.NEAREST).convert("RGB")
    phone.resize((180, 180), Image.LANCZOS).save(ROOT / "img" / "icon_180.png")
    phone.resize((144, 144), Image.LANCZOS).save(ROOT / "img" / "icon_144.png")
    big.resize((256, 256), Image.NEAREST).save(ROOT / "img" / "icon.ico", sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("OK icone")
