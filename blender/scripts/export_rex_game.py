"""Exports the animated rex for Godot: one skinned model (body + feathers), its clips, and its textures.

blender -b blender/rex_animated.blend -P blender/scripts/export_rex_game.py -- godot/assets/creatures/tyrant
The young ones share its folder: open rex_baby.blend or rex_youth.blend and add the name to write, "chick" or
"youngster". They bring only their own model, skin colours and eyes; the relief and feathers are the grown rex's.
Nothing is saved back to the .blend. The materials are rebuilt in Godot (godot/scripts/rex.gd) from the
textures written here, so the .glb itself carries no pictures.
"""
import os
import shutil
import sys
import tempfile
import time

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import rex_face  # noqa: E402

SCALE_STRENGTH, SCALE_DEPTH = .45, .012      # the same relief the Blender skin material uses
PARTS = ("body", "claws", "eyes", "tongue", "cheek", "teeth", "teeth_lower", "toeclaws")


def pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, "f")
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def aside(path):
    return os.path.join(tempfile.gettempdir(), f"rex_{os.getpid()}_" + os.path.basename(path))


def settle(path):
    """Puts a finished file in its place. The folder is synced, so the old one may be held for a moment."""
    for again in range(20):
        try:
            shutil.copyfile(aside(path), path)
            break
        except OSError:
            if again == 19:
                raise
            time.sleep(1)
    os.remove(aside(path))


def write(path, a, alpha=False):
    h, w = a.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=alpha)
    img.colorspace_settings.name = "Non-Color"            # the numbers go to the file untouched
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(a.astype("f").ravel())
    img.filepath_raw, img.file_format = aside(path), "PNG"
    img.save()
    bpy.data.images.remove(img)
    settle(path)


def image(folder, name):
    img = bpy.data.images.load(os.path.join(folder, name + ".png"))
    img.colorspace_settings.name, img.alpha_mode = "Non-Color", "CHANNEL_PACKED"
    a = pixels(img)
    bpy.data.images.remove(img)
    return a


def metres_per_uv(me):
    """How many metres of skin one unit of texture covers, on average."""
    me.calc_loop_triangles()
    tri = np.array([t.loops for t in me.loop_triangles])
    vi = np.array([t.vertices for t in me.loop_triangles])
    co = np.array([v.co for v in me.vertices])[vi]
    uv = np.array([d.uv for d in me.uv_layers[0].data])[tri]
    solid = np.linalg.norm(np.cross(co[:, 1] - co[:, 0], co[:, 2] - co[:, 0]), axis=1).sum()
    e, f = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return float(np.sqrt(solid / np.abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]).sum()))


def main(out, young=None):
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    textures = os.path.join(os.path.dirname(bpy.data.filepath), "textures")
    arm, body = scene.objects["rex_game_rig"], scene.objects["rex_game_body"]

    # ---- textures
    if not young:
        nostril_mask(body, os.path.join(textures, "rex_nostrils.png"))
    if young:
        look = {"chick": "baby", "youngster": "youth"}[young]
        a = image(textures, "rex_colour_" + look)
        write(os.path.join(out, young + "_colour.png"), open_nostrils(a, textures))
        eye = image(textures, "rex_eye_" + look)
        write(os.path.join(out, young + "_eyes.png"), np.concatenate([eye, eye], 1))
    else:
        grown_textures(out, textures, body)
    rex_face.face_forward(scene, arm, young or "tyrant")
    if young == "chick":
        rex_face.clear_eyes(scene)
    if not young:
        rex_face.bare_brows(scene)
    rex_face.mouth(scene, young or "tyrant")
    rex_face.nostrils(body, image(textures, "rex_nostrils"), .095)
    eyelids(scene, arm, body, os.path.join(out, (young or "skin") + "_colour.png"), young or "tyrant")
    feet(scene, body, os.path.join(out, (young or "skin") + "_colour.png"))
    model(scene, arm, body, os.path.join(out, (young or "tyrant") + ".glb"))


