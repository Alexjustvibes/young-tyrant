"""Sculpts the tyrannosaur nest: an earth mound with a bowl in the top, bedded with dead leaves and twigs.

blender -b -P blender/scripts/build_nest_textures.py -- godot/assets/nest [preview folder]
Seen from above, HALF metres each way from the middle; the first row is -z. godot/scripts/nest.gd builds the model from them.
  height.png  height in metres, 16 bits over R and G: (h + 1.4) / 2
  colour.png, normal.png  the earth and its bedding
  litter.png  cut-outs: a dried frond (top half) and four dead leaves (bottom half)
"""
import math
import os
import random
import sys

import bpy
import numpy as np

N, HALF = 2048, 3.4
FLOOR, CREST = 1.28, 1.90            # radius of the flat floor, and of the top of the rim
rng = random.Random(8)
rs = np.random.RandomState(8)
ax = (np.arange(N) + .5) / N * 2 * HALF - HALF
X, Z = np.meshgrid(ax.astype("f"), ax.astype("f"))
fx = np.fft.rfftfreq(N, 2 * HALF / N)[None]
fy = np.fft.fftfreq(N, 2 * HALF / N)[:, None]
F2 = fx ** 2 + fy ** 2


def noise(size):
    """Smooth random lumps about this many metres across, average 0, spread 1."""
    s = size * .3
    a = np.fft.irfft2(np.fft.rfft2(rs.randn(N, N)) * np.exp(-2 * (math.pi * s) ** 2 * F2), s=(N, N))
    return (a / a.std()).astype("f")


def blur(a, metres):
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (math.pi * metres) ** 2 * F2), s=(N, N)).astype("f")


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ring(waves):
    a = np.arctan2(Z, X)
    return sum(k * np.sin(n * a + p) for n, k, p in waves)


def earth():
    big, mid = noise(.75), noise(.30)
    r = np.hypot(X, Z) + .035 * big
    crest = CREST + ring([(2, .05, 1.0), (3, .05, 2.2), (5, .03, .4)])
    top = .32 + ring([(2, .025, .3), (3, .030, 4.0), (7, .015, 1.0)]) + .022 * mid
    h = .03 + (top - .03) * smooth(0, 1, (r - FLOOR) / (crest - FLOOR))
    # the outside: a rounded shoulder, then slopes cut by rain into ribs and gullies
    d = np.maximum(r - crest - .10, 0)
    a = np.arctan2(Z, X) + .045 * big + .015 * mid
    rib = np.abs(np.sin(a * 6.5 + 1.0)) ** .8 * .6 + np.abs(np.sin(a * 11 + 2.0)) ** .8 * .4
    h -= 1.05 * d ** 1.25 + (1 - rib) * .26 * smooth(.02, .75, d)
    rough = .25 + .75 * smooth(FLOOR, CREST, r)
    h += rough * (.016 * mid + .010 * noise(.13) + .0055 * noise(.06) + .0028 * noise(.025) + .0016 * noise(.010))
    return h, r, crest


def stamp(h, col, x, z, a, length, wide, thick, tone, curl, twig):
    """Lays one dead leaf or twig on whatever is already there."""
    pad = length * .6 + .01
    i0, i1, j0, j1 = (int(np.clip((v + HALF) / (2 * HALF) * N, 0, N)) for v in (z - pad, z + pad, x - pad, x + pad))
    if i1 - i0 < 2 or j1 - j0 < 2:
        return
    w = slice(i0, i1), slice(j0, j1)
    dx, dz = X[w] - x, Z[w] - z
    u = (dx * math.cos(a) + dz * math.sin(a)) / (length * .5)
    v = (-dx * math.sin(a) + dz * math.cos(a) + curl * length * (u * u - .3)) / wide
    lim = np.ones_like(u) * .9 if twig else np.clip(1 - np.abs(u) ** 1.7, 0, 1) ** .75
    inside = (np.abs(v) < lim) & (np.abs(u) < 1)
    if not inside.any():
        return
    base = np.median(h[w][inside])
    if twig:
        up = thick * np.sqrt(np.clip(1 - v * v, 0, 1))
        shade = .82 + .3 * np.clip(1 - np.abs(v), 0, 1)
    else:
        up = thick * (.35 + .65 * np.abs(v))                # leaves dry cupped, with a midrib
        shade = np.where(np.abs(v) < .10, 1.28, .84 + .26 * np.abs(v)) * (1 + .10 * np.sin(u * 22 + np.abs(v) * 9))
    k = np.where(inside, 1.0, 0.0)[..., None]
    h[w] = np.where(inside, .45 * h[w] + .55 * base + up, h[w])
    col[w] = col[w] * (1 - k) + k * np.array(tone, "f") * shade[..., None]


