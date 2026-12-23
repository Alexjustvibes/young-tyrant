"""Exports the animated rex for Godot: one skinned model (body + feathers), its clips, and its textures.

blender -b blender/rex_animated.blend -P blender/scripts/export_rex_game.py -- godot/assets/creatures/tyrant
The young ones share its folder: open rex_baby.blend or rex_youth.blend and add the name to write, "chick" or
"youngster". They bring only their own model, skin colours and eyes; the relief and feathers are the grown rex's.
Nothing is saved back to the .blend. The materials are rebuilt in Godot (godot/scripts/rex.gd) from the
textures written here, so the .glb itself carries no pictures.
"""
import os
import sys

import bpy
import numpy as np

SCALE_STRENGTH, SCALE_DEPTH = .45, .012      # the same relief the Blender skin material uses
PARTS = ("body", "claws", "eyes", "tongue", "cheek", "teeth", "teeth_lower")


def pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, "f")
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def write(path, a, alpha=False):
    h, w = a.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=alpha)
    img.colorspace_settings.name = "Non-Color"            # the numbers go to the file untouched
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(a.astype("f").ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    bpy.data.images.remove(img)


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
        if young == "chick":                      # a tenth of the size on screen, so a quarter of the picture will do
            a = (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4
        write(os.path.join(out, young + "_colour.png"), open_nostrils(a, textures))
        eye = image(textures, "rex_eye_" + look)
        write(os.path.join(out, young + "_eyes.png"), np.concatenate([eye, eye], 1))
    else:
        grown_textures(out, textures, body)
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
    print("DONE textures; texel mm", round(step * 1000, 2), "relief", round(k, 3))


SLIT = np.array((4.905, 3.745)), np.array((4.970, 3.615))    # each slanted nostril, seen from the side: forward, up


def from_slit(c):
    """How far points are from the nostril's line, and which way that is (forward, up)."""
    a, b = SLIT
    p = c[:, (0, 2)]
    t = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
    away = p - (a + t[:, None] * (b - a))
    d = np.linalg.norm(away, axis=1)
    return d, away / np.maximum(d, 1e-6)[:, None]


def nostril_mask(body, path, size=1024):
    """Paints where the nostrils open, on the skin's own layout. The young ones share it."""
    me = body.data
    me.calc_loop_triangles()
    co, uv = np.array([v.co for v in me.vertices]), np.array([d.uv for d in me.uv_layers[0].data])
    skin = [("clay" in m.name) for m in me.materials]
    m = np.zeros((size, size), "f")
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
        d = from_slit(p)[0]
        s = np.clip((.036 - d) / .026, 0, 1)
        s = s * s * (3 - 2 * s) + .32 * np.clip(1 - d / .10, 0, 1)
        X, Y = x.ravel()[k] % size, y.ravel()[k] % size
        m[Y, X] = np.maximum(m[Y, X], np.minimum(s, 1))
    for _ in range(2):                                          # spread over the seams of the layout
        near = np.maximum.reduce([np.roll(m, s, x) for x in (0, 1) for s in (-1, 1)])
        m = np.where(m <= .001, near, m)
    write(path, np.dstack([m, m, m, np.ones_like(m)]))
    print("DONE nostril mask", int((m > .5).sum()), "texels")


def open_nostrils(a, textures):
    m = image(textures, "rex_nostrils")[:, :, 0]
    h = a.shape[0]
    at = (np.arange(h) * m.shape[0]) // h
    k = m[np.ix_(at, at)][:, :, None] if h >= m.shape[0] else m.reshape(h, m.shape[0] // h, h, m.shape[0] // h).mean((1, 3))[:, :, None]
    a = a.copy()
    a[:, :, :3] = a[:, :, :3] * (1 - .86 * k) + np.array((.12, .06, .045)) * .86 * k
    return a


def nostrils(body):
    """A shape called "flare" that opens the nostrils, for sniffing."""
    c = np.array([v.co for v in body.data.vertices])
    d, away = from_slit(c)
    skin = np.zeros(len(c), bool)
    skin[[i for q in body.data.polygons if q.material_index == 0 for i in q.vertices]] = True
    k = np.where(skin & (np.abs(c[:, 1]) > .07), np.clip(1 - d / .24, 0, 1), 0)
    k = k * k * (3 - 2 * k)
    body.shape_key_add(name="Basis", from_mix=False)
    key = body.shape_key_add(name="flare", from_mix=False)
    c[:, 1] += np.sign(c[:, 1]) * .045 * k
    apart = .042 * k * np.clip(d / .03, 0, 1)                  # the rim draws back from the slit, so it widens
    c[:, 0] += away[:, 0] * apart
    c[:, 2] += away[:, 1] * apart
    key.data.foreach_set("co", c.astype("f").ravel())
    key.value = 0
    print("DONE nostrils", int((k > .05).sum()), "points move, up to mm", round(float(k.max()) * 88))


def model(scene, arm, body, path):
    # ---- one body: skin, plain coloured parts, eyes
    mats = {m: bpy.data.materials.new("tyrant_" + m) for m in ("skin", "plain", "eyes", "feathers")}
    objs = [scene.objects["rex_game_" + p] for p in PARTS]
    for o in objs:
        me = o.data
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        rgb = np.ones((len(me.loops), 4), "f")
        slot = []
        for m in me.materials:
            s = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
            slot.append(("skin" if "clay" in m.name else "eyes" if "eye" in m.name else "plain", tuple(s.inputs["Base Color"].default_value)))
        kinds = [slot[p.material_index] for p in me.polygons]
        for p, (kind, c) in zip(me.polygons, kinds):
            if kind == "plain":
                rgb[p.loop_start:p.loop_start + p.loop_total] = c
        col.data.foreach_set("color", rgb.ravel())
        if o.name.endswith("eyes"):               # each eye gets its own half of the picture, so one can be blind
            uv = me.uv_layers[0].data
            for l in me.loops:
                uv[l.index].uv.x = uv[l.index].uv.x * .5 + (.5 if me.vertices[l.vertex_index].co.y < 0 else 0)
        me.materials.clear()
        order = ["skin", "plain", "eyes"]
        for m in order:
            me.materials.append(mats[m])
        for p, (kind, _) in zip(me.polygons, kinds):
            p.material_index = order.index(kind)
    coat = scene.objects["rex_game_feathers"]
    coat.data.materials.clear()
    coat.data.materials.append(mats["feathers"])
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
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
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
                              export_skins=True, export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False, export_tangents=True,
                              export_extras=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_image_format="NONE")
    print("DONE export", os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
