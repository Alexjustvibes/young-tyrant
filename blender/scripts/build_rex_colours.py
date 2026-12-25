"""Colour schemes for the rex, painted from its shape onto the skin texture, with rough preview feathers.

Runs in a hidden Blender so the open one is left alone. Needs the "rex_game" scene:
  blender -b blender/rex_anatomy.blend -P blender/scripts/build_rex_colours.py -- OUT_DIR [schemes] [views] [samples]
Schemes: kite (red kite), owl (dark masked owl), malkoha (green-billed malkoha).
Writes textures/rex_colour_<scheme>.png and textures/rex_scales.png, and one render per view to OUT_DIR.
The feathers here are stand-ins for judging colour; they are not game-ready.
"""
import bpy
import os
import sys
import time
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
TEXTURES = os.environ.get("REX_TEXTURES") or os.path.join(os.path.dirname(HERE), "textures")
SIZE = int(os.environ.get("REX_SIZE", 2048))
WIDTH = int(os.environ.get("REX_WIDTH", 1100))
VIEWS = {"hero": ((.72, 1, .2), 11, (-.55, 0, 2.25)), "side": ((.12, 1, .06), 10.2, (-.95, 0, 2.25)),
         "head": ((.75, 1, .12), 4.6, (3.6, 0, 3.6)), "tail": ((-.25, 1, .22), 4.6, (-5.3, 0, 3.1)), "back": ((-1, .8, .55), 10.5, (-2.0, 0, 2.4))}


# ---------- small maths helpers ----------
def ss(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def hexc(h):
    """sRGB hex to linear RGB."""
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - .055)


def mix(a, b, t):
    t = np.asarray(t)[..., None]
    return a * (1 - t) + b * t


def rnd(i, j, k, seed=0):
    n = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 1274126177) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffffff) / 0xffffff


def noise(p, scale, seed=0):
    """Smooth noise, 0 to 1."""
    q = p * scale
    f = np.floor(q)
    t = q - f
    t = t * t * (3 - 2 * t)
    i, j, k = (f[:, a].astype(np.int64) for a in range(3))
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (t[:, 0] if a else 1 - t[:, 0]) * (t[:, 1] if b else 1 - t[:, 1]) * (t[:, 2] if c else 1 - t[:, 2])
                out = out + w * rnd(i + a, j + b, k + c, seed)
    return out


def fbm(p, scale, seed=0):
    return (noise(p, scale, seed) * 4 + noise(p, scale * 2.1, seed + 1) * 2 + noise(p, scale * 4.3, seed + 2)) / 7


def cells(p, scale, seed=0):
    """Distance to the nearest and second nearest cell centre, and a random number per cell."""
    q = p * scale
    f = np.floor(q).astype(np.int64)
    d1, d2, pick = np.full(len(p), 9.0), np.full(len(p), 9.0), np.zeros(len(p))
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            for c in (-1, 0, 1):
                i, j, k = f[:, 0] + a, f[:, 1] + b, f[:, 2] + c
                d = sum((q[:, n] - v - rnd(i, j, k, seed + n)) ** 2 for n, v in enumerate((i, j, k))) ** .5
                near = d < d1
                d2 = np.where(near, d1, np.minimum(d2, d))
                pick = np.where(near, rnd(i, j, k, seed + 7), pick)
                d1 = np.where(near, d, d1)
    return d1, d2, pick


# ---------- where things are on the animal ----------
class Body:
    def __init__(self, scene):
        self.ob = scene.objects["rex_game_body"]
        me = self.ob.data
        self.co = np.array([v.co[:] for v in me.vertices])
        self.no = np.array([v.normal[:] for v in me.vertices])
        eyes = np.array([v.co[:] for v in scene.objects["rex_game_eyes"].data.vertices])
        self.eye = eyes[eyes[:, 1] > 0].mean(0)
        xs, top, low = [], [], []
        for x in np.arange(-6.8, 5.0, .2):
            near = self.co[(abs(self.co[:, 0] - x) < .2) & (abs(self.co[:, 1]) < .22)]
            if len(near) > 3:
                xs.append(x), top.append(near[:, 2].max()), low.append(near[:, 2].min())

        def smooth(v):    # wide, so the hips do not leave steps in the back-to-belly measure
            for _ in range(14):
                v = np.convolve(np.pad(v, 1, mode="edge"), [.25, .5, .25], "valid")
            return v
        self.xs, self.top, self.low = np.array(xs), smooth(top), smooth(low)

    def fields(self, p, n):
        f = {"p": p, "x": p[:, 0], "y": abs(p[:, 1]), "z": p[:, 2], "nz": n[:, 2]}
        top, low = np.interp(f["x"], self.xs, self.top), np.interp(f["x"], self.xs, self.low)
        f["rel"] = np.clip((f["z"] - low) / np.maximum(top - low, .05), -1, 1.2)    # 0 belly, 1 spine
        f["n1"], f["n2"] = fbm(p, 1.1, 3), fbm(p, 4.5, 9)
        f["ex"], f["ez"] = f["x"] - self.eye[0], f["z"] - self.eye[2]
        f["leg"] = 1 - ss(1.15, 1.6, f["z"])
        f["snout"] = ss(-.02, .32, f["ex"] - .25 * (.5 - f["rel"]))
        f["head"] = ss(3.2, 3.7, f["x"])
        return f


