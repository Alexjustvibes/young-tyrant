"""Paints the inside of the egg you hatch from: its blood vessels, and how it breaks.

blender -b -P blender/scripts/build_egg_textures.py -- godot/assets/egg [preview folder]
Both pictures share one layout: straight ahead is the middle, up is up, right is right, and distance from the middle
is 2 sin(angle / 2), out to HALF. godot/scripts/hatch.gd reads them.
  inside.png  R vessels, G deep blurred vessels, B mottling
  breaks.json where and when shell falls out, for the flying bits: [push, x, y, moment, size, 1 for a chunk]
  breaks.png  R distance to the light (.5 = the edge, more = further into the shell), G when it opens, B distance to a hole
"""
import json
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


def rounded(pts, k=5):
    """The same line with its corners taken off: a curve through every point."""
    if len(pts) < 3:
        return pts
    P = np.array(pts, float)
    P = np.vstack([P[:1], .25 * P[:-2] + .5 * P[1:-1] + .25 * P[2:], P[-1:]])
    P = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    u = np.arange(k)[:, None] / k
    out = [.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3) for a, b, c, d in zip(P, P[1:], P[2:], P[3:])]
    return [tuple(q) for q in np.vstack(out + [P[-2:-1]])]


def swung(pts, wide, wave, at=0.0):
    """Swings from side to side of the line through pts."""
    out, d = [], at
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        h = max(1e-6, math.hypot(b[0] - a[0], b[1] - a[1]))
        d += h * .5
        off = wide * (math.sin(d * wave) + .42 * math.sin(d * wave * 2.13 + 1))
        out.append((x - (b[1] - a[1]) / h * off, y + (b[0] - a[0]) / h * off))
    return out


# ---------- vessels ----------
class Vessels:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.img = np.zeros((SIZE, SIZE), "f")
        self.deep = np.zeros((SIZE, SIZE), "f")
        self.taken = np.zeros((700, 700), bool)              # where a vessel already runs: they seldom cross

    def draw(self, pts, w0, w1, dark, img=None):
        img = self.img if img is None else img
        pts = rounded(pts)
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
        """A smooth wandering line, never straight: it bows and sways all along. wiggle adds the tight bends of the finest vessels."""
        r, pts, bend, ph = self.rng, [p], 0.0, self.rng.random() * 6
        sway = 0 if wiggle else .62
        wave = 2 * math.pi / (.17 + .20 * min(1, length / .6))
        lean = (1 if ph > 3 else -1) * .55 / max(length, .12)

        def bow(d):
            return sway * (math.sin(ph + d * wave) - math.sin(ph) + .45 * (math.sin(2.3 * ph + d * wave * 1.83) - math.sin(2.3 * ph))) * min(1, .35 + d * 8) + (0 if wiggle else lean * d)
        for i in range(max(3, int(length / step))):
            bend = bend * .86 + r.gauss(0, curl) * .5
            a += bend * step * 10
            h = a + bow(i * step) + wiggle * math.sin(ph + i * .62) + wiggle * .5 * math.sin(ph * 2 + i * 1.13)
            p = (p[0] + math.cos(h) * step, p[1] + math.sin(h) * step)
            pts.append(p)
        return pts, a + bow(i * step)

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
        jit = swung(pts, .030, 13.5, self.rng.random() * 3)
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
    # A broad one wanders across low down. A thinner one drops from above, runs along with it a while, and slips out
    # on its other side: they cross, but never as an X. The third is a short branch of the first.
    for keys, w, wide, wave in (
            ([(-1.7, -.80), (-1.05, -.66), (-.60, -.28), (-.12, -.40), (.34, -.27), (.60, .14), (1.08, .30), (1.7, .12)], .023, .030, 6.1),
            ([(-.05, 1.7), (-.16, .85), (-.46, .36), (-.34, -.10), (.02, -.34), (.34, -.44), (.70, -.74), (1.25, -.66), (1.7, -1.0)], .011, .042, 9.7),
            ([(-.60, -.28), (-.78, .02), (-1.12, .10), (-1.7, .42)], .013, .024, 8.3)):
        P = np.array([keys[0]] + keys + [keys[-1]], float)
        pts = []
        for i in range(1, len(P) - 2):
            for u in np.linspace(0, 1, 20, endpoint=False):
                a, b, c, e = P[i - 1:i + 3]
                pts.append(tuple(.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - e) * u * u + (3 * b - a - 3 * c + e) * u ** 3)))
        v.draw(swung(pts, wide, wave, w * 90), w, w * .7, 1, d)
    rs = np.random.RandomState(4)
    m = sum(k * (lambda q: (q - q.mean()) / q.std())(blur(rs.randn(SIZE, SIZE), px)) for px, k in ((150, .55), (60, .3), (18, .15)))
    return np.dstack([v.img, blur(d, 9), np.clip(.5 + .22 * m, 0, 1), np.ones_like(d)])


