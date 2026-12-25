"""Models the plants of the world, and pictures each one for when it is far away.

blender -b -P blender/scripts/build_flora.py -- godot/assets/flora [shapes | pictures]      (both, if neither is named)
Needs the pictures from paint_flora.py. Writes plants.glb (one mesh each, metres, rooted at 0,0,0) and far.png with far.json:
where each plant is on that sheet, and how wide and tall. Vertex colour is shade; its alpha is how freely that point sways.
"""
import json
import math
import os
import random
import sys
import time

import bpy
import numpy as np
from mathutils import Vector as V

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paint_flora import CELLS, SIZE

UP = V((0, 0, 1))
GOLD = 2.39996


def flat(a):
    return V((math.cos(a), math.sin(a), 0))


class Plant:
    def __init__(self, name, seed):
        self.name, self.R = name, random.Random(seed)
        self.v, self.n, self.uv, self.c, self.f, self.m, self.mats = [], [], [], [], [], [], []

    def mat(self, k):
        if k not in self.mats:
            self.mats.append(k)
        return self.mats.index(k)

    def tube(self, pts, radii, sides, bark, shade=(1, 1), sway=(0, 0), rep=1.0, wob=0.0, cap=False):
        """A stem through pts. rep: metres of bark per picture."""
        m, start, along = self.mat(bark), len(self.v), 0.0
        pts = [V(p) for p in pts]
        around = max(1, round(2 * math.pi * max(radii) / rep))
        ref = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)]).normalized()
            if ref is None:
                ref = d.cross(V((1, 0, 0)) if abs(d.x) < .8 else V((0, 1, 0))).normalized()
            ref = (ref - d * ref.dot(d)).normalized()
            other = d.cross(ref)
            if i:
                along += (p - pts[i - 1]).length
            u = i / (len(pts) - 1)
            for s in range(sides + 1):
                a = 2 * math.pi * s / sides
                r = radii[i] * (1 + wob * math.sin(a * 3 + i * 1.3) * .5 + wob * math.sin(a * 5 + 2) * .5)
                o = ref * math.cos(a) + other * math.sin(a)
                self.v.append(p + o * r)
                self.n.append(o)
                self.uv.append((s / sides * around, along / rep))
                k = shade[0] + (shade[1] - shade[0]) * u
                self.c.append((k, k, k, sway[0] + (sway[1] - sway[0]) * u))
        for i in range(len(pts) - 1):
            for s in range(sides):
                a = start + i * (sides + 1) + s
                self.f.append((a, a + 1, a + sides + 2, a + sides + 1))
                self.m.append(m)
        if cap:
            for end, d in ((0, -1), (len(pts) - 1, 1)):
                c = len(self.v)
                ax = (pts[end] - pts[end - d]).normalized()
                for s in range(sides):
                    self.v.append(self.v[start + end * (sides + 1) + s].copy())
                    self.n.append(ax)
                    self.uv.append((.5 + .3 * math.cos(2 * math.pi * s / sides), .5 + .3 * math.sin(2 * math.pi * s / sides)))
                    self.c.append((shade[0] * .8,) * 3 + (0,))
                self.f.append(tuple(range(c, c + sides)) if d > 0 else tuple(range(c + sides - 1, c - 1, -1)))
                self.m.append(m)

    def leaf(self, cell, base, heading, rise, length, width, droop=0.0, seg=3, fold=0.0, roll=0.0, shade=(.7, 1), sway=(.3, 1), soft=None, tone=(1, 1, 1)):
        """A painted leaf that leaves base toward heading, climbing at angle rise and curving down by droop. fold: how far its halves hang."""
        m = self.mat("leaf")
        x0, y0, x1, y1 = [k / SIZE for k in CELLS[cell]]
        p, start = V(base), len(self.v)
        cols = 3 if fold else 2
        for i in range(seg + 1):
            t = i / seg
            e = rise - droop * t ** 1.15
            d = flat(heading) * math.cos(e) + UP * math.sin(e)
            side = d.cross(UP) if abs(d.z) < .97 else flat(heading - math.pi / 2)
            side = side.normalized()
            up = side.cross(d).normalized()
            side, up = side * math.cos(roll) + up * math.sin(roll), up * math.cos(roll) - side * math.sin(roll)
            for j in range(cols):
                s = -1 + 2 * j / (cols - 1)
                o = side * (s * math.cos(fold)) - up * (abs(s) * math.sin(fold))
                q = p + o * (width / 2)
                self.v.append(q)
                nn = up if soft is None else ((q - V(soft)).normalized() * .75 + up * .35)
                self.n.append((nn + side * s * .25).normalized())
                self.uv.append((x0 + (x1 - x0) * (s + 1) / 2, 1 - (y1 + (y0 - y1) * t)))
                k = shade[0] + (shade[1] - shade[0]) * t
                self.c.append((k * tone[0], k * tone[1], k * tone[2], sway[0] + (sway[1] - sway[0]) * t))
            p = p + d * (length / seg)
        for i in range(seg):
            for j in range(cols - 1):
                a = start + i * cols + j
                self.f.append((a, a + 1, a + cols + 1, a + cols))
                self.m.append(m)
        return p

    def ball(self, c, r, mat, tone, squash=1.0, seg=6):
        m, start = self.mat(mat), len(self.v)
        for i in range(seg // 2 + 2):
            a = math.pi * i / (seg // 2 + 1)
            for j in range(seg + 1):
                b = 2 * math.pi * j / seg
                o = V((math.sin(a) * math.cos(b), math.sin(a) * math.sin(b), math.cos(a)))
                self.v.append(V(c) + V((o.x * r, o.y * r, o.z * r * squash)))
                self.n.append(o)
                self.uv.append((j / seg, i / 4))
                self.c.append(tuple(k * (.75 + .25 * o.z) for k in tone) + (.6,))
        for i in range(seg // 2 + 1):
            for j in range(seg):
                a = start + i * (seg + 1) + j
                self.f.append((a, a + seg + 1, a + seg + 2, a + 1))
                self.m.append(m)

    def object(self, mats):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        uv = me.uv_layers.new(name="UVMap")
        loops = np.zeros(len(me.loops), "i")
        me.loops.foreach_get("vertex_index", loops)
        uv.data.foreach_set("uv", np.array(self.uv, "f")[loops].ravel())
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        col.data.foreach_set("color", np.array(self.c, "f").ravel())
        for k in self.mats:
            me.materials.append(mats[k])
        me.polygons.foreach_set("material_index", self.m)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.normals_split_custom_set_from_vertices([tuple(n) for n in self.n])
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        self.tris = sum(len(f) - 2 for f in self.f)
        return o


def bend(R, top, lean, n, wander=.0):
    """Points up a trunk that leans and straightens."""
    a, b = R.random() * 6.3, R.random() * 6.3
    return [flat(a) * lean * math.sin(t * 1.7) + flat(b) * wander * math.sin(t * 5) + UP * top * t for t in [i / (n - 1) for i in range(n)]]


def roots(p, r, n, reach, bark, rep):
    """Roots that flare from the trunk's foot and run into the ground."""
    for i in range(n):
        a = 2 * math.pi * i / n + p.R.uniform(-.25, .25)
        l = reach * p.R.uniform(.7, 1.2)
        d, s = flat(a), flat(a + 1.57) * p.R.uniform(-.25, .25)
        p.tube([d * r * .35 + UP * r * 2.6, d * r * .95 + UP * r * 1.05, d * (r + l * .4) + s * l * .4 + UP * r * .30, d * (r + l) + s * l - UP * r * .35],
               [r * .42, r * .46, r * .27, r * .06], 6, bark, (.85, .7), rep=rep, wob=.10)


# ---------- trees ----------
def monkey(seed, top=20.0, crown=4.3, deep=.17):
    """Monkey puzzle: a bare grey mast under a flat umbrella of spiky ropes."""
    p = Plant("monkey", seed)
    R = p.R
    T = bend(R, top * .965, .7, 9)
    rad = [.50, .37, .34, .32, .30, .27, .23, .17, .06]
    p.tube(T, rad, 9, "bark_ring", (.72, .85), (0, .12), 1.3, .05)
    roots(p, .36, 5, .5, "bark_ring", 1.3)
    at = lambda t: T[min(7, int(t * 8))].lerp(T[min(7, int(t * 8)) + 1], t * 8 - min(7, int(t * 8)))
    mid = at(.86)
    n = 24
    for i in range(n):
        k = i / (n - 1)                                     # 0 the lowest branch, 1 the top
        t = 1 - deep * (1 - k) ** 1.15
        a = i * GOLD + R.uniform(-.2, .2)
        ln = crown * (1 - .50 * k ** 2.2) * R.uniform(.88, 1.08)
        rise = -.10 + .95 * k ** 1.3 + R.uniform(-.08, .08)
        b = at(min(1, t))
        q = [b]
        for j in range(1, 5):                               # out, sagging, and up again at the tip
            u = j / 4
            e = rise + (-.32 * math.sin(u * 2.6) + .42 * max(0, u - .55)) * (1 - .5 * k)
            q.append(q[-1] + (flat(a) * math.cos(e) + UP * math.sin(e)) * ln / 4)
        p.tube(q, [.085, .066, .052, .040, .022], 4, "bark_ring", (.45, .62), (.12, .5), 1.0)
        for j in range(8 if k < .8 else 6):
            u = .34 + .66 * (j / 7 if k < .8 else j / 5)
            b2 = q[min(3, int(u * 4))].lerp(q[min(3, int(u * 4)) + 1], u * 4 - min(3, int(u * 4)))
            tip = u > .98
            sz = (2.0 if tip else 1.85) * R.uniform(.85, 1.12) * crown / 4.3
            p.leaf("monkey", b2, a + (0 if tip else (1 if j % 2 else -1) * R.uniform(.55, 1.05)), rise * .5 + R.uniform(-.25, .55), sz, sz * .98, .5, 2, 0,
                   (1 if j % 2 else -1) * R.uniform(.25, 1.15), (.52 + .20 * u, .80 + .25 * k), (.35, .8), mid - UP * 1.2)
    return p


def plume(seed, top=19.0):
    """A tall conifer on flared roots whose crown forks into arms of soft, feathery sprays."""
    p = Plant("plume", seed)
    R = p.R
    T = bend(R, top * .66, .5, 7)
    p.tube(T, [.62, .40, .35, .32, .30, .28, .27], 9, "bark_plate", (.75, .85), (0, .06), 1.5, .08)
    roots(p, .44, 7, 1.15, "bark_plate", 1.5)
    head, mid = T[-1], T[-1] + UP * top * .13
    arms = 6
    for i in range(arms + 1):
        inner = i == arms
        a = i * 2 * math.pi / arms + R.uniform(-.25, .25)
        ln = top * (.29 if inner else R.uniform(.25, .31))
        q, e = [head - UP * .4], (1.45 if inner else R.uniform(.85, 1.05))
        for j in range(4):
            u = (j + 1) / 4
            q.append(q[-1] + (flat(a) * math.cos(e) + UP * math.sin(e)) * ln / 4)
            e += .10 if j < 1 else -.17
        p.tube(q, [.19, .14, .10, .065, .03], 5, "bark_plate", (.55, .5), (.06, .35), 1.2)
        for j in range(15):
            u = .30 + .70 * j / 14
            b = q[min(3, int(u * 4))].lerp(q[min(3, int(u * 4)) + 1], u * 4 - min(3, int(u * 4)))
            h = a + j * GOLD
            sz = 3.1 * (1.12 - .30 * u) * R.uniform(.88, 1.12) * top / 19
            rr = R.uniform(.12, .65)
            hi = (b.z - head.z) / (top * .34)
            p.leaf("feather", b, h, rr, sz, sz * .95, R.uniform(1.0, 1.7), 2, .30, R.uniform(-.9, .9), (.46 + .22 * hi, .74 + .32 * hi), (.3, .9), mid - UP * 2.5)
    return p


def treefern(seed, top=5.6, crown=2.6, lean=.5):
    """Tree fern: a dark, shaggy stem with a wheel of arching fronds, and last year's hanging dead beneath."""
    p = Plant("treefern", seed)
    R = p.R
    T = bend(R, top * .80, lean, 7, .08)
    p.tube(T, [.24, .17, .145, .135, .135, .145, .11], 8, "bark_fern", (.7, .8), (0, .15), .8, .14)
    h = T[-1]
    for ring, (n, rise, droop, ln, sh) in enumerate(((7, 1.12, 1.55, .82, 1.0), (8, .72, 1.45, 1.0, .92), (7, .28, 1.25, .98, .78))):
        for i in range(n):
            a = 2 * math.pi * (i + ring * .37) / n + R.uniform(-.15, .15)
            l = crown * ln * R.uniform(.9, 1.1)
            p.leaf("frond", h - UP * .05 * ring, a, rise + R.uniform(-.1, .1), l, l * .42, droop, 5, .34, R.uniform(-.12, .12), (.45 * sh, sh * 1.02), (.15, 1))
    for i in range(7):
        a = i * GOLD
        l = crown * R.uniform(.50, .75)
        p.leaf("frond", h - UP * R.uniform(.1, .3), a, -.55, l, l * .30, 1.0, 3, .5, 0, (.42, .62), (.1, .6), None, (1.55, .92, .62))
    for i in range(3):                                       # new fronds, still unrolling
        a = i * 2.1
        q = [h, h + UP * .35 + flat(a) * .05, h + UP * .62 + flat(a) * .13, h + UP * .70 + flat(a) * .25, h + UP * .62 + flat(a) * .30]
        p.tube(q, [.022, .020, .018, .018, .012], 4, "bark_fern", (1.3, 1.5), (.2, .4), .5)
    return p


def stilt(seed, top=7.5, arms=1):
    """A swamp tree standing on a cage of arching roots."""
    p = Plant("stilt", seed)
    R = p.R
    T = [q + UP * 1.35 for q in bend(R, top * .80 - 1.35, .55, 6, .10)]
    p.tube(T, [.15, .155, .135, .12, .11, .085], 7, "bark_plate", (.8, .85), (0, .15), .9, .10)
    for i in range(12):
        a = i * GOLD
        z, out = 1.25 + .75 * (i % 4) / 3, R.uniform(.75, 1.45)
        b = V((0, 0, z)) + (T[1] - T[0]) * max(0, (z - 1.35)) * .6
        q = [b + flat(a) * out * math.sin(t * math.pi / 2) ** .8 - UP * (z + .15) * (1 - math.cos(t * math.pi / 2)) ** 1.1 for t in (0, .22, .42, .62, .82, 1)]
        p.tube(q, [.060, .056, .052, .047, .042, .036], 5, "bark_plate", (.75, .55), rep=.6, wob=.1)

    def head(h, crown, n):
        for i in range(n):
            a = i * GOLD
            k = i / n
            l = crown * R.uniform(.88, 1.1)
            p.leaf("frond", h, a, 1.15 - 1.05 * k + R.uniform(-.1, .1), l, l * .50, 1.5, 4, .32, R.uniform(-.15, .15), (.42, 1.0 - .22 * k), (.15, 1), None, (.92, .98, .95))
        for i in range(4):
            p.leaf("frond", h, i * 1.7, -.7, crown * .55, crown * .16, .8, 2, .5, 0, (.4, .6), (.1, .6), None, (1.5, .95, .65))
    head(T[-1], 2.3, 17)
    for i in range(arms):
        a = R.random() * 6.3
        b = T[3 - i]
        q = [b, b + flat(a) * .42 + UP * .38, b + flat(a) * .72 + UP * .95]
        p.tube(q, [.075, .06, .05], 5, "bark_plate", (.75, .8), (.08, .15), .8)
        head(q[-1], 1.55, 11)
    return p


def young(seed, top=6.0, wide=1.55):
    """A young conifer: thin, open whorls to the ground."""
    p = Plant("young", seed)
    R = p.R
    T = bend(R, top * .97, .12, 5)
    p.tube(T, [.095, .075, .055, .035, .008], 6, "bark_plate", (.6, .7), (0, .25), .7)
    rows = 11
    for i in range(rows):
        k = i / (rows - 1)
        z = .07 + .89 * k ** .92
        ln = wide * (1 - k) ** .78 + .24
        b = T[min(3, int(z * 4.12))].lerp(T[min(3, int(z * 4.12)) + 1], z * 4.12 - min(3, int(z * 4.12)))
        for j in range(6 if k < .7 else 4):
            a = i * 1.1 + j * 2 * math.pi / (6 if k < .7 else 4) + R.uniform(-.2, .2)
            l = ln * R.uniform(.82, 1.15)
            p.leaf("feather", b, a, .12 + .75 * k ** 2 + R.uniform(-.08, .08), l, l * .80 + .12, .62 * (1 - k), 2, .22, R.uniform(-.2, .2), (.40 + .2 * k, .78 + .22 * k), (.2, .7), b - UP * .7, (.70, .84, .88))
    return p


def william(seed):
    """A low, crooked, scaly trunk: straps at every end, and strings of orange cones."""
    p = Plant("william", seed)
    R = p.R
    a0 = R.random() * 6.3
    q = [V((0, 0, -.05))]
    for e in (.75, .95, .62, .80):
        q.append(q[-1] + (flat(a0) * math.cos(e) + UP * math.sin(e)) * .48)
    p.tube(q, [.17, .14, .125, .11, .10], 7, "bark_ring", (.55, .75), rep=.55, wob=.12)
    ends = [q[-1]]
    for i, s in ((1, -1), (2, 1), (3, -1)):
        a = a0 + s * R.uniform(.8, 1.3)
        r = [q[i], q[i] + flat(a) * .24 + UP * .16, q[i] + flat(a) * .40 + UP * .42]
        p.tube(r, [.095, .085, .08], 6, "bark_ring", (.6, .75), rep=.55, wob=.12)
        ends.append(r[-1])
    for h in ends:
        for i in range(15):
            k = i / 15
            l = R.uniform(.72, .98)
            p.leaf("strap", h, i * GOLD, 1.35 - 1.15 * k, l, .085, .75 + .4 * k, 3, .3, 0, (.55, 1.05 - .2 * k), (.1, .7))
        for c in range(2):
            b = h + flat(a0 + c * 2.4) * .12
            for j in range(4):
                p.ball(b - UP * (.10 + .085 * j), .040 - .004 * j, "bark_wood", (1.75, .86, .30), 1.15, 5)
    return p


def cycad(seed):
    """A squat barrel under a stiff crown of combs."""
    p = Plant("cycad", seed)
    R = p.R
    p.tube([V((0, 0, -.05)), V((0, 0, .18)), V((.01, 0, .42)), V((.02, .01, .60)), V((.02, .01, .68))], [.17, .21, .20, .15, .06], 8, "bark_fern", (.7, .9), rep=.55, wob=.16)
    h = V((.02, .01, .60))
    for i in range(20):
        k = i / 19
        l = R.uniform(1.12, 1.40)
        p.leaf("cycad", h, i * GOLD, 1.30 - 1.18 * k, l, l * .27, .95, 4, .28, R.uniform(-.2, .2), (.45, 1.05 - .20 * k), (.08, .6))
    p.ball(h + UP * .12, .075, "bark_wood", (1.35, .85, .42), 1.9, 6)
    return p


# ---------- low plants ----------
def horsetail(seed, tops=(1.65, 1.40, 1.15, .90, .62)):
    """Horsetails: jointed stems with a ring of needles at every joint."""
    p = Plant("horsetail", seed)
    R = p.R
    for i, top in enumerate(tops):
        b = flat(i * GOLD) * (.10 + .10 * i)
        lean = flat(R.random() * 6.3) * top * R.uniform(.02, .10)
        p.tube([b, b + lean * .4 + UP * top * .5, b + lean + UP * top], [.020, .016, .006], 5, "bark_green", (.6, 1.1), (0, .8), .25)
        n = int(4 + top * 3.2)
        for j in range(n):
            t = .20 + .78 * j / (n - 1)
            c = b + lean * t + UP * top * t
            l = .235 * top ** .5 * (math.sin(min(1, (t + .10) / .45) * 1.57) * (1 - max(0, t - .45) / .55 * .80))
            m, s0, x = p.mat("leaf"), len(p.v), [k / SIZE for k in CELLS["whorl"]]
            seg = 6
            for s in range(seg + 1):                          # an upturned skirt of needles
                a = 2 * math.pi * s / seg + j
                for e, (r, z) in enumerate(((.012, 0), (l * .80, l * .62))):
                    p.v.append(c + flat(a) * r + UP * z)
                    p.n.append((flat(a) * .6 + UP * .8).normalized())
                    p.uv.append((x[0] + (x[2] - x[0]) * (s / seg), 1 - (x[3] + (x[1] - x[3]) * e)))
                    k = (.55 + .35 * t) * (.8 + .4 * e)
                    p.c.append((k, k, k, .3 + .5 * t))
            for s in range(seg):
                p.f.append((s0 + s * 2, s0 + s * 2 + 2, s0 + s * 2 + 3, s0 + s * 2 + 1))
                p.m.append(m)
    return p


def fern(seed, n=11, ln=1.05, rise=1.15):
    p = Plant("fern", seed)
    R = p.R
    for i in range(n):
        k = i / (n - 1)
        l = ln * R.uniform(.78, 1.12)
        p.leaf("frond", flat(i * GOLD) * .03, i * GOLD + R.uniform(-.2, .2), rise * (1 - .62 * k), l, l * .40, 1.25 - .35 * k, 4, .30, R.uniform(-.2, .2), (.38, 1.05 - .15 * k), (0, 1))
    return p


def tuft(seed):
    """Low cover: three small upright sprays."""
    p = Plant("tuft", seed)
    for i in range(3):
        a = i * math.pi / 3 + .2
        p.leaf("tuft", flat(a + 1.57) * .03, a, 1.42, 1.0, 1.05, .25, 1, 0, 0, (.62, 1.05), (0, 1), V((0, 0, -.6)))
    return p


def snag(seed, top=14.0):
    """A dead tree, broken off."""
    p = Plant("snag", seed)
    R = p.R
    T = bend(R, top, .8, 8, .15)
    p.tube(T, [.52, .36, .32, .29, .25, .20, .15, .08], 8, "bark_wood", (.75, 1), rep=1.4, wob=.14)
    roots(p, .34, 6, .8, "bark_wood", 1.4)
    for i in range(9):
        t = .34 + .60 * i / 8
        b = T[min(6, int(t * 7))].lerp(T[min(6, int(t * 7)) + 1], t * 7 - min(6, int(t * 7)))
        a, l, e = i * GOLD, R.uniform(1.0, 3.2) * (1.2 - t * .6), R.uniform(-.1, .6)
        q = [b]
        for j in range(3):
            q.append(q[-1] + (flat(a) * math.cos(e) + UP * math.sin(e)) * l / 3)
            e += R.uniform(-.5, .5)
            a += R.uniform(-.4, .4)
        p.tube(q, [.10 * (1.2 - t), .07 * (1.2 - t), .045 * (1.2 - t), .008], 5, "bark_wood", (.85, 1), rep=.8)
    return p


def log(seed, ln=5.2):
    """A fallen trunk, silver with age, its root plate still on."""
    p = Plant("log", seed)
    R = p.R
    q = [V((ln * (t - .5), .18 * math.sin(t * 4), .26 + .05 * math.sin(t * 6) + .10 * t)) for t in [i / 7 for i in range(8)]]
    p.tube(q, [.20, .25, .27, .275, .285, .30, .34, .42], 9, "bark_wood", (.85, .85), rep=1.3, wob=.16, cap=True)
    e = q[-1]
    for i in range(8):
        a = i * 2 * math.pi / 8 + R.uniform(-.2, .2)
        o = V((.25, math.cos(a), math.sin(a)))
        l = R.uniform(.45, .95)
        z = [e + o * .15 - V((.25, 0, 0)), e + o * (.15 + l * .5), e + o * (.15 + l) + V((R.uniform(0, .3), 0, R.uniform(-.1, .2)))]
        z = [V((k.x, k.y, max(-.05, k.z))) for k in z]
        p.tube(z, [.17, .10, .02], 5, "bark_wood", (.7, .95), rep=.7, wob=.12)
    b = q[2]
    p.tube([b, b + V((-.15, .35, .45)), b + V((-.45, .50, .95)), b + V((-.50, .75, 1.25))], [.13, .10, .07, .015], 6, "bark_wood", (.85, 1), rep=.8, wob=.1)
    p.tube([b + V((-.42, .48, .90)), b + V((-.75, .40, 1.15))], [.05, .01], 5, "bark_wood", (1, 1), rep=.8)
    return p


def rock(seed):
    p = Plant("rock", seed)
    rs = np.random.RandomState(seed)
    m = p.mat("rock")
    dirs = rs.randn(16, 3)
    dirs /= np.linalg.norm(dirs, axis=1)[:, None]
    far = rs.uniform(.62, 1.0, 16)
    A, B = 9, 14
    for i in range(A + 1):
        for j in range(B + 1):
            a, b = math.pi * i / A, 2 * math.pi * j / B
            d = np.array((math.sin(a) * math.cos(b), math.sin(a) * math.sin(b), math.cos(a)))
            k = np.maximum(dirs @ d, 1e-3)
            s = np.sort(far / k)
            r = min(1.05, -math.log(np.exp(-(far / k) * 14).sum()) / 14)      # flat faces with worn edges
            q = d * r * np.array((1.0, .86, .72))
            p.v.append(V(q))
            p.n.append(V(d))
            p.uv.append((j / B * 3, i / A * 1.6))
            z = .72 + .30 * max(-1, d[2])
            p.c.append((z, z, z, 0))
    for i in range(A):
        for j in range(B):
            a = i * (B + 1) + j
            p.f.append((a, a + B + 1, a + B + 2, a + 1))
            p.m.append(m)
    return p


ALL = [("monkey_a", monkey, dict(seed=1)), ("monkey_b", monkey, dict(seed=5, top=18.5, crown=3.7, deep=.25)), ("plume_a", plume, dict(seed=2)), ("plume_b", plume, dict(seed=9, top=17.0)),
       ("treefern_a", treefern, dict(seed=3)), ("treefern_b", treefern, dict(seed=8, top=3.6, crown=2.2, lean=.9)), ("stilt_a", stilt, dict(seed=4)), ("stilt_b", stilt, dict(seed=6, top=6.0, arms=2)),
       ("young_a", young, dict(seed=5)), ("young_b", young, dict(seed=12, top=4.2, wide=1.3)), ("william", william, dict(seed=7)), ("cycad", cycad, dict(seed=8)),
       ("horsetail", horsetail, dict(seed=9)), ("fern_a", fern, dict(seed=10)), ("fern_b", fern, dict(seed=11, n=8, ln=1.2, rise=1.35)), ("snag", snag, dict(seed=13))]
NEAR_ONLY = [("tuft", tuft, dict(seed=1)), ("log", log, dict(seed=2)), ("rock_a", rock, dict(seed=3)), ("rock_b", rock, dict(seed=21))]


def materials(folder):
    out = {}
    for k in ("leaf", "bark_ring", "bark_plate", "bark_fern", "bark_wood", "bark_green", "rock"):
        m = bpy.data.materials.new(k)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        N = nt.nodes.new
        o, em, vc, mul = N("ShaderNodeOutputMaterial"), N("ShaderNodeEmission"), N("ShaderNodeVertexColor"), N("ShaderNodeMix")
        vc.layer_name = "Color"
        mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
        mul.inputs[0].default_value = 1
        nt.links.new(vc.outputs[0], mul.inputs[7])
        file = {"leaf": "leaves", "rock": "bark_ring"}.get(k, k)
        if k == "bark_green":
            mul.inputs[6].default_value = (.16, .24, .08, 1)
        else:
            t = N("ShaderNodeTexImage")
            t.image = bpy.data.images.load(os.path.join(folder, file + ".png"), check_existing=True)
            t.image.alpha_mode = "CHANNEL_PACKED"
            nt.links.new(t.outputs[0], mul.inputs[6])
        nt.links.new(mul.outputs[2], em.inputs[0])
        if k == "leaf":
            mx, tr, gt = N("ShaderNodeMixShader"), N("ShaderNodeBsdfTransparent"), N("ShaderNodeMath")
            gt.operation = "GREATER_THAN"
            gt.inputs[1].default_value = .42
            nt.links.new(t.outputs[1], gt.inputs[0])
            nt.links.new(gt.outputs[0], mx.inputs[0])
            nt.links.new(tr.outputs[0], mx.inputs[1])
            nt.links.new(em.outputs[0], mx.inputs[2])
            nt.links.new(mx.outputs[0], o.inputs[0])
        else:
            nt.links.new(em.outputs[0], o.inputs[0])
        out[k] = m
    return out


def trim(folder):
    """A tall tree is a thin trunk under a wide crown, and drawing empty air costs time: note where to cut each picture in
    two, and how wide each part is (three more numbers in far.json: cut height, lower width, upper width, as shares)."""
    im = bpy.data.images.load(os.path.join(folder, "far.png"), check_existing=False)
    px = np.zeros(2048 * 2048 * 4, "f")
    im.pixels.foreach_get(px)
    al = px.reshape(2048, 2048, 4)[::-1, :, 3]
    where = json.load(open(os.path.join(folder, "far.json")))
    for name, q in where.items():
        x0, y0, x1, y1 = (int(round(k * 2048)) for k in (q[0], q[1], q[0] + q[2], q[1] + q[3]))
        part = al[y0:y1, x0:x1][::-1] > .12                      # from the ground up
        off = np.abs(np.linspace(-1, 1, part.shape[1]))
        half = np.array([(off * row).max() for row in part])     # how far out each row reaches
        n = len(half)
        cost, k, lo, hi = min((k * half[:k].max() + (n - k) * half[k:].max(), k, half[:k].max(), half[k:].max()) for k in range(8, n - 8, 4))
        where[name] = q[:6] + [round(float(v), 4) for v in (k / n, min(1, lo + .03), min(1, hi + .03))]
        print("DONE trim", name, where[name][6:], "area", round(cost / n, 2), flush=True)
    json.dump(where, open(os.path.join(folder, "far.json"), "w"))


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    if "trim" in a:
        return trim(os.path.abspath(a[0]))
    folder = os.path.abspath(a[0])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    mats = materials(folder)
    objs = {}
    for name, fn, kw in ALL + NEAR_ONLY:
        p = fn(**kw)
        p.name = name
        objs[name] = p.object(mats)
        lo, hi = [[f(v[i] for v in p.v) for i in range(3)] for f in (min, max)]
        print("DONE %-11s %5d triangles  %.1f m tall, %.1f across" % (name, p.tris, hi[2], max(hi[0] - lo[0], hi[1] - lo[1])))
    # the shape alone: the game puts its own surfaces on, by name
    if "pictures" not in a:
        bpy.ops.export_scene.gltf(filepath=os.path.join(folder, "plants.glb"), export_format="GLB", export_image_format="NONE", export_yup=True, export_animations=False,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_tangents=False)
    if "shapes" in a:
        return
    # and a picture of each
    t0 = time.time()
    r = sc.render
    r.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in type(r).bl_rna.properties["engine"].enum_items] else r.engine
    r.film_transparent = True
    r.resolution_x = r.resolution_y = 512
    sc.view_settings.view_transform = "Standard"
    sc.eevee.taa_render_samples = 8
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.clip_end = 200
    sheet, where = np.zeros((2048, 2048, 4), "f"), {}
    tmp = os.path.join(bpy.app.tempdir, "far.png")
    for i, (name, _, _) in enumerate(ALL):
        for k, o in objs.items():
            o.hide_render = k != name
        co = np.zeros(len(objs[name].data.vertices) * 3, "f")
        objs[name].data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        wide, tall = float(np.abs(co[:, 0]).max()) * 2 * 1.01, float(co[:, 2].max()) * 1.01
        side = max(wide, tall)
        cam.data.ortho_scale = side
        cam.location = (0, -90, side / 2)
        cam.rotation_euler = (math.pi / 2, 0, 0)
        r.filepath = tmp
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(tmp, check_existing=False)
        px = np.zeros(512 * 512 * 4, "f")
        im.pixels.foreach_get(px)
        bpy.data.images.remove(im)
        cx, cy = i % 4, i // 4
        px = px.reshape(512, 512, 4)[::-1]
        sheet[cy * 512:cy * 512 + 512, cx * 512:cx * 512 + 512] = px
        fw, fh = wide / side / 4, tall / side / 4
        print("DONE picture", name, round(time.time() - t0, 1), "s", flush=True)
        where[name] = [round(k, 5) for k in (cx / 4 + .125 - fw / 2, (cy + 1) / 4 - fh, fw, fh, wide, tall)]
    from paint_flora import blur, write
    c, al = sheet[..., :3], sheet[..., 3]
    solid = (al > .6).astype("f")
    out, w = c * solid[..., None], solid
    for px in (2, 8, 30):                                    # colour out into the gaps
        bw = np.maximum(blur(solid, px), 0)
        fill = np.dstack([blur((c * solid[..., None])[..., k], px) for k in range(3)]) / np.maximum(bw, 1e-5)[..., None]
        ok = np.clip(bw * 40, 0, 1)
        out = out + fill * ((1 - w) * ok)[..., None]
        w = w + (1 - w) * ok
    write(os.path.join(folder, "far.png"), np.dstack([np.clip(out / np.maximum(w, .02)[..., None], 0, 1), al]))
    json.dump(where, open(os.path.join(folder, "far.json"), "w"))
    trim(folder)


if __name__ == "__main__":
    main()
