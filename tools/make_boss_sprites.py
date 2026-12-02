"""Génère les animations du Colosse Gargouille (boss du monde 1) en pixel art.

Le boss est un pantin : torse, tête, bras, jambes, ailes, queue. Chaque image
d'animation est une pose (angles des membres), dessinée en pixels sans lissage,
avec contour noir et ombrage par pièce (lumière en haut à gauche).

Sortie : img/colosse/<animation>.png (bande horizontale d'images 128 x 104)
         scripts/enemies/ColossusAnims.gd (nombre d'images, vitesse, boucle)
Usage : python tools/make_boss_sprites.py [--sheet apercu.png]
"""
import json
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "colosse"
W, H = 128, 104
OX, OY = 60, 100        # point au sol entre les pieds

# Palette : ardoise froide (se détache du pont beige), lueur orange.
OUT = (16, 16, 22, 255)
RAMP = [
    (30, 32, 44, 255),
    (48, 52, 70, 255),
    (72, 78, 100, 255),
    (104, 112, 134, 255),
    (146, 154, 172, 255),
    (196, 202, 214, 255),
    (232, 236, 242, 255),
]
GLOW = (255, 140, 40, 255)
GLOW_CORE = (255, 236, 150, 255)
GLOW_DIM = (150, 70, 40, 255)
MOUTH = (60, 20, 24, 255)
CRACKS = [RAMP[0]]          # couleurs des fissures (version furieuse : lave)
FURY = False
CLEAR = (0, 0, 0, 0)

BASE = dict(
    y=0.0,            # tassement du corps (px vers le bas)
    lean=0.0,         # penché vers l'avant (px de décalage du haut du torse)
    head=(0.0, 0.0),  # décalage de la tête
    jaw=0.0,          # gueule ouverte (px)
    arm_f=(18, 28),   # bras avant : angle d'épaule, angle de coude (0 = vers le bas, + = vers l'avant)
    arm_b=(-8, 16),
    leg_f=(14, -14),  # jambe avant : hanche, genou
    leg_b=(-16, 10),
    foot_f=0.0,       # pied levé (px)
    foot_b=0.0,
    wing=112.0,       # angle du premier os de l'aile (0 = bas, 90 = arrière, 180 = haut)
    spread=22.0,      # écart entre les os de l'aile
    wing_len=1.0,
    tail=0.0,
    eyes=1,           # 0 éteints, 1 allumés, 2 très vifs
    core=1,           # rune de la poitrine : 0 éteinte, 1 normale, 2 vive
    rot=0.0,          # rotation de tout le corps (mort)
    drop=0.0,         # décalage vertical de tout le corps
)


def pose(**kw):
    p = dict(BASE)
    p.update(kw)
    return p


def lerp(a, b, t):
    if isinstance(a, tuple):
        return tuple(lerp(x, y, t) for x, y in zip(a, b))
    if isinstance(a, int) and isinstance(b, int) and not isinstance(a, bool):
        return a if t < 0.5 else b
    return a + (b - a) * t


def mix(p, q, t):
    return {k: lerp(p[k], q[k], t) for k in p}


def direction(angle_deg):
    a = math.radians(angle_deg)
    return math.sin(a), math.cos(a)   # 0 = bas, + = avant (droite)


class Part:
    def __init__(self, tone, shadow_from=None):
        self.shadow_from = shadow_from   # y à partir duquel la pièce est dans l'ombre
        self.mask = Image.new("1", (W, H), 0)
        self.d = ImageDraw.Draw(self.mask)
        self.tone = tone
        self.extra = []   # (x, y, couleur) posés après l'ombrage

    def circle(self, c, r):
        self.d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=1)

    def ellipse(self, c, rx, ry):
        self.d.ellipse([c[0] - rx, c[1] - ry, c[0] + rx, c[1] + ry], fill=1)

    def poly(self, pts):
        self.d.polygon([(round(x), round(y)) for x, y in pts], fill=1)

    def bone(self, a, b, width):
        self.d.line([a, b], fill=1, width=width)
        self.circle(a, width / 2 - 0.5)
        self.circle(b, width / 2 - 0.5)

    def px(self, x, y, color):
        self.extra.append((round(x), round(y), color))


