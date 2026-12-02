"""Génère les animations des Colosses (boss du monde 1) en pixel art.

Le boss est un pantin : torse, tête(s), bras, jambes, ailes, queue. Chaque image
d'animation est une pose (angles des membres), dessinée en pixels sans lissage,
avec contour noir et ombrage par pièce (lumière en haut à gauche).

Il existe une apparence par gemme (SKINS) : pierre, carrure, ailes, cornes, détails.
La gemme principale du boss choisit son apparence dans le jeu.

Sortie : img/boss/<apparence>/<animation>.png (bandes horizontales d'images 128 x 104)
         scripts/enemies/ColossusAnims.gd (animations + liste des apparences)
Usage : python tools/make_boss_sprites.py [--sheet apercu.png]
"""
import json
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "boss"
W, H = 128, 104
OX, OY = 60, 100        # point au sol entre les pieds

OUT = (16, 16, 22, 255)
CRACK = (12, 10, 14, 255)   # couleur-clé des fissures : le jeu la remplace par de la lave en fureur
MOUTH = (60, 20, 24, 255)
CLEAR = (0, 0, 0, 0)


def make_ramp(dark, light, steps=7):
    """7 tons de pierre du plus sombre au plus clair."""
    out = []
    for i in range(steps):
        t = (i / (steps - 1)) ** 0.9
        out.append(tuple(round(dark[k] + (light[k] - dark[k]) * t) for k in range(3)) + (255,))
    return out


# Une apparence par gemme. bulk = carrure, wing = taille des ailes (0 = pas d'ailes),
# leg = longueur des jambes, fist = taille des poings, horns / back / rune = détails.
SKINS = {
    "temps": dict(title="COLOSSE DU TEMPS", dark=(20, 40, 48), light=(190, 226, 224), glow=(64, 235, 210), core=(214, 255, 246),
                  bulk=0.9, wing=0.8, leg=1.08, fist=6, horns="swept", back="shards", rune="hourglass", tail=1.0),
    "impulsion": dict(title="COLOSSE AILÉ", dark=(46, 34, 56), light=(234, 214, 234), glow=(255, 110, 190), core=(255, 224, 242),
                      bulk=0.88, wing=1.45, leg=1.0, fist=6, horns="short", back=None, rune="diamond", tail=1.2),
    "reflexion": dict(title="COLOSSE MIROIR", dark=(28, 34, 52), light=(222, 232, 246), glow=(255, 70, 60), core=(255, 214, 196),
                      bulk=1.0, wing=0.7, leg=1.0, fist=7, horns="crown", back="plates", rune="ring", tail=0.9),
    "tir": dict(title="COLOSSE BICÉPHALE", dark=(46, 32, 26), light=(226, 202, 170), glow=(255, 150, 40), core=(255, 236, 170),
                bulk=1.05, wing=0.85, leg=1.0, fist=7, horns="classic", back="spikes", rune="cross", tail=1.0, heads=2),
    "acceleration": dict(title="COLOSSE VÉLOCE", dark=(24, 40, 30), light=(196, 224, 188), glow=(110, 240, 110), core=(224, 255, 214),
                         bulk=0.8, wing=0.95, leg=1.22, fist=5, horns="swept", back=None, rune="arrow", tail=1.4),
    "ecrasement": dict(title="COLOSSE TITAN", dark=(50, 38, 22), light=(238, 216, 150), glow=(255, 224, 70), core=(255, 250, 200),
                       bulk=1.28, wing=0.0, leg=0.92, fist=10, horns="short", back="boulders", rune="diamond", tail=0.7),
    "dash": dict(title="COLOSSE FAUCHEUR", dark=(22, 20, 46), light=(178, 172, 224), glow=(190, 120, 255), core=(238, 220, 255),
                 bulk=0.9, wing=0.0, leg=1.12, fist=6, horns="blade", back="fin", rune="arrow", tail=1.7),
    "regeneration": dict(title="COLOSSE BLANC", dark=(92, 98, 112), light=(252, 252, 254), glow=(255, 226, 120), core=(255, 252, 226),
                         bulk=1.0, wing=0.9, leg=1.0, fist=7, horns="antler", back="crystals", rune="ring", tail=1.0),
    "corruption": dict(title="COLOSSE DÉMON", dark=(10, 8, 14), light=(128, 116, 140), glow=(255, 46, 104), core=(255, 190, 210),
                       bulk=1.08, wing=1.2, leg=1.0, fist=8, horns="demon", back="spikes", rune="cross", tail=1.5),
}
CRYSTAL = make_ramp((40, 110, 150), (220, 252, 255))
MIRROR = make_ramp((70, 90, 130), (255, 255, 255))

