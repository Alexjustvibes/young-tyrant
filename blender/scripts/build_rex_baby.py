"""The hatchling: the grown rex's own mesh and skeleton pulled into baby proportions, in tan down.

  blender -b blender/rex_rigged.blend -P blender/scripts/build_rex_baby.py -- OUT_DIR [views] [samples] [save.blend]
Every vertex moves with the bones it already follows, each bone getting its own size, so the skin, mouth, teeth
and texture layout stay exactly those of the adult. Colours are painted before the reshaping, while everything
is still where build_rex_colours.py expects it. Writes textures/rex_colour_baby.png and rex_eye_baby.png.

REX_AGE=1 (the default) is the hatchling; REX_AGE=.5 makes the youngster halfway to grown, named "youth".
"""
import bpy
import os
import sys
import time
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))


def tools(name):
    ns = {"__name__": name, "__file__": os.path.join(HERE, name + ".py")}
    exec(compile(open(ns["__file__"], encoding="utf8").read(), ns["__file__"], "exec"), ns)
    return ns


F, R = tools("build_rex_feathers"), tools("build_rex_rig")
C = F["C"]
ss, hexc, mix, to_srgb = (C[k] for k in ("ss", "hexc", "mix", "to_srgb"))

# ---------- proportions: size along, across and up, against the adult ----------
SHAPE = {
    "hips": (.74, 1.06, 1.00), "chest": (.70, 1.08, 1.04), "neck1": (.80, 1.14, 1.10), "neck2": (.80, 1.24, 1.16),
    "head": (1.38, 1.36, 1.36), "tail1": (.66, .92, .90), "tail2": (.66, .86, .85), "tail3": (.64, .82, .82),
    "tail4": (.62, .82, .82), "tail5": (.60, .90, .90), "tail6": (.60, 1.0, 1.0),
    "thigh": (.84, .92, .76), "shin": (.78, .80, .86), "meta": (.84, .86, 1.02), "toe": (1.52, 1.48, 1.42),
    "arm": (1.05, .92, 1.08), "hand": (1.05, .92, 1.08),
}
SNOUT = .46            # how much of the snout's length is lost
EYE, EYE_REACH = .45, .50    # how much the skin around the eye opens up, and how far around it
BALL, BALL_OUT = 2.15, .012  # the eyeball itself: size, and how far it sits outward
CLAW = .60             # claw size against the bigger feet
WEB = .24              # how far the webbing between them draws back
TOE = .80              # toe thickness; their length and spread stay
BROW = .115            # height of the ridge over each eye, metres on the adult
TOOTH = .42            # tooth length against the adult's
CROWN = .16            # extra height in the braincase
AGE = float(os.environ.get("REX_AGE", 1))      # 1 hatchling, 0 grown
NAME = "baby" if AGE > .75 else "youth"
SHAPE = {k: tuple(1 + (x - 1) * AGE for x in v) for k, v in SHAPE.items()}
SNOUT, EYE, BALL_OUT, WEB, CROWN = (x * AGE for x in (SNOUT, EYE, BALL_OUT, WEB, CROWN))
BALL, CLAW, TOE, TOOTH = (1 + (x - 1) * AGE for x in (BALL, CLAW, TOE, TOOTH))
BROW *= max(0, 2 * AGE - 1)                    # the youngster still has some of the adult's own ridge
LENGTH = 12.0          # finished at the adult's length; the game scales every rex from there


# ---------- colours ----------
def spine_shade(f):
    return ss(.45, 1.02, f["rel"] + .22 * (f["n1"] - .5) + .10 * (f["n2"] - .5))


def down(f):
    """Tan all over, paler below, with soft brown smudges along the back and none of the adult's black."""
    c = mix(hexc("e0cda6"), hexc("bd9560"), ss(.05, .65, f["rel"] + .3 * (f["n1"] - .5)))
    c = mix(c, hexc("85603a"), .72 * spine_shade(f))
    smudge = ss(.52, .70, C["fbm"](f["p"] * [1.5, 1, .55], 2.6, 21)) * ss(.35, .7, f["rel"])
    c = mix(c, hexc("6b4a2e"), .50 * smudge * (1 - f["head"]))
    return mix(c, hexc("e2d3b2"), .8 * (1 - ss(-6.6, -5.2, f["x"])))


