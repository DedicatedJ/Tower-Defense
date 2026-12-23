# Moves a painted map onto the road the game already has, so the level data
# (and the balance) stays as it is. For maps whose road runs are all square
# to the edges: each painted run is measured (brown earth between its curbs),
# its band is shifted onto the game's line, and only the grass between the
# bands is stretched or squeezed. Made for Celestial Citadel (2026-12-23).
# Usage: align.py painting.png out.jpg "[rows]" "[columns]"
#   each run is (search from, search to, span from, span to, game line), in
#   px at 1920x1080: rows search down inside a span of x, columns the reverse
import sys
import numpy as np
from PIL import Image
src, out, rows, cols = sys.argv[1], sys.argv[2], eval(sys.argv[3]), eval(sys.argv[4])
W, H = 1920, 1080
PAD = 24    # px each side of the earth that move with it (curb and shadow)
full = Image.open(src).convert('RGB')
a = np.asarray(full.resize((W, H), Image.LANCZOS)).astype(float)
road = (a[..., 0] > a[..., 1] * 1.45) & (a[..., 0] > 70)
def curve(runs, size, axis):
    s, d = [0], [0]
    for lo, hi, c0, c1, line in runs:
        on = np.where((road[lo:hi, c0:c1].mean(1) if axis == 0 else road[c0:c1, lo:hi].mean(0)) > 0.5)[0]
        e0, e1 = lo + on[0], lo + on[-1] + 1
        shift = line - (e0 + e1) / 2
        print('%s %4d: painted %.1f, shift %+.1f, earth %d px' % ('xy'[axis == 0], line, (e0 + e1) / 2, shift, e1 - e0))
        s += [e0 - PAD, e1 + PAD]; d += [e0 - PAD + shift, e1 + PAD + shift]
    s.append(size); d.append(size)
    assert all(np.diff(s) > 0) and all(np.diff(d) > 0), 'two bands overlap'
    return np.interp(np.arange(size) + 0.5, d, s)
def sample(img, at, axis):
    size, n, total = len(at), img.shape[axis], 0
    for tap in (-0.375, -0.125, 0.125, 0.375):
        q = np.interp(np.arange(size) + 0.5 + tap, np.arange(size) + 0.5, at) * n / size - 0.5
        q = np.clip(q, 0, n - 1.001); i = q.astype(int)
        f = (q - i).astype(np.float32).reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
        total = total + np.take(img, i, axis) * (1 - f) + np.take(img, i + 1, axis) * f
    return total / 4
big = np.asarray(full).astype(np.float32)
res = sample(sample(big, curve(rows, H, 0), 0), curve(cols, W, 1), 1)
Image.fromarray(np.clip(res + 0.5, 0, 255).astype('uint8')).save(out, quality=90)
