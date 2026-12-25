"""New feet for the rex: three thick toes that carry it, each with pads below, knuckles above and a curved claw, and
the small first toe held clear of the ground at the back.

  blender -b blender/rex_animated.blend -P blender/scripts/build_rex_feet.py -- blender/rex_animated.blend
Works on the grown rex and on the young ones, and can be run again. It takes the size and stance from the animal in
the file. Every toe gets two bones, dig2 to dig4 and tip2 to tip4, so it can spread, curl and roll. The ankle gets one
that turns half as far as the bend (hock), so that skin and shin keep their thickness when it folds.
The old feet stay in the body, marked "old_foot"; export_rex_game.py leaves them out and paints the new ones.
"""
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOP, FADE = .00, .40                  # how far down the metatarsus the new skin starts, and where the old skin ends


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def coords(me):
    a = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def islands(me):
    p = list(range(len(me.vertices)))

    def top(a):
        while p[a] != a:
            p[a] = p[p[a]]
            a = p[a]
        return a
    for e in me.edges:
        p[top(e.vertices[0])] = top(e.vertices[1])
    out = {}
    for i in range(len(p)):
        out.setdefault(top(i), []).append(i)
    return list(out.values())


class Foot:
    """The left foot. Its shape is a handful of rounded limbs melted into one another and pressed flat below."""

    def __init__(self, arm, claws, body):
        b = arm.data.bones
        self.knee = np.array(b["shin_l"].head_local)
        self.ankle, self.ball = np.array(b["meta_l"].head_local), np.array(b["toe_l"].head_local)
        c = coords(claws)
        tips = []
        for k in islands(claws):
            q = c[k]
            if q[:, 1].mean() > 0 and q[:, 2].min() < self.ball[2] * .3 and q[:, 0].mean() > self.ball[0]:
                tips.append(q[np.argmax((q - self.ball)[:, :2] @ unit(q.mean(0) - self.ball)[:2])])
        tips.sort(key=lambda t: t[1])
        assert len(tips) == 3, len(tips)
        self.s = s = float(np.linalg.norm((tips[1] - self.ball)[:2])) / 1.035
        self.toes = []
        for i, (tip, turn, far) in enumerate(zip(tips, (-.10, 0, .10), (.99, 1.0, 1.0))):
            d = (tip - self.ball) * (1, 1, 0)
            long = np.linalg.norm(d) * far
            a = np.arctan2(d[1], d[0]) + turn
            self.toes.append((np.array((np.cos(a), np.sin(a), 0)), long))
        self.body = body
        self.limbs = [self.column()] + [self.toe(i) for i in range(3)] + [self.hallux()]
        self.limbs += [self.web(0), self.web(1)]

    # each limb: centres and radii of the balls that make it up
    def column(self):
        s, t = self.s, np.linspace(-.05, 1, 22)[:, None]
        low = self.ball * (1, 1, 0) + np.array((-.015, 0, .150)) * s
        c = self.ankle * (1 - t) + low * t
        r = np.interp(t[:, 0], (0, .25, .55, .8, 1), (.150, .138, .138, .150, .150)) * s
        heel = self.ball * (1, 1, 0) + np.array((-.085, 0, .105)) * s
        return np.vstack([c, heel]), np.append(r, .122 * s)

    def toe(self, i):
        d, long = self.toes[i]
        s, t = self.s, np.linspace(0, 1, 34)
        end = long - .225 * s                                    # where the claw takes over
        joints = ((.20, .50, .80, 1.0), (.18, .42, .66, .88), (.18, .40, .60, .80))[i]
        r = np.interp(t, (0, .25, .7, 1), (.142, .132, .114, .090)) * (1.08, 1.12, 1.0)[i]
        for j in joints:
            r = r + .0135 * np.exp(-((t - j) / .062) ** 2)       # a pad below and a knuckle above every joint
        r = r - .006
        bow = np.array((-d[1], d[0], 0)) * (.035, 0, -.035)[i] * s
        c = self.ball * (1, 1, 0) + d * (t * end)[:, None] + bow * np.sin(np.pi * t)[:, None]
        c[:, 2] = (np.interp(t, (0, .3, 1), (.140, .118, .084)) + .006) * s
        return c, r * s

    def bend(self, p):
        """How the shin, the half-way joint and the metatarsus share the skin round the ankle."""
        side = np.where(p[:, 1:2] >= 0, 1, -1)
        a, b = unit(self.ankle - self.knee), unit(self.ball - self.ankle)
        wide = .42 * np.linalg.norm(self.ball - self.ankle)
        x = np.clip((((p * np.hstack([np.ones_like(side), side, np.ones_like(side)])) - self.ankle) @ unit(a + b)) / wide * .5 + .5, 0, 1)
        return (1 - x) ** 2, 2 * x * (1 - x), x * x

    def web(self, i):
        """The flesh in the fork between two toes."""
        s, t = self.s, np.linspace(0, 1, 14)
        d = unit(self.toes[i][0] + self.toes[i + 1][0])
        q = np.linspace(.15, .9, 150)[:, None] * s               # as far as the fork itself
        p = self.ball * (1, 1, 0) + d * q + np.array((0, 0, .075)) * s
        far = q[self.field(p)[0] < 0].max() + .012 * s - .060 * s
        c = self.ball * (1, 1, 0) + d * (t * far)[:, None]
        c[:, 2] = np.interp(t, (0, 1), (.105, .070)) * s
        return c, np.interp(t, (0, 1), (.105, .060)) * s

    def hallux(self):
        s, t = self.s, np.linspace(0, 1, 12)
        a = self.ankle * .42 + self.ball * .58
        a = a + np.array((-.065, -.105, .0)) * s
        b = a + np.array((-.105, -.105, -.115)) * s
        c = a + (b - a) * t[:, None] + np.array((-.02, -.03, .03)) * s * np.sin(np.pi * t)[:, None]
        c[0] += np.array((.035, .055, .01)) * s
        r = np.interp(t, (0, .5, 1), (.070, .056, .046)) + .006 * np.exp(-((t - .72) / .14) ** 2)
        return c, r * s

    def field(self, p):
        """Distance to the skin, below 0 inside."""
        d = np.array([(np.linalg.norm(p[:, None] - c[None], axis=2) - r[None]).min(1) for c, r in self.limbs])
        k = .026 * self.s
        f = -k * np.log(np.exp(-np.clip(d / k, -60, 60)).sum(0))
        k = .010 * self.s                                        # the ground
        return k * np.logaddexp(np.clip(f / k, -60, 60), np.clip(-p[:, 2] / k, -60, 60)), d

    def normal(self, p):
        e = .004 * self.s
        return unit(np.stack([self.field(p + np.eye(3)[a] * e)[0] - self.field(p - np.eye(3)[a] * e)[0] for a in range(3)], 1))

    def skin(self, limb, axis, around, cap):
        """Rays from a limb's middle line out to the skin. axis: its points; up: which way u = 0 faces."""
        n = len(axis)
        way = unit(np.gradient(axis, axis=0))
        up = np.array((0, 0, 1.)) if limb in (1, 2, 3, 5, 6) else np.array((1., 0, 0)) if limb == 0 else np.array((-.7, -.4, .6))
        u = np.arange(around + 1) / around                       # 0 and 1 are the seam, underneath
        o, ray, st = [], [], []
        for i in range(n + cap):
            j = min(i, n - 1)
            f = unit(up - way[j] * (up @ way[j]))
            g = np.cross(way[j], f)
            lean = 0 if i < n else (i - n + 1) / cap * np.pi / 2 * .999
            for k in u:
                a = (k - .5) * 2 * np.pi
                o.append(axis[j])
                ray.append((f * np.cos(a) + g * np.sin(a)) * np.cos(lean) + way[j] * np.sin(lean))
                st.append((k, (i + .5) / (n + cap)))
        o, ray = np.array(o), np.array(ray)
        def out(f, far):                                         # how far along its ray each leaves f, and whether it does
            lo, hi, inside = np.zeros(len(o)), np.full(len(o), far), np.ones(len(o), bool)
            for q in np.linspace(.01, 1, 40) * far:
                new = inside & (f(o + ray * q) > 0)
                hi[new], lo[new], inside[new] = q, q - far / 39, False
            for _ in range(12):
                m = (lo + hi) / 2
                v = f(o + ray * m[:, None]) > 0
                hi, lo = np.where(v, m, hi), np.where(v, lo, m)
            return (lo + hi) / 2, inside
        c, r = self.limbs[limb]
        r1, buried = out(lambda p: self.field(p)[0], .30 * self.s)
        r2, _ = out(lambda p: (np.linalg.norm(p[:, None] - c[None], axis=2) - r[None]).min(1), .30 * self.s)
        p = o + ray * np.where(buried, r2, r1)[:, None]
        d = self.field(p)[1]
        other = d[limb] - d.min(0)                               # beyond the seam this is another limb's skin: it dives under
        p = p - np.where(buried, 0, smooth(.002, .040, other / self.s) * .030 * self.s)[:, None] * self.normal(p)
        return p, np.array(st), buried | (other > .045 * self.s)