# ---------- breaks ----------
def seen(x, y):
    """A place in Alexis's drawover (819 x 460, the view while you push) to a place in the picture."""
    u, v = (x - 409.5) / 230 * math.tan(math.radians(37.5)), (230 - y) / 230 * math.tan(math.radians(37.5))
    up = .03                                             # how far you are looking up at that moment
    f, h = math.cos(up) - v * math.sin(up), math.sin(up) + v * math.cos(up)
    d = np.array((f, h / 1.28, u))                       # the shell is taller than it is wide
    d /= np.linalg.norm(d)
    k = math.sqrt(max(.02, (1 + d[0]) / 2))
    return d[2] / k, d[1] / k


class Breaks:
    """Straight-sided pieces only: every break is a polygon, and every crack a sliver that narrows to a point."""
    def __init__(self):
        self.d = np.full((SIZE, SIZE), REACH, "f")
        self.t = np.ones((SIZE, SIZE), "f")
        self.hole = np.full((SIZE, SIZE), REACH, "f")
        self.bits = []

    def start(self, push):
        """Everything from here on belongs to this push; moments run from 0 to 1 within it."""
        self.push = push

    def at(self, t):
        return (self.push - 1 + .015 + .93 * t) / 3

    def note(self, x, y, t, size, chunk):
        q = seen(x, y)
        self.bits.append([self.push, *(round(float(v), 4) for v in (*q, self.at(t), size)), chunk])

    def piece(self, corners, when, hole=False):
        """when(x, y): the moment each part of it opens."""
        P = np.array([seen(*c) for c in corners])
        w = window(P.min(0), P.max(0), REACH)
        x, y = np.meshgrid(A[w[1]], A[w[0]])
        d, inn = np.full(x.shape, 9.0), np.zeros(x.shape, bool)
        for a, b in zip(P, np.roll(P, -1, 0)):
            e = b - a
            u = np.clip(((x - a[0]) * e[0] + (y - a[1]) * e[1]) / (e @ e), 0, 1)
            d = np.minimum(d, np.hypot(x - a[0] - u * e[0], y - a[1] - u * e[1]))
            if a[1] != b[1]:
                inn ^= ((a[1] > y) != (b[1] > y)) & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])
        d = np.where(inn, -d, d)
        k = d < self.d[w]
        self.d[w] = np.where(k, d, self.d[w])
        self.t[w] = np.where(k, when(x, y), self.t[w])
        if hole:
            self.hole[w] = np.minimum(self.hole[w], d)

    def hole_in(self, corners, hit, falls, spokes):
        """hit: where the beak strikes. Cracks run from it to the corners in spokes, then the pieces between drop out.
        falls: (x, y, moment, size), each piece reaching halfway to the next."""
        c = [(*seen(x, y), self.at(t)) for x, y, t, _ in falls]

        def when(x, y):
            q = np.array([np.hypot(x - a, y - b) for a, b, _ in c])
            return np.array([t for *_, t in c])[q.argmin(0)]
        self.piece(corners, when, True)
        for x, y, t, size in falls:
            self.note(x, y, t, size, 1)
        self.note(*hit, 0, .05, 1)
        for line in spokes:
            pts = [hit] + line
            L = np.concatenate([[0], np.cumsum([math.dist(a, b) for a, b in zip(pts, pts[1:])])])
            for i, (a, b) in enumerate(zip(pts, pts[1:])):
                w, d, u = capsule(seen(*a), seen(*b), .03)
                t = self.at(.24 * (L[i] + u * (L[i + 1] - L[i])) / L[-1])
                self.t[w] = np.where((d < .0125 - .006 * (L[i] + u * (L[i + 1] - L[i])) / L[-1]) & (self.d[w] < 0), np.minimum(t, self.t[w]), self.t[w])
                self.note((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, .24 * (L[i] + L[i + 1]) / 2 / L[-1], .02, 0)

    def crack(self, line, t0, t1):
        """line: (x, y, width) from the hole outward. Kinks are sharp, and it swells into a splinter where a width is large."""
        P = np.array([l[:2] for l in line], float)
        n = len(P)
        far = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))])
        for u in np.arange(.06, 1, 26 / far[-1]):
            self.note(*(np.interp(u * far[-1], far, P[:, k]) for k in (0, 1)), t0 + (t1 - t0) * u, .012 + .010 * (1 - u), 0)
        t0, t1 = self.at(t0), self.at(t1)
        L = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))])
        left, right = [], []
        for i in range(n):
            a, b = P[max(0, i - 1)], P[min(n - 1, i + 1)]
            t = (b - a) / np.hypot(*(b - a))
            m = np.array((-t[1], t[0])) * line[i][2] / 2
            left.append(tuple(P[i] + m))
            right.append(tuple(P[i] - m))
        Q = np.array([seen(*q) for q in P])

        def when(x, y):
            best, t = np.full(x.shape, 9.0), np.zeros(x.shape)
            for i in range(n - 1):
                a, e = Q[i], Q[i + 1] - Q[i]
                u = np.clip(((x - a[0]) * e[0] + (y - a[1]) * e[1]) / (e @ e), 0, 1)
                d = np.hypot(x - a[0] - u * e[0], y - a[1] - u * e[1])
                t = np.where(d < best, L[i] + u * (L[i + 1] - L[i]), t)
                best = np.minimum(best, d)
            return t0 + (t1 - t0) * t / L[-1]
        self.piece(left[:-1] + [tuple(P[-1])] + right[-2::-1], when)


