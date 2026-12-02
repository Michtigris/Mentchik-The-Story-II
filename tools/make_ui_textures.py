"""Génère les boutons du menu en pixel art : img/ui/menu_button_<etat>.png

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


def plate(fill, light, shade, gold, gold_light):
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
    for x in (5, W - 6):                                              # un clou d'or de chaque côté
        d.point((x, H // 2), fill=gold_light + (255,))
        d.point((x, H // 2 - 1), fill=gold + (255,))
        d.point((x, H // 2 + 1), fill=gold + (255,))
    return img.resize((W * ZOOM, H * ZOOM), Image.NEAREST)


# Icônes du bandeau de jeu (9 x 9, agrandies x2) : niveau, temps, morts, score.
ICONS = {
    "level": (["..#......", "..##.....", "..####...", "..######.", "..####...", "..##.....", "..#......", "..#......", ".###....."], (255, 120, 90)),
    "time": (["..#####..", ".#.....#.", "#...#...#", "#...#...#", "#...###.#", "#.......#", "#.......#", ".#.....#.", "..#####.."], (150, 220, 255)),
    "deaths": ([".#######.", "#########", "#..###..#", "#..###..#", "####.####", ".#######.", "..#.#.#..", "..#.#.#..", "........."], (236, 236, 244)),
    "score": (["....#....", "....#....", "...###...", "#########", ".#######.", "..#####..", "..#####..", ".###.###.", ".#.....#."], (255, 214, 80)),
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


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, (rows, color) in ICONS.items():
        icon(rows, color).save(OUT_DIR / f"hud_{name}.png")
    for name, colors in STATES.items():
        plate(*colors).save(OUT_DIR / f"menu_button_{name}.png")
    print("OK", len(STATES), "boutons")


if __name__ == "__main__":
    main()