# Where the feathers stop, traced from the hand-drawn guide: (x, z) along the side of the body.
# The first four points carry the line on under the throat; the last ones bring it to a point on the spine.
MANE_LINE = [(3.6, 2.85), (3.0, 2.45), (2.5, 2.35), (2.05, 2.55), (1.69, 2.80), (1.11, 2.74), (.31, 2.53), (-.41, 2.51),
             (-.80, 2.62), (-1.11, 2.87), (-1.93, 3.00), (-2.60, 3.26), (-3.30, 3.50), (-4.05, 3.70), (-4.1, 4.4)]
TUFT_LINE = [(-5.0, 3.75), (-5.26, 3.40), (-5.81, 3.24), (-6.31, 2.98), (-6.84, 2.82), (-7.4, 2.70)]


def above(line, x, z):
    """Distance from a line in metres; positive on the feathered side, above it."""
    near = np.full(len(x), 1e9)
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        t = np.clip(((x - x0) * (x1 - x0) + (z - z0) * (z1 - z0)) / ((x1 - x0) ** 2 + (z1 - z0) ** 2), 0, 1)
        near = np.minimum(near, np.hypot(x - x0 - t * (x1 - x0), z - z0 - t * (z1 - z0)))
    pts = sorted(line)
    level = np.interp(x, [q[0] for q in pts], [q[1] for q in pts])
    inside = z > level
    if line is MANE_LINE:
        inside &= x > pts[0][0]
    else:
        inside &= x < pts[-1][0]
    inside |= (line is MANE_LINE) & (x > pts[-1][0])
    return np.where(inside, near, -near)


def tail_tuft(f):
    return 1 - ss(-5.4, -4.8, f["x"])


def coverage(f):
    """How full the feathers are, 0 to 1. They shrink and thin out over a wide band next to every edge, so
    there is no hard line. Face, belly, legs and the middle of the tail are scaly."""
    x, z, y, rel = f["x"], f["z"], f["y"], f["rel"]
    ragged = .20 * (f["n1"] - .5) + .22 * (f["n2"] - .5)
    point = 1 - ss(-3.0, -1.8, x)                                  # quicker fade here, so the point stays full
    c = ss(-.04, .80 - .48 * point, above(MANE_LINE, x, z) + ragged * (1 - .6 * point))
    c = c * (1 - ss(-.55, .02, f["ex"] + .22 * (.62 - rel) + .4 * ragged))                # shrinks towards the face
    c = c * (1 - ss(3.3, 3.75, x) * (1 - ss(.40, .62, rel)))                              # jaw
    arm = ss(1.35, 1.5, x) * (1 - ss(2.45, 2.6, x)) * ss(.78, .88, y) * (1 - ss(2.3, 2.6, z))
    c = c * (1 - arm)
    c = c * ss(.22, .40, np.where(x > 3, np.hypot(f["ex"], f["ez"] * 1.4), 9))
    tuft = ss(-.07, .07, above(TUFT_LINE, x, z) + .2 * ragged) * (1 - .8 * ss(-5.5, -4.9, x))
    return np.maximum(c, tuft)


# ---------- the three schemes: skin colour, then how each feather is marked ----------
def bands(x, period, width, wobble):
    return ss(1 - width, 1 - width + .18, .5 + .5 * np.cos((x + wobble) * 2 * np.pi / period))


def tan(f):
    """The owl's golden cream, also used for the kite's head."""
    return mix(hexc("d9c49a"), hexc("b58c52"), ss(0, .55, f["rel"] + .3 * (f["n1"] - .5)))