def breaks():
    """The openings Alexis drew. Each push makes one of them, whole: the top right, then the left, then the bottom right."""
    b = Breaks()
    b.start(1)
    b.hole_in([(604, 14), (640, -60), (672, -48), (692, 0), (724, 71), (766, 84), (660, 139), (599, 98), (572, 126), (566, 112), (586, 50), (582, 26)], (655, 66),
              [(655, 74, .34, .10), (700, 92, .50, .09), (600, 70, .64, .09), (650, 0, .80, .13)],
              [[(700, 84), (756, 86)], [(624, 88), (582, 108)], [(652, 100), (660, 134)], [(640, 20), (652, -40)]])
    b.crack([(745, 82, 14), (772, 84, 6), (822, 82, 4), (905, 97, 0)], .22, .58)
    b.crack([(585, 104, 22), (566, 124, 9), (524, 156, 5), (486, 186, 6), (489, 218, 13), (482, 236, 5), (433, 291, 0)], .20, .74)
    b.crack([(655, 128, 18), (668, 172, 8), (683, 200, 10), (696, 219, 22), (704, 240, 7), (743, 282, 0)], .22, .70)
    b.crack([(650, -40, 26), (612, -120, 9), (640, -190, 5), (600, -260, 0)], .24, .72)
    b.start(2)
    b.hole_in([(104, 200), (221, 242), (284, 338), (353, 364), (318, 414), (262, 500), (232, 468), (165, 418), (68, 444), (103, 380), (89, 324), (168, 293), (126, 234)], (206, 346),
              [(215, 352, .32, .12), (130, 372, .46, .11), (290, 385, .60, .11), (175, 245, .72, .11), (255, 455, .84, .10)],
              [[(180, 280), (112, 208)], [(150, 330), (94, 326)], [(270, 360), (345, 364)], [(140, 390), (86, 428)], [(230, 420), (256, 480)]])
    b.crack([(112, 210, 18), (101, 186, 13), (108, 160, 7), (138, 92, 8), (127, 76, 7), (108, 53, 0)], .21, .68)
    b.crack([(96, 332, 16), (74, 304, 9), (36, 297, 6), (-10, 289, 4), (-70, 262, 0)], .21, .66)
    b.crack([(338, 362, 12), (362, 368, 6), (399, 375, 5), (409, 402, 9), (432, 402, 5), (459, 399, 0)], .22, .66)
    b.crack([(92, 424, 24), (62, 448, 17), (22, 466, 8), (-40, 520, 5), (-62, 590, 0)], .22, .72)
    b.crack([(256, 480, 26), (240, 540, 9), (276, 600, 5), (262, 680, 0)], .24, .74)
    b.start(3)
    b.hole_in([(655, 424), (694, 442), (757, 461), (742, 520), (690, 566), (640, 520), (560, 496), (580, 461), (640, 440)], (662, 452),
              [(672, 458, .40, .08), (610, 480, .58, .08), (712, 505, .76, .10)],
              [[(650, 430)], [(700, 462), (750, 468)], [(620, 470), (572, 486)], [(680, 510), (690, 556)]])
    b.crack([(668, 446, 16), (632, 402, 9), (601, 358, 5), (572, 317, 7), (546, 337, 15), (522, 329, 8), (496, 320, 0)], .10, .72)
    b.crack([(735, 462, 14), (768, 454, 7), (801, 439, 6), (806, 410, 9), (828, 384, 5), (880, 340, 0)], .22, .70)
    b.crack([(692, 550, 24), (720, 620, 8), (700, 690, 0)], .24, .66)
    b.crack([(584, 486, 18), (520, 512, 7), (478, 498, 9), (430, 530, 0)], .22, .66)
    code = lambda d: np.clip(.5 + d / (2 * REACH), 0, 1)
    return np.dstack([code(b.d), b.t, code(b.hole), np.ones_like(b.d)]), sorted(b.bits, key=lambda q: q[3])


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
    i, (k, bits) = inside(), breaks()
    with open(os.path.join(a[0], "breaks.json"), "w", newline="\n") as f:
        json.dump(bits, f, separators=(",", ":"))
    print("DONE bits", len(bits))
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
