"""Génère les effets du boss en pixel art : img/fx/<nom>.png (bandes horizontales)
et scripts/fx/FxData.gd (taille d'image, nombre d'images, vitesse, boucle).

Tout est dessiné sans lissage, avec peu de couleurs, à la taille de pixel du jeu.
Les effets « blancs » (ring, impact, warning) sont teintés dans le jeu.
Usage : python tools/make_fx_sprites.py [--sheet apercu.png]
"""
import json
import math
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "fx"
CLEAR = (0, 0, 0, 0)
OUT = (16, 16, 22, 255)
WHITE = (255, 255, 255, 255)
PALE = (214, 220, 232, 255)
GREY = (150, 158, 176, 255)
STONE = [(48, 52, 70, 255), (72, 78, 100, 255), (104, 112, 134, 255), (146, 154, 172, 255), (196, 202, 214, 255)]
FIRE = [(120, 30, 20, 255), (214, 70, 24, 255), (255, 140, 40, 255), (255, 208, 96, 255), (255, 246, 200, 255)]
FX = {}


def strip(name, frames, fps, loop=False):
    w, h = frames[0].size
    sheet = Image.new("RGBA", (w * len(frames), h), CLEAR)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * w, 0))
    sheet.save(OUT_DIR / f"{name}.png")
    FX[name] = {"w": w, "h": h, "frames": len(frames), "fps": fps, "loop": loop}
    return sheet


def dither_keep(x, y, level):
    """Garde un pixel selon un tramage ordonné 4x4 (level 0..1 : part de pixels gardés)."""
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    return (bayer[y % 4][x % 4] + 0.5) / 16.0 < level


def ring_frames(size, n, squash=1.0):
    """Anneau d'énergie qui grandit puis se dissout (blanc, teinté dans le jeu)."""
    frames = []
    h = max(8, int(size * squash))
    cx, cy = size / 2 - 0.5, h / 2 - 0.5
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (size, h), CLEAR)
        px = img.load()
        radius = (size / 2 - 2) * (0.25 + 0.75 * t ** 0.7)
        thick = max(1.0, (size / 14) * (1.0 - t * 0.75))
        keep = 1.0 if t < 0.55 else max(0.12, 1.0 - (t - 0.55) / 0.45)
        for y in range(h):
            for x in range(size):
                d = math.hypot(x - cx, (y - cy) / squash)
                if abs(d - radius) <= thick:
                    if not dither_keep(x, y, keep):
                        continue
                    edge = abs(d - radius) / thick
                    px[x, y] = WHITE if edge < 0.45 else (PALE if edge < 0.8 else GREY)
        frames.append(img)
    return frames


def puff(d, cx, cy, r, tones):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=tones[0])
    if r >= 2:
        d.ellipse([cx - r + 1, cy - r, cx + r - 1, cy + r - 2], fill=tones[1])
    if r >= 3:
        d.ellipse([cx - r + 2, cy - r + 1, cx + r - 3, cy + r - 4], fill=tones[2])


def impact_frames(width, n):
    """Choc au sol : deux nuages de poussière qui s'écartent, cailloux qui volent."""
    rnd = random.Random(width)
    h = max(20, width // 4)
    clouds = [(rnd.uniform(0.15, 1.0), rnd.uniform(2.5, 5.5) * width / 96, rnd.uniform(0, 1)) for _ in range(14)]
    pebbles = [(rnd.uniform(-1, 1), rnd.uniform(0.5, 1.0)) for _ in range(10)]
    frames = []
    tones = [GREY, PALE, WHITE]
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (width, h), CLEAR)
        d = ImageDraw.Draw(img)
        for side in (-1, 1):
            for dist, r, lift in clouds:
                x = width / 2 + side * dist * (width / 2 - 6) * (0.2 + 0.8 * t ** 0.6)
                y = h - 3 - lift * h * 0.45 * t
                rr = r * (1.0 - 0.75 * max(0.0, t - 0.35) / 0.65)
                if rr >= 0.8:
                    puff(d, x, y, rr, tones)
        px = img.load()
        for vx, vy in pebbles:
            x = int(width / 2 + vx * width * 0.42 * t)
            y = int(h - 4 - vy * h * 0.9 * math.sin(min(1.0, t) * math.pi))
            if 0 <= x < width - 1 and 0 <= y < h - 1 and t < 0.9:
                px[x, y] = px[x + 1, y] = WHITE
                px[x, y + 1] = GREY
        if t > 0.6:
            keep = 1.0 - (t - 0.6) / 0.4 * 0.85
            for y in range(h):
                for x in range(width):
                    if px[x, y][3] and not dither_keep(x, y, keep):
                        px[x, y] = CLEAR
        frames.append(img)
    return frames


def slash_frames(size, n):
    """Trois traits de griffe en arc, qui balaient vers l'avant puis s'effacent."""
    frames = []
    for i in range(n):
        t = i / (n - 1)
        img = Image.new("RGBA", (size, size), CLEAR)
        px = img.load()
        sweep = min(1.0, t * 1.8)
        fade = 1.0 if t < 0.5 else max(0.1, 1.0 - (t - 0.5) / 0.5)
        for k in range(3):
            radius = size * (0.26 + 0.1 * k)
            a0 = math.radians(-80 + k * 6)
            a1 = a0 + math.radians(150) * sweep
            steps = int(radius * 4)
            for sidx in range(steps):
                u = sidx / max(1, steps - 1)
                a = a0 + (a1 - a0) * u
                width = max(1, int(1 + 3 * math.sin(u * math.pi)))
                for wv in range(width):
                    x = int(size * 0.3 + math.cos(a) * (radius + wv))
                    y = int(size * 0.5 + math.sin(a) * (radius + wv))
                    if 0 <= x < size and 0 <= y < size and dither_keep(x, y, fade):
                        px[x, y] = FIRE[4] if wv == 0 else (FIRE[3] if u > 0.5 else FIRE[2])
        frames.append(img)
    return frames