LEAF = [(.36, .235, .150), (.44, .300, .185), (.30, .190, .125), (.52, .385, .235), (.40, .255, .150), (.47, .350, .230), (.25, .165, .115)]
TWIG = [(.27, .205, .155), (.35, .275, .205), (.21, .155, .120), (.43, .350, .260)]


def bedding(h, col, r, crest):
    patch = noise(.35)
    at = lambda q, x, z: q[int(np.clip((z + HALF) / (2 * HALF) * N, 0, N - 1)), int(np.clip((x + HALF) / (2 * HALF) * N, 0, N - 1))]
    n = 0
    for i in range(15000):
        a, d = rng.random() * math.tau, 2.75 * math.sqrt(rng.random())
        x, z = math.cos(a) * d, math.sin(a) * d
        out = d - at(crest, x, z)                           # thick in the bowl, thinning over the rim in patches
        keep = 1.0 if out < -.30 else 1.0 - (out + .30) / .34 + .34 * at(patch, x, z)
        if rng.random() > keep:
            continue
        n += 1
        f = rng.uniform(.75, 1.15)
        if rng.random() < .36:
            t = rng.choice(TWIG)
            stamp(h, col, x, z, rng.random() * math.tau, rng.uniform(.08, .30), rng.uniform(.0028, .0065), rng.uniform(.004, .008), [c * f for c in t], rng.uniform(-.12, .12), True)
        else:
            t = rng.choice(LEAF)
            stamp(h, col, x, z, rng.random() * math.tau, rng.uniform(.05, .13), rng.uniform(.011, .024), rng.uniform(.003, .008), [c * f for c in t], rng.uniform(-.2, .2), False)
    print("bedding", n, flush=True)


