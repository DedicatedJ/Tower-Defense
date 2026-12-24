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

from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FLOOR = 200     # alpha below this is soft glow or shadow (as tools/artcut)
SMALL = 4       # shapes are found on a mask this much smaller

# heads: the head's center in each figure, as a share of the sheet's width
# grow: how much larger than the walk sheet the body was painted
# haze: a pale fog was painted behind the figures; cut harder and trim its rim
# fog: the same fog behind a figure in pale clothes, which the trim would eat:
#      only what is both pale and thinner than this alpha is cut away
# edit: the sheet was touched up by hand (art/manifest.md says how); read
#        <name>_edit.png
HEROES = {
    "galahad": {
        "map": {"grow": 1.10, "heads": [[.165, .500, .833], [.158, .500, .858],
            [.125, .473, .793], [.144, .481, .828]]},
        "fight": {"grow": 1.00, "heads": [[.122, .428, .787], [.151, .489, .815]]},
    },
    "celestia": {
        "map": {"grow": 1.03, "heads": [[.158, .503, .818], [.172, .505, .838],
            [.130, .487, .806], [.153, .498, .812]]},
        "fight": {"grow": 0.98, "heads": [[.148, .463, .812], [.156, .482, .813]]},
    },
    "seraphiel": {
        "map": {"grow": 1.02, "heads": [[.150, .498, .829], [.165, .506, .845],
            [.143, .477, .811], [.158, .495, .832]]},
        "fight": {"grow": 0.97, "heads": [[.150, .480, .805], [.177, .497, .835]]},
    },
    "malachi": {
        "map": {"grow": 1.03, "heads": [[.170, .507, .836], [.183, .480, .845],
            [.146, .498, .830], [.147, .483, .823]]},
        "fight": {"grow": 1.00, "haze": True, "heads": [[.160, .500, .820], [.171, .525, .818]]},
    },
    "morgana": {
        "map": {"grow": 1.03, "heads": [[.159, .506, .838], [.162, .495, .826],
            [.150, .483, .818], [.155, .488, .818]]},
        "fight": {"grow": 1.13, "heads": [[.146, .500, .850], [.168, .503, .841]]},
    },
    "vesper": {
        "map": {"grow": 1.02, "heads": [[.170, .500, .835], [.176, .503, .848],
            [.138, .465, .806], [.165, .495, .833]]},
        "fight": {"grow": 1.15, "heads": [[.158, .473, .773], [.155, .500, .823]]},
    },
    "ossian": {
        "map": {"grow": 1.02, "heads": [[.180, .513, .845], [.195, .515, .856],
            [.140, .447, .781], [.155, .485, .830]]},
        "fight": {"grow": 1.11, "heads": [[.138, .443, .786], [.153, .513, .806]]},
    },
    "zephyr": {
        "map": {"grow": 0.96, "heads": [[.180, .513, .838], [.188, .513, .844],
            [.128, .483, .818], [.153, .488, .826]]},
        "fight": {"grow": 0.95, "heads": [[.116, .490, .844], [.153, .504, .832]]},
    },
    "lyra": {
        "map": {"grow": 0.98, "heads": [[.161, .500, .827], [.150, .480, .811],
            [.161, .495, .821], [.147, .489, .814]]},
        "fight": {"grow": 1.06, "heads": [[.188, .510, .836], [.178, .521, .838]]},
    },
    "rowan": {
        "map": {"grow": 1.03, "heads": [[.150, .495, .818], [.146, .480, .814],
            [.191, .518, .845], [.165, .495, .823]]},
        "fight": {"grow": 1.04, "heads": [[.195, .496, .826], [.182, .536, .836]]},
    },
    "cassia": {
        "map": {"grow": 1.02, "edit": True, "heads": [[.157, .490, .822], [.142, .473, .822],
            [.187, .515, .827], [.157, .490, .825]]},
        "fight": {"grow": 1.05, "fog": 238, "edit": True, "heads": [[.200, .513, .845], [.185, .545, .827]]},
    },
    "torren": {
        "map": {"grow": 0.96, "heads": [[.158, .495, .842], [.172, .490, .853],
            [.142, .488, .803], [.155, .483, .828]]},
        "fight": {"grow": 0.94, "heads": [[.145, .484, .824], [.160, .524, .830]]},
    },
}