def warning_frames(width, n):
    """Marque de danger au sol : ellipse qui pulse (blanche, teintée en rouge dans le jeu)."""
    h = max(8, width // 6)
    frames = []
    for i in range(n):
        t = i / n
        img = Image.new("RGBA", (width, h), CLEAR)
        px = img.load()
        cx, cy = width / 2 - 0.5, h / 2 - 0.5
        pulse = 0.82 + 0.18 * math.sin(t * math.tau)
        for y in range(h):
            for x in range(width):
                d = math.hypot((x - cx) / (width / 2 - 1), (y - cy) / (h / 2 - 0.5))
                if d <= 1.0:
                    if d > 0.84:
                        px[x, y] = WHITE
                    elif d <= pulse and dither_keep(x + i, y, 0.42):
                        px[x, y] = PALE
        frames.append(img)
    return frames


def rock_image(seed, size):
    rnd = random.Random(seed)
    img = Image.new("RGBA", (size, size), CLEAR)
    c = size / 2
    pts = []
    for k in range(9):
        a = k / 9 * math.tau
        r = c - 2 - rnd.uniform(0, size * 0.16)
        pts.append((c + math.cos(a) * r, c + math.sin(a) * r))
    mask = Image.new("1", (size, size), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=1)
    m = mask.load()
    px = img.load()

    def inside(x, y):
        return 0 <= x < size and 0 <= y < size and m[x, y]

    for y in range(size):
        for x in range(size):
            if inside(x, y):
                tone = 2
                if not inside(x, y - 1) or not inside(x - 1, y):
                    tone = 4
                elif not inside(x, y - 2):
                    tone = 3
                elif not inside(x, y + 1) or not inside(x + 1, y):
                    tone = 0
                elif not inside(x, y + 3) or not inside(x + 3, y):
                    tone = 1
                px[x, y] = STONE[tone]
            elif inside(x - 1, y) or inside(x + 1, y) or inside(x, y - 1) or inside(x, y + 1):
                px[x, y] = OUT
    for _ in range(3):                                    # fissures
        x, y = rnd.randint(4, size - 5), rnd.randint(4, size - 6)
        for _ in range(3):
            if inside(x, y) and inside(x, y - 1):
                px[x, y] = STONE[0]
            x += rnd.choice((-1, 1))
            y += 1
    return img


def rock_break_frames(size, n):
    """La pierre éclate : morceaux qui s'écartent et retombent, poussière."""
    rnd = random.Random(5)
    chunks = [(rnd.uniform(-1, 1), rnd.uniform(0.3, 1.0), rnd.randint(2, 4)) for _ in range(9)]
    frames = []
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (size, size // 2 + 6), CLEAR)
        d = ImageDraw.Draw(img)
        h = img.height
        for side in (-1, 1):
            puff(d, size / 2 + side * size * 0.3 * t, h - 4, max(0.8, 5 * (1 - t)), [GREY, PALE, WHITE])
        for vx, vy, r in chunks:
            x = size / 2 + vx * size * 0.42 * t
            y = h - 4 - vy * h * 0.85 * math.sin(t * math.pi)
            rr = r * (1 - 0.5 * t)
            d.rectangle([x - rr, y - rr, x + rr, y + rr], fill=OUT)
            d.rectangle([x - rr + 1, y - rr + 1, x + rr - 1, y + rr - 1], fill=STONE[2])
            d.point((x - rr + 1, y - rr + 1), fill=STONE[4])
        frames.append(img)
    return frames


def fireball_frames(size, n):
    frames = []
    for i in range(n):
        rnd = random.Random(i)
        img = Image.new("RGBA", (size, size), CLEAR)
        d = ImageDraw.Draw(img)
        c = size / 2
        for k in range(5):                                # traîne vers l'arrière (gauche)
            x = c - 2 - k * 1.6 + rnd.uniform(-0.5, 0.5)
            y = c + rnd.uniform(-1.6, 1.6) + (1 if (i + k) % 2 else -1) * k * 0.25
            r = max(0.6, 3.4 - k * 0.7)
            d.ellipse([x - r, y - r, x + r, y + r], fill=FIRE[1] if k > 1 else FIRE[2])
        d.ellipse([c - 4, c - 4, c + 4, c + 4], fill=FIRE[0])
        d.ellipse([c - 3, c - 3, c + 3, c + 3], fill=FIRE[2])
        d.ellipse([c - 2, c - 2 - (i % 2), c + 2, c + 2 - (i % 2)], fill=FIRE[3])
        d.ellipse([c, c - 1, c + 1, c], fill=FIRE[4])
        frames.append(img)
    return frames


def shield_frames(size, n):
    """Dôme de garde : arc épais avec un reflet qui tourne (blanc, teinté dans le jeu)."""
    frames = []
    c = size / 2 - 0.5
    for i in range(n):
        img = Image.new("RGBA", (size, size), CLEAR)
        px = img.load()
        glint = i / n * math.tau
        for y in range(size):
            for x in range(size):
                d = math.hypot(x - c, y - c)
                r = size / 2 - 2
                if r - 3 <= d <= r:
                    a = math.atan2(y - c, x - c)
                    near = math.cos(a - glint)
                    if d > r - 1 or near > 0.75:
                        px[x, y] = WHITE
                    elif dither_keep(x, y, 0.75):
                        px[x, y] = PALE
                elif d < r - 3 and dither_keep(x + i, y + i, 0.14):
                    px[x, y] = GREY
        frames.append(img)
    return frames


def wave_frames(n):
    """Onde de choc qui court au sol : crête de pierres dressées + poussière derrière (va vers la droite)."""
    w, h = 30, 24
    frames = []
    for i in range(n):
        rnd = random.Random(40 + i)
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        for k in range(4):                                 # poussière à l'arrière
            puff(d, 4 + k * 3 + rnd.uniform(-1, 1), h - 4 - rnd.uniform(0, 3), 3.4 - k * 0.5, [GREY, PALE, WHITE])
        spikes = [(13, 12 + (i % 2) * 2), (19, 18 - (i % 2) * 3), (25, 11 + ((i + 1) % 2) * 3)]
        for x, height in spikes:                           # pierres qui jaillissent
            pts = [(x - 4, h - 1), (x + 1, h - 1 - height), (x + 4, h - 1)]
            d.polygon(pts, fill=OUT)
            d.polygon([(x - 2, h - 1), (x + 1, h + 1 - height), (x + 2, h - 1)], fill=STONE[2])
            d.line([(x - 2, h - 2), (x, h + 2 - height)], fill=STONE[4])
            d.line([(x + 2, h - 2), (x + 1, h + 3 - height)], fill=STONE[0])
        frames.append(img)
    return frames


def lava_frames(n):
    """Flaque de lave qui bouillonne."""
    w, h = 44, 12
    frames = []
    for i in range(n):
        rnd = random.Random(70 + i)
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        d.ellipse([0, 4, w - 1, h - 1], fill=FIRE[0])
        d.ellipse([2, 5, w - 3, h - 2], fill=FIRE[1])
        d.ellipse([6, 6, w - 7, h - 3], fill=FIRE[2])
        for _ in range(5):                                 # reflets et bulles
            x = rnd.randint(8, w - 10)
            d.line([(x, 7 + rnd.randint(0, 1)), (x + rnd.randint(2, 5), 7 + rnd.randint(0, 1))], fill=FIRE[3])
        for _ in range(2):
            x = rnd.randint(6, w - 8)
            y = rnd.randint(0, 4)
            d.point((x, y + 2), fill=FIRE[3])
            d.point((x, y + 3), fill=FIRE[2])
            if i % 2:
                d.rectangle([x - 1, 4, x + 1, 5], fill=FIRE[4])
        frames.append(img)
    return frames


def crystal_image():
    """Cristal de soin : prisme bleu pâle."""
    w, h = 14, 24
    img = Image.new("RGBA", (w, h), CLEAR)
    d = ImageDraw.Draw(img)
    d.polygon([(7, 0), (12, 7), (11, 22), (3, 22), (2, 7)], fill=OUT)
    d.polygon([(7, 2), (10, 8), (9, 20), (5, 20), (4, 8)], fill=(120, 200, 230, 255))
    d.polygon([(7, 2), (7, 20), (5, 20), (4, 8)], fill=(200, 244, 255, 255))
    d.line([(8, 6), (9, 17)], fill=(70, 140, 190, 255))
    d.point((6, 6), fill=WHITE)
    d.point((6, 7), fill=WHITE)
    return img


# Piques de cristal du Colosse de Marbre : prismes bleu pâle translucides.
SPIKE_OUT = (22, 44, 72, 255)
SPIKE = [(36, 86, 140, 200), (62, 136, 196, 195), (110, 192, 236, 190), (178, 234, 255, 210), (236, 252, 255, 235)]
MARBLE = [(96, 100, 116, 255), (150, 154, 168, 255), (206, 208, 216, 255), (244, 244, 248, 255)]
SPIKE_RISE = 4          # images où la pique sort du sol, puis une image tenue


def crystal_spike_image(w, h, seed):
    """Une pique entière : prisme à facettes qui s'effile vers la pointe, socle de marbre fendu en bas.
    w, h : largeur à la base et hauteur du cristal ; l'image fait w + 8 de large et h + 3 de haut
    (3 px de gravats et de fissures sous la ligne du sol)."""
    rnd = random.Random(seed)
    iw, ih = w + 8, h + 3
    img = Image.new("RGBA", (iw, ih), CLEAR)
    d = ImageDraw.Draw(img)
    g = h                                        # ligne du sol dans l'image
    cx = iw / 2 - 0.5
    tipx = round(cx) + rnd.choice((-1, 0, 0, 1))
    shy = max(5, round(h * 0.26))                # les épaules, sous la pointe
    hb = w / 2                                   # demi-largeur à la base
    hs = max(2.0, w * 0.32)                      # demi-largeur aux épaules : le corps s'effile
    L = lambda y: cx - (hs + (hb - hs) * (y - shy) / max(1, g - shy)) if y >= shy else cx - hs * y / shy
    R = lambda y: cx + (hs + (hb - hs) * (y - shy) / max(1, g - shy)) if y >= shy else cx + hs * y / shy
    # Éclat secondaire, penché, derrière la pique (moyennes et hautes).
    if h >= 30:
        side = rnd.choice((-1, 1))
        bx = cx + side * (hb - 1)
        bh = round(h * rnd.uniform(0.38, 0.5))
        bt = (bx + side * 4, g - bh)
        d.polygon([(bx - 3, g), bt, (bx + 3, g)], fill=SPIKE_OUT)
        d.polygon([(bx - 2, g - 1), (bt[0], bt[1] + 2), (bx + 2, g - 1)], fill=SPIKE[1] if side > 0 else SPIKE[2])
        d.line([(bx - side * 1, g - 2), (bt[0], bt[1] + 3)], fill=SPIKE[4])
    # Facettes, ligne par ligne : bord clair à gauche, arête, face sombre à droite.
    for y in range(1, g):
        l, r = L(y), R(y)
        xl, xr = round(l), round(r)
        ridge = round(cx + (r - l) * 0.08)
        for x in range(xl, xr + 1):
            if x == xl or x == xr:
                c = SPIKE_OUT
            elif x < ridge - (xr - xl) * 0.28:
                c = SPIKE[3]
            elif x < ridge:
                c = SPIKE[2]
            elif x == ridge:
                c = SPIKE[4]
            elif x < ridge + (xr - xl) * 0.25:
                c = SPIKE[1]
            else:
                c = SPIKE[0]
            img.putpixel((x, y), c)
    img.putpixel((tipx if abs(tipx - cx) < 1 else round(cx), 0), SPIKE_OUT)
    # Reflets : un long trait blanc le long du bord clair, un éclat près de la pointe.
    for y in range(shy + 2, g - 3):
        x = round(L(y)) + 1
        if (y + seed) % 9 != 0:
            img.putpixel((x, y), (255, 255, 255, 235))
    for y in range(2, shy + 2):
        img.putpixel((round(L(y)) + 1, y), SPIKE[4])
    img.putpixel((round(cx) - 1, 3), WHITE)
    # Fêlures internes et petites lumières prises dans le cristal.
    for k in range(1 + h // 18):
        y0 = rnd.randint(shy + 3, g - 6)
        x0 = rnd.randint(round(L(y0)) + 2, max(round(L(y0)) + 2, round(R(y0)) - 2))
        d.line([(x0, y0), (x0 + rnd.choice((-1, 1)) * rnd.randint(1, 2), y0 + rnd.randint(2, 5))],
               fill=SPIKE[4] if x0 < cx else SPIKE[2])
    for k in range(1 + h // 30):
        y0 = rnd.randint(shy + 4, g - 4)
        img.putpixel((round(R(y0)) - 2, y0), SPIKE[3])
    # Socle : le sol se soulève et craque, gravats de marbre de chaque côté.
    l0, r0 = round(L(g - 1)), round(R(g - 1))
    d.line([(l0 - 2, g), (r0 + 2, g)], fill=MARBLE[1])
    d.line([(l0 - 1, g - 1), (l0, g - 1)], fill=MARBLE[2])
    d.line([(r0, g - 1), (r0 + 1, g - 1)], fill=MARBLE[1])
    for x in (l0 - 3, r0 + 3):
        d.rectangle([x, g - 1, x + 1, g], fill=MARBLE[2])
        d.point((x, g - 1), fill=MARBLE[3])
    for k in range(3):
        x = rnd.choice((rnd.randint(0, max(0, l0 - 4)), rnd.randint(min(iw - 1, r0 + 4), iw - 1)))
        d.point((x, g - 1), fill=MARBLE[rnd.randint(1, 3)])
    d.line([(l0 - 1, g + 1), (r0 + 1, g + 1)], fill=SPIKE_OUT)
    for x in (l0 - 1, r0 + 1, round(cx)):
        d.line([(x, g + 1), (x + rnd.choice((-2, 2)), g + 2)], fill=SPIKE_OUT)
    return img


def crystal_spike_frames(w, h, seed):
    """Elle sort du sol en SPIKE_RISE images (le bas reste caché sous le sol), puis reste dressée."""
    full = crystal_spike_image(w, h, seed)
    iw, ih = full.size
    ground = h
    frames = []
    for i in range(SPIKE_RISE):
        part = (i + 1) / (SPIKE_RISE + 1)
        shown = max(3, round(h * part ** 0.8))
        img = Image.new("RGBA", (iw, ih), CLEAR)
        top = full.crop((0, 0, iw, shown))
        img.alpha_composite(top, (0, ground - shown))
        base = full.crop((0, ground, iw, ih))                # les gravats du sol dès la première image
        img.alpha_composite(base, (0, ground))
        frames.append(img)
    frames.append(full)
    return frames


def crystal_warning_frames(w, n):
    """Alerte au sol avant une pique : le sol se fend, une colonne de lumière bleue monte des fissures
    et des pointes d'éclats dépassent un peu plus à chaque pulsation. Le bas de l'image est le sol + 3 px."""
    iw, ih = w + 8, 22
    frames = []
    for i in range(n):
        t = i / n
        rnd = random.Random(500)
        img = Image.new("RGBA", (iw, ih), CLEAR)
        d = ImageDraw.Draw(img)
        g = ih - 3                                            # ligne du sol
        glow = 0.5 + 0.5 * math.sin(t * math.tau)
        cx = iw / 2 - 0.5
        # Colonne de lumière qui monte du sol (tramée, elle pulse).
        for y in range(0, g):
            up = (g - y) / g
            for x in range(iw):
                dx = abs(x - cx) / (iw / 2)
                level = (1.0 - dx * 1.2) * (0.45 + 0.5 * glow) * (1.0 - up) ** 1.2
                if level > 0 and dither_keep(x + i, y + i, level):
                    img.putpixel((x, y), (SPIKE[2] if level > 0.35 else SPIKE[1])[:3] + (220,))
        # Fissure en zigzag sur toute la largeur, cœur lumineux.
        x, y = 0, g
        while x < iw - 1:
            nx = min(iw - 1, x + rnd.randint(2, 3))
            ny = g + rnd.choice((0, 1))
            d.line([(x, y), (nx, ny)], fill=SPIKE_OUT)
            x, y = nx, ny
        c = round(cx)
        d.line([(c - 3, g), (c + 3, g)], fill=WHITE if glow > 0.6 else SPIKE[4])
        d.line([(c - 4, g + 1), (c + 4, g + 1)], fill=SPIKE_OUT)
        d.line([(c - 2, g + 2), (c + 2, g + 2)], fill=SPIKE_OUT)
        # Pointes d'éclats qui dépassent un peu plus à chaque pulsation.
        poke = 1 + round(glow * 3)
        for ox in (-3, 0, 3):
            px = c + ox
            top = g - poke - (2 if ox == 0 else 0)
            d.line([(px, g - 1), (px, top)], fill=SPIKE[3] if ox <= 0 else SPIKE[1])
            d.point((px, top), fill=WHITE)
        # Gravats qui sautillent.
        for k in range(4):
            gx = rnd.randint(0, iw - 1)
            hop = (i + k * 2) % n
            gy = g - 1 - (2 if hop == 1 else 1 if hop in (0, 2) else 0)
            d.point((gx, gy), fill=MARBLE[3 if k % 2 else 2])
        frames.append(img)
    return frames


SPIKE_SIZES = ((11, 24), (13, 43), (15, 60))   # faible (taille du cristal actuel), moyenne ×1,8, haute ×2,5


def orb_frames(size, n):
    """Orbe maudit : cœur sombre, halo magenta qui pulse."""
    frames = []
    c = size / 2
    for i in range(n):
        img = Image.new("RGBA", (size, size), CLEAR)
        d = ImageDraw.Draw(img)
        r = 5 + (i % 2)
        d.ellipse([c - r - 1, c - r - 1, c + r, c + r], fill=(120, 20, 70, 255))
        d.ellipse([c - r, c - r, c + r - 1, c + r - 1], fill=(255, 60, 130, 255))
        d.ellipse([c - 3, c - 3, c + 2, c + 2], fill=(30, 8, 30, 255))
        d.point((c - 1 + (i % 3) - 1, c - 2), fill=(255, 200, 230, 255))
        for k in range(3):
            a = (i / n + k / 3) * math.tau
            x, y = c + math.cos(a) * (r + 1), c + math.sin(a) * (r + 1)
            d.point((x, y), fill=(255, 150, 200, 255))
        frames.append(img)
    return frames


GOLD = [(120, 70, 20, 255), (214, 140, 30, 255), (255, 206, 60, 255), (255, 240, 150, 255), (255, 255, 235, 255)]
ARCANE = [(24, 40, 110, 255), (60, 110, 220, 255), (120, 190, 255, 255), (214, 240, 255, 255)]
BLOOD = [(70, 8, 14, 255), (140, 16, 24, 255), (200, 30, 34, 255), (240, 84, 70, 255)]
# Vitrail noir équipé : deuxième texture des attaques, sombre et démoniaque (rouge sang sur noir, braises violettes).
DEMON = [(54, 6, 16, 255), (128, 12, 28, 255), (204, 28, 36, 255), (255, 92, 70, 255), (255, 196, 170, 255)]
VOID = [(26, 6, 34, 255), (78, 20, 104, 255), (150, 56, 200, 255), (214, 150, 255, 255)]
DEMON_FIRE = [(40, 4, 14, 255), (128, 12, 28, 255), (204, 28, 36, 255), (255, 92, 70, 255), (255, 196, 170, 255)]


def bolt_frames(n, pal=GOLD, sparks=ARCANE, smoke=None):
    """Tir du mage : trait de magie dorée, cœur blanc, étincelles bleues derrière (va vers la droite).
    `smoke` : contour sombre autour de la boule (variante démoniaque)."""
    w, h = 20, 10
    frames = []
    for i in range(n):
        rnd = random.Random(200 + i)
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        cy = h / 2
        for k in range(7):                                  # traîne qui s'effile
            x = 11 - k * 1.6
            r = max(0.5, 2.6 - k * 0.38)
            wob = (1 if (i + k) % 2 else -1) * (0.3 * k * 0.4)
            if smoke is not None:
                d.ellipse([x - r - 1, cy + wob - r - 1, x + r + 1, cy + wob + r + 1], fill=smoke)
            d.ellipse([x - r, cy + wob - r, x + r, cy + wob + r], fill=pal[1] if k > 2 else pal[2])
        if smoke is not None:
            d.ellipse([9, cy - 5, 19, cy + 4], fill=smoke)
        d.ellipse([10, cy - 4, 18, cy + 3], fill=pal[1])
        d.ellipse([11, cy - 3, 18, cy + 2], fill=pal[2])
        d.ellipse([13, cy - 2, 18, cy + 1], fill=pal[3])
        d.ellipse([15, cy - 1, 17, cy], fill=pal[4])
        for _ in range(3):                                  # étincelles bleues
            d.point((rnd.randint(0, 9), rnd.randint(1, h - 2)), fill=sparks[2 + rnd.randint(0, 1)])
        frames.append(img)
    return frames


def burst_frames(size, n, palette, rays=8):
    """Éclat en étoile (impact de tir, étincelle de renvoi)."""
    frames = []
    c = size / 2 - 0.5
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (size, size), CLEAR)
        px = img.load()
        inner = (size / 2 - 2) * t * 0.55
        outer = (size / 2 - 1) * min(1.0, t * 1.5)
        keep = 1.0 if t < 0.6 else max(0.15, 1.0 - (t - 0.6) / 0.4)
        for k in range(rays):
            a = k / rays * math.tau + (0.2 if k % 2 else 0.0)
            length = outer if k % 2 == 0 else outer * 0.65
            steps = int(length * 2) + 1
            for sidx in range(steps):
                r = inner + (length - inner) * sidx / max(1, steps - 1)
                x, y = int(round(c + math.cos(a) * r)), int(round(c + math.sin(a) * r))
                if 0 <= x < size and 0 <= y < size and dither_keep(x, y, keep):
                    px[x, y] = palette[-1] if sidx < steps * 0.4 else palette[-2]
        if t < 0.5:
            ImageDraw.Draw(img).ellipse([c - 2, c - 2, c + 2, c + 2], fill=palette[-1])
        frames.append(img)
    return frames


def crescent_frames(n, pal=ARCANE, tips=GOLD[3]):
    """Onde du mage : croissant de magie bleue qui s'agrandit d'image en image (va vers la droite)."""
    w, h = 26, 40
    frames = []
    for i in range(n):
        t = i / (n - 1)
        img = Image.new("RGBA", (w, h), CLEAR)
        px = img.load()
        radius = 8.0 + 9.0 * t
        cx, cy = 3.0, h / 2 - 0.5
        for y in range(h):
            for x in range(w):
                dx, dy = x - cx, y - cy
                dist = math.hypot(dx, dy)
                ang = abs(math.atan2(dy, dx))
                if ang > math.radians(72):
                    continue
                thick = 4.2 * (1.0 - (ang / math.radians(72)) ** 2) + 0.6
                edge = radius - dist                         # 0 = bord avant
                if -0.5 <= edge <= thick:
                    u = edge / thick
                    if u < 0.2:
                        px[x, y] = pal[3]
                    elif u < 0.5:
                        px[x, y] = pal[2]
                    elif u < 0.8:
                        px[x, y] = pal[1]
                    elif dither_keep(x, y, 0.6):
                        px[x, y] = pal[0]
        rnd = random.Random(300 + i)
        for _ in range(4):                                   # éclats dorés à l'avant
            a = rnd.uniform(-1.0, 1.0)
            x, y = int(cx + math.cos(a) * (radius + 2)), int(cy + math.sin(a) * (radius + 2))
            if 0 <= x < w and 0 <= y < h:
                px[x, y] = tips
        frames.append(img)
    return frames


def flask_frames(n, liquid=((60, 120, 50, 255), (110, 200, 80, 255), (200, 244, 190, 255)), cork=(170, 130, 90, 255), fire=FIRE):
    """Grenade : fiole ronde au liquide vert, bouchon, mèche qui crépite."""
    w, h = 12, 15
    frames = []
    for i in range(n):
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        d.ellipse([0, 4, 11, 14], fill=OUT)
        d.ellipse([1, 5, 10, 13], fill=liquid[0])
        d.ellipse([2, 7, 9, 13], fill=liquid[1])
        d.ellipse([2, 6, 5, 8], fill=liquid[2])                            # reflet
        d.rectangle([4, 1, 7, 5], fill=OUT)
        d.rectangle([5, 2, 6, 4], fill=cork)                               # bouchon
        spark = [(6, 0), (7, 0), (5, 0), (6, 1)][i % 4]
        d.point(spark, fill=fire[4])
        d.point((spark[0] + (1 if i % 2 else -1), max(0, spark[1])), fill=fire[2])
        frames.append(img)
    return frames


def explosion_frames(size, n, fire=FIRE, smoke_tones=((58, 54, 60, 255), (96, 90, 96, 255), (140, 134, 138, 255))):
    """Explosion : boule de feu qui gonfle, se troue, puis fumée."""
    frames = []
    c = size / 2 - 0.5
    rnd = random.Random(9)
    lumps = [(rnd.uniform(0, math.tau), rnd.uniform(0.55, 1.0), rnd.uniform(0.18, 0.34)) for _ in range(11)]
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (size, size), CLEAR)
        d = ImageDraw.Draw(img)
        grow = min(1.0, t * 1.9) ** 0.6
        base = (size / 2 - 3) * grow
        smoke = t > 0.55
        tones = list(smoke_tones) if smoke else [fire[1], fire[2], fire[3]]
        for a, dist, r in lumps:
            x, y = c + math.cos(a) * base * dist * 0.62, c + math.sin(a) * base * dist * 0.62 - (t - 0.55) * 14 * (1 if smoke else 0)
            rr = base * r * (1.25 if not smoke else 1.0 - (t - 0.55) * 0.9)
            if rr > 0.8:
                d.ellipse([x - rr - 1, y - rr - 1, x + rr + 1, y + rr + 1], fill=fire[0] if not smoke else OUT)
                d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=tones[0])
                d.ellipse([x - rr * 0.75, y - rr * 0.8, x + rr * 0.6, y + rr * 0.55], fill=tones[1])
        if not smoke:
            core = base * (0.62 - t * 0.5)
            if core > 1:
                d.ellipse([c - core, c - core, c + core, c + core], fill=fire[3])
                d.ellipse([c - core * 0.6, c - core * 0.6, c + core * 0.6, c + core * 0.6], fill=fire[4])
        px = img.load()
        if t > 0.7:
            keep = max(0.1, 1.0 - (t - 0.7) / 0.3)
            for y in range(size):
                for x in range(size):
                    if px[x, y][3] and not dither_keep(x, y, keep):
                        px[x, y] = CLEAR
        frames.append(img)
    return frames


def enemy_shot_frames(n):
    """Tir des gargouilles : éclat de pierre sombre au cœur rouge (va vers la droite)."""
    w, h = 14, 10
    frames = []
    for i in range(n):
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        cy = h / 2
        for k in range(4):
            x = 6 - k * 1.7
            r = max(0.5, 2.0 - k * 0.45)
            d.ellipse([x - r, cy - r + (0.6 if (i + k) % 2 else -0.6), x + r, cy + r + (0.6 if (i + k) % 2 else -0.6)], fill=(110, 30, 34, 255))
        d.polygon([(5, cy - 4), (13, cy), (5, cy + 3), (7, cy)], fill=OUT)
        d.polygon([(7, cy - 2), (12, cy), (7, cy + 2), (8, cy)], fill=(72, 60, 70, 255))
        d.point((9, cy - 1 + (i % 2)), fill=FIRE[2])
        d.point((10, cy), fill=FIRE[4] if i % 2 else FIRE[3])
        frames.append(img)
    return frames


def blood_frames(size, n):
    """Giclée de sang : gouttes qui partent du point d'impact et retombent."""
    rnd = random.Random(31)
    drops = [(rnd.uniform(-1, 1), rnd.uniform(-1.0, 0.1), rnd.choice((1, 1, 2))) for _ in range(12)]
    frames = []
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (size, size), CLEAR)
        d = ImageDraw.Draw(img)
        for vx, vy, r in drops:
            x = size / 2 + vx * size * 0.42 * t
            y = size * 0.55 + vy * size * 0.5 * t + 0.9 * size * 0.5 * t * t
            if t > 0.75 and r == 1 and (int(x) + i) % 2:
                continue
            col = BLOOD[2] if r == 2 else BLOOD[3 if t < 0.4 else 1]
            x, y = int(x), int(y)
            d.rectangle([x, y, x + r - 1, y + r - 1], fill=col)
            if r == 2:
                d.point((x, y), fill=BLOOD[3])
        if t < 0.35:
            d.ellipse([size / 2 - 2, size * 0.55 - 2, size / 2 + 2, size * 0.55 + 2], fill=BLOOD[2])
        frames.append(img)
    return frames