def paint(img, part):
    """Contour noir autour de la pièce, puis remplissage ombré (lumière en haut à gauche)."""
    m = part.mask.load()
    px = img.load()

    def inside(x, y):
        return 0 <= x < W and 0 <= y < H and m[x, y]

    for y in range(H):
        for x in range(W):
            if not m[x, y] and (inside(x - 1, y) or inside(x + 1, y) or inside(x, y - 1) or inside(x, y + 1)):
                px[x, y] = OUT
    for y in range(H):
        for x in range(W):
            if not m[x, y]:
                continue
            tone = part.tone
            if not inside(x, y - 1) or (not inside(x - 1, y) and inside(x, y + 1) and not inside(x - 1, y - 1)):
                tone += 1                      # arête éclairée
            elif not inside(x, y + 1) or not inside(x + 1, y):
                tone -= 1                      # dessous / côté à l'ombre
            elif not inside(x, y - 2) and inside(x, y + 3):
                tone += 0 if (x + y) % 2 else 1   # dégradé tramé sous l'arête
            elif not inside(x, y + 2) or not inside(x + 2, y):
                tone -= 1
            if part.shadow_from is not None and y >= part.shadow_from and inside(x, y - 1):
                tone -= 1 if (y > part.shadow_from or (x + y) % 2 == 0) else 0
            px[x, y] = RAMP[max(0, min(len(RAMP) - 1, tone))]
    for x, y, color in part.extra:
        if 0 <= x < W and 0 <= y < H:
            px[x, y] = color


def limb(tone, origin, a1, l1, a2, l2, w1, w2):
    """Membre en deux segments. Renvoie (pièce, coude, extrémité)."""
    part = Part(tone)
    d1 = direction(a1)
    elbow = (origin[0] + d1[0] * l1, origin[1] + d1[1] * l1)
    d2 = direction(a1 + a2)
    end = (elbow[0] + d2[0] * l2, elbow[1] + d2[1] * l2)
    part.bone(origin, elbow, w1)
    part.bone(elbow, end, w2)
    return part, elbow, end


def wing(tone, root, angle, spread, scale):
    part = Part(tone)
    lengths = [30 * scale, 34 * scale, 27 * scale, 18 * scale]
    tips = []
    for i, length in enumerate(lengths):
        d = direction(-(angle + i * spread))      # vers l'arrière
        tips.append((root[0] + d[0] * length, root[1] + d[1] * length))
    pts = [root]
    for i, tip in enumerate(tips):
        pts.append(tip)
        if i < len(tips) - 1:                     # creux entre deux os (aile de chauve-souris)
            nxt = tips[i + 1]
            mid = ((tip[0] + nxt[0]) / 2, (tip[1] + nxt[1]) / 2)
            pts.append((mid[0] + (root[0] - mid[0]) * 0.16, mid[1] + (root[1] - mid[1]) * 0.16))
    part.poly(pts)
    for tip in tips:                              # os
        part.d.line([root, tip], fill=1, width=2)
    part.bones = [(root, tip) for tip in tips]
    return part


