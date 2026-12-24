#!/usr/bin/env python3
"""Champion attack sheets: the map's swing and the boss fight's swing and cast.

tools/artcut scales a sheet by its tallest figure and pins it by the head,
which a raised sword breaks. Here the body scale comes from the champion's
walk sheet (its height, times how much larger the attack sheet was painted)
and each figure is pinned by the spot named in HEROES: the head's center line
and the lowest pixel, as the walk sheet is.

  python3 tools/artkit/attack_sheets.py [hero ...]     (default: every hero below)

Reads art/incoming/hero_<id>_v1.png (the walk sheet, for the scale),
hero_<id>_attack_v1.png (4 rows of 3: down, right, left, up; wind up, strike,
follow through) and hero_<id>_fight_attack_v1.png (2 rows of 3, facing left:
the swing, the cast). The originals are kept locally; art/manifest.md has the
job ids. Writes sprites/heroes/attack/<id> and sprites/heroes/fight/attack/<id>
(.png and .lua). Needs Pillow.
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FLOOR = 200     # alpha below this is soft glow or shadow (as tools/artcut)
SMALL = 4       # shapes are found on a mask this much smaller

# heads: the head's center in each figure, as a share of the sheet's width
# grow: how much larger than the walk sheet the body was painted (head widths)
HEROES = {
    "galahad": {
        "map": {"grow": 1.10, "heads": [[.165, .500, .833], [.158, .500, .858], [.125, .473, .793], [.144, .481, .828]]},
        "fight": {"grow": 1.00, "heads": [[.122, .428, .787], [.151, .489, .815]]},
    },
}


def solid(path):
    img = Image.open(path).convert("RGBA")
    img.putalpha(img.getchannel("A").point(lambda a: 255 if a >= FLOOR else 0))
    return img


def shapes(img, count):
    """The `count` largest connected shapes, each as (box, full-size mask)."""
    w, h = img.width // SMALL + 1, img.height // SMALL + 1
    mask = Image.new("L", (w * SMALL, h * SMALL))
    mask.paste(img.getchannel("A"))
    small = mask.resize((w, h), Image.BOX).point(lambda a: 255 if a >= 64 else 0).convert("I")
    px, found, label = small.load(), [], 1000
    for y in range(h):
        for x in range(w):
            if px[x, y] == 255:
                ImageDraw.floodfill(small, (x, y), label)
                found.append(label)
                label += 1
    data = [px[x, y] for y in range(h) for x in range(w)]
    area = dict.fromkeys(found, 0)
    for v in data:
        if v:
            area[v] += 1
    keep = sorted(found, key=lambda v: -area[v])[:count]
    if len(keep) < count or area[keep[-1]] < area[keep[0]] * 0.25:
        sys.exit("expected %d figures; check the sheet by eye" % count)
    out = []
    for v in keep:
        m = Image.new("L", (w, h))
        m.putdata([255 if d == v else 0 for d in data])
        grown = Image.new("L", (w + 2, h + 2))      # one cell wider, for the soft rim
        for dx in range(3):
            for dy in range(3):
                grown.paste(255, (dx, dy), m)
        full = grown.crop((1, 1, w + 1, h + 1)).resize((w * SMALL, h * SMALL), Image.NEAREST).crop((0, 0) + img.size)
        only = Image.composite(img.getchannel("A"), Image.new("L", img.size), full)
        out.append((only.getbbox(), only))
    return out


def walk_height(hero):
    """The walk sheet's tallest figure, in source pixels (what artcut scales by)."""
    figs = shapes(solid(os.path.join(ROOT, "art/incoming/hero_%s_v1.png" % hero)), 12)
    return max(b[3] - b[1] for b, _ in figs)


def cut(hero, src, out, heads, scale, figure):
    img = solid(os.path.join(ROOT, "art/incoming", src))
    rows, cols = len(heads), len(heads[0])
    figs = sorted(shapes(img, rows * cols), key=lambda f: f[0][1] + f[0][3])
    grid = [sorted(figs[r * cols:(r + 1) * cols], key=lambda f: f[0][0] + f[0][2]) for r in range(rows)]
    half = up = 0
    for r in range(rows):
        for c in range(cols):
            (x0, y0, x1, y1), _ = grid[r][c]
            ax = heads[r][c] * img.width
            if not x0 < ax < x1:
                sys.exit("%s row %d figure %d: the head is outside the figure" % (src, r + 1, c + 1))
            half, up = max(half, ax - x0, x1 - ax), max(up, y1 - y0)
    pad = 4
    fw, fh = 2 * (round(half * scale) + pad), round(up * scale) + 2 * pad
    foot = fh - pad
    sheet = Image.new("RGBA", (fw * cols, fh * rows))
    for r in range(rows):
        for c in range(cols):
            (x0, y0, x1, y1), mask = grid[r][c]
            fig = Image.new("RGBA", img.size)
            fig.paste(img, (0, 0), mask)
            fig = fig.crop((x0, y0, x1, y1))
            size = (max(1, round(fig.width * scale)), max(1, round(fig.height * scale)))
            fig = fig.resize(size, Image.LANCZOS)
            x = c * fw + fw // 2 - round((heads[r][c] * img.width - x0) * scale)
            sheet.paste(fig, (x, r * fh + foot - size[1]))
    path = os.path.join(ROOT, "sprites/heroes", out, hero)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.save(path + ".png", optimize=True)
    with open(path + ".lua", "w") as f:
        f.write("-- Generated by tools/artkit/attack_sheets.py from %s. Do not edit.\n" % src)
        f.write("return { frameW = %d, frameH = %d, cols = %d, rows = %d, footX = %d, footY = %d, figureH = %d }\n"
                % (fw, fh, cols, rows, fw // 2, foot, figure))
    print("%-24s %dx%d, %d by %d frames" % (out + "/" + hero, sheet.width, sheet.height, cols, rows))


def main():
    for hero in sys.argv[1:] or sorted(HEROES):
        h, tall = HEROES[hero], walk_height(hero)
        cut(hero, "hero_%s_attack_v1.png" % hero, "attack", h["map"]["heads"], 96 / tall / h["map"]["grow"], 96)
        cut(hero, "hero_%s_fight_attack_v1.png" % hero, "fight/attack", h["fight"]["heads"],
            300 / tall / h["fight"]["grow"], 300)


if __name__ == "__main__":
    main()
