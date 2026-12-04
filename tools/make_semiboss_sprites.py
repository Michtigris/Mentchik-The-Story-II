"""Génère le semi-boss et le compagnon en pixel art, dans img/enemies :

  brute.png : le Gardien, grosse gargouille trapue aux poings énormes. 10 images : marche (4), élan (1), frappe (1),
              puis roulé en boule pour sa charge (4 images, un quart de tour chacune).
  brute_<sorte>.png : les quatre autres Gardiens, même carrure, autre pierre et un signe à eux :
              lanceur (pierre moussue, un bloc arraché au-dessus de la tête), cuirasse (bronze riveté, un bouclier
              de plaques quand il se protège), bondisseur (grès rouge, crête de pointes), hurleur (obsidienne
              aux fissures qui luisent).
  golem.png : le petit golem de pierre qui suit Mentchik. 6 images : marche (4), poing armé (1), coup de poing (1),
              sur trois lignes : intact, fissuré, creusé (son état, à la place d'une barre de vie).
  golem_debris.png : ses pièces une à une (GOLEM_PARTS), à leur place dans l'image, pour sa mort.

Bandes d'images de 44 x 40 pixels tournées vers la droite, comme les gargouilles (tools/make_enemy_sprites.py).
Usage : python tools/make_semiboss_sprites.py [--sheet apercu.png]
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_enemy_sprites as me  # noqa: E402  (règle la taille des images et la palette de pierre)

mb = me.mb
W, H, GROUND = me.W, me.H, me.GROUND
Part, paint = mb.Part, mb.paint
OUT_DIR = me.OUT_DIR
SAND = mb.make_ramp((50, 42, 34), (226, 208, 176))      # le golem : un grès chaud, pas la pierre grise des gargouilles
MOSS = [(58, 110, 52, 255), (96, 160, 70, 255)]
GLOW = (90, 232, 255, 255)
GLOW_CORE = (220, 252, 255, 255)


def brute(frame):
    """Le Gardien : dos voûté, épaules larges, poings qui traînent presque au sol."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    walk = frame < 4
    step = [0, 1, 0, -1][frame] if walk else 0
    bob = [0, 1, 0, 1][frame] if walk else (2 if frame == 4 else 0)
    lean = 0 if walk else (-2 if frame == 4 else 3)
    # Jambe et bras du fond, plus sombres.
    back = Part(2)
    back.bone((16 - step * 2, 28 + bob), (15 - step * 3, GROUND - 2), 6)
    back.bone((15 - step * 3, GROUND - 2), (18 - step * 3, GROUND - 1), 4)
    back_fist = (10 - step * 2 + lean, 30 + bob) if frame != 5 else (30, 24)
    back.bone((13 + lean, 17 + bob), back_fist, 5)
    back.circle(back_fist, 4)
    paint(img, back)
    me.tail(img, 9, 27 + bob, 1.0 if frame == 4 else 0.0)
    # Le torse : un bloc bombé, plus large aux épaules.
    torso = Part(3, shadow_from=24 + bob)
    torso.ellipse((19 + lean, 20 + bob), 11, 10)
    torso.ellipse((22 + lean, 15 + bob), 10, 6)
    torso.poly([(9 + lean, 12 + bob), (6 + lean, 6 + bob), (14 + lean, 10 + bob)])       # pointes du dos
    torso.poly([(13 + lean, 10 + bob), (12 + lean, 3 + bob), (19 + lean, 9 + bob)])
    paint(img, torso)
    front_leg = Part(3)
    front_leg.bone((23 + step * 2, 28 + bob), (24 + step * 3, GROUND - 2), 7)
    front_leg.bone((24 + step * 3, GROUND - 2), (28 + step * 3, GROUND - 1), 4)
    paint(img, front_leg)
    me.foot_claws(img, 26 + step * 3, GROUND)
    me.head(img, 31 + lean, 12 + bob, rx=5, ry=4, snout=7, jaw=3.0 if frame == 5 else (1.0 if frame == 4 else 0.0), tone=4, glow=frame == 4)
    # Le bras de devant et son poing.
    arm = Part(4)
    shoulder = (26 + lean, 17 + bob)
    if frame == 4:
        fist = (17, 14)                      # armé derrière la tête
    elif frame == 5:
        fist = (38, 27)                      # abattu devant lui
    else:
        fist = (29 + step * 2, 31 + bob)
    arm.bone(shoulder, fist, 6)
    arm.circle(fist, 5)
    paint(img, arm)
    px = img.load()
    for dx, dy in ((-2, -1), (0, -3), (2, -1)):          # phalanges
        x, y = round(fist[0] + dx), round(fist[1] + dy)
        if 0 <= x < W and 0 <= y < H and px[x, y][3]:
            px[x, y] = me.RAMP[6]
    return img


