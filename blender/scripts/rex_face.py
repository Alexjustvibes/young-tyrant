"""Finishing touches to the rex's head, made as it is exported: nothing here is saved back to the .blend files.

face_forward: a tyrannosaur looks ahead with both eyes. The skull is broad behind them and the snout narrow in front,
so each eye, with its brow and socket, is turned from the side of the head towards the front.
nostrils: real hollows sunk into the snout, with a raised rim.
mouth: gums along both jaws with every tooth seated in its own collar, and teeth stained by use once they are old enough.
"""
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# turn: how far each eye swings forward (radians). wide: how much broader the cheeks behind it are, slim: how much
# narrower the snout before it, both as shares of the head's width there. reach: how far round the eye the skull turns with it (metres on the grown one).
# open: how far the brow is tilted up towards the middle, so the young look wide-eyed, not cross. deep: how far the eyeballs are set back (metres).
# lids: how far the opening between the lids swings forward, where that is more than the socket does.
LOOK = {
    "tyrant": dict(turn=1.22, lids=1.24, deep=.01, wide=.07, slim=0, reach=.40, open=0, bust=1),
    "youngster": dict(turn=.84, wide=.12, slim=.13, reach=.50, open=.12),
    "chick": dict(turn=.80, wide=.10, slim=-.05, reach=.46, open=.05),
}


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def coords(me):
    a = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def leave_out(me, gone):
    """Takes away the points marked, with their faces."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v, g in zip(bm.verts, gone) if g], context="VERTS")
    bm.to_mesh(me)
    bm.free()


def ball(p):
    """The middle and radius of the eyeball these points lie on."""
    fit = np.linalg.lstsq(np.c_[2 * p, np.ones(len(p))], (p * p).sum(1), rcond=None)[0]
    return fit[:3], float(np.sqrt(fit[3] + fit[:3] @ fit[:3]))


def gaze(side, form):
    """Which way an eye looks once it is turned: forward, sideways, up."""
    a = LOOK[form].get("lids", LOOK[form]["turn"])
    g = np.array((.10, 1, .04)) / np.linalg.norm((.10, 1, .04))
    return np.array((g[0] * np.cos(a) + g[1] * np.sin(a), side * (g[1] * np.cos(a) - g[0] * np.sin(a)), g[2]))


def bust(c, eye, side_eye=None, jaw=0):
    """The grown head seen from the front: a broad, boxy snout that widens down to a straight lip, full cheeks and a deep
    chin, eyes set well apart, and over each a heavy brow that sweeps up from the bridge of the nose to a horn at its outer end.
    side_eye: set for an eyeball, which moves whole. jaw: how far each point belongs to the lower jaw. Metres on the grown head."""
    x, y, z = c.T.copy() if side_eye is None else np.repeat(side_eye[:, None], len(c), 1)
    ay, s = np.abs(y), np.sign(y)
    down = smooth(4.20, 3.50, z)
    k = 1 + .17 * smooth(eye[0] + .10, eye[0] + .75, x) * (.20 + .80 * down) + .08 * smooth(4.85, 5.12, x) * down * (1 - jaw)
    k += .16 * np.exp(-((x - 4.05) / .32) ** 2 - ((z - 3.48) / .36) ** 2) + .06 * np.exp(-((x - 3.62) / .34) ** 2 - ((z - 3.52) / .34) ** 2)   # fat on the cheeks
    k += .10 * smooth(3.36, 3.16, z) * smooth(3.7, 4.3, x)                                    # a jaw nearly as broad as the snout
    k *= 1 - .07 * smooth(3.15, 3.55, x)                                                      # narrower than deep
    around = np.exp(-(((x - eye[0]) / .34) ** 2 + ((ay - eye[1]) / .30) ** 2 + ((z - eye[2]) / .34) ** 2)) * smooth(.05, .30, ay)
    c[:, 1] += y * (k - 1) + s * .05 * around
    if side_eye is not None:
        return
    c[:, 2] -= .055 * smooth(4.72, 5.05, x) * np.exp(-((z - 3.36) / .16) ** 2)                 # a straight lip across the front
    c[:, 2] += .040 * np.exp(-((x - 4.60) / .26) ** 2 - ((z - 3.33) / .15) ** 2) * (1 - jaw)          # nor hanging at the sides
    c[:, 0] -= .125 * smooth(4.35, 5.0, x) * jaw                                               # the chin stands back, so the upper front teeth hang before it
    c[:, 0] += .055 * smooth(3.45, 4.30, x) * jaw                                              # the whole front of the jaw a touch forward, in one piece: its shape and angle kept
    c[:, 2] -= 1.0 * np.maximum(3.34 - z, 0) * smooth(3.65, 4.25, x)                          # the chin
    # the brow slants down to the nose: a glare. Its inner half comes down over the eye's corner, its outer end stays high
    brow = smooth(.05, .20, z - eye[2]) * smooth(.62, .42, z - eye[2]) * smooth(-.35, -.10, x - eye[0]) * smooth(.12, .26, ay)
    c[:, 2] += brow * np.interp(ay, (.10, .27, .38, .52, .68), (-.09, -.12, -.09, 0, .05))
    # a flat forehead, level from brow to brow, with no bump between the eyes
    roof = eye[2] + np.interp(x - eye[0], (-.60, -.30, 0, .30, .60), (.50, .31, .20, .11, .02))
    over = np.maximum(z - roof, 0)
    c[:, 2] -= .86 * over * smooth(.64, .30, np.abs(c[:, 1])) * smooth(-.62, -.25, x - eye[0]) * smooth(.62, .35, x - eye[0])
    x, ay, z = c[:, 0].copy(), np.abs(c[:, 1]), c[:, 2].copy()
    a, b = np.array((eye[0] + .36, .23, eye[2] + .03)), np.array((eye[0] + .05, .66, eye[2] + .26))
    q = np.c_[x, ay, z] - a
    t = np.clip(q @ (b - a) / ((b - a) @ (b - a)), 0, 1)
    far = np.linalg.norm(q - t[:, None] * (b - a), axis=1)
    ridge = np.exp(-(far / .115) ** 2) * smooth(.08, .24, ay) * (.12 + .88 * smooth(0, .50, t))
    c[:, 0] += ridge * (.15 + .02 * t)
    c[:, 2] += ridge * (.02 + .05 * t)
    c[:, 1] += s * ridge * .05 * t ** 2
    high = eye[2] + .33                                           # and its outer end is a blunt boss, not an ear
    c[:, 2] -= .72 * np.maximum(c[:, 2] - high, 0) * smooth(.30, .45, np.abs(c[:, 1])) * smooth(-.50, -.20, x - eye[0])


def face_forward(scene, arm, form):
    L = LOOK[form]
    head = arm.data.bones["head"]
    s = (head.tail_local - head.head_local).length / 1.958         # this head against the grown one's
    eyes = scene.objects["rex_game_eyes"]
    e = coords(eyes.data)
    balls = {side: ball(e[e[:, 1] * side > 0]) for side in (1, -1)}
    ex = balls[1][0][0]

    def broaden(x):
        return 1 + L["wide"] * np.exp(-((x - ex + .34 * s) / (.34 * s)) ** 2) - L["slim"] * np.exp(-((x - ex - .46 * s) / (.30 * s)) ** 2)

    def swing(c, k, mid, side):
        a = L["turn"] * k
        x, y = c[:, 0] - mid[0], (c[:, 1] - mid[1]) * side
        c[:, 0] = mid[0] + x * np.cos(a) + y * np.sin(a)
        c[:, 1] = mid[1] + side * (y * np.cos(a) - x * np.sin(a))

    for ob in scene.objects:
        if ob.type != "MESH" or not ob.name.startswith("rex_game_") or not any(g.name in ("head", "jaw") for g in ob.vertex_groups):
            continue
        c = coords(ob.data)
        old = c.copy()
        if ob is eyes:
            for side, (mid, _) in balls.items():
                k = c[:, 1] * side > 0
                p = c[k]
                swing(p, np.ones(len(p)), mid, side)
                p[:, 1] += mid[1] * (broaden(mid[0]) - 1)
                if L.get("bust"):
                    bust(p, np.abs(mid), mid)
                p[:, 0] -= L.get("deep", 0)                       # set back under the brow
                c[k] = p
        else:
            for side, (mid, R) in balls.items():
                d = (c - mid) * (1, 1, 1.15) / (L["reach"] * s)
                k = np.exp(-(d * d).sum(1)) * smooth(0, .55 * abs(mid[1]), c[:, 1] * side)
                i = np.flatnonzero(k > .001)
                p = c[i]
                swing(p, k[i], mid, side)
                inward = (mid[1] - p[:, 1] * side) + .7 * (p[:, 0] - mid[0])
                p[:, 2] += L["open"] * k[i] * (.45 * R + np.maximum(inward + .4 * R, 0)) * smooth(.2 * R, 1.3 * R, p[:, 2] - mid[2])
                c[i] = p
            c[:, 1] *= broaden(c[:, 0])
            if L.get("bust"):
                g = ob.vertex_groups.get("jaw")
                jaw = np.array([sum(q.weight for q in v.groups if g and q.group == g.index) for v in ob.data.vertices])
                eye = np.abs(balls[1][0])
                bust(c, eye, jaw=np.clip(jaw, 0, 1))
                if ob.name == "rex_game_body":                    # iron the bent brow out
                    e_ = np.array([q.vertices[:] for q in ob.data.edges])
                    ay = np.abs(c[:, 1])
                    low = eye[2] + .08 - .16 * smooth(.17, .27, c[:, 0] - eye[0])          # down to the bridge, but not into the lids
                    w = smooth(low, low + .08, c[:, 2]) * smooth(eye[0] - .35, eye[0] - .10, c[:, 0]) * smooth(eye[0] + .80, eye[0] + .55, c[:, 0]) * smooth(.95, .80, ay)
                    for _ in range(6):
                        total, count = np.zeros_like(c), np.zeros(len(c))
                        for a_, b_ in ((0, 1), (1, 0)):
                            np.add.at(total, e_[:, a_], c[e_[:, b_]])
                            np.add.at(count, e_[:, a_], 1)
                        c += (total / np.maximum(count, 1)[:, None] - c) * (.55 * w)[:, None]
        ob.data.vertices.foreach_set("co", c.ravel())
        ob.data.update()
        print("DONE face forward", ob.name, "moves up to mm", round(float(np.linalg.norm(c - old, axis=1).max()) * 1000), flush=True)


def bare_brows(scene):
    """The bosses over the grown one's eyes are bare, knobbly skin."""
    e, coat = coords(scene.objects["rex_game_eyes"].data), scene.objects["rex_game_feathers"].data
    mid, _ = ball(e[e[:, 1] > 0])
    c = coords(coat).reshape(-1, 6, 3)
    base, tip = c[:, :2].mean(1), c.mean(1)
    gone = np.zeros(len(c), bool)
    for p in (base, tip):
        gone |= (p[:, 0] > mid[0] - .20) & (np.abs(p[:, 1]) > .26) & (p[:, 2] > mid[2] + .06)
    leave_out(coat, np.repeat(gone, 6))
    print("DONE bare brows,", int(gone.sum()), "cards left out", flush=True)