def skin(f):
    rel, d = f["rel"], np.hypot(f["ex"], f["ez"])
    c = down(f)
    face = mix(hexc("d3b083"), hexc("a37a4e"), ss(.45, .95, rel))
    face = mix(face, hexc("80583a"), .55 * ss(.55, 1.0, f["ex"]) * ss(.45, .8, rel))          # a darker nose
    face = mix(face, hexc("c98f78"), .35 * (1 - ss(.15, .45, rel)))                            # pink under the chin
    c = mix(c, face, ss(-.10, .22, f["ex"]))
    c = mix(c, hexc("6b4a32"), .22 * (1 - ss(.10, .24, d)) * f["head"])
    c = mix(c, hexc("6b4a32"), .45 * f["head"] * (1 - ss(.05, .13, abs(f["ez"] + .25 * f["ex"]))) * (1 - ss(-.5, -.1, f["ex"])))
    leg = mix(hexc("b08a5c"), hexc("7a5a3c"), 1 - ss(.1, .7, f["z"]))
    return mix(c, leg, f["leg"])


def plume(f, r):
    base = down(f)
    stripe = (1 - ss(.05, .15, abs(f["ez"] + .25 * f["ex"]))) * (1 - ss(-.5, -.1, f["ex"])) * f["head"]
    base = mix(base, hexc("6b4a32"), .5 * stripe)
    return base, mix(base, hexc("ecdcb8"), np.full(len(base), .5)), base * .7, np.stack([.5 + 0 * r, 0 * r, 0 * r], 1)


def coverage(f):
    """Down nearly everywhere, thinning into bare snout, belly, hands and shins."""
    x, z, y, rel = f["x"], f["z"], f["y"], f["rel"]
    ragged = .20 * (f["n1"] - .5) + .22 * (f["n2"] - .5)
    c = ss(-.10, .42, rel + .6 * ragged)
    c = np.where(x < -1.2, np.maximum(c, .55 * ss(-1.2, -2.0, x)), c)
    c = c * (1 - ss(-.35, .42, f["ex"] + .75 * (.75 - rel) + .4 * ragged))              # a peak of down between the eyes
    c = c * (1 - .9 * ss(3.3, 3.75, x) * (1 - ss(.25, .5, rel)))
    arm = ss(1.35, 1.5, x) * (1 - ss(2.45, 2.6, x)) * ss(.78, .88, y) * (1 - ss(2.3, 2.6, z))
    c = c * (1 - arm) * ss(1.25, 2.1, z + ragged)
    return c * ss(.24, .42, np.where(x > 3, np.hypot(f["ex"], f["ez"] * 1.3), 9))


def blend(name, young):
    """The hatchling's version of a colour rule mixed with the grown rex's, by age."""
    grown = {"skin": C["owl"], "plume": C["owl_feather"], "coverage": C["coverage"], "tuft": C["tail_tuft"], "dark": C["owl_dark"]}[name]
    if AGE >= 1:
        return young
    def both(*a):
        g, y = grown(*a), young(*a)
        if isinstance(g, tuple):
            return tuple(m * (1 - AGE) + n * AGE for m, n in zip(g, y))
        return g * (1 - AGE) + y * AGE
    return both


def paint(scene, body):
    pos, nor, kind = C["texel_map"](body.ob.data)
    on = kind == 0
    p, n = pos[on].astype(float), nor[on].astype(float)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    f = body.fields(p, n)
    shade = (.93 + .14 * (f["n2"] - .5))[:, None]
    rgb = np.zeros((C["SIZE"], C["SIZE"], 3), "f")
    rgb[on] = to_srgb(np.clip(skin(f) * shade * (1 - .18 * coverage(f))[:, None], 0, 1))
    rgb[kind == 1] = to_srgb(hexc("b0605c"))
    return C["save_image"]("rex_colour_" + NAME, C["spread"](rgb, kind >= 0))


def paint_eye():
    size = 128
    y, x = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    d, a = np.hypot(x, y), np.arctan2(y, x)
    young = 2 * AGE - 1                            # big dark pupils that shrink as the iris turns yellow
    iris = mix(mix(hexc("c9983e"), hexc("9a6a2c"), young), mix(hexc("7a4f1c"), hexc("4a2c14"), young), ss(.60, .86, d)) * (1 + .12 * np.sin(a * 23) * ss(.55, .7, d))[..., None]
    col = mix(iris * ss(.42 + .12 * young, .48 + .12 * young, d)[..., None], hexc("a9a298"), .55 * ss(.90, .97, d)) + .003
    px = np.ones((size, size, 4), "f")
    px[..., :3] = to_srgb(np.clip(col, 0, 1))
    img = bpy.data.images.new("rex_eye_" + NAME, size, size)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(C["TEXTURES"], "rex_eye_" + NAME + ".png"), "PNG"
    img.save()
    return img


