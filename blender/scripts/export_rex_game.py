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
    if young:
        look = {"chick": "baby", "youngster": "youth"}[young]
        a = image(textures, "rex_colour_" + look)
        if young == "chick":                      # a tenth of the size on screen, so a quarter of the picture will do
            a = (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4
        write(os.path.join(out, young + "_colour.png"), a)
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
    write(os.path.join(out, "skin_colour.png"), image(textures, "rex_colour_owl"))
    write(os.path.join(out, "feathers.png"), image(textures, "rex_feathers"), True)
    write(os.path.join(out, "feathers_normal.png"), image(textures, "rex_feathers_normal"))
    eye = image(textures, "rex_eye")
    write(os.path.join(out, "eyes.png"), np.concatenate([eye, eye], 1))
    blind = eye.copy()
    blind[:, :, :3] = np.array((.80, .84, .80)) * .86 + eye[:, :, :3] * .14
    write(os.path.join(out, "eyes_blind.png"), np.concatenate([eye, blind], 1))
    print("DONE textures; texel mm", round(step * 1000, 2), "relief", round(k, 3))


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