def clear_eyes(scene, far=2.35):
    """No down standing on the lids or hanging into the eyes. far: in eyeball radii."""
    e, coat = coords(scene.objects["rex_game_eyes"].data), scene.objects["rex_game_feathers"].data
    c = coords(coat)
    base = c.reshape(-1, 6, 3)[:, :2].mean(1)
    gone = np.zeros(len(base), bool)
    for side in (1, -1):
        mid, r = ball(e[e[:, 1] * side > 0])
        d = np.linalg.norm(base - mid, axis=1)
        gone |= (d < far * r) | ((d < 2.75 * r) & (base[:, 0] > mid[0] - .9 * r) & (base[:, 1] * side > .22))
        gone |= np.linalg.norm(c.reshape(-1, 6, 3) - mid, axis=2).min(1) < 1.55 * r
    leave_out(coat, np.repeat(gone, 6))
    print("DONE cleared", int(gone.sum()), "cards from the eyes", flush=True)


# ---------- nostrils ----------
def nostrils(body, mask, deep):
    """Sinks the nostrils into the snout. mask: the picture export_rex_game.nostril_mask paints on the skin's own
    layout: G how far down inside each point is, B the raised rim. deep: metres."""
    me = body.data
    n = mask.shape[0]

    def at(uv):
        x, y = uv[0] * n - .5, uv[1] * n - .5
        i, j = int(np.floor(x)), int(np.floor(y))
        u, v = x - i, y - j
        g = lambda a, b: mask[b % n, a % n, 1:3]
        return (g(i, j) * (1 - u) + g(i + 1, j) * u) * (1 - v) + (g(i, j + 1) * (1 - u) + g(i + 1, j + 1) * u) * v
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv[0]

    b = n // 64
    some = mask[:, :, 1:3].max(2).reshape(64, b, 64, b).max((1, 3)) > .02
    some = np.pad(some, 1, mode="wrap")
    some = np.maximum.reduce([some[1 + j:65 + j, 1 + i:65 + i] for i in (-1, 0, 1) for j in (-1, 0, 1)])

    def near(f):                                                  # any of it inside, or close to it
        if not any(some[int(l[uvl].uv[1] * 64) % 64, int(l[uvl].uv[0] * 64) % 64] for l in f.loops):
            return False
        q = [l[uvl].uv for l in f.loops]
        m = sum((np.array(p) for p in q), np.zeros(2)) / len(q)
        pts = [np.array(p) for p in q] + [m] + [(np.array(p) + m) / 2 for p in q] + [(np.array(a) + np.array(b)) / 2 for a, b in zip(q, q[1:] + q[:1])]
        return max(at(p).max() for p in pts) > .02
    for _ in range(3):
        e = {e for f in bm.faces if f.material_index == 0 and near(f) for e in f.edges if e.calc_length() > .014}
        if not e:
            break
        bmesh.ops.subdivide_edges(bm, edges=list(e), cuts=1, use_grid_fill=True, use_only_quads=False)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    side = {}
    for f in bm.faces:
        if f.material_index == 0:
            for l in f.loops:
                g, b = at(l[uvl].uv)
                if g > .004 or b > .004:
                    side.setdefault(l.vert, []).append((g, b))
    way = {}
    for s in (1, -1):                                             # one direction for each hole: in, and a little up and back
        k = [v for v in side if v.co.y * s > 0]
        m = sum((v.normal for v in k), k[0].normal * 0).normalized()
        way[s] = m
    low = 0
    for v, q in side.items():
        g, b = np.mean(q, 0)
        m = way[1 if v.co.y > 0 else -1]
        v.co += v.normal * (b * deep * .16) - m * (g * deep)
        v.co.x -= g * deep * .35
        v.co.z += g * deep * .22
        low = max(low, g)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("DONE nostril hollows", len(side), "points, down to mm", round(float(low) * deep * 1000), "; body now", len(me.polygons), "faces", flush=True)


