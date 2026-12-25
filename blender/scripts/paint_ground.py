"""Paints the ground: five pictures that repeat both ways, colour with height in alpha.

blender -b -P blender/scripts/paint_ground.py -- godot/assets/flora
  ground_litter, ground_green, ground_mud, ground_sand, ground_stone, and rock.png for loose stones
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paint_flora as pf
from paint_flora import cells, noise, write

N = 1024
pf.N = N


class Ground:
    """Things are dropped one on another: each hides what is under it and shades its edge."""

    def __init__(self, seed, col, h):
        self.rs = np.random.RandomState(seed)
        self.c, self.h = col.astype("f"), h.astype("f")

    def drop(self, x, y, a, ln, w, col, lift=.12, curve=0.0, blunt=False, vein=False):
        """One fallen thing, centred on x, y, lying along a."""
        r = int(ln / 2 + w + 6)
        ix, iy = int(x), int(y)
        X, Y = np.meshgrid(np.arange(-r, r + 1), np.arange(-r, r + 1))
        fx, fy = X + ix - x, Y + iy - y
        u = (fx * math.cos(a) + fy * math.sin(a)) / (ln / 2)
        v = -fx * math.sin(a) + fy * math.cos(a) - curve * ln * (u * u - .33)
        t = np.clip(1 - u * u, 0, 1)
        half = w * (np.sqrt(t) if blunt else t ** .7)
        cov = np.clip(half - np.abs(v) + .5, 0, 1) * (np.abs(u) < 1)
        s = np.ix_((iy + np.arange(-r, r + 1)) % N, (ix + np.arange(-r, r + 1)) % N)
        fall = np.clip(1 - (np.abs(v - 2.5) - half) / 5, 0, 1) * (np.abs(u) < 1.02) * .42      # its shadow
        self.c[s] *= (1 - fall * (1 - cov))[..., None]
        k = np.clip(v / np.maximum(half, .6), -1, 1)
        shade = 1.04 - .24 * k + (-.16 * np.exp(-(v / .9) ** 2) if vein else 0)
        self.c[s] += (np.array(col, "f") * shade[..., None] - self.c[s]) * cov[..., None]
        top = self.h[s].mean() * .5 + .25 + lift * np.sqrt(np.clip(1 - k * k, 0, 1))
        self.h[s] += (top - self.h[s]) * cov

    def scatter(self, n, ln, w, cols, **kw):
        rs = self.rs
        for _ in range(n):
            c = np.array(cols[rs.randint(len(cols))]) * rs.uniform(.78, 1.18)
            self.drop(rs.rand() * N, rs.rand() * N, rs.rand() * 6.3, rs.uniform(*ln), rs.uniform(*w), c, curve=rs.uniform(-.12, .12), **kw)

    def done(self):
        return np.dstack([np.clip(self.c, 0, 1), np.clip(self.h, 0, 1)])


def blend(k, *cols):
    k = np.clip(k, 0, 1)[..., None] * (len(cols) - 1)
    out = np.zeros(k.shape[:2] + (3,))
    for i, c in enumerate(cols):
        out += np.array(c) * np.clip(1 - np.abs(k - i), 0, 1)
    return out


def main():
    folder = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
    rs = np.random.RandomState(1)
    n1, n2, n3 = noise(rs, 5, 5, 6), noise(rs, 40, 40, 4), noise(rs, 180, 180, 2)

    g = Ground(2, blend(.5 + n1 * .5 + n2 * .4, (.13, .095, .065), (.23, .17, .115), (.31, .235, .16)), .25 + .12 * n2)
    g.scatter(1700, (34, 80), (1.2, 2.2), [(.42, .29, .17), (.50, .36, .21), (.34, .23, .14), (.44, .34, .22)], lift=.08)
    g.scatter(300, (40, 85), (6, 12), [(.40, .27, .155), (.33, .22, .135), (.47, .34, .18), (.36, .31, .16)], vein=True)
    g.scatter(900, (26, 60), (1.2, 2.4), [(.46, .33, .20), (.36, .25, .15), (.36, .38, .19)], lift=.10)
    g.scatter(60, (80, 210), (3, 6), [(.35, .27, .20), (.27, .20, .145), (.45, .38, .30)], blunt=True, lift=.3)
    g.scatter(120, (10, 26), (5, 9), [(.24, .33, .14), (.30, .39, .17)], blunt=True)
    write(os.path.join(folder, "ground_litter.png"), g.done())

    g = Ground(3, blend(.5 + n1 * .6 + n2 * .4, (.125, .125, .062), (.20, .20, .092), (.255, .265, .115)), .22 + .12 * n2)
    g.scatter(400, (24, 50), (2, 4), [(.38, .31, .17), (.33, .27, .15)])
    for lo, hi in ((.74, .92), (.90, 1.08), (1.02, 1.24)):               # moss and creeping leaves, brighter toward the top
        cols = [np.array(c) * k for c in ((.255, .335, .125), (.315, .395, .150), (.36, .415, .175), (.235, .325, .145)) for k in (lo, hi)]
        g.scatter(1500, (9, 26), (2.4, 5.0), cols, vein=True, lift=.16)
        for _ in range(70):                                              # little creeping fronds
            x, y, a, ln = g.rs.rand() * N, g.rs.rand() * N, g.rs.rand() * 6.3, g.rs.uniform(45, 105)
            col = np.array(cols[g.rs.randint(len(cols))]) * .95
            for i in range(int(ln / 5)):
                u = i * 5 / ln
                for side in (-1, 1):
                    l = 24 * (1 - u) ** .7 + 4
                    b = a + side * 1.15
                    g.drop(x + math.cos(a) * u * ln + math.cos(b) * l / 2, y + math.sin(a) * u * ln + math.sin(b) * l / 2, b, l, 2.3, col * g.rs.uniform(.85, 1.1), lift=.16)
    g.scatter(120, (30, 60), (1.5, 2.6), [(.47, .42, .24), (.40, .33, .19)])
    write(os.path.join(folder, "ground_green.png"), g.done())

    d, who = cells(rs, 7, 7, (n1 * .6, noise(rs, 5, 5) * .6))
    d2, _ = cells(rs, 19, 19, (n1 * .8, noise(rs, 9, 9) * .5))
    crack = np.clip(d * 9 + .15 + n2 * .3, 0, 1) * (.75 + .25 * np.clip(d2 * 7 + .3, 0, 1))
    h = np.clip(.25 + .45 * crack + .12 * n2 + .06 * n3 + .10 * who, 0, 1)
    g = Ground(4, blend(h * 1.15 - .05 + n1 * .12, (.17, .135, .095), (.36, .295, .215), (.475, .405, .305)), h)
    g.scatter(110, (6, 20), (3, 8), [(.42, .38, .32), (.31, .27, .225), (.52, .46, .38)], blunt=True, lift=.3)
    g.scatter(130, (24, 70), (1.2, 2.4), [(.27, .20, .13), (.40, .31, .20)])
    write(os.path.join(folder, "ground_mud.png"), g.done())

    ripple = noise(rs, 6, 26, 3)
    h = np.clip(.42 + .20 * ripple + .10 * n2 + .20 * n3, 0, 1)
    g = Ground(5, blend(h + n1 * .15, (.46, .385, .275), (.655, .570, .425), (.77, .695, .545)), h)
    g.scatter(700, (4, 10), (2, 4.5), [(.50, .44, .37), (.63, .55, .45), (.42, .36, .30), (.74, .69, .60)], blunt=True, lift=.2)
    g.scatter(75, (14, 40), (7, 17), [(.53, .48, .42), (.60, .53, .44), (.42, .38, .345), (.62, .51, .41)], blunt=True, lift=.45)
    g.scatter(60, (30, 80), (1.3, 2.4), [(.44, .33, .21), (.54, .43, .28)])
    write(os.path.join(folder, "ground_sand.png"), g.done())

    d, who = cells(rs, 6, 9, (n1 * 1.1 + n2 * .10, noise(rs, 6, 6) * 1.0))
    h = np.clip(.30 + .42 * np.clip(d * 5, 0, 1) + .30 * n1 + .22 * n2 + .12 * n3, 0, 1)
    c = blend(h * .9 + (who - .5) * .22, (.20, .175, .15), (.42, .385, .34), (.56, .525, .475))
    lichen = np.clip((noise(rs, 9, 9, 5) - .22) * 6, 0, 1) * .5
    c += (np.array((.54, .55, .42)) - c) * lichen[..., None]
    stone = np.dstack([np.clip(c, 0, 1), h])
    write(os.path.join(folder, "ground_stone.png"), stone)
    write(os.path.join(folder, "rock.png"), stone[::2, ::2] * .5 + stone[1::2, 1::2] * .5)


main()