def solid(path, haze=False, fog=None):
    img = Image.open(path).convert("RGBA")
    floor = 235 if haze else FLOOR
    if fog:
        r, g, b, a = img.split()
        low, high = ImageChops.darker(ImageChops.darker(r, g), b), ImageChops.lighter(ImageChops.lighter(r, g), b)
        cut = ImageChops.multiply(low.point(lambda v: 255 if v > 196 else 0), a.point(lambda v: 255 if v < fog else 0))
        cut = ImageChops.multiply(cut, ImageChops.subtract(high, low).point(lambda v: 255 if v < 34 else 0))
        img.paste((0, 0, 0, 0), (0, 0), cut)
    img.putalpha(img.getchannel("A").point(lambda a: 255 if a >= floor else 0))
    if haze:
        trim(img)
    return img


def trim(img):
    """Peel pale grey pixels off the outline, at most 14 deep."""
    px, (w, h) = img.load(), img.size

    def pale(x, y):
        r, g, b, a = px[x, y]
        return a and min(r, g, b) > 150 and max(r, g, b) - min(r, g, b) < 26

    rim = [(x, y) for y in range(1, h - 1) for x in range(1, w - 1) if pale(x, y)
           and not (px[x - 1, y][3] and px[x + 1, y][3] and px[x, y - 1][3] and px[x, y + 1][3])]
    for _ in range(14):
        for p in rim:
            px[p] = (0, 0, 0, 0)
        rim = list({q for x, y in rim for q in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))
                    if 0 < q[0] < w - 1 and 0 < q[1] < h - 1 and pale(*q)})


def tip(alpha, row, rows):
    """Where the weapon ends in a strike frame: the figure's furthest point
    the way it faces (down and up: the head's line, chest high and overhead)."""
    x0, y0, x1, y1 = alpha.getbbox()
    facing = "left" if rows == 2 else ("down", "right", "left", "up")[row]
    if facing in ("down", "up"):
        return alpha.width // 2, y0 + round((y1 - y0) * (0.55 if facing == "down" else 0.1))
    x = x0 if facing == "left" else x1 - 1
    ys = [y for y in range(y0, y1) if alpha.getpixel((x, y)) or alpha.getpixel((x + (2 if facing == "left" else -2), y))]
    return x, sum(ys) // len(ys)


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


def cut(hero, src, out, spec, scale, figure):
    heads = spec["heads"]
    name = src.replace(".png", "_edit.png") if spec.get("edit") else src
    img = solid(os.path.join(ROOT, "art/incoming", name), spec.get("haze"), spec.get("fog"))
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
    alpha, tips = sheet.getchannel("A"), []
    for r in range(rows):
        tx, ty = tip(alpha.crop((fw, r * fh, 2 * fw, (r + 1) * fh)), r, rows)
        tips.append("{ %d, %d }" % (tx - fw // 2, ty - foot))
    path = os.path.join(ROOT, "sprites/heroes", out, hero)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.save(path + ".png", optimize=True)
    with open(path + ".lua", "w") as f:
        f.write("-- Generated by tools/artkit/attack_sheets.py from %s. Do not edit.\n" % src)
        f.write("-- tips: the weapon's end in each row's strike frame, from the foot point\n")
        f.write("return { frameW = %d, frameH = %d, cols = %d, rows = %d, footX = %d, footY = %d, figureH = %d,\n"
                "    tips = { %s } }\n" % (fw, fh, cols, rows, fw // 2, foot, figure, ", ".join(tips)))
    print("%-24s %dx%d, %d by %d frames" % (out + "/" + hero, sheet.width, sheet.height, cols, rows))


def main():
    for hero in sys.argv[1:] or sorted(HEROES):
        h, tall = HEROES[hero], walk_height(hero)
        cut(hero, "hero_%s_attack_v1.png" % hero, "attack", h["map"], 96 / tall / h["map"]["grow"], 96)
        cut(hero, "hero_%s_fight_attack_v1.png" % hero, "fight/attack", h["fight"],
            300 / tall / h["fight"]["grow"], 300)


if __name__ == "__main__":
    main()