# ---------- teeth and gums ----------
# long: length of a tooth outside the lip against the plain cones it replaces. gum: how far the gum comes down, against
# the thickness of a tooth; below 0 it ends inside the lip. tuck: how far inside the lip the teeth stand. lip: how far
# the lips hang over them, like a shelf (metres). front: how long the very front ones are against the others.
# upper: how much longer the upper ones are, since the lip hides so much of them. bare: how far the upper lip draws back from the very front ones.
# below: how much of an upper tooth shows under the lip, the same all round (metres); otherwise it follows from the ones above.
# uneven: how much they differ in length. grime: how stained they are. The colours are linear light.
MOUTH = {
    "tyrant": dict(long=1.50, gum=-.35, grime=1.05, tuck=1.25, lip=.075, front=1, upper=1, bare=.30, below=.125, uneven=.34, ivory=(.56, .43, .26), flesh=(.36, .105, .095), deep=(.16, .040, .040)),
    "youngster": dict(long=1.30, gum=-.35, grime=.18, tuck=1.25, lip=.065, front=.66, upper=1.35, bare=.6, uneven=.12, ivory=(.78, .70, .52), flesh=(.46, .15, .14), deep=(.24, .065, .065)),
    "chick": dict(long=.62, gum=-.40, grime=0, tuck=1.5, lip=.050, front=.30, upper=1.0, thin=.68, uneven=.05, ivory=(.74, .68, .54), flesh=(.55, .20, .19), deep=(.32, .10, .10)),
}
SIDES, RINGS, BETWEEN = 14, 9, 8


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


