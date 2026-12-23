"""Paints the inside of the egg you hatch from: its blood vessels, and how it breaks.

blender -b -P blender/scripts/build_egg_textures.py -- godot/assets/egg [preview folder]
Both pictures share one layout: straight ahead is the middle, up is up, right is right, and distance from the middle
is 2 sin(angle / 2), out to HALF. godot/scripts/hatch.gd reads them.
  inside.png  R vessels, G deep blurred vessels, B mottling
  breaks.png  R distance to the light (.5 = the edge, more = further into the shell), G when it opens, B distance to a hole
"""
import math
import os
import random
import sys

import bpy
import numpy as np

SIZE, HALF, REACH = 2048, 1.73, .10
A = np.linspace(-HALF, HALF, SIZE, endpoint=False, dtype="f") + HALF / SIZE


def window(lo, hi, pad):
    i = [int(np.clip((v + HALF) / (2 * HALF) * SIZE, 0, SIZE)) for v in (lo[0] - pad, hi[0] + pad, lo[1] - pad, hi[1] + pad)]
    return slice(i[2], i[3]), slice(i[0], i[1])


def capsule(a, b, pad):
    """Distance to a line from a to b, and how far along it, for the pixels nearby."""
    w = window((min(a[0], b[0]), min(a[1], b[1])), (max(a[0], b[0]), max(a[1], b[1])), pad)
    x, y = np.meshgrid(A[w[1]], A[w[0]])
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = np.clip(((x - a[0]) * dx + (y - a[1]) * dy) / max(dx * dx + dy * dy, 1e-12), 0, 1)
    return w, np.hypot(x - a[0] - t * dx, y - a[1] - t * dy), t


