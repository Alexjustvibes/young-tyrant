"""Light version of the rex for the game, made from the sculpt in the "rex_anatomy" scene.

Run build_rex_anatomy.py first. Builds into its own scene ("rex_game") and only replaces that scene.
Body: the sculpt with its triangles thinned out, least on the head, hands and feet, and mirrored.
Teeth are rebuilt with fewer sides; claws, eyes, tongue and cheek skin are thinned copies.
All parts share one UV layout. The sculpt's shading is baked to textures/rex_normal.png.
"""
import bpy
import bmesh
import os
import numpy as np
from mathutils import Matrix

SRC, SCENE, TAG = "rex_anatomy", "rex_game", "rex_game_part"
HERE = os.path.dirname(os.path.abspath(__file__))
TEXTURE = os.path.join(os.path.dirname(HERE), "textures", "rex_normal.png")
TEXTURE_SIZE = 2048
PART_OPEN = .35
BODY_TRIS = 12000
PART_TRIS = {"anat_claws": 720, "anat_eyes": 160, "anat_tongue": 130, "anat_cheek": 200}


def sculpt_tools():
    path = os.path.join(HERE, "build_rex_anatomy.py")
    g = {"__name__": "rex_tools", "__file__": path}
    exec(compile(open(path, encoding="utf8").read(), path, "exec"), g)
    g["TOOTH_DETAIL"] = (6, 4, 1)
    return g