def grown_textures(out, textures, body):
    n, high = image(textures, "rex_normal")[:, :, :3] * 2 - 1, image(textures, "rex_scales")[:, :, 0]
    step = metres_per_uv(body.data) / high.shape[0]
    k = SCALE_STRENGTH * SCALE_DEPTH / (2 * step)
    slope = n[:, :, :2] / np.maximum(n[:, :, 2:], .2)
    slope[:, :, 0] -= k * (np.roll(high, -1, 1) - np.roll(high, 1, 1))
    slope[:, :, 1] -= k * (np.roll(high, -1, 0) - np.roll(high, 1, 0))
    full = np.dstack([slope, np.ones(high.shape)])
    full /= np.linalg.norm(full, axis=2, keepdims=True)
    write(os.path.join(out, "skin_normal.png"), np.dstack([full * .5 + .5, np.ones(high.shape)]))
    write(os.path.join(out, "skin_colour.png"), open_nostrils(image(textures, "rex_colour_owl"), textures))
    write(os.path.join(out, "feathers.png"), image(textures, "rex_feathers"), True)
    write(os.path.join(out, "feathers_normal.png"), image(textures, "rex_feathers_normal"))
    eye = image(textures, "rex_eye")
    write(os.path.join(out, "eyes.png"), np.concatenate([eye, eye], 1))
    blind = eye.copy()
    blind[:, :, :3] = np.array((.80, .84, .80)) * .86 + eye[:, :, :3] * .14
    write(os.path.join(out, "eyes_blind.png"), np.concatenate([eye, blind], 1))
    lid_textures(out)
    foot_textures(out)
    print("DONE textures; texel mm", round(step * 1000, 2), "relief", round(k, 3))


