# Map tracing (roadmap step 8): measure a painted road on its curb stones.
# Road centre and width on a painting: the curb stones are the bright,
# saturated pixels; the road runs between the outermost curb pixels near the
# guide line. Usage: curbs.py painting.jpg mire|frost "[paths]"
import sys, statistics as st
from PIL import Image
U = 60
src, biome, paths = sys.argv[1], sys.argv[2], eval(sys.argv[3])
im = Image.open(src).convert('RGB'); px = im.load(); W, H = im.size
def curb(x, y):
    r, g, b = px[x, y]; br = (r + g + b) / 3; sat = max(r, g, b) - min(r, g, b)
    if biome == 'mire': return br >= 70 and sat >= 45
    if biome == 'frost': return br <= 175 and sat <= 30
def edges(fixed, lo, hi, horiz):
    on = []
    for t in range(int(lo), int(hi)):
        x, y = (fixed, t) if horiz else (t, fixed)
        if 0 <= x < W and 0 <= y < H and curb(x, y): on.append(t)
    if len(on) < 4: return None
    return on[0], on[-1]
for p in paths:
    for a, b in zip(p, p[1:]):
        horiz = a[1] == b[1]
        if horiz:
            lo, hi = sorted((max(0, a[0]), min(31.4, b[0])))
        else:
            lo, hi = sorted((max(0, a[1]), min(18, b[1])))
        cs, ws = [], []
        for k in range(1, 12):
            t = lo + (hi - lo) * (0.15 + 0.7 * k / 12)
            fixed = a[1] if horiz else a[0]
            r = edges(int(t * U), (fixed - 1.4) * U, (fixed + 1.4) * U, horiz)
            if r and 50 < r[1] - r[0] < 130:
                cs.append((r[0] + r[1]) / 2 / U); ws.append((r[1] - r[0]) / U * 32)
        tag = 'H y' if horiz else 'V x'
        print('%s=%5.2f %5.1f..%5.1f -> %.2f  width %.1f wpx (n=%d, spread %.2f)' % (
            tag, a[1] if horiz else a[0], lo, hi, st.median(cs) if cs else -1, st.median(ws) if ws else -1,
            len(cs), (max(cs) - min(cs)) if cs else 0))