def puff_frames(n):
    """Petit nuage sous les pieds (saut en l'air, course rapide). Blanc, teinté dans le jeu."""
    w, h = 28, 12
    frames = []
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        for side in (-1, 1):
            for k in range(3):
                x = w / 2 + side * (3 + k * 3.2) * (0.4 + t)
                r = max(0.6, (3.2 - k * 0.7) * (1.0 - t * 0.7))
                puff(d, x, h - 3 - k * 0.8 * t * 3, r, [GREY, PALE, WHITE])
        frames.append(img)
    return frames


def heal_frames(n):
    """Soin : petites croix et étincelles qui montent. Blanc, teinté dans le jeu."""
    w, h = 20, 26
    marks = [(4, 0.0), (11, 0.25), (16, 0.5), (8, 0.7)]
    frames = []
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        for x, delay in marks:
            u = t * 1.4 - delay
            if 0 < u < 1:
                y = h - 5 - u * (h - 9)
                col = WHITE if u < 0.6 else PALE
                d.line([(x - 2, y), (x + 2, y)], fill=col)
                d.line([(x, y - 2), (x, y + 2)], fill=col)
        for k in range(4):
            x, y = (k * 7 + i * 3) % w, (h - 3 - (i * 4 + k * 5) % (h - 4))
            d.point((x, y), fill=WHITE if (i + k) % 2 else PALE)
        frames.append(img)
    return frames


