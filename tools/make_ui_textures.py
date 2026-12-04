"""Génère les boutons du menu en pixel art : img/ui/menu_button_<etat>.png, les icônes du bandeau (hud_*)
et les pièces de l'écran de fin de niveau (fin_*).

Une plaque de pierre bleu nuit, biseautée, cerclée d'or, aux coins coupés.
États : normal, hover (survol / sélection), pressed (enfoncé), disabled (grisé).
Dessiné en 48 x 18 puis agrandi x3 (les marges du cadre font 18 px).
Usage : python tools/make_ui_textures.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "ui"
W, H, ZOOM = 48, 18, 3
OUTLINE = (6, 6, 16, 255)
STATES = {
    #            fond            reflet haut     ombre bas       or              or clair
    "normal":   ((20, 28, 60), (40, 54, 104), (10, 14, 34), (156, 116, 42), (214, 170, 70)),
    "hover":    ((34, 56, 122), (78, 112, 196), (18, 28, 70), (255, 206, 84), (255, 244, 170)),
    "pressed":  ((14, 20, 46), (10, 14, 34), (36, 48, 92), (206, 160, 60), (240, 200, 96)),
    "disabled": ((24, 26, 38), (34, 36, 50), (14, 14, 24), (66, 66, 80), (86, 86, 100)),
}


def plate(fill, light, shade, gold, gold_light, W=W, H=H, rivets=True):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cut = 3

    def shape(inset):
        a, b = inset, inset + cut
        return [(b, a), (W - 1 - b, a), (W - 1 - a, b), (W - 1 - a, H - 1 - b), (W - 1 - b, H - 1 - a), (b, H - 1 - a), (a, H - 1 - b), (a, b)]

    d.polygon(shape(0), fill=OUTLINE)
    d.polygon(shape(1), fill=gold + (255,))
    d.polygon(shape(2), fill=OUTLINE)
    d.polygon(shape(3), fill=fill + (255,))
    d.line([(7, 3), (W - 8, 3)], fill=light + (255,))                 # biseau : reflet en haut, ombre en bas
    d.line([(7, H - 4), (W - 8, H - 4)], fill=shade + (255,))
    d.line([(cut + 2, 1), (W - cut - 3, 1)], fill=gold_light + (255,))   # l'or accroche la lumière en haut
    for x in ((5, W - 6) if rivets else ()):                         # un clou d'or de chaque côté
        d.point((x, H // 2), fill=gold_light + (255,))
        d.point((x, H // 2 - 1), fill=gold + (255,))
        d.point((x, H // 2 + 1), fill=gold + (255,))
    return img.resize((W * ZOOM, H * ZOOM), Image.NEAREST)


# Icônes du bandeau de jeu (9 x 9, agrandies x2) : niveau, temps, morts, score.
ICONS = {
    "level": (["..#......", "..##.....", "..####...", "..######.", "..####...", "..##.....", "..#......", "..#......", ".###....."], (255, 120, 90)),
    "time": (["..#####..", ".#.....#.", "#...#...#", "#...#...#", "#...###.#", "#.......#", "#.......#", ".#.....#.", "..#####.."], (150, 220, 255)),
    "deaths": ([".#######.", "#########", "#..###..#", "#..###..#", "####.####", ".#######.", "..#.#.#..", "..#.#.#..", "........."], (236, 236, 244)),
    # Le score : une pièce d'or gravée (pas une étoile : les étoiles disent la réussite du niveau).
    "score": (["..#####..", ".#######.", "####.####", "###...###", "##.....##", "###...###", "####.####", ".#######.", "..#####.."], (255, 214, 80)),
}


def icon(rows, color):
    img = Image.new("RGBA", (11, 11), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == "#":
                px[x + 1, y + 1] = color + (255,)
    for y in range(11):                                   # contour sombre
        for x in range(11):
            if px[x, y][3] == 0 and any(0 <= x + dx < 11 and 0 <= y + dy < 11 and px[x + dx, y + dy][:3] == color and px[x + dx, y + dy][3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUTLINE
    return img.resize((22, 22), Image.NEAREST)


# --- L'écran de fin de niveau : cadre, case en creux, étoiles, icônes des trois boutons.
def frame():
    """Cadre du panneau : pierre bleu nuit, double filet d'or, coins coupés (32 x 32, x3, marges de 36 px)."""
    size, cut = 32, 4
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def shape(inset):
        a, b, m = inset, inset + cut, size - 1
        return [(b, a), (m - b, a), (m - a, b), (m - a, m - b), (m - b, m - a), (b, m - a), (a, m - b), (a, b)]

    for inset, color in ((0, OUTLINE), (1, (214, 170, 70, 255)), (2, (156, 116, 42, 255)), (3, OUTLINE), (4, (12, 18, 42, 255)), (5, (96, 74, 34, 255)), (6, (12, 18, 42, 255))):
        d.polygon(shape(inset), fill=color)
    d.line([(cut + 2, 1), (size - cut - 3, 1)], fill=(255, 240, 160, 255))
    for x, y in ((3, 3), (size - 4, 3), (3, size - 4), (size - 4, size - 4)):       # un clou d'or dans chaque coin coupé
        d.point((x, y), fill=(255, 240, 160, 255))
    return img.resize((size * ZOOM, size * ZOOM), Image.NEAREST)


