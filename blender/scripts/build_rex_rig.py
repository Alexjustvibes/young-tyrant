"""Fits the 24-bone skeleton to the new rex and attaches everything to it.

Bone names, order and parents are the same as build_rex.py, so its six animations can be reworked on this body.
Run in a hidden Blender on the file build_rex_feathers.py saves:
  blender -b blender/rex_game.blend -P blender/scripts/build_rex_rig.py -- OUT_DIR [poses] [samples] [save.blend]
Every vertex follows at most four bones, which is what Godot reads by default.
"""
import bpy
import math
import os
import sys
import time
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))


def tools(name):
    ns = {"__name__": name, "__file__": os.path.join(HERE, name + ".py")}
    exec(compile(open(ns["__file__"], encoding="utf8").read(), ns["__file__"], "exec"), ns)
    return ns


A, OLD = tools("build_rex_anatomy"), tools("build_rex")
RIG, BODY, MOST = "rex_game_rig", "rex_game_body", 4
SMOOTH = int(os.environ.get("REX_SMOOTH", 40))      # passes that relax the weights across the skin

# ---------- skeleton (metres; left side, mirrored for the right) ----------
SPINE = {  # joint, how wide the bend is spread, direction the chain runs through it
    "chest": ((.95, 3.12), .55, (1, .05)), "neck1": ((2.10, 3.32), .42, (.9, .43)),
    "neck2": ((2.70, 3.70), .32, (.93, .36)), "head": ((3.12, 3.95), .24, (1, .1)),
}
TAIL = ((-1.0, 3.14), (-2.1, 3.15), (-3.2, 3.15), (-4.3, 3.12), (-5.3, 3.08), (-6.2, 3.03), (-6.97, 2.94))
LEG = ((0, .62, 3.10), (.50, .81, 1.52), (-.17, .79, .78), (.05, .76, .17), (.86, .90, .07))
ARM = ((2.06, .84, 2.68), (1.74, .99, 2.32), (2.02, .95, 2.07), (2.07, .96, 1.80))
JAW = ((3.30, 0, 3.66), (4.95, 0, 3.24))
LEG_NAMES, ARM_NAMES = ("thigh", "shin", "meta", "toe"), ("arm", "hand")


def bone_table():
    p = lambda k: Vector((SPINE[k][0][0], 0, SPINE[k][0][1]))
    rows = [("hips", Vector((0, 0, 3.10)), p("chest"), None), ("chest", p("chest"), p("neck1"), "hips"),
            ("neck1", p("neck1"), p("neck2"), "chest"), ("neck2", p("neck2"), p("head"), "neck1"),
            ("head", p("head"), Vector((5.05, 0, 3.62)), "neck2"), ("jaw", Vector(JAW[0]), Vector(JAW[1]), "head")]
    parent = "hips"
    for i in range(6):
        rows.append((f"tail{i + 1}", Vector((TAIL[i][0], 0, TAIL[i][1])), Vector((TAIL[i + 1][0], 0, TAIL[i + 1][1])), parent))
        parent = f"tail{i + 1}"
    for side, s in (("l", 1), ("r", -1)):
        for names, joints, parent in ((LEG_NAMES, LEG, "hips"), (ARM_NAMES, (ARM[0], ARM[1], ARM[3]), "chest")):
            for n, a, b in zip(names, joints, joints[1:]):
                rows.append((f"{n}_{side}", Vector((a[0], a[1] * s, a[2])), Vector((b[0], b[1] * s, b[2])), parent))
                parent = f"{n}_{side}"
    return rows


BONES = bone_table()
NAMES = [b[0] for b in BONES]
ID = {n: i for i, n in enumerate(NAMES)}


def build_armature(scene):
    data = bpy.data.armatures.new(RIG)
    arm = bpy.data.objects.new(RIG, data)
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, parent in BONES:
        eb = data.edit_bones.new(name)
        eb.head, eb.tail, eb.roll = h, t, 0
        eb.parent = data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    arm.show_in_front, data.display_type = True, "OCTAHEDRAL"
    return arm


