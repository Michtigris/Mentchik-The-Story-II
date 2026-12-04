"""Génère les trois petites gargouilles ennemies en pixel art : img/enemies/<type>.png

  flyer   (volante)  : ailes déployées qui battent, pattes repliées, elle flotte au-dessus du sol
  jumper  (sauteuse) : ailes repliées dans le dos, pattes fines et nerveuses ; accroupie, saut, chute
  shooter (tireuse)  : grosse tête, large gueule qui s'ouvre et rougeoie quand elle tire

Chaque fichier est une bande d'images de 44 x 40 pixels (4, ou 6 pour la tireuse), tournées vers la droite.
Même méthode de dessin que les boss (tools/make_boss_sprites.py) : pièces, contour, ombrage.
Usage : python tools/make_enemy_sprites.py [--sheet apercu.png]
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_boss_sprites as mb  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "enemies"
W, H = 44, 40
GROUND = 37                      # y du sol dans l'image
mb.W, mb.H = W, H
mb.RAMP = mb.make_ramp((24, 24, 30), (178, 174, 188))
RAMP = mb.RAMP
EYE = (255, 40, 40, 255)
EYE_CORE = (255, 190, 170, 255)
FIRE = [(214, 70, 24, 255), (255, 140, 40, 255), (255, 220, 120, 255)]
Part, paint, limb, wing = mb.Part, mb.paint, mb.limb, mb.wing


def eyes(img, x, y, bright=False):
    px = img.load()
    for dx in (0, 1):
        px[x + dx, y] = EYE_CORE if bright and dx == 1 else EYE
    px[x + 1, y] = EYE_CORE
    for dx in (-1, 0, 1, 2):
        px[x + dx, y - 1] = mb.OUT              # arcade sourcilière


def head(img, hx, hy, rx=5, ry=4, snout=7, jaw=0.0, tone=4, glow=False):
    part = Part(tone, shadow_from=round(hy + 2))
    part.ellipse((hx, hy), rx, ry)
    part.poly([(hx + 1, hy - 2), (hx + snout, hy), (hx + snout, hy + 2), (hx + 1, hy + ry - 1)])
    part.poly([(hx - 3, hy - ry + 1), (hx - 6, hy - ry - 5), (hx, hy - ry)])            # oreille / corne arrière
    part.poly([(hx + 1, hy - ry + 1), (hx + 1, hy - ry - 5), (hx + 4, hy - ry + 1)])    # corne avant
    paint(img, part)
    lower = Part(tone - 1)
    lower.poly([(hx - 1, hy + ry - 1 + jaw * 0.4), (hx + snout - 1, hy + 2 + jaw), (hx + snout - 2, hy + 4 + jaw), (hx - 1, hy + ry + 1 + jaw * 0.6)])
    paint(img, lower)
    if jaw >= 2:
        d = ImageDraw.Draw(img)
        d.polygon([(hx + 1, hy + ry - 1), (hx + snout - 1, hy + 2), (hx + snout - 2, hy + 1 + jaw), (hx + 1, hy + ry - 2 + jaw * 0.6)], fill=mb.MOUTH)
        if glow:                                 # la gueule rougeoie : le tir arrive
            d.ellipse([hx + 2, hy + 2, hx + snout - 3, hy + jaw], fill=FIRE[1])
            d.point((hx + 3, hy + 3), fill=FIRE[2])
        px = img.load()
        px[hx + snout - 2, hy + 2] = RAMP[6]     # crocs
        px[hx + snout - 4, hy + 2] = RAMP[6]
    eyes(img, hx + 1, hy - 1, glow)


def tail(img, x, y, lift=0.0):
    part = Part(1)
    part.bone((x, y), (x - 5, y + 2 - lift), 3)
    part.bone((x - 5, y + 2 - lift), (x - 9, y - 1 - lift * 1.5), 2)
    paint(img, part)


def foot_claws(img, x, y):
    px = img.load()
    for dx in (1, 3):
        if 0 <= x + dx < W and 0 <= y < H:
            px[x + dx, y] = RAMP[6]


def flyer(frame):
    """Volante : une vraie gargouille sculptée en plein vol. Poitrail bombé, taille marquée, cou,
    bras griffus tendus vers l'avant, pattes qui traînent, grandes ailes qui battent."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    angle, bob = [(168, 0), (128, 1), (86, 2), (128, 1)][frame]
    cx, cy = 21, 19 + bob                                                    # le poitrail
    paint(img, wing(1, (cx - 3, cy - 3), angle + 12, 22, 0.52))            # aile arrière
    tail(img, cx - 9, cy + 6, 1.5 - bob)
    for hip, tone, a1 in (((cx - 7, cy + 6), 1, -34), ((cx - 5, cy + 7), 3, -18)):   # pattes traînantes, genoux pliés
        leg, knee, end = limb(tone, hip, a1, 6, -64, 6, 4, 3)
        leg.poly([(end[0] - 3, end[1] - 1), (end[0] + 1, end[1] - 2), (end[0] + 2, end[1] + 2), (end[0] - 3, end[1] + 2)])
        paint(img, leg)
        foot_claws(img, round(end[0]) - 4, round(end[1]) + 2)
    arm_b, _, _ = limb(1, (cx + 2, cy), 52, 5, 34, 5, 3, 2)                # bras arrière
    paint(img, arm_b)
    belly = Part(2, shadow_from=cy + 5)                                     # ventre creusé, plus étroit
    belly.ellipse((cx - 5, cy + 4), 5, 3)
    paint(img, belly)
    chest = Part(4, shadow_from=cy + 2)                                     # poitrail bombé
    chest.ellipse((cx, cy), 5, 5)
    paint(img, chest)
    neck = Part(3)
    neck.bone((cx + 3, cy - 3), (cx + 7, cy - 7), 4)
    paint(img, neck)
    head(img, cx + 10, cy - 9, rx=4, ry=4, snout=6)
    arm_f, elbow, hand = limb(4, (cx + 3, cy + 1), 62, 6, 30, 6, 4, 3)     # bras avant tendu, griffes
    paint(img, arm_f)
    px = img.load()
    for dx, dy in ((1, 0), (2, 1), (1, 2)):
        x, y = round(hand[0]) + dx, round(hand[1]) + dy - 1
        if 0 <= x < W and 0 <= y < H:
            px[x, y] = RAMP[6]
    # ciselures : pectoral, côtes, arête du dos
    for x, y in ((cx - 1, cy + 2), (cx, cy + 3), (cx + 1, cy + 3), (cx - 4, cy + 3), (cx - 6, cy + 4), (cx - 8, cy + 5)):
        px[x, y] = RAMP[1]
    for x, y in ((cx - 2, cy - 3), (cx - 1, cy - 4), (cx + 1, cy - 4)):
        px[x, y] = RAMP[6]
    front = wing(2, (cx - 2, cy - 4), angle, 24, 0.56)                      # aile avant
    paint(img, front)
    d = ImageDraw.Draw(img)
    for root, tip in front.bones:
        d.line([root, tip], fill=RAMP[4], width=1)
    return img