BALL_C = (22, GROUND - 12)       # centre de la boule : elle touche le sol
BALL_R = 12


def brute_ball(turn):
    """Le Gardien roulé en boule pour charger : dos hérissé, tête et poings rentrés.
    `turn` : nombre de quarts de tour dans le sens de la marche (vers la droite)."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    cx, cy = BALL_C
    ball = Part(3, shadow_from=cy + 5)
    ball.circle((cx, cy), BALL_R)
    for a, b, c in (((cx - 9, cy - 7), (cx - 13, cy - 13), (cx - 4, cy - 11)),     # pointes du dos, sur la carapace
                    ((cx - 2, cy - 11), (cx + 1, cy - 16), (cx + 4, cy - 11)),
                    ((cx + 7, cy - 9), (cx + 13, cy - 12), (cx + 10, cy - 5))):
        ball.poly([a, b, c])
    paint(img, ball)
    belly = Part(2)                                       # le ventre et les bras repliés, côté intérieur
    belly.ellipse((cx + 2, cy + 5), 7, 5)
    paint(img, belly)
    fist = Part(4)
    fist.circle((cx + 6, cy + 3), 4)
    paint(img, fist)
    px = img.load()
    for dx, dy in ((-2, -1), (0, -3), (2, -1)):           # phalanges
        px[cx + 6 + dx, cy + 3 + dy] = me.RAMP[6]
    px[cx - 2, cy + 5] = me.EYE                           # un œil qui luit entre les bras
    px[cx - 1, cy + 5] = me.EYE_CORE
    for x, y in ((cx - 7, cy - 1), (cx - 6, cy), (cx - 5, cy), (cx - 4, cy + 1), (cx - 9, cy + 3)):   # une fissure : on voit la boule tourner
        px[x, y] = me.RAMP[1]
    # Le quart de tour : on fait pivoter le carré qui contient la boule, au pixel près.
    box = (cx - BALL_R - 5, cy - BALL_R - 5, cx + BALL_R + 6, cy + BALL_R + 6)
    square = img.crop(box)
    for _ in range(turn % 4):
        square = square.transpose(Image.Transpose.ROTATE_270)      # 90° dans le sens des aiguilles d'une montre
    out = Image.new("RGBA", (W, H), mb.CLEAR)
    out.paste(square, box[:2])
    return out


GOLEM_PARTS = ["back", "body", "head", "front_leg", "arm"]     # golem_debris.png, dans cet ordre


def golem(frame, damage=0, only=None):
    """Le golem : un gros caillou sur deux pattes courtes, deux poings ronds, deux yeux qui luisent.

    damage : 0 intact, 1 petites fissures, 2 creux et éclats manquants (golem.png : une ligne par état).
    only : ne peindre que cette pièce (GOLEM_PARTS), pour les débris de sa mort ; la tête est alors détachée du corps.
    """
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    walk = frame < 4
    step = [0, 1, 0, -1][frame] if walk else 0
    bob = [0, 1, 0, 1][frame] if walk else 0
    lean = 0 if walk else (-1 if frame == 4 else 2)

    def o(x, y):
        return (x + lean, y + bob)

    back = Part(2, ramp=SAND)
    back.bone((18 - step, 31), (18 - step * 2, GROUND - 1), 5)
    back_fist = (14 - step + lean, 29 + bob)
    back.bone((15 + lean, 23 + bob), back_fist, 4)
    back.circle(back_fist, 3)
    body = Part(4, shadow_from=27 + bob, ramp=SAND)
    body.ellipse((22 + lean, 25 + bob), 9, 8)
    head = Part(4, shadow_from=27 + bob, ramp=SAND) if only is not None else body
    head.poly([o(15, 20), o(18, 14), o(27, 13), o(31, 19), o(30, 24), o(15, 24)])   # la tête : un bloc taillé
    for x, y in ((17, 17), (18, 16), (20, 14), (21, 14), (16, 20)):      # mousse sur l'épaule
        head.px(x + lean, y + bob, MOSS[(x + y) % 2])
    for a, b in (((20, 27), (23, 30)), ((23, 30), (22, 32))):            # une fissure
        body.line_px(o(*a), o(*b), SAND[1])
    if damage >= 1:                                                      # de petites fissures
        for part, line in ((head, [(18, 14), (20, 17), (19, 19), (20, 21)]), (body, [(13, 25), (15, 26), (17, 29)]),
                           (body, [(30, 24), (30, 27), (28, 30), (28, 32)])):
            for a, b in zip(line, line[1:]):
                part.line_px(o(*a), o(*b), SAND[0])
    if damage >= 2:                                                      # des creux, des éclats manquants
        cx, cy = o(29, 13)
        head.d.ellipse([cx - 4, cy - 3, cx + 3, cy + 4], fill=0)        # un coin de la tête arraché
        cx, cy = o(13, 29)
        body.d.ellipse([cx - 3, cy - 3, cx + 2, cy + 3], fill=0)        # un éclat du flanc
        cx, cy = o(22, 33)
        body.d.ellipse([cx - 3, cy - 2, cx + 3, cy + 2], fill=0)        # et un du ventre
        pits = ((body, [(x, y) for x in range(19, 23) for y in range(27, 30)] + [(23, 28)]),
                (head, [(x, y) for x in range(21, 24) for y in range(20, 22)] + [(22, 19)]),
                (head, [(17, 21), (18, 21), (17, 22)]))
        for part, pit in pits:
            for x, y in pit:                                             # un creux : le fond dans l'ombre, le bord du bas éclairé
                part.px(*o(x, y), SAND[0] if (x, y - 1) in pit else SAND[1])
            for x, y in pit:
                if (x, y + 1) not in pit:
                    part.px(*o(x, y + 1), SAND[6])
        for a, b in (((24, 22), (27, 25)), ((15, 25), (14, 22))):
            body.line_px(o(*a), o(*b), SAND[0])
    for x in (25, 28):                                                   # les yeux
        dim = damage >= 2 and x == 28
        head.px(x + lean, 18 + bob, GLOW if frame != 5 and not dim else (SAND[2] if dim else GLOW_CORE))
        head.px(x + lean, 19 + bob, SAND[1] if dim else GLOW)
    front_leg = Part(3, ramp=SAND)
    front_leg.bone((26 + step, 31), (26 + step * 2, GROUND - 1), 5)
    arm = Part(5, ramp=SAND)
    shoulder = (28 + lean, 24 + bob)
    if frame == 4:
        fist = (22, 21)
    elif frame == 5:
        fist = (38, 24)
    else:
        fist = (30 + step, 30 + bob)
    arm.bone(shoulder, fist, 4)
    arm.circle(fist, 3.5)
    parts = {"back": back, "body": body, "head": head, "front_leg": front_leg, "arm": arm}
    for name in GOLEM_PARTS:
        if (only is None and not (name == "head" and head is body)) or only == name:
            paint(img, parts[name])
    return img


def golem_sheet():
    """golem.png : 6 images par ligne, une ligne par état (intact, fissuré, creusé)."""
    out = Image.new("RGBA", (W * 6, H * 3), mb.CLEAR)
    for damage in range(3):
        out.paste(strip(lambda i: golem(i, damage), 6), (0, H * damage))
    return out


# Les cinq Gardiens : leur pierre (du plus sombre au plus clair) ; « roulant » garde le nom de fichier brute.png.
VARIANTS = {
    "roulant": None,
    "lanceur": mb.make_ramp((20, 28, 20), (156, 176, 128)),
    "cuirasse": mb.make_ramp((30, 20, 14), (226, 176, 104)),
    "bondisseur": mb.make_ramp((40, 16, 14), (228, 146, 112)),
    "hurleur": mb.make_ramp((16, 10, 28), (150, 124, 196)),
}
EMBER = (255, 90, 200, 255)          # les fissures du hurleur
EMBER_CORE = (255, 200, 245, 255)


def _set(px, x, y, color, only_body=True):
    if 0 <= x < W and 0 <= y < H and (px[x, y][3] or not only_body):
        px[x, y] = color


def decorate(kind, frame, img):
    """Le signe de chaque Gardien, posé sur l'image de la carrure commune."""
    px = img.load()
    ball = frame >= 6
    if kind == "lanceur":
        if not ball:
            for x, y in ((12, 9), (13, 9), (15, 8), (16, 8), (10, 13), (11, 12), (24, 9), (25, 9)):      # mousse
                _set(px, x, y, MOSS[(x + y) % 2])
        if frame == 4:                    # un bloc du pont arraché, tenu au-dessus de la tête
            rock = Part(4, ramp=SAND)
            rock.circle((15, 6), 5)
            paint(img, rock)
            _set(px, 13, 5, SAND[1])
            _set(px, 14, 6, SAND[1])
    elif kind == "cuirasse":
        if not ball:
            for y in (14, 19, 24):        # bandes de plaques rivetées sur le torse
                for x in range(10, 32):
                    if px[x, y][3] and px[x, y] != mb.OUT:
                        px[x, y] = me.RAMP[1]
                for x in range(12, 30, 5):
                    _set(px, x, y + 1, me.RAMP[6])
        if frame == 4:                    # il se protège : un bouclier de plaques devant lui
            shield = Part(5)
            shield.poly([(29, 8), (37, 10), (37, 30), (29, 33)])
            paint(img, shield)
            for y in (12, 18, 24, 30):
                _set(px, 33, y, me.RAMP[6])
            for y in range(10, 31):
                _set(px, 30, y, me.RAMP[6])
    elif kind == "bondisseur":
        if not ball:                      # une crête de hautes pointes sur le dos, collée à la carrure
            bob = [0, 1, 0, 1][frame] if frame < 4 else (2 if frame == 4 else 0)
            lean = 0 if frame < 4 else (-2 if frame == 4 else 3)
            crest = Part(5)
            for base, tip in ((15, (15, 1)), (20, (21, 0)), (25, (27, 3))):
                crest.poly([(base - 2 + lean, 11 + bob), (tip[0] + lean, tip[1] + bob), (base + 2 + lean, 10 + bob)])
            paint(img, crest)
    elif kind == "hurleur":
        cracks = [(14, 18), (15, 19), (15, 20), (16, 21), (20, 14), (21, 15), (21, 16), (11, 23), (12, 24)]
        for i, (x, y) in enumerate(cracks):
            if 0 <= x < W and 0 <= y < H and px[x, y][3] and px[x, y] != mb.OUT:
                px[x, y] = EMBER_CORE if i % 4 == 0 else EMBER
    return img


