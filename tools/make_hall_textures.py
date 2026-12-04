"""La salle du boss, au bout du pont, et l'animation de dégât de Mentchik.

  img/salle_mur.png        mur de façade en pierre de taille (64 x 48, se répète)        } en calcaire, et en
  img/salle_fond.png       mur intérieur, dans l'ombre (64 x 48, se répète)              } ardoise avec le
  img/salle_portail.png    portail : arche brisée ouverte, claveaux, médaillon (46 x 84) } suffixe _2
  img/salle_fenetre.png    vitrail en lancette (14 x 40)                                 }
  img/salle_dalle.png      sceau de pierre posé sur le tablier (30 x 14)                 }
  img/salle_contrefort.png contrefort (14 x 48, se répète en hauteur)                    }
  img/salle_corniche.png   corniche et son ombre (64 x 9, se répète)                     }
  img/salle_socle.png      soubassement (64 x 14, se répète)                             }
  img/salle_rosace.png     rosace au-dessus du portail (34 x 34)                         }
  img/salle_entree*.png    le flanc du bâtiment vu en biais, percé du portail sur toute    }
                           la profondeur du tablier : _avant (devant Mentchik), _fond   }
                           (derrière lui, avec l'embrasure et son sol), _dedans (la     }
                           salle vue par la porte ouverte) — 48 x 400                   }
  img/salle_porte.png      un vantail de bois ferré, gonds à gauche (17 x 64)
  img/salle_rune.png       la rune du sceau, en blanc, à teinter (30 x 14)
  img/salle_sceau.png      la rune du médaillon, en blanc, à teinter (9 x 9)
  animation/mench_hurt/hurt_1..4.png   Mentchik encaisse un coup (32 x 32, tirées de sa pose d'attente)

Lancer :  python tools/make_hall_textures.py
"""
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
IMG = ROOT / "img"
CLEAR = (0, 0, 0, 0)
# Du plus sombre au plus clair : le calcaire du premier pont, l'ardoise du second.
STONES = {
    "": [(7, 7, 6), (43, 41, 36), (103, 95, 77), (144, 133, 109), (171, 158, 132), (205, 193, 166), (244, 234, 207)],
    "_2": [(8, 10, 14), (26, 38, 48), (50, 70, 86), (74, 100, 118), (98, 128, 146), (134, 166, 180), (186, 214, 222)],
}


def noise(x, y, k=1):
    return (x * 73856093 ^ y * 19349663 ^ k * 83492791) & 0xFFFF