def build(arm, body, claws):
    f = Foot(arm, claws.data, body)
    s = f.s
    pos, st, wear, group, faces = [], [], [], [], []
    names = ["meta_l", "toe_l"] + [n + str(i) + "_l" for i in (2, 3, 4) for n in ("dig", "tip")] + ["shin_l", "hock_l"]

    def add(p, uv, hidden, weights, around, alpha):
        first, rows = sum(len(x) for x in pos), len(p) // (around + 1)
        pos.append(p), st.append(uv), wear.append(alpha), group.append(weights)
        for i in range(rows - 1):
            for k in range(around):
                q = [i * (around + 1) + k, i * (around + 1) + k + 1, (i + 1) * (around + 1) + k + 1, (i + 1) * (around + 1) + k]
                if not hidden[q].all():
                    faces.append([first + x for x in q])

    def follow(p):
        """How much each toe's bones carry the skin here: shared by nearness, so that a fork bends with both its toes."""
        d = f.field(p)[1][1:4]
        share = np.exp(-(d - d.min(0)) / (.022 * s))
        share = share / share.sum(0)
        w = np.zeros((len(p), 10))
        for i, (way, long) in enumerate(f.toes):
            a = np.clip(((p - f.ball) @ way) / (long - .225 * s), 0, 1.2)
            tip = smooth(.50, .72, a)
            w[:, 3 + 2 * i], w[:, 2 + 2 * i] = tip * share[i], smooth(.12, .42, a) * (1 - tip) * share[i]
        w[:, 1] = 1 - w.sum(1)
        return w

    # the leg down to the ground: at the top it lies on the old skin and fades into it
    t = np.concatenate([np.linspace(TOP, .86, 17), np.linspace(.92, 1.16, 6)])[:, None]
    low = f.ball * (1, 1, 0) + np.array((-.03, 0, .13)) * s
    axis = f.ankle * (1 - t) + low * t
    axis[:, 2] = np.maximum(axis[:, 2], .03 * s)
    p, uv, hidden = f.skin(0, axis, 32, 3)
    down = np.concatenate([np.repeat(t[:, 0], 33), np.full(3 * 33, 1.2)])
    tris = [tuple(q.vertices) for q in body.data.polygons if q.material_index == 0]
    old = BVHTree.FromPolygons([Vector(c) for c in coords(body.data)], tris)
    mid = np.concatenate([np.repeat(axis, 33, 0), np.repeat(axis[-1:], 99, 0)])
    for i in np.flatnonzero(down < .95):
        d = p[i] - mid[i]
        r = np.linalg.norm(d)
        hit = old.ray_cast(Vector(mid[i]), Vector(d / r), 1.0)
        if hit[0] is not None:
            was = hit[3] + .006 * s
            k = float(smooth(.95, FADE, down[i]))
            r = max(r * (1 - k) + was * k, was if down[i] < FADE + .04 else 0)
            p[i] = mid[i] + d / np.linalg.norm(d) * r
    k = smooth(.70, 1.02, down)[:, None]
    w = follow(p) * k
    w[:, 0] += 1 - k[:, 0]
    a, b, c = f.bend(p)                                      # just as the skin it lies on
    w[:, 8], w[:, 9], w[:, 0] = w[:, 0] * a, w[:, 0] * b, w[:, 0] * c
    add(p, uv * (1, .5), hidden & (down > .6), w, 32, smooth(TOP, TOP + .18, down))

    ends = []
    for i in range(3):
        c, r = f.limbs[1 + i]
        axis = np.array([np.interp(np.linspace(.02, 1, 25), np.linspace(0, 1, len(c)), c[:, k]) for k in range(3)]).T
        p, uv, hidden = f.skin(1 + i, axis, 26, 4)
        add(p, uv * (1, .5) + (0, .5), hidden, follow(p), 26, np.ones(len(p)))
        ends.append((c[-1], unit(c[-1] - c[-6]), .22 * s + .035 * s, .070 * s * (1, 1.08, .96)[i], 3 + 2 * i))
    for i in (5, 6):
        c, r = f.limbs[i]
        p, uv, hidden = f.skin(i, c[4:], 18, 6)
        add(p, uv * (1, .2) + (0, .55), hidden, follow(p), 18, np.ones(len(p)))
    c, r = f.limbs[4]
    p, uv, hidden = f.skin(4, c, 16, 3)
    w = np.zeros((len(p), 10))
    w[:, 0] = 1
    add(p, uv * (.6, .3) + (.2, .5), hidden, w, 16, np.ones(len(p)))
    ends.append((c[-1], unit(c[-1] - c[-4]), .15 * s, .036 * s, 0))

    P, W, A, UV = np.vstack(pos), np.vstack(group), np.concatenate(wear), np.vstack(st)
    N = f.normal(P)

    # claws: a stout curved cone, flatter below, bending down to the ground
    cp, cc, cw, cf = [], [], [], []
    for n, (at, way, long, r, bone) in enumerate(ends):
        up = np.array((0, 0, 1.)) - way * way[2]
        up = unit(up) if n < 3 else unit(np.array((-.5, -.3, .5)) - way * (way @ np.array((-.5, -.3, .5))))
        side, first = np.cross(way, up), sum(len(x) for x in cp)
        ring, rows = 14, 12
        for j in range(rows):
            q = j / (rows - 1)
            bend = 1.05 * q ** 1.25
            # the middle line is an arc: first along the toe, then over and down
            t_ = np.linspace(0, q, 12)
            b = 1.05 * t_ ** 1.25
            c = at - way * .035 * s + long * np.trapezoid(np.cos(b)[:, None] * way - np.sin(b)[:, None] * up, t_, axis=0) + up * .020 * s
            fwd, u_ = np.cos(bend) * way - np.sin(bend) * up, np.cos(bend) * up + np.sin(bend) * way
            w_ = r * (1 - q ** 1.9) ** .78 + .0006
            a = np.arange(ring) / ring * 2 * np.pi
            y = np.sin(a)
            p = c + (np.cos(a)[:, None] * side * .84 + np.where(y > 0, y * 1.12, y * .70)[:, None] * u_) * w_
            if n < 3:
                p[:, 2] = np.maximum(p[:, 2], .006 * s)
            cp.append(p)
            streak = .5 + .5 * np.sin(a * 5 + n * 2.1) * np.sin(a * 3 + 1 + n)
            horn = np.array((.026, .021, .018)) * (1 - q) + np.array((.060, .048, .038)) * q
            cc.append(horn * (.72 + .5 * streak[:, None]) * (.55 + .45 * smooth(.05, .3, q)))
            cw += [bone] * ring
        for j in range(rows - 1):
            for k in range(ring):
                cf.append([first + j * ring + k, first + j * ring + (k + 1) % ring, first + (j + 1) * ring + (k + 1) % ring, first + (j + 1) * ring + k])
    CP, CC, CW = np.vstack(cp), np.vstack(cc), np.eye(10)[cw]
    return f, names, (P, N, faces, UV, W, A), (CP, None, cf, None, CW, CC)