def render(p):
    img = Image.new("RGBA", (W, H), CLEAR)
    y0 = OY + p["y"] + p["drop"]
    hip = (OX - 3, y0 - 17)
    chest = (OX + 1 + p["lean"], y0 - 34)
    shoulder_f = (chest[0] + 5, chest[1] - 3)
    shoulder_b = (chest[0] - 3, chest[1] - 4)
    head_c = (chest[0] + 12 + p["head"][0], chest[1] - 11 + p["head"][1])
    wing_root = (chest[0] - 9, chest[1] - 5)

    # --- queue
    tail = Part(1)
    t0 = (hip[0] - 7, hip[1] + 2)
    t1 = (t0[0] - 9, t0[1] + 5 - p["tail"])
    t2 = (t1[0] - 7, t1[1] - 5 - p["tail"] * 1.5)
    tail.bone(t0, t1, 5)
    tail.bone(t1, t2, 3)
    tail.poly([(t2[0] - 1, t2[1] - 4), (t2[0] + 3, t2[1]), (t2[0] - 4, t2[1] + 1)])
    paint(img, tail)

    # --- aile arrière, bras arrière, jambe arrière
    wb = wing(1, (wing_root[0] + 4, wing_root[1] + 1), p["wing"] + 10, p["spread"] * 0.9, p["wing_len"] * 0.92)
    paint(img, wb)
    leg_b, knee_b, ankle_b = limb(1, (hip[0] - 2, hip[1]), p["leg_b"][0], 9, p["leg_b"][1], 8, 10, 8)
    ankle_b = (ankle_b[0], min(ankle_b[1], y0 - 3) - p["foot_b"])
    leg_b.poly([(ankle_b[0] - 4, y0 - 4 - p["foot_b"]), (ankle_b[0] + 7, y0 - 3 - p["foot_b"]), (ankle_b[0] + 8, y0 - p["foot_b"]), (ankle_b[0] - 4, y0 - p["foot_b"])])
    paint(img, leg_b)
    arm_b, elbow_b, hand_b = limb(2, shoulder_b, p["arm_b"][0], 13, p["arm_b"][1], 12, 9, 10)
    arm_b.circle(hand_b, 6)
    paint(img, arm_b)

    # --- torse (bosse du dos, poitrine, bassin)
    torso = Part(3, shadow_from=round(chest[1] + 4))
    torso.ellipse((chest[0] - 5, chest[1] - 4), 13, 10)      # dos voûté
    torso.ellipse(chest, 14, 12)
    torso.ellipse(((chest[0] + hip[0]) / 2, (chest[1] + hip[1]) / 2 + 1), 11, 10)
    torso.ellipse((hip[0], hip[1]), 10, 8)
    # fissures de la pierre
    cracks = [(-6, -4), (-5, -3), (-5, -2), (-4, -1), (-7, 6), (-6, 7), (-6, 8), (2, 10), (3, 11)]
    if FURY:                                          # la pierre se fend : la lave apparaît
        cracks += [(-3, 0), (-2, 1), (-8, 2), (-9, 3), (-9, 4), (-5, 9), (-4, 10), (0, 7), (1, 8), (1, 9), (-10, -6), (-9, -5), (-3, 13), (-2, 14)]
    for i, (dx, dy) in enumerate(cracks):
        torso.px(chest[0] + dx, chest[1] + dy, CRACKS[i % len(CRACKS)])
    paint(img, torso)

    # --- tête : crâne, museau, mâchoire, cornes, yeux
    head = Part(4, shadow_from=round(head_c[1] + 3))
    hx, hy = head_c
    head.ellipse((hx, hy), 8, 7)
    head.poly([(hx + 2, hy - 4), (hx + 12, hy - 1), (hx + 12, hy + 3), (hx + 2, hy + 4)])     # museau
    head.poly([(hx - 5, hy - 4), (hx - 13, hy - 15), (hx - 1, hy - 7)])                         # corne arrière
    head.poly([(hx + 1, hy - 6), (hx - 2, hy - 17), (hx + 5, hy - 6)])                          # corne avant
    head.poly([(hx - 7, hy + 1), (hx - 12, hy - 1), (hx - 7, hy - 3)])                          # oreille
    paint(img, head)
    jaw = Part(3)
    j = p["jaw"]
    jaw.poly([(hx - 1, hy + 4 + j * 0.4), (hx + 11, hy + 4 + j), (hx + 10, hy + 7 + j), (hx - 1, hy + 7 + j * 0.5)])
    if j >= 2:
        for dx in range(1, 10):
            for dy in range(0, max(1, int(j * 0.6))):
                jaw.px(hx + dx, hy + 4 + dy, MOUTH)
        jaw.px(hx + 9, hy + 3 + j, RAMP[6])       # crocs
        jaw.px(hx + 6, hy + 3 + j * 0.8, RAMP[6])
        jaw.px(hx + 8, hy + 4, RAMP[6])
    paint(img, jaw)
    px = img.load()
    eye = {0: RAMP[0], 1: GLOW, 2: GLOW_CORE}[2 if FURY and p["eyes"] else p["eyes"]]
    ex, ey = round(hx + 3), round(hy - 2)
    for dx, dy in ((0, 0), (1, 0), (2, 0), (3, 0), (1, 1), (2, 1)):
        px[ex + dx, ey + dy] = eye
    if p["eyes"] >= 1:
        px[ex + 2, ey] = GLOW_CORE
    if p["eyes"] == 2:
        px[ex + 4, ey] = GLOW
        px[ex - 1, ey] = GLOW
        px[ex + 1, ey + 2] = GLOW
    for dx in range(-1, 5):                          # arcade sourcilière
        px[ex + dx, ey - 1 - (1 if dx < 1 else 0)] = OUT

    # --- jambe avant, aile avant, bras avant
    leg_f, knee_f, ankle_f = limb(3, (hip[0] + 3, hip[1] + 1), p["leg_f"][0], 9, p["leg_f"][1], 8, 11, 9)
    ankle_f = (ankle_f[0], min(ankle_f[1], y0 - 3) - p["foot_f"])
    leg_f.poly([(ankle_f[0] - 4, y0 - 4 - p["foot_f"]), (ankle_f[0] + 8, y0 - 3 - p["foot_f"]), (ankle_f[0] + 9, y0 - p["foot_f"]), (ankle_f[0] - 4, y0 - p["foot_f"])])
    paint(img, leg_f)
    for k in (3, 6, 9):                               # griffes du pied
        fx, fy = round(ankle_f[0] + k), round(y0 - p["foot_f"])
        if 0 <= fx < W and 0 <= fy < H:
            px[fx, fy] = RAMP[6]
    wf = wing(2, wing_root, p["wing"], p["spread"], p["wing_len"])
    paint(img, wf)
    for root, tip in wf.bones:                        # os de l'aile, plus clairs
        ImageDraw.Draw(img).line([root, tip], fill=RAMP[4], width=1)
    arm_f, elbow_f, hand_f = limb(4, shoulder_f, p["arm_f"][0], 13, p["arm_f"][1], 12, 10, 11)
    arm_f.circle(hand_f, 7)
    paint(img, arm_f)
    hand_dir = direction(p["arm_f"][0] + p["arm_f"][1])
    for off in (-3, 0, 3):                            # griffes
        cxp = hand_f[0] + hand_dir[0] * 7 - hand_dir[1] * off
        cyp = hand_f[1] + hand_dir[1] * 7 + hand_dir[0] * off
        tip = (cxp + hand_dir[0] * 3, cyp + hand_dir[1] * 3)
        ImageDraw.Draw(img).line([(cxp, cyp), tip], fill=RAMP[6], width=1)
    # épaule : plaque de pierre
    plate = Part(5)
    plate.ellipse((shoulder_f[0] - 1, shoulder_f[1] - 1), 7, 6)
    core = {0: RAMP[2], 1: GLOW, 2: GLOW_CORE}[p["core"]]
    sx, sy = round(shoulder_f[0] - 1), round(shoulder_f[1] - 1)
    for dx, dy in ((0, -2), (-1, -1), (1, -1), (-2, 0), (2, 0), (-1, 1), (1, 1), (0, 2)):   # rune en losange
        plate.px(sx + dx, sy + dy, core)
    if p["core"] == 2:
        plate.px(sx, sy, GLOW)
    paint(img, plate)

    if p["rot"]:
        img = img.rotate(-p["rot"], resample=Image.NEAREST, center=(OX, OY - 6))
        box = img.getbbox()                      # le corps couché repose sur le sol
        if box and box[3] != OY + 1:
            moved = Image.new("RGBA", (W, H), CLEAR)
            moved.paste(img, (0, OY + 1 - box[3]))
            img = moved
    return img


