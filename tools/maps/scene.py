# Fits a boss fight scene to the stage (states/boss_fight_jrpg.lua): the
# painted floor has to start above the back party member's feet (y 262 of
# 720). Cuts `top` px of sky, then squeezes everything above the floor line
# `base` into `to` px and stretches the floor to the bottom edge.
# Usage: scene.py painting.png out.jpg top base to   (px at 1920x1080)
import sys
from PIL import Image
src, out, top, base, to = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:6])
im = Image.open(src).convert('RGB')
W, H = im.size
k = H / 1080
res = Image.new('RGB', (1920, 1080))
res.paste(im.crop((0, int(top * k), W, int(base * k))).resize((1920, to), Image.LANCZOS), (0, 0))
res.paste(im.crop((0, int(base * k), W, H)).resize((1920, 1080 - to), Image.LANCZOS), (0, to))
res.save(out, quality=88)
