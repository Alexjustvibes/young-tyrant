"""Step 1 of the semi-realistic feathered rex: the anatomy blockout.

Builds into its own scene ("rex_anatomy") and only ever replaces that scene, so it can be run inside
an open rex.blend without touching the old model, its rig or its animations.

Same conventions as build_rex.py: 1 unit = 1 m, +X forward, Z up, feet on z = 0 between the hips.
The body is overlapping lofts fused by a voxel remesh, relaxed where the masses meet, then sculpted
by the brush tables below (muscles, skull openings). Change the tables and rerun to change the shape.
Head, jaw, cheeks and neck are one continuous skin: they are fused with the mouth slightly open, given
jaw weights, then closed. Rotate "anat_jaw_pivot" about Y to open the mouth (frame 1 shut, 20 open).
Tongue, eyes, teeth and claws are separate objects.
"""
import bpy
import bmesh
import math
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SCENE = "rex_anatomy"
TAG = "rex_anatomy_part"
VOXEL = 0.028

# ---------------------------------------------------------------- proportions (metres)
# Joints for the new body. The skeleton is refitted to these in step 4.
JOINTS = {
    "hip": (0.0, 0.62, 3.10), "knee": (0.60, 0.84, 1.50), "ankle": (-0.19, 0.755, 0.80),
    "ball": (0.05, 0.76, 0.16), "shoulder": (2.08, 0.84, 2.70), "elbow": (1.74, 0.99, 2.32),
    "wrist": (2.02, 0.95, 2.07), "jaw_hinge": (3.30, 0.42, 3.66),
}

# The profile follows the side drawover; the tail is shortened so the whole animal is 12 m long.
TRUNK = [  # x, underside, top, half width
    (-6.99, 2.88, 2.97, .042), (-6.85, 2.865, 3.02, .075), (-6.50, 2.855, 3.10, .12), (-6.00, 2.85, 3.23, .16),
    (-5.20, 2.80, 3.43, .24), (-4.40, 2.71, 3.62, .34), (-3.50, 2.55, 3.77, .45),
    (-2.70, 2.35, 3.85, .55), (-1.85, 2.11, 3.93, .67), (-1.00, 1.86, 4.02, .82), (-0.30, 1.62, 4.09, 1.00),
    (0.30, 1.60, 4.12, 1.07), (0.95, 1.66, 4.10, 1.12), (1.40, 1.75, 4.08, 1.10), (1.80, 1.87, 4.09, 1.03),
    (2.17, 2.00, 4.14, .86), (2.55, 2.19, 4.31, .72), (2.90, 2.47, 4.57, .63), (3.20, 2.76, 4.69, .55),
    (3.42, 3.00, 4.67, .50), (3.62, 3.20, 4.58, .44),
]
SKULL = [  # x, lip line, top, half width: wide at the cheeks, narrow snout, so the eyes look forward
    (2.95, 3.55, 4.50, .44), (3.25, 3.52, 4.65, .57), (3.60, 3.56, 4.60, .605), (3.85, 3.60, 4.52, .56),
    (4.05, 3.59, 4.40, .48), (4.25, 3.45, 4.25, .425), (4.45, 3.28, 4.14, .40), (4.68, 3.22, 4.03, .375),
    (4.90, 3.27, 3.90, .32), (5.03, 3.33, 3.79, .24), (5.11, 3.39, 3.68, .13),
]
JAW = [
    (3.12, 3.36, 3.64, .45), (3.25, 3.14, 3.70, .585), (3.48, 3.04, 3.72, .655), (3.66, 3.02, 3.72, .64),
    (3.85, 3.04, 3.71, .57), (4.05, 3.10, 3.67, .465), (4.25, 3.10, 3.57, .385), (4.45, 3.08, 3.40, .325),
    (4.68, 3.08, 3.34, .288), (4.88, 3.09, 3.35, .228), (4.98, 3.17, 3.36, .16), (5.04, 3.27, 3.37, .07),
]
PALATE = [  # the space carved out of the skull and throat
    (3.02, 3.38, 3.62, .10), (3.30, 3.28, 3.84, .26), (3.62, 3.30, 3.92, .37), (3.90, 3.38, 3.93, .35),
    (4.10, 3.42, 3.88, .325), (4.30, 3.29, 3.76, .285), (4.50, 3.16, 3.64, .262), (4.70, 3.12, 3.58, .238),
    (4.86, 3.16, 3.54, .18), (4.96, 3.22, 3.50, .09),
]
JAW_TROUGH = [  # the space carved out of the lower jaw
    (3.30, 3.46, 3.80, .28), (3.60, 3.34, 3.86, .40), (3.90, 3.29, 3.84, .375), (4.10, 3.26, 3.80, .315),
    (4.30, 3.235, 3.70, .262), (4.50, 3.21, 3.53, .212), (4.70, 3.205, 3.47, .175), (4.86, 3.215, 3.47, .12),
    (4.94, 3.25, 3.45, .055),
]
TONGUE = [  # x, height, half width, half thickness
    (3.52, 3.42, .11, .05), (3.76, 3.43, .185, .08), (4.10, 3.375, .19, .075), (4.45, 3.315, .14, .058),
    (4.66, 3.315, .095, .04), (4.76, 3.33, .045, .02),
]
GAPE = .62  # widest opening, radians (about 35 degrees)
BIND = .30  # how far open the mouth is while the skin is fused, so the lips stay apart
THIGH = [  # x, y, z, sideways radius, fore-aft radius: a big oval on the hip, narrowing to a low knee
    (-.05, .42, 3.62, .30, .45), (-.02, .60, 3.25, .46, .90), (-.03, .73, 2.75, .515, 1.04),
    (.20, .81, 2.30, .44, .80), (.42, .82, 1.85, .345, .50), (.48, .80, 1.48, .30, .38), (.48, .78, 1.25, .22, .28),
]
SHIN = [
    (.44, .81, 1.68, .34, .38), (.28, .815, 1.40, .30, .42), (.04, .79, 1.13, .235, .30),
    (-.15, .80, .89, .215, .24), (-.20, .795, .78, .20, .23), (-.14, .755, .58, .16, .20),
    (-.04, .75, .39, .155, .20), (.05, .76, .20, .21, .23), (.08, .76, .17, .185, .19),
]
ARM = [
    (2.12, .72, 2.80, .20, .24), (2.06, .86, 2.66, .18, .21), (1.86, .96, 2.46, .13, .15),
    (1.74, .99, 2.32, .115, .125), (1.87, .98, 2.20, .10, .11), (2.02, .95, 2.07, .08, .085),
]
TEETH = [  # one list for both rows, front to back: root radius, height. Evenly spaced along each jaw.
    (.030, .115), (.034, .135), (.037, .150), (.038, .158), (.038, .158), (.037, .150),
    (.035, .138), (.033, .124), (.030, .108), (.027, .092), (.024, .076), (.021, .062),
]
UPPER_LENGTH = .56  # the top teeth are this much of the bottom ones, so their tips stay above the chin
FINGERS = [  # x, y, z, radius along each of the two fingers
    ((1.97, .93, 2.13, .075), (2.05, .895, 2.02, .064), (2.10, .885, 1.93, .058), (2.09, .885, 1.86, .056)),
    ((1.95, .97, 2.12, .075), (2.01, 1.015, 2.01, .064), (2.05, 1.03, 1.92, .058), (2.04, 1.03, 1.85, .056)),
]
DEWCLAW = ((-.05, .70, .50, .10), (-.14, .615, .40, .085), (-.19, .575, .32, .072), (-.205, .56, .25, .068))
TOES = ((-.26, .66), (.17, .84), (.62, .66))  # angle outwards (the feet are not parallel), length

