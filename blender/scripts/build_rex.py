"""Builds the Tyrannosaurus for Young tyrant, entirely from code: body, skeleton, skin weights,
animations, glTF export for Godot and preview renders.

    blender -b --factory-startup -P blender/scripts/build_rex.py -- [--no-render]

Conventions (shared with Godot):
  * 1 unit = 1 m. An adult is 12 m long (Species trex: sz 48 game units x 0.25 m); the game scales it by age.
  * Blender +X is forward, Z is up. glTF turns that into Godot +X forward, Y up, which is how the
    game's animal views already face (rotation.y = -dir).
  * Feet stand on z = 0 at the origin, between the hips.
  * Animations are separate glTF animations at 24 fps with no root motion. The walk and run speeds at
    which the feet don't slide are stored on the rig as extras (walk_speed, run_speed, in m/s).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Matrix, Quaternion, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT_GLB = os.path.join(ROOT, "godot", "assets", "creatures", "rex.glb")
RENDERS = os.path.join(ROOT, "blender", "renders", "rex")
FPS = 24

H = 3.24  # hip height of an adult (0.27 of its length, as the game's shape table has it)
SKIN = "#5a4a3a"
STRIPE = "#2e2419"


# ---------------------------------------------------------------- helpers
def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h, k=1.0):
    h = h.lstrip("#")
    return [min(1.0, srgb_to_linear(int(h[i:i + 2], 16) / 255 * k)) for i in (0, 2, 4)] + [1.0]


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def lerp(a, b, t):
    return a + (b - a) * t


def qx(a):  # roll: about the body's long axis
    return Quaternion((1, 0, 0), a)


def qy(a):  # pitch: positive turns +X (the nose) down and -X (the tail) up
    return Quaternion((0, 1, 0), a)


def qz(a):  # yaw: positive turns the nose to +Y
    return Quaternion((0, 0, 1), a)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.fps = FPS
    s.unit_settings.system = "METRIC"
    return s


# ---------------------------------------------------------------- skeleton
def P(x, y, z):
    return Vector((x, y, z))


TAIL = [P(-0.4, 0, H), P(-1.4, 0, H - 0.05), P(-2.4, 0, H - 0.15), P(-3.4, 0, H - 0.3),
        P(-4.4, 0, H - 0.48), P(-5.35, 0, H - 0.66), P(-6.25, 0, H - 0.82)]


def bone_table():
    b = [
        ("hips", P(-0.4, 0, H), P(0.7, 0, H + 0.12), None),
        ("chest", P(0.7, 0, H + 0.12), P(1.9, 0, H + 0.45), "hips"),
        ("neck1", P(1.9, 0, H + 0.45), P(2.45, 0, H + 0.95), "chest"),
        ("neck2", P(2.45, 0, H + 0.95), P(2.85, 0, H + 1.25), "neck1"),
        ("head", P(2.85, 0, H + 1.25), P(4.45, 0, H + 0.92), "neck2"),
        ("jaw", P(3.0, 0, H + 0.95), P(4.35, 0, H + 0.68), "head"),
    ]
    parent = "hips"
    for i in range(6):
        name = "tail%d" % (i + 1)
        b.append((name, TAIL[i], TAIL[i + 1], parent))
        parent = name
    for side, s in (("l", 1), ("r", -1)):
        b += [
            ("thigh_" + side, P(0.05, 0.5 * s, H - 0.15), P(0.45, 0.58 * s, H - 1.55), "hips"),
            ("shin_" + side, P(0.45, 0.58 * s, H - 1.55), P(-0.15, 0.6 * s, 0.62), "thigh_" + side),
            ("meta_" + side, P(-0.15, 0.6 * s, 0.62), P(0.2, 0.6 * s, 0.1), "shin_" + side),
            ("toe_" + side, P(0.2, 0.6 * s, 0.1), P(0.8, 0.6 * s, 0.03), "meta_" + side),
            ("arm_" + side, P(1.65, 0.42 * s, H + 0.05), P(1.85, 0.5 * s, H - 0.4), "chest"),
            ("hand_" + side, P(1.85, 0.5 * s, H - 0.4), P(2.15, 0.46 * s, H - 0.55), "arm_" + side),
        ]
    return b


BONES = bone_table()
HEADS = {n: h for n, h, t, p in BONES}
TAILS = {n: t for n, h, t, p in BONES}


def build_armature():
    data = bpy.data.armatures.new("rex_rig")
    arm = bpy.data.objects.new("rex_rig", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, parent in BONES:
        eb = data.edit_bones.new(name)
        eb.head, eb.tail, eb.roll = h, t, 0.0
        if parent:
            eb.parent = data.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


# ---------------------------------------------------------------- body: lofts along the skeleton
def ring_frame(tangent):
    t = tangent.normalized()
    side = Vector((0, 1, 0))
    side = (side - t * side.dot(t)).normalized()
    up = t.cross(side).normalized()
    if up.z < 0:
        up = -up
    return side, up


def loft(bm, stations, sides=10, cap_start=True, cap_end=True):
    """stations: (centre, half width, half height above, half height below). Returns the new verts."""
    rings = []
    out = []
    n = len(stations)
    for i, (c, w, ht, hb) in enumerate(stations):
        a = stations[max(0, i - 1)][0]
        b = stations[min(n - 1, i + 1)][0]
        side, up = ring_frame(b - a)
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides
            s, c2 = math.sin(ang), math.cos(ang)
            v = bm.verts.new(c + side * (w * c2) + up * ((ht if s > 0 else hb) * s))
            ring.append(v)
        rings.append(ring)
        out += ring
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    if cap_start:
        tip = bm.verts.new(stations[0][0] - (stations[1][0] - stations[0][0]).normalized() * 0.02)
        out.append(tip)
        for k in range(sides):
            bm.faces.new((rings[0][(k + 1) % sides], rings[0][k], tip))
    if cap_end:
        tip = bm.verts.new(stations[-1][0] + (stations[-1][0] - stations[-2][0]).normalized() * 0.02)
        out.append(tip)
        for k in range(sides):
            bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
    return out


def cone(bm, base, tip, r, sides=5):
    t = (tip - base).normalized()
    side = t.orthogonal().normalized()
    up = t.cross(side)
    ring = [bm.verts.new(base + (side * math.cos(2 * math.pi * k / sides) + up * math.sin(2 * math.pi * k / sides)) * r)
            for k in range(sides)]
    top = bm.verts.new(tip)
    for k in range(sides):
        bm.faces.new((ring[k], ring[(k + 1) % sides], top))
    bm.faces.new(list(reversed(ring)))
    return ring + [top]


def part(name, build, allowed, material, color):
    """Builds one mesh part with bmesh, then weights each vertex to its nearest allowed bones."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    build(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material)
    for poly in me.polygons:
        poly.use_smooth = False
    paint(me, color)
    skin_weights(ob, allowed)
    return ob


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def skin_weights(ob, allowed, k=4.0, most=3):
    """Weight = 1/d^k to the allowed bones, the nearest three kept (Blender's heat weights fail on shells)."""
    groups = {b: ob.vertex_groups.new(name=b) for b in allowed}
    for v in ob.data.vertices:
        d = sorted((max(1e-3, seg_dist(v.co, HEADS[b], TAILS[b])), b) for b in allowed)[:most]
        ws = [(1.0 / dd ** k, b) for dd, b in d]
        s = sum(w for w, b in ws)
        for w, b in ws:
            if w / s > 0.01:
                groups[b].add([v.index], w / s, "REPLACE")