def kite(f):
    x, rel, z = f["x"], f["rel"], f["z"]
    c = mix(hexc("a06a42"), hexc("7a4426"), ss(.1, .5, rel + .25 * (f["n1"] - .5)))
    c = mix(c, hexc("4a342b"), .85 * ss(.55, .95, rel + .35 * (f["n1"] - .5)))
    tail = 1 - ss(-3.6, -1.8, x)
    c = mix(c, mix(hexc("b07c50"), hexc("8a3c1d"), ss(.2, .6, rel)), tail)
    c = mix(c, hexc("2b211f"), .85 * bands(x, .62, .34, .12 * f["n1"]) * (1 - ss(-4.6, -3.4, x)) * ss(.05, .45, rel))
    c = mix(c, hexc("d9ac74"), (1 - ss(-6.15, -6.0, x)))
    c = mix(c, hexc("1f1a1b"), (1 - ss(-6.35, -6.2, x)))
    c = mix(c, mix(hexc("bfbdb6"), hexc("8f8d8a"), f["n2"]), ss(2.35, 3.15, x + .5 * (f["n1"] - .5)))
    c = mix(c, tan(f), ss(3.0, 3.5, x + .25 * (f["n1"] - .5)))
    c = mix(c, hexc("332a29"), ss(4.72, 5.0, x + .15 * (f["n2"] - .5)))
    c = mix(c, hexc("5a4a40"), .7 * f["head"] * (1 - ss(.1, .2, np.hypot(f["ex"], f["ez"]))))
    c = mottle(c, f, hexc("3f2a22"), .6)
    leg = mix(hexc("94713c"), hexc("574029"), 1 - ss(.1, .5, z))
    return mix(c, leg, f["leg"])


def mottle(c, f, dark, amount):
    """Breaks up plain skin on the flanks and thighs with soft dark blotches that fade out on the belly."""
    blot = ss(.50, .72, .6 * f["n2"] + .4 * f["n1"] + .12 * f["rel"])
    return mix(c, dark, amount * blot * ss(-.1, .45, f["rel"]) * (1 - f["head"]) * ss(-4.5, -2.5, f["x"]))


def kite_feather(f, r):
    x, rel = f["x"], f["rel"]
    neck = ss(2.35, 3.15, x + .5 * (f["n1"] - .5))
    tail = 1 - ss(-3.4, -1.6, x)
    back = ss(.35, .8, rel) * (1 - .8 * tail)
    base = kite(f)
    base = mix(base, hexc("3a2923"), (.55 + .3 * back) * (1 - neck) * (1 - .75 * tail) * ss(-.05, .3, rel))
    edge = mix(mix(hexc("9c5f38"), hexc("bd9468"), back), hexc("d2d0ca"), neck)
    edge = mix(edge, hexc("e0cda4"), ss(3.0, 3.5, x))
    return base, edge, np.broadcast_to(hexc("2a2220"), base.shape), np.stack([.95 - .2 * neck, .15 + .6 * neck, 0 * x], 1)


def owl_dark(f):
    """How dark the cloak is: 0 on the cream sides, 1 along the spine and crown, with a wide soft blend."""
    line = .66 - .08 * ss(-1.5, -4, f["x"]) + .08 * ss(1.8, 2.8, f["x"])
    return ss(line - .30, line + .24, f["rel"] + .16 * (f["n1"] - .5) + .08 * (f["n2"] - .5))


def owl_blend(cream, night, dark):
    brown = np.broadcast_to(hexc("6f4e33"), cream.shape)
    return mix(mix(cream, brown, ss(0, .55, dark)), night, ss(.40, 1, dark))


def owl_tail(c, f):
    return mix(c, hexc("ddd0b4"), 1 - ss(-6.2, -3.2, f["x"] + .3 * (f["n1"] - .5)))


def owl_face(f):
    """Signed distance to the edge of the face disc; positive is inside the face."""
    return f["ex"] + .22 * (.62 - f["rel"]) + .16 + .05 * (f["n2"] - .5)


UMBER = "3b2b22"      # the dark brown her top feathers read as, for the stripe on the face and the feet


def owl_cheek(f):
    """1 on the crown and cheeks, where the dark feathers meet the face; 0 on the throat, below where they stop."""
    return ss(.46, .80, f["rel"] + .06 * (f["n2"] - .5))


def owl_stripe(f, grow=0):
    """The dark on the face, like a tiger's stripe: broad from the crown down over the eye, which it swallows like
    eyeshadow, then sweeping back down the cheek to a point on the jaw, a little below where the dark feathers stop."""
    down = np.clip(-f["ez"] / 1.0, 0, 1)                           # 0 level with the eye, 1 at the point
    middle = -.06 - .20 * ss(0, 1, down) - .05 * ss(.05, .30, f["ez"])
    half = (.28 - .05 * ss(.08, .30, f["ez"])) * (1 - down) ** 1.5
    ragged = (.10 * (f["n2"] - .5) + .05 * (f["n1"] - .5)) * np.clip(half / .15, 0, 1)
    soft = 1 + 2.2 * down                                          # and a softer edge the nearer the point
    return ss(-.012 * soft, .03 * soft, half + grow * np.clip(half / .10, 0, 1) - abs(f["ex"] - middle) + ragged) * (down < 1) * ss(2.9, 3.2, f["x"])


