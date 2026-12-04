"""Animations de mort de Mentchik (pixel art).

Avec le vitrail noir, il éclate en sang (sang de dessin animé) :

  animation/mench_death/death_1..8.png   64 x 64, Mentchik (32 x 32, pose d'attente) au centre :
      1 éclair blanc, 2 il gonfle, 3 le corps se fissure de rouge, 4 il éclate,
      5-7 giclées et morceaux qui volent puis retombent, 8 une flaque et quelques morceaux au sol.

Sans le vitrail noir, il disparaît dans un nuage de fumée et ne laisse que ses vêtements :
  animation/mench_vanish/vanish_1..8.png  64 x 64 : 1 éclair blanc, 2-3 la fumée monte et le cache,
      4-5 nuage épais, il n'y a plus personne dedans, 6-7 la fumée se dissipe sur sa robe bleue
      et son chapeau jaune affaissés au sol, 8 les vêtements seuls.

Le personnage garde la même place que ses images 32 x 32 (centrées) : il est posé en (16, 16).
Jouées en environ 1,3 s réelle pendant les 2 s de ralenti à 20 % ; la dernière image reste jusqu'au bout.

Lancer :  python tools/make_death_sprites.py
"""
import math
import random
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "animation" / "mench_wait" / "courir_hero_right_1.png"
OUT = ROOT / "animation" / "mench_death"
OUT_VANISH = ROOT / "animation" / "mench_vanish"
SIZE = 64
OFF = 16                      # le 32 x 32 posé au milieu
GROUND = OFF + 31             # ligne des pieds
CENTER = (OFF + 15.5, OFF + 17.0)   # le ventre : le point d'où il éclate
CLEAR = (0, 0, 0, 0)
BLOOD = (176, 18, 30, 255)
BLOOD_DARK = (104, 8, 18, 255)
BLOOD_LIGHT = (236, 64, 64, 255)
FLASH = (255, 250, 240, 255)
SMOKE_LIGHT = (214, 214, 218, 255)
SMOKE = (168, 168, 178, 255)
SMOKE_DARK = (104, 104, 118, 255)
ROBE = (8, 79, 145, 255)
ROBE_LIGHT = (0, 85, 164, 255)
ROBE_DARK = (15, 72, 126, 255)
HAT = (255, 215, 4, 255)
HAT_LIGHT = (255, 242, 4, 255)
HAT_DARK = (255, 189, 4, 255)
OUTLINE = (0, 0, 0, 255)


def put(img, x, y, col):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < SIZE and 0 <= y < SIZE:
        img.putpixel((x, y), col)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def body_pixels():
    src = Image.open(SRC).convert("RGBA")
    pts = []
    for y in range(32):
        for x in range(32):
            p = src.getpixel((x, y))
            if p[3] > 0:
                pts.append((x + OFF, y + OFF, p))
    return pts


def swollen(pts, scale, crack, flash=False):
    """Le corps gonfle autour du ventre ; `crack` (0..1) : part des pixels déjà fendus de rouge."""
    img = Image.new("RGBA", (SIZE, SIZE), CLEAR)
    cx, cy = CENTER
    rnd = random.Random(7)
    for x, y, p in pts:
        sx = cx + (x - cx) * scale
        sy = GROUND - (GROUND - y) * scale          # les pieds restent au sol
        col = p
        if flash and p[0] + p[1] + p[2] > 90:
            col = FLASH
        put(img, sx, sy, col)
        if scale > 1.05:                            # pas de trous quand il gonfle
            put(img, sx + 1, sy, col)
    # Fissures : traits rouges qui partent du ventre.
    if crack > 0.0:
        for k in range(7):
            ang = k * 2 * math.pi / 7 + 0.4
            length = 3 + 9 * crack * (0.6 + 0.4 * rnd.random())
            for s in range(int(length)):
                px = cx + math.cos(ang) * s * scale
                py = cy + math.sin(ang) * s * scale * 1.2
                if img.getpixel((int(px), int(py)))[3] > 0:
                    put(img, px, py, BLOOD_LIGHT if s < 2 else BLOOD)
    return img