# ---------------------------------------------------------------- sculpting, in side view
# (points as x, z), width, amount. Positive swells a muscle or a bony ridge, negative cuts a groove.
BRUSHES = [
    # neck: nape mass, long strap muscle, the hollow above it, the edge of the throat
    (((3.25, 4.46), (2.75, 4.24), (2.10, 3.95)), .20, .04),
    (((3.25, 4.10), (2.70, 3.72), (2.25, 3.30), (2.00, 2.90)), .17, .07),
    (((3.25, 4.34), (2.70, 4.04), (2.05, 3.66), (1.60, 3.50)), .11, -.045),
    (((3.12, 3.66), (2.98, 3.42), (2.80, 3.09), (2.65, 2.81), (2.48, 2.51), (2.40, 2.34)), .11, -.04),
    # skin folds across the throat
    (((2.50, 3.36), (2.68, 3.12), (2.88, 2.93), (3.12, 2.80)), .08, -.02),
    (((2.48, 3.05), (2.66, 2.89), (2.95, 2.71)), .08, -.02), (((2.52, 2.74), (2.66, 2.64), (2.84, 2.50)), .08, -.016),
    # shoulder blade, shoulder, chest, hollow behind the shoulder
    (((2.20, 2.85), (1.70, 3.28), (1.05, 3.72)), .19, .055), (((2.08, 2.82),), .26, .045),
    (((1.58, 2.10), (1.46, 2.75), (1.26, 3.20), (1.00, 3.55)), .13, -.035),
    # edge of the back muscles
    (((2.60, 4.04), (1.00, 3.80), (-1.20, 3.74), (-3.00, 3.54), (-5.00, 3.28)), .12, -.03),
    # thigh: front and rear edges of the oval, the drawn crease, a band on each side, the hamstring crease
    (((.42, 3.95), (.90, 3.40), (1.06, 2.75), (1.04, 2.10), (.88, 1.50)), .14, -.045),
    (((.20, 4.02), (-.55, 3.74), (-1.02, 3.28), (-1.19, 2.70), (-.80, 2.36), (-.25, 1.95)), .15, -.035),
    (((.02, 3.20), (.17, 2.88), (.35, 2.60), (.57, 2.17), (.71, 1.78), (.76, 1.52)), .12, -.028),
    (((.50, 3.55), (.74, 2.85), (.86, 2.15), (.76, 1.55)), .22, .06),
    (((-.50, 3.50), (-.52, 2.88), (-.05, 2.32), (.38, 1.70)), .28, .07),
    (((-.92, 2.74), (-.71, 2.56), (-.40, 2.33), (-.03, 2.06), (.12, 1.90)), .10, -.014),
    # the big tail muscle that pulls the thigh back, and the hollow over it
    (((-5.60, 2.98), (-3.40, 2.90), (-1.90, 2.72), (-.60, 2.56)), .28, .05),
    (((-5.60, 3.16), (-3.60, 3.24), (-2.10, 3.32), (-.70, 3.38)), .12, -.03),
    # knee, calf, shin crease, ankle bone
    (((.78, 1.48),), .14, .015), (((.16, 1.70), (.00, 1.32), (-.20, 1.02), (-.30, .80)), .15, .05),
    (((.48, 1.80), (.52, 1.55), (.39, 1.36), (.16, 1.19), (-.03, .97), (-.08, .85)), .10, -.02),
    (((-.20, .86),), .085, .055),
]
FRONT_BRUSHES = [  # the same idea seen from the front (points as y, z), on forward-facing skin of the legs
    (((.87, 1.78), (.86, 1.45), (.83, 1.15), (.82, .78)), .095, .042),         # muscle down the front of the shin
    (((.62, 1.74), (.62, 1.45), (.65, 1.18), (.68, .84)), .080, .034),         # inner shin muscle
    (((1.08, 1.82), (1.05, 1.50), (.98, 1.24), (.94, .92)), .080, .034),       # outer shin muscle
    (((.73, 1.62), (.735, 1.35), (.75, 1.12), (.77, .86)), .050, -.012),       # soft hollows between them
    (((1.00, 1.70), (.965, 1.40), (.91, 1.15), (.88, .88)), .050, -.012),
]
SKULL_BRUSHES = [
    (((3.78, 4.20),), .095, -.075),                                             # eye socket
    (((3.45, 4.50), (3.70, 4.50), (3.93, 4.46), (4.08, 4.34)), .07, .05),       # brow
    (((4.12, 4.10), (3.98, 4.27), (3.82, 4.33), (3.60, 4.21)), .045, .065),      # upper lid, slanting back
    (((3.88, 4.50), (3.70, 4.44), (3.54, 4.37), (3.35, 4.18), (3.26, 4.04)), .065, .055),  # ridge to the back
    (((4.06, 4.10), (3.93, 4.05), (3.78, 4.00), (3.64, 3.98)), .04, -.03),      # crease under the eye
    (((3.52, 4.10),), .15, -.055),                                              # opening behind the eye
    (((4.28, 3.68), (4.05, 3.70), (3.76, 3.70), (3.43, 3.76), (3.15, 3.82)), .095, .085),  # cheekbone
    (((4.63, 3.80), (4.48, 3.87), (4.25, 3.98), (4.06, 4.06), (3.95, 4.10)), .06, -.085), # slot before the eye
    (((4.36, 3.79),), .10, -.03),                                               # shallow cheek under it
    (((4.60, 3.96), (4.60, 3.77), (4.47, 3.69), (4.28, 3.66), (4.00, 3.71)), .045, .035),  # rim round that hollow
    (((4.02, 4.32), (4.35, 4.14), (4.70, 3.97), (5.05, 3.80)), .06, .03),       # nasal ridge
    (((4.90, 3.79), (4.95, 3.66), (5.00, 3.54)), .036, -.07),                  # slanted nostril
    (((3.16, 4.02),), .05, -.045),                                              # ear
    (((5.08, 3.38), (4.80, 3.32), (4.45, 3.38), (4.20, 3.56), (3.98, 3.68)), .045, .03),   # lip
]
LIP_FOLD = [(((3.76, 3.615), (3.62, 3.61), (3.48, 3.60), (3.34, 3.60)), .05, -.014)]  # soft crease behind the mouth corner
JAW_BRUSHES = [
    (((3.25, 3.20), (3.66, 3.10), (4.05, 3.20), (4.85, 3.20)), .08, .025),
    (((3.85, 3.46), (4.15, 3.36), (4.40, 3.26), (4.70, 3.22)), .08, -.02), (((3.50, 3.36),), .16, .035),
]