def paint(me, color):
    """Flat colour per facet: darker stripes across the back, a paler belly."""
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    base, dark = hex_rgb(SKIN), hex_rgb(STRIPE)
    belly = hex_rgb(SKIN, 1.75)
    for poly in me.polygons:
        if color == "skin":
            c, n = poly.center, poly.normal
            col = base
            if n.z > 0.1 and math.sin(c.x * 2.6 + 0.6) > 0.15 and c.x < 2.9:
                col = dark
            elif n.z < -0.45:
                col = belly
            elif n.z > 0.6:
                col = [lerp(base[i], dark[i], 0.4) for i in range(3)] + [1.0]
        else:
            col = hex_rgb(color)
        for li in poly.loop_indices:
            attr.data[li].color = col
    me.color_attributes.active_color = attr


def material(name, color, rough=0.9, vertex=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    if vertex:
        node = m.node_tree.nodes.new("ShaderNodeVertexColor")
        node.layer_name = "Col"
        m.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = hex_rgb(color)
    return m


def build_body(arm):
    m_skin = material("rex_skin", SKIN, vertex=True)
    m_teeth = material("rex_teeth", "#e8dcc0", 0.5)
    m_eye = material("rex_eye", "#1a1208", 0.15)
    m_claw = material("rex_claw", "#2a2018", 0.6)
    trunk = ["hips", "chest", "neck1", "neck2", "head"] + ["tail%d" % i for i in range(1, 7)]

    def body(bm):
        S = [  # x, centre height, half width, half height above, half height below
            (-6.3, H - 0.84, .04, .04, .04), (-5.4, H - 0.67, .14, .15, .15), (-4.4, H - 0.48, .25, .27, .29),
            (-3.4, H - 0.3, .36, .4, .44), (-2.4, H - 0.15, .48, .52, .6), (-1.4, H - 0.04, .62, .65, .78),
            (-0.5, H + 0.02, .8, .78, 1.0), (0.4, H + 0.02, .95, .85, 1.3), (1.2, H + 0.12, .92, .82, 1.35),
            (1.85, H + 0.38, .72, .7, 1.05), (2.3, H + 0.78, .55, .55, .7), (2.75, H + 1.12, .52, .55, .55),
            (3.0, H + 1.2, .62, .62, .38), (3.4, H + 1.14, .6, .6, .36), (3.85, H + 1.04, .46, .5, .3),
            (4.25, H + 0.95, .33, .4, .24), (4.55, H + 0.89, .24, .3, .19), (4.72, H + 0.86, .1, .14, .09),
        ]
        loft(bm, [(P(x, 0, z), w, a, b) for x, z, w, a, b in S], sides=12)

    def jaw(bm):
        S = [(2.95, H + 0.92, .55, .1, .34), (3.4, H + 0.86, .5, .09, .34), (3.85, H + 0.78, .4, .08, .28),
             (4.25, H + 0.72, .28, .07, .2), (4.5, H + 0.69, .18, .05, .13), (4.62, H + 0.68, .06, .03, .04)]
        loft(bm, [(P(x, 0, z), w, a, b) for x, z, w, a, b in S], sides=10)

    def leg(s):
        def build(bm):
            hip, knee, ankle, ball = HEADS["thigh_" + s], HEADS["shin_" + s], HEADS["meta_" + s], HEADS["toe_" + s]
            st = [(hip + P(0.15, 0, 0.6), .34, .55, .55), (hip + P(0.05, 0, 0.1), .46, .85, .85), (hip.lerp(knee, .45), .42, .7, .72),
                  (hip.lerp(knee, .8), .38, .55, .58), (knee, .3, .36, .36), (knee.lerp(ankle, .5), .24, .27, .27),
                  (ankle, .18, .19, .19), (ball, .16, .13, .13)]
            loft(bm, st, sides=8)
            side = 1 if s == "l" else -1
            for ang, ln in ((-0.32, .5), (0.0, .62), (0.32, .5)):
                d = Vector((math.cos(ang), math.sin(ang) * side, 0))
                tip = ball + d * ln + P(0, 0, -0.06)
                loft(bm, [(ball + d * 0.05, .1, .08, .08), (ball.lerp(tip, .6), .07, .06, .06), (tip, .05, .04, .04)], sides=6)
        return build

    def claws(s):
        def build(bm):
            ball = HEADS["toe_" + s]
            side = 1 if s == "l" else -1
            for ang, ln in ((-0.32, .5), (0.0, .62), (0.32, .5)):
                d = Vector((math.cos(ang), math.sin(ang) * side, 0))
                base = ball + d * (ln - 0.02) + P(0, 0, -0.06)
                cone(bm, base, base + d * 0.2 + P(0, 0, -0.08), 0.05)
            hand = TAILS["hand_" + s]
            for dy in (-0.04, 0.04):
                base = hand + P(0, dy * side, 0)
                cone(bm, base, base + P(0.12, 0, -0.08), 0.025)
        return build

    def arm_mesh(s):
        def build(bm):
            a, e, h = HEADS["arm_" + s], HEADS["hand_" + s], TAILS["hand_" + s]
            loft(bm, [(a, .12, .14, .14), (e, .08, .08, .08), (h, .05, .05, .05)], sides=6)
        return build

    def teeth_top(bm):
        for side in (1, -1):
            for i in range(9):
                x = lerp(3.1, 4.5, i / 8)
                w = lerp(.58, .2, i / 8) * 0.88
                z = lerp(H + 0.84, H + 0.71, i / 8)
                ln = 0.16 if i < 5 else 0.12
                cone(bm, P(x, w * side, z + 0.03), P(x + 0.02, w * side * 0.97, z - ln), 0.035)

    def teeth_bottom(bm):
        for side in (1, -1):
            for i in range(8):
                x = lerp(3.25, 4.4, i / 7)
                w = lerp(.46, .16, i / 7) * 0.85
                z = lerp(H + 0.98, H + 0.77, i / 7)
                cone(bm, P(x, w * side, z - 0.05), P(x - 0.01, w * side, z + 0.1), 0.03)

    def eyes(bm):
        for side in (1, -1):
            c = P(3.2, 0.53 * side, H + 1.48)
            e = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.075)["verts"]
            bmesh.ops.translate(bm, verts=e, vec=c)
            brow = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.11)["verts"]
            bmesh.ops.scale(bm, verts=brow, vec=(1.6, 0.8, 0.6))
            bmesh.ops.translate(bm, verts=brow, vec=c + P(0.02, -0.06 * side, 0.1))

    parts = [
        part("body", body, trunk, m_skin, "skin"),
        part("jaw", jaw, ["jaw"], m_skin, "skin"),
        part("teeth_top", teeth_top, ["head"], m_teeth, "#e8dcc0"),
        part("teeth_bottom", teeth_bottom, ["jaw"], m_teeth, "#e8dcc0"),
        part("eyes", eyes, ["head"], m_eye, "#1a1208"),
    ]
    for s in ("l", "r"):
        parts.append(part("leg_" + s, leg(s), ["hips", "thigh_" + s, "shin_" + s, "meta_" + s, "toe_" + s], m_skin, "skin"))
        parts.append(part("arm_" + s, arm_mesh(s), ["chest", "arm_" + s, "hand_" + s], m_skin, "skin"))
        parts.append(part("claws_" + s, claws(s), ["toe_" + s, "hand_" + s], m_claw, "#2a2018"))
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    body = parts[0]
    body.name = body.data.name = "rex_body"
    body.parent = arm
    mod = body.modifiers.new("rig", "ARMATURE")
    mod.object = arm
    return body