# ---------- weights ----------
def ss(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def past(p, joint, direction, width):
    """0 before a joint, 1 beyond it, easing across the bend."""
    d = np.array(direction, float)
    s = (p - np.array(joint, float)) @ (d / np.linalg.norm(d))
    return ss(-width, width, s)


def unit(a, b):
    d = np.array(b, float) - np.array(a, float)
    return d / np.linalg.norm(d)


def chain(p, joints, widths):
    """Share of each limb bone after the first: planes that cut each bend in half."""
    out = [np.ones(len(p))]
    for i, w in zip(range(1, len(joints) - 1), widths):
        d = unit(joints[i - 1], joints[i]) + unit(joints[i], joints[i + 1])
        out.append(out[-1] * past(p, joints[i], d, w))
    out.append(np.zeros(len(p)))
    return [a - b for a, b in zip(out, out[1:])]


def body_weights(co, edges, jaw):
    n = len(co)
    W = np.zeros((n, len(NAMES)))
    flat = co[:, [0, 2]]
    left = co * (1, 0, 1) + abs(co[:, 1])[:, None] * (0, 1, 0)

    # spine and tail
    order = ["hips", "chest", "neck1", "neck2", "head"]
    share = [np.ones(n)]
    for k in order[1:]:
        j, w, d = SPINE[k]
        share.append(share[-1] * past(flat, j, d, w))
    share.append(np.zeros(n))
    tail = [np.ones(n)] + [past(flat, j, (-1, 0), .55) for j in TAIL[:6]] + [np.zeros(n)]
    for i in range(1, 7):
        tail[i] = tail[i] * tail[i - 1]
        W[:, ID[f"tail{i}"]] = tail[i]
    for i in range(1, 6):
        W[:, ID[f"tail{i}"]] -= tail[i + 1]
    for i, k in enumerate(order):
        W[:, ID[k]] = share[i] - share[i + 1]
    W[:, ID["hips"]] -= tail[1]

    # legs: how far each point is outside the thigh's own oval decides how much it follows the leg
    rows = np.array(A["catmull"](A["THIGH"]))[::-1]
    at = [np.interp(left[:, 2], rows[:, 2], rows[:, k]) for k in (0, 1, 3, 4)]
    out = np.sqrt(((left[:, 1] - at[1]) / at[2]) ** 2 + ((left[:, 0] - at[0]) / at[3]) ** 2)
    leg = (1 - ss(.95, 1.45, out)) * (1 - ss(2.35, 3.65, left[:, 2]))
    leg = np.where(left[:, 2] < 1.55, 1, leg)
    # arms: the same idea, by distance from the arm's centre line
    path = np.array(A["catmull"](A["ARM"]))
    far = np.linalg.norm(left[:, None] - path[None, :, :3], axis=2) / path[None, :, 3]
    arm = (1 - ss(1.3, 2.2, far.min(1))) * past(left, ARM[0], unit(ARM[0], ARM[1]), .26)
    digits = np.linalg.norm(left - np.array((2.05, .96, 1.98)), axis=1) < .33
    arm = np.where(digits, 1, arm)
    leg = np.where(left[:, 0] > 1.3, 0, leg)

    limb = np.zeros_like(W)
    legs, arms = chain(left, LEG, (.34, .17, .11)), chain(left, (ARM[0], ARM[1], ARM[2]), (.13,))
    for side, on in (("l", co[:, 1] >= 0), ("r", co[:, 1] < 0)):
        for name, w in zip(LEG_NAMES, legs):
            limb[:, ID[f"{name}_{side}"]] = w * leg * on
        for name, w in zip(ARM_NAMES, arms):
            limb[:, ID[f"{name}_{side}"]] += w * arm * on
    # relax the limbs' hold across the skin so nothing changes hands abruptly; the spine is smooth already
    count = np.bincount(edges.ravel(), minlength=n)[:, None]
    for _ in range(SMOOTH):
        near = np.zeros_like(limb)
        np.add.at(near, edges[:, 0], limb[edges[:, 1]])
        np.add.at(near, edges[:, 1], limb[edges[:, 0]])
        limb = .5 * limb + .5 * near / count
    W = W * (1 - limb.sum(1))[:, None] + limb
    # the jaw keeps the exact weights the sculpt was tested with
    W = np.where(jaw[:, None] > 0, limit(W, MOST - 1), limit(W)) * (1 - jaw)[:, None]
    W[:, ID["jaw"]] = jaw
    return W


def limit(W, most=MOST):
    """Keeps the strongest bones. The rest fade out as they drop off the list, so the skin never tears."""
    W = np.maximum(W - np.sort(W, 1)[:, -most - 1][:, None], 0)
    W = np.where(W < .002, 0, W)
    return W / W.sum(1)[:, None]


def group_values(ob, name):
    out = np.zeros(len(ob.data.vertices))
    if name in ob.vertex_groups:
        gi = ob.vertex_groups[name].index
        for v in ob.data.vertices:
            for g in v.groups:
                if g.group == gi:
                    out[v.index] = g.weight
    return out


def coords(me):
    a = np.empty(len(me.vertices) * 3, "f")
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3).astype(float)