# ---------------------------------------------------------------- mesh helpers
def catmull(rows, per=5):
    out = []
    for i in range(len(rows) - 1):
        p0, p1, p2, p3 = rows[max(0, i - 1)], rows[i], rows[i + 1], rows[min(len(rows) - 1, i + 2)]
        for k in range(per):
            t = k / per
            out.append(tuple(
                .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(tuple(rows[-1]))
    return out


def loft(bm, rings):
    """rings: lists of the same number of points, joined and capped."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs[0])
    for a, b in zip(vs, vs[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.faces.new(vs[0][::-1])
    bm.faces.new(vs[-1])


def spow(v, e):
    return math.copysign(abs(v) ** e, v)


def tube(bm, rows, sides=20, per=5):
    """A limb: rows of (x, y, z, sideways radius, fore-aft radius), rings square to the path."""
    rows = catmull(rows, per)
    pts = [Vector(r[:3]) for r in rows]
    rings = []
    for i, r in enumerate(rows):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = Vector((0, 1, 0))
        side = (side - t * side.dot(t)).normalized()
        fore = t.cross(side)
        rw, rf = max(r[3], .0004), max(r[4], .0004)
        rings.append([pts[i] + side * rw * math.cos(a) + fore * rf * math.sin(a)
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    loft(bm, rings)


def trunk(bm, sides=36):
    """Upright rings, so the table is exactly the side profile."""
    rings = []
    for x, lo, hi, w in catmull(TRUNK):
        z = lo + (hi - lo) * .52
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            sn, c = math.sin(a), math.cos(a)
            # the back narrows to a low spine ridge, the belly stays round
            wide = w * (1 - .16 * sn * sn) if sn > 0 else w
            ring.append((x, wide * c, z + ((hi - z) if sn > 0 else (z - lo)) * sn))
        rings.append(ring)
    loft(bm, rings)


def boxy(bm, table, top=.68, low=(.68, .68), split=.5, taper=(1, 1), sides=36):
    """Squared cross sections. low: how round the lower half is (sideways, down); split: height of the
    widest point; taper: width multiplier at the bottom and at the top."""
    rings = []
    for x, lo, hi, w in catmull(table):
        z0, w, ring = lo + (hi - lo) * split, max(w, .01), []
        for k in range(sides):
            a = 2 * math.pi * (k + .5) / sides
            c, sn = math.cos(a), math.sin(a)
            if sn > 0:
                y, z = w * spow(c, top), z0 + (hi - z0) * spow(sn, top)
            else:
                y, z = w * spow(c, low[0]), z0 + (z0 - lo) * spow(sn, low[1])
            f = (z - lo) / max(hi - lo, .01)
            ring.append((x, y * (taper[0] + (taper[1] - taper[0]) * f), z))
        rings.append(ring)
    loft(bm, rings)


def skull(bm):
    boxy(bm, SKULL, low=(.45, .45), taper=(1.03, .83))


def lower_jaw(bm):
    boxy(bm, JAW, top=.4, low=(1.25, 1.0), split=.70)


def blob(bm, centre, radii, sub=3):
    vs = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)["verts"]
    for v in vs:
        v.co = Vector(centre) + Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))


def fang(bm, base, bend, tip, r, sides=12):
    """A curved cone: full at the root, tapering evenly to a point."""
    base, bend, tip = Vector(base), Vector(bend), Vector(tip)
    rows = []
    for i in range(8):
        t = i / 7
        c = base * (1 - t) ** 2 + bend * 2 * t * (1 - t) + tip * t * t
        rad = max(r * (1 - t ** 1.6), .004)
        rows.append((*c, rad, rad))
    tube(bm, rows, sides)


TOOTH_DETAIL = (16, 13, 5)  # sides, rings, in-between steps; the game mesh lowers this


def tooth(bm, root, tip, r):
    """One smooth taper from the root, hidden in the jaw, to a sharp point."""
    root, tip = Vector(root), Vector(tip)
    sides, rings, per = TOOTH_DETAIL
    rows = []
    for i in range(rings):
        t = i / (rings - 1)
        rad = r * (1 - t ** 1.2)  # a hair fuller than a plain cone, so it does not look like a needle
        rows.append((*root.lerp(tip, t), rad, rad))
    tube(bm, rows, sides, per)


def spike(bm, base, tip, r, sag=0.0):
    base, tip = Vector(base), Vector(tip)
    fang(bm, base, base.lerp(tip, .55) + Vector((0, 0, sag * 2)), tip, r)


# ---------------------------------------------------------------- the animal
def side_parts(bm, s):
    def m(rows):
        return [(r[0], r[1] * s, *r[2:]) for r in rows]
    tube(bm, m(THIGH))
    tube(bm, m(SHIN))
    tube(bm, m(ARM), 14)
    bx, by, bz = JOINTS["ball"]
    for ang, ln in TOES:
        d = Vector((math.cos(ang), math.sin(ang) * s, 0))
        p = [Vector((bx, by * s, 0)) + d * ln * f for f in (0, .30, .45, .62, .78, 1)]
        tube(bm, [(q.x, q.y, z, a, b) for q, (z, a, b) in zip(p, (
            (.20, .15, .17), (.165, .13, .145), (.14, .115, .12), (.125, .12, .12), (.105, .098, .10), (.085, .07, .075)))], 16)
    for digit in (DEWCLAW, *FINGERS):
        tube(bm, [(x, y * s, z, w, w) for x, y, z, w in digit], 14)
    blob(bm, (3.44, .43 * s, 3.88), (.34, .19, .20))  # jaw muscle behind the cheek
    blob(bm, (3.80, .41 * s, 4.40), (.25, .115, .105))  # horn over the eye
    blob(bm, (1.95, .50 * s, 2.86), (.50, .48, .50))  # shoulder


def claws(bm, s):
    bx, by, bz = JOINTS["ball"]
    for ang, ln in TOES:
        d = Vector((math.cos(ang), math.sin(ang) * s, 0))
        a = Vector((bx, by * s, .105)) + d * (ln - .05)
        spike(bm, a, a + d * .24 + Vector((0, 0, -.09)), .064, .025)
    for digit, (dx, dy, dz) in ((DEWCLAW, (.035, -.03, -.19)), (FINGERS[0], (-.05, -.01, -.17)), (FINGERS[1], (-.05, .01, -.17))):
        (x, y, z, w), up = digit[-1], (Vector(digit[-2][:3]) - Vector(digit[-1][:3])).normalized() * .035
        spike(bm, (x + up.x, (y + up.y) * s, z + up.z), (x + dx, (y + dy) * s, z + dz), w * .74)


def width_at(table, x):
    """The table's row at x, interpolated."""
    for a, b in zip(table, table[1:]):
        if a[0] <= x <= b[0]:
            t = (x - a[0]) / (b[0] - a[0])
            return [p + (q - p) * t for p, q in zip(a, b)]
    return table[-1]


def swing(p, angle):
    """Turns a point about the jaw hinge; positive opens the mouth."""
    hx, hz = JOINTS["jaw_hinge"][0], JOINTS["jaw_hinge"][2]
    x, z = p[0] - hx, p[2] - hz
    return Vector((hx + x * math.cos(angle) + z * math.sin(angle), p[1], hz - x * math.sin(angle) + z * math.cos(angle)))


def cheeks(bm):
    """Flesh joining the lips at the corner of the mouth, built for the fusing pose."""
    for s in (1, -1):
        rings = []
        for i in range(13):
            x = 3.32 + .48 * i / 12
            lip, jaw = width_at(SKULL, x)[1] + .10, width_at(JAW, x)[2] - .10
            y = max(width_at(PALATE, x)[3], width_at(JAW_TROUGH, x)[3]) + .062
            out = max(min(width_at(SKULL, x)[3], width_at(JAW, x)[3]) * .95 - y, .045)
            col = []
            for k in range(9):
                v = k / 8
                z = lip * (1 - v) + jaw * v
                col.append([swing((x, (y + d) * s, z), BIND * v) for d in (out, -.045)])
            rings.append([c[0] for c in col] + [c[1] for c in reversed(col)])
        loft(bm, rings)


def membrane(bm):
    """The stretchy skin between the lips, in front of the cheek and behind the last teeth. Built shut, so it
    is folded inside the lips. Returns how far each point follows the jaw."""
    follow = []
    for s in (1, -1):
        rings = []
        for i in range(15):
            u = i / 14
            x0 = 3.60 + .57 * u
            top, low = width_at(SKULL, x0), width_at(JAW, x0)
            inner = max(width_at(PALATE, x0)[3], width_at(JAW_TROUGH, x0)[3])
            y = (inner + min(top[3], low[3])) / 2
            col = []
            for k in range(15):
                v = k / 14
                x = x0 - .15 * u * u * math.sin(math.pi * v)  # the free edge curves back, away from the teeth
                col.append((x, y - .02 * math.sin(math.pi * v), (top[1] + .07) * (1 - v) + (low[2] - .07) * v, v))
            ring = [(x, (y + .012) * s, z) for x, y, z, v in col] + [(x, (y - .012) * s, z) for x, y, z, v in reversed(col)]
            rings.append(ring)
            follow += [c[3] for c in col] + [c[3] for c in reversed(col)]
        loft(bm, rings)
    return follow


def tongue(bm, sides=20):
    rings = []
    for x, z, w, h in catmull(TONGUE):
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            groove = .35 * h * math.exp(-(math.cos(a) / .28) ** 2) if math.sin(a) > 0 else 0
            ring.append((x, max(w, .01) * math.cos(a), z + max(h, .008) * math.sin(a) - groove))
        rings.append(ring)
    loft(bm, rings)


def tree_of(co, faces):
    return BVHTree.FromPolygons([Vector(c) for c in co], faces)


def side_of(tree):
    def side(x, z):
        """How far out the skin is at this spot in side view (0 if the ray misses)."""
        hit = tree.ray_cast(Vector((x, 2, z)), Vector((0, -1, 0)))[0]
        return hit.y if hit else 0.0
    return side


def along(path, count):
    """Evenly spaced points on a path that starts at the midline in front, half a gap from the middle."""
    path = [Vector((*p, 0)) for p in path]
    lengths = [(b - a).length for a, b in zip(path, path[1:])]
    gap = sum(lengths) / count
    out = []
    for i in range(count):
        d, k = (i + .5) * gap, 0
        while k < len(lengths) - 1 and d > lengths[k]:
            d -= lengths[k]
            k += 1
        out.append(path[k].lerp(path[k + 1], d / lengths[k]))
    return out


def upper_row():
    rows = [q for q in catmull(SKULL) if q[0] >= 4.25]
    pts = [(q[0] - .045 * ramp(q[0], 4.8, 5.1), q[3] * .97 - .047) for q in rows if q[0] < 5.09]
    return [(5.055, 0)] + pts[::-1]


def lower_row():
    pts = [(q[0], width_at(JAW_TROUGH, q[0])[3] + .022) for q in catmull(JAW) if 4.25 <= q[0] <= 4.86]
    return [(4.955, 0), (4.94, .06)] + pts[::-1]


def tooth_rows(bm, tree, upper):
    """Straight teeth. Both rows share the same sizes, the same count and an even spacing."""
    d = -1 if upper else 1
    for p, (rad, h) in zip(along(upper_row() if upper else lower_row(), len(TEETH)), TEETH):
        h *= UPPER_LENGTH if upper else 1
        hit = tree.ray_cast(Vector((p.x, p.y, 1.0 if upper else 5.0)), Vector((0, 0, -d)))[0]
        z = hit.z if hit else width_at(SKULL if upper else JAW, p.x)[1 if upper else 2]
        for s in (1, -1):
            tooth(bm, (p.x, p.y * s, z - d * .05), (p.x - .008, p.y * s, z + d * h), rad * 1.04)


# ---------------------------------------------------------------- relax and sculpt
def ramp(v, a, b):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def relax(co, edges, amount, steps):
    n = len(co)
    a, b = edges[:, 0], edges[:, 1]
    deg = np.bincount(edges.ravel(), minlength=n)[:, None]
    for _ in range(steps):
        avg = np.stack([np.bincount(a, co[b, k], n) + np.bincount(b, co[a, k], n) for k in range(co.shape[1])], 1) / deg
        co = co + (avg - co) * amount[:, None]
    return co


def apply_brushes(co, no, brushes, front=False, mask=1):
    """Strokes pushed along the normal, the same on both sides: side view on outward-facing skin, or
    front view on the forward-facing skin of the legs."""
    if front:
        outward = ramp(no[:, 0], .0, .4) * ramp(co[:, 0], -.6, -.4) * (1 - ramp(co[:, 0], 1.15, 1.3))
        outward *= 1 - ramp(co[:, 2], 2.0, 2.2)
        q = np.stack([abs(co[:, 1]), co[:, 2]], 1)
    else:
        outward = ramp(no[:, 1] * np.sign(co[:, 1]), .05, .45)
        q = co[:, [0, 2]]
    push = np.zeros(len(co))
    for pts, width, amount in brushes:
        path = np.array(catmull(pts, 6) if len(pts) > 1 else pts)
        best, along = ((q - path[0]) ** 2).sum(1), np.zeros(len(q))
        for k, (a, b) in enumerate(zip(path, path[1:])):
            ab = b - a
            t = np.clip(((q - a) @ ab) / (ab @ ab), 0, 1)
            d2 = ((q - a - ab * t[:, None]) ** 2).sum(1)
            near = d2 < best
            best[near], along[near] = d2[near], (k + t[near]) / (len(path) - 1)
        # strokes fade in and out, so muscles taper into their attachments
        end = .5 if brushes is BRUSHES else .35  # body muscles taper along their whole length
        fade = ramp(along, 0, end) * (1 - ramp(along, 1 - end, 1)) if len(pts) > 1 else 1
        push += amount * fade * np.exp(-best / width ** 2)
    return co + no * (push * outward * mask)[:, None]


def near_digits(co):
    """1 on the fingers and dewclaws, so smoothing does not eat them."""
    p = np.stack([co[:, 0], abs(co[:, 1]), co[:, 2]], 1)
    best = np.full(len(co), 9.0)
    for digit in (DEWCLAW, *FINGERS):
        q = np.array([d[:3] for d in digit])
        for a, b in zip(q, q[1:]):
            t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            best = np.minimum(best, np.linalg.norm(p - a - (b - a) * t[:, None], axis=1))
    return 1 - ramp(best, .08, .16)


def turn(co, angle):
    """swing() for many points, each by its own angle."""
    hx, hz = JOINTS["jaw_hinge"][0], JOINTS["jaw_hinge"][2]
    x, z, c, sn = co[:, 0] - hx, co[:, 2] - hz, np.cos(angle), np.sin(angle)
    return np.stack([hx + x * c + z * sn, co[:, 1], hz - x * sn + z * c], 1)


def finish(ob, scene, cutters, jaw_part, head_part, inside):
    """Fuses all parts into one skin, carves the mouth, weights and shuts the jaw, then sculpts.
    Returns the final points, faces and jaw weights."""
    def remesh(name):
        mod = ob.modifiers.new(name, "REMESH")
        mod.mode, mod.voxel_size, mod.use_smooth_shade = "VOXEL", VOXEL, True
    remesh("fuse")
    for c in cutters:
        carve = ob.modifiers.new("mouth", "BOOLEAN")
        carve.operation, carve.object, carve.solver = "DIFFERENCE", c, "EXACT"
        remesh("refuse")
    layer = scene.view_layers[0]
    layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(layer.depsgraph))
    ob.modifiers.clear()
    old, ob.data = ob.data, me
    name = old.name
    bpy.data.meshes.remove(old)
    me.name, me[TAG] = name, True
    n = len(me.vertices)
    co, no = np.empty(n * 3), np.empty(n * 3)
    edges = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.vertices.foreach_get("co", co)
    me.edges.foreach_get("vertices", edges)
    co, edges = co.reshape(-1, 3), edges.reshape(-1, 2)

    def normals():
        me.vertices.foreach_set("co", co.ravel())
        me.update()
        me.vertex_normals.foreach_get("vector", no)
        return no.reshape(-1, 3)

    def part_tree(o):
        return BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons])

    # how much each point follows the jaw: by its nearest part, then blended wide at the back of the
    # jaw and only a little near the lips
    jt, ht = part_tree(jaw_part), part_tree(head_part)
    w = np.zeros(n)
    head = np.nonzero(co[:, 0] > 2.7)[0]
    for i in head:
        p = Vector(co[i])
        dj, dh = jt.find_nearest(p)[3] + .004, ht.find_nearest(p)[3] + .004
        w[i] = dh ** 3 / (dh ** 3 + dj ** 3)
    x, z = co[:, 0], co[:, 2]
    back = 1 - ramp(x, 3.44, 3.86)
    w = relax(w[:, None], edges, np.full(n, .5), 8)
    w = relax(w, edges, .5 * back, 90)[:, 0]
    w = np.clip((w - .03) / .94, 0, 1)

    # lining colour, measured before the mouth shuts
    lining = [part_tree(c) for c in cutters]
    me.materials.append(inside)
    pink = [min((t.find_nearest(p.center, .2)[3] or 9) for t in lining) for p in me.polygons]
    for p, d in zip(me.polygons, pink):
        p.material_index = 1 if d < .042 - .02 * ramp(p.center.x, 4.5, 4.8) else 0

    keep = 1 - .92 * near_digits(co)
    y = abs(co[:, 1])
    soft = ramp(z, .7, 1.3) * ramp(x, -6.9, -6.2) * (1 - ramp(x, 2.9, 3.3))
    horn = ramp(x, 3.4, 3.6) * (1 - ramp(x, 4.1, 4.25)) * ramp(z, 4.2, 4.32)
    soft = np.maximum(soft, ramp(x, 2.9, 3.3) * ramp(z, 3.72, 3.9) * (.10 + .22 * horn))
    soft = np.maximum(soft, ramp(x, 2.8, 3.0) * (1 - ramp(x, 3.45, 3.75)) * (1 - ramp(z, 3.62, 3.80)))  # jaw into neck
    hand = ramp(x, 1.5, 1.6) * ramp(y, .84, .93) * (1 - ramp(z, 2.45, 2.7)) * (1 - ramp(x, 2.2, 2.3))
    soft *= 1 - hand
    co = relax(co, edges, .5 * keep, 6)
    co = relax(co, edges, soft * .5 * keep, 45)
    co = turn(co, -BIND * w)
    co = relax(co, edges, soft * .4 * keep * ramp(x, 2.7, 2.9), 12)

    shut = 1 - ramp(w, .2, .8)
    fold = np.clip(6 * w * (1 - w), 0, 1) * (1 - ramp(co[:, 0], 3.80, 3.93)) * ramp(co[:, 0], 2.9, 3.1)
    co = relax(co, edges, .5 * fold, 60)  # spread the cheek skin that folded up as the mouth shut
    co = apply_brushes(co, normals(), BRUSHES)
    co = apply_brushes(co, normals(), SKULL_BRUSHES, mask=shut)
    co = apply_brushes(co, normals(), JAW_BRUSHES, mask=1 - shut)
    co = apply_brushes(co, normals(), FRONT_BRUSHES, front=True)
    no2 = normals()  # a low ridge down the spine
    co = co + no2 * (.035 * np.exp(-(co[:, 1] / .13) ** 2) * ramp(no2[:, 2], .5, .9)
                     * ramp(co[:, 0], -6.7, -4.5) * (1 - ramp(co[:, 0], 2.4, 3.0)))[:, None]
    spots = np.zeros(n)  # tight corners: armpit, elbow, front of the thigh
    for px, pz in ((1.93, 2.68), (1.80, 2.50), (1.74, 2.40), (.93, 1.77)):
        spots = np.maximum(spots, np.exp(-((co[:, 0] - px) ** 2 + (co[:, 2] - pz) ** 2) / .13 ** 2))
    co = relax(co, edges, .5 * np.maximum(fold, spots) * keep, 25)
    co = apply_brushes(co, normals(), LIP_FOLD)
    rough = np.zeros(n)  # stretched skin: under the eye, the slot before it, nostril, cheek, mouth corner
    for px, pz, rad, k in ((3.80, 4.03, .11, .4), (4.10, 4.00, .10, .2), (4.32, 3.92, .10, .15), (4.52, 3.84, .09, .15),
                           (4.95, 3.66, .10, .1), (4.35, 3.70, .12, .5), (3.40, 3.88, .08, .5), (3.80, 3.66, .09, .5)):
        rough = np.maximum(rough, k * np.exp(-((co[:, 0] - px) ** 2 + (co[:, 2] - pz) ** 2) / rad ** 2))
    co = relax(co, edges, rough, 14)
    co = relax(co, edges, .3 * keep, 2)
    normals()
    for o in (*cutters, jaw_part, head_part):
        old = o.data
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(old)
    return co, [tuple(p.vertices) for p in me.polygons], w