def inset_box():
    """Case en creux : fond plus sombre, ombre en haut, reflet en bas (12 x 12, x3, marges de 9 px)."""
    img = Image.new("RGBA", (12, 12), OUTLINE)
    d = ImageDraw.Draw(img)
    d.rectangle([1, 1, 10, 10], fill=(7, 10, 26, 255))
    d.line([(1, 1), (10, 1)], fill=(3, 4, 12, 255))
    d.line([(1, 11), (10, 11)], fill=(44, 58, 108, 255))
    d.line([(11, 1), (11, 11)], fill=(44, 58, 108, 255))
    return img.resize((36, 36), Image.NEAREST)


STAR = [".......#.......", ".......#.......", "......###......", "......###......", ".....#####.....", "###############", ".#############.",
        "..###########..", "...#########...", "...#########...", "..#####.#####..", "..####...####..", ".###.......###.", ".##.........##."]


def star(full):
    w, h = 15, 14
    img = Image.new("RGBA", (w + 2, h + 2), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(STAR):
        for x, ch in enumerate(row):
            if ch != "#":
                continue
            if full:
                c = (255, 244, 170) if (x + y < 12 and y < 8) else (214, 150, 40) if y >= 10 or x + y > 19 else (255, 206, 64)
            else:
                c = (22, 28, 54) if y < 7 else (34, 42, 76)
            px[x + 1, y + 1] = c + (255,)
    for y in range(h + 2):
        for x in range(w + 2):
            if px[x, y][3] == 0 and any(0 <= x + dx < w + 2 and 0 <= y + dy < h + 2 and px[x + dx, y + dy][3] and px[x + dx, y + dy] != OUTLINE for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUTLINE
    return img


END_ICONS = {
    "next": ["..#........", "..###......", "..#####....", "..#######..", "..########.", "..#########", "..########.", "..#######..", "..#####....", "..###......", "..#........"],
    "replay": ["...#####...", "..#######.#", ".###...####", ".##....####", "##....#####", "##.........", "##.......##", ".##.....##.", ".###...###.", "..#######..", "...#####..."],
    "menu": [".....#.....", "....###....", "...#####...", "..#######..", ".#########.", "###########", ".#########.", ".###...###.", ".###...###.", ".###...###.", ".###...###."],
}
TOMB = ["..#####..", ".#######.", ".###.###.", ".##...##.", ".###.###.", ".###.###.", ".#######.", ".#######.", "#########"]


def end_icon(rows):
    """Icône blanche (à teinter), contour sombre, 13 x 13."""
    n = len(rows) + 2
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == "#":
                px[x + 1, y + 1] = (255, 255, 255, 255)
    for y in range(n):
        for x in range(n):
            if px[x, y][3] == 0 and any(0 <= x + dx < n and 0 <= y + dy < n and px[x + dx, y + dy] == (255, 255, 255, 255) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUTLINE
    return img


# --- Le menu pause (Échap) : trois petits boutons carrés, Play, Menu, Reset (icônes blanches à teinter, 13 x 13).
PAUSE_ICONS = {
    "play": ["...........", "..#........", "..###......", "..#####....", "..######...", "..########.", "..######...", "..#####....", "..###......", "..#........", "..........."],
    "menu": [".....#..##.", "....###.##.", "...#######.", "..########.", ".#########.", "###########", ".#########.", ".##..#..##.", ".##.###.##.", ".##.###.##.", ".#########."],
}


def pause_screen():
    for name, rows in list(PAUSE_ICONS.items()) + [("reset", END_ICONS["replay"])]:   # Reset : la flèche de « Refaire »
        end_icon(rows).save(OUT_DIR / f"pause_{name}.png")
    for name, colors in STATES.items():                   # plaque carrée, sans les clous (trop près de l'icône)
        plate(*colors, W=18, H=18, rivets=False).save(OUT_DIR / f"pause_button_{name}.png")


def end_screen():
    frame().save(OUT_DIR / "fin_cadre.png")
    inset_box().save(OUT_DIR / "fin_case.png")
    star(True).save(OUT_DIR / "fin_etoile.png")
    star(False).save(OUT_DIR / "fin_etoile_vide.png")
    for name, rows in END_ICONS.items():
        end_icon(rows).save(OUT_DIR / f"fin_{name}.png")
    icon(TOMB, (170, 178, 204)).save(OUT_DIR / "hud_tomb.png")


def main():
    end_screen()
    pause_screen()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, (rows, color) in ICONS.items():
        icon(rows, color).save(OUT_DIR / f"hud_{name}.png")
    for name, colors in STATES.items():
        plate(*colors).save(OUT_DIR / f"menu_button_{name}.png")
    print("OK", len(STATES), "boutons")


if __name__ == "__main__":
    main()
