"""Génère les icônes du butin du Gardien en pixel art, dans img/loot :

  cost.png : le point de coût. Une petite pièce d'or ronde, un point en relief au milieu. Ni facettes ni verre :
             rien d'un vitrail ; petite et ronde : rien d'un bouclier.
  attack.png : +1 attaque. Une épée en diagonale, lame d'acier, garde et poignée orange (la couleur du butin).
  speed.png : vitesse d'attaque x2. Un double chevron vert « >> » : ça va deux fois plus vite.

Même facture que les icônes de img/fx (icon_boss, gem) : peu de couleurs, contour noir d'un pixel.
Usage : python tools/make_loot_icons.py [--sheet apercu.png]
"""
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "img" / "loot"
CLEAR = (0, 0, 0, 0)
OUT = (16, 16, 22, 255)
GOLD = {
    "D": (122, 70, 22, 255),     # creux, ombre
    "d": (178, 112, 30, 255),    # flanc dans l'ombre
    "G": (226, 166, 48, 255),    # or
    "Y": (250, 206, 86, 255),    # or au soleil
    "L": (255, 236, 150, 255),   # arête éclairée
    "W": (255, 252, 226, 255),   # reflet
}

# Petite pièce d'or ronde (lumière en haut à gauche), un point en relief au milieu : de la monnaie, pas un bouclier.
COST = [
    "..LLLLL..",
    ".LYYYYYG.",
    "LYYYYYYGd",
    "LYYLWGYGd",
    "LYYWYdYGd",
    "LYYGddYGd",
    "LYYYYYGGd",
    ".GGGGGGd.",
    "..ddddd..",
]

STEEL = {
    "W": (250, 252, 255, 255),   # fil de la lame, au soleil
    "S": (196, 206, 222, 255),   # acier
    "s": (118, 128, 152, 255),   # acier dans l'ombre
    "H": (255, 150, 70, 255),    # garde
    "h": (180, 84, 34, 255),     # garde dans l'ombre, poignée
    "P": (255, 214, 120, 255),   # pommeau
}
# Épée en diagonale : pointe en haut à droite, garde en travers, poignée et pommeau en bas à gauche.
ATTACK = [
    "...........WW",
    "..........WSs",
    ".........WSs.",
    "........WSs..",
    ".......WSs...",
    "......WSs....",
    ".....WSs.....",
    "..H.WSs......",
    "...HSs.......",
    "...hHH.......",
    "..hh.hH......",
    ".hh..........",
    "PP...........",
    "PP...........",
]

GREEN = {
    "L": (226, 255, 190, 255),   # arête éclairée
    "G": (150, 232, 96, 255),    # vert
    "g": (70, 150, 50, 255),     # flanc dans l'ombre
}
# Double chevron : deux pointes vers l'avant.
SPEED = [
    "LL.....LL.....",
    "GLL....GLL....",
    ".GGL....GGL...",
    "..GGL....GGL..",
    "...GGG....GGG.",
    "....GGg....GGg",
    "...GGg....GGg.",
    "..GGg....GGg..",
    ".GGg....GGg...",
    "Ggg....Ggg....",
    "gg.....gg.....",
]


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


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    images = {"cost": icon(COST, GOLD), "attack": icon(ATTACK, STEEL), "speed": icon(SPEED, GREEN)}
    for name, image in images.items():
        image.save(OUT_DIR / f"{name}.png")
    if "--sheet" in sys.argv:
        path = Path(sys.argv[sys.argv.index("--sheet") + 1])
        sheet = Image.new("RGBA", (200 * len(images), 200), (40, 44, 60, 255))
        for i, image in enumerate(images.values()):
            big = image.resize((image.width * 11, image.height * 11), Image.NEAREST)
            sheet.paste(big, (i * 200 + 12, 12), big)
        sheet.save(path)


if __name__ == "__main__":
    main()