def islands(me):
    """Labels every vertex with the separate piece it belongs to."""
    lab = np.arange(len(me.vertices))
    e = np.array([x.vertices[:] for x in me.edges])
    while True:
        m = np.minimum(lab[e[:, 0]], lab[e[:, 1]])
        new = lab.copy()
        np.minimum.at(new, e[:, 0], m)
        np.minimum.at(new, e[:, 1], m)
        if (new == lab).all():
            return lab
        lab = new


def attach(ob, W, arm):
    for m in [m for m in ob.modifiers if m.type in ("HOOK", "ARMATURE")]:
        ob.modifiers.remove(m)
    ob.vertex_groups.clear()
    for i in np.flatnonzero(W.max(0) > 0):
        g = ob.vertex_groups.new(name=NAMES[i])
        for v in np.flatnonzero(W[:, i] > 0):
            g.add([int(v)], float(W[v, i]), "REPLACE")
    world = ob.matrix_world.copy()
    ob.parent, ob.matrix_world = arm, world
    ob.modifiers.new("rig", "ARMATURE").object = arm


def rig(scene):
    body = scene.objects[BODY]
    me = body.data
    co = coords(me)
    edges = np.array([e.vertices[:] for e in me.edges])
    W = body_weights(co, edges, group_values(body, "jaw"))
    parts = {o.name: o for o in scene.objects if o.type == "MESH"}
    weights = {BODY: W}
    tris = [tuple(t.vertices) for t in (me.calc_loop_triangles() or me.loop_triangles)]
    tree = BVHTree.FromPolygons([Vector(c) for c in co], tris)
    for name, ob in parts.items():
        if name == BODY:
            continue
        c, w = coords(ob.data), np.zeros((len(ob.data.vertices), len(NAMES)))
        if "feathers" in name:                     # each row of a card follows the skin below it
            rows = c.reshape(-1, 2, 3).mean(1)
            roots = np.empty(len(c) * 3, "f")
            ob.data.attributes["root"].data.foreach_get("vector", roots)
            rows[::3] = roots.reshape(-1, 6, 3)[:, 0]
            for r, p in enumerate(rows):
                hit, _, f, _ = tree.find_nearest(Vector(p))
                t = list(tris[f])
                k = 1 / np.maximum(np.linalg.norm(co[t] - np.array(hit), axis=1), 1e-4)
                w[r * 2:r * 2 + 2] = (W[t] * (k / k.sum())[:, None]).sum(0)
            w[:, ID["head"]] += w[:, ID["jaw"]]    # no feather swings with the jaw alone
            w[:, ID["jaw"]] = 0
            w = limit(w)
        elif "claw" in name:                       # each claw is rigid, on the bone of its own digit
            lab = islands(ob.data)
            for k in np.unique(lab):
                m = c[lab == k].mean(0)
                kind = "hand" if m[0] > 1.5 else "toe" if m[0] > .2 else "meta"
                w[lab == k, ID[f"{kind}_{'l' if m[1] > 0 else 'r'}"]] = 1
        else:
            j = group_values(ob, "jaw")
            w[:, ID["jaw"]], w[:, ID["head"]] = j, 1 - j
        weights[name] = w
    # take the jaw helper out: the jaw bone does its job now
    for o in [o for o in scene.objects if o.type == "EMPTY"]:
        if o.animation_data and o.animation_data.action:
            bpy.data.actions.remove(o.animation_data.action)
        bpy.data.objects.remove(o)
    arm = build_armature(scene)
    for name, w in weights.items():
        attach(parts[name], w, arm)
    return arm, parts