def variant_strip(kind):
    ramp = VARIANTS[kind]
    old_mb, old_me = mb.RAMP, me.RAMP
    if ramp is not None:
        mb.RAMP, me.RAMP = ramp, ramp
    try:
        return strip(lambda i: decorate(kind, i, brute(i) if i < 6 else brute_ball(i - 6)), 10)
    finally:
        mb.RAMP, me.RAMP = old_mb, old_me


def strip(draw, count):
    out = Image.new("RGBA", (W * count, H), mb.CLEAR)
    for i in range(count):
        out.paste(draw(i), (W * i, 0))
    return out


def main():
    sheets = {("brute" if kind == "roulant" else "brute_" + kind): variant_strip(kind) for kind in VARIANTS}
    sheets["golem"] = golem_sheet()
    sheets["golem_debris"] = strip(lambda i: golem(0, 2, GOLEM_PARTS[i]), len(GOLEM_PARTS))
    for name, image in sheets.items():
        image.save(OUT_DIR / f"{name}.png")
        print("ecrit", OUT_DIR / f"{name}.png")
    if "--sheet" in sys.argv:
        path = sys.argv[sys.argv.index("--sheet") + 1]
        preview = Image.new("RGBA", (W * 10, H * len(sheets)), (96, 112, 124, 255))
        for row, image in enumerate(sheets.values()):
            preview.alpha_composite(image, (0, row * H))
        preview.resize((W * 10 * 4, H * len(sheets) * 4), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