def unit(v):
    return v / np.linalg.norm(v)


def lip(body, bc, mine, rim, axis, outward, hang):
    """Draws the edge of the lip out over the teeth, so that they and their gums stand in under it as under a shelf."""
    fine = np.linspace(0, len(rim) - 1, len(rim) * 6)
    pick = lambda v: np.array([np.interp(fine, np.arange(len(v)), v[:, k]) for k in range(3)]).T
    R_, A_, O_ = pick(rim), pick(axis), pick(outward)
    hang = np.interp(fine, np.arange(len(hang)), hang)
    now = coords(body.data)
    for i in np.nonzero((mine > .5) & (np.abs(bc[:, 0] - rim[:, 0].mean()) < 1.6))[0]:
        d = bc[i] - R_
        k = np.linalg.norm(d, axis=1).argmin()
        far = np.linalg.norm(d[k])
        if far > .30:
            continue
        side = d[k] @ O_[k]                                       # outside the teeth, or in the mouth
        w = np.exp(-(far / .13) ** 2) * smooth(-.06, .02, side)
        now[i] += (A_[k] * .95 + O_[k] * .30) * hang[k] * w
    body.data.vertices.foreach_set("co", now.astype("f").ravel())
    body.data.update()


def mouth(scene, form):
    L, rng = MOUTH[form], np.random.default_rng(11)
    body = scene.objects["rex_game_body"]
    bc = coords(body.data)
    names = [g.name for g in body.vertex_groups]
    part = np.zeros((len(bc), 2))
    for v in body.data.vertices:
        for g in v.groups:
            if names[g.group] in ("head", "jaw"):
                part[v.index, ("head", "jaw").index(names[g.group])] = g.weight
    for ob, bone, down in ((scene.objects["rex_game_teeth"], 0, -1), (scene.objects["rex_game_teeth_lower"], 1, 1)):
        faces = [tuple(p.vertices) for p in body.data.polygons if part[list(p.vertices), bone].mean() > .5]
        skin = BVHTree.FromPolygons([Vector(c) for c in bc], faces)
        c, row = coords(ob.data), []
        for k in islands(ob.data):
            q = c[k]
            z = q[:, 2] * down
            tip, root = q[z.argmax()], q[np.argsort(z)[:6]].mean(0)
            axis = unit(tip - root)
            hit = skin.ray_cast(Vector(tip + axis * .02), Vector(-axis), 1.0)
            full = np.linalg.norm(tip - root)
            out = np.linalg.norm(np.array(hit[0]) - tip) if hit[0] is not None else full * .5
            r = np.linalg.norm(np.cross(q - root, axis), axis=1).max()
            row.append([root, axis, full, np.clip(out / full, .35, .85), r])
        row.sort(key=lambda t: np.arctan2(t[0][1], t[0][0] - c[:, 0].min() + .02))     # round the jaw, from one corner to the other
        share = np.array([t[3] for t in row])
        for _ in range(3):
            share = np.convolve(np.pad(share, 1, mode="edge"), (.25, .5, .25), "valid")
        n = len(row)
        at = np.array([t[0] + t[1] * t[2] * (1 - h) for t, h in zip(row, share)])       # where each comes out of the lip
        axis = np.array([t[1] for t in row])
        shown = np.array([t[2] * h for t, h in zip(row, share)])
        thick = np.array([t[4] for t in row])
        gum = thick * L["gum"]
        round_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(at, axis=0), axis=1))])
        aside = smooth(.10, .32, np.abs(round_ / round_[-1] - .5))                         # 0 at the very front, 1 along the sides
        front = L["front"] if down < 0 or "bare" not in L else 1
        shown = shown * (L["upper"] if down < 0 else 1) * (front + (1 - front) * aside)
        drawn = 1 - (L.get("bare", 0) if down < 0 else 0) * (1 - aside)
        hang = L["lip"] * (1 if down < 0 else .55) * drawn
        if down < 0 and "below" in L:
            shown = (L["below"] * (1 - .25 * smooth(.40, .5, np.abs(round_ / round_[-1] - .5))) + hang) / L["long"]
        rim, rim_down = at.copy(), axis.copy()
        mid = np.array((at[:, 0].min() - .3, 0, at[:, 2].mean()))
        along, outward = np.gradient(at, axis=0), np.zeros((n, 3))
        for i in range(n):
            o = unit(np.cross(axis[i], along[i]))
            outward[i] = o if o @ (at[i] - mid) > 0 else -o
        at -= outward * (thick * L["tuck"] * ((.35 + .65 * drawn) if "below" not in L else (.25 + .75 * aside if down < 0 else 1)))[:, None]
        lip(body, bc, part[:, bone], rim, rim_down, outward, hang)
        pos, col, fc = [], [], []

        # each tooth: a stout cone, a little flattened, curving back towards the throat
        for i in range(n):
            a = axis[i]
            back = unit(np.array((-1, 0, 0)) + a * a[0])
            across = unit(np.cross(a, back))
            size = 1 + L["uneven"] * rng.uniform(-1, .7)
            long, r = shown[i] * L["long"] * size, thick[i] * 1.02 * L.get("thin", 1)
            stain, lean, streak = rng.uniform(.55, 1), rng.uniform(-.05, .05), rng.uniform(0, 1, SIDES)
            streak = .7 * streak + .3 * np.roll(streak, 1)
            first = len(pos)
            lipped = (hang[i] / long + .30) / 1.30 if "below" in L else .2      # how much of it the lip hides
            for j in range(RINGS):
                t = j / (RINGS - 1)
                w = r * (1 - t ** 1.75) ** .80 * (1 + .10 * np.exp(-((t - .22) / .16) ** 2))
                p = at[i] + a * (long * (t * 1.30 - .30)) + back * long * (.26 * t * t) + across * long * lean * t
                for m in range(SIDES):
                    b = 2 * np.pi * m / SIDES
                    pos.append(p + back * np.cos(b) * w * 1.12 + across * np.sin(b) * w * .92)
                    base = np.array(L["ivory"]) * (.92 + .16 * t)
                    v = np.clip((t - lipped) / (1 - lipped), 0, 1) * .75 + .25
                    dirt = L["grime"] * stain * np.clip(1.35 * smooth(1.0, .35, v) * (.55 + .6 * streak[m]) + .95 * smooth(.35, .8, streak[m]) * (1 - .9 * v) + .06, 0, 1)
                    brown = np.array((.060, .028, .010)) if streak[m] > .5 else np.array((.15, .056, .022))
                    c_ = base * (1 - dirt * .86) + brown * dirt * .86
                    c_ = c_ * (1 - .5 * (1 - smooth(.24, .42, t)))          # shaded where it goes into the gum
                    col.append(c_)
            for j in range(RINGS - 1):
                for m in range(SIDES):
                    q = [first + j * SIDES + m, first + j * SIDES + (m + 1) % SIDES, first + (j + 1) * SIDES + (m + 1) % SIDES, first + (j + 1) * SIDES + m]
                    fc.append(q)

        # the gum: one ridge round the jaw, swelling over every root, drawn up between the teeth and down round each neck
        first, u = len(pos), np.linspace(-.6, n - .4, int((n + .2) * BETWEEN))
        pick = lambda v: np.array([np.interp(u, np.arange(n), v[:, k]) for k in range(v.shape[1])]).T if v.ndim > 1 else np.interp(u, np.arange(n), v)
        P, A, G, T = pick(at), pick(axis), pick(gum), pick(thick)
        over = np.clip(u, 0, n - 1) - u                            # runs on a little past the last tooth and sinks away
        step = np.gradient(P, axis=0)
        P = P - over[:, None] * np.where(over[:, None] != 0, np.array([unit(at[0] - at[1]) if q > 0 else unit(at[-1] - at[-2]) for q in over]) * np.where(over > 0, -1, 1)[:, None] * -np.sign(over)[:, None] * .05, 0)
        near = np.abs(u - np.round(u))                             # 0 at a tooth, .5 between two
        peak = smooth(.10, .5, near)
        end = smooth(-.6, 0, u) * smooth(n - .4, n - 1, u)
        section = ((1.75, -.55, 1), (1.72, -.10, 1), (1.62, .38, .75), (1.36, .80, .35), (1.10, 1.0, .1), (.55, 1.02, .3), (-.55, 1.02, .3), (-1.10, 1.0, .1), (-1.42, .70, .4), (-1.75, .15, .8), (-1.95, -.60, 1))
        if down < 0:
            section = [(x * .80 if x > 1.2 else x, y, min(1, dark + .35)) for x, y, dark in section]
        for i in range(len(u)):
            tangent = unit(P[min(i + 1, len(u) - 1)] - P[max(i - 1, 0)])
            o = unit(np.cross(A[i], tangent))
            o = o if o @ (P[i] - mid) > 0 else -o
            swell = 1.10 - .30 * peak[i]
            h = G[i] * end[i] - (1 - end[i]) * .03
            for k, (x, y, dark) in enumerate(section):
                tall = h - (1 - y) * T[i] * .8
                pos.append(P[i] + o * x * T[i] * swell * (1 if abs(x) > 1.2 else 1 - .25 * peak[i]) + A[i] * tall)
                f = np.array(L["flesh"]) * (1 - .55 * dark) + np.array(L["deep"]) * .55 * dark
                f = f * (1 - .30 * peak[i] * (1 - dark)) * (1 + .22 * (y > .6) * (1 - peak[i]))
                f = f * (1 - .35 * L["grime"] * rng.uniform(0, .7) * (y > .3))
                col.append(f)
        m = len(section)
        for i in range(len(u) - 1):
            for k in range(m - 1):
                a_ = first + i * m + k
                fc.append([a_, a_ + 1, a_ + m + 1, a_ + m])
        me = bpy.data.meshes.new(ob.data.name + "_new")
        me.from_pydata([tuple(p) for p in pos], [], fc)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.shade_smooth()
        me.materials.append(ob.data.materials[0])
        me.uv_layers.new(name="UVMap")
        rgb = np.ones((len(me.loops), 4), "f")
        rgb[:, :3] = np.clip(np.array(col), 0, 1)[[l.vertex_index for l in me.loops]]
        me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER").data.foreach_set("color", rgb.ravel())
        ob.data = me
        for g in list(ob.vertex_groups):
            ob.vertex_groups.remove(g)
        ob.vertex_groups.new(name=("head", "jaw")[bone]).add(list(range(len(pos))), 1, "REPLACE")
        print("DONE mouth", ob.name, n, "teeth, shown mm", (shown[:n // 2 + 1:3] * 1000).round().tolist(), "shares", share[:n // 2 + 1:3].round(2).tolist(), len(me.polygons), "faces", flush=True)