def flame_frames(n):
    """Phénix : colonne de flammes qui jaillit."""
    w, h = 40, 52
    frames = []
    for i in range(n):
        t = (i + 1) / n
        rnd = random.Random(500 + i)
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        height = (h - 4) * min(1.0, t * 1.7)
        fade = max(0.0, (t - 0.65) / 0.35)
        for layer, col, k in ((0, FIRE[1], 1.0), (1, FIRE[2], 0.72), (2, FIRE[3], 0.45), (3, FIRE[4], 0.2)):
            for j in range(int(height)):
                u = j / max(1.0, height)
                half = (w / 2 - 3) * k * (1.0 - u) ** 0.7 * (1.0 - fade * 0.6) + rnd.uniform(-1.2, 1.2)
                y = h - 2 - j
                wob = math.sin(j * 0.5 + i * 1.3 + layer) * 2.0 * u
                if half > 0.5:
                    d.line([(w / 2 - half + wob, y), (w / 2 + half + wob, y)], fill=col)
        for _ in range(10):                                  # braises
            d.point((rnd.randint(2, w - 3), rnd.randint(0, h - 6)), fill=FIRE[rnd.randint(2, 4)])
        px = img.load()
        if fade > 0:
            for y in range(h):
                for x in range(w):
                    if px[x, y][3] and not dither_keep(x, y, 1.0 - fade * 0.85):
                        px[x, y] = CLEAR
        frames.append(img)
    return frames