# ---------------------------------------------------------------- posing
class Poser:
    """Poses are rotations about world axes in rest pose, turned into each bone's own quaternion."""

    def __init__(self, arm):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.to_3x3().normalized() for b in arm.data.bones}
        self.legs = {}
        for s in ("l", "r"):
            pts = [HEADS["thigh_" + s], HEADS["shin_" + s], HEADS["meta_" + s], HEADS["toe_" + s], TAILS["toe_" + s]]
            ang = [math.atan2(b.z - a.z, b.x - a.x) for a, b in zip(pts, pts[1:])]
            ln = [(b - a).length for a, b in zip(pts, pts[1:])]
            self.legs[s] = dict(rest=ang, len=ln, ball=pts[3].copy())

    def set(self, name, q):
        R = self.rest[name]
        self.arm.pose.bones[name].rotation_quaternion = (R.inverted() @ q.to_matrix() @ R).to_quaternion()

    def leg(self, s, hip_pitch, hip_offset, ball, meta_ang, toe_ang):
        """Planted-foot IK for one leg: the ball of the foot goes exactly where it is told."""
        L = self.legs[s]
        l1, l2, l3, _ = L["len"]
        hh = HEADS["hips"]
        hip = hh + hip_offset + qy(hip_pitch) @ (HEADS["thigh_" + s] - hh)
        ankle = ball - Vector((math.cos(meta_ang), 0, math.sin(meta_ang))) * l3
        dx, dz = ankle.x - hip.x, ankle.z - hip.z
        d = min(math.hypot(dx, dz), l1 + l2 - 1e-3)
        a = math.atan2(dz, dx)
        b = math.acos(max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))))
        t1 = a + b                                   # the knee bends forward, as a bird's does
        knee_x, knee_z = hip.x + l1 * math.cos(t1), hip.z + l1 * math.sin(t1)
        t2 = math.atan2(ankle.z - knee_z, ankle.x - knee_x)
        absang = [t1, t2, meta_ang, toe_ang]
        delta = [absang[i] - L["rest"][i] for i in range(4)]
        # a rotation of +a about Y lowers the angle by a; each bone turns relative to its parent
        self.set("thigh_" + s, qy(-delta[0] - hip_pitch))
        self.set("shin_" + s, qy(delta[0] - delta[1]))
        self.set("meta_" + s, qy(delta[1] - delta[2]))
        self.set("toe_" + s, qy(delta[2] - delta[3]))

    def pose(self, p, feet):
        """p: named angles (radians) and the hip offset; feet: per side (ball position, meta angle, toe angle)."""
        g = p.get
        off = Vector((g("hx", 0.0), 0.0, g("hz", 0.0)))
        hp = g("hips", 0.0)
        hb = self.arm.pose.bones["hips"]
        hb.location = self.rest["hips"].inverted() @ off
        self.set("hips", qy(hp))
        self.set("chest", qz(g("chest_yaw", 0.0)) @ qx(g("chest_roll", 0.0)) @ qy(g("chest", 0.0)))
        self.set("neck1", qz(g("neck_yaw", 0.0) * 0.5) @ qy(g("neck", 0.0) * 0.55))
        self.set("neck2", qz(g("neck_yaw", 0.0) * 0.5) @ qx(g("neck_roll", 0.0)) @ qy(g("neck", 0.0) * 0.45))
        self.set("head", qz(g("head_yaw", 0.0)) @ qy(g("head", 0.0)))
        self.set("jaw", qy(g("jaw", 0.0) * 0.6))
        tw, tph, tp, ta = g("tail_wave", 0.0), g("tail_phase", 0.0), g("tail", 0.0), g("tail_amp", 0.0)
        for i in range(6):
            self.set("tail%d" % (i + 1), qz(ta * math.sin(tw - tph * i) * (0.6 + 0.15 * i)) @ qy(-tp / 6))
        for s, sw in (("l", 1), ("r", -1)):
            self.set("arm_" + s, qy(g("arms", 0.0) * sw + g("arms_both", 0.0)))
            self.set("hand_" + s, qy(g("hands", 0.0)))
            ball, ma, ta2 = feet[s]
            self.leg(s, hp, off, ball, ma, ta2)

    def stand(self, s, dx=0.0):
        L = self.legs[s]
        return (L["ball"] + Vector((dx, 0, 0)), L["rest"][2], L["rest"][3])

    def key(self, frame):
        for pb in self.arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
        self.arm.pose.bones["hips"].keyframe_insert("location", frame=frame)

    def clear(self):
        for pb in self.arm.pose.bones:
            pb.rotation_quaternion = Quaternion()
            pb.location = Vector()