def holes(f, P, faces):
    """Looks at the foot from all sides: is there skin wherever there should be? Gives the worst gaps, in metres."""
    tree = BVHTree.FromPolygons([Vector(p) for p in P], faces)
    rng, s = np.random.default_rng(3), f.s
    n = 6000
    to = f.ball + rng.uniform((-.15, -.25, -.12), (.80, .45, .30), (n, 3)) * s
    d = unit(rng.normal(size=(n, 3)) * (1, 1, .8))
    at = to + d * 1.6 * s
    hit, p = np.zeros(n, bool), at.copy()
    for _ in range(90):                                           # walks in until it meets the shape itself
        v = f.field(p)[0]
        hit |= v < .0015 * s
        p = np.where(hit[:, None], p, p - d * np.maximum(v, .001)[:, None] * .8)
    p = p[hit & (p[:, 2] > .012 * s) & (p[:, 2] < f.ankle[2] * .36)]
    gap = np.array([tree.find_nearest(Vector(q))[3] for q in p])
    worst = p[gap.argsort()[-3:]]
    return len(p), float(gap.max()), int((gap > .012 * s).sum()), worst.round(2).tolist()


def bones(arm, f):
    """Two more bones to each toe. Theirs are the same on both sides, mirrored."""
    bpy.context.view_layer.objects.active = arm
    arm.hide_set(False)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b in [b for b in eb if b.name[:3] in ("dig", "tip") or b.name[:4] == "hock"]:
        eb.remove(b)
    for side, m in (("l", 1), ("r", -1)):
        e = eb.new("hock_" + side)
        e.head, e.tail = eb["meta_" + side].head, eb["meta_" + side].head + Vector((0, 0, -.12 * f.s))
        e.roll, e.parent, e.use_connect = 0, eb["shin_" + side], False
        for i in range(3):
            c, _ = f.limbs[1 + i]
            at = lambda t: Vector([float(np.interp(t, np.linspace(0, 1, len(c)), c[:, k])) * (m if k == 1 else 1) for k in range(3)])
            up = eb["toe_" + side]
            for name, a, b in (("dig", .08, .58), ("tip", .58, 1.0)):
                e = eb.new(f"{name}{i + 2}_{side}")
                e.head, e.tail, e.parent, e.use_connect = at(a), at(b), up, False
                e.align_roll(Vector((0, 0, 1)))
                up = e
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"