def owl_stripe_colour(f):
    """Dark brown round the eye, easing into the cloak's medium brown towards the point, so it melts into the jaw."""
    return mix(hexc(UMBER), hexc("6f4e33"), ss(.08, .62, -f["ez"] / 1.0 + .10 * (f["n2"] - .5)))


def owl_faced(f):
    """How much of the face's colour the skin has: a crisp edge under the dark stripe, a long soft one on the throat."""
    loose = 1 - owl_cheek(f)
    return ss(-.02 - .34 * loose, .06 + .80 * loose, owl_face(f) + .30 * loose * (f["n1"] - .5) + .16 * loose * (f["n2"] - .5)) * ss(2.7, 3.0, f["x"])


def owl_skin(f):
    x, rel = f["x"], f["rel"]
    skin = mix(hexc("6b4632"), hexc("402820"), ss(.5, .95, rel))
    skin = mix(skin, hexc("8a6248"), .7 * (1 - ss(.05, .45, abs(f["ex"] - .35))) * ss(.35, .6, rel) * (1 - ss(.7, .9, rel)))
    skin = mix(skin, hexc("2a1a15"), .85 * (1 - ss(.08, .2, np.hypot(f["ex"], f["ez"]))))
    return mix(skin, hexc("a8967c"), .7 * ss(4.72, 5.05, x))


def owl_legs(f):
    """How dark the legs are, in the same steps as the cloak: the back's dark on the feet, brown over the ankles, then tan."""
    return 1 - ss(.30, 1.85, f["z"] + .34 * (f["n1"] - .5) + .16 * (f["n2"] - .5))


def owl(f):
    x, rel, z = f["x"], f["rel"], f["z"]
    c = tan(f)
    d1, _, pick = cells(f["p"] * [.75, 1, 1.15], 7, 40)
    dot = .05 + .15 * pick ** 2                                       # mostly flecks, a few larger spots
    c = mix(c, hexc("4a2f1d"), .75 * (1 - ss(dot, dot + .10, d1 + .10 * (f["n2"] - .5))) * (pick > .35))
    dark = mix(hexc("1b1d27"), hexc("3a2b24"), .6 * ss(.5, .75, f["n2"]))
    d1, _, pick = cells(f["p"], 7.5, 60)
    dark = mix(dark, hexc("cfd3d6"), .85 * (1 - ss(.09, .16, d1)) * (pick > .55))
    c = owl_tail(owl_blend(c, dark, owl_dark(f)), f)
    c = mix(c, owl_skin(f), owl_faced(f))
    c = mix(c, owl_stripe_colour(f), owl_stripe(f))
    shade = mix(hexc(UMBER), hexc("2c211c"), .6 * ss(.45, .75, f["n2"]))
    return mix(c, owl_blend(c, shade, owl_legs(f)), 1 - ss(1.6, 1.95, z))


def owl_feather(f, r):
    dark = np.clip(owl_dark(f) + .22 * (r - .5) * (owl_dark(f) > .02), 0, 1)
    ring = owl_stripe(f, .03)
    cream = mix(hexc("dcc8a0"), hexc("b88e54"), ss(0, .6, f["rel"] + .3 * (f["n1"] - .5)))
    night = mix(hexc("1a1c26"), hexc("3d2d24"), ss(.45, .7, f["n2"]))
    base = mix(owl_tail(owl_blend(cream, night, dark), f), owl_stripe_colour(f), ring)
    faced = owl_faced(f) * (1 - owl_cheek(f))                      # under the throat they take on the jaw's colour
    base = mix(base, owl_skin(f), faced)
    edge = owl_tail(mix(owl_blend(np.broadcast_to(hexc("e6d8b8"), base.shape), np.broadcast_to(hexc("463a32"), base.shape), dark), base, np.maximum(ring, faced)), f)
    mark = mix(hexc("3b2416"), hexc("dcdcd6"), ss(.55, .75, dark))
    pick = (r * 7.31) % 1                                          # separate from the shade, so spots stay scattered
    spot = np.where(dark > .65, .75 * (pick < .16), .8 * (pick < .28) * (1 - ss(.2, .6, dark))) * (1 - ring) * (1 - faced)
    spot = spot * ss(-4.6, -3.0, f["x"])
    end = tail_tuft(f)                                             # tuft: brown shafts so it shows against the pale tail
    base = mix(base, hexc("a98f6a"), .45 * end * r)
    mark = mix(mark, hexc("6a5139"), end)
    return base, edge, mark, np.stack([.45 - .1 * dark, .12 * dark * ss(-4.6, -3.0, f["x"]) + .55 * end, spot], 1)


