"""Paints the plants' pictures: leaves on one sheet, and four barks that repeat.

blender -b -P blender/scripts/paint_flora.py -- godot/assets/flora
  leaves.png  colour, with see-through gaps. CELLS says where each leaf is: left, top, right, bottom, in 0 to 1. Every leaf grows from its bottom edge.
  bark_*.png  colour, with height in alpha
"""
import math
import os
import random
import sys

import bpy
import numpy as np

SIZE = 2048
CELLS = {"frond": (0, 0, 640, 2048), "cycad": (640, 0, 1088, 2048), "strap": (1088, 0, 1216, 2048), "monkey": (1216, 0, 2048, 832),
         "feather": (1216, 832, 2048, 1664), "whorl": (1216, 1664, 1632, 2048), "tuft": (1632, 1664, 2048, 2048)}


def write(path, a):
    a = np.clip(a, 0, 1).astype("f")
    img = bpy.data.images.new(os.path.basename(path), a.shape[1], a.shape[0], alpha=True)
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(a[::-1].ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("DONE", os.path.basename(path), os.path.getsize(path) // 1024, "KB")


def blur(a, px):
    r = max(1, int(px * 2.5))
    k = np.exp(-.5 * (np.arange(-r, r + 1) / px) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        kern = np.zeros(a.shape[ax])
        kern[:len(k)] = k
        kern = np.fft.rfft(np.roll(kern, -r))
        a = np.fft.irfft(np.fft.rfft(a, axis=ax) * (kern[:, None] if ax == 0 else kern[None]), n=a.shape[ax], axis=ax)
    return a


class Sheet:
    def __init__(self):
        self.c = np.zeros((SIZE, SIZE, 3), "f")
        self.a = np.zeros((SIZE, SIZE), "f")

    def cell(self, name):
        self.x0, self.y0, self.x1, self.y1 = CELLS[name]

    def stroke(self, a, b, wa, wb, ca, cb=None, ridge=.16, round_=False):
        """One leaflet from a to b, pixels within the cell; widest a third along unless it is a stem. Lit on one side, dark along the other."""
        cb = ca if cb is None else cb
        ax, ay, bx, by = a[0] + self.x0, a[1] + self.y0, b[0] + self.x0, b[1] + self.y0
        p = max(wa, wb) + 2
        X0, X1 = int(max(self.x0 + 1, min(ax, bx) - p)), int(min(self.x1 - 1, max(ax, bx) + p))
        Y0, Y1 = int(max(self.y0 + 1, min(ay, by) - p)), int(min(self.y1, max(ay, by) + p))
        if X1 <= X0 or Y1 <= Y0:
            return
        x, y = np.meshgrid(np.arange(X0, X1) + .5, np.arange(Y0, Y1) + .5)
        dx, dy = bx - ax, by - ay
        L = max(1e-6, math.hypot(dx, dy))
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / (L * L), 0, 1)
        side = ((x - ax) * -dy + (y - ay) * dx) / L
        d = np.hypot(x - ax - t * dx, y - ay - t * dy)
        w = wa + (wb - wa) * t
        if round_:
            w = np.maximum(.5, max(wa, wb) * np.sqrt(np.clip(1 - (2 * t - .72) ** 2 / 1.7, 0, 1)) * np.clip((1 - t) * 6, 0, 1) ** .5)
        cov = np.clip(w - d + .5, 0, 1)
        shade = 1 + ridge * np.clip(side / np.maximum(w, .5), -1, 1)
        shade = shade - ridge * 1.3 * np.exp(-(side / np.maximum(w * .22, .6)) ** 2)
        col = (np.array(ca, "f") + (np.array(cb, "f") - np.array(ca, "f")) * t[..., None]) * shade[..., None]
        s = np.s_[Y0:Y1, X0:X1]
        self.c[s] += (col - self.c[s]) * cov[..., None]
        self.a[s] = np.maximum(self.a[s], cov)

    def bleed(self):
        """Carries the leaves' colour out into the gaps, so far-off leaves have no dark rims."""
        out, have = self.c * self.a[..., None], self.a.copy()
        c, w = out, have
        for px in (3, 12, 50):
            bw = np.maximum(blur(have, px), 0)
            bc = np.dstack([blur(out[..., i], px) for i in range(3)])
            ok = np.clip(bw * 30, 0, 1)
            fill = bc / np.maximum(bw, 1e-5)[..., None]
            c = np.where((w < .99)[..., None], c + fill * ((1 - w) * ok)[..., None], c)
            w = np.clip(w + (1 - w) * ok, 0, 1)
        return np.dstack([np.clip(c / np.maximum(w, .02)[..., None], 0, 1), self.a])


def mix(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


def leaves():
    R = random.Random(7)
    s = Sheet()
    # a fern's frond, twice divided: leaflets of leaflets
    s.cell("frond")
    n, base, top, cx = 34, 2030, 24, 320
    deep, mid, young = (.085, .165, .045), (.165, .285, .070), (.300, .410, .120)
    stem = lambda t: (cx + 7 * math.sin(t * 5), base + (top - base) * t)
    for i in range(n):
        t = .05 + .93 * i / (n - 1)
        reach = 300 * math.sin(min(1, (t + .10) / .46) * math.pi / 2) * (1 - max(0, t - .38) / .62) ** .82 + 10
        x0, y0 = stem(t)
        for sd in (-1, 1):
            ang = .16 + .42 * t + R.uniform(-.04, .04)
            ln = reach * R.uniform(.93, 1.05)
            tone = R.uniform(.86, 1.12)
            k = max(4, int(ln / 13))
            pt = lambda u: (x0 + sd * ln * u * math.cos(ang), y0 - ln * u * math.sin(ang) + 26 * u * u * (1 - t))
            for j in range(k):
                u = (j + .6) / k
                q = pt(u)
                pl = 25 * (1 - u) ** .62 * min(1, .35 + ln / 200) + 5
                for e in (-1, 1):
                    a2 = (-ang if sd > 0 else math.pi + ang) + e * sd * (1.12 - .25 * u)
                    c0, c1 = mix(deep, mid, .35 + .5 * u), mix(mid, young, .25 + .55 * u + .25 * t)
                    s.stroke(q, (q[0] + math.cos(a2) * pl, q[1] + math.sin(a2) * pl), 5.6, 5.6, [v * tone for v in c0], [v * tone for v in c1], .2, True)
            for j in range(6):
                s.stroke(pt(j / 6), pt((j + 1) / 6), 3.1 - j * .35, 2.8 - j * .35, (.20, .24, .08), (.24, .32, .10), .1)
    for i in range(24):
        s.stroke(stem(i / 24), stem((i + 1) / 24), 9 - 6.5 * i / 24, 9 - 6.5 * (i + 1) / 24, mix((.17, .115, .05), (.26, .33, .11), i / 24), None, .22)
    # a cycad's: stiff, comb-like
    s.cell("cycad")
    cx = 224
    for i in range(74):
        t = .06 + .93 * i / 73
        ln = 214 * math.sin(min(1, (t + .06) / .30) * math.pi / 2) * (1 - max(0, t - .5) / .5 * .72)
        y0 = 2030 - 2004 * t
        for sd in (-1, 1):
            a = .34 + .52 * t + R.uniform(-.05, .05)
            tone = R.uniform(.82, 1.14)
            m = (cx + sd * ln * .55 * math.cos(a), y0 - ln * .55 * math.sin(a))
            e = (cx + sd * ln * math.cos(a), y0 - ln * math.sin(a) + ln * .10)
            c0, c1, c2 = [(v * tone) for v in (.070, .150, .050)], [(v * tone) for v in (.135, .245, .075)], [(v * tone) for v in (.270, .340, .110)]
            s.stroke((cx, y0), m, 7.5, 9.5, c0, c1, .26)
            s.stroke(m, e, 9.5, 1.0, c1, c2, .26)
    for i in range(24):
        s.stroke((cx, 2030 - 83.5 * i), (cx, 2030 - 83.5 * (i + 1)), 10 - 7.5 * i / 24, 10 - 7.5 * (i + 1) / 24, (.25, .26, .09), None, .2)
    # one long leaf
    s.cell("strap")
    for i in range(40):
        t, u = i / 40, (i + 1) / 40
        w = lambda q: 3 + 50 * math.sin(min(1, (q + .05) / .35) * math.pi / 2) * (1 - max(0, q - .35) / .65) ** .9
        s.stroke((64, 2036 - 2016 * t), (64, 2036 - 2016 * u), w(t), w(u), mix((.13, .22, .06), (.30, .37, .11), t), mix((.13, .22, .06), (.30, .37, .11), u), .20)
    for off in (-26, -13, 13, 26):
        s.stroke((64 + off * .5, 2000), (64 + off, 1300), .8, 1.2, (.11, .19, .05), None, 0)
        s.stroke((64 + off, 1300), (64 + off * .3, 260), 1.2, .6, (.16, .25, .07), None, 0)
    # a monkey puzzle's branch end: ropes armoured with hard, pointed scales
    s.cell("monkey")

    def rope(p, a, ln, w, d):
        k = int(ln / 9)
        pts = []
        bend = R.uniform(-.012, .012)
        for i in range(k + 1):
            pts.append((p[0], p[1], a))
            a += bend + R.gauss(0, .012)
            a += (-math.pi / 2 - a) * .008
            p = (p[0] + math.cos(a) * 9, p[1] + math.sin(a) * 9)
        for i, (x, y, h) in enumerate(pts):
            u = i / k
            for sd in (-1, 1, -.35, .35):
                sp = w * (1.15 - .45 * u) * (1 if abs(sd) == 1 else .75)
                ang = h + sd * .78
                tone = R.uniform(.75, 1.15)
                c0, c1 = [v * tone for v in mix((.050, .115, .045), (.085, .180, .060), u)], [v * tone for v in mix((.120, .215, .075), (.230, .330, .110), u)]
                s.stroke((x, y), (x + math.cos(ang) * sp, y + math.sin(ang) * sp), 6.2, .7, c0, c1, .28)
            s.stroke((x, y), (x + math.cos(h) * 8, y + math.sin(h) * 8), w * .20, w * .20, (.075, .135, .045), None, .2)
        if d:
            for i in range(3 if d == 2 else 2):
                q = pts[int(k * (.14 + .62 * (i + R.random() * .4) / 3))]
                for sd in (-1, 1):
                    rope((q[0], q[1]), q[2] + sd * R.uniform(.55, .95), ln * R.uniform(.42, .60), w * .92, d - 1)
    rope((416, 826), -math.pi / 2, 700, 27, 2)
    # soft, feathery sprays: flat needles in two rows along fine twigs
    s.cell("feather")

    def spray(p, a, ln, d):
        k = int(ln / 8.5)
        bend, pts = R.uniform(-.014, .014), []
        for i in range(k + 1):
            pts.append((p[0], p[1], a))
            a += bend
            p = (p[0] + math.cos(a) * 8.5, p[1] + math.sin(a) * 8.5)
        for i, (x, y, h) in enumerate(pts):
            u = i / k
            nl = 30 * math.sin(min(1, (u + .12) / .4) * math.pi / 2) * (1 - max(0, u - .55) / .45 * .8)
            for sd in (-1, 1):
                tone = R.uniform(.82, 1.15)
                g = h + sd * (1.08 - .35 * u)
                s.stroke((x, y), (x + math.cos(g) * nl, y + math.sin(g) * nl), 3.5, 1.0, [v * tone for v in (.115, .215, .060)], [v * tone for v in mix((.215, .335, .095), (.330, .440, .140), u)], .2)
            if i:
                s.stroke(pts[i - 1][:2], (x, y), 3.2 - 1.9 * u, 3.0 - 1.9 * u, mix((.23, .15, .07), (.24, .30, .09), u), None, .15)
        if d:
            m = 7 if d == 2 else 0
            for i in range(m):
                q = pts[int(k * (.08 + .82 * i / m))]
                for sd in (-1, 1):
                    spray((q[0], q[1]), q[2] + sd * R.uniform(.62, .88), (ln * .60) * (1 - .62 * i / m) * R.uniform(.85, 1.1), d - 1)
    spray((416, 826), -math.pi / 2, 770, 2)
    # a horsetail's ring of needles, laid flat: the joint is the bottom edge
    s.cell("whorl")
    for i in range(20):
        x = 10 + 396 * (i + .5) / 20
        ln = R.uniform(300, 372)
        lean = R.uniform(-10, 10)
        for j in range(5):
            y0, y1 = 384 - ln * j / 5, 384 - ln * (j + 1) / 5
            tone = R.uniform(.9, 1.08)
            s.stroke((x + lean * j / 5, y0), (x + lean * (j + 1) / 5, y1), 6.4 - .9 * j, 5.5 - .9 * j, [v * tone for v in mix((.110, .205, .070), (.235, .335, .110), j / 4)], None, .22)
            s.stroke((x + lean * j / 5, y0), (x + lean * j / 5, y0 - 5), 6, 6, (.07, .11, .04), None, 0)
    # low cover: small ferns and moss shoots
    s.cell("tuft")
    for i in range(13):
        a = -math.pi / 2 + (i - 6) * .185 + R.uniform(-.06, .06)
        ln = R.uniform(215, 355) * (1 - .035 * abs(i - 6))
        pts = []
        for j in range(17):
            u = j / 16
            h = a + (i - 6) * .05 * u * 2
            pts.append((208 + (i - 6) * 5 + math.cos(h) * ln * u, 382 + math.sin(h) * ln * u + 24 * u * u * abs(i - 6) / 4))
        tone = R.uniform(.8, 1.15)
        for j in range(1, 17):
            u = j / 16
            h = math.atan2(pts[j][1] - pts[j - 1][1], pts[j][0] - pts[j - 1][0])
            pl = 25 * math.sin(min(1, u / .3) * math.pi / 2) * (1 - max(0, u - .4) / .6 * .85)
            for sd in (-1, 1):
                s.stroke(pts[j], (pts[j][0] + math.cos(h + sd * .95) * pl, pts[j][1] + math.sin(h + sd * .95) * pl), 5, 5, [v * tone for v in (.105, .190, .055)], [v * tone for v in mix((.20, .30, .08), (.33, .42, .13), u)], .2, True)
            s.stroke(pts[j - 1], pts[j], 2.6 - 1.4 * u, 2.4 - 1.4 * u, (.20, .22, .08), None, .1)
    a = s.bleed()
    a[..., :3] = np.where(a[..., :3] <= .0031308, a[..., :3] * 12.92, 1.055 * np.maximum(a[..., :3], 1e-6) ** (1 / 2.4) - .055)   # colours above are light, not screen values
    return a


# ---------- bark: every picture repeats both ways ----------
N = 512


def noise(rs, fx, fy, oct=4):
    """Repeating noise, fx by fy bumps across."""
    u, v = np.meshgrid(np.arange(N) / N, np.arange(N) / N)
    out, amp = np.zeros((N, N)), 1.0
    for _ in range(oct):
        g = rs.rand(fy, fx)
        x, y = u * fx, v * fy
        i, j = x.astype(int), y.astype(int)
        a, b = x - i, y - j
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        i1, j1 = (i + 1) % fx, (j + 1) % fy
        out += amp * ((g[j, i] * (1 - a) + g[j, i1] * a) * (1 - b) + (g[j1, i] * (1 - a) + g[j1, i1] * a) * b - .5)
        amp *= .5
        fx, fy = min(fx * 2, N // 2), min(fy * 2, N // 2)
    return out


def cells(rs, nx, ny, warp):
    """Distance to the border between scattered, repeating plates (0 on the border), and a number for each plate."""
    u, v = np.meshgrid(np.arange(N) / N, np.arange(N) / N)
    x, y = u * nx + warp[0], v * ny + warp[1]
    px, py, pid = rs.rand(ny, nx), rs.rand(ny, nx), rs.rand(ny, nx)
    d1, d2, who = np.full((N, N), 9.), np.full((N, N), 9.), np.zeros((N, N))
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    for oy in range(-2, 3):
        for ox in range(-2, 3):
            cx, cy = ix + ox, iy + oy
            a, b = cx % nx, cy % ny
            d = np.hypot(cx + .15 + .7 * px[b, a] - x, cy + .15 + .7 * py[b, a] - y)
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d))
            who = np.where(near, pid[b, a], who)
            d1 = np.where(near, d, d1)
    return d2 - d1, who


def tint(h, who, lo, mid, hi):
    k = np.clip(h, 0, 1)[..., None]
    c = np.where(k < .5, np.array(lo) + (np.array(mid) - np.array(lo)) * k * 2, np.array(mid) + (np.array(hi) - np.array(mid)) * (k * 2 - 1))
    return c * (.86 + .28 * who)[..., None]


def barks():
    rs = np.random.RandomState(3)
    out = {}
    w = lambda k, a, b: (k * noise(rs, a, b), k * noise(rs, a, b))
    # monkey puzzle: grey, ringed with the scars of old branches, cracked into long low plates
    d, who = cells(rs, 3, 17, w(.55, 7, 9))
    v = np.arange(N)[:, None] / N
    ring = np.exp(-(((v * 5 + .10 * noise(rs, 4, 2)) % 1 - .5) / .07) ** 2)
    h = np.clip(np.minimum(d * 2.4, 1) * .46 + .34 * noise(rs, 14, 30) - .34 * ring + .36, 0, 1)
    out["ring"] = np.dstack([tint(h, who, (.17, .145, .125), (.43, .385, .345), (.60, .56, .51)) * (1 + .10 * noise(rs, 3, 3))[..., None], h])
    # tall conifer: warm brown, long upright ridges
    d, who = cells(rs, 9, 3, w(.9, 5, 5))
    h = np.clip(np.minimum(d * 2.2, 1) * .72 + .30 * noise(rs, 40, 5) + .15, 0, 1)
    out["plate"] = np.dstack([tint(h, who, (.15, .095, .065), (.40, .275, .195), (.57, .44, .335)) * (1 + .14 * noise(rs, 3, 3))[..., None], h])
    # tree fern: dark, matted with roots, with the stubs of old fronds
    d, who = cells(rs, 8, 10, w(.45, 5, 5))
    fib = np.clip(.5 + noise(rs, 60, 9), 0, 1)
    stub = np.clip((d - .30) * 3, 0, 1)
    h = np.clip(.25 + .40 * fib + .45 * stub, 0, 1)
    out["fern"] = np.dstack([tint(h, who, (.075, .055, .045), (.225, .165, .120), (.42, .325, .235)), h])
    # dead wood: silver, split along the grain
    g = noise(rs, 30, 2, 5)
    h = np.clip(.62 + .55 * g - .8 * np.exp(-(noise(rs, 14, 2, 3) / .045) ** 2), 0, 1)
    out["wood"] = np.dstack([tint(h, np.clip(.5 + noise(rs, 3, 3), 0, 1), (.13, .105, .085), (.455, .405, .345), (.68, .635, .57)), h])
    return out


if __name__ == "__main__":
    folder = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
    os.makedirs(folder, exist_ok=True)
    write(os.path.join(folder, "leaves.png"), leaves())
    for k, a in barks().items():
        write(os.path.join(folder, "bark_%s.png" % k), a)