def masonry(x, y, base, soft=False):
    """Teinte d'un point d'un mur en pierre de taille : assises de 12, pierres de 32, joints sombres."""
    course = y // 12
    bx = x + (16 if course % 2 else 0)
    if y % 12 == 11 or bx % 32 == 31:
        return base - (1 if soft else 2)
    if soft:                                              # mur dans l'ombre : pierres presque unies
        return base + 1 if noise(bx // 32, course) % 5 == 0 and y % 12 == 0 else base
    if y % 12 == 0:
        return base + 1
    tone = base - 1 if noise(bx // 32, course) % 4 == 0 else base
    if noise(x, y, 7) % 29 == 0:
        tone -= 1
    return tone


def stone_set(suffix, pal):
    def col(i):
        return pal[max(0, min(6, i))] + (255,)

    for name, base in (("salle_mur", 4), ("salle_fond", 2)):
        img = Image.new("RGBA", (64, 48))
        for y in range(48):
            for x in range(64):
                img.putpixel((x, y), col(masonry(x, y, base, name == "salle_fond")))
        img.save(IMG / f"{name}{suffix}.png")

    # Le portail : un pan de mur percé d'une arche brisée.
    w, h, cx, spring, half, radius, ring = 46, 84, 23.0, 46.0, 17.0, 27.0, 4.0

    def under(x, y, a, r):
        dx = abs(x + 0.5 - cx)
        if dx >= a:
            return False
        if y >= spring:
            return True
        ex = dx + (r - a)
        return ex * ex + (y - spring) ** 2 < r * r

    gate = Image.new("RGBA", (w, h))
    for y in range(h):
        for x in range(w):
            tone = masonry(x, y + 4, 4)
            if y < 3:
                tone = (6, 5, 1)[y]                       # corniche
            if x < 3 or x >= w - 3:
                tone = 5 if x in (0, w - 3) else 3        # pilastres aux bords
            if under(x, y, half, radius):
                gate.putpixel((x, y), CLEAR)
                continue
            if under(x, y, half + 1, radius + 1):
                tone = 0
            elif under(x, y, half + ring, radius + ring):
                tone = 5
                if y >= spring:
                    if int(y - spring) % 7 == 6:
                        tone = 2
                else:
                    side = 1.0 if x + 0.5 > cx else -1.0
                    centre = cx - side * (radius - half)
                    angle = math.degrees(math.atan2(spring - y, (x + 0.5 - centre) * side))
                    if angle % 13.0 < 1.6:
                        tone = 2
                if not under(x, y, half + ring - 1, radius + ring - 1):
                    tone = 6
            elif under(x, y, half + ring + 1, radius + ring + 1):
                tone = 0
            d = math.hypot(x + 0.5 - cx, y + 0.5 - 10.0)   # le médaillon, à la clef
            if d < 6.0:
                tone = 0 if d > 5.0 else 5
            gate.putpixel((x, y), col(tone))
    gate.save(IMG / f"salle_portail{suffix}.png")

    # Le vitrail : lancette de pierre, verre sombre, quelques losanges de couleur.
    glass = [(22, 28, 60), (30, 40, 86), (150, 34, 44), (48, 86, 170), (214, 160, 52)]
    win = Image.new("RGBA", (14, 40), CLEAR)
    for y in range(40):
        for x in range(14):
            dx = abs(x + 0.5 - 7.0)
            limit = 7.0 if y >= 10 else math.sqrt(max(0.0, 100.0 - (10 - y) ** 2)) - 3.0
            if dx >= limit:
                continue
            edge = dx >= limit - 1.0 or y == 39
            frame = dx >= limit - 2.5 or y >= 37
            if edge:
                c = col(0)
            elif frame:
                c = col(5 if x < 7 else 4)
            else:
                cell = noise((x + y) // 3, (x - y + 40) // 3, 3) % 9
                c = glass[cell if cell < 5 else (cell % 2)] + (255,)
                if (x + y) % 3 == 0 or (x - y) % 3 == 0:
                    c = (10, 12, 24, 255)                 # plombs
            win.putpixel((x, y), c)
    win.save(IMG / f"salle_fenetre{suffix}.png")

    # Les reliefs de la façade : contrefort, corniche, soubassement, rosace.
    butt = Image.new("RGBA", (14, 48))
    for y in range(48):
        for x in range(14):
            tone = 5 if (y % 12 not in (0, 11)) else (6 if y % 12 == 0 else 3)
            if x == 1:
                tone = 6
            if x >= 11:
                tone = 3
            if x in (0, 13):
                tone = 0
            butt.putpixel((x, y), col(tone))
    butt.save(IMG / f"salle_contrefort{suffix}.png")
    cornice = Image.new("RGBA", (64, 9), CLEAR)
    for y, tone in enumerate((0, 6, 5, 5, 3, 0)):
        for x in range(64):
            cornice.putpixel((x, y), col(2 if (tone == 5 and x % 16 == 15) else tone))
    for y in (6, 7, 8):                                    # son ombre portée sur le mur
        for x in range(64):
            cornice.putpixel((x, y), pal[0] + ((110, 70, 34)[y - 6],))
    cornice.save(IMG / f"salle_corniche{suffix}.png")
    plinth = Image.new("RGBA", (64, 14))
    for y in range(14):
        for x in range(64):
            tone = 3
            if y in (0, 13):
                tone = 0
            elif y == 1:
                tone = 6
            elif y == 2:
                tone = 5
            elif x % 32 == 31 or y == 12:
                tone = 1
            elif noise(x // 32, 3) % 3 == 0:
                tone = 2
            plinth.putpixel((x, y), col(tone))
    plinth.save(IMG / f"salle_socle{suffix}.png")
    glass_rose = [(30, 40, 86), (150, 34, 44), (48, 86, 170), (214, 160, 52), (22, 28, 60)]
    rose = Image.new("RGBA", (34, 34), CLEAR)
    for y in range(34):
        for x in range(34):
            dx, dy = x + 0.5 - 17.0, y + 0.5 - 17.0
            d = math.hypot(dx, dy)
            if d >= 17.0:
                continue
            angle = math.degrees(math.atan2(dy, dx)) % 360.0
            if d >= 16.0 or 11.5 <= d < 12.5:
                c = col(0)
            elif d >= 12.5:
                c = col(6 if dy < -dx else 4)              # l'anneau de pierre, éclairé d'en haut à gauche
            elif d < 2.5:
                c = col(5)
            elif d < 3.5 or angle % 45.0 < 5.0 + 6.0 / max(d, 1.0):
                c = (10, 12, 24, 255)                      # plombs : huit rayons
            else:
                petal = int(angle // 45.0)
                c = glass_rose[(petal + (0 if d < 8.0 else 2)) % 4 if abs(d - 8.0) > 0.6 else 4] + (255,)
            rose.putpixel((x, y), c)
    rose.save(IMG / f"salle_rosace{suffix}.png")

    # Le sceau au sol, vu en plongée comme le tablier.
    slab = Image.new("RGBA", (30, 14), CLEAR)
    for y in range(14):
        for x in range(30):
            d = ((x + 0.5 - 15.0) / 15.0) ** 2 + ((y + 0.5 - 7.0) / 7.0) ** 2
            if d < 1.0:
                slab.putpixel((x, y), col(0 if d > 0.82 else 3 if d > 0.6 else 5))
    slab.save(IMG / f"salle_dalle{suffix}.png")
    entrance(suffix, col)


# Le flanc du bâtiment, côté pont : un plan vu en biais (perspective cavalière comme le tablier).
# Un point du flanc à la profondeur u (0 = rebord avant du tablier, D = pied de la balustrade) et à la
# hauteur h au-dessus du tablier s'affiche en (S·(D - u), H - u - h) : la profondeur monte et part vers la gauche.
# Dans l'épaisseur du mur (x vers la salle), un point s'affiche x plus à droite.
ENTRY_D, ENTRY_H = 24, 400                 # profondeur du tablier (64 px / 2,64), hauteur de l'image
ENTRY_S = 2                                # biais : un pixel de profondeur part de 2 pixels vers la gauche
ENTRY_T = 8.0                              # épaisseur de l'embrasure, jusqu'aux vantaux
ENTRY_CX, ENTRY_HALF, ENTRY_SPRING, ENTRY_R = 12.5, 8.5, 46.0, 15.0   # l'arche brisée, en (u, h)
ENTRY_MEDAL = 70.0                         # hauteur du médaillon de la clef
ENTRY_PLAYER_U = 34.0 / 2.64               # la ligne des pieds de Mentchik, en profondeur


def arch_under(u, h, a, r):
    du = abs(u - ENTRY_CX)
    if du >= a:
        return False
    if h <= ENTRY_SPRING:
        return True
    ex = du + (r - a)
    return ex * ex + (h - ENTRY_SPRING) ** 2 < r * r


def entrance(suffix, col):
    D, H, T = ENTRY_D, ENTRY_H, ENTRY_T
    a, r, ring = ENTRY_HALF, ENTRY_R, 3.0
    S = ENTRY_S
    front, back, inside = (Image.new("RGBA", (D * S, H), CLEAR) for _ in range(3))

    def face_tone(u, h):
        tone = masonry(int(u) + 40, 2000 - int(h), 3)      # le flanc est à l'ombre : un ton sous la façade
        if 0.0 < h < 14.0:                                 # soubassement
            tone = (0, 5, 4, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 0)[int(14.0 - h)]
        for top in (86.0, 130.0):                          # les deux corniches de la façade font le tour
            if top - 9.0 < h < top:
                tone = (0, 5, 4, 4, 2, 0, 1, 2, 2)[int(top - h)]
        if arch_under(u, h, a + ring + 1, r + ring + 1) and not arch_under(u, h, a, r):
            if not arch_under(u, h, a + ring, r + ring):
                tone = 0
            elif not arch_under(u, h, a + ring - 1, r + ring - 1):
                tone = 5
            elif not arch_under(u, h, a + 1, r + 1):
                tone = 0
            else:
                tone = 4                                    # claveaux et piédroits
                if h <= ENTRY_SPRING:
                    if int(h) % 7 == 6:
                        tone = 1
                else:
                    side = 1.0 if u > ENTRY_CX else -1.0
                    centre = ENTRY_CX - side * (r - a)
                    angle = math.degrees(math.atan2(h - ENTRY_SPRING, (u - centre) * side))
                    if angle % 13.0 < 2.0:
                        tone = 1
        d = math.hypot(u - ENTRY_CX, h - ENTRY_MEDAL)
        if d < 4.5:
            tone = 0 if d > 3.6 else 4
        if u < 1.0:
            tone = 5 if h >= 14.0 else tone                 # l'arête du coin, dans la lumière
        elif u > D - 1.0:
            tone = min(tone, 1)
        return tone

    for y in range(H):
        for X in range(D * S):
            u0 = D - (X + 0.5) / S
            h0 = H - (y + 0.5) - u0
            if h0 < 0.0:
                continue
            if not arch_under(u0, h0, a, r):
                (front if u0 < ENTRY_PLAYER_U else back).putpixel((X, y), col(face_tone(u0, h0)))
                continue
            # Par l'ouverture : on suit le regard dans l'épaisseur du mur (plus profond, plus bas, vers la salle).
            t, hit = 0.0, None
            while hit is None:
                t += 0.02
                u, h, x = u0 + t, h0 - t, t * S
                if x >= T:
                    hit = "door"
                elif h <= 0.0:
                    hit = "floor"
                elif not arch_under(u, h, a, r):
                    hit = "jamb"
            if hit == "floor":                             # le dallage du pont continue sous le portail
                tone = 4 if int(u) % 6 != 5 else 3
                if x >= T - 1.0:
                    tone = 2                               # le seuil, sous les vantaux
                elif x < 1.0:
                    tone = 5
                back.putpixel((X, y), col(tone))
            elif hit == "jamb":                            # le piédroit du fond : l'épaisseur du mur
                tone = 4 if int(h) % 12 != 11 else 2
                if x < 1.0:
                    tone = 5
                elif x >= T - 1.0:
                    tone = 1
                back.putpixel((X, y), col(tone))
            else:                                          # derrière les vantaux : la salle, sombre
                while h > 0.0 and u < D + 6.0:
                    t += 0.05
                    u, h, x = u0 + t, h0 - t, t * S
                tone = 2 if h <= 0.0 and x < T + 24.0 else 1 if h <= 0.0 else 0
                inside.putpixel((X, y), col(tone))
    front.save(IMG / f"salle_entree_avant{suffix}.png")
    back.save(IMG / f"salle_entree_fond{suffix}.png")
    inside.save(IMG / f"salle_entree_dedans{suffix}.png")


def rune():
    img = Image.new("RGBA", (30, 14), CLEAR)
    for y in range(14):
        for x in range(30):
            d = ((x + 0.5 - 15.0) / 15.0) ** 2 + ((y + 0.5 - 7.0) / 7.0) ** 2
            ring = 0.36 < d < 0.52
            cross = (abs(x - 15) <= 1 and 3 <= y <= 10) or (y in (6, 7) and 9 <= x <= 20)
            if ring or cross:
                img.putpixel((x, y), (255, 255, 255, 255))
    img.save(IMG / "salle_rune.png")
    seal = Image.new("RGBA", (9, 9), CLEAR)
    for i in range(1, 8):
        seal.putpixel((4, i), (255, 255, 255, 255))
        seal.putpixel((i, 4), (255, 255, 255, 255))
    for x, y in ((2, 2), (6, 2), (2, 6), (6, 6)):
        seal.putpixel((x, y), (255, 255, 255, 255))
    seal.save(IMG / "salle_sceau.png")


def door():
    out, wood, light, dark = (12, 10, 12, 255), (112, 76, 46, 255), (150, 106, 64, 255), (74, 48, 30, 255)
    iron, iron_l = (58, 60, 72, 255), (128, 132, 148, 255)
    img = Image.new("RGBA", (17, 64))
    for y in range(64):
        for x in range(17):
            c = wood
            if x % 4 == 3:
                c = dark                                   # joints des planches
            elif x % 4 == 0:
                c = light
            elif noise(x, y, 5) % 13 == 0:
                c = dark
            for strap in (9, 31, 53):
                if strap <= y <= strap + 2:
                    c = iron_l if y == strap or (y == strap + 1 and x % 4 == 2) else iron
            if 12 <= x <= 14 and 36 <= y <= 40 and not (x == 13 and 37 <= y <= 39):
                c = iron_l                                 # l'anneau
            if x in (0, 16) or y == 63:
                c = out
            img.putpixel((x, y), c)
    img.save(IMG / "salle_porte.png")


def hurt_frames():
    """Quatre images tirées de la pose d'attente : éclair blanc, recul penché, recul, il se redresse."""
    src = Image.open(ROOT / "animation" / "mench_wait" / "courir_hero_right_1.png").convert("RGBA")
    folder = ROOT / "animation" / "mench_hurt"
    folder.mkdir(exist_ok=True)
    star = (255, 236, 120, 255)

    def lean(angle, squash, shift):
        """Penche le personnage en arrière autour de ses pieds, l'écrase un peu."""
        out = Image.new("RGBA", src.size, CLEAR)
        foot_x, foot_y = 15.5, 31.0
        ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        for y in range(32):
            for x in range(32):
                dx, dy = x + 0.5 - foot_x - shift, (y + 0.5 - foot_y) / squash
                sx = foot_x + dx * ca - dy * sa
                sy = foot_y + dx * sa + dy * ca
                if 0 <= sx < 32 and 0 <= sy < 32:
                    p = src.getpixel((int(sx), int(sy)))
                    if p[3] > 0:
                        out.putpixel((x, y), p)
        return out

    def sparks(img, points):
        for x, y in points:
            for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + dx < 32 and 0 <= y + dy < 32:
                    img.putpixel((x + dx, y + dy), star)

    first = lean(6.0, 0.94, -1.0)
    for y in range(32):                                     # l'éclair : tout blanc, contour gardé
        for x in range(32):
            r, g, b, a = first.getpixel((x, y))
            if a > 0 and r + g + b > 90:
                first.putpixel((x, y), (255, 250, 240, 255))
    sparks(first, [(26, 12), (24, 20)])
    second = lean(16.0, 0.9, -2.0)
    sparks(second, [(27, 9), (22, 5)])
    third = lean(10.0, 0.95, -2.0)
    fourth = lean(4.0, 1.0, -1.0)
    for i, frame in enumerate((first, second, third, fourth)):
        frame.save(folder / f"hurt_{i + 1}.png")


if __name__ == "__main__":
    for suffix, pal in STONES.items():
        stone_set(suffix, pal)
    rune()
    door()
    hurt_frames()
    print("OK salle du boss, animation de degat")