def eye_patch(f):
    return np.hypot((f["ex"] + .02) / .27, (f["ez"] - .01) / .17) + .12 * (f["n2"] - .5)


def malkoha(f):
    x, rel, z = f["x"], f["rel"], f["z"]
    back = mix(hexc("41695c"), hexc("234f5e"), 1 - ss(-1.2, 1.6, x + .8 * (f["n1"] - .5)))
    c = mix(hexc("8f9a8a"), back, ss(.22, .55, rel + .25 * (f["n1"] - .5)))
    c = mix(c, mix(hexc("3d6f6b"), hexc("123f47"), ss(.1, .55, rel)), 1 - ss(-3.4, -1.8, x))
    c = mix(c, hexc("dadcd4"), 1 - ss(-6.3, -3.5, x + .35 * (f["n1"] - .5)))               # fades to a white tip
    neck = mix(hexc("c4c4b0"), hexc("8d9b8c"), ss(.3, .75, rel))
    c = mix(c, neck, ss(1.9, 3.0, x + .5 * (f["n1"] - .5)))
    beak = mix(hexc("8f9f78"), hexc("5a7566"), ss(.35, .85, rel))
    c = mix(c, beak, f["snout"])
    c = mix(c, hexc("aab592"), .6 * ss(4.7, 5.0, x))
    patch = eye_patch(f)
    c = mix(c, hexc("231518"), f["head"] * (1 - ss(1.02, 1.2, patch)))
    c = mix(c, mix(hexc("96202a"), hexc("6a121c"), f["n2"]), f["head"] * (1 - ss(.86, .98, patch)))
    c = mottle(c, f, hexc("33544f"), .5)
    leg = mix(hexc("637670"), hexc("3a4846"), 1 - ss(.1, .6, z))
    return mix(c, leg, f["leg"])


def malkoha_feather(f, r):
    base = malkoha(f)
    neck = ss(1.9, 3.0, f["x"])
    edge = mix(base, hexc("7d9f92"), np.full(len(base), .38))
    mark = np.broadcast_to(hexc("0f2f33"), base.shape)
    return base, edge, mark, np.stack([.7 + 0 * neck, .45 - .15 * neck, 0 * neck], 1)


SCHEMES = {"kite": (kite, kite_feather, "c9983e"), "owl": (owl, owl_feather, "c9983e"),
           "malkoha": (malkoha, malkoha_feather, "b89a72")}


# ---------- painting ----------
def texel_map(me):
    """For every texel used by the skin: its position and normal on the body."""
    pos, nor = np.zeros((SIZE, SIZE, 3), "f"), np.zeros((SIZE, SIZE, 3), "f")
    kind = np.full((SIZE, SIZE), -1, np.int8)
    uv = np.array([d.uv[:] for d in me.uv_layers.active.data]) * SIZE
    co, no = np.array([v.co[:] for v in me.vertices]), np.array([v.normal[:] for v in me.vertices])
    for p in me.polygons:
        t = uv[p.loop_start:p.loop_start + 3]
        vs = list(p.vertices)
        e1, e2 = t[1] - t[0], t[2] - t[0]
        area = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(area) < 1e-9:
            continue
        lo, hi = np.floor(t.min(0)).astype(int), np.ceil(t.max(0)).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        px, py = x + .5 - t[0, 0], y + .5 - t[0, 1]
        u, v = (px * e2[1] - py * e2[0]) / area, (py * e1[0] - px * e1[1]) / area
        hit = (u >= -.02) & (v >= -.02) & (u + v <= 1.02)
        x, y, u, v = x[hit] % SIZE, y[hit] % SIZE, u[hit][:, None], v[hit][:, None]
        pos[y, x] = co[vs[0]] * (1 - u - v) + co[vs[1]] * u + co[vs[2]] * v
        nor[y, x] = no[vs[0]] * (1 - u - v) + no[vs[1]] * u + no[vs[2]] * v
        kind[y, x] = p.material_index
    return pos, nor, kind


def spread(img, filled, steps=8):
    """Bleeds colour past the edges of each piece so seams do not show."""
    for _ in range(steps):
        total, count = np.zeros_like(img), np.zeros(filled.shape, "f")
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            m = np.roll(filled, d, ax)
            total += np.roll(img, d, ax) * m[..., None]
            count += m
        new = ~filled & (count > 0)
        img[new] = total[new] / count[new][:, None]
        filled = filled | new
    return img