S = SKINS["temps"]
RAMP = make_ramp(S["dark"], S["light"])
GLOW = S["glow"] + (255,)
GLOW_CORE = S["core"] + (255,)


def use_skin(name):
    global S, RAMP, GLOW, GLOW_CORE
    S = SKINS[name]
    RAMP = make_ramp(S["dark"], S["light"])
    GLOW = S["glow"] + (255,)
    GLOW_CORE = S["core"] + (255,)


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
    core=1,           # rune de l'épaule : 0 éteinte, 1 normale, 2 vive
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
    def __init__(self, tone, shadow_from=None, ramp=None):
        self.shadow_from = shadow_from   # y à partir duquel la pièce est dans l'ombre
        self.ramp = ramp                 # palette propre (cristaux, plaques-miroirs)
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
    ramp = part.ramp or RAMP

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
            px[x, y] = ramp[max(0, min(len(ramp) - 1, tone))]
    for x, y, color in part.extra:
        if 0 <= x < W and 0 <= y < H and m[x, y]:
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


HORNS = {
    # listes de polygones, relatifs au centre de la tête (x vers l'avant, y vers le bas)
    "classic": [[(-5, -4), (-13, -15), (-1, -7)], [(1, -6), (-2, -17), (5, -6)]],
    "short": [[(-5, -5), (-8, -11), (-1, -7)], [(1, -6), (1, -12), (5, -6)]],
    "swept": [[(-4, -5), (-20, -13), (-24, -9), (-8, -4)], [(0, -6), (-12, -16), (-17, -15), (-4, -6)]],
    "blade": [[(-4, -5), (-26, -14), (-28, -10), (-2, -3)]],
    "crown": [[(-6, -5), (-7, -12), (-3, -7)], [(-2, -6), (-1, -14), (2, -7)], [(2, -6), (5, -12), (6, -5)]],
    "antler": [[(-4, -5), (-9, -18), (-7, -18), (-2, -7)], [(-8, -13), (-15, -17), (-14, -14), (-7, -10)],
               [(1, -6), (0, -19), (2, -19), (4, -6)], [(1, -13), (7, -18), (8, -16), (3, -11)]],
    "demon": [[(-6, -4), (-14, -12), (-12, -22), (-4, -25), (-8, -19), (-8, -12), (-2, -7)],
              [(0, -6), (-2, -14), (3, -22), (9, -22), (5, -17), (4, -12), (5, -6)]],
}
RUNES = {
    "diamond": [(0, -2), (-1, -1), (1, -1), (-2, 0), (2, 0), (-1, 1), (1, 1), (0, 2)],
    "hourglass": [(-2, -2), (-1, -2), (0, -2), (1, -2), (2, -2), (-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1), (-2, 2), (-1, 2), (0, 2), (1, 2), (2, 2)],
    "ring": [(-1, -2), (0, -2), (1, -2), (-2, -1), (2, -1), (-2, 0), (2, 0), (-2, 1), (2, 1), (-1, 2), (0, 2), (1, 2)],
    "cross": [(0, -2), (0, -1), (-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0), (0, 1), (0, 2)],
    "arrow": [(-2, -2), (-1, -1), (0, 0), (1, 0), (2, 0), (-1, 1), (-2, 2), (0, -2), (1, -1), (1, 1), (0, 2)],
}