def ankles(scene, f):
    """Shares the skin and the down round both ankles out again, with the half-way joint."""
    for ob in (scene.objects["rex_game_body"], scene.objects["rex_game_feathers"]):
        g = {n: ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n) for n in (k + "_" + s for s in "lr" for k in ("shin", "hock", "meta"))}
        name = {v.index: k for k, v in g.items()}
        c = coords(ob.data)
        shares, n = np.stack(f.bend(c), 1), 0
        for v in ob.data.vertices:
            for s in "lr":
                mine = [q for q in v.groups if name.get(q.group, "??")[-2:] == "_" + s]
                t = sum(q.weight for q in mine)
                if t > 0:
                    n += 1
                    for k, w in zip(("shin", "hock", "meta"), shares[v.index]):
                        g[k + "_" + s].add([v.index], float(t * w), "REPLACE")
        print("DONE ankles", ob.name, n, "points")


def make(scene, arm, name, parts, names, mat, colours):
    """Left and right in one object."""
    P, N, faces, UV, W, extra = parts
    n = len(P)
    co = np.vstack([P, P * (1, -1, 1)])
    fc = faces + [[n + i for i in q[::-1]] for q in faces]
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old)
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], fc)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    # the way round of the faces is found from their own shape
    c = np.array([p.center for p in me.polygons][:len(faces)])
    nn = np.array([p.normal for p in me.polygons][:len(faces)])
    if N is not None:
        out = (nn * N[[q[0] for q in faces]]).sum(1).sum() > 0
    else:
        mid = np.array([P[[i for i in q]].mean(0) for q in faces])
        ring = 14
        axis = np.array([P[(q[0] // ring) * ring:(q[0] // ring) * ring + ring].mean(0) for q in faces])
        out = (nn * (mid - axis)).sum() > 0
    if not out:
        me.flip_normals()
    me.shade_smooth()
    vi = np.array([l.vertex_index for l in me.loops])
    uv = np.zeros((len(co), 2)) if UV is None else np.vstack([UV, UV])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv[vi].astype("f").ravel())
    rgb = np.ones((len(co), 4))
    if colours:
        rgb[:, :3] = np.vstack([extra, extra])
    else:
        rgb[:, 3] = np.concatenate([extra, extra])
    me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER").data.foreach_set("color", rgb[vi].astype("f").ravel())
    if N is not None:
        me.normals_split_custom_set_from_vertices(np.vstack([N, N * (1, -1, 1)]).tolist())
    for i, g in enumerate(names):
        for side, first in ((g, 0), (g[:-1] + "r", n)):
            vg = ob.vertex_groups.new(name=side)
            for k in np.flatnonzero(W[:, i] > .002):
                vg.add([int(k) + first], float(W[k, i]), "REPLACE")
    ob.parent = arm
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    me.materials.append(mat)
    return ob


def mark(arm, body, f):
    """The part of the old skin the new feet replace."""
    c = coords(body.data)
    names = [g.name for g in body.vertex_groups]
    mine = np.array([sum(g.weight for g in v.groups if names[g.group].split("_")[0] in ("meta", "toe")) > .5 for v in body.data.vertices])
    a = f.ankle * (1, 1, 1)
    q = c * np.where(c[:, 1:2] < 0, (1, -1, 1), (1, 1, 1))
    axis = f.ball - a
    t = ((q - a) @ axis) / (axis @ axis)
    gone = mine & (t > FADE)
    at = body.data.attributes.get("old_foot")
    if at:
        body.data.attributes.remove(at)
    body.data.attributes.new("old_foot", "INT", "POINT").data.foreach_set("value", gone.astype(int))
    return int(gone.sum())


def material(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (*rgb, 1)
    return m


def main(save=None):
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    arm, body, claws = (scene.objects["rex_game_" + n] for n in ("rig", "body", "claws"))
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    f, names, skin, horn = build(arm, body, claws)
    bones(arm, f)
    ankles(scene, f)
    make(scene, arm, "rex_game_feet", skin, names, material("rex_foot", (.16, .10, .07)), False)
    make(scene, arm, "rex_game_toeclaws", horn, names, material("rex_claw_foot", (.06, .05, .04)), True)
    gone = mark(arm, body, f)
    print("DONE holes: looked at, widest gap, how many, where", *holes(f, skin[0], skin[2]))
    arm.data.pose_position = "POSE"
    print("DONE feet: size", round(f.s, 3), "skin", len(skin[0]) * 2, "points", len(skin[2]) * 2, "faces, claws", len(horn[2]) * 2,
          "lowest mm", round(float(skin[0][:, 2].min()) * 1000), round(float(horn[0][:, 2].min()) * 1000), "old points left out", gone,
          "claw tips", [tuple(np.round(horn[0][i * 168 + 154], 2).tolist()) for i in range(4)], flush=True)
    if save:
        for i in bpy.data.images:                                # textures are found next to it, whichever copy was opened
            name = os.path.basename(i.filepath.replace("\\", "/"))
            if name and os.path.isfile(os.path.join(os.path.dirname(os.path.abspath(save)), "textures", name)):
                i.filepath_raw = "//textures/" + name
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(save), relative_remap=False, copy=True)


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
