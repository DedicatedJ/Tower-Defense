#!/usr/bin/env python3
"""The hero creator's figures: walk, swing and cast, with their hair masks.

  python3 tools/artkit/creator_sheets.py [figure ...]     (default: every figure below)

A created hero has six bodies per class (male and female, three looks) and
three hair shades, so the shade is not painted: the game tints the hair when it
loads a sheet (systems/hair.lua), and needs to know where the hair is. This
cuts each figure's three sheets exactly as attack_sheets.py does (by head and
feet, one body scale) and cuts the hair mask with them.

Reads art/incoming/hero_<figure>_v1.png, _attack_v1.png and
_fight_attack_v1.png (kept locally, job ids in art/manifest.md) and the hair
masks art/hair/<figure>[_attack|_fight_attack].png (half size, in git).
Writes, under sprites/heroes: <figure>, fight/<figure>, attack/<figure> and
fight/attack/<figure> (.png and .lua), and each one's mask in hair/. Needs Pillow.
"""
import os
import sys

from PIL import Image

import attack_sheets as cutter

ROOT = cutter.ROOT
PAD = 4

# walk, map, fight: the head's center in each figure, as a share of the
# sheet's width. grow: how much larger than the walk sheet each was painted.
# even: the walk sheet's rows were painted at different sizes; bring each row
# to the tallest one's height.
FIGURES = {
    "radiant_tank_m1": {"grow": (1.04, 0.97),
        "walk": [[.155, .501, .836], [.166, .491, .844], [.142, .491, .815], [.158, .500, .835]],
        "map": [[.137, .495, .833], [.159, .490, .850], [.127, .478, .807], [.139, .478, .825]],
        "fight": [[.146, .499, .817], [.167, .525, .846]]},
    "radiant_tank_m2": {"grow": (1.00, 1.02),
        "walk": [[.149, .497, .837], [.145, .488, .832], [.149, .499, .839], [.163, .499, .842]],
        "map": [[.159, .500, .828], [.151, .434, .821], [.144, .509, .819], [.144, .460, .836]],
        "fight": [[.152, .499, .832], [.175, .500, .845]]},
    "radiant_tank_m3": {"grow": (1.05, 1.04),
        "walk": [[.151, .498, .841], [.159, .495, .847], [.148, .496, .830], [.157, .500, .835]],
        "map": [[.161, .500, .845], [.162, .494, .842], [.143, .492, .828], [.144, .491, .820]],
        "fight": [[.145, .474, .801], [.166, .522, .846]]},
    "radiant_tank_f1": {"grow": (1.04, 1.03),
        "walk": [[.145, .499, .839], [.141, .491, .836], [.142, .490, .835], [.155, .502, .839]],
        "map": [[.140, .500, .840], [.147, .488, .843], [.131, .485, .818], [.144, .485, .830]],
        "fight": [[.152, .493, .817], [.159, .515, .827]]},
    "radiant_tank_f2": {"grow": (1.12, 1.01),
        "walk": [[.156, .499, .824], [.148, .482, .822], [.144, .483, .811], [.162, .508, .835]],
        "map": [[.169, .475, .806], [.169, .452, .838], [.151, .490, .807], [.151, .478, .836]],
        "fight": [[.165, .509, .810], [.175, .527, .834]]},
    "radiant_tank_f3": {"grow": (0.95, 0.93), "even": True,
        "walk": [[.151, .495, .838], [.151, .493, .843], [.147, .484, .826], [.151, .496, .838]],
        "map": [[.148, .502, .843], [.148, .499, .848], [.141, .488, .826], [.149, .484, .845]],
        "fight": [[.175, .508, .818], [.181, .517, .833]]},
}