# ------------------------------------------------------------------ animations

def seq(*poses):
    return list(poses)


def tween(a, b, n):
    return [mix(a, b, i / (n - 1)) for i in range(n)]


IDLE = pose()
ANIMS = {}

ANIMS["sleep"] = dict(fps=1, loop=True, frames=[pose(y=9, lean=5, head=(1, 8), arm_f=(30, 60), arm_b=(10, 55), leg_f=(40, -70), leg_b=(20, -55), wing=75, spread=7, wing_len=0.8, eyes=0, core=0)])
ANIMS["wake"] = dict(fps=8, loop=False, frames=tween(ANIMS["sleep"]["frames"][0], pose(y=-2, lean=-3, head=(-1, -3), jaw=4, arm_f=(60, -20), arm_b=(-50, -20), wing=165, spread=26, wing_len=1.1, eyes=2, core=2), 6))
ANIMS["idle"] = dict(fps=5, loop=True, frames=[
    pose(), pose(y=1, wing=116, arm_f=(19, 30)), pose(y=2, wing=113, spread=15, arm_f=(20, 32), head=(0, 1)), pose(y=1, wing=116, arm_f=(19, 30)),
])
ANIMS["walk"] = dict(fps=8, loop=True, frames=[
    pose(leg_f=(34, -10), leg_b=(-30, -20), arm_f=(-14, 26), arm_b=(26, 20), y=0, lean=2),
    pose(leg_f=(18, -6), leg_b=(-12, -46), foot_b=3, arm_f=(-4, 26), arm_b=(14, 20), y=1, lean=2),
    pose(leg_f=(-6, 4), leg_b=(18, -40), foot_b=4, arm_f=(10, 28), arm_b=(0, 18), y=0, lean=2, wing=121),
    pose(leg_f=(-30, -20), leg_b=(34, -10), arm_f=(26, 28), arm_b=(-14, 18), y=0, lean=2, wing=123),
    pose(leg_f=(-12, -46), foot_f=3, leg_b=(18, -6), arm_f=(14, 28), arm_b=(-4, 18), y=1, lean=2, wing=121),
    pose(leg_f=(18, -40), foot_f=4, leg_b=(-6, 4), arm_f=(0, 28), arm_b=(10, 18), y=0, lean=2),
])
ANIMS["recover"] = dict(fps=5, loop=True, frames=[
    pose(y=6, lean=6, head=(2, 6), jaw=2, arm_f=(24, 50), arm_b=(4, 44), leg_f=(36, -56), leg_b=(18, -44), wing=88, spread=9, wing_len=0.9, eyes=1, core=0),
    pose(y=7, lean=7, head=(2, 7), jaw=3, arm_f=(26, 52), arm_b=(6, 46), leg_f=(38, -58), leg_b=(18, -46), wing=85, spread=9, wing_len=0.9, eyes=0, core=0),
])