def save_image(name, rgb, colour=True):
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(name, rgb.shape[1], rgb.shape[0], alpha=False)
    img.colorspace_settings.name = "sRGB" if colour else "Non-Color"
    px = np.ones(rgb.shape[:2] + (4,), "f")
    px[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(TEXTURES, name + ".png"), "PNG"
    img.save()
    return img


# ---------- rough feathers ----------
def feather_image():
    """One feather, root at the bottom. Red: pale rim, green: centre streak, blue: spot, alpha: shape."""
    w, h = 128, 256
    v, u = np.meshgrid((np.arange(h) + .5) / h, (np.arange(w) + .5) / w * 2 - 1, indexing="ij")
    along = v - .30 * abs(u)                                       # barbs sweep towards the tip
    strand = np.floor(along * 46).astype(np.int64)
    side = (u > 0).astype(np.int64)
    fray = rnd(strand, side, side * 0, 5)
    shape = .92 * np.sqrt(np.clip(np.minimum(v / .25, 1), 0, 1)) * np.sqrt(np.clip(1 - np.clip((v - .30) / .70, 0, 1) ** 1.7, 0, 1))
    loose = .25 + .75 * ss(.25, .9, v)                             # barbs come apart towards the tip
    alpha = (abs(u) < shape * (1 - loose * .70 * fray)).astype("f")
    split = rnd(strand, side + 2, side * 0, 9) < .22 * loose
    alpha *= ~(split & (abs(u) > .18))
    rim = np.maximum(ss(.55, .85, abs(u) / np.maximum(shape, .01)), ss(.72, .92, v + .10 * abs(u)))
    rim = np.clip(rim * (.7 + .5 * fray), 0, 1)
    streak = 1 - ss(.05, .30, abs(u))
    spot = 1 - ss(.7, 1.0, np.hypot(u / .40, (v - .70) / .10))
    img = bpy.data.images.new("rex_feather_preview", w, h, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(np.stack([rim, streak, spot, alpha], -1).astype("f").ravel())
    img.pack()
    return img


def place_feathers(body, rng, gap=.16, grow=1):
    """Even scatter over the feathered skin: position, normal, flow direction, length."""
    me = body.ob.data
    tri = np.array([p.vertices[:] for p in me.polygons if p.material_index == 0])
    a, b, c = (body.co[tri[:, i]] for i in range(3))
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    n = 150000
    t = rng.choice(len(tri), n, p=area / area.sum())
    w = rng.dirichlet((1, 1, 1), n)
    p = sum(body.co[tri[t, i]] * w[:, i:i + 1] for i in range(3))
    nn = sum(body.no[tri[t, i]] * w[:, i:i + 1] for i in range(3))
    nn /= np.linalg.norm(nn, axis=1)[:, None]
    f = body.fields(p, nn)
    keep = coverage(f) > rng.random(n) ** 2 * .7 + .015
    keep &= nn[:, 0] > -.55 - .45 * (f["x"] > -6)                  # none on the very end of the tail, they stick straight up
    p, nn = p[keep], nn[keep]
    f = body.fields(p, nn)
    x, z, y, rel = f["x"], f["z"], f["y"], f["rel"]
    head, neck, tuft, full = ss(3.0, 3.5, x), ss(1.6, 2.6, x), tail_tuft(f), coverage(f)
    size = .40 - .20 * head + .06 * neck * (1 - head) - .10 * (1 - ss(-3.4, -1.6, x)) * (1 - tuft) + .20 * tuft
    size *= (.16 + .84 * full ** .8) * (.75 + .5 * rng.random(len(p)))
    size *= grow
    # thin out crowded spots
    tree = KDTree(len(p))
    for i, q in enumerate(p):
        tree.insert(q, i)
    tree.balance()
    alive = np.ones(len(p), bool)
    for i in range(len(p)):
        if alive[i]:
            for _, j, _ in tree.find_range(p[i], gap * size[i]):
                if j > i:
                    alive[j] = False
    hang = .25 + .75 * (1 - ss(.35, .9, rel))                       # the lower fringe hangs down
    flow = np.stack([-np.ones(len(p)), 0 * x, -hang * (1 - tuft) + .06 * tuft], 1)
    flow += rng.normal(0, .20, flow.shape) * (1 - .3 * tuft)[:, None]
    lift = (.20 + .12 * neck + .14 * rng.random(len(p))) * (.35 + .65 * full) + .10 * tuft * full
    return p[alive], nn[alive], flow[alive], size[alive], lift[alive]


def feather_mesh(body, placed):
    p, n, flow, size, lift = placed
    d = flow - n * (flow * n).sum(1)[:, None]
    d /= np.linalg.norm(d, axis=1)[:, None]
    s = np.cross(n, d)
    rows, cols = 4, 3
    vs, uv = [], []
    for r in range(rows):
        v = r / (rows - 1)
        for c in range(cols):
            u = c - 1
            up = lift * (v - .45 * v * v) * size - .03 * abs(u) * size * (1 + v) + .006
            vs.append(p + d * (v * size)[:, None] + s * (u * .115 * size)[:, None] + n * up[:, None])
            uv.append(((u + 1) / 2, v))
    k = len(p)
    co = np.stack(vs, 1).reshape(-1, 3)
    quad = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c) for r in range(rows - 1) for c in range(cols - 1)]
    faces = (np.array(quad)[None] + (np.arange(k) * rows * cols)[:, None, None]).reshape(-1, 4)
    me = bpy.data.meshes.new("rex_preview_feathers")
    me.from_pydata(co.tolist(), [], faces.tolist())
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.array(uv)[faces.ravel() % (rows * cols)].ravel())
    me.shade_smooth()
    return me, rows * cols