# ---------- eyelids ----------
# The opening: how far it reaches from the middle of the eye to its two corners, up and down (radians on the ball),
# and how far its front corner dips. thick: how far the lids stand off the ball. wide: how far they spread over the
# face; both in eyeball radii. rim: the colour of the lids' edge, and how strongly it takes over from the skin's own.
# swell: how much the face below fills out to meet them. ease: how far the lids take the lighter colour of the face around them, so the young do not look goggled.
LIDS = {
    "tyrant": dict(corner=1.10, up=.54, low=.68, dip=.34, thick=.27, wide=2.75, fold=1.0, rim=(.150, .105, .080), k=.50, ease=0, swell=.17),
    "youngster": dict(corner=1.12, up=.80, low=.84, dip=.12, thick=.28, wide=2.3, fold=.8, rim=(.20, .125, .078), k=.45, ease=.6, swell=.06),
    "chick": dict(corner=1.16, up=.86, low=.92, dip=.10, thick=.20, wide=1.9, fold=.7, rim=(.26, .16, .095), k=.34, ease=.92, swell=.05),
}
AROUND, ACROSS = 64, 18
RIM, BEADS = (.06, .17), 46       # one row of upright beads along the edge: from, to, how many


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lid_textures(out, w=1024, h=256):
    """The scales on the lids: a row of upright beads along the edge, then pebbles that grow and loosen into the
    face's own. x: round the eye, y: outward."""
    rng = np.random.default_rng(5)
    u, v = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h)
    long = 6.6                                                    # the ring is about this many times longer than it is wide
    dots, row = [], RIM[1] + .025
    while row < 1.08:
        size = .062 + .115 * smooth(.2, 1.0, row)
        n = round(long / size)
        x = (np.arange(n) + rng.random() + rng.uniform(-.36, .36, n)) / n * long
        dots += [(a % long, row + rng.uniform(-.36, .36) * size, size, rng.uniform(.80, 1.12)) for a in x]
        row += size * .86
    dots = np.array(dots)
    near, second, who = np.full((h, w), 9.), np.full((h, w), 9.), np.zeros((h, w), int)
    for i, (x, y, size, _) in enumerate(dots):
        dx = np.abs(u * long - x)
        d = np.hypot(np.minimum(dx, long - dx), v - y) / size
        second = np.where(d < near, near, np.minimum(second, d))
        who = np.where(d < near, i, who)
        near = np.minimum(near, d)
    high = smooth(0, .55, second - near) * (.72 + .28 * np.clip(1 - near, 0, 1))
    tone = dots[who, 3]
    m = (v >= RIM[0]) & (v < RIM[1])
    at = u[m] * BEADS
    k = np.floor(at).astype(int) % BEADS
    x, y = np.abs((at % 1) * 2 - 1), np.abs((v[m] - RIM[0]) / (RIM[1] - RIM[0]) * 2 - 1)
    high[m] = np.clip(1 - x ** 3.2, 0, 1) * np.clip(1 - y ** 3.2, 0, 1) * rng.uniform(.75, 1, BEADS)[k]
    tone[m] = rng.uniform(.88, 1.10, BEADS)[k]
    high[v < RIM[0]], tone[v < RIM[0]] = .3, 1
    for _ in range(2):
        high = (np.roll(high, 1, 1) + 2 * high + np.roll(high, -1, 1)) / 4
        high[1:-1] = (high[:-2] + 2 * high[1:-1] + high[2:]) / 4
    fade = 1 - smooth(.38, .92, v)
    dx, dy = (np.roll(high, -1, 1) - np.roll(high, 1, 1)) / 2, np.gradient(high, axis=0)
    n = np.dstack([-dx * 2.7 * fade, -dy * 2.7 * fade, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    one = np.ones((h, w))
    write(os.path.join(out, "lids_normal.png"), np.dstack([n * .5 + .5, one]))
    c = 1 + fade * ((.70 + .50 * high) * tone - 1)
    c = np.clip(c * .82, 0, 1)                                    # room for the raised parts to be lighter than the skin
    write(os.path.join(out, "lids_colour.png"), np.dstack([c, c, c, one]))


def eyelids(scene, arm, body, skin, form):
    """Upper and lower lids as one ring of skin round each eye. It stands thick over the ball and flows out into the face."""
    L = LIDS[form]
    me, eyes = body.data, np.array([v.co for v in scene.objects["rex_game_eyes"].data.vertices])
    me.calc_loop_triangles()
    co, no = np.array([v.co for v in me.vertices]), np.array([v.normal for v in me.vertices])
    clay = [("clay" in m.name) for m in me.materials]
    tris = [t for t in me.loop_triangles if clay[t.material_index]]
    tri, loops = [tuple(t.vertices) for t in tris], [tuple(t.loops) for t in tris]
    tree = BVHTree.FromPolygons([Vector(c) for c in co], tri)
    uv = np.array([d.uv for d in me.uv_layers[0].data])
    pic = bpy.data.images.load(skin)
    pic.colorspace_settings.name = "Non-Color"
    px = pixels(pic)[:, :, :3]
    bpy.data.images.remove(pic)

    def shares(q, t):
        a, b, c = co[list(tri[t])]
        n = np.cross(b - a, c - a)
        k = [np.dot(np.cross(c - b, q - b), n), np.dot(np.cross(a - c, q - c), n), np.dot(np.cross(b - a, q - a), n)]
        k = np.clip(np.array(k) / np.dot(n, n), 0, 1)
        return k / k.sum()

    def colour(q, t):                                             # the painted skin there, averaged a little
        x, y = np.clip((shares(q, t) @ uv[list(loops[t])] * px.shape[0]).astype(int), 2, px.shape[0] - 3)
        c = px[y - 2:y + 3, x - 2:x + 3].mean((0, 1))
        return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)

    pos, nor, col, st, faces = [], [], [], [], []
    turn = np.linspace(0, 2 * np.pi, AROUND + 1)                  # 0 at the front corner, a quarter turn is up
    for side in (1, -1):
        p = eyes[eyes[:, 1] * side > 0]
        fit = np.linalg.lstsq(np.c_[2 * p, np.ones(len(p))], (p * p).sum(1), rcond=None)[0]
        mid, R = fit[:3], np.sqrt(fit[3] + fit[:3] @ fit[:3])
        g = rex_face.gaze(side, form)
        ahead = np.array((1., 0, 0)) - g * g[0]
        ahead /= np.linalg.norm(ahead)
        up = np.cross(ahead, g) * side
        up *= np.sign(up[2])
        ahead, up = ahead * np.cos(L["dip"]) - up * np.sin(L["dip"]), up * np.cos(L["dip"]) + ahead * np.sin(L["dip"])
        cast = lambda t, q: t.ray_cast(Vector(q + g * R * 5), Vector(-g), R * 9)
        edges, starts, wides = [], [], []
        for a in turn:                                            # an almond: two bows meeting at the corners
            c, s = np.cos(a), np.sin(a)
            U, H = (L["up"] if s >= 0 else L["low"]), L["corner"]
            A, S = U * c * c / (H * H), max(abs(s), 1e-6)
            edge = (np.sqrt(S * S + 4 * A * U) - S) / (2 * A) if A > 1e-6 else U / S
            start = (1 + L["thick"]) * np.sin(min(edge + .06, 1.45))
            wide = L["wide"] * (1 - .10 * max(s, 0)) * (1 + .10 * abs(c))
            if s > -.2:                                           # the brow bone stays as it is: the lid ends in the crease at its foot
                for l in np.arange(start, wide, .04):
                    hit, *_ = cast(tree, mid + R * l * (ahead * c + up * s))
                    if hit is not None and (np.array(hit) - mid) @ g / R > 1.24:
                        wide = max(l, start + .34)
                        break
            edges.append(edge), starts.append(start), wides.append(wide)
        wides = np.array(wides[:-1])
        for _ in range(10):                                       # one even curve, never past the crease by more than a hair
            wides = np.minimum(wides + .03, (np.roll(wides, 1) + 2 * wides + np.roll(wides, -1)) / 4)
        wides = np.append(wides, wides[0])

        # the face's own skin gives way under the lids, or it would show through them and close the corners;
        # below them it swells a little, to meet them
        d = co - mid
        height = d @ g
        flat = d - height[:, None] * g
        l = np.linalg.norm(flat, axis=1) / R
        angle = np.arctan2(flat @ up, flat @ ahead) % (2 * np.pi)
        reach = np.interp(angle, turn, wides)
        mine = np.zeros(len(co), bool)
        mine[np.unique(np.array(tri))] = True
        mine &= (height > -2 * R) & (height < 2.2 * R) & (l < 2.2 * reach)
        open_ = np.interp(angle, turn, starts)                    # wide below; under the brow only as far as the lid itself
        sink = np.maximum(.60 * (1 - smooth(.40, .80, l / reach)), .85 * (1 - smooth(.05, 1, (l - open_) / np.maximum(np.minimum(.50, reach - open_), .1)))) * (height < 1.6 * R)
        below = smooth(.05, .75, -np.sin(angle)) + .5 * smooth(.6, .95, np.abs(np.cos(angle))) * (np.sin(angle) < .25)
        swell = L["swell"] * np.exp(-((l / reach - 1.02) / .42) ** 2) * np.minimum(below, 1)
        new = co.copy()
        new[mine] += (g * R)[None] * (swell - sink)[mine, None]
        after = BVHTree.FromPolygons([Vector(c) for c in new], tri)
        for i in np.flatnonzero(mine):
            me.vertices[i].co = Vector(new[i])
        print("DONE under the lids", int((mine & (sink > .01)).sum()), "points sink,", int((mine & (swell > .01)).sum()), "swell up to mm",
              round(float((swell * mine).max() * R) * 1000, 1), "; lid above spreads", wides[4:29:6].round(2).tolist(), flush=True)

        first = len(pos)
        for i, a in enumerate(turn):
            c, s = np.cos(a), np.sin(a)
            edge, start, wide = edges[i], starts[i], wides[i]
            out, lid = ahead * c + up * s, 1 + L["thick"]
            tight = smooth(.35, 1.1, wide - start)                # 0 where the brow leaves it little room: fewer, shallower folds
            for j in range(ACROSS):
                if j < 3:                                         # the edge itself: from the ball out to the lid's own height
                    r = edge + (0, .005, .06)[j]
                    q = mid + R * (.985, 1 + L["thick"] * .62, lid)[j] * (g * np.cos(r) + out * np.sin(r))
                    v, far = (0, .05, .10)[j], None
                else:
                    t = (j - 2) / (ACROSS - 3)
                    l = start + (wide - start) * t
                    v = .10 + .90 * t
                    flat = mid + R * l * out
                    hit, _, f, _ = cast(tree, flat)
                    if hit is None:
                        hit, _, f, _ = tree.find_nearest(Vector(flat))
                    far = (np.array(hit), f)
                    skin_h = min((np.array(hit) - mid) @ g / R, 1.34)
                    hit2, *_ = cast(after, flat)
                    face_h = (np.array(hit2) - mid) @ g / R if hit2 is not None else skin_h
                    x = l / lid                                   # the dome over the ball, running on down as a slope
                    dome = lid * (np.sqrt(1 - x * x) if x < .80 else .60 - (x - .80) * 4 / 3)
                    k = .28
                    h = max(dome, skin_h) + max(k - abs(dome - skin_h), 0) ** 2 / (4 * k)
                    m = smooth(.62, 1, t)
                    h += .10 * L["fold"] * (1 - smooth(.55, .95, t))
                    h = max(h * (1 - m) + (face_h + .045) * m, min(face_h, 1.6) + .045)
                    q = flat + g * R * h
                    # folds that run round with the opening, fading towards the corners
                    body_of = np.sqrt(abs(s)) * L["fold"]
                    rows = ((.42 + .06 * (1 - tight), .05 + .09 * tight, .10 - .03 * tight), (.70, .08 * tight, .06)) if s > 0 else ((.30, .12, .055), (.52, .12, .055), (.70, .04, .06))
                    dent = sum(d * np.exp(-((t - at) / w) ** 2) for at, d, w in rows) * body_of
                    puff = sum(d * .75 * np.exp(-((t - at + .12) / w) ** 2) for at, d, w in rows) * body_of
                    q = q + g * R * (puff - dent)
                pos.append(q)
                if far is None:
                    base, dark = None, 0
                else:
                    base, dark = colour(*far), .55 * min(dent / .12, 1)
                    n = shares(*far) @ no[list(tri[far[1]])]
                nor.append((n / np.linalg.norm(n), smooth(.70, 1, t)) if far is not None else (g, 0))
                col.append((base, dark, v))
                st.append((i / AROUND, v))
        for i in range(AROUND):
            for j in range(ACROSS - 1):
                q = [first + i * ACROSS + j, first + (i + 1) * ACROSS + j, first + (i + 1) * ACROSS + j + 1, first + i * ACROSS + j + 1]
                faces.append(q if side > 0 else q[::-1])
    pos = np.array(pos)
    rgb = np.ones((len(pos), 4), "f")
    for i in range(len(pos)):                                     # the edge borrows its colour from the skin next to it
        j = i % ACROSS
        base = col[i + max(3 - j, 0)][0] * (1 - L["ease"]) + col[i - j + ACROSS - 1][0] * L["ease"]
        c = base * (1 - col[i][1])
        near = L["k"] * (1 - smooth(.12, .42, col[i][2]))
        c = c * (1 - near) + np.array(L["rim"]) * near
        if j == 0:
            c = np.array((.050, .022, .018))
        elif j == 1:
            c = c * .55
        rgb[i, :3] = np.clip(c / .82, 0, 1)
        rgb[i, 3] = 1 - smooth(.66, .985, col[i][2])              # the last of it thins out over the face
    ring = bpy.data.meshes.new("rex_game_lids")
    ring.from_pydata(pos.tolist(), [], faces)
    if sum(p.normal.dot(p.center - Vector(eyes[eyes[:, 1] * np.sign(p.center.y) > 0].mean(0))) for p in ring.polygons) < 0:
        ring.flip_normals()
    ring.shade_smooth()
    vi = np.array([l.vertex_index for l in ring.loops])
    ring.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(st)[vi].astype("f").ravel())
    ring.color_attributes.new("Col", "FLOAT_COLOR", "CORNER").data.foreach_set("color", rgb[vi].ravel())
    own = np.array([v.normal for v in ring.vertices])
    for f in range(0, len(pos), (AROUND + 1) * ACROSS):           # the ring closes on itself
        a, b = slice(f, f + ACROSS), slice(f + AROUND * ACROSS, f + (AROUND + 1) * ACROSS)
        own[a] = own[b] = own[a] + own[b]
    own /= np.linalg.norm(own, axis=1)[:, None]
    to, w = np.array([n for n, _ in nor]), np.array([k for _, k in nor])[:, None]
    own = own * (1 - w) + to * w
    ring.normals_split_custom_set_from_vertices((own / np.linalg.norm(own, axis=1)[:, None]).tolist())
    ob = bpy.data.objects.new("rex_game_lids", ring)
    scene.collection.objects.link(ob)
    ob.vertex_groups.new(name="head").add(list(range(len(pos))), 1, "REPLACE")
    ob.parent = arm
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    ob.data.materials.append(bpy.data.materials.new("lids"))
    print("DONE eyelids", len(ring.polygons) * 2, "triangles; ball mm", round(float(R) * 1000), flush=True)