# ---------- reshaping ----------
def weights_of(ob):
    W = np.zeros((len(ob.data.vertices), len(R["NAMES"])))
    names = {g.index: R["ID"][g.name] for g in ob.vertex_groups if g.name in R["ID"]}
    for v in ob.data.vertices:
        for g in v.groups:
            if g.group in names:
                W[v.index, names[g.group]] = g.weight
    return W / W.sum(1)[:, None]


class Warp:
    def __init__(self, eye):
        self.eye = eye
        self.old = {b[0]: np.array(b[1]) for b in R["BONES"]}
        self.new = {}
        for name, head, _, parent in R["BONES"]:
            self.new[name] = np.array(head) if parent is None else self.move(parent, np.array(head)[None])[0]

    def face(self, p):
        """Adult head to baby head, before it is made bigger: short snout, tall braincase, big eyes."""
        q = p.copy()
        side = np.where(p[:, 1] >= 0, 1, -1)
        eye = np.stack([np.full(len(p), self.eye[0]), self.eye[1] * side, np.full(len(p), self.eye[2])], 1)
        ex, ez = p[:, 0] - self.eye[0], p[:, 2] - self.eye[2]
        away = p - eye
        r = np.linalg.norm(away, axis=1)
        give = EYE * np.clip(1 - (r / EYE_REACH) ** 2, 0, 1) ** 2
        q += away * give[:, None]
        u = np.maximum(ex - .12, 0)
        q[:, 0] -= SNOUT * (u - .22 * (1 - np.exp(-u / .22)))
        q[:, 2] += CROWN * ss(-.05, .55, ez) * ss(-1.3, -.3, ex) * (1 - ss(-.05, .55, ex))
        front = ss(.15, 1.15, ex)                      # a neat little muzzle instead of a heavy one
        q[:, 1] *= 1 - .36 * AGE * front - .08 * AGE * ss(-.2, .3, ex)
        q[:, 2] -= .20 * AGE * front * (p[:, 2] - (self.eye[2] - .42))
        return q

    def move(self, bone, p):
        key = bone.split("_")[0]
        if key in ("head", "jaw"):
            return self.new["head"] + (self.face(p) - self.old["head"]) * SHAPE["head"]
        return self.new[bone] + (p - self.old[bone]) * SHAPE[key]

    def apply(self, p, W):
        out = np.zeros_like(p)
        for i, name in enumerate(R["NAMES"]):
            on = W[:, i] > 0
            if on.any():
                out[on] += self.move(name, p[on]) * W[on, i:i + 1]
        return out


def slim_toes(p, w, lines):
    """Narrows each toe around its own middle line and lowers it, keeping the sole on the ground."""
    q = p.copy()
    on = np.flatnonzero((p[:, 2] < .75) & (w > .02))
    side = np.where(p[on, 1] >= 0, 1, -1)
    flat = np.stack([p[on, 0], abs(p[on, 1])], 1)
    near, off = [], []
    for a, b in lines:
        d = b - a
        t = np.clip(((flat - a) @ d) / (d @ d), 0, 1.4)
        gap = flat - (a + t[:, None] * d)
        off.append(gap), near.append(np.linalg.norm(gap, axis=1))
    near = np.array(near)
    own = 1 / (near + .02) ** 6                            # which toe a point belongs to, blending in the webbing
    own /= own.sum(0)
    shift = sum(o[:, None] * g for o, g in zip(own, off))
    amount = (1 - TOE) * ss(.12, .42, p[on, 0]) * w[on]
    q[on, 0] -= shift[:, 0] * amount
    q[on, 1] -= side * shift[:, 1] * amount
    q[on, 2] *= 1 - .8 * amount
    # the skin between two toes draws back towards the ball, so they part like fingers and not like a duck's foot
    two = np.sort(near, 0)[:2]
    web = (1 - ss(.10, .62, (two[1] - two[0]) / (two[1] + two[0] + 1e-6))) * ss(.18, .40, p[on, 0]) * w[on]
    back = flat - lines[0][0]
    q[on, 0] -= WEB * web * back[:, 0]
    q[on, 1] -= side * WEB * web * back[:, 1]
    return q