def new_action(arm, name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if not arm.animation_data:
        arm.animation_data_create()
    arm.animation_data.action = act
    return act


# ---------------------------------------------------------------- animations
GAITS = {   # frames per cycle, share of the cycle a foot is on the ground, speed (m/s) at which feet don't slide
    "walk": dict(frames=32, stance=0.62, speed=2.4, lift=0.32, bob=0.07, lean=0.0, sway=1.0),
    "run": dict(frames=18, stance=0.4, speed=7.0, lift=0.6, bob=0.16, lean=0.1, sway=0.6),
}


def foot_path(poser, s, p, g):
    """Where the ball of one foot is at phase p of the stride: planted and sliding back, or swinging forward."""
    L = poser.legs[s]
    period = g["frames"] / FPS
    stride = g["speed"] * period * g["stance"]
    x0 = L["ball"].x + 0.1
    m0, t0 = L["rest"][2], L["rest"][3]
    if p < g["stance"]:
        q = p / g["stance"]
        x = x0 + stride / 2 - stride * q
        z = L["ball"].z
        meta = m0 - 0.45 * smooth((q - 0.55) / 0.45)        # the heel lifts before the push-off
        toe = t0
    else:
        q = (p - g["stance"]) / (1 - g["stance"])
        x = x0 - stride / 2 + stride * smooth(q)
        z = L["ball"].z + g["lift"] * math.sin(math.pi * q)
        meta = lerp(m0 - 0.45, m0, smooth(q * 1.4)) - 0.35 * math.sin(math.pi * q)
        toe = t0 - 0.55 * math.sin(math.pi * q)              # the toes hang as the foot swings
    return (Vector((x, L["ball"].y, z)), meta, toe)


def make_gait(poser, name):
    g = GAITS[name]
    new_action(poser.arm, name)
    n = g["frames"]
    for f in range(n + 1):
        t = f / n
        w = 2 * math.pi * t
        p = dict(
            hz=-g["bob"] * (0.5 + 0.5 * math.cos(2 * w)) - (0.15 if name == "run" else 0.0),
            hips=g["lean"] + 0.025 * math.sin(2 * w),
            chest=0.02 * math.sin(2 * w + 0.6),
            chest_yaw=0.05 * g["sway"] * math.sin(w),
            chest_roll=0.04 * g["sway"] * math.sin(w),
            neck=-g["lean"] * 1.2 - 0.04 * math.sin(2 * w + 1.0),      # the head stays steady over a moving body
            neck_yaw=-0.04 * g["sway"] * math.sin(w),
            head=0.03 * math.sin(2 * w + 1.4),
            jaw=0.04 + (0.15 if name == "run" else 0.0),
            tail_wave=w, tail_phase=0.55, tail_amp=0.07 * g["sway"],
            tail=-0.05 if name == "walk" else 0.08,
            arms=0.12 * math.sin(w), hands=-0.2,
        )
        feet = {"l": foot_path(poser, "l", t % 1.0, g), "r": foot_path(poser, "r", (t + 0.5) % 1.0, g)}
        poser.pose(p, feet)
        poser.key(f)
    poser.clear()


def make_keyed(poser, name, frames, keys, loop=False):
    """keys: (time 0..1, pose dict). Between keys the pose eases with smoothstep."""
    new_action(poser.arm, name)
    feet = {s: poser.stand(s) for s in ("l", "r")}
    for f in range(frames + 1):
        t = f / frames
        for (t0, a), (t1, b) in zip(keys, keys[1:]):
            if t0 <= t <= t1:
                k = smooth((t - t0) / max(1e-6, t1 - t0))
                p = {n: lerp(a.get(n, 0.0), b.get(n, 0.0), k) for n in (set(a) | set(b)) - {"_live"}}
                break
        extra = keys[0][1].get("_live")
        if extra:
            extra(p, t)
        poser.pose(p, feet)
        poser.key(f)
    poser.clear()


def idle_live(p, t):
    w = 2 * math.pi * t
    p["chest"] = p.get("chest", 0.0) + 0.025 * math.sin(w * 2)
    p["neck"] = p.get("neck", 0.0) + 0.03 * math.sin(w * 2 + 0.5)
    p["head_yaw"] = 0.18 * math.sin(w)
    p["neck_yaw"] = 0.1 * math.sin(w + 0.3)
    p["tail_wave"], p["tail_phase"], p["tail_amp"] = w, 0.5, 0.05
    p["jaw"] = 0.03 + 0.03 * max(0.0, math.sin(w * 2))
    p["hz"] = -0.03 * (0.5 + 0.5 * math.sin(w * 2))


def roar_live(p, t):
    shake = smooth((t - 0.3) / 0.1) * (1 - smooth((t - 0.75) / 0.1))
    p["neck_roll"] = 0.08 * shake * math.sin(t * 2 * math.pi * 9)
    p["head_yaw"] = 0.06 * shake * math.sin(t * 2 * math.pi * 7)


def make_animations(arm):
    poser = Poser(arm)
    for name in GAITS:
        make_gait(poser, name)
    rest = {"_live": idle_live}
    make_keyed(poser, "idle", 72, [(0, rest), (1, rest)], loop=True)
    make_keyed(poser, "bite", 24, [
        (0.0, {}),
        (0.3, dict(neck=-0.3, head=-0.1, jaw=0.6, chest=-0.05, hx=-0.15)),
        (0.48, dict(neck=0.42, head=0.18, jaw=1.0, chest=0.1, hips=0.04, hx=0.35, hz=-0.08, tail=0.08)),
        (0.58, dict(neck=0.45, head=0.2, jaw=0.0, chest=0.1, hips=0.04, hx=0.35, hz=-0.08, tail=0.08)),
        (1.0, {}),
    ])
    roar = dict(_live=roar_live)
    make_keyed(poser, "roar", 60, [
        (0.0, roar),
        (0.2, dict(neck=-0.55, head=-0.25, jaw=0.3, chest=-0.12, hips=-0.04, tail=-0.12, hz=0.05, arms_both=-0.3)),
        (0.35, dict(neck=-0.35, head=-0.2, jaw=1.0, chest=-0.08, tail=-0.1, hz=-0.05, arms_both=-0.3)),
        (0.75, dict(neck=-0.3, head=-0.15, jaw=1.0, chest=-0.06, tail=-0.1, hz=-0.05, arms_both=-0.3)),
        (1.0, {}),
    ])
    make_keyed(poser, "eat", 48, [
        (0.0, {}),
        (0.25, dict(neck=0.95, head=0.4, chest=0.3, hips=0.12, hz=-0.25, jaw=0.5, tail=0.2)),
        (0.45, dict(neck=0.95, head=0.45, chest=0.3, hips=0.12, hz=-0.25, jaw=0.0, tail=0.2)),
        (0.6, dict(neck=0.7, head=0.2, chest=0.28, hips=0.12, hz=-0.22, jaw=0.2, tail=0.2)),
        (1.0, {}),
    ])
    arm["walk_speed"] = GAITS["walk"]["speed"]
    arm["run_speed"] = GAITS["run"]["speed"]
    arm.animation_data.action = None
    return poser


# ---------------------------------------------------------------- export
def export(arm, body):
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=False, export_skins=True, export_animations=True, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_def_bones=False, export_extras=True, export_morph=False,
        export_vertex_color="ACTIVE",
    )
    print("exported", OUT_GLB, os.path.getsize(OUT_GLB) // 1024, "KB")


# ---------------------------------------------------------------- previews
def setup_render(scene):
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "VERTEX"
    sh.show_shadows = True
    sh.show_cavity = True
    scene.display.shading.background_type = "VIEWPORT"
    scene.render.resolution_x, scene.render.resolution_y = 640, 400
    scene.render.image_settings.file_format = "PNG"
    world = bpy.data.worlds.new("w")
    scene.world = world
    ground = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=24, y_segments=24, size=20)
    bm.to_mesh(ground)
    bm.free()
    a = ground.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for poly in ground.polygons:
        c = poly.center
        k = 0.42 if (int(math.floor(c.x)) + int(math.floor(c.y))) % 2 else 0.36
        for li in poly.loop_indices:
            a.data[li].color = (k * 0.75, k * 0.8, k * 0.6, 1)
    g = bpy.data.objects.new("ground", ground)
    scene.collection.objects.link(g)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def place_cam(cam, kind):
    c = cam.data
    if kind == "side":
        c.type, c.ortho_scale = "ORTHO", 13.5
        cam.location, cam.rotation_euler = (-0.6, -30, 2.6), (math.radians(90), 0, 0)
    elif kind == "front":
        c.type, c.ortho_scale = "ORTHO", 8.0
        cam.location, cam.rotation_euler = (30, 0, 2.9), (math.radians(90), 0, math.radians(90))
    elif kind == "top":
        c.type, c.ortho_scale = "ORTHO", 13.5
        cam.location, cam.rotation_euler = (-0.6, 0, 30), (0, 0, 0)
    else:  # three-quarter hero shot
        c.type, c.lens = "PERSP", 35
        cam.location = Vector((9.5, -10.5, 4.2))
        d = Vector((0.4, 0, 2.6)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def shoot(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def sheet(paths, out, cols):
    """Tiles renders into one contact sheet."""
    imgs = [bpy.data.images.load(p) for p in paths]
    w, h = imgs[0].size
    rows = (len(imgs) + cols - 1) // cols
    big = bpy.data.images.new("sheet", w * cols, h * rows, alpha=False)
    px = [0.0] * (w * cols * h * rows * 4)
    for i, im in enumerate(imgs):
        cx, cy = i % cols, rows - 1 - i // cols
        src = list(im.pixels)
        for y in range(h):
            row = (cy * h + y) * w * cols + cx * w
            px[row * 4:(row + w) * 4] = src[y * w * 4:(y + 1) * w * 4]
    big.pixels.foreach_set(px)
    big.filepath_raw = out
    big.file_format = "PNG"
    big.save()
    for im in imgs:
        bpy.data.images.remove(im)
    print("sheet", out)


def render_previews(scene, arm):
    os.makedirs(RENDERS, exist_ok=True)
    cam = setup_render(scene)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion, pb.location = Quaternion(), Vector()
    scene.frame_set(0)
    views = []
    for kind in ("hero", "side", "front", "top"):
        place_cam(cam, kind)
        views.append(shoot(scene, os.path.join(RENDERS, "rest_%s.png" % kind)))
    sheet(views, os.path.join(RENDERS, "sheet_rest.png"), 2)
    place_cam(cam, "side")
    for name, frames, count in (("walk", 32, 8), ("run", 18, 6), ("idle", 72, 4), ("bite", 24, 6), ("roar", 60, 6), ("eat", 48, 6)):
        arm.animation_data.action = bpy.data.actions[name]
        shots = []
        for i in range(count):
            f = round(i * frames / count) if name in GAITS or name == "idle" else round(i * frames / (count - 1))
            scene.frame_set(f)
            shots.append(shoot(scene, os.path.join(RENDERS, "%s_%02d.png" % (name, f))))
        sheet(shots, os.path.join(RENDERS, "sheet_%s.png" % name), 4 if count > 4 else 2)
        for p in shots:
            os.remove(p)
    arm.animation_data.action = None


# ---------------------------------------------------------------- the .blend, ready to look at
def save_blend(scene, arm):
    """Saves blender/rex.blend with the rex in solid view, its own colours, and the walk on the timeline.
    Other animations: Dope Sheet > Action Editor > pick idle, run, bite, roar or eat."""
    arm.animation_data.action = bpy.data.actions["walk"]
    scene.frame_start, scene.frame_end = 0, GAITS["walk"]["frames"]
    scene.frame_set(0)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                sp = area.spaces[0]
                sp.shading.type = "SOLID"
                sp.shading.color_type = "VERTEX"
                sp.shading.light = "STUDIO"
                sp.shading.show_cavity = True
                sp.overlay.show_floor = True
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(ROOT, "blender", "rex.blend")
    bpy.ops.wm.save_as_mainfile(filepath=path)
    print("saved", path)


# ---------------------------------------------------------------- main
def main():
    scene = reset_scene()
    arm = build_armature()
    body = build_body(arm)
    make_animations(arm)
    export(arm, body)
    if "--no-render" not in ARGS:
        render_previews(scene, arm)
    save_blend(scene, arm)
    print("DONE")


if __name__ == "__main__":
    main()