def set_attr(me, name, values, per):
    a = me.attributes.get(name) or me.attributes.new(name, "FLOAT_VECTOR", "POINT")
    a.data.foreach_set("vector", np.repeat(values, per, 0).astype("f").ravel())


def feather_material(img):
    m = bpy.data.materials.new("rex_preview_feather")
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = .75
    tex = N.new("ShaderNodeTexImage")
    tex.image = img
    masks, amount = N.new("ShaderNodeSeparateColor"), N.new("ShaderNodeSeparateXYZ")
    L.new(tex.outputs["Color"], masks.inputs[0])
    attr = {}
    for a in ("base", "edge", "mark", "amount"):
        attr[a] = N.new("ShaderNodeAttribute")
        attr[a].attribute_name = a
    L.new(attr["amount"].outputs["Vector"], amount.inputs[0])
    prev = attr["base"].outputs["Vector"]
    for mask, amt, colour in ((0, 0, "edge"), (1, 1, "mark"), (2, 2, "mark")):
        mul = N.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        L.new(masks.outputs[mask], mul.inputs[0])
        L.new(amount.outputs[amt], mul.inputs[1])
        mx = N.new("ShaderNodeMix")
        mx.data_type = "VECTOR"
        fac = next(i for i in mx.inputs if i.identifier == "Factor_Float")
        va, vb = (next(i for i in mx.inputs if i.identifier == k) for k in ("A_Vector", "B_Vector"))
        L.new(mul.outputs[0], fac)
        L.new(prev, va)
        L.new(attr[colour].outputs["Vector"], vb)
        prev = next(o for o in mx.outputs if o.identifier == "Result_Vector")
    L.new(prev, shader.inputs["Base Color"])
    L.new(tex.outputs["Alpha"], shader.inputs["Alpha"])
    return m