# Griffe : bras armé en arrière, puis fauchage vers l'avant.
CLAW_UP = pose(lean=-4, head=(-2, -1), jaw=2, arm_f=(215, -40), arm_b=(-20, 30), wing=150, spread=22, eyes=2, core=2, y=1)
ANIMS["claw_ready"] = dict(fps=10, loop=False, frames=tween(IDLE, CLAW_UP, 4))
ANIMS["claw_hit"] = dict(fps=14, loop=False, frames=seq(
    pose(lean=2, jaw=4, arm_f=(150, -20), arm_b=(-30, 30), wing=140, spread=20, eyes=2, core=2),
    pose(lean=7, jaw=5, arm_f=(85, 5), arm_b=(-40, 30), wing=125, eyes=2, core=2, y=2, head=(2, 1)),
    pose(lean=9, jaw=5, arm_f=(40, 20), arm_b=(-44, 30), wing=112, eyes=2, core=1, y=3, head=(3, 2)),
    pose(lean=8, jaw=3, arm_f=(18, 34), arm_b=(-30, 28), wing=108, eyes=1, y=3, head=(3, 2)),
))

# Plongeon : il se tasse, s'envole ailes ouvertes, plane, pique, s'écrase.
CROUCH = pose(y=8, lean=5, head=(1, 5), arm_f=(34, 50), arm_b=(12, 48), leg_f=(42, -72), leg_b=(22, -58), wing=95, spread=10, eyes=2, core=2)
FLY_UP = pose(y=-2, lean=-3, head=(-1, -3), jaw=2, arm_f=(-20, 40), arm_b=(-40, 40), leg_f=(-10, 30), leg_b=(-26, 36), foot_f=4, foot_b=4, wing=138, spread=32, wing_len=1.3, eyes=2, core=2, tail=-3)
ANIMS["jump_ready"] = dict(fps=10, loop=False, frames=tween(IDLE, CROUCH, 4))
ANIMS["jump_up"] = dict(fps=10, loop=True, frames=[FLY_UP, mix(FLY_UP, pose(wing=112, spread=26, wing_len=1.2), 0.5) | dict(leg_f=(-6, 30), leg_b=(-22, 36), foot_f=4, foot_b=4)])
ANIMS["hover"] = dict(fps=10, loop=True, frames=[
    pose(y=-1, lean=-2, arm_f=(10, 60), arm_b=(-10, 60), leg_f=(10, -30), leg_b=(-8, -24), foot_f=5, foot_b=5, wing=150, spread=32, wing_len=1.3, eyes=2, core=2),
    pose(y=0, lean=-1, arm_f=(10, 60), arm_b=(-10, 60), leg_f=(10, -30), leg_b=(-8, -24), foot_f=5, foot_b=5, wing=122, spread=28, wing_len=1.25, eyes=2, core=2),
    pose(y=1, lean=0, arm_f=(10, 60), arm_b=(-10, 60), leg_f=(10, -30), leg_b=(-8, -24), foot_f=5, foot_b=5, wing=96, spread=22, wing_len=1.2, eyes=2, core=2),
    pose(y=0, lean=-1, arm_f=(10, 60), arm_b=(-10, 60), leg_f=(10, -30), leg_b=(-8, -24), foot_f=5, foot_b=5, wing=122, spread=28, wing_len=1.25, eyes=2, core=2),
])
ANIMS["fall"] = dict(fps=12, loop=True, frames=[
    pose(lean=6, head=(2, 4), jaw=5, arm_f=(30, 10), arm_b=(18, 10), leg_f=(30, -10), leg_b=(14, -6), foot_f=2, foot_b=2, wing=190, spread=12, wing_len=1.1, eyes=2, core=2),
    pose(lean=6, head=(2, 4), jaw=5, arm_f=(32, 8), arm_b=(20, 8), leg_f=(32, -10), leg_b=(16, -6), foot_f=2, foot_b=2, wing=196, spread=10, wing_len=1.1, eyes=2, core=2),
])
ANIMS["land"] = dict(fps=12, loop=False, frames=seq(
    pose(y=11, lean=9, head=(3, 8), jaw=4, arm_f=(40, 30), arm_b=(26, 30), leg_f=(50, -84), leg_b=(28, -66), wing=150, spread=24, eyes=2, core=2),
    pose(y=9, lean=7, head=(2, 6), jaw=3, arm_f=(34, 40), arm_b=(18, 40), leg_f=(44, -74), leg_b=(24, -60), wing=120, spread=18, eyes=2, core=1),
    pose(y=5, lean=4, head=(1, 3), arm_f=(26, 36), arm_b=(6, 30), leg_f=(30, -44), leg_b=(4, -24), wing=112, eyes=1),
))