def burst(pts, t, seed=3):
    """t (0..1) après l'éclatement : chaque pixel du corps vole, rougit et retombe ; des gouttes en plus."""
    img = Image.new("RGBA", (SIZE, SIZE), CLEAR)
    rnd = random.Random(seed)
    cx, cy = CENTER
    gravity = 95.0
    puddle = []
    parts = []
    for x, y, p in pts:
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy) + 0.5
        speed = 14.0 + rnd.random() * 14.0
        vx = dx / d * speed + rnd.uniform(-6, 6)
        vy = dy / d * speed * 0.8 - 32.0 + rnd.uniform(-5, 5)
        parts.append((x, y, vx, vy, p, rnd.random()))
    for _ in range(60):                             # gouttes de sang en plus
        ang = rnd.uniform(0, 2 * math.pi)
        speed = rnd.uniform(14.0, 34.0)
        parts.append((cx, cy, math.cos(ang) * speed, math.sin(ang) * speed * 0.8 - 34.0, BLOOD, rnd.random()))
    for x, y, vx, vy, p, r in parts:
        px = x + vx * t
        py = y + vy * t + gravity * t * t
        # Rougit vite : un tiers garde un peu de sa couleur au début (morceaux), le reste est du sang.
        if r < 0.3:
            col = mix(p, BLOOD_DARK, min(1.0, t * 1.6))
        else:
            col = BLOOD_LIGHT if t < 0.15 and r > 0.8 else (BLOOD if r > 0.45 else BLOOD_DARK)
        if py >= GROUND:                            # touché le sol : il reste dans la flaque
            puddle.append((px, col))
            continue
        put(img, px, py, col)
        if r > 0.55:                                # gouttes et morceaux en 2 x 2 : des taches, pas du bruit
            put(img, px + 1, py, col)
            put(img, px, py + 1, BLOOD_DARK)
            put(img, px + 1, py + 1, BLOOD_DARK)
        if t < 0.35 and r > 0.7:                    # traînée des giclées
            put(img, px - vx * 0.03, py - vy * 0.03, BLOOD_DARK)
    for px, col in puddle:
        put(img, px, GROUND, col)
        put(img, px + 1, GROUND, BLOOD_DARK)
        if abs(px - cx) < 14:
            put(img, px, GROUND - 1, BLOOD)
    return img


def puddle_frame(pts):
    """Dernière image : une flaque étalée, quelques morceaux posés, plus rien debout."""
    img = burst(pts, 0.95, seed=3)
    cx = CENTER[0]
    rnd = random.Random(11)
    for x in range(int(cx) - 18, int(cx) + 19):
        d = abs(x - cx)
        put(img, x, GROUND, BLOOD_DARK if d > 14 else BLOOD)
        if d < 14 - rnd.randint(0, 3):
            put(img, x, GROUND - 1, BLOOD)
        if d < 8 - rnd.randint(0, 3):
            put(img, x, GROUND - 2, BLOOD_DARK)
    for x, w in ((cx - 9, 3), (cx + 3, 4), (cx + 11, 2)):   # morceaux posés dans la flaque
        for i in range(w):
            put(img, x + i, GROUND - 2, BLOOD_DARK)
            put(img, x + i, GROUND - 3, BLOOD_LIGHT if i == 0 else BLOOD)
    return img


ROBE_MAP = [                     # sa robe affaissée en tas (o contour, B bleu, b reflet, D ombre)
    "......oooooooooo........",
    "....ooBBbBBBBBbBoo......",
    "..ooBBBbBBBBBBBbBBoo....",
    ".oBBbBBBBBDBBBBBBbBBoo..",
    "oBBBBbBBBBBDBBbBBBBBBBo.",
    "oDDBDDDDBDDDDDDDBDDDDDDo",
    ".oooooooooooooooooooooo.",
]
HAT_MAP = [                      # son chapeau pointu couché, pointe molle relevée (Y clair, H jaune, y ombre)
    "...........oo.",
    "..........oYo.",
    ".......oooHo..",
    "...ooooYHHo...",
    "..oYYYHHHyo...",
    ".oYYHHHHyyo...",
    "oHHHHHHyyyyo..",
    "oyyyyyyyyyyyo.",
    ".ooooooooooo..",
]
CLOTH_COLORS = {"o": OUTLINE, "B": ROBE, "b": ROBE_LIGHT, "D": ROBE_DARK,
                "Y": HAT_LIGHT, "H": HAT, "y": HAT_DARK}