def blur(a, px):
    k = np.exp(-.5 * (np.arange(-3 * px, 3 * px + 1) / px) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        f = np.fft.rfft(a, axis=ax)
        kern = np.zeros(a.shape[ax])
        kern[:len(k)] = k
        kern = np.fft.rfft(np.roll(kern, -3 * px))
        a = np.fft.irfft(f * (kern[:, None] if ax == 0 else kern[None]), n=a.shape[ax], axis=ax)
    return a


# ---------- vessels ----------
class Vessels:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.img = np.zeros((SIZE, SIZE), "f")
        self.deep = np.zeros((SIZE, SIZE), "f")
        self.taken = np.zeros((700, 700), bool)              # where a vessel already runs: they seldom cross

    def draw(self, pts, w0, w1, dark, img=None):
        img = self.img if img is None else img
        n = len(pts) - 1
        for i in range(n):
            wa, wb = w0 + (w1 - w0) * i / n, w0 + (w1 - w0) * (i + 1) / n
            w, d, t = capsule(pts[i], pts[i + 1], max(wa, wb) + .006)
            r = wa + (wb - wa) * t
            edge = .0016 + .22 * r
            v = np.clip((r + edge * .5 - d) / edge, 0, 1)
            v = v * v * (3 - 2 * v) * (.80 + .20 * np.clip(1 - d / np.maximum(r, 1e-6), 0, 1)) * dark
            np.maximum(img[w], v, out=img[w])

    def cell(self, p):
        return tuple(int(np.clip((v + HALF) / (2 * HALF) * 700, 0, 699)) for v in (p[1], p[0]))

    def claim(self, pts, w):
        k = max(1, int(w * 200) + 1)
        for a, b in zip(pts, pts[1:]):
            for u in (0, .25, .5, .75):
                y, x = self.cell((a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u))
                self.taken[max(0, y - k):y + k + 1, max(0, x - k):x + k + 1] = True

    def clear(self, pts, skip):
        """The line up to where it would run into another."""
        for i in range(skip, len(pts)):
            if self.taken[self.cell(pts[i])]:
                return pts[:i]
        return pts

    def path(self, p, a, length, curl, wiggle=0.0, step=.022):
        """A smooth wandering line; wiggle adds the tight bends of the finest vessels."""
        r, pts, bend, ph = self.rng, [p], 0.0, self.rng.random() * 6
        for i in range(max(3, int(length / step))):
            bend = bend * .86 + r.gauss(0, curl) * .5
            a += bend * step * 10
            h = a + wiggle * math.sin(ph + i * .62) + wiggle * .5 * math.sin(ph * 2 + i * 1.13)
            p = (p[0] + math.cos(h) * step, p[1] + math.sin(h) * step)
            pts.append(p)
        return pts, a

    def grow(self, p, a, w, depth):
        """A vessel that thins as it goes, giving off finer ones at sharp angles, most of them to one side."""
        r = self.rng
        if w < .0011 or max(abs(p[0]), abs(p[1])) > HALF:
            return
        length = (.20 + 58 * w) * r.uniform(.75, 1.3)
        fine = w < .0026
        pts, end = self.path(p, a, length, .085 if not fine else .07, .75 if fine and r.random() < .55 else 0, .022 if not fine else .010)
        full, start = len(pts), max(3, int(.022 + w * 30) + 2)
        pts = self.clear(pts, start)
        if len(pts) < 5:
            return
        self.claim(pts, w)
        goes_on = depth < 4 and len(pts) == full
        self.draw(pts, w, w * (.62 if goes_on else .16), .62 + .38 * min(1, w / .008))
        side = r.choice((-1, 1))
        n = max(0 if fine else 1, int(length / (.13 if not fine else .30)))
        for i in range(n):
            q = pts[int((i + r.random()) / n * (len(pts) - 2)) + 1]
            s = side if r.random() < .74 else -side
            k = pts.index(q)
            along = math.atan2(q[1] - pts[k - 1][1], q[0] - pts[k - 1][0])
            self.grow(q, along + s * r.uniform(.45, .85), w * r.uniform(.30, .50), depth + 1)
        if goes_on:
            for s in (-1, 1):
                self.grow(pts[-1], end + s * r.uniform(.16, .42), w * .62 * r.uniform(.66, .95), depth + 1)

    def trunk(self, keys, w0, w1):
        """A great vessel through the given points; returns points along it with their directions."""
        P = np.array([keys[0]] + keys + [keys[-1]], float)
        pts = []
        for i in range(1, len(P) - 2):
            for u in np.linspace(0, 1, 26, endpoint=False):
                a, b, c, d = P[i - 1:i + 3]
                pts.append(tuple(.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3)))
        jit = [(x + .004 * math.sin(i * .37), y + .004 * math.sin(i * .29 + 1)) for i, (x, y) in enumerate(pts)]
        self.draw(jit, w0, w1, 1)
        self.claim(jit, w0)
        return jit, w0, w1

    def sprout(self, jit, w0, w1):
        for i in range(5, len(jit) - 1, 8):
            w = w0 + (w1 - w0) * i / len(jit)
            a = math.atan2(jit[i][1] - jit[i - 1][1], jit[i][0] - jit[i - 1][0])
            self.grow(jit[i], a + self.rng.choice((-1, 1)) * self.rng.uniform(.40, .80), w * self.rng.uniform(.26, .50), 1)


def inside():
    v = Vessels(21)
    great = []
    # one great vessel across the top, one falling from it, others coming in from the edges
    great.append(v.trunk([(1.7, .86), (.95, .52), (.42, .46), (-.30, .60), (-1.0, .52), (-1.7, .70)], .024, .015))
    great.append(v.trunk([(.42, .46), (.36, .10), (.46, -.18), (.16, -.52), (.02, -1.0), (-.2, -1.7)], .0135, .008))
    great.append(v.trunk([(-1.7, -.30), (-1.05, -.34), (-.62, -.12), (-.34, .20), (-.30, .60)], .016, .008))
    great.append(v.trunk([(1.7, -.62), (1.15, -.50), (.86, -.12), (.95, .52)], .015, .007))
    great.append(v.trunk([(.10, 1.7), (.02, 1.15), (-.30, .60)], .013, .009))
    great.sort(key=lambda g: -g[1])
    for g in great:
        v.sprout(*g)
    d = v.deep                                           # a few more, further back and out of focus
    for keys, w in (([(-1.7, .1), (-.7, .28), (.1, -.05), (.9, -.85), (1.2, -1.7)], .021), ([(-.9, -1.7), (-.72, -.8), (-.15, -.28), (.62, .22), (1.7, .3)], .015)):
        P = np.array([keys[0]] + keys + [keys[-1]], float)
        pts = []
        for i in range(1, len(P) - 2):
            for u in np.linspace(0, 1, 20, endpoint=False):
                a, b, c, e = P[i - 1:i + 3]
                pts.append(tuple(.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - e) * u * u + (3 * b - a - 3 * c + e) * u ** 3)))
        v.draw(pts, w, w * .7, 1, d)
    rs = np.random.RandomState(4)
    m = sum(k * (lambda q: (q - q.mean()) / q.std())(blur(rs.randn(SIZE, SIZE), px)) for px, k in ((150, .55), (60, .3), (18, .15)))
    return np.dstack([v.img, blur(d, 9), np.clip(.5 + .22 * m, 0, 1), np.ones_like(d)])