# ---------- feet ----------
def cells(w, h, dots, size):
    """For every point of the picture: how far it is from the edge of its scale (0 to 1), and which scale it is.
    dots: x, y, half its length across and along. x runs round and closes on itself."""
    near, second, who = np.full((h, w), 9.), np.full((h, w), 9.), np.zeros((h, w), int)
    for i, (x, y, a, b) in enumerate(dots):
        i0, i1 = max(0, int((y - 2.2 * b) * h)), min(h, int((y + 2.2 * b) * h) + 1)
        j = np.arange(int((x - 2.2 * a) * w), int((x + 2.2 * a) * w) + 1)
        J = j % w
        d = np.hypot(((j + .5) / w - x) / a, (((np.arange(i0, i1) + .5) / h - y) / b)[:, None])
        n, s, k = near[i0:i1, J], second[i0:i1, J], who[i0:i1, J]
        second[i0:i1, J] = np.where(d < n, n, np.minimum(s, d))
        who[i0:i1, J] = np.where(d < n, i, k)
        near[i0:i1, J] = np.minimum(n, d)
    return near, second, who


def foot_textures(out, n=1024):
    """The skin of the feet. Below in the picture the leg, above it a toe: x runs round from the sole, over the top at
    the middle and back; y runs down the leg or out along the toe. Broad plates over the top, pebbles down the sides, small rough grains on the sole."""
    rng = np.random.default_rng(9)
    high, tone = [], []
    for plates, broad in ((15, .115), (13, .165)):                # leg, toe
        dots = []
        for i in range(plates):                                   # one row of plates across the top, a little uneven
            y = (i + .5 + rng.uniform(-.10, .10)) / plates
            if i % 4 == 2:
                for x in (.5 - broad * .52, .5 + broad * .52):
                    dots.append((x + rng.uniform(-.01, .01), y, broad * .55, .62 / plates))
            else:
                dots.append((.5 + rng.uniform(-.015, .015), y, broad * rng.uniform(.92, 1.08), .62 / plates))
        side = .5 - broad
        x = side - .01
        while x > 0:                                              # pebbles, smaller and smaller towards the sole
            d = .050 * (.42 + .58 * x / side)
            for m in (1, -1):
                k = int(1 / (d * 1.0))
                off = rng.random()
                for j in range(k + 1):
                    dots.append((.5 + m * (.5 - x + d * .35) + rng.uniform(-.2, .2) * d, (j + off + rng.uniform(-.22, .22)) / k, d * .60 * .8, d * .60))
            x -= d * .78
        a, b, who = cells(n, n // 2, dots, 0)
        edge = smooth(0, .42, b - a)
        u = np.abs((np.arange(n) + .5) / n - .5)[None]
        dome = np.clip(1 - a * .8, 0, 1)
        high.append(edge * (.70 + .30 * dome) * (1 - .35 * smooth(.40, .5, u)))
        t = rng.uniform(.80, 1.14, len(dots))
        tone.append(t[who] * (1 - .16 * smooth(.38, .5, u)))
    h, t = np.vstack(high), np.vstack(tone)
    for _ in range(2):
        h = (np.roll(h, 1, 1) + 2 * h + np.roll(h, -1, 1)) / 4
        h[1:-1] = (h[:-2] + 2 * h[1:-1] + h[2:]) / 4
    dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, np.gradient(h, axis=0)
    q = np.dstack([-dx * 4.2, -dy * 4.2, np.ones_like(h)])
    q /= np.linalg.norm(q, axis=2, keepdims=True)
    one = np.ones((n, n))
    write(os.path.join(out, "feet_normal.png"), np.dstack([q * .5 + .5, one]))
    c = np.clip((.60 + .44 * h) * t * .82, 0, 1)
    write(os.path.join(out, "feet_colour.png"), np.dstack([c, c, c, one]))


def feet(scene, body, skin):
    """Paints the new feet with the colours of the old ones, and takes those away."""
    ob, me = scene.objects["rex_game_feet"], body.data
    me.calc_loop_triangles()
    co, uv = rex_face.coords(me), np.array([d.uv for d in me.uv_layers[0].data])
    tris = [t for t in me.loop_triangles if "clay" in me.materials[t.material_index].name]
    tree = BVHTree.FromPolygons([Vector(c) for c in co], [tuple(t.vertices) for t in tris])
    at = uv[[t.loops[0] for t in tris]] / 3 + uv[[t.loops[1] for t in tris]] / 3 + uv[[t.loops[2] for t in tris]] / 3
    pic = bpy.data.images.load(skin)
    pic.colorspace_settings.name = "Non-Color"
    px = pixels(pic)[:, :, :3]
    bpy.data.images.remove(pic)
    p = rex_face.coords(ob.data)
    c = np.zeros((len(p), 3))
    for i, v in enumerate(p):
        x, y = np.clip((at[tree.find_nearest(Vector(v))[2]] * px.shape[0]).astype(int), 6, px.shape[0] - 7)
        q = px[y - 6:y + 7:2, x - 6:x + 7:2].mean((0, 1))
        c[i] = np.where(q <= .04045, q / 12.92, ((q + .055) / 1.055) ** 2.4)
    e = np.array([x.vertices[:] for x in ob.data.edges])
    for _ in range(6):                                            # soft changes only
        s, n = c.copy(), np.ones(len(p))
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, e[:, a], c[e[:, b]])
            np.add.at(n, e[:, a], 1)
        c = s / n[:, None]
    normal = np.array([v.normal for v in ob.data.vertices])
    low = float(p[:, 2].max())
    c *= (1 - .45 * smooth(.3, .95, -normal[:, 2]))[:, None]      # the sole is darker
    c /= .60                                                      # the picture of the scales darkens it by about as much
    col = ob.data.color_attributes["Col"]
    vi = np.array([l.vertex_index for l in ob.data.loops])
    rgb = np.empty(len(vi) * 4, "f")
    col.data.foreach_get("color", rgb)
    rgb = rgb.reshape(-1, 4)
    rgb[:, :3] = np.clip(c, 0, 1)[vi]
    col.data.foreach_set("color", rgb.ravel())
    # away with the old ones
    old = np.zeros(len(me.vertices), "i")
    me.attributes["old_foot"].data.foreach_get("value", old)
    # and what is left of the old skin goes in under the top of the new, or its last edge would show as a line
    bones = scene.objects["rex_game_rig"].data.bones
    a, b = np.array(bones["meta_l"].head_local), np.array(bones["toe_l"].head_local)
    mirrored = co * np.stack([np.ones(len(co)), np.where(co[:, 1] >= 0, 1, -1), np.ones(len(co))], 1)
    long = np.linalg.norm(b - a)
    t = ((mirrored - a) @ (b - a)) / long ** 2
    middle = a + np.clip(t, 0, 1)[:, None] * (b - a)
    names = [g.name.split("_")[0] for g in body.vertex_groups]
    leg = np.array([any(names[g.group] in ("meta", "hock", "toe") and g.weight > .02 for g in v.groups) for v in me.vertices])
    into = middle - mirrored
    k = .45 * smooth(.23, .36, t) * leg
    me.vertices.foreach_set("co", (co + (into * k[:, None]) * np.stack([np.ones(len(co)), np.where(co[:, 1] >= 0, 1, -1), np.ones(len(co))], 1)).astype("f").ravel())
    rex_face.leave_out(me, old > 0)
    claws = scene.objects["rex_game_claws"]
    names = [g.name for g in claws.vertex_groups]
    rex_face.leave_out(claws.data, np.array([any(names[g.group].split("_")[0] in ("meta", "toe") for g in v.groups) for v in claws.data.vertices]))
    print("DONE feet", len(p), "points painted; old points gone", int(old.sum()), "; tall", round(low, 2), flush=True)


