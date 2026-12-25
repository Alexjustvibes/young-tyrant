"""The hatchling, reshaped again from the grown rex: a real young tyrannosaur instead of a cartoon one.

  blender -b blender/rex_baby.blend -P blender/scripts/rework_rex_baby.py -- blender/rex_animated.blend blender/rex_baby.blend
Both have the very same skin, point for point, so every point is taken from the grown one in OLD.blend and moved with
the bones it follows, each bone having its own size. Colours, texture layout and down stay as they are; the down
rides along on the skin. Can be run again after changing the numbers. Run build_rex_feet.py and build_rex_anims.py after it.
"""
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
B = {"__name__": "rex_baby", "__file__": os.path.join(HERE, "build_rex_baby.py")}
exec(compile(open(B["__file__"], encoding="utf8").read(), B["__file__"], "exec"), B)
R, ss = B["R"], B["ss"]

# size along, across and up, against the grown rex
B["SHAPE"] = {
    "hips": (.80, .84, .86), "chest": (.78, .86, .88), "neck1": (.94, .90, .92), "neck2": (.96, .98, .98),
    "head": (1.22, 1.20, 1.20), "tail1": (.80, .76, .76), "tail2": (.80, .72, .72), "tail3": (.78, .70, .70),
    "tail4": (.76, .72, .72), "tail5": (.74, .80, .80), "tail6": (.74, .90, .90),
    "thigh": (.88, .84, .92), "shin": (.86, .80, .98), "meta": (.86, .86, 1.10), "toe": (1.14, 1.12, 1.12),
    "arm": (.98, .90, 1.02), "hand": (.98, .90, 1.02),
}
SNOUT, NARROW, CROWN = .34, .02, .05       # how much shorter the snout, how much narrower, how much higher the skull
EYE, REACH, BALL = .38, .42, 2.25          # how far the skin round the eye opens, and the eyeball's own size
UP, IN = .035, .07                                  # the eyes sit this much higher in the head, and nearer to each other (a share)
MELT, BROW = 10, .035                      # rounds that soften the grown brow and socket; the ridge kept over the eye
TOOTH = .50
LIP = .20, (5.03, 3.70), (.27, .42)         # the lips are lifted where they droop, or it looks cross from the front: by, where, how wide


class Warp(B["Warp"]):
    def face(self, p):
        q = p.copy()
        side = np.where(p[:, 1] >= 0, 1, -1)
        eye = np.stack([np.full(len(p), self.eye[0]), self.eye[1] * side, np.full(len(p), self.eye[2])], 1)
        ex, ez = p[:, 0] - self.eye[0], p[:, 2] - self.eye[2]
        away = p - eye
        near = np.clip(1 - (np.linalg.norm(away, axis=1) / REACH) ** 2, 0, 1) ** 2
        q += away * (EYE * near)[:, None]
        q[:, 2] += UP * near
        q[:, 1] -= IN * self.eye[1] * side * near
        u = np.maximum(ex - .12, 0)
        q[:, 0] -= SNOUT * (u - .22 * (1 - np.exp(-u / .22)))
        q[:, 2] += CROWN * ss(-.05, .55, ez) * ss(-1.3, -.3, ex) * (1 - ss(-.05, .55, ex))
        front = ss(.15, 1.15, ex)
        q[:, 1] *= 1 - NARROW * front
        q[:, 2] -= .10 * front * (p[:, 2] - (self.eye[2] - .42))
        return q


def coords(me, name="position"):
    a = np.empty(len(me.vertices) * 3, "f")
    if name == "position":
        me.vertices.foreach_get("co", a)
    else:
        me.attributes[name].data.foreach_get("vector", a)
    return a.reshape(-1, 3).astype(float)