def jumper(frame):
    """Sauteuse : ailes repliées dans le dos, pattes fines et nerveuses."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    # (hauteur du corps, cuisse, tibia, bras, ailes entrouvertes, queue)
    lift, thigh, shin, arm, open_wing, tail_lift = [
        (0, 62, -118, 20, False, 0.0),      # accroupie
        (1, 68, -126, 24, False, 0.5),      # accroupie, un peu plus bas
        (-7, 12, -8, -60, False, 3.0),      # saut : pattes tendues, bras levés
        (-3, 50, -70, -20, True, -2.0),     # chute : pattes ramenées, ailes entrouvertes
    ][frame]
    feet_y = GROUND if frame < 2 else GROUND - 2
    cx, cy = 18, 24 + lift
    if open_wing:
        paint(img, wing(1, (cx - 3, cy - 5), 150, 16, 0.42))
    tail(img, cx - 5, cy + 3, tail_lift)
    # Pattes fines et nerveuses : cuisse effilée, tibia mince, pied court (plus de gros jambonneaux).
    back_leg, knee_b, end_b = limb(1, (cx - 1, cy + 3), thigh, 7, shin, 8, 3, 2)
    back_leg.poly([(end_b[0] - 1, end_b[1] - 1), (end_b[0] + 4, end_b[1]), (end_b[0] + 4, end_b[1] + 2), (end_b[0] - 1, end_b[1] + 2)])
    paint(img, back_leg)
    arm_b, _, _ = limb(2, (cx + 3, cy - 3), arm - 12, 5, 30, 4, 3, 3)
    paint(img, arm_b)
    body = Part(3, shadow_from=cy + 3)
    body.ellipse((cx, cy), 7, 7)
    body.ellipse((cx + 2, cy - 4), 6, 5)
    paint(img, body)
    folded = Part(2)                                                        # ailes repliées : deux lames le long du dos
    if not open_wing:
        folded.poly([(cx - 4, cy - 8), (cx - 9, cy + 6), (cx - 5, cy + 4), (cx - 2, cy - 5)])
        folded.poly([(cx - 2, cy - 9), (cx - 6, cy + 2), (cx - 3, cy + 1)])
        paint(img, folded)
    head(img, cx + 8, cy - 8)
    front_leg, knee_f, end_f = limb(4, (cx + 2, cy + 4), thigh, 8, shin, 9, 4, 2)   # patte avant, fine
    front_leg.poly([(end_f[0] - 1, end_f[1] - 1), (end_f[0] + 5, end_f[1]), (end_f[0] + 5, end_f[1] + 2), (end_f[0] - 1, end_f[1] + 2)])
    paint(img, front_leg)
    foot_claws(img, round(end_f[0]) + 2, round(end_f[1]) + 2)
    arm_f, _, hand = limb(4, (cx + 5, cy - 2), arm, 5, 30, 4, 4, 3)
    paint(img, arm_f)
    # On recale l'image pour que les pieds touchent le sol (ou flottent un peu en l'air).
    box = img.getbbox()
    moved = Image.new("RGBA", (W, H), mb.CLEAR)
    moved.paste(img, (0, feet_y + 1 - box[3]))
    return moved


def shooter(frame):
    """Tireuse : grosse tête, large gueule. Images 0 à 3 : marche (grandes enjambées, le corps
    monte et descend, la queue et les bras balancent). Images 4 et 5 : la gueule s'ouvre pour tirer."""
    img = Image.new("RGBA", (W, H), mb.CLEAR)
    # (patte avant, patte arrière, pied avant levé, pied arrière levé, corps, bras, queue)
    front, back, lift_f, lift_b, bob, arm, tail_lift = [
        (44, -40, 0, 0, 2, -40, 0.0),       # contact : patte avant loin devant, corps bas
        (4, 22, 0, 6, 0, -8, 2.0),          # passage : la patte arrière se lève et revient, corps haut
        (-40, 44, 0, 0, 2, 40, 4.0),        # contact : patte arrière loin devant, corps bas
        (22, 4, 6, 0, 0, 8, 2.0),           # passage : la patte avant se lève et revient, corps haut
        (14, -12, 0, 0, 0, 0, 1.0),         # campée : la gueule s'entrouvre
        (18, -16, 0, 0, 1, -20, 2.5),       # tir : gueule grande ouverte, recul
    ][frame]
    jaw, glow, recoil = {4: (3.0, False, -1), 5: (6.0, True, -3)}.get(frame, (0.0, False, 0))
    cx, cy = 17 + recoil, 20 + bob
    paint(img, wing(1, (cx - 3, cy - 4), 118 - bob * 6, 20, 0.36))
    tail(img, cx - 6, cy + 3, tail_lift)
    for hip_x, tone, swing, lift in ((cx - 4, 0, back, lift_b), (cx + 3, 4, front, lift_f)):
        bend = -80 if lift else -swing * 0.5
        leg, knee, end = limb(tone, (hip_x, cy + 4), swing, 7, bend, 7 - lift * 0.5, 5, 3)
        foot_y = GROUND - lift
        leg.poly([(end[0] - 2, foot_y - 2), (end[0] + 6, foot_y - 1), (end[0] + 6, foot_y), (end[0] - 2, foot_y)])
        paint(img, leg)
        foot_claws(img, round(end[0]) + 2, foot_y)
    body = Part(3, shadow_from=cy + 3)
    body.ellipse((cx, cy), 8, 6)
    body.ellipse((cx + 3, cy - 3), 6, 5)
    paint(img, body)
    paint(img, wing(2, (cx - 2, cy - 5), 108 - bob * 6, 22, 0.4))
    arm_part, _, _ = limb(4, (cx + 4, cy + 1), arm, 4, 40, 3, 3, 2)          # petit bras qui balance
    paint(img, arm_part)
    head(img, cx + 9, cy - 7, rx=7, ry=6, snout=10, jaw=jaw, glow=glow)
    return img


FRAMES = {"flyer": 4, "jumper": 4, "shooter": 6}
KINDS = {"flyer": flyer, "jumper": jumper, "shooter": shooter}


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    rows = []
    for name, draw in KINDS.items():
        sheet = Image.new("RGBA", (W * FRAMES[name], H), mb.CLEAR)
        for i in range(FRAMES[name]):
            sheet.paste(draw(i), (i * W, 0))
        sheet.save(OUT_DIR / f"{name}.png")
        rows.append(sheet)
    # Ombre au sol de la gargouille volante.
    shadow = Image.new("RGBA", (16, 4), mb.CLEAR)
    d = ImageDraw.Draw(shadow)
    d.ellipse([0, 0, 15, 3], fill=(10, 10, 14, 110))
    shadow.save(OUT_DIR / "shadow.png")
    print("OK", len(KINDS), "gargouilles")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        sheet = Image.new("RGBA", (W * 6, H * len(rows)), (150, 160, 170, 255))
        for i, s in enumerate(rows):
            sheet.alpha_composite(s, (0, i * H))
        sheet.resize((sheet.width * 5, sheet.height * 5), Image.NEAREST).save(target)


if __name__ == "__main__":
    main()