# ---------- nostrils ----------
SLIT = np.array((4.908, 3.738)), np.array((4.975, 3.592))    # each slanted nostril, seen from the side: forward, up


def from_slit(c):
    """How far points are from the nostril's line, which way that is (forward, up), and how far down it they lie, 0 to 1."""
    a, b = SLIT
    p = c[:, (0, 2)]
    t = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
    away = p - (a + t[:, None] * (b - a))
    d = np.linalg.norm(away, axis=1)
    return d, away / np.maximum(d, 1e-6)[:, None], t


def tear(t):
    """Half the nostril's width on its way down: a teardrop hung upside down, full and round above, drawn out to a point below."""
    return .040 * (1 - t) ** .85 + .002


def nostril_mask(body, path, size=2048):
    """Paints where the nostrils open, on the skin's own layout. The young ones share it."""
    me = body.data
    me.calc_loop_triangles()
    co, uv = np.array([v.co for v in me.vertices]), np.array([d.uv for d in me.uv_layers[0].data])
    skin = [("clay" in m.name) for m in me.materials]
    m = np.zeros((size, size, 3), "f")
    for t in me.loop_triangles:
        c = co[list(t.vertices)]
        if not skin[t.material_index] or np.abs(c[:, 1]).min() < .07 or from_slit(c)[0].min() > .30:
            continue
        q = uv[list(t.loops)] * size - .5
        lo, hi = np.floor(q.min(0)).astype(int), np.ceil(q.max(0)).astype(int) + 1
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        e, f = q[1] - q[0], q[2] - q[0]
        det = e[0] * f[1] - e[1] * f[0]
        if abs(det) < 1e-9:
            continue
        dx, dy = x.ravel() - q[0][0], y.ravel() - q[0][1]
        u, v = (dx * f[1] - dy * f[0]) / det, (dy * e[0] - dx * e[1]) / det
        k = (u > -.08) & (v > -.08) & (u + v < 1.08)
        p = c[0] + u[k, None] * (c[1] - c[0]) + v[k, None] * (c[2] - c[0])
        d, _, t_ = from_slit(p)
        w = tear(t_)
        paint = smooth(-.004, .016, w - d) + .16 * np.clip(1 - (d - w) / .035, 0, 1)
        down = smooth(-.006, .85 * w.clip(.006), w - d) * (.45 + .55 * smooth(1, .35, t_))      # shallower towards the point
        rim = np.exp(-((d - w - .016) / .013) ** 2) * (1 - .6 * t_)
        X, Y = x.ravel()[k] % size, y.ravel()[k] % size
        m[Y, X] = np.maximum(m[Y, X], np.clip(np.dstack([paint, down, rim])[0], 0, 1))
    for _ in range(3):                                          # spread over the seams of the layout
        near = np.maximum.reduce([np.roll(m, s, x) for x in (0, 1) for s in (-1, 1)])
        m = np.where(m.max(2, keepdims=True) <= .001, near, m)
    write(path, np.dstack([m, np.ones((size, size))]))
    print("DONE nostril mask", int((m[:, :, 0] > .5).sum()), "texels")


