"""Génère le semi-boss et le compagnon en pixel art, dans img/enemies :

  brute.png : le Gardien, grosse gargouille trapue aux poings énormes. 6 images : marche (4), élan (1), frappe (1).
  golem.png : le petit golem de pierre qui suit Mentchik. 6 images : marche (4), poing armé (1), coup de poing (1).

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


def golem(frame):
    """Le golem : un gros caillou sur deux pattes courtes, deux poings ronds, deux yeux qui luisent."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    walk = frame < 4
    step = [0, 1, 0, -1][frame] if walk else 0
    bob = [0, 1, 0, 1][frame] if walk else 0
    lean = 0 if walk else (-1 if frame == 4 else 2)
    back = Part(2, ramp=SAND)
    back.bone((18 - step, 31), (18 - step * 2, GROUND - 1), 5)
    back_fist = (14 - step + lean, 29 + bob)
    back.bone((15 + lean, 23 + bob), back_fist, 4)
    back.circle(back_fist, 3)
    paint(img, back)
    body = Part(4, shadow_from=27 + bob, ramp=SAND)
    body.ellipse((22 + lean, 25 + bob), 9, 8)
    body.poly([(15 + lean, 20 + bob), (18 + lean, 14 + bob), (27 + lean, 13 + bob), (31 + lean, 19 + bob), (30 + lean, 24 + bob), (15 + lean, 24 + bob)])   # la tête : un bloc taillé
    for x, y in ((17, 17), (18, 16), (20, 14), (21, 14), (16, 20)):      # mousse sur l'épaule
        body.px(x + lean, y + bob, MOSS[(x + y) % 2])
    for a, b in (((20, 27), (23, 30)), ((23, 30), (22, 32))):            # une fissure
        body.line_px((a[0] + lean, a[1] + bob), (b[0] + lean, b[1] + bob), SAND[1])
    for x in (25, 28):                                                   # les yeux
        body.px(x + lean, 18 + bob, GLOW if frame != 5 else GLOW_CORE)
        body.px(x + lean, 19 + bob, GLOW)
    paint(img, body)
    front_leg = Part(3, ramp=SAND)
    front_leg.bone((26 + step, 31), (26 + step * 2, GROUND - 1), 5)
    paint(img, front_leg)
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
    paint(img, arm)
    return img


def strip(draw, count):
    out = Image.new("RGBA", (W * count, H), mb.CLEAR)
    for i in range(count):
        out.paste(draw(i), (W * i, 0))
    return out


def main():
    sheets = {"brute": strip(brute, 6), "golem": strip(golem, 6)}
    for name, image in sheets.items():
        image.save(OUT_DIR / f"{name}.png")
        print("ecrit", OUT_DIR / f"{name}.png")
    if "--sheet" in sys.argv:
        path = sys.argv[sys.argv.index("--sheet") + 1]
        preview = Image.new("RGBA", (W * 6, H * 2), (96, 112, 124, 255))
        for row, image in enumerate(sheets.values()):
            preview.alpha_composite(image, (0, row * H))
        preview.resize((W * 6 * 5, H * 2 * 5), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