def stamp(img, rows, left, bottom):
    for k, row in enumerate(rows):
        y = bottom - (len(rows) - 1 - k)
        for i, ch in enumerate(row):
            if ch in CLOTH_COLORS:
                put(img, left + i, y, CLOTH_COLORS[ch])


def clothes(img):
    """Sa robe bleue affaissée en tas au sol, son chapeau pointu jaune couché dessus."""
    cx = int(CENTER[0])
    stamp(img, ROBE_MAP, cx - 12, GROUND)
    stamp(img, HAT_MAP, cx - 9, GROUND - 3)
    return img


BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def smoke(img, puffs, fade=0.0):
    """Bouffées rondes (contour sombre, cœur clair) ; `fade` (0..1) les ajoure en damier pour les dissiper."""
    for x, y, r in puffs:
        for py in range(int(y - r - 1), int(y + r + 2)):
            for px in range(int(x - r - 1), int(x + r + 2)):
                d = math.hypot(px + 0.5 - x, py + 0.5 - y)
                if d > r + 0.5:
                    continue
                if fade > 0.0 and BAYER[py % 4][px % 4] / 16.0 < fade:
                    continue
                if d > r - 0.7:
                    col = SMOKE_DARK
                elif py < y - r * 0.3 and px < x:
                    col = SMOKE_LIGHT
                else:
                    col = SMOKE
                put(img, px, py, col)
    return img


def cloud(t, seed=5):
    """Nuage de fumée au temps t (0..1) : il monte du sol, enfle, puis s'élève en se dispersant."""
    rnd = random.Random(seed)
    cx, cy = CENTER
    puffs = []
    for k in range(13):
        ang = rnd.uniform(0, 2 * math.pi)
        dist = rnd.uniform(2.0, 9.0) * (0.5 + t * 1.6)
        x = cx + math.cos(ang) * dist * 1.3
        y = cy + 4 + math.sin(ang) * dist * 0.8 - t * 14.0 * rnd.uniform(0.6, 1.2)
        r = rnd.uniform(4.0, 6.5) * (0.55 + 0.9 * min(t * 2.5, 1.0))
        puffs.append((x, y, r))
    return puffs


def vanish_frames(pts):
    frames = [swollen(pts, 1.0, 0.0, flash=True)]
    # 2-3 : la fumée sort du sol et le recouvre ; il pâlit et se tasse dedans.
    for t, base in ((0.12, 0.6), (0.25, 0.0)):
        img = Image.new("RGBA", (SIZE, SIZE), CLEAR)
        if base > 0:
            img.alpha_composite(swollen(pts, 0.9, 0.0))
        smoke(img, cloud(t))
        frames.append(img)
    # 4-5 : nuage épais, plus personne dedans (les vêtements tombent derrière la fumée).
    for t in (0.4, 0.55):
        img = clothes(Image.new("RGBA", (SIZE, SIZE), CLEAR))
        smoke(img, cloud(t))
        frames.append(img)
    # 6-7 : la fumée s'élève et se dissipe sur les vêtements.
    for t, fade in ((0.75, 0.35), (0.95, 0.7)):
        img = clothes(Image.new("RGBA", (SIZE, SIZE), CLEAR))
        smoke(img, cloud(t), fade)
        frames.append(img)
    frames.append(clothes(Image.new("RGBA", (SIZE, SIZE), CLEAR)))
    return frames


def main():
    OUT.mkdir(exist_ok=True)
    OUT_VANISH.mkdir(exist_ok=True)
    for i, f in enumerate(vanish_frames(body_pixels())):
        f.save(OUT_VANISH / f"vanish_{i + 1}.png")
    pts = body_pixels()
    frames = [
        swollen(pts, 1.0, 0.0, flash=True),
        swollen(pts, 1.1, 0.25),
        swollen(pts, 1.2, 0.8),
        burst(pts, 0.07),
        burst(pts, 0.2),
        burst(pts, 0.36),
        burst(pts, 0.55),
        puddle_frame(pts),
    ]
    for i, f in enumerate(frames):
        f.save(OUT / f"death_{i + 1}.png")
    print("ok :", len(frames), "images dans", OUT)


if __name__ == "__main__":
    main()