def tris(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def coords(me):
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def jaw_weights(ob):
    gi = ob.vertex_groups["jaw"].index
    return np.array([next((g.weight for g in v.groups if g.group == gi), 0.0) for v in ob.data.vertices])


def detail(co, inside, ramp):
    """How much of the surface to thin out: 1 on the plain body, low where shape matters."""
    x, y, z = co[:, 0], abs(co[:, 1]), co[:, 2]
    thin = np.ones(len(co))
    thin -= .13 * ramp(x, 2.3, 3.7)                                     # head, easing in along the neck
    thin = np.minimum(thin, 1 - .09 * (1 - ramp(z, .4, 1.2)))           # feet
    hand = ramp(x, 1.5, 1.7) * ramp(y, .84, .92) * (1 - ramp(z, 2.4, 2.6)) * (1 - ramp(x, 2.2, 2.4))
    thin = np.minimum(thin, 1 - .12 * hand)
    thin[inside] = 1                                                    # mouth lining, rarely seen
    return np.clip(thin, .05, 1)


def hinge(co, w, pivot, angle, undo=False):
    """Swings points about the jaw hinge by weight, the way the hook does, or takes that swing back out."""
    c, s = np.cos(angle), np.sin(angle)
    turn = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    m = np.eye(3) * (1 - w)[:, None, None] + turn * w[:, None, None]
    if undo:
        m = np.linalg.inv(m)
    return np.einsum("nij,nj->ni", m, co - pivot) + pivot


def shared_texture(me, size=TEXTURE_SIZE):
    """Faces that sit on the same patch of texture as another face. Folded spots such as the lips do this."""
    owner, clash = np.full((size, size), -1), set()
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    for p in me.polygons:
        a, b, c = uv[p.loop_start:p.loop_start + 3]
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        lo = np.floor(np.min((a, b, c), 0)).astype(int)
        hi = np.ceil(np.max((a, b, c), 0)).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        px, py = x + .5 - a[0], y + .5 - a[1]
        u = (px * (c[1] - a[1]) - py * (c[0] - a[0])) / area
        v = (py * (b[0] - a[0]) - px * (b[1] - a[1])) / area
        hit = (u > 1e-4) & (v > 1e-4) & (u + v < 1 - 1e-4)
        x, y = x[hit] % size, y[hit] % size
        before = owner[y, x]
        if (before >= 0).any():
            clash.add(p.index)
            clash.update(before[before >= 0].tolist())
        owner[y, x] = p.index
    return clash


def slimness(a, b, c):
    """Height over longest side: about .87 for an even triangle, near 0 for a sliver."""
    longest = max((a - b).length, (b - c).length, (c - a).length)
    return (b - a).cross(c - a).length / max(longest ** 2, 1e-12)


def recut(bm, tree, slim=.22, slack=.003, rounds=4):
    """Long thin triangles shade as dark nicks. Swaps their long edge for the other diagonal, but only
    where that gives better triangles that still lie on the sculpt."""
    def gap(a, b):
        return max(tree.find_nearest(a.lerp(b, t))[3] for t in (.25, .5, .75))

    total = 0
    for _ in range(rounds):
        swapped = 0
        for f in list(bm.faces):
            if not f.is_valid or slimness(*(v.co for v in f.verts)) > slim:
                continue
            e = max(f.edges, key=lambda e: e.calc_length())
            if len(e.link_faces) != 2 or e.link_faces[0].material_index != e.link_faces[1].material_index:
                continue
            a, b = e.verts
            c, d = (next(v for v in g.verts if v not in e.verts) for g in e.link_faces)
            if c == d or bm.edges.get((c, d)):
                continue
            before = min(slimness(a.co, b.co, c.co), slimness(a.co, b.co, d.co))
            after = min(slimness(a.co, c.co, d.co), slimness(b.co, c.co, d.co))
            n1, n2 = (c.co - a.co).cross(d.co - a.co), (d.co - b.co).cross(c.co - b.co)
            if after <= before or n1.dot(n2) <= 0 or gap(c.co, d.co) > gap(a.co, b.co) + slack:
                continue
            if bmesh.ops.rotate_edges(bm, edges=[e], use_ccw=False)["edges"]:
                swapped += 1
        total += swapped
        if not swapped:
            break
    return total


def unfold(bm, tree, rounds=12):
    """Thinning can leave a sliver facing backwards; relaxes those spots and puts them back on the sculpt."""
    for _ in range(rounds):
        bm.normal_update()
        bad = []
        for f in bm.faces:
            normal = tree.find_nearest(f.calc_center_median())[1]
            if normal and f.normal.dot(normal) < .1:
                bad.append(f)
        if not bad:
            break
        spots = {v for f in bad for v in f.verts if not v.is_boundary}
        moved = {v: sum((e.other_vert(v).co for e in v.link_edges), v.co * 0) / len(v.link_edges) for v in spots}
        for v, co in moved.items():
            v.co = tree.find_nearest(co)[0]
    return len(bad)


def build(bake=True):
    src = bpy.data.scenes[SRC]
    tools = sculpt_tools()
    old = bpy.data.scenes.get(SCENE)
    if old:
        for win in bpy.context.window_manager.windows:
            if win.scene == old:
                win.scene = src
        bpy.data.scenes.remove(old)
    for pool in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.actions, bpy.data.images):
        for d in [d for d in pool if d.get(TAG)]:
            pool.remove(d)
    scene = bpy.data.scenes.new(SCENE)
    scene.unit_settings.system, scene.render.fps = "METRIC", 24
    scene.frame_start, scene.frame_end = 1, 20
    layer = scene.view_layers[0]
    mats = {}

    def mat(m):
        if m.name not in mats:
            c = m.copy()
            c.name, c[TAG] = m.name.replace("anat_", "rex_"), True
            c.use_nodes = True
            shader = next((n for n in c.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if shader:
                shader.inputs["Base Color"].default_value = c.diffuse_color
                shader.inputs["Roughness"].default_value = c.roughness
            del c[tools["TAG"]]
            mats[m.name] = c
        return mats[m.name]

    def add(name, me):
        ob = bpy.data.objects.new(name, me)
        me.name, me[TAG], ob[TAG] = name, True, True
        if tools["TAG"] in me:
            del me[tools["TAG"]]
        for i, m in enumerate(me.materials):
            me.materials[i] = mat(m)
        scene.collection.objects.link(ob)
        return ob

    def thinned(name, source, target, mirror=False, thin=None):
        ob = add(name, source.data.copy())
        if mirror:  # keep one half; it is mirrored back after thinning, so both sides match exactly
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=(0, 0, 0),
                                   plane_no=(0, 1, 0), clear_inner=True)
            bm.to_mesh(ob.data)
            bm.free()
            target /= 2
        tri = ob.modifiers.new("tri", "TRIANGULATE")
        mod = ob.modifiers.new("thin", "DECIMATE")
        mod.ratio = target / tris(ob.data)
        if thin is not None:
            thin = thin(ob.data)
            group = ob.vertex_groups.new(name="thin")
            level = np.round(thin * 40).astype(int)
            for k in range(1, 41):
                ids = np.nonzero(level == k)[0]
                if len(ids):
                    group.add(ids.tolist(), k / 40, "REPLACE")
            mod.vertex_group, mod.vertex_group_factor = "thin", 1.0
        layer.update()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(layer.depsgraph), preserve_all_data_layers=True,
                                             depsgraph=layer.depsgraph)
        ob.modifiers.clear()
        prev, ob.data = ob.data, me
        bpy.data.meshes.remove(prev)
        me.name, me[TAG] = name, True
        if mirror:
            bm = bmesh.new()
            bm.from_mesh(me)
            for v in bm.verts:
                if v.is_boundary:
                    v.co.y = 0
            # checked with the mouth partly open: shut, the lips get matched to each other's surface, and
            # fully open the throat skin bunches up
            pivot = np.array(src.objects["anat_jaw_pivot"].location)
            opened = hinge(coords(source.data), jaw_weights(source), pivot, PART_OPEN * tools["GAPE"])
            tree = tools["tree_of"](opened, [tuple(p.vertices) for p in source.data.polygons])
            layer_w, gi = bm.verts.layers.deform.verify(), ob.vertex_groups["jaw"].index
            jaw = np.array([v[layer_w].get(gi, 0.0) for v in bm.verts])
            for undo in (False, True):
                if undo:
                    me["recut"] = recut(bm, tree)
                    me["folds_left"] = unfold(bm, tree)
                moved = hinge(np.array([v.co[:] for v in bm.verts]), jaw, pivot,
                              PART_OPEN * tools["GAPE"], undo)
                for v, co_new in zip(bm.verts, moved):
                    v.co = co_new
            for v in bm.verts:
                if v.is_boundary:
                    v.co.y = 0
            twin = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])["geom"]
            for g in twin:
                if isinstance(g, bmesh.types.BMVert):
                    g.co.y = -g.co.y
            bmesh.ops.reverse_faces(bm, faces=[g for g in twin if isinstance(g, bmesh.types.BMFace)])
            bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.co.y == 0], dist=1e-4)
            bm.to_mesh(me)
            bm.free()
        if thin is not None:
            ob.vertex_groups.remove(ob.vertex_groups["thin"])
        for p in me.polygons:
            p.use_smooth = True
        return ob

    high = src.objects["anat_body"]
    co = coords(high.data)

    def body_detail(me):
        inside = np.zeros(len(me.vertices), bool)
        for p in me.polygons:
            if p.material_index == 1:
                inside[list(p.vertices)] = True
        return detail(coords(me), inside, tools["ramp"])
    parts = {"body": thinned("rex_game_body", high, BODY_TRIS, True, body_detail)}
    for name, target in PART_TRIS.items():
        parts[name[5:]] = thinned(name.replace("anat_", "rex_game_"), src.objects[name], target)

    w = jaw_weights(high)
    faces = [tuple(p.vertices) for p in high.data.polygons]
    trees = {True: tools["tree_of"](co, [f for f in faces if max(w[i] for i in f) < .12]),
             False: tools["tree_of"](co, [f for f in faces if min(w[i] for i in f) > .88])}
    for upper, key in ((True, "teeth"), (False, "teeth_lower")):
        bm = bmesh.new()
        tools["tooth_rows"](bm, trees[upper], upper)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            f.smooth = True
        me = bpy.data.meshes.new(key)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(src.objects["anat_teeth"].data.materials[0])
        parts[key] = add("rex_game_" + key, me)
    parts["teeth_lower"].vertex_groups.new(name="jaw").add(range(len(parts["teeth_lower"].data.vertices)), 1, "REPLACE")

    # the same hinge as the sculpt; everything that moves follows it by weight
    pivot = bpy.data.objects.new("rex_game_jaw_pivot", None)
    pivot[TAG], pivot.empty_display_size = True, .25
    pivot.location = src.objects["anat_jaw_pivot"].location
    scene.collection.objects.link(pivot)
    for frame, angle in ((1, 0), (20, tools["GAPE"])):
        pivot.rotation_euler.y = angle
        pivot.keyframe_insert("rotation_euler", index=1, frame=frame)
    act = pivot.animation_data.action
    act.name, act[TAG] = "rex_game_jaw_open", True
    for ob in parts.values():
        if "jaw" in ob.vertex_groups:
            hook = ob.modifiers.new("jaw", "HOOK")
            hook.object, hook.vertex_group = pivot, "jaw"
            hook.matrix_inverse = Matrix.Translation(pivot.location).inverted()

    win = next(w for w in bpy.context.window_manager.windows if any(a.type == "VIEW_3D" for a in w.screen.areas))
    win.scene = scene
    area = next(a for a in win.screen.areas if a.type == "VIEW_3D")
    region = next(r for r in area.regions if r.type == "WINDOW")

    def call(op, active, chosen, **kw):
        for o in layer.objects:
            o.select_set(o in chosen)
        layer.objects.active = active
        with bpy.context.temp_override(window=win, area=area, region=region, scene=scene, view_layer=layer):
            return op(**kw)

    body, everything = parts["body"], list(parts.values())
    for ob in everything:
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="UVMap")
    call(bpy.ops.object.mode_set, body, everything, mode="EDIT")
    with bpy.context.temp_override(window=win, area=area, region=region, scene=scene, view_layer=layer):
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.002, area_weight=.3, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        # cut out only the folded spots that landed on top of each other, then pack everything again
        for _ in range(6):
            clash = shared_texture(body.data)
            if not clash:
                break
            corners = {v for i in clash for v in body.data.polygons[i].vertices}
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="DESELECT")
            bpy.ops.object.mode_set(mode="OBJECT")
            for f in body.data.polygons:
                f.select = f.index in clash or all(v in corners for v in f.vertices)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_mode(type="FACE")
            bpy.ops.uv.smart_project(angle_limit=.7, island_margin=.002)
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.select_all(action="SELECT")
            bpy.ops.uv.average_islands_scale()
            bpy.ops.uv.pack_islands(margin=.002, rotate=True)
            bpy.ops.object.mode_set(mode="OBJECT")
        body.data["shared_texture_faces"] = len(shared_texture(body.data))

    if bake:
        img = bpy.data.images.new("rex_normal", TEXTURE_SIZE, TEXTURE_SIZE, alpha=False)
        img[TAG] = True
        img.colorspace_settings.name = "Non-Color"
        img.generated_color = (.5, .5, 1, 1)
        for m in body.data.materials:
            tex = m.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = img
            m.node_tree.nodes.active = tex
        # baked with the mouth partly open: the lips cannot pick up each other's surface, and the throat
        # skin is not bunched up yet
        jaw_empty = src.objects["anat_jaw_pivot"]
        for o in (high, jaw_empty):
            scene.collection.objects.link(o)
        scene.frame_set(8)
        scene.render.engine = "CYCLES"
        scene.cycles.samples, scene.cycles.device = 1, "CPU"
        try:
            call(bpy.ops.object.bake, body, [high, body], type="NORMAL", use_selected_to_active=True,
                 cage_extrusion=.012, max_ray_distance=.03, margin=8, use_clear=False)
        finally:
            for o in (high, jaw_empty):
                scene.collection.objects.unlink(o)
            scene.frame_set(1)
        os.makedirs(os.path.dirname(TEXTURE), exist_ok=True)
        img.filepath_raw, img.file_format = TEXTURE, "PNG"
        img.save()
        for m in body.data.materials:
            nodes, links = m.node_tree.nodes, m.node_tree.links
            shader = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
            tex = next(n for n in nodes if n.type == "TEX_IMAGE")
            if shader:
                bump = nodes.new("ShaderNodeNormalMap")
                links.new(tex.outputs["Color"], bump.inputs["Color"])
                links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    scene.frame_set(1)
    return scene, {k: tris(o.data) for k, o in parts.items()}


if __name__ in ("__main__", "rex_game"):
    build()