# ---------- breaks ----------
class Breaks:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.d = np.full((SIZE, SIZE), REACH, "f")
        self.t = np.ones((SIZE, SIZE), "f")
        self.hole = np.full((SIZE, SIZE), REACH, "f")

    def put(self, w, d, t, hole=False):
        k = d < self.d[w]
        self.d[w] = np.where(k, d, self.d[w])
        self.t[w] = np.where(k, t, self.t[w])
        if hole:
            self.hole[w] = np.minimum(self.hole[w], d)

    def shape(self, corners, bow, t, hole=True):
        """A broken-out piece: its sides bow inward, so every corner is drawn out to a point."""
        c = np.array(corners, float)
        mid = c.mean(0)
        out = []
        for i in range(len(c)):
            a, b = c[i], c[(i + 1) % len(c)]
            m = (a + b) / 2
            m = m + (mid - m) * bow * self.rng.uniform(.3, 1.4)
            for u in np.linspace(0, 1, 12, endpoint=False):
                out.append((1 - u) ** 2 * a + 2 * u * (1 - u) * m + u * u * b)
        P = np.array(out)
        w = window(P.min(0), P.max(0), REACH)
        x, y = np.meshgrid(A[w[1]], A[w[0]])
        d, inn = np.full(x.shape, 9.0), np.zeros(x.shape, bool)
        for a, b in zip(P, np.roll(P, -1, 0)):
            e = b - a
            u = np.clip(((x - a[0]) * e[0] + (y - a[1]) * e[1]) / (e @ e), 0, 1)
            d = np.minimum(d, np.hypot(x - a[0] - u * e[0], y - a[1] - u * e[1]))
            with np.errstate(divide="ignore", invalid="ignore"):
                inn ^= ((a[1] > y) != (b[1] > y)) & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])
        self.put(w, np.where(inn, -d, d), t, hole)

    def crack(self, pts, t0, t1, wide=.0095, thin=.0032):
        """Runs from a corner: broad where it leaves the hole, then a fine line to a sharp end."""
        L = [0]
        for a, b in zip(pts, pts[1:]):
            L.append(L[-1] + math.dist(a, b))
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            w, d, u = capsule(a, b, REACH)
            s = L[i] + u * (L[i + 1] - L[i])
            r = (thin + (wide - thin) * np.exp(-s / .035)) * np.clip((L[-1] - s) / (.35 * L[-1]), .12, 1)
            self.put(w, d - r, t0 + (t1 - t0) * s / L[-1])

    def jagged(self, p, a, length, kinks):
        r, pts, s = self.rng, [p], self.rng.choice((-1, 1))
        for i in range(kinks):
            step = length / kinks * r.uniform(.6, 1.4)
            h = a + s * r.uniform(.35, .85) * (1 if i else .2)
            s = -s
            p = (p[0] + math.cos(h) * step, p[1] + math.sin(h) * step)
            pts.append(p)
        return pts

    def chip(self, p, size, t):
        a = self.rng.random() * 6
        self.shape([(p[0] + math.cos(a + k * 2.09) * size * self.rng.uniform(.8, 1.4), p[1] + math.sin(a + k * 2.09) * size * self.rng.uniform(.8, 1.4)) for k in range(3)], .5, t)

    def star(self, stage, mid, size, n, rot, squash=1.0, cracks=(), web=(), bow=.20):
        """cracks: (corner, kind, length, chips); web: pairs of corners whose cracks are joined by a thin line."""
        t0, t1 = (stage - 1) / 4 + .004, (stage - .22) / 4
        r, c = self.rng, []
        for k in range(n):
            a = rot + k * math.tau / n + r.uniform(-.20, .20)
            q = size * r.uniform(.86, 1.20)
            c.append((mid[0] + math.cos(a) * q, mid[1] + math.sin(a) * q * squash))
        self.shape(c, bow, t0)
        run = {}
        for k, kind, length, chips in cracks:
            a = math.atan2(c[k][1] - mid[1], c[k][0] - mid[0]) + r.uniform(-.12, .12)
            p = (c[k][0] - math.cos(a) * .016, c[k][1] - math.sin(a) * .016)     # from just inside the corner
            if kind == "long":
                b = r.uniform(-.14, .14)
                pts = [p]
                for i in range(7):
                    a += b / 3
                    pts.append((pts[-1][0] + math.cos(a) * length / 7, pts[-1][1] + math.sin(a) * length / 7))
            else:
                pts = self.jagged(p, a, length, r.choice((4, 5, 6)))
            run[k] = pts
            self.crack(pts, t0, t1)
            for i in range(chips):
                j = 1 + (i * 2) % (len(pts) - 2)
                self.chip(pts[j], .016 * r.uniform(.8, 1.3), t0 + (t1 - t0) * j / len(pts))
                h = math.atan2(pts[j + 1][1] - pts[j][1], pts[j + 1][0] - pts[j][0]) + r.choice((-1, 1)) * r.uniform(.7, 1.1)
                self.crack(self.jagged(pts[j], h, length * .42, 3), t0 + (t1 - t0) * j / len(pts), t1, .010, .0026)
        for a, b in web:
            i, j = (max(1, len(run[k]) // 2 - 1) for k in (a, b))
            p, q = run[a][i], run[b][j]
            m = ((p[0] + q[0]) / 2 + r.uniform(-.02, .02), (p[1] + q[1]) / 2 + r.uniform(-.02, .02))
            self.crack([p, m, q], (t0 + t1) / 2, t1, .008, .0026)
            self.chip(p, .015, (t0 + t1) / 2)
            self.chip(q, .012, (t0 + t1) / 2)


def breaks():
    b = Breaks(12)
    b.star(1, (.08, -.06), .070, 4, 0.0, .62, [(0, "jag", .34, 2), (2, "jag", .26, 0)], bow=.5)
    b.star(2, (.50, .27), .115, 6, .3, 1.15, [(0, "jag", .26, 1), (1, "jag", .24, 0), (2, "long", .16, 0), (3, "jag", .22, 0), (4, "jag", .28, 0), (5, "jag", .22, 0)], [(1, 2)])
    b.star(3, (-.55, -.24), .135, 5, .9, 1.0, [(0, "long", .30, 0), (1, "long", .26, 0), (2, "long", .24, 0), (3, "jag", .28, 0), (4, "long", .34, 0)], [(0, 1), (0, 4), (1, 2)])
    b.star(4, (-.20, .33), .235, 5, .55, .92, [(0, "long", .40, 0), (1, "long", .46, 0), (2, "long", .44, 0), (3, "long", .36, 0), (4, "long", .28, 0)])
    b.star(4, (.46, -.34), .105, 5, .2, .9, [(0, "long", .30, 0), (1, "jag", .24, 0), (3, "jag", .26, 0), (4, "jag", .28, 0)])
    code = lambda d: np.clip(.5 + d / (2 * REACH), 0, 1)
    return np.dstack([code(b.d), b.t, code(b.hole), np.ones_like(b.d)])


def write(path, a):
    img = bpy.data.images.new("out", a.shape[1], a.shape[0], alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(a.astype("f").ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    print("DONE", os.path.basename(path), os.path.getsize(path) // 1024, "KB", flush=True)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(a[0], exist_ok=True)
    i, k = inside(), breaks()
    write(os.path.join(os.path.abspath(a[0]), "inside.png"), i)
    write(os.path.join(os.path.abspath(a[0]), "breaks.png"), k)
    if len(a) > 1:
        s = slice(SIZE // 5, SIZE * 4 // 5)
        amber, red = np.array((.93, .45, .10)), np.array((.72, .08, .13))
        v = np.clip(i[s, s, :1] + .35 * i[s, s, 1:2], 0, 1)
        pic = amber * (1 - v) + red * v
        dark = np.repeat(np.clip((k[s, s, :1] - .5) * REACH * 2 / .0025 + .5, 0, 1), 3, 2)
        both = np.concatenate([pic, dark], 1)
        write(os.path.join(os.path.abspath(a[1]), "egg_preview.png"), np.dstack([both, np.ones(both.shape[:2])])[::1])