# Rugissement (éboulis, invocation, temps) : bras levés, gueule ouverte.
ROAR = pose(y=-1, lean=-5, head=(-3, -4), jaw=6, arm_f=(150, 30), arm_b=(-150, -30), wing=168, spread=28, wing_len=1.1, eyes=2, core=2)
ANIMS["roar"] = dict(fps=10, loop=False, frames=tween(IDLE, ROAR, 4) + [ROAR | dict(jaw=7, y=0), ROAR, ROAR | dict(jaw=7, y=0), ROAR])

# Garde : bras croisés devant, ailes refermées.
GUARD = pose(y=3, lean=3, head=(-2, 3), arm_f=(95, 95), arm_b=(70, 100), wing=60, spread=6, wing_len=0.95, eyes=1, core=2, leg_f=(24, -30), leg_b=(-20, 6))
ANIMS["guard"] = dict(fps=10, loop=False, frames=tween(IDLE, GUARD, 4))

# Salve : il inspire (boucle), puis crache (une fois).
ANIMS["inhale"] = dict(fps=6, loop=True, frames=seq(
    pose(lean=-5, head=(-3, -2), jaw=1, arm_f=(-10, 30), arm_b=(-26, 30), wing=140, spread=22, eyes=2, core=2),
    pose(lean=-7, head=(-4, -3), jaw=2, arm_f=(-20, 30), arm_b=(-34, 30), wing=152, spread=25, eyes=2, core=2, y=-1),
))
ANIMS["spit"] = dict(fps=10, loop=False, frames=seq(
    pose(lean=6, head=(4, 1), jaw=7, arm_f=(30, 40), arm_b=(10, 40), wing=120, eyes=2, core=2, y=2),
    pose(lean=7, head=(5, 2), jaw=7, arm_f=(34, 40), arm_b=(14, 40), wing=114, eyes=2, core=1, y=2),
    pose(lean=3, head=(2, 1), jaw=3, arm_f=(22, 32), arm_b=(0, 22), wing=116, eyes=1, y=1),
))

