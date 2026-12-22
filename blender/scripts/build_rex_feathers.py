"""The game's feather coat for the rex: flat cards, each showing a clump of painted feathers.

Where feathers grow and their colours come from build_rex_colours.py, so the look is set in one place.
Run in a hidden Blender, after build_rex_colours.py has written the skin textures:
  blender -b blender/rex_anatomy.blend -P blender/scripts/build_rex_feathers.py -- OUT_DIR [views] [samples] [save.blend]
Writes textures/rex_feathers.png (colour and shape) and textures/rex_feathers_normal.png (relief).
Each card's own tint is stored in the mesh as vertex colour and multiplies the texture.
"""
import bpy
import os
import sys
import time
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
C = {"__name__": "rex_colours", "__file__": os.path.join(HERE, "build_rex_colours.py")}
exec(compile(open(C["__file__"], encoding="utf8").read(), C["__file__"], "exec"), C)
ss, hexc, to_srgb, rnd, mix = (C[k] for k in ("ss", "hexc", "to_srgb", "rnd", "mix"))
TEXTURES, SCHEME = C["TEXTURES"], "owl"

COLS, ROWS, TILE_W, TILE_H = 4, 2, 256, 512        # one 1024 px sheet
COAT, FLECKED, STREAKED, FRINGE, TUFT = (0, 1, 2), (3, 4), (5,), (6,), (7,)
GROW, GAP = 1.45, .185                             # card length against a single feather, and spacing
LEVEL = .66                                        # average brightness of the plain clumps
NIGHT = hexc("454039")                             # flecked clumps are painted dark, so their flecks can stay pale


# ---------- the feather sheet ----------
def draw_tile(kind, rng):
    """Paints one clump at double size, back feathers first. Returns colour, shape and height."""
    w, h = TILE_W * 2, TILE_H * 2
    y, x = np.meshgrid((np.arange(h) + .5) / h, ((np.arange(w) + .5) / w - .5) * w / h, indexing="ij")
    rgb, alpha, high = np.zeros((h, w, 3)), np.zeros((h, w)), np.zeros((h, w))
    if kind == "fringe":
        plan = [(rng.uniform(-.17, .17), rng.uniform(.0, .26), rng.uniform(.30, .62), rng.uniform(.012, .024)) for _ in range(17)]
    elif kind == "tuft":
        plan = [(rng.uniform(-.10, .10), rng.uniform(0, .08), rng.uniform(.62, .88), rng.uniform(.030, .044)) for _ in range(8)]
    else:
        plan = [(q + rng.uniform(-.02, .02), rng.uniform(.0, .10), rng.uniform(.72, .86), rng.uniform(.034, .046)) for q in rng.permutation(np.linspace(-.125, .125, 7))]
        plan += [(q + rng.uniform(-.02, .02), rng.uniform(.0, .05), rng.uniform(.46, .62), rng.uniform(.032, .044)) for q in rng.permutation(np.linspace(-.135, .135, 6))]
    for k, (x0, y0, long, half) in enumerate(plan):
        turn = x0 * .30 + rng.normal(0, .03)
        dx, dy = x - x0, y - y0
        a = (dx * np.sin(turn) + dy * np.cos(turn)) / long
        b = (dx * np.cos(turn) - dy * np.sin(turn)) / half - rng.uniform(-.9, .9) * np.clip(a, 0, 1) ** 2
        side = (b > 0).astype(np.int64)
        strand = np.floor((a - .10 * abs(b)) * long * 95).astype(np.int64)
        fray = rnd(strand, side, side * 0 + k, 5)
        body = np.sqrt(np.clip(a / .16, 0, 1)) * np.sqrt(np.clip(1 - np.clip((a - .22) / .78, 0, 1) ** 1.5, 0, 1))
        loose = .15 + .85 * ss(.2, .95, a)
        shape = (abs(b) < body * (1 - loose * .62 * fray)) & (a > 0) & (a < 1)
        shape &= ~((rnd(strand, side + 2, side * 0 + k, 9) < .16 * loose) & (abs(b) > .22 * body))
        # soft shadow on the feathers underneath
        shade = (1 - ss(.7, 1.9, abs(b) / np.maximum(body, .15))) * ss(-.02, .1, a) * (1 - ss(.95, 1.06, a))
        rgb *= (1 - .42 * shade)[..., None]
        val = rng.uniform(.70, 1.0) * (.80 + .28 * rnd(strand, side, side * 0 + k, 21))
        val = val * (.60 + .40 * ss(.0, .40, a)) * (1 + .13 * ss(.45, .95, abs(b) / np.maximum(body, .05)))
        val = val * (1 - .38 * (1 - ss(.05, .13, abs(b))) * (1 - ss(.80, .95, a)))
        col = np.repeat(np.clip(val, 0, 1)[..., None], 3, -1)
        if kind == "flecked":
            col = col * NIGHT / LEVEL
            if rng.random() < .30:
                dot = 1 - ss(.75, 1.0, np.hypot(b / .60, (a - .78) * long / (half * 1.0)))
                col = mix(col, hexc("cfd0cc"), dot)
        elif kind == "streaked" and rng.random() < .6:
            spot = (1 - ss(.7, 1.0, np.hypot(b / .5, (a - .74) / .09))) * .85
            col = mix(col, col * hexc("6b4a35"), spot)
        rgb[shape] = col[shape]
        alpha[shape] = 1
        relief = k * .012 + .35 * np.sqrt(np.clip(1 - b * b, 0, 1)) * half * 6 + .035 * rnd(strand, side, side * 0 + k, 21)
        high[shape] = relief[shape]
    half_size = lambda v: v.reshape(TILE_H, 2, TILE_W, 2, -1).mean((1, 3))
    cover = half_size(alpha)
    return half_size(rgb) / np.maximum(cover, 1e-3), cover[..., 0], half_size(high)[..., 0] / np.maximum(cover[..., 0], 1e-3)