def soften(q, p, eye, edges, rounds=30):
    """Fills the deep adult eye sockets and melts the brow ridges, leaving mouth and nostrils alone."""
    side = np.where(p[:, 1] >= 0, 1, -1)
    d = p - np.stack([np.full(len(p), eye[0]), eye[1] * side, np.full(len(p), eye[2])], 1)
    hold = (1 - ss(.30, .62, np.hypot(d[:, 0], d[:, 2] * .9))) * ss(-.42, -.24, d[:, 2])
    hold = (.85 * hold * (abs(d[:, 1]) < .45))[:, None]
    count = np.maximum(np.bincount(edges.ravel(), minlength=len(p)), 1)[:, None]
    for _ in range(round(rounds * AGE ** 3)):
        near = np.zeros_like(q)
        np.add.at(near, edges[:, 0], q[edges[:, 1]])
        np.add.at(near, edges[:, 1], q[edges[:, 0]])
        q = q + hold * (near / count - q)
    # then one clean ridge, slanting down towards the nose, a little like the adult's
    line = d[:, 2] - (.185 - .16 * d[:, 0])
    ridge = np.exp(-(line / .085) ** 2) * ss(-.42, -.12, d[:, 0]) * (1 - ss(.22, .50, d[:, 0])) * ss(.10, .26, abs(p[:, 1]))
    return q + BROW * ridge[:, None] * np.stack([0 * side, .75 * side, 0 * side + .85], 1) * SHAPE["head"]