def draw_head(img, hx, hy, p, scale=1.0, tone=4):
    """Crâne, museau, mâchoire, cornes, yeux."""
    k = scale
    head = Part(tone, shadow_from=round(hy + 3 * k))
    head.ellipse((hx, hy), 8 * k, 7 * k)
    head.poly([(hx + 2 * k, hy - 4 * k), (hx + 12 * k, hy - 1 * k), (hx + 12 * k, hy + 3 * k), (hx + 2 * k, hy + 4 * k)])   # museau
    for horn in HORNS[S["horns"]]:
        head.poly([(hx + x * k, hy + y * k) for x, y in horn])
    head.poly([(hx - 7 * k, hy + 1 * k), (hx - 12 * k, hy - 1 * k), (hx - 7 * k, hy - 3 * k)])                               # oreille
    paint(img, head)
    jaw = Part(tone - 1)
    j = p["jaw"] * k
    jaw.poly([(hx - 1, hy + 4 * k + j * 0.4), (hx + 11 * k, hy + 4 * k + j), (hx + 10 * k, hy + 7 * k + j), (hx - 1, hy + 7 * k + j * 0.5)])
    if j >= 2:
        for dx in range(1, int(10 * k)):
            for dy in range(0, max(1, int(j * 0.6))):
                jaw.px(hx + dx, hy + 4 * k + dy, MOUTH)
        jaw.px(hx + 9 * k, hy + 3 * k + j, RAMP[6])       # crocs
        jaw.px(hx + 6 * k, hy + 3 * k + j * 0.8, RAMP[6])
        jaw.px(hx + 8 * k, hy + 4 * k, RAMP[6])
    paint(img, jaw)
    px = img.load()
    eye = {0: RAMP[0], 1: GLOW, 2: GLOW_CORE}[p["eyes"]]
    ex, ey = round(hx + 3 * k), round(hy - 2 * k)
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