def paint_eyes(scene, C):
    """A small eye texture fixed to the eyeballs, so the pupils turn with the head (and Godot can read them)."""
    ob, size = scene.objects["rex_game_eyes"], 128
    me, c = ob.data, coords(ob.data)
    side = np.where(c[:, 1] > 0, 1, -1)
    look = np.array((.45, 1, .05)) / np.linalg.norm((.45, 1, .05))
    v = c * np.stack([np.ones_like(side), side, np.ones_like(side)], 1)
    v = v - (v.min(0) + v.max(0)) / 2
    across = np.cross(look, (0, 0, 1))
    across /= np.linalg.norm(across)
    uv = np.stack([v @ across, v @ np.cross(across, look)], 1) / (v @ look).max() * .49 + .5
    layer = me.uv_layers.active or me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", uv[[l.vertex_index for l in me.loops]].astype("f").ravel())
    y, x = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    d, a = np.hypot(x, y), np.arctan2(y, x)
    iris = np.array(C["hexc"](C["SCHEMES"]["owl"][2]))
    shade = (1 - .45 * ss(.72, .98, d)) * (1 + .10 * np.sin(a * 23) * ss(.5, .7, d))
    col = iris * shade[..., None] * ss(.47, .51, d)[..., None] + .003
    px = np.ones((size, size, 4), "f")
    px[..., :3] = C["to_srgb"](np.clip(col, 0, 1))
    img = bpy.data.images.new("rex_eye", size, size)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(C["TEXTURES"], "rex_eye.png"), "PNG"
    img.save()
    m = me.materials[0]
    N, L = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    for n in [n for n in N if n.type not in ("BSDF_PRINCIPLED", "OUTPUT_MATERIAL")]:
        N.remove(n)
    tex = N.new("ShaderNodeTexImage")
    tex.image = img
    L.new(tex.outputs["Color"], shader.inputs["Base Color"])


def show_bones(scene, arm):
    """Stand-in shapes for the bones, drawn alone on a clear background to lay over a picture."""
    m = bpy.data.materials.new("bones")
    m.use_nodes = True
    m.node_tree.nodes.clear()
    e, o = m.node_tree.nodes.new("ShaderNodeEmission"), m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    m.node_tree.links.new(e.outputs[0], o.inputs[0])
    e.inputs[0].default_value = (.05, .75, .95, 1)
    for b in arm.pose.bones:
        h, t = b.head, b.tail
        ax = (t - h).normalized()
        u = ax.orthogonal().normalized()
        w, ln = ax.cross(u), (t - h).length
        k = min(.10, ln * .16)
        pts = [h] + [h + ax * ln * .16 + q * k for q in (u, w, -u, -w)] + [t]
        me = bpy.data.meshes.new("bone")
        me.from_pydata([p[:] for p in pts], [], [(0, 2, 1), (0, 3, 2), (0, 4, 3), (0, 1, 4), (5, 1, 2), (5, 2, 3), (5, 3, 4), (5, 4, 1)])
        me.materials.append(m)
        scene.collection.objects.link(bpy.data.objects.new("bone", me))
    for ob in scene.objects:
        if ob.type == "MESH" and not ob.name.startswith("bone"):
            ob.hide_render = True
    scene.render.film_transparent = True


# ---------- test poses ----------
def poser(arm):
    OLD["HEADS"].clear(), OLD["TAILS"].clear()
    OLD["HEADS"].update({b[0]: b[1] for b in BONES})
    OLD["TAILS"].update({b[0]: b[2] for b in BONES})
    return OLD["Poser"](arm)


def step(p, s, dx, lift=0, heel=0, toe=0):
    ball, meta, t = p.stand(s, dx)
    return ball + Vector((0, 0, lift)), meta + heel, t + toe


POSES = {  # name: (named angles for Poser.pose, left foot, right foot): foot = forward, lift, heel, toe
    "rest": ({}, (0,), (0,)),
    "stride": (dict(hz=-.12, chest_yaw=.05, neck=-.05, tail_wave=1.2, tail_phase=.5, tail_amp=.08), (.75,), (-.85, 0, -.45)),
    "run": (dict(hz=-.22, hips=.08, neck=-.12, jaw=.4, tail=.1), (1.0, .55, -.25, -.5), (-1.05, .12, -.7, -.3)),
    "roar": (dict(neck=-.5, head=-.25, jaw=1.03, chest=-.1, hips=-.04, tail=-.12, arms_both=-.3), (0,), (0,)),
    "eat": (dict(neck=.85, head=-.12, chest=.27, hips=.12, hz=-.30, jaw=.6, tail=.28), (.15,), (-.1,)),
    "tail": (dict(tail_wave=1.57, tail_phase=.12, tail_amp=.42, chest_yaw=-.15, neck_yaw=-.4, head_yaw=-.25), (0,), (0,)),
}