def feather_weights(co, roots, body_co, W, tris):
    tree = BVHTree.FromPolygons([Vector(c) for c in body_co], tris)
    w = np.zeros((len(co), W.shape[1]))
    for card in range(len(co) // 6):
        hit, _, f, _ = tree.find_nearest(Vector(roots[card * 6]))
        t = list(tris[f])
        k = 1 / np.maximum(np.linalg.norm(body_co[t] - np.array(hit), axis=1), 1e-4)
        w[card * 6:card * 6 + 6] = (W[t] * (k / k.sum())[:, None]).sum(0)
    w[:, R["ID"]["head"]] += w[:, R["ID"]["jaw"]]
    w[:, R["ID"]["jaw"]] = 0
    return R["limit"](w)


def reshape(scene, body):
    arm = scene.objects[R["RIG"]]
    warp = Warp(body.eye)
    out, W = {}, {}
    body_co = R["coords"](body.ob.data)
    W[body.ob.name] = weights_of(body.ob)
    me = body.ob.data
    me.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in me.loop_triangles]
    parts = [o for o in scene.objects if o.type == "MESH" and o.name.startswith("rex_game_")]
    skin_tree = BVHTree.FromPolygons([Vector(c) for c in body_co], tris)
    parts.sort(key=lambda o: o is not body.ob)         # the skin first: the down has to follow where it settles
    # each toe's middle line, from the ball of the foot to the root of its claw
    cl = scene.objects["rex_game_claws"].data
    cc, lab = R["coords"](cl), R["islands"](cl)
    tips = [cc[lab == k].mean(0) for k in np.unique(lab)]
    ball = np.array(R["LEG"][3][:2])
    lines = [(ball, t[:2]) for t in tips if t[1] > 0 and .3 < t[0] < 1.5]
    print("DONE toes", len(lines))
    toes = [R["ID"]["toe_l"], R["ID"]["toe_r"]]
    for o in parts:
        c = R["coords"](o.data)
        if "feathers" in o.name:
            roots = np.empty(len(c) * 3, "f")
            o.data.attributes["root"].data.foreach_get("vector", roots)
            w = feather_weights(c, roots.reshape(-1, 3), body_co, W[body.ob.name], tris)
            R["attach"](o, w, arm)
        else:
            w = weights_of(o)
        if "teeth" in o.name:                      # shorter, still standing on the same gums
            lab = R["islands"](o.data)
            for k in np.unique(lab):
                m = lab == k
                z = c[m, 2]
                gum = z.max() if "lower" not in o.name else z.min()
                c[m, 2] = gum + (z - gum) * TOOTH
        if "eyes" in o.name:
            for side in (1, -1):
                m = c[:, 1] * side > 0
                mid = c[m].mean(0)
                c[m] = mid + (c[m] - mid) * BALL / (1 + EYE) + (0, BALL_OUT * side, 0)
        if "claw" in o.name:                       # shrink towards the end that is buried in the toe
            lab = R["islands"](o.data)
            for k in np.unique(lab):
                m = lab == k
                deep = [(Vector(q) - hit).dot(n) for q in c[m] for hit, n, _, _ in [skin_tree.find_nearest(Vector(q))]]
                base = c[m][np.argsort(deep)[:4]].mean(0)
                c[m] = base + (c[m] - base) * CLAW
        if o is body.ob or "claw" in o.name:
            foot = slim_toes(c, w[:, toes].sum(1), lines)
            if o is body.ob:                       # relax the crease where the toes meet
                e = np.array([x.vertices[:] for x in o.data.edges])
                count = np.maximum(np.bincount(e.ravel(), minlength=len(c)), 1)[:, None]
                ease = (.5 * w[:, toes].sum(1) * ss(.05, .2, c[:, 0]) * (1 - ss(.42, .62, c[:, 0])) * (c[:, 2] < .75))[:, None]
                for _ in range(8):
                    near = np.zeros_like(foot)
                    np.add.at(near, e[:, 0], foot[e[:, 1]])
                    np.add.at(near, e[:, 1], foot[e[:, 0]])
                    foot = foot + ease * (near / count - foot)
            out[o.name] = warp.apply(foot, w)
        else:
            out[o.name] = warp.apply(c, w)
        W[o.name] = w
        if o is body.ob:
            before = out[o.name]
            out[o.name] = soften(before, c, warp.eye, np.array([e.vertices[:] for e in o.data.edges]))
            settle = out[o.name] - before
        if "feathers" in o.name:
            for card in range(len(c) // 6):
                _, _, f, _ = skin_tree.find_nearest(Vector(roots[card * 3 * 6:card * 3 * 6 + 3]))
                out[o.name][card * 6:card * 6 + 6] += settle[list(tris[f])].mean(0)
    # nowhere may the new skin swallow the down
    coat, now = out["rex_game_feathers"], BVHTree.FromPolygons([Vector(c) for c in out[body.ob.name]], tris)
    for i, c in enumerate(coat):
        hit, normal, _, _ = now.find_nearest(Vector(c), .3)
        if hit is not None:
            gap, need = (Vector(c) - hit).dot(normal), .008 + .011 * ((i % 6) // 2)
            if gap < need:
                coat[i] = c + np.array(normal) * (need - gap)
    ground = min(v[:, 2].min() for n, v in out.items() if n in (body.ob.name, "rex_game_claws"))
    whole = np.concatenate([out[body.ob.name], out["rex_game_claws"]])
    k = LENGTH / np.ptp(whole[:, 0])
    place = lambda p: (p - (0, 0, ground)) * k
    for o in parts:
        o.data.vertices.foreach_set("co", place(out[o.name]).astype("f").ravel())
        if "feathers" not in o.name and "custom_normal" in o.data.attributes:
            o.data.attributes.remove(o.data.attributes["custom_normal"])
        o.data.update()
    # the coat is lit like the new body under it
    coat = scene.objects["rex_game_feathers"]
    bc, fc = place(out[body.ob.name]), place(out[coat.name])
    tree = BVHTree.FromPolygons([Vector(c) for c in bc], tris)
    bn = np.array([v.normal[:] for v in me.vertices])
    n = np.zeros_like(fc)
    for card in range(len(fc) // 6):
        base = fc[card * 6:card * 6 + 2].mean(0)
        hit, _, f, _ = tree.find_nearest(Vector(base))
        n[card * 6:card * 6 + 6] = bn[list(tris[f])].mean(0)
        lean = fc[card * 6 + 4:card * 6 + 6].mean(0) - base
        lean /= max(np.linalg.norm(lean), 1e-6)
        n[card * 6 + 2:card * 6 + 4] += .11 * lean
        n[card * 6 + 4:card * 6 + 6] += .22 * lean
    n /= np.linalg.norm(n, axis=1)[:, None]
    coat.data.normals_split_custom_set_from_vertices(n.tolist())

    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    bones = []
    for name, head, tail, parent in R["BONES"]:
        eb = arm.data.edit_bones[name]
        h, t = place(warp.new[name][None])[0], place(warp.move(name, np.array(tail)[None]))[0]
        eb.head, eb.tail, eb.roll = h, t, 0
        bones.append((name, Vector(h), Vector(t), parent))
    bpy.ops.object.mode_set(mode="OBJECT")
    # where the game hangs things: middle of the chest and the jaw, in the finished model
    for spot, bone, at in (("chest", "chest", (.9, 0, 2.7)), ("jaw", "jaw", (3.3, 0, 3.66)), ("hip", "hips", (0, 0, 3.1)),
                           ("head_back", "head", (2.9, 0, 3.6)), ("nose", "head", (4.7, 0, 3.6))):
        print("DONE mount", spot, place(warp.move(bone, np.array(at)[None]))[0].round(2).tolist())
    return arm, bones, k


# ---------- pictures ----------
def beg(arm):
    """Looking up with its mouth open, to see how the neck, throat and jaw bend."""
    for name, a in (("chest", -.12), ("neck1", -.22), ("neck2", -.22), ("head", -.12), ("jaw", .52), ("tail1", -.10), ("tail3", .14)):
        pb, rest = arm.pose.bones[name], arm.data.bones[name].matrix_local.to_3x3()
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (rest.inverted() @ Matrix.Rotation(a, 3, "Y") @ rest).to_quaternion()
    bpy.context.view_layer.update()


def look(cam, view):
    d, dist, at = {"side": ((.10, 1, .08), 15.0, (-1.4, 0, 2.7)), "hero": ((.85, 1, .28), 15.0, (-.8, 0, 2.7)),
                   "front": ((1, .22, .12), 13.5, (0, 0, 2.9)), "head": ((.75, 1, .16), 7.2, (3.1, 0, 4.4)),
                   "beg": ((.62, 1, .10), 13.0, (-.2, 0, 3.2)), "feet": ((.9, 1, .75), 6.0, (.7, 0, .7)), "back": ((-.8, .8, .7), 15.5, (-1.4, 0, 2.4))}[view]
    d = Vector(d).normalized()
    cam.location, cam.rotation_euler = Vector(at) + d * dist, d.to_track_quat("Z", "Y").to_euler()


def main(out, views, samples, save):
    clock = time.time()
    say = lambda *a: print("DONE", *a, round(time.time() - clock, 1), flush=True)
    out = os.path.abspath(out)                     # Blender would otherwise save beside the drive root
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    arm = scene.objects[R["RIG"]]
    if arm.animation_data:
        arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    body = C["Body"](scene)
    global skin, plume, coverage
    tuft, dark = blend("tuft", lambda f: np.zeros(len(f["x"]))), blend("dark", lambda f: np.full(len(f["x"]), .5))
    skin, plume, coverage = blend("skin", skin), blend("plume", plume), blend("coverage", coverage)
    img = paint(scene, body)
    say("skin")

    C["coverage"], C["tail_tuft"], C["owl_dark"] = coverage, tuft, dark
    C["SCHEMES"]["owl"] = (skin, plume, "9a6a2c")
    F["GAP"], F["GROW"] = float(os.environ.get("REX_GAP", .33)), 1.32
    lay = C["place_feathers"]
    C["place_feathers"] = lambda *a: (lambda q: (*q[:4], q[4] * (1 - .4 * AGE)))(lay(*a))        # down lies closer than plumes
    old = scene.objects["rex_game_feathers"]
    mat = old.data.materials[0]
    bpy.data.objects.remove(old)
    me, _ = F["build_cards"](body)
    me.materials.append(mat)
    coat = bpy.data.objects.new("rex_game_feathers", me)
    scene.collection.objects.link(coat)
    say("down", len(me.vertices) // 6, "cards")

    for name, pic in (("rex_game_body", img), ("rex_game_eyes", paint_eye())):
        m = scene.objects[name].data.materials[0]
        s = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        s.inputs["Base Color"].links[0].from_node.image = pic
    arm, bones, k = reshape(scene, body)
    arm["age"] = AGE
    say("reshaped, enlarged", round(k, 3), {b[0]: [round(x, 2) for x in b[1]] for b in bones if not b[0].endswith("_r")})
    if save:
        F["save_portable"](save)
        say("saved")
    if views[0] == "none":
        return
    cam = C["studio"](scene, samples)
    for v in views:
        look(cam, v)
        if v == "beg":                             # keep this one last
            beg(arm)
        scene.render.filepath = os.path.join(out, f"{NAME}_{v}.png")
        bpy.ops.render.render(write_still=True)
        say(v)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], (a[1] if len(a) > 1 else "hero").split(","), int(a[2]) if len(a) > 2 else 8, a[3] if len(a) > 3 else None)