def open_nostrils(a, textures):
    m = image(textures, "rex_nostrils")[:, :, 0]
    h = a.shape[0]
    at = (np.arange(h) * m.shape[0]) // h
    k = m[np.ix_(at, at)][:, :, None] if h >= m.shape[0] else m.reshape(h, m.shape[0] // h, h, m.shape[0] // h).mean((1, 3))[:, :, None]
    a = a.copy()                                                # the walls stay skin at the brink and turn to a moist dark further in
    a[:, :, :3] = a[:, :, :3] * (1 - .55 * k) ** 2 * (1 - .75 * k ** 3) + np.array((.055, .022, .018)) * k ** 3
    return a


def nostrils(body):
    """A shape called "flare" that opens the nostrils, for sniffing."""
    c = np.array([v.co for v in body.data.vertices])
    d, away, down = from_slit(c)
    skin = np.zeros(len(c), bool)
    skin[[i for q in body.data.polygons if q.material_index == 0 for i in q.vertices]] = True
    k = np.where(skin & (np.abs(c[:, 1]) > .07), np.clip(1 - d / .24, 0, 1), 0)
    k = k * k * (3 - 2 * k)
    body.shape_key_add(name="Basis", from_mix=False)
    key = body.shape_key_add(name="flare", from_mix=False)
    c[:, 1] += np.sign(c[:, 1]) * .045 * k
    apart = .042 * k * (1 - .6 * down) * np.clip(d / .03, 0, 1)                  # the rim draws back from the slit, so it widens
    c[:, 0] += away[:, 0] * apart
    c[:, 2] += away[:, 1] * apart
    key.data.foreach_set("co", c.astype("f").ravel())
    key.value = 0
    print("DONE nostrils", int((k > .05).sum()), "points move, up to mm", round(float(k.max()) * 88))


FOLLOW = (0, .22, .36)       # how far each row of a card follows the skin under it instead of its root


def loosen(coat):
    """Lets every feather hang from its root. Held to the skin all along, a card stretches as the skin does."""
    me = coat.data
    n = len(me.vertices)
    W = np.zeros((n, len(coat.vertex_groups)))
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    assert n % 6 == 0
    rows = W.reshape(-1, 3, 2, W.shape[1])               # card, row from the root out, the two sides of it
    root = rows[:, :1]
    k = np.array(FOLLOW)[None, :, None, None]
    new = (root * (1 - k) + rows * k).reshape(n, -1)
    new = np.maximum(new - np.sort(new, 1)[:, -5][:, None], 0)   # four bones at most, the rest fading out
    new /= new.sum(1)[:, None]
    for g in coat.vertex_groups:
        g.remove(list(range(n)))
        for i in np.flatnonzero(new[:, g.index] > .002):
            g.add([int(i)], float(new[i, g.index]), "REPLACE")
    print("DONE loosen", n // 6, "cards, most a point moved bones", round(float(np.abs(new - W).sum(1).max() / 2), 3))


def model(scene, arm, body, path):
    # ---- one body: skin, plain coloured parts, eyes
    mats = {m: bpy.data.materials.new("tyrant_" + m) for m in ("skin", "plain", "eyes", "lids", "feet", "feathers")}
    objs = [scene.objects["rex_game_" + p] for p in PARTS]
    lids = scene.objects["rex_game_lids"]
    lids.data.materials.clear()
    toes = scene.objects["rex_game_feet"]
    toes.data.materials.clear()
    order = ("skin", "plain", "eyes", "lids", "feet")
    for ob, i in ((lids, 3), (toes, 4)):
        for m in order:
            ob.data.materials.append(mats[m])
        ob.data.polygons.foreach_set("material_index", [i] * len(ob.data.polygons))
    for o in objs:
        me = o.data
        painted = "Col" in me.color_attributes                    # the mouth comes with its own colours
        col = me.color_attributes["Col"] if painted else me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        rgb = np.ones((len(me.loops), 4), "f")
        slot = []
        for m in me.materials:
            s = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
            slot.append(("skin" if "clay" in m.name else "eyes" if "eye" in m.name else "plain", tuple(np.array(s.inputs["Base Color"].default_value) * ((.74, .50, .50, 1) if m.name.startswith(("rex_mouth", "rex_tongue")) else 1))))
        kinds = [slot[p.material_index] for p in me.polygons]
        for p, (kind, c) in zip(me.polygons, kinds):
            if kind == "plain":
                rgb[p.loop_start:p.loop_start + p.loop_total] = c
        if not painted:
            col.data.foreach_set("color", rgb.ravel())
        if o.name.endswith("eyes"):               # each eye gets its own half of the picture, so one can be blind
            uv = me.uv_layers[0].data
            for l in me.loops:
                uv[l.index].uv.x = uv[l.index].uv.x * .5 + (.5 if me.vertices[l.vertex_index].co.y < 0 else 0)
        me.materials.clear()
        for m in order:
            me.materials.append(mats[m])
        for p, (kind, _) in zip(me.polygons, kinds):
            p.material_index = order.index(kind)
    coat = scene.objects["rex_game_feathers"]
    loosen(coat)
    coat.data.materials.clear()
    coat.data.materials.append(mats["feathers"])
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs + [lids, toes]:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name, coat.name, arm.name = "Body", "Feathers", "Rig"
    for o in (body, coat):
        me = o.data
        for a in [a.name for a in me.attributes if a.name not in ("position", "Col", "UVMap", "material_index", "sharp_face", "sharp_edge", "custom_normal") and not a.name.startswith(".")]:
            me.attributes.remove(me.attributes[a])
    print("DONE join", [(o.name, len(o.data.vertices), len(o.data.polygons), len(o.data.materials)) for o in (body, coat)])

    if path.endswith("tyrant.glb"):
        nostrils(body)
    for o in (body, coat, arm):
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=aside(path), export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
                              export_skins=True, export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False, export_tangents=True,
                              export_extras=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_image_format="NONE")
    settle(path)
    print("DONE export", os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