# Charge : il recule épaule en arrière, puis fonce tête baissée.
ANIMS["charge_ready"] = dict(fps=10, loop=False, frames=tween(IDLE, pose(y=5, lean=-6, head=(-3, 2), arm_f=(-40, 70), arm_b=(-60, 60), leg_f=(40, -40), leg_b=(-36, -10), wing=135, spread=20, eyes=2, core=2), 4))
ANIMS["charge"] = dict(fps=14, loop=True, frames=[
    pose(y=4, lean=12, head=(5, 6), jaw=2, arm_f=(-50, 30), arm_b=(-64, 30), leg_f=(50, -20), leg_b=(-46, -30), wing=92, spread=8, wing_len=1.05, eyes=2, core=2, tail=4),
    pose(y=5, lean=12, head=(5, 6), jaw=2, arm_f=(-44, 30), arm_b=(-58, 30), leg_f=(-36, -36), foot_f=3, leg_b=(44, -16), wing=88, spread=8, wing_len=1.05, eyes=2, core=2, tail=4),
])

# Éboulis : il arrache des pierres du sol et les lance vers le ciel.
GRAB = pose(y=9, lean=9, head=(3, 7), arm_f=(40, 20), arm_b=(26, 20), leg_f=(44, -74), leg_b=(24, -60), wing=95, spread=12, eyes=2, core=2)
FLING = pose(y=-2, lean=-6, head=(-3, -5), jaw=5, arm_f=(168, 8), arm_b=(-168, -8), wing=160, spread=28, wing_len=1.1, eyes=2, core=2)
ANIMS["throw"] = dict(fps=10, loop=False, frames=tween(IDLE, GRAB, 3) + tween(GRAB, FLING, 3)[1:] + [FLING, FLING | dict(y=-1, jaw=6)])

# Frappe au sol : les deux poings levés, puis il cogne la pierre.
FISTS_UP = pose(y=-2, lean=-7, head=(-3, -4), jaw=3, arm_f=(172, 4), arm_b=(150, 10), wing=158, spread=26, wing_len=1.1, eyes=2, core=2)
FISTS_DOWN = pose(y=10, lean=11, head=(4, 9), jaw=5, arm_f=(52, -12), arm_b=(40, -10), leg_f=(46, -78), leg_b=(26, -62), wing=128, spread=20, eyes=2, core=2)
ANIMS["slam_ready"] = dict(fps=10, loop=False, frames=tween(IDLE, FISTS_UP, 4))
ANIMS["slam"] = dict(fps=12, loop=False, frames=[mix(FISTS_UP, FISTS_DOWN, 0.55), FISTS_DOWN, FISTS_DOWN | dict(y=11), mix(FISTS_DOWN, IDLE, 0.5)])