def feather_sheet():
    rng = np.random.default_rng(21)
    kinds = ["coat"] * 3 + ["flecked"] * 2 + ["streaked", "fringe", "tuft"]
    H, W = ROWS * TILE_H, COLS * TILE_W
    rgb, alpha, bumps = np.zeros((H, W, 3), "f"), np.zeros((H, W), "f"), np.full((H, W, 3), (.5, .5, 1), "f")
    for t, kind in enumerate(kinds):
        c, a, high = draw_tile(kind, rng)
        at = np.s_[(t // COLS) * TILE_H:(t // COLS + 1) * TILE_H, (t % COLS) * TILE_W:(t % COLS + 1) * TILE_W]
        # carry colour out past the shape, so no dark halo appears when the texture shrinks in the distance
        c, solid = np.where((a > .02)[..., None], c, 0).astype("f"), a > .02
        mean = c[solid].mean(0)
        c = C["spread"](c, solid, 10)
        c[c.sum(-1) == 0] = mean
        rgb[at], alpha[at] = c, a
        gy, gx = np.gradient(np.where(a > .3, high, high[a > .3].mean()))
        n = np.stack([-gx * 14, -gy * 14, np.ones_like(gx)], -1)
        n = np.where((a > .6)[..., None], n, (0, 0, 1))
        bumps[at] = n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5
    os.makedirs(TEXTURES, exist_ok=True)
    out = []
    for name, data, a, space in (("rex_feathers", to_srgb(np.clip(rgb, 0, 1)), alpha, "sRGB"), ("rex_feathers_normal", bumps, None, "Non-Color")):
        img = bpy.data.images.new(name, W, H, alpha=a is not None)
        img.colorspace_settings.name = space
        if a is not None:
            img.alpha_mode = "CHANNEL_PACKED"
        px = np.ones((H, W, 4), "f")
        px[..., :3] = data
        if a is not None:
            px[..., 3] = a
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw, img.file_format = os.path.join(TEXTURES, name + ".png"), "PNG"
        img.save()
        out.append(img)
    return out


# ---------- the cards ----------
def build_cards(body):
    p, n, flow, size, lift = C["place_feathers"](body, np.random.default_rng(7), GAP, GROW)
    rng = np.random.default_rng(3)
    k = len(p)
    f = body.fields(p, n)
    full, dark, tuft = C["coverage"](f), C["owl_dark"](f), C["tail_tuft"](f)
    d = flow - n * (flow * n).sum(1)[:, None]
    d /= np.linalg.norm(d, axis=1)[:, None]
    s = np.cross(n, d)

    # which painted clump each card shows
    pick = rng.random(k)
    tile = rng.choice(COAT, k)
    tile = np.where((dark < .30) & (pick < .40), STREAKED[0], tile)
    tile = np.where(full < .10 + .22 * rng.random(k), FRINGE[0], tile)
    tile = np.where(tuft > .5, TUFT[0], tile)
    look = C["SCHEMES"][SCHEME][1](f, np.full(k, .5))[0]
    fits = (look / NIGHT).max(1) < 1.0                             # only where the flecked clump can match the colour
    tile = np.where(fits & (pick < .50) & (full > .35) & (tuft < .5), rng.choice(FLECKED, k), tile)
    wide = np.where(tile == TUFT[0], .20, .25) * size * (.9 + .2 * rng.random(k))
    mirror = rng.random(k) < .5

    rows = 3
    vs, uv, root = [], [], []
    for r in range(rows):
        v = r / (rows - 1)
        for u in (-1, 1):
            up = lift * .62 * (v - .42 * v * v) * size + .010 - .004 * v
            # cards follow the curve of the body across their width
            vs.append(p + d * (v * size)[:, None] + s * (u * wide)[:, None] + n * up[:, None])
            uv.append(np.stack([((tile % COLS) + np.where(mirror, 1 - (u + 1) / 2, (u + 1) / 2) * .984 + .008) / COLS,
                                ((tile // COLS) + v * .984 + .008) / ROWS], 1))
    co = np.stack(vs, 1)
    # keep the card edges from sinking into the skin
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([Vector(c) for c in body.co], [tuple(q.vertices) for q in body.ob.data.polygons])
    flat = co.reshape(-1, 3)
    for i, c in enumerate(flat):
        hit, normal, _, _ = tree.find_nearest(c, .25)
        if hit is not None:
            gap = (Vector(c) - hit).dot(normal)
            need = .006 + .010 * ((i % 6) // 2)
            if gap < need:
                flat[i] = c + np.array(normal) * (need - gap)
    quad = np.array([(0, 2, 3, 1), (2, 4, 5, 3)])
    faces = (quad[None] + (np.arange(k) * 6)[:, None, None]).reshape(-1, 4)
    me = bpy.data.meshes.new("rex_game_feathers")
    me.from_pydata(flat.tolist(), [], faces.tolist())
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.stack(uv, 1).reshape(-1, 2)[faces.ravel()].ravel())

    # tint: the scheme's colour at every corner of the card, melting into the skin colour at the coat's edge
    skin, plume, _ = C["SCHEMES"][SCHEME]
    r6 = np.repeat(rng.random(k), 6)
    # sampled along the card for smooth blends; the tuft hangs past the body, so it uses its root
    at = np.where(np.repeat(tuft > .3, 6)[:, None], np.repeat(p, 6, 0), flat)
    fv = body.fields(at, np.repeat(n, 6, 0))
    base, edge, _, amount = plume(fv, r6)
    col = mix(base, edge, amount[:, 0] * .30)
    soft = np.repeat(ss(.0, .5, full), 6)
    root_f = {a: np.repeat(b, 6, 0) for a, b in f.items()}
    col = mix(skin(root_f) * .92, col, soft) * (1 + (.84 + .32 * r6 - 1) * (.3 + .7 * soft))[:, None]
    flecked = np.repeat(np.isin(tile, FLECKED), 6)
    tint = col / np.where(flecked[:, None], NIGHT, LEVEL)
    tint /= np.maximum(tint.max(1), 1)[:, None]                    # too bright: dim it, never shift its hue
    rgba = np.ones((len(flat), 4), "f")
    rgba[:, :3] = np.clip(tint, 0, 1)
    me.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", rgba.ravel())
    me.color_attributes.active_color_name = "Col"
    # where each card is rooted, so the rig step can make a whole card follow one spot on the skin
    me.attributes.new("root", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.repeat(p, 6, 0).astype("f").ravel())

    # lit like the body underneath, so the coat reads as one soft surface instead of loose flat pieces
    along = np.tile(np.repeat(np.arange(rows) / (rows - 1), 2), k)[:, None]
    soft_n = np.repeat(n, 6, 0) + np.repeat(d, 6, 0) * .22 * along
    soft_n /= np.linalg.norm(soft_n, axis=1)[:, None]
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    me.normals_split_custom_set_from_vertices(soft_n.tolist())
    return me, tile


def coat_material(colour, bumps):
    m = bpy.data.materials.new("rex_feathers")
    m.use_nodes = True
    m.use_backface_culling = False
    N, L = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value, shader.inputs["Specular IOR Level"].default_value = .8, .25
    tex, rel, tint = N.new("ShaderNodeTexImage"), N.new("ShaderNodeTexImage"), N.new("ShaderNodeVertexColor")
    tex.image, rel.image, tint.layer_name = colour, bumps, "Col"
    mul = N.new("ShaderNodeMix")
    mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
    pick = lambda pool, k: next(i for i in pool if i.identifier == k)
    pick(mul.inputs, "Factor_Float").default_value = 1
    L.new(tex.outputs["Color"], pick(mul.inputs, "A_Color"))
    L.new(tint.outputs["Color"], pick(mul.inputs, "B_Color"))
    L.new(pick(mul.outputs, "Result_Color"), shader.inputs["Base Color"])
    cut = N.new("ShaderNodeMath")                                  # hard cut-out, the way the game will draw it
    cut.operation, cut.inputs[1].default_value = "GREATER_THAN", .45
    L.new(tex.outputs["Alpha"], cut.inputs[0])
    L.new(cut.outputs[0], shader.inputs["Alpha"])
    nm = N.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = .8
    L.new(rel.outputs["Color"], nm.inputs["Color"])
    L.new(nm.outputs["Normal"], shader.inputs["Normal"])
    return m


def save_portable(path):
    """Saves a copy whose textures are found next to it, in textures/, whichever copy was opened."""
    for i in bpy.data.images:
        name = os.path.basename(i.filepath.replace("\\", "/"))
        if name and os.path.isfile(os.path.join(os.path.dirname(os.path.abspath(path)), "textures", name)):
            i.filepath_raw = "//textures/" + name
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(path), relative_remap=False, copy=True)


def main(out, views, samples, save):
    clock = time.time()
    say = lambda *a: print("DONE", *a, round(time.time() - clock, 1), flush=True)
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    scene.frame_set(1)
    body = C["Body"](scene)
    if os.environ.get("REX_REUSE_SHEET"):
        sheet = [bpy.data.images.load(os.path.join(TEXTURES, k + ".png")) for k in ("rex_feathers", "rex_feathers_normal")]
        sheet[0].alpha_mode, sheet[1].colorspace_settings.name = "CHANNEL_PACKED", "Non-Color"
    else:
        sheet = feather_sheet()
    say("sheet")
    me, tile = build_cards(body)
    me.materials.append(coat_material(*sheet))
    coat = bpy.data.objects.new("rex_game_feathers", me)
    scene.collection.objects.link(coat)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    rest = sum(len(p.vertices) - 2 for o in scene.objects if o.type == "MESH" and o != coat for p in o.data.polygons)
    say("cards", len(tile), "tris", tris, "whole rex", tris + rest, "tiles", np.bincount(tile, minlength=8).tolist())
    load = lambda name, space: bpy.data.images.load(os.path.join(TEXTURES, name + ".png"), check_existing=True)
    scales, skin = load("rex_scales", 0), load("rex_colour_" + SCHEME, 0)
    scales.colorspace_settings.name = "Non-Color"
    C["skin_material"](scene, scales).image = skin
    C["pupils"](scene, body).default_value = (*hexc(C["SCHEMES"][SCHEME][2]), 1)
    if save:                                                       # before the studio lights go in
        for s in [s for s in bpy.data.scenes if s != scene]:
            bpy.data.scenes.remove(s)
        bpy.ops.outliner.orphans_purge(do_recursive=True)
        save_portable(save)
        say("saved", save)
    cam = C["studio"](scene, samples)
    for v in views:
        d, dist, loc = C["VIEWS"][v]
        d = Vector(d).normalized()
        cam.location, cam.rotation_euler = Vector(loc) + d * dist, d.to_track_quat("Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out, f"game_{v}.png")
        bpy.ops.render.render(write_still=True)
        say(v)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], (a[1] if len(a) > 1 else "side").split(","), int(a[2]) if len(a) > 2 else 12, a[3] if len(a) > 3 else None)
