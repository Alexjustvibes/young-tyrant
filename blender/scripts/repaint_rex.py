"""Repaints a finished rex after build_rex_colours.py changes, without rebuilding its body, skeleton or clips.

  blender -b blender/rex_animated.blend -P blender/scripts/repaint_rex.py -- [save.blend]
  REX_AGE=.5 blender -b blender/rex_youth.blend -P blender/scripts/repaint_rex.py -- [save.blend]
Colours are worked out on the grown rex as it stood before it was rigged (rex_game.blend), whose skin layout
and feather cards every age shares, then handed to the model that is open. Without a file to save, only counts.
"""
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
YOUNG = "REX_AGE" in os.environ


def tools(name):
    ns = {"__name__": name, "__file__": os.path.join(HERE, name + ".py")}
    exec(compile(open(ns["__file__"], encoding="utf8").read(), ns["__file__"], "exec"), ns)
    return ns


def paint_grown(C, body):
    pos, nor, kind = C["texel_map"](body.ob.data)
    on = kind == 0
    p, n = pos[on].astype(float), nor[on].astype(float)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    f = body.fields(p, n)
    d1, d2, pick = C["cells"](p, 26, 80)                           # shading between the scales, as main() there does
    e1, e2, _ = C["cells"](p, 13, 90)
    ss = C["ss"]
    big = np.clip(f["leg"] + (1 - ss(-3.8, -2.6, f["x"])), 0, 1)
    height = (1 - big) * ss(0, .35, d2 - d1) + big * ss(0, .30, e2 - e1)
    shade = (.80 + .22 * height + .10 * (pick - .5) + .22 * (f["n2"] - .5))[:, None]
    rgb = np.zeros((C["SIZE"], C["SIZE"], 3), "f")
    rgb[on] = C["to_srgb"](np.clip(C["owl"](f) * shade * (1 - .35 * C["coverage"](f))[:, None], 0, 1))
    rgb[kind == 1] = C["to_srgb"](C["hexc"]("9c4a48"))
    C["save_image"]("rex_colour_owl", C["spread"](rgb, kind >= 0))


def main(save=None):
    coat = bpy.data.scenes["rex_game"].objects["rex_game_feathers"]
    with bpy.data.libraries.load(os.path.join(os.path.dirname(HERE), "rex_game.blend")) as (src, dst):
        dst.objects = ["rex_game_body", "rex_game_eyes", "rex_game_feathers"]
    grown = dict(zip(("rex_game_body", "rex_game_eyes", "rex_game_feathers"), dst.objects))

    class Stage:
        objects = grown
    if YOUNG:
        B = tools("build_rex_baby")
        F, C, name = B["F"], B["C"], B["NAME"]
        body = C["Body"](Stage)
        tuft, dark = B["blend"]("tuft", lambda f: np.zeros(len(f["x"]))), B["blend"]("dark", lambda f: np.full(len(f["x"]), .5))
        B["skin"], B["plume"], B["coverage"] = (B["blend"](k, B[k]) for k in ("skin", "plume", "coverage"))
        B["paint"](None, body)
        C["coverage"], C["tail_tuft"], C["owl_dark"] = B["coverage"], tuft, dark
        C["SCHEMES"]["owl"] = (B["skin"], B["plume"], "9a6a2c")
        F["GAP"], F["GROW"] = float(os.environ.get("REX_GAP", .33)), 1.32
    else:
        F = tools("build_rex_feathers")
        C, name = F["C"], "owl"
        body = C["Body"](Stage)
        paint_grown(C, body)
    print("DONE skin", name, flush=True)
    me, _ = F["build_cards"](body)
    print("DONE cards", len(me.vertices) // 6, "on the model", len(coat.data.vertices) // 6, flush=True)
    assert len(me.vertices) == len(coat.data.vertices), "the feathers themselves have moved: rebuild the coat instead"
    if not YOUNG:
        a, b = (np.array([v.co[:] for v in m.vertices]) for m in (me, coat.data))
        print("DONE cards differ by mm", round(float(abs(a - b).max()) * 1000, 2), flush=True)
        assert abs(a - b).max() < .02
    n = len(me.vertices)
    col = np.empty(n * 4, "f")
    me.color_attributes["Col"].data.foreach_get("color", col)
    coat.data.color_attributes["Col"].data.foreach_set("color", col)
    uv = np.empty(len(me.loops) * 2, "f")                          # which painted clump each card shows
    assert [l.vertex_index for l in me.loops] == [l.vertex_index for l in coat.data.loops]
    me.uv_layers[0].data.foreach_get("uv", uv)
    coat.data.uv_layers[0].data.foreach_set("uv", uv)
    for o in grown.values():
        bpy.data.objects.remove(o)
    bpy.data.meshes.remove(me)
    if save:
        bpy.ops.outliner.orphans_purge(do_recursive=True)
        F["save_portable"](save)
        print("DONE saved", save, flush=True)


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