def vent_flame_frames(n, w, h, foot, belly, seed):
    """Bouche à feu : jet qui sort de la grille (`foot` : demi-largeur au pied), s'évase jusqu'à `belly`
    puis s'effile. Tourne en boucle. Trois puissances : faible (étroit), moyenne et forte (toute la grille)."""
    frames = []
    for i in range(n):
        rnd = random.Random(seed + i)
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        phase = i / n * math.tau
        top = h - 1.5 + 1.5 * math.sin(phase)              # la pointe touche le haut de l'image : le jeu y cale la zone qui brûle
        for layer, col, k in ((0, FIRE[1], 1.0), (1, FIRE[2], 0.74), (2, FIRE[3], 0.48), (3, FIRE[4], 0.24)):
            height = top * (1.0 - layer * 0.13)
            for j in range(int(height)):
                u = j / height
                half = (foot + (belly - foot) * u / 0.15) if u < 0.15 else belly * (1.0 - (u - 0.15) / 0.85) ** 0.75
                half = half * k + rnd.uniform(-0.5, 0.5)
                wob = math.sin(j * 0.42 - phase * 2 + layer * 0.6) * 1.6 * u
                y = h - 1 - j
                if half > 0.4:
                    d.line([(w / 2 - half + wob, y), (w / 2 - 1 + half + wob, y)], fill=col)
        for _ in range(3 + h // 20):                         # braises
            d.point((rnd.randint(4, w - 5), rnd.randint(0, h // 3)), fill=FIRE[rnd.randint(2, 3)])
        frames.append(img)
    return frames


def wisp_frames(n):
    """Volute qui monte (Corruption). Blanche, teintée dans le jeu."""
    w, h = 8, 14
    frames = []
    for i in range(n):
        t = (i + 1) / n
        img = Image.new("RGBA", (w, h), CLEAR)
        d = ImageDraw.Draw(img)
        y = h - 4 - t * (h - 7)
        x = w / 2 + math.sin(t * 5.0) * 1.6
        r = 2.2 * (1.0 - t * 0.6)
        d.ellipse([x - r, y - r, x + r, y + r], fill=GREY if t > 0.6 else PALE)
        d.point((x, y - r), fill=WHITE)
        d.point((x - math.sin(t * 5.0), y + r + 2), fill=GREY)
        frames.append(img)
    return frames


def gem_image():
    """Gemme taillée (récompense du boss). Blanche, teintée dans le jeu."""
    rows = [
        "....HHHH....",
        "..HHLLLLHH..",
        ".HLLLWWLLMH.",
        "HLLWWWLLMMMH",
        "HLWWLLLMMMDH",
        ".HLLLLMMMDH.",
        ".HLLLMMMDDH.",
        "..HLMMMDDH..",
        "..HMMMDDH...",
        "...HMDDH....",
        "....HDH.....",
        ".....H......",
    ]
    return icon(rows, {"H": (150, 158, 176, 255), "L": (232, 236, 244, 255), "W": WHITE, "M": (196, 202, 214, 255), "D": (150, 158, 176, 255)})


def icon(rows, colors):
    """Petite icône à partir d'un dessin en lettres ; contour noir ajouté autour."""
    h, w = len(rows), max(len(r) for r in rows)
    img = Image.new("RGBA", (w + 2, h + 2), CLEAR)
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in colors:
                px[x + 1, y + 1] = colors[ch]
    filled = [(x, y) for y in range(h + 2) for x in range(w + 2) if px[x, y][3]]
    for x, y in filled:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w + 2 and 0 <= ny < h + 2 and px[nx, ny][3] == 0:
                px[nx, ny] = OUT
    return img


ICON_PLAYER = [
    "....Y....",
    "...YY....",
    "...YYY...",
    "..YYYYy..",
    "..YYYYy..",
    ".YYYYYYy.",
    "..SSSSS..",
    "..SWSWS..",
    "..WWWWW..",
    ".BWWWWWb.",
    "BBBWWWBbb",
    "BBBBBBBbb",
]
ICON_BOSS = [
    "H.........H",
    "HH.......HH",
    "hHH.....HHh",
    ".hGGGGGGGh.",
    ".GGGGGGGGg.",
    ".GEEGGGEEg.",
    ".GeEGGGeEg.",
    ".GGGGGGGgg.",
    "..GWGGGWg..",
    "..GGgggGg..",
    "...ggggg...",
]


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    icon(ICON_PLAYER, {"Y": (255, 214, 60, 255), "y": (214, 160, 40, 255), "S": (240, 190, 150, 255), "W": (240, 240, 244, 255),
                       "B": (60, 100, 200, 255), "b": (40, 70, 150, 255)}).save(OUT_DIR / "icon_player.png")
    icon(ICON_BOSS, {"H": STONE[4], "h": STONE[3], "G": STONE[3], "g": STONE[1], "E": FIRE[2], "e": FIRE[4],
                     "W": (240, 240, 244, 255)}).save(OUT_DIR / "icon_boss.png")
    sheets = []
    for name, size in (("ring_small", 48), ("ring_medium", 96), ("ring_large", 176)):
        sheets.append(strip(name, ring_frames(size, 7), 16))
    strip("ring_huge", ring_frames(320, 9), 12)       # onde de choc de la mort du boss
    for name, width in (("impact_small", 72), ("impact_large", 120)):
        sheets.append(strip(name, impact_frames(width, 7), 14))
    sheets.append(strip("slash", slash_frames(56, 6), 18))
    for name, width in (("warning_small", 28), ("warning_medium", 76), ("warning_large", 116)):
        sheets.append(strip(name, warning_frames(width, 6), 10, loop=True))
    sheets.append(strip("rock", [rock_image(s, 20) for s in (1, 2, 3)], 1, loop=True))
    sheets.append(strip("rock_break", rock_break_frames(40, 6), 14))
    sheets.append(strip("shard", [rock_image(s, 12) for s in (11, 12, 13, 14)], 1, loop=True))
    sheets.append(strip("fireball", fireball_frames(16, 4), 12, loop=True))
    sheets.append(strip("wave", wave_frames(4), 12, loop=True))
    sheets.append(strip("orb", orb_frames(16, 6), 12, loop=True))
    # --- joueur, ennemis, gemmes
    strip("bolt", bolt_frames(4), 14, loop=True)
    strip("bolt_hit", burst_frames(20, 5, GOLD), 20)
    strip("spark", burst_frames(22, 5, [GREY, PALE, WHITE], rays=4), 18)
    strip("crescent", crescent_frames(6), 1, loop=True)
    strip("flask", flask_frames(4), 10, loop=True)
    strip("explosion", explosion_frames(76, 9), 16)
    # Vitrail noir équipé : les mêmes attaques en version démoniaque (PixelFx.attack_fx choisit « _dark »).
    strip("bolt_dark", bolt_frames(4, DEMON, VOID, smoke=(14, 2, 8, 255)), 14, loop=True)
    strip("bolt_hit_dark", burst_frames(20, 5, [VOID[1], DEMON[2], DEMON[3]]), 20)
    strip("crescent_dark", crescent_frames(6, [(20, 4, 12, 255), DEMON[1], DEMON[2], DEMON[3]], VOID[3]), 1, loop=True)
    strip("flask_dark", flask_frames(4, ((40, 6, 20, 255), (150, 14, 30, 255), (240, 110, 120, 255)), (50, 40, 46, 255),
                                     [VOID[0], VOID[1], VOID[2], VOID[3], (240, 214, 255, 255)]), 10, loop=True)
    strip("explosion_dark", explosion_frames(76, 9, DEMON_FIRE,
                                             ((22, 10, 26, 255), (46, 22, 58, 255), (76, 44, 92, 255))), 16)
    strip("enemy_shot", enemy_shot_frames(4), 12, loop=True)
    strip("blood", blood_frames(26, 6), 16)
    strip("puff", puff_frames(5), 16)
    strip("heal", heal_frames(7), 12)
    strip("flame", flame_frames(9), 14)
    strip("vent_flame_0", vent_flame_frames(6, 24, 35, 5.0, 8.0, 900), 12, loop=True)       # faible : 70 px au-dessus de la ligne de marche
    strip("vent_flame_1", vent_flame_frames(6, 30, 41, 10.0, 11.5, 910), 12, loop=True)    # moyenne : toute la grille, 88 px
    strip("vent_flame_2", vent_flame_frames(6, 30, 87, 10.0, 12.0, 920), 12, loop=True)    # forte : 208 px
    strip("wisp", wisp_frames(5), 9)
    gem_image().save(OUT_DIR / "gem.png")
    rock_image(21, 30).save(OUT_DIR / "boulder.png")
    crystal_image().save(OUT_DIR / "crystal.png")
    for k, (w, h) in enumerate(SPIKE_SIZES):
        sheets.append(strip("crystal_spike_%d" % k, crystal_spike_frames(w, h, 600 + k), 22))
    sheets.append(strip("crystal_warn", crystal_warning_frames(SPIKE_SIZES[0][0], 6), 12, loop=True))
    sheets.append(strip("lava", lava_frames(4), 8, loop=True))
    sheets.append(strip("shield", shield_frames(72, 6), 10, loop=True))
    gd = "extends RefCounted\n## Généré par tools/make_fx_sprites.py - ne pas modifier à la main.\n\n"
    gd += "const FX := " + json.dumps(FX, indent=1).replace("\n ", "\n\t") + "\n"
    (ROOT / "scripts" / "fx" / "FxData.gd").write_text(gd, encoding="utf-8", newline="\n")
    print("OK", len(FX), "effets")
    if "--sheet" in sys.argv:
        target = sys.argv[sys.argv.index("--sheet") + 1]
        width = max(s.width for s in sheets)
        height = sum(s.height + 4 for s in sheets)
        sheet = Image.new("RGBA", (width, height), (70, 80, 96, 255))
        y = 0
        for s in sheets:
            sheet.alpha_composite(s, (0, y))
            y += s.height + 4
        sheet.save(target)


if __name__ == "__main__":
    main()