def render(p):
    img = Image.new("RGBA", (W, H), CLEAR)
    b = S["bulk"]
    leg = S["leg"]
    y0 = OY + p["y"] + p["drop"]
    hip = (OX - 3, y0 - 17 * leg)
    chest = (OX + 1 + p["lean"], hip[1] - 17)
    shoulder_f = (chest[0] + 5 * b, chest[1] - 3)
    shoulder_b = (chest[0] - 3, chest[1] - 4)
    head_c = (chest[0] + 12 * b + p["head"][0], chest[1] - 11 * b + p["head"][1])
    wing_root = (chest[0] - 9 * b, chest[1] - 5)

    # --- queue
    tl = S["tail"]
    tail = Part(1)
    t0 = (hip[0] - 7 * b, hip[1] + 2)
    t1 = (t0[0] - 9 * tl, t0[1] + 5 - p["tail"])
    t2 = (t1[0] - 7 * tl, t1[1] - 5 - p["tail"] * 1.5)
    tail.bone(t0, t1, 5)
    tail.bone(t1, t2, 3)
    tip = 1.6 if S["back"] in ("spikes", "fin") else 1.0
    tail.poly([(t2[0] - 1 * tip, t2[1] - 4 * tip), (t2[0] + 3 * tip, t2[1]), (t2[0] - 4 * tip, t2[1] + 1 * tip)])
    paint(img, tail)

    # --- aile arrière, bras arrière, jambe arrière
    if S["wing"] > 0:
        wb = wing(1, (wing_root[0] + 4, wing_root[1] + 1), p["wing"] + 10, p["spread"] * 0.9, p["wing_len"] * 0.92 * S["wing"])
        paint(img, wb)
    leg_b, knee_b, ankle_b = limb(1, (hip[0] - 2, hip[1]), p["leg_b"][0], 9 * leg, p["leg_b"][1], 8 * leg, round(10 * b), round(8 * b))
    ankle_b = (ankle_b[0], min(ankle_b[1], y0 - 3) - p["foot_b"])
    leg_b.poly([(ankle_b[0] - 4, y0 - 4 - p["foot_b"]), (ankle_b[0] + 7, y0 - 3 - p["foot_b"]), (ankle_b[0] + 8, y0 - p["foot_b"]), (ankle_b[0] - 4, y0 - p["foot_b"])])
    paint(img, leg_b)
    arm_b, elbow_b, hand_b = limb(2, shoulder_b, p["arm_b"][0], 13, p["arm_b"][1], 12, round(9 * b), round(10 * b))
    arm_b.circle(hand_b, S["fist"] - 1)
    paint(img, arm_b)

    # --- détails du dos (derrière le torse)
    back = S["back"]
    bx, by = chest[0] - 12 * b, chest[1] - 8 * b
    if back == "spikes":
        part = Part(2)
        for i in range(4):
            x, y = bx + i * 5 - 4, by - 2 + abs(i - 1.5) * 2
            part.poly([(x - 3, y + 6), (x - 4, y - 8 - (i % 2) * 3), (x + 3, y + 5)])
        paint(img, part)
    elif back == "crystals":
        part = Part(4, ramp=CRYSTAL)
        for i, (dx, hgt) in enumerate(((-6, 15), (0, 21), (6, 13), (11, 9))):
            x = bx + dx
            part.poly([(x - 3, by + 6), (x - 1, by - hgt), (x + 2, by - hgt + 3), (x + 3, by + 6)])
        paint(img, part)
    elif back == "shards":                              # éclats de pierre qui flottent (temps suspendu)
        part = Part(4)
        for dx, dy in ((-9, -16), (-16, -6), (-3, -22), (-19, -18)):
            part.poly([(bx + dx, by + dy - 3), (bx + dx + 3, by + dy), (bx + dx, by + dy + 3), (bx + dx - 3, by + dy)])
        paint(img, part)
    elif back == "boulders":                            # dos chargé de gros blocs
        part = Part(3)
        part.ellipse((bx - 1, by + 1), 8, 7)
        part.ellipse((bx + 8, by - 5), 7, 6)
        paint(img, part)
    elif back == "fin":                                 # crête effilée
        part = Part(2)
        part.poly([(bx + 14, by - 2), (bx - 16, by - 14), (bx - 8, by + 2), (bx - 20, by + 6), (bx + 2, by + 10)])
        paint(img, part)

    # --- torse (bosse du dos, poitrine, bassin)
    torso = Part(3, shadow_from=round(chest[1] + 4))
    torso.ellipse((chest[0] - 5 * b, chest[1] - 4), 13 * b, 10 * b)      # dos voûté
    torso.ellipse(chest, 14 * b, 12 * b)
    torso.ellipse(((chest[0] + hip[0]) / 2, (chest[1] + hip[1]) / 2 + 1), 11 * b, 10)
    torso.ellipse((hip[0], hip[1]), 10 * b, 8)
    # fissures de la pierre (deviennent de la lave en fureur)
    for dx, dy in ((-6, -4), (-5, -3), (-5, -2), (-4, -1), (-3, 0), (-2, 1), (-7, 6), (-6, 7), (-6, 8), (-5, 9), (-4, 10),
                   (2, 10), (3, 11), (0, 7), (1, 8), (1, 9), (-8, 2), (-9, 3), (-9, 4), (-10, -6), (-9, -5), (-3, 13), (-2, 14)):
        torso.px(chest[0] + dx * b, chest[1] + dy, CRACK)
    paint(img, torso)

    # --- tête(s)
    if S.get("heads", 1) == 2:
        draw_head(img, head_c[0] - 9, head_c[1] - 10, dict(p, jaw=p["jaw"] * 0.6), scale=0.82, tone=3)
    draw_head(img, head_c[0], head_c[1], p)
    px = img.load()

    # --- jambe avant, aile avant, bras avant
    leg_f, knee_f, ankle_f = limb(3, (hip[0] + 3, hip[1] + 1), p["leg_f"][0], 9 * leg, p["leg_f"][1], 8 * leg, round(11 * b), round(9 * b))
    ankle_f = (ankle_f[0], min(ankle_f[1], y0 - 3) - p["foot_f"])
    leg_f.poly([(ankle_f[0] - 4, y0 - 4 - p["foot_f"]), (ankle_f[0] + 8, y0 - 3 - p["foot_f"]), (ankle_f[0] + 9, y0 - p["foot_f"]), (ankle_f[0] - 4, y0 - p["foot_f"])])
    paint(img, leg_f)
    for k in (3, 6, 9):                               # griffes du pied
        fx, fy = round(ankle_f[0] + k), round(y0 - p["foot_f"])
        if 0 <= fx < W and 0 <= fy < H:
            px[fx, fy] = RAMP[6]
    if S["wing"] > 0:
        wf = wing(2, wing_root, p["wing"], p["spread"], p["wing_len"] * S["wing"])
        paint(img, wf)
        for root, tip in wf.bones:                    # os de l'aile, plus clairs
            ImageDraw.Draw(img).line([root, tip], fill=RAMP[4], width=1)
    arm_f, elbow_f, hand_f = limb(4, shoulder_f, p["arm_f"][0], 13, p["arm_f"][1], 12, round(10 * b), round(11 * b))
    arm_f.circle(hand_f, S["fist"])
    paint(img, arm_f)
    if back == "plates":                              # plaque-miroir sur l'avant-bras
        mirror = Part(4, ramp=MIRROR)
        mid = ((elbow_f[0] + hand_f[0]) / 2, (elbow_f[1] + hand_f[1]) / 2)
        mirror.ellipse(mid, 7, 8)
        paint(img, mirror)
        ImageDraw.Draw(img).line([(mid[0] - 3, mid[1] + 3), (mid[0] + 2, mid[1] - 4)], fill=MIRROR[6], width=1)
    hand_dir = direction(p["arm_f"][0] + p["arm_f"][1])
    for off in (-3, 0, 3):                            # griffes
        cxp = hand_f[0] + hand_dir[0] * S["fist"] - hand_dir[1] * off
        cyp = hand_f[1] + hand_dir[1] * S["fist"] + hand_dir[0] * off
        tip_pt = (cxp + hand_dir[0] * 3, cyp + hand_dir[1] * 3)
        ImageDraw.Draw(img).line([(cxp, cyp), tip_pt], fill=RAMP[6], width=1)
    # épaule : plaque de pierre gravée d'une rune lumineuse
    plate = Part(5, ramp=MIRROR if back == "plates" else None)
    plate.ellipse((shoulder_f[0] - 1, shoulder_f[1] - 1), 7 * max(1.0, b), 6 * max(1.0, b))
    core = {0: RAMP[2], 1: GLOW, 2: GLOW_CORE}[p["core"]]
    sx, sy = round(shoulder_f[0] - 1), round(shoulder_f[1] - 1)
    for dx, dy in RUNES[S["rune"]]:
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
    meta = {name: {"frames": len(anim["frames"]), "fps": anim["fps"], "loop": anim["loop"]} for name, anim in ANIMS.items()}
    previews = []
    for skin in SKINS:
        use_skin(skin)
        folder = OUT_DIR / skin
        folder.mkdir(parents=True, exist_ok=True)
        for name, anim in ANIMS.items():
            strip(anim["frames"]).save(folder / f"{name}.png")
        previews.append(strip([ANIMS["idle"]["frames"][0], ANIMS["walk"]["frames"][1], ANIMS["roar"]["frames"][-1],
                               ANIMS["jump_up"]["frames"][0], ANIMS["claw_hit"]["frames"][1], ANIMS["recover"]["frames"][0]]))
    gd = "extends RefCounted\n## Généré par tools/make_boss_sprites.py - ne pas modifier à la main.\n\n"
    gd += "const FRAME_SIZE := Vector2i(%d, %d)\n" % (W, H)
    gd += "const ORIGIN := Vector2(%d, %d)   # point au sol entre les pieds\n" % (OX, OY)
    gd += "## Apparences : dossier dans img/boss/ -> nom affiché.\n"
    gd += "const SKINS := " + json.dumps({k: v["title"] for k, v in SKINS.items()}, indent=1, ensure_ascii=False).replace("\n ", "\n\t") + "\n"
    gd += "const ANIMS := " + json.dumps(meta, indent=1).replace("\n ", "\n\t") + "\n"
    (ROOT / "scripts" / "enemies" / "ColossusAnims.gd").write_text(gd, encoding="utf-8", newline="\n")
    print("OK", len(SKINS), "apparences x", len(meta), "animations,", sum(m["frames"] for m in meta.values()), "images chacune")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        sheet = Image.new("RGBA", (previews[0].width, H * len(previews)), (150, 160, 170, 255))
        for i, s in enumerate(previews):
            sheet.alpha_composite(s, (0, i * H))
        sheet.save(target)


if __name__ == "__main__":
    main()