def strike(p, name):
    p.clear()
    g, l, r = POSES[name]
    p.pose(g, {"l": step(p, "l", *l), "r": step(p, "r", *r)})
    bpy.context.view_layer.update()


def posed(ob):
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    c = coords(me)
    ev.to_mesh_clear()
    return c


def measure(p, parts):
    """How much each pose stretches, folds or shrinks the skin, and whether feathers sink into it."""
    body, coat = parts[BODY], parts["rex_game_feathers"]
    me = body.data
    e = np.array([x.vertices[:] for x in me.edges])
    me.calc_loop_triangles()
    t = np.array([x.vertices[:] for x in me.loop_triangles])
    base = posed(body)
    length = lambda c: np.linalg.norm(c[e[:, 0]] - c[e[:, 1]], axis=1)
    cross = lambda c: np.cross(c[t[:, 1]] - c[t[:, 0]], c[t[:, 2]] - c[t[:, 0]])
    volume = lambda c: abs((c[t[:, 0]] * np.cross(c[t[:, 1]], c[t[:, 2]])).sum() / 6)
    l0, v0 = length(base), volume(base)
    for name in POSES:
        strike(p, name)
        c, f = posed(body), posed(coat)
        r = length(c) / l0
        area = np.linalg.norm(cross(c), axis=1) / np.linalg.norm(cross(base), axis=1)
        tree = BVHTree.FromPolygons([Vector(v) for v in c], [tuple(int(i) for i in x) for x in t])
        sink = 0
        for v in f[4::6]:                          # one tip corner per card
            hit, n, _, _ = tree.find_nearest(Vector(v))
            sink += (Vector(v) - hit).dot(n) < -.01
        worst = base[e[r.argmax()]].mean(0)
        print("DONE pose", name, "stretch 99.9%", round(np.quantile(r, .999), 2), "max", round(r.max(), 2), "at", worst.round(2).tolist(),
              f"({l0[r.argmax()] * 1000:.0f} mm edge, {(r > 2).sum()} over 2x)", "squash min", round(r.min(), 2), "area min", round(area.min(), 2), "volume", round(volume(c) / v0, 3),
              "lowest", round(c[:, 2].min(), 3), "feather tips under skin", sink, "of", len(f) // 6, flush=True)


def main(out, poses, samples, save):
    clock = time.time()
    say = lambda *a: print("DONE", *a, round(time.time() - clock, 1), flush=True)
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    scene.frame_set(1)
    bpy.context.view_layer.update()
    before = {o.name: posed(o) for o in scene.objects if o.type == "MESH"}
    scene.frame_set(20)                                # the mouth as the clipping checks saw it, fully open
    opened = {o.name: posed(o) for o in scene.objects if o.type == "MESH" and "feathers" not in o.name}
    scene.frame_set(1)
    arm, parts = rig(scene)
    C = tools("build_rex_colours")
    paint_eyes(scene, C)
    bpy.context.view_layer.update()
    say("rig", len(arm.data.bones), "bones;", "moved at rest (mm)",
        {k: round(float(abs(posed(parts[k]) - v).max()) * 1000, 3) for k, v in before.items()})
    p = poser(arm)
    p.set("jaw", OLD["qy"](A["GAPE"]))
    bpy.context.view_layer.update()
    say("open mouth against the tested one (mm)", {k: round(float(abs(posed(parts[k]) - v).max()) * 1000, 2) for k, v in opened.items()})
    p.clear()
    measure(p, parts)
    say("measured")
    p.clear()
    if save:
        tools("build_rex_feathers")["save_portable"](save)
        say("saved")
    if poses == ["none"]:
        return
    cam = C["studio"](scene, samples)
    views = {"side": C["VIEWS"]["side"], "hero": C["VIEWS"]["hero"], "back": C["VIEWS"]["back"], "head": C["VIEWS"]["head"]}
    for item in poses:
        name, view = item.split(":")
        if name == "bones":                            # keep this one last: it hides the body
            strike(p, "rest")
            show_bones(scene, arm)
        else:
            strike(p, name)
        d, dist, loc = views[view]
        d = Vector(d).normalized()
        cam.location, cam.rotation_euler = Vector(loc) + d * dist, d.to_track_quat("Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out, f"pose_{name}_{view}.png")
        bpy.ops.render.render(write_still=True)
        say(item)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], (a[1] if len(a) > 1 else "none").split(","), int(a[2]) if len(a) > 2 else 8, a[3] if len(a) > 3 else None)