# Mort : il vacille, tombe à genoux, s'effondre.
ANIMS["death"] = dict(fps=9, loop=False, frames=seq(
    pose(lean=-6, head=(-3, -4), jaw=6, arm_f=(120, 40), arm_b=(-120, -40), wing=160, spread=26, eyes=2, core=2),
    pose(lean=-3, head=(-2, 0), jaw=5, arm_f=(60, 50), arm_b=(-60, 20), wing=135, spread=20, eyes=1, core=1, y=3),
    pose(y=8, lean=5, head=(2, 6), jaw=4, arm_f=(30, 50), arm_b=(10, 44), leg_f=(40, -70), leg_b=(20, -56), wing=100, spread=12, eyes=1, core=0),
    pose(y=10, lean=9, head=(4, 10), jaw=3, arm_f=(44, 30), arm_b=(30, 30), leg_f=(44, -76), leg_b=(24, -60), wing=80, spread=8, wing_len=0.9, eyes=0, core=0, rot=18),
    pose(y=10, lean=10, head=(4, 11), jaw=2, arm_f=(50, 20), arm_b=(36, 20), leg_f=(40, -60), leg_b=(20, -50), wing=70, spread=6, wing_len=0.85, eyes=0, core=0, rot=48, drop=4),
    pose(y=10, lean=10, head=(4, 11), jaw=2, arm_f=(56, 10), arm_b=(40, 10), leg_f=(30, -40), leg_b=(14, -36), wing=64, spread=5, wing_len=0.8, eyes=0, core=0, rot=78, drop=9),
))


def strip(frames):
    sheet = Image.new("RGBA", (W * len(frames), H), CLEAR)
    for i, p in enumerate(frames):
        sheet.paste(render(p), (i * W, 0))
    return sheet


def main():
    global GLOW, GLOW_CORE, CRACKS, FURY
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    meta = {}
    rows = []
    for name, anim in ANIMS.items():
        sheet = strip(anim["frames"])
        sheet.save(OUT_DIR / f"{name}.png")
        meta[name] = {"frames": len(anim["frames"]), "fps": anim["fps"], "loop": anim["loop"]}
        rows.append((name, sheet))
    meta = {"frame_width": W, "frame_height": H, "origin_x": OX, "origin_y": OY, "anims": meta}
    gd = "extends RefCounted\n## Généré par tools/make_boss_sprites.py - ne pas modifier à la main.\n\n"
    gd += "const FRAME_SIZE := Vector2i(%d, %d)\n" % (W, H)
    gd += "const ORIGIN := Vector2(%d, %d)   # point au sol entre les pieds\n" % (OX, OY)
    gd += "const ANIMS := " + json.dumps(meta["anims"], indent=1).replace("\n ", "\n\t") + "\n"
    (ROOT / "scripts" / "enemies" / "ColossusAnims.gd").write_text(gd, encoding="utf-8", newline="\n")
    # Version furieuse : mêmes poses, lave dans les fissures, yeux et rune rouge vif.
    GLOW, GLOW_CORE, FURY = (255, 70, 40, 255), (255, 214, 120, 255), True
    CRACKS = [(255, 110, 40, 255), (255, 200, 90, 255), (214, 50, 30, 255)]
    fury_dir = ROOT / "img" / "colosse_fury"
    fury_dir.mkdir(parents=True, exist_ok=True)
    for name, anim in ANIMS.items():
        strip(anim["frames"]).save(fury_dir / f"{name}.png")
    print("OK", len(meta["anims"]), "animations,", sum(m["frames"] for m in meta["anims"].values()), "images")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        width = max(s.width for _, s in rows)
        sheet = Image.new("RGBA", (width, H * len(rows)), (150, 160, 170, 255))
        for i, (_, s) in enumerate(rows):
            sheet.alpha_composite(s, (0, i * H))
        sheet.save(target)


if __name__ == "__main__":
    main()