def line(rgba, a, b, w0, w1, tone, S=(512, 1024)):
    """One tapering stroke in a cut-out, x and y in pixels."""
    pad = max(w0, w1) + 2
    j0, j1 = int(max(0, min(a[0], b[0]) - pad)), int(min(S[1], max(a[0], b[0]) + pad))
    i0, i1 = int(max(0, min(a[1], b[1]) - pad)), int(min(S[0], max(a[1], b[1]) + pad))
    if j1 <= j0 or i1 <= i0:
        return
    x, y = np.meshgrid(np.arange(j0, j1) + .5, np.arange(i0, i1) + .5)
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = np.clip(((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy), 0, 1)
    d = np.hypot(x - a[0] - t * dx, y - a[1] - t * dy)
    r = w0 + (w1 - w0) * t
    k = np.clip(r - d + .5, 0, 1)
    shade = (.80 + .30 * np.clip(1 - d / np.maximum(r, .1), 0, 1))[..., None] * np.array(tone)
    p = rgba[i0:i1, j0:j1]
    p[..., :3] = np.where(k[..., None] > 0, p[..., :3] * (1 - k[..., None]) + shade * k[..., None], p[..., :3])
    p[..., 3] = np.maximum(p[..., 3], k)


def litter():
    a = np.zeros((512, 1024, 4), "f")
    a[:256, :, :3], a[256:, :, :3] = (.50, .39, .21), (.38, .26, .16)
    # a cycad frond, dried to straw: stiff narrow leaflets, some missing
    for side in (-1, 1):
        for i in range(74):
            if rng.random() < .10:
                continue
            u = i / 74
            x = 60 + u * 900
            long = 112 * math.sin(math.pi * min(1, .16 + u * .86)) ** .7 * rng.uniform(.80, 1.05)
            lean = .55 + .75 * u + rng.uniform(-.10, .10)
            f = rng.uniform(.72, 1.18)
            tone = [c * f for c in rng.choice([(.60, .47, .24), (.52, .39, .20), (.66, .54, .30), (.43, .30, .16)])]
            tip = (x + math.sin(lean) * long, 128 + side * math.cos(lean) * long)
            m = ((x + tip[0]) / 2 + 3, (128 + tip[1]) / 2)
            line(a, (x, 128), m, 3.4, 4.0, tone)
            line(a, m, tip, 4.0, .6, tone)
    line(a, (4, 128), (1010, 128), 6.5, 1.6, (.46, .33, .18))
    for k in range(4):                                      # leaves
        cx, wide = 128 + k * 256, (44, 58, 36, 50)[k]
        y, x = np.mgrid[256:512, k * 256:(k + 1) * 256].astype("f")
        u = (x - cx) / 118
        v = (y - 384 - 14 * np.sin(u * 2.2 + k)) / wide
        lim = np.clip(1 - np.abs(u + .12) ** 2.1, 0, 1) ** .8 * (1 + .10 * np.sin(u * 31 + k) * (k % 2))
        ins = np.clip((lim - np.abs(v)) * wide * .8, 0, 1)
        rib = np.exp(-(np.abs(v) * 22) ** 2) + .55 * np.exp(-(np.sin((u * 1.0 - np.abs(v) * .32) * 26) * 4.0) ** 2) * (np.abs(v) < lim)
        tone = np.array(LEAF[(k * 2 + 1) % 7])
        p = a[256:512, k * 256:(k + 1) * 256]
        p[..., :3] = tone * (.86 + .30 * rib + .16 * np.sin(u * 9 + v * 5 + k))[..., None]
        p[..., 3] = ins
        line(a, (cx - 126, 384 + 14 * math.sin(-1.07 * 2.2 + k)), (cx - 96, 384 + 14 * math.sin(-.81 * 2.2 + k)), 2.2, 2.4, tone * .9)
    return np.clip(a, 0, 1)


def write(path, a):
    img = bpy.data.images.new("out", a.shape[1], a.shape[0], alpha=bool(a[..., 3].min() < 1))
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(np.ascontiguousarray(a[::-1], "f").ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    print("DONE", os.path.basename(path), os.path.getsize(path) // 1024, "KB", flush=True)


def solid(rgb):
    return np.dstack([rgb, np.ones(rgb.shape[:2], "f")])


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    out = os.path.abspath(args[0])
    os.makedirs(out, exist_ok=True)
    h, r, crest = earth()
    # dry clay: pale where it stands proud and crumbles, dark in the gullies
    hollow = h - blur(h, .10)
    k = np.clip(.55 + hollow * 5 + .10 * noise(.5) + .07 * noise(.05), 0, 1)[..., None]
    col = np.array((.385, .295, .210), "f") * (1 - k) + np.array((.590, .475, .350), "f") * k
    col *= (1 + .055 * noise(.012) + .04 * noise(.03))[..., None]
    col *= (1 - .30 * smooth(.10, -.35, r - crest))[..., None]          # damp and trodden inside
    bedding(h, col, r, crest)
    soft = blur(h, .035)
    col *= np.clip(1 + (h - soft) * 26, .55, 1.18)[..., None]           # shade between the leaves
    low = blur(h, .030)
    step = 2 * HALF / N
    gz, gx = np.gradient(h - low, step)
    nz = 1 / np.sqrt(1 + gx * gx + gz * gz)
    n = np.dstack([-gx * nz, gz * nz, nz]) * .5 + .5
    q = np.clip((low[2::4, 2::4] + 1.4) / 2, 0, 1) * 65535
    write(os.path.join(out, "height.png"), solid(np.dstack([np.floor(q / 256) / 255, np.floor(q % 256) / 255, np.zeros_like(q)]).astype("f")))
    write(os.path.join(out, "colour.png"), solid(np.clip(col, 0, 1)))
    write(os.path.join(out, "normal.png"), solid(np.clip(n, 0, 1)))
    write(os.path.join(out, "litter.png"), litter())
    if len(args) > 1:
        lit = np.clip((n * 2 - 1) @ np.array((-.45, .45, .77)), 0, 1)[..., None] * 1.25
        gz, gx = np.gradient(low, step)
        side = np.clip((1 + gx * .5 + gz * .5) / np.sqrt(1 + gx * gx + gz * gz), .15, 1.6)[..., None]
        c = litter()
        c = c[..., :3] * c[..., 3:] + .15 * (1 - c[..., 3:])
        pic = np.clip(col * lit * side, 0, 1)
        write(os.path.join(os.path.abspath(args[1]), "nest_preview.png"), solid(np.concatenate([pic[::2, ::2], np.concatenate([c, pic[768:1280, 512:1536]], 0)], 1).astype("f")))