def carried(old, new, edges):
    """How the skin round each point has turned and grown: a rotation and one size, from its neighbours."""
    n = len(old)
    M = np.zeros((n, 3, 3))
    size = np.zeros((n, 2))
    for a, b in ((0, 1), (1, 0)):
        i, j = edges[:, a], edges[:, b]
        d, e = old[j] - old[i], new[j] - new[i]
        np.add.at(M, i, e[:, :, None] * d[:, None, :])
        np.add.at(size, i, np.stack([(d * d).sum(1), (e * e).sum(1)], 1))
    for _ in range(3):                                            # evened out over the neighbourhood
        for q in (M, size):
            s = q.copy()
            np.add.at(s, edges[:, 0], q[edges[:, 1]])
            np.add.at(s, edges[:, 1], q[edges[:, 0]])
            q[:] = s
    u, _, v = np.linalg.svd(M)
    flip = np.ones((n, 3))
    flip[:, 2] = np.sign(np.linalg.det(u @ v))
    return (u * flip[:, None, :]) @ v, np.sqrt(size[:, 1] / np.maximum(size[:, 0], 1e-12))


def main(grown, save):
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    arm = scene.objects["rex_game_rig"]
    arm.data.pose_position = "REST"
    names = [o.name for o in scene.objects if o.type == "MESH" and o.name.startswith("rex_game_") and not any(k in o.name for k in ("feathers", "feet", "toeclaws"))]
    before = set(bpy.data.objects)
    with bpy.data.libraries.load(os.path.abspath(grown)) as (src, dst):
        dst.objects = list(names)
    adult = {n: coords(o.data) for n, o in zip(names, dst.objects)}
    for o in set(bpy.data.objects) - before:
        bpy.data.objects.remove(o)
    e = adult["rex_game_eyes"]
    eye = e[e[:, 1] > 0].mean(0)
    warp = Warp(eye)
    body = scene.objects["rex_game_body"]
    edges = np.array([x.vertices[:] for x in body.data.edges])
    out = {}
    for n in names:
        o, c = scene.objects[n], adult[n].copy()
        w = B["weights_of"](o) if any(g.name in R["ID"] for g in o.vertex_groups) else None
        if "teeth" in n:
            lab = R["islands"](o.data)
            for k in np.unique(lab):
                m = lab == k
                z = c[m, 2]
                gum = z.max() if "lower" not in n else z.min()
                c[m, 2] = gum + (z - gum) * TOOTH
        if "eyes" in n:
            for side in (1, -1):
                m = c[:, 1] * side > 0
                mid = c[m].mean(0)
                c[m] = mid + (c[m] - mid) * BALL / (1 + EYE)
        out[n] = warp.apply(c, w)
        if o is body:
            q, d = out[n], c - np.stack([np.full(len(c), eye[0]), eye[1] * np.where(c[:, 1] >= 0, 1, -1), np.full(len(c), eye[2])], 1)
            hold = (.6 * (1 - ss(.30, .62, np.hypot(d[:, 0], d[:, 2] * .9))) * ss(-.42, -.24, d[:, 2]) * (abs(d[:, 1]) < .45))[:, None]
            count = np.maximum(np.bincount(edges.ravel(), minlength=len(c)), 1)[:, None]
            for _ in range(MELT):
                near = np.zeros_like(q)
                np.add.at(near, edges[:, 0], q[edges[:, 1]])
                np.add.at(near, edges[:, 1], q[edges[:, 0]])
                q = q + hold * (near / count - q)
            line = d[:, 2] - (.185 - .16 * d[:, 0])
            ridge = np.exp(-(line / .085) ** 2) * ss(-.42, -.12, d[:, 0]) * (1 - ss(.22, .50, d[:, 0])) * ss(.10, .26, abs(c[:, 1]))
            side = np.where(c[:, 1] >= 0, 1, -1)
            out[n] = q + BROW * ridge[:, None] * np.stack([0 * side, .75 * side, 0 * side + .85], 1) * 1.2
    whole = np.concatenate([out["rex_game_body"], out["rex_game_claws"]])
    k = B["LENGTH"] / np.ptp(whole[:, 0])
    ground = whole[:, 2].min()
    by, at, wide = LIP

    def place(p):
        q = (p - (0, 0, ground)) * k
        q[:, 2] += by * np.exp(-((q[:, 0] - at[0]) / wide[0]) ** 2 - ((q[:, 2] - at[1]) / wide[1]) ** 2)
        return q

    was, now = coords(body.data), place(out["rex_game_body"])
    turn, size = carried(was, now, edges)
    coat = scene.objects["rex_game_feathers"]
    body.data.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in body.data.loop_triangles]
    c, root = coords(coat.data), coords(coat.data, "root")
    on_grown = BVHTree.FromPolygons([Vector(q) for q in adult["rex_game_body"]], tris)
    seat = [on_grown.find_nearest(Vector(root[i])) for i in range(0, len(c), 6)]
    new = np.zeros_like(c)
    for i, (hit, _, f, _) in enumerate(seat):
        t = list(tris[f])
        g = 1 / np.maximum(np.linalg.norm(adult["rex_game_body"][t] - np.array(hit), axis=1), 1e-4)
        card = c[i * 6:i * 6 + 6]
        for v, share in zip(t, g / g.sum()):
            new[i * 6:i * 6 + 6] += share * (now[v] + ((card - was[v]) @ turn[v].T) * size[v])
    skin = BVHTree.FromPolygons([Vector(q) for q in now], tris)
    sunk = 0
    for i, q in enumerate(new):                                   # nowhere may the skin swallow the down
        hit, normal, _, _ = skin.find_nearest(Vector(q), .3)
        if hit is not None:
            gap, need = (Vector(q) - hit).dot(normal), .010 + .013 * ((i % 6) // 2)
            if gap < need:
                new[i] = q + np.array(normal) * (need - gap)
                sunk += 1
    for n in names:
        o = scene.objects[n]
        o.data.vertices.foreach_set("co", place(out[n]).astype("f").ravel())
        o.data.update()
    coat.data.vertices.foreach_set("co", new.astype("f").ravel())
    coat.data.update()
    bn = np.array([v.normal[:] for v in body.data.vertices])
    nn = np.zeros_like(new)
    for i, (_, _, f, _) in enumerate(seat):
        q = new[i * 6:i * 6 + 6]
        nn[i * 6:i * 6 + 6] = bn[list(tris[f])].mean(0)
        lean = q[4:6].mean(0) - q[:2].mean(0)
        lean /= max(np.linalg.norm(lean), 1e-6)
        nn[i * 6 + 2:i * 6 + 4] += .11 * lean
        nn[i * 6 + 4:i * 6 + 6] += .22 * lean
    nn /= np.linalg.norm(nn, axis=1)[:, None]
    coat.data.normals_split_custom_set_from_vertices(nn.tolist())

    bpy.context.view_layer.objects.active = arm
    arm.hide_set(False)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, tail, parent in R["BONES"]:
        eb = arm.data.edit_bones[name]
        eb.head, eb.tail, eb.roll = place(warp.new[name][None])[0], place(warp.move(name, np.array(tail)[None]))[0], 0
    bpy.ops.object.mode_set(mode="OBJECT")
    for spot, bone, at in (("chest", "chest", (.9, 0, 2.7)), ("jaw", "jaw", (3.3, 0, 3.66)), ("hip", "hips", (0, 0, 3.1)),
                           ("head_back", "head", (2.9, 0, 3.6)), ("nose", "head", (4.7, 0, 3.6))):
        print("DONE mount", spot, place(warp.move(bone, np.array(at)[None]))[0].round(2).tolist())
    arm.data.pose_position = "POSE"
    print("DONE reshaped, enlarged", round(k, 3), "cards", len(seat), "lifted points", sunk, "sizes", np.percentile(size, (1, 50, 99)).round(2).tolist())
    B["F"]["save_portable"](save)


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
