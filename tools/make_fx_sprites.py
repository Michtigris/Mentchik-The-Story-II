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
    rock_image(21, 30).save(OUT_DIR / "boulder.png")
    crystal_image().save(OUT_DIR / "crystal.png")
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