def cut(figure, suffix, out, heads, scale, height, only=None, even=False):
    """One sheet and its mask. only: keep this row alone (counted from 1)."""
    src = "hero_%s%s_v1.png" % (figure, suffix)
    img = cutter.solid(os.path.join(ROOT, "art/incoming", src))
    hair = Image.open(os.path.join(ROOT, "art/hair", figure + suffix + ".png")).convert("L").resize(img.size, Image.BICUBIC)
    rows, cols = len(heads), len(heads[0])
    figs = sorted(cutter.shapes(img, rows * cols), key=lambda f: f[0][1] + f[0][3])
    grid = [sorted(figs[r * cols:(r + 1) * cols], key=lambda f: f[0][0] + f[0][2]) for r in range(rows)]
    use = [only - 1] if only else range(rows)
    tall = [max(f[0][3] - f[0][1] for f in row) for row in grid]
    scales = [scale * (max(tall) / t if even else 1) for t in tall]
    half = up = 0
    for r in use:
        for c in range(cols):
            (x0, y0, x1, y1), _ = grid[r][c]
            ax = heads[r][c] * img.width
            if not x0 < ax < x1:
                sys.exit("%s row %d figure %d: the head is outside the figure" % (src, r + 1, c + 1))
            half, up = max(half, (ax - x0) * scales[r], (x1 - ax) * scales[r]), max(up, (y1 - y0) * scales[r])
    fw, fh = 2 * (round(half) + PAD), round(up) + 2 * PAD
    foot, n = fh - PAD, len(use)
    sheet, mask = Image.new("RGBA", (fw * cols, fh * n)), Image.new("L", (fw * cols, fh * n))
    for i, r in enumerate(use):
        for c in range(cols):
            (x0, y0, x1, y1), shape = grid[r][c]
            fig = Image.new("RGBA", img.size)
            fig.paste(img, (0, 0), shape)
            size = (max(1, round((x1 - x0) * scales[r])), max(1, round((y1 - y0) * scales[r])))
            at = (c * fw + fw // 2 - round((heads[r][c] * img.width - x0) * scales[r]), i * fh + foot - size[1])
            sheet.paste(fig.crop((x0, y0, x1, y1)).resize(size, Image.LANCZOS), at)
            mask.paste(hair.crop((x0, y0, x1, y1)).resize(size, Image.BOX), at)
    path = os.path.join(ROOT, "sprites/heroes", out)
    for p, im in ((path, sheet), (os.path.join(ROOT, "sprites/heroes/hair", out), mask)):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        if im is mask:
            im = im.point(lambda v: 0 if v < 8 else min(255, (v + 8) // 17 * 17))    # 16 steps: a small file
        im.save(p + ".png", optimize=True)
    extra = ""
    if suffix:
        alpha, tips = sheet.getchannel("A"), []
        for r in range(rows):
            tx, ty = cutter.tip(alpha.crop((fw, r * fh, 2 * fw, (r + 1) * fh)), r, rows)
            tips.append("{ %d, %d }" % (tx - fw // 2, ty - foot))
        extra = ",\n    tips = { %s }" % ", ".join(tips)
    elif not only:
        extra = ",\n    anchor = \"feet\", topY = %d, rowFacing = { \"toward\", \"right\", \"left\", \"away\" }" % PAD
    with open(path + ".lua", "w") as f:
        f.write("-- Generated by tools/artkit/creator_sheets.py from %s. Do not edit.\n" % src)
        f.write("return { frameW = %d, frameH = %d, cols = %d, rows = %d, footX = %d, footY = %d, figureH = %d%s }\n"
                % (fw, fh, cols, n, fw // 2, foot, height, extra))
    print("%-36s %dx%d" % (out, sheet.width, sheet.height))


def main():
    for figure in sys.argv[1:] or sorted(FIGURES):
        f, tall = FIGURES[figure], cutter.walk_height(figure)
        cut(figure, "", figure, f["walk"], 96 / tall, 96, even=f.get("even"))
        cut(figure, "", "fight/" + figure, f["walk"], 300 / tall, 300, only=3, even=f.get("even"))
        cut(figure, "_attack", "attack/" + figure, f["map"], 96 / tall / f["grow"][0], 96)
        cut(figure, "_fight_attack", "fight/attack/" + figure, f["fight"], 300 / tall / f["grow"][1], 300)


if __name__ == "__main__":
    main()