def build():
    old = bpy.data.scenes.get(SCENE)
    if old:
        if len(bpy.data.scenes) == 1:
            raise RuntimeError("rex_anatomy is the only scene; add another before rebuilding")
        for win in bpy.context.window_manager.windows:
            if win.scene == old:
                win.scene = next(s for s in bpy.data.scenes if s != old)
        bpy.data.scenes.remove(old)
    for pool in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.actions):
        for d in [d for d in pool if d.get(TAG)]:
            pool.remove(d)

    scene = bpy.data.scenes.new(SCENE)
    scene.unit_settings.system = "METRIC"
    scene.render.fps = 24

    def mat(name, rgb, rough):
        m = bpy.data.materials.new(name)
        m[TAG] = True
        m.diffuse_color = (*rgb, 1)
        m.roughness = rough
        return m
    clay = mat("anat_clay", (.50, .47, .43), .8)
    dark = mat("anat_claw", (.05, .045, .04), .4)
    ivory = mat("anat_tooth", (.82, .76, .62), .5)
    eye = mat("anat_eye", (.55, .27, .03), .15)
    flesh = mat("anat_mouth", (.42, .13, .12), .35)
    pink = mat("anat_tongue", (.62, .27, .27), .35)

    def add(name, make, material):
        bm = bmesh.new()
        make(bm)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            f.smooth = True
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        me[TAG] = ob[TAG] = True
        me.materials.append(material)
        scene.collection.objects.link(ob)
        return ob

    def head(bm):
        trunk(bm)
        skull(bm)
        blob(bm, (3.44, .43, 3.88), (.34, .19, .20))
        blob(bm, (3.44, -.43, 3.88), (.34, .19, .20))

    def opened(make):
        def f(bm):
            make(bm)
            for v in bm.verts:
                v.co = swing(v.co, BIND)
        return f

    def body(bm):
        trunk(bm)
        skull(bm)
        for s in (1, -1):
            side_parts(bm, s)
        cheeks(bm)
        jaw = bmesh.new()
        opened(lower_jaw)(jaw)
        tmp = bpy.data.meshes.new("tmp")
        jaw.to_mesh(tmp)
        jaw.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)

    def both(f):
        return lambda bm: [f(bm, s) for s in (1, -1)]

    def cavity(table):
        return lambda bm: boxy(bm, table, top=.75, low=(.4, .4))

    cutters = [add("anat_cut_top", cavity(PALATE), flesh), add("anat_cut_low", opened(cavity(JAW_TROUGH)), flesh)]
    helpers = add("anat_help_jaw", opened(lower_jaw), clay), add("anat_help_head", head, clay)
    skin = add("anat_body", body, clay)
    co, faces, w = finish(skin, scene, cutters, *helpers, flesh)
    add("anat_claws", both(claws), dark)
    upper = tree_of(co, [f for f in faces if max(w[i] for i in f) < .12])
    lower = tree_of(co, [f for f in faces if min(w[i] for i in f) > .88])
    add("anat_teeth", lambda bm: tooth_rows(bm, upper, True), ivory)
    ey = side_of(upper)(3.78, 4.20) - .025
    add("anat_eyes", both(lambda bm, s: blob(bm, (3.78, ey * s, 4.20), (.065, .065, .065))), eye)
    low_teeth = add("anat_teeth_lower", lambda bm: tooth_rows(bm, lower, False), ivory)
    licker = add("anat_tongue", tongue, pink)

    # hinge: the lower teeth ride on this empty; the skin and tongue follow it by weight
    pivot = bpy.data.objects.new("anat_jaw_pivot", None)
    pivot[TAG], pivot.empty_display_size = True, .25
    pivot.location = (JOINTS["jaw_hinge"][0], 0, JOINTS["jaw_hinge"][2])
    scene.collection.objects.link(pivot)
    low_teeth.parent = pivot
    low_teeth.matrix_parent_inverse = Matrix.Translation(pivot.location).inverted()

    def follow(ob, weights):
        group = ob.vertex_groups.new(name="jaw")
        level = np.round(np.asarray(weights) * 100).astype(int)
        for k in range(1, 101):
            ids = np.nonzero(level == k)[0]
            if len(ids):
                group.add(ids.tolist(), k / 100, "REPLACE")
        hook = ob.modifiers.new("jaw", "HOOK")
        hook.object, hook.vertex_group = pivot, "jaw"
        hook.matrix_inverse = Matrix.Translation(pivot.location).inverted()
    follow(skin, w)
    stretch = []
    follow(add("anat_cheek", lambda bm: stretch.extend(membrane(bm)), flesh), stretch)
    # the tongue takes the weight of the mouth floor under it, so its root bends with the throat
    floor, bend = tree_of(co, faces), {}
    for x in np.arange(3.45, 4.85, .05):
        hit = floor.ray_cast(Vector((x, .02, width_at(TONGUE, x)[1] + .02)), Vector((0, 0, -1)))
        bend[x] = float(np.mean([w[i] for i in faces[hit[2]]])) if hit[0] else 1.0
    follow(licker, np.interp([v.co.x for v in licker.data.vertices], list(bend), list(bend.values())))
    for frame, angle in ((1, 0), (20, GAPE)):
        pivot.rotation_euler.y = angle
        pivot.keyframe_insert("rotation_euler", index=1, frame=frame)
    act = pivot.animation_data.action
    act.name, act[TAG] = "anat_jaw_open", True
    scene.frame_start, scene.frame_end = 1, 20
    scene.frame_set(1)
    for k, v in JOINTS.items():
        scene["joint_" + k] = v
    return scene


if __name__ in ("__main__", "rex_anatomy"):
    build()