# ---------- scene ----------
def skin_material(scene, scales):
    m = scene.objects["rex_game_body"].data.materials[0]
    N, L = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    normal = next(n for n in N if n.type == "NORMAL_MAP")
    tex, high, bump = N.new("ShaderNodeTexImage"), N.new("ShaderNodeTexImage"), N.new("ShaderNodeBump")
    high.image = scales
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = .45, .012
    L.new(high.outputs["Color"], bump.inputs["Height"])
    L.new(normal.outputs["Normal"], bump.inputs["Normal"])
    L.new(bump.outputs["Normal"], shader.inputs["Normal"])
    L.new(tex.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = .62
    return tex


def studio(scene, samples):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens, cam.data.sensor_width = 50, 72
    scene.collection.objects.link(cam)
    scene.camera = cam
    for power, d, angle, col in ((3.6, (1, 1.3, 1.7), .15, (1, .95, .87)), (1.1, (1, -1.2, .6), .9, (.8, .9, 1))):
        l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        l.data.energy, l.data.angle, l.data.color = power, angle, col
        l.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
        scene.collection.objects.link(l)
    me = bpy.data.meshes.new("ground")
    me.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.materials.new("ground")
    g.use_nodes = True
    s = next(n for n in g.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    s.inputs["Base Color"].default_value, s.inputs["Roughness"].default_value = (.22, .21, .19, 1), 1
    me.materials.append(g)
    scene.collection.objects.link(bpy.data.objects.new("ground", me))
    w = bpy.data.worlds.new("studio")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.30, .33, .37, 1)
    scene.world = w
    r = scene.render
    r.engine, r.threads_mode, r.threads = "CYCLES", "FIXED", 3
    r.resolution_x, r.resolution_y, r.resolution_percentage = WIDTH, round(WIDTH * .5636), 100
    r.image_settings.file_format = "PNG"
    scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = "CPU", samples, True
    scene.cycles.transparent_max_bounces, scene.cycles.max_bounces = 16, 3
    scene.view_settings.view_transform = "Standard"
    return cam


def pupils(scene, body):
    """Dark pupil on both eyes, facing out and a little forward."""
    m = scene.objects["rex_game_eyes"].data.materials[0]
    N, L = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    v = np.array([q.co[:] for q in scene.objects["rex_game_eyes"].data.vertices])
    v = v[v[:, 1] > 0] - body.eye
    look = np.array([.45, 1, .05]) / np.linalg.norm([.45, 1, .05])
    radius = (v @ look).max()
    spot = body.eye + look * radius
    where, flip, dist, less = (N.new("ShaderNode" + k) for k in ("NewGeometry", "VectorMath", "VectorMath", "Math"))
    flip.operation, dist.operation, less.operation = "ABSOLUTE", "DISTANCE", "GREATER_THAN"
    dist.inputs[1].default_value, less.inputs[1].default_value = spot, radius * .5
    L.new(where.outputs["Position"], flip.inputs[0])
    L.new(flip.outputs[0], dist.inputs[0])
    L.new(dist.outputs["Value"], less.inputs[0])
    iris = N.new("ShaderNodeMix")
    iris.data_type, iris.name = "RGBA", "iris"
    a, b, f = (next(i for i in iris.inputs if i.identifier == k) for k in ("A_Color", "B_Color", "Factor_Float"))
    a.default_value = (.004, .003, .003, 1)
    L.new(less.outputs[0], f)
    L.new(next(o for o in iris.outputs if o.identifier == "Result_Color"), shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = .12
    return b


def main(out, schemes, views, samples):
    clock = time.time()
    say = lambda *a: print("DONE", *a, round(time.time() - clock, 1), flush=True)
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    scene.frame_set(1)
    body = Body(scene)
    pos, nor, kind = texel_map(body.ob.data)
    on = kind == 0
    p, n = pos[on].astype(float), nor[on].astype(float)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    f = body.fields(p, n)
    # pebbly scales: finer on the head and hands, larger on the legs and tail
    d1, d2, pick = cells(p, 26, 80)
    e1, e2, _ = cells(p, 13, 90)
    big = np.clip(f["leg"] + (1 - ss(-3.8, -2.6, f["x"])), 0, 1)
    height = (1 - big) * ss(0, .35, d2 - d1) + big * ss(0, .30, e2 - e1)
    grey = np.full((SIZE, SIZE, 3), .5, "f")
    grey[on] = height[:, None]
    scales = save_image("rex_scales", spread(grey, on), False)
    shade = (.80 + .22 * height + .10 * (pick - .5) + .22 * (f["n2"] - .5))[:, None]
    under = coverage(f)
    say("skin map")
    placed = place_feathers(body, np.random.default_rng(7))
    me, per = feather_mesh(body, placed)
    me.materials.append(feather_material(feather_image()))
    coat = bpy.data.objects.new("rex_preview_feathers", me)
    scene.collection.objects.link(coat)
    ff, r = body.fields(placed[0], placed[1]), np.random.default_rng(11).random(len(placed[0]))
    say("feathers", len(placed[0]))
    tex, cam = skin_material(scene, scales), studio(scene, samples)
    iris_socket = pupils(scene, body)
    for name in schemes:
        skin, plume, iris = SCHEMES[name]
        rgb = np.zeros((SIZE, SIZE, 3), "f")
        rgb[on] = to_srgb(np.clip(skin(f) * shade * (1 - .35 * under)[:, None], 0, 1))
        mouth = kind == 1
        rgb[mouth] = to_srgb(hexc("9c4a48"))
        tex.image = save_image("rex_colour_" + name, spread(rgb, kind >= 0))
        base, edge, mark, amount = plume(ff, r)
        vary = (.82 + .36 * r)[:, None]
        soft = ss(.0, .55, coverage(ff))[:, None]
        base = base * soft + skin(ff) * .90 * (1 - soft)
        edge = edge * soft + base * (1 - soft)
        vary, amount = 1 + (vary - 1) * (.35 + .65 * soft), amount * (.15 + .85 * soft)
        for key, val in (("base", base * vary), ("edge", edge * vary), ("mark", mark), ("amount", amount)):
            set_attr(me, key, val, per)
        iris_socket.default_value = (*hexc(iris), 1)
        for v in views:
            d, dist, loc = VIEWS[v]
            d = Vector(d).normalized()
            cam.location, cam.rotation_euler = Vector(loc) + d * dist, d.to_track_quat("Z", "Y").to_euler()
            scene.render.filepath = os.path.join(out, f"{name}_{v}.png")
            bpy.ops.render.render(write_still=True)
            say(name, v)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], (a[1] if len(a) > 1 else "kite,owl,malkoha").split(","), (a[2] if len(a) > 2 else "hero").split(","),
         int(a[3]) if len(a) > 3 else 24)
