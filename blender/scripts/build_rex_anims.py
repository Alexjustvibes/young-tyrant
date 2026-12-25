"""Animations for the new rex, made for its own weight and leg lengths.

Run in a hidden Blender on the file build_rex_rig.py saves:
  blender -b blender/rex_rigged.blend -P blender/scripts/build_rex_anims.py -- OUT_DIR sheet|clip|none [names] [save.blend]
"sheet" draws a few moments of each animation side by side, "clip" renders a video. Checks always run.
The same clips fit the young ones build_rex_baby.py saves: legs, strides and offsets follow their own skeleton, and
the younger the animal, the more it waddles, bounces and overbalances.
Clips play in place; the walk's ground speed is stored on the rig as "walk_speed" (metres per second).
"""
import bpy
import math
import os
import sys
import time
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
R = {"__name__": "rex_rig", "__file__": os.path.join(HERE, "build_rex_rig.py")}
exec(compile(open(R["__file__"], encoding="utf8").read(), R["__file__"], "exec"), R)
HEAD = {b[0]: b[1] for b in R["BONES"]}
END = {b[0]: b[2] for b in R["BONES"]}
UP = {b[0]: b[3] for b in R["BONES"]}
FPS, TAU = 24, 2 * math.pi
CLAW = Vector((1.03, .17, -.155))      # from the ball of the foot to the tip of the middle claw
AGE, K = 0.0, 1.0                      # 1 hatchling, 0 grown; leg length against the grown rex


DIGITS = {}                            # for each toe: its two joints and the claw, seen from the ball of the foot


def fit():
    """Takes the toes, and from a young animal its bones and leg length too, from the open file."""
    global AGE, K, CLAW
    arm = bpy.data.objects.get(R["RIG"])
    if arm is None:
        return
    if arm.get("age"):
        AGE, tall = arm["age"], HEAD["hips"].z
        for b in arm.data.bones:
            HEAD[b.name], END[b.name] = b.head_local.copy(), b.tail_local.copy()
        K = HEAD["hips"].z / tall
    toes = [b for b in arm.data.bones if b.name[:3] in ("dig", "tip")]
    for b in toes + [b for b in arm.data.bones if b.name[:4] == "hock"]:
        HEAD[b.name], END[b.name], UP[b.name] = b.head_local.copy(), b.tail_local.copy(), b.parent.name
    if toes:
        c = R["coords"](bpy.data.objects["rex_game_toeclaws"].data)
        CLAW = Vector(c[np.where(c[:, 1] > 0, c[:, 0], -9).argmax()]) - HEAD["toe_l"]
        ball = HEAD["toe_l"]
        DIGITS["l"] = (HEAD["dig3_l"] - ball, HEAD["tip3_l"] - HEAD["dig3_l"], ball + CLAW - HEAD["tip3_l"])
        DIGITS["r"] = tuple(Vector((v.x, -v.y, v.z)) for v in DIGITS["l"])
    print("DONE fit", AGE, "legs x", round(K, 3), "claw", [round(v, 2) for v in CLAW])


fit()


def rx(a): return Matrix.Rotation(a, 3, "X")     # + lifts the left side
def ry(a): return Matrix.Rotation(a, 3, "Y")     # + turns the nose down, or a foot's heel up
def rz(a): return Matrix.Rotation(a, 3, "Z")     # + turns the nose to the left


def curve(keys, t, loop=True):
    """A smooth line through (time, value) keys, wrapping round for loops."""
    n = len(keys)
    k = [(a - 1, b) for a, b in keys[-2:]] + list(keys) + [(a + 1, b) for a, b in keys[:2]] if loop else \
        [keys[0]] + list(keys) + [keys[-1]]
    t = t % 1 if loop else min(max(t, keys[0][0]), keys[-1][0])
    for i in range(1, len(k) - 2):
        (t0, a), (t1, b), (t2, c), (t3, d) = k[i - 1:i + 3]
        if t1 <= t <= t2 and t2 > t1:
            # flat at peaks and holds, so the line never overshoots a key
            slope = lambda l, m, r, tl, tm, tr: 0 if (m - l) * (r - m) <= 0 or tm == tl or tr == tm else \
                2 / ((tm - tl) / (m - l) + (tr - tm) / (r - m))
            h, u = t2 - t1, (t - t1) / (t2 - t1)
            m1, m2 = slope(a, b, c, t0, t1, t2) * h, slope(b, c, d, t1, t2, t3) * h
            return (2 * u ** 3 - 3 * u * u + 1) * b + (u ** 3 - 2 * u * u + u) * m1 + (3 * u * u - 2 * u ** 3) * c + (u ** 3 - u * u) * m2
    return keys[-1][1]


def ease(a, b, v):
    u = min(1, max(0, (v - a) / (b - a)))
    return u * u * (3 - 2 * u)


def bent(toe, limp):
    """How the two joints of a toe turn. Pressed on the ground they stay flat while the foot peels up off them;
    limp in the air they hang, the ends most; reaching for the ground they are held up and straight."""
    pitch = math.atan2(-(toe @ Vector((1, 0, 0))).z, math.hypot(*(toe @ Vector((1, 0, 0))).xy))
    peel, reach = max(0, pitch) * (1 - limp), min(0, pitch)
    return .85 * peel + .26 * limp, -.85 * peel + .80 * limp + 1.3 * reach


def digits(s, ball, toe, limp=None, press=0.0):
    side = 1 if s == "l" else -1
    if limp is None:
        limp = ease(.10, .55, ((ball + toe @ Vector((CLAW.x, CLAW.y * side, CLAW.z))).z) / K)
        for _ in range(12):                                      # near the ground they are held up out of its way
            if (ball + tip_of(s, toe, limp)).z > -.01 * K or limp < .02:
                break
            limp *= .75
    a, b = bent(toe, limp)
    out = {}
    for n, k in ((2, -1), (3, 0), (4, 1)):                       # spread under the weight, bunched in the air
        fan = toe @ rz(side * k * (.075 * (1 - limp) + .075 * press - .15 * limp))
        late = 1 + .12 * k                                       # not quite all alike
        out[f"dig{n}_{s}"], out[f"tip{n}_{s}"] = fan @ ry(a * late), fan @ ry(b * late)
    return out


def tip_of(s, toe, limp):
    """From the ball of the foot to the end of the middle claw, toes bent as they are."""
    a, b = bent(toe, limp)
    d, m, e = DIGITS[s]
    return toe @ d + toe @ ry(a) @ m + toe @ ry(b) @ e


class Body:
    """Poses are given as each bone's turn from rest about the world axes; legs reach for their feet."""

    def __init__(self, arm):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.to_3x3().normalized() for b in arm.data.bones}
        self.last, self.short = {}, 0

    def leg(self, s, hips, off, ball, meta, toe):
        """Thigh and shin turns that put the foot where it belongs, knee forward, leg in its own plane."""
        th, sh, me = (END[f"{n}_{s}"] - HEAD[f"{n}_{s}"] for n in ("thigh", "shin", "meta"))
        hip = HEAD["hips"] + off + hips @ (HEAD["thigh_" + s] - HEAD["hips"])
        want = ball - meta @ me - hip
        lo, hi = -1.0, 1.75                                  # knee nearly straight to fully folded
        reach = lambda k: (th + ry(k) @ sh).length
        if want.length > reach(lo):
            self.short = max(self.short, want.length - reach(lo))
        for _ in range(30):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if reach(mid) > want.length else (lo, mid)
        k = (lo + hi) / 2
        v = th + ry(k) @ sh
        flat = math.hypot(v.x, v.z)
        a = math.atan2(-v.z, v.x) - math.acos(max(-1, min(1, want.x / flat)))
        w = ry(-a) @ v
        if w.z > 0 or abs(w.x - want.x) > 1e-4:
            a = math.atan2(-v.z, v.x) + math.acos(max(-1, min(1, want.x / flat)))
            w = ry(-a) @ v
        b = math.atan2(want.z, want.y) - math.atan2(w.z, w.y)
        thigh = rx(b) @ ry(-a)
        return {"thigh_" + s: thigh, "shin_" + s: thigh @ ry(k), "meta_" + s: meta, "toe_" + s: toe}

    def pose(self, turn, off, feet, frame=None):
        for s, (ball, meta, toe, *slack) in feet.items():
            turn.update(self.leg(s, turn["hips"], off, ball, meta, toe))
            if DIGITS:
                turn.update(digits(s, ball, toe, *slack))
            if "hock_" + s in UP:                                # the skin's own joint turns half as far as the ankle bends
                turn["hock_" + s] = turn["shin_" + s].to_quaternion().slerp(turn["meta_" + s].to_quaternion(), .5).to_matrix()
        for name, up in UP.items():
            D = turn[name]
            if up:
                D = turn[up].inverted() @ D
            q = (self.rest[name].inverted() @ D @ self.rest[name]).to_quaternion()
            if name in self.last:
                q.make_compatible(self.last[name])
            self.last[name] = q
            pb = self.arm.pose.bones[name]
            pb.rotation_quaternion = q
            if frame is not None:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb = self.arm.pose.bones["hips"]
        pb.location = self.rest["hips"].inverted() @ off
        if frame is not None:
            pb.keyframe_insert("location", frame=frame)


# ---------- walk ----------
WALK = dict(frames=44, stance=.64, speed=2.0, lift=.42, centre=.02, inward=.10, carry=1, flat=.46)
RUN = dict(frames=20, stance=.40, speed=6.5, lift=.60, centre=.06, inward=.17, carry=.7, flat=.24)
OUT = .20 * AGE                                          # young ones walk with their toes turned out


def younger(g, frames, speed, lift, wide):
    """A gait for short practice: quicker, shorter, higher steps with the feet further apart."""
    g.update(frames=round(g["frames"] * (1 + (frames - 1) * AGE)), speed=round(g["speed"] * K * (1 + (speed - 1) * AGE), 2),
             lift=g["lift"] * K * (1 + (lift - 1) * AGE), centre=g["centre"] * K, inward=(g["inward"] - wide * AGE) * K)


younger(WALK, .80, .92, 1.45, .13)
younger(RUN, .85, .80, 1.25, .12)
FOOT = [(0, -.28), (.13, -.12), (.33, .05), (.50, .36), (.62, .82), (.75, 1.14), (.86, .62), (.96, -.20)]   # heel lift
TOES = [(0, -.07), (.045, 0), (.47, 0), (.62, .42), (.74, .84), (.85, .50), (.96, -.12)]                    # toe curl


RUN_FOOT = [(0, -.26), (.10, .02), (.22, .30), (.38, .90), (.54, 1.25), (.74, .92), (.89, .08), (.96, -.22)]
RUN_TOES = [(0, -.08), (.03, 0), (.24, 0), (.38, .42), (.54, .92), (.74, .62), (.88, .08), (.95, -.16)]


def gait_foot(s, p, g=WALK, foot=FOOT, toes=TOES):
    """One foot at phase p: planted, rolling off its claws, then swinging through."""
    side = 1 if s == "l" else -1
    period = g["frames"] / FPS
    rest = HEAD["toe_" + s]
    claw = Vector((CLAW.x, CLAW.y * side, CLAW.z))
    y = rest.y - g["inward"] * side                                  # feet land closer to the middle than they stand
    start = rest.x + g["centre"] + g["speed"] * period * g["stance"] / 2
    out = rz(OUT * side)
    toe = lambda q: out @ ry(curve(toes, q))

    def down(q):
        flat = Vector((start - g["speed"] * period * q, y, rest.z))
        if q < .2:
            return flat
        return flat + out @ claw - toe(q) @ claw                   # the claws stay put while the foot peels up
    limp, press = 0.0, ease(0, .07, p) * (1 - ease(.10, .42, p))    # the toes splay as the weight comes down on them
    if p < g["stance"]:
        at = down(p)
    else:
        q = (p - g["stance"]) / (1 - g["stance"])
        a, b = down(g["stance"]), down(0)
        v = -g["speed"] * period * (1 - g["stance"]) * g["carry"]
        x = (2 * q ** 3 - 3 * q * q + 1) * a.x + (q ** 3 - 2 * q * q + q) * v + (3 * q * q - 2 * q ** 3) * b.x + (q ** 3 - q * q) * v
        e = q * q * (3 - 2 * q)
        up = math.sin(math.pi * q / .84) if q < .42 else .5 + .5 * math.cos(math.pi * (q - .42) / .58)   # quick up, soft landing
        at = Vector((x, y + g["inward"] * side * math.sin(math.pi * q), a.z + (b.z - a.z) * e + g["lift"] * up))
        limp = ease(.04, .40, q) * (1 - ease(.46, .92, q))
        if DIGITS:                                               # hanging toes must still clear the ground
            need = (.05 - tip_of(s, toe(p), limp).z / K - at.z / K) / .05
            at.z += .05 * K * math.log1p(math.exp(min(need, 40))) * math.sin(math.pi * q) ** .6
    return at, rz(OUT * .6 * side) @ ry(curve(foot, p)), toe(p), limp, press


def walk(t):
    """t: 0 to 1, the left foot lands at 0 and the right at .5."""
    w = TAU * t
    drop = TAU * 2 * (t - .085)                              # lowest just after each foot takes the weight
    low = math.cos(drop) + .30 * math.cos(2 * drop + .5)     # down quickly, up slowly
    off = Vector((.03 * math.sin(drop + .8), .15 * math.sin(w - .55), -.135 - .074 * low))
    yaw, roll = -.085 * math.cos(w - .15), .062 * math.sin(w - .45)
    nod = .020 * math.sin(drop - .5)
    turn = {"hips": rz(yaw) @ rx(roll) @ ry(.012 + nod)}
    turn["chest"] = rz(-.45 * yaw) @ rx(.5 * roll) @ ry(.015 + .022 * math.sin(drop - 1.0))
    # the head rides level, as birds carry theirs: the neck gives and takes under it, lets the body come up
    # to it, then sets it forward again
    ride, poke = math.cos(drop - .25), math.sin(drop + .5) - .28 * math.sin(2 * drop + 1.0)
    turn["neck1"] = rz(-.030 * math.cos(w - .8)) @ rx(.20 * roll) @ ry(.035 - .040 * ride + .050 * poke)
    turn["neck2"] = rz(-.012 * math.cos(w - 1.1)) @ ry(.045 - .052 * ride - .030 * poke)
    turn["head"] = ry(.055 + .008 * math.sin(drop - 2.3))
    turn["jaw"] = turn["head"] @ ry(.030 + .012 * math.sin(drop - 2.8))
    for i in range(6):
        lag = .30 + .42 * i
        turn[f"tail{i + 1}"] = rz(yaw * .4 * (1 - i / 6) + (.040 + .039 * i) * math.sin(w - lag)) @ rx(roll * (.6 - .1 * i)) \
            @ ry(-.01 * i + (.010 + .007 * i) * math.sin(drop - .6 - .5 * i))
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(.05 * side * math.sin(w) + .035 * math.sin(drop - 1.6))
        turn["hand_" + s] = turn["arm_" + s] @ ry(.06 * math.sin(drop - 2.3))
    return turn, off, {"l": gait_foot("l", t % 1), "r": gait_foot("r", (t + .5) % 1)}


# ---------- trudge: the grown rex at its heaviest, for story scenes ----------
TRUDGE = dict(frames=62, stance=.70, speed=1.40, lift=.36, centre=.02, inward=.13, carry=.8, flat=.50)


def jolt(p, rise=.13, fall=.62):
    """One footfall, p from 0 to 1 after the foot lands: the weight drops at once and is pushed back up slowly."""
    p %= 1
    if p < rise:
        return .5 - .5 * math.cos(math.pi * p / rise)
    return .5 + .5 * math.cos(math.pi * min(1, (p - rise) / fall))


def trudge(t):
    w = TAU * t
    hit = lambda lag, rise=.13: jolt(2 * t - lag, rise)      # the same blow, reaching each part later
    off = Vector((.035 * math.sin(2 * w - .3), .20 * math.sin(w - .50), -.13 - .150 * hit(.02)))
    yaw, roll = -.085 * math.cos(w - .15), .085 * math.sin(w - .40)
    turn = {"hips": rz(yaw) @ rx(roll) @ ry(.020 + .030 * hit(.04))}
    turn["chest"] = rz(-.45 * yaw) @ rx(.6 * roll) @ ry(.020 + .055 * hit(.09, .17))
    turn["neck1"] = rz(-.05 * math.cos(w - .8)) @ rx(.35 * roll) @ ry(.03 + .085 * hit(.15, .2))
    turn["neck2"] = rz(-.03 * math.cos(w - 1.1)) @ rx(.15 * roll) @ ry(.05 + .095 * hit(.20, .22))
    turn["head"] = rz(-.015 * math.cos(w - 1.4)) @ rx(-.02 * math.sin(w - .9)) @ ry(.05 + .070 * hit(.26, .24))
    turn["jaw"] = turn["head"] @ ry(.02 + .035 * hit(.30, .2))
    for i in range(6):
        turn[f"tail{i + 1}"] = rz(yaw * .4 * (1 - i / 6) + (.045 + .040 * i) * math.sin(w - .30 - .45 * i)) @ rx(roll * (.6 - .1 * i)) \
            @ ry(.03 - .012 * i - (.020 + .013 * i) * hit(.08 + .05 * i, .2))
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(.05 * side * math.sin(w) + .09 * hit(.12))
        turn["hand_" + s] = turn["arm_" + s] @ ry(.12 * hit(.20))
    foot = lambda s, p: gait_foot(s, p % 1, TRUDGE)
    return turn, off, {"l": foot("l", t), "r": foot("r", t + .5)}


# ---------- run ----------
def run(t):
    """A heavy, ground-eating run: the body sinks over each foot, then is thrown up and forward off the toes."""
    w = TAU * t
    sink = TAU * 2 * (t - .19)                               # lowest as the leg passes under the body
    off = Vector((.04 * math.sin(sink - .6), .06 * math.sin(w - .25), -.20 - .085 * math.cos(sink)))
    yaw, roll = -.085 * math.cos(w - .1), .045 * math.sin(w - .3)
    turn = {"hips": rz(yaw) @ rx(roll) @ ry(.085 + .028 * math.sin(sink - .4))}
    turn["chest"] = rz(-.5 * yaw) @ rx(.5 * roll) @ ry(.075 + .030 * math.sin(sink - 1.0))
    turn["neck1"] = rz(-.035 * math.cos(w - .7)) @ rx(.2 * roll) @ ry(.13 + .045 * math.sin(sink - 1.5))
    turn["neck2"] = rz(-.018 * math.cos(w - 1.0)) @ ry(.13 + .045 * math.sin(sink - 1.9))
    turn["head"] = rz(-.010 * math.cos(w - 1.3)) @ ry(.04 + .030 * math.sin(sink - 2.4))
    turn["jaw"] = turn["head"] @ ry(.15 + .035 * math.sin(sink - 2.9))
    for i in range(6):
        turn[f"tail{i + 1}"] = rz(yaw * .4 * (1 - i / 6) + (.035 + .030 * i) * math.sin(w - .3 - .45 * i)) @ rx(roll * (.6 - .1 * i)) \
            @ ry(.06 - .012 * i + (.022 + .011 * i) * math.sin(sink - .7 - .55 * i))
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(-.18 + .09 * side * math.sin(w) + .05 * math.sin(sink - 1.5))
        turn["hand_" + s] = turn["arm_" + s] @ ry(-.15 + .10 * math.sin(sink - 2.2))
    foot = lambda s, p: gait_foot(s, p % 1, RUN, RUN_FOOT, RUN_TOES)
    return turn, off, {"l": foot("l", t), "r": foot("r", t + .5)}


# ---------- stalk ----------
STALK = dict(frames=64, stance=.68, speed=1.1, lift=.45, centre=.10, inward=.12, carry=1, flat=.50)
younger(STALK, .90, .95, 1.2, .08)
STALK_FOOT = [(0, .02), (.20, .12), (.42, .24), (.56, .46), (.66, .80), (.78, 1.12), (.89, .60), (.97, .08)]
STALK_TOES = [(0, -.05), (.04, 0), (.51, 0), (.66, .28), (.78, .58), (.89, .26), (.96, -.08)]


def stalk(t):
    """Hunting: a deep crouch, neck stretched low, each foot placed with care while the head glides dead level."""
    w = TAU * t
    drop = TAU * 2 * (t - .10)
    off = Vector((-.04 + .03 * math.sin(drop + .8), .11 * math.sin(w - .60), -.56 - .030 * math.cos(drop)))
    yaw, roll = -.060 * math.cos(w - .15), .040 * math.sin(w - .5)
    turn = {"hips": rz(yaw) @ rx(roll) @ ry(.050 + .010 * math.sin(drop - .5))}
    turn["chest"] = rz(.55 * yaw * math.cos(.6)) @ rx(.6 * roll) @ ry(.10 + .012 * math.sin(drop - 1.0))
    turn["neck1"] = rz(-.030 * math.cos(w - .9)) @ rx(.25 * roll) @ ry(.42 + .014 * math.sin(drop - 1.5))
    turn["neck2"] = rz(-.012 * math.cos(w - 1.2)) @ ry(.40 + .012 * math.sin(drop - 1.9))
    turn["head"] = ry(.05 + .006 * math.sin(drop - 2.3))
    turn["jaw"] = turn["head"] @ ry(.02)
    for i in range(6):                                       # held out stiff and straight; only the tip twitches
        tip = max(0, i - 3) / 2
        turn[f"tail{i + 1}"] = rz(yaw * .5 * (1 - i / 6) + (.018 + .012 * i) * math.sin(w - .3 - .35 * i) + .10 * tip * math.sin(3 * w - .6 * i)) \
            @ rx(roll * (.5 - .08 * i)) @ ry(.055 - .012 * i + .006 * math.sin(drop - .6 - .4 * i))
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(-.28 + .03 * side * math.sin(w))
        turn["hand_" + s] = turn["arm_" + s] @ ry(-.25)
    foot = lambda s, p: gait_foot(s, p % 1, STALK, STALK_FOOT, STALK_TOES)
    return turn, off, {"l": foot("l", t), "r": foot("r", t + .5)}


# ---------- idle ----------
IDLE = dict(frames=168)
# where the face is turned: straight ahead, only drifting a little, slowly and smoothly
LOOK = [(.10, .05), (.32, .07), (.58, -.06), (.80, -.03)]
RAISE = [(.16, -.045), (.38, .02), (.60, -.04), (.86, .01)]
TILT = [(.22, .05), (.45, 0), (.70, -.045), (.92, 0)]
SHIFT = [(0, -.55), (.14, .8), (.44, 1), (.60, -.8), (.90, -1)]
SNIFF = [(0, 0), (.45, 0), (.52, .07), (.60, .06), (.68, 0)]


def idle(t):
    """Seven seconds: three breaths, the weight rolls from one leg to the other, and the head drifts a little with it."""
    w, breath = TAU * t, math.sin(TAU * 3 * t)
    lung = TAU * 3 * t
    lean = curve(SHIFT, t)
    settle = 1 - lean * lean                                 # rises a little while changing legs
    look, late = curve(LOOK, t), curve(LOOK, t - .03)
    up = curve(RAISE, t)
    off = Vector((-.05 + .012 * math.sin(lung - .6), .12 * lean, -.10 + .016 * breath + .028 * settle))
    turn = {"hips": rz(.035 * lean) @ rx(.036 * lean) @ ry(.012 - .004 * breath)}
    turn["chest"] = rz(.05 * late) @ rx(.016 * lean) @ ry(.022 - .020 * math.sin(lung - .3))
    sniff = curve(SNIFF, t)
    turn["neck1"] = rz(.28 * late) @ ry(.04 + sniff + .5 * up - .026 * math.sin(lung - .8))
    turn["neck2"] = rz(.62 * late) @ ry(.05 + 1.3 * sniff + .8 * up - .022 * math.sin(lung - 1.2))
    turn["head"] = rz(look) @ rx(curve(TILT, t)) @ ry(.06 + 1.6 * sniff + up - .012 * math.sin(lung - 1.7))
    turn["jaw"] = turn["head"] @ ry(.035 + .028 * max(0, math.sin(lung - .9)))
    for i in range(6):
        turn[f"tail{i + 1}"] = rz(-.05 * lean * (1 - i / 6) + (.02 + .040 * i) * math.sin(w - .55 * i) + .010 * i * math.sin(2 * w - .8 * i)) \
            @ ry(-.012 * i + .006 * i * math.sin(lung - .5 * i))
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(.03 * math.sin(lung - .9) + .03 * side * math.sin(w))
        turn["hand_" + s] = turn["arm_" + s] @ ry(.10 * math.sin(lung - 1.6 + side * .4))
    feet = {}
    for s, dx in (("l", .20), ("r", -.24)):                  # one foot a little ahead, as animals stand
        feet[s] = (HEAD["toe_" + s] + Vector((dx * K, 0, 0)), ry(-.10 if s == "l" else .12), Matrix.Identity(3))
    return turn, off, feet


# ---------- one-off actions: they leave from the idle's first pose and come back to it ----------
# Each track is (frame, value). Turns are extra pitch from the idle pose, + is nose down; yaw + is left.
BITE = dict(frames=30, tracks=dict(
    hx=[(0, 0), (8, -.30), (13, .44), (17, .48), (30, 0)], hz=[(0, 0), (8, -.10), (13, -.17), (18, -.14), (30, 0)],
    hips=[(0, 0), (8, -.04), (13, .08), (18, .08), (30, 0)], chest=[(0, 0), (8, -.10), (13, .16), (18, .15), (30, 0)],
    neck1=[(0, 0), (8, -.32), (13, .28), (18, .25), (30, 0)], neck2=[(0, 0), (8, -.40), (13, .30), (18, .25), (30, 0)],
    head=[(0, 0), (8, -.26), (12, -.02), (15, .24), (19, .16), (30, 0)],
    jaw=[(0, 0), (4, .08), (9.5, .58), (12, .58), (14.2, -.03), (24, -.03), (30, 0)],
    yaw=[(0, 0), (14.5, 0), (17, .15), (20, -.15), (23, .06), (26, 0), (30, 0)],
    roll=[(0, 0), (14.5, 0), (17, .07), (20, -.07), (23, .03), (30, 0)],
    tail=[(0, 0), (8, -.07), (14, .13), (19, .09), (30, 0)], arms=[(0, 0), (8, -.25), (14, .20), (30, 0)]))
EAT = dict(frames=120, tracks=dict(
    hx=[(0, 0), (24, .10), (34, .10), (44, -.16), (52, -.10), (84, 0), (120, 0)],
    hz=[(0, 0), (24, -.18), (34, -.18), (46, -.16), (60, -.12), (90, -.02), (120, 0)],
    hips=[(0, 0), (24, .15), (34, .15), (46, .09), (62, .03), (120, 0)],
    chest=[(0, 0), (24, .38), (34, .38), (46, .30), (62, .08), (88, 0), (120, 0)],
    neck1=[(0, 0), (24, .68), (34, .68), (46, .54), (62, .10), (80, -.14), (92, -.12), (120, 0)],
    neck2=[(0, 0), (24, .90), (34, .90), (46, .72), (62, .12), (80, -.24), (92, -.18), (120, 0)],
    head=[(0, 0), (14, .30), (25, .80), (34, .80), (46, .70), (62, .16), (72, .10), (80, -.36), (88, -.30), (104, .03), (120, 0)],
    jaw=[(0, 0), (12, 0), (21, .42), (25, .42), (30, -.02), (60, -.02), (63, .16), (66, .0), (69, .16), (72, .02), (78, .34), (84, .02),
         (89, .10), (93, 0), (120, 0)],
    yaw=[(0, 0), (31, 0), (37, .11), (43, -.12), (49, .10), (55, -.05), (62, 0), (120, 0)],
    roll=[(0, 0), (31, 0), (37, .09), (43, -.10), (49, .08), (55, -.04), (62, 0), (120, 0)],
    tail=[(0, 0), (24, .12), (34, .12), (46, .06), (80, -.03), (120, 0)], arms=[(0, 0), (24, .15), (46, .05), (120, 0)]))
ROAR = dict(frames=90, tracks=dict(
    hx=[(0, 0), (16, -.20), (27, .16), (60, .12), (90, 0)], hz=[(0, 0), (16, -.14), (27, -.10), (60, -.13), (90, 0)],
    hips=[(0, 0), (16, .02), (27, -.05), (60, -.04), (90, 0)], chest=[(0, 0), (16, .06), (27, -.14), (60, -.11), (90, 0)],
    neck1=[(0, 0), (16, .14), (27, -.40), (60, -.30), (74, -.04), (90, 0)],
    neck2=[(0, 0), (16, .10), (27, -.54), (60, -.40), (74, -.04), (90, 0)],
    head=[(0, 0), (16, .20), (28, -.42), (60, -.26), (72, .05), (90, 0)],
    jaw=[(0, 0), (14, .03), (27, .555), (54, .53), (66, .10), (72, 0), (90, 0)],
    yaw=[(0, 0), (22, 0), (36, .13), (54, -.13), (68, 0), (90, 0)], roll=[(0, 0), (90, 0)],
    tail=[(0, 0), (16, .05), (28, -.09), (60, -.06), (90, 0)], arms=[(0, 0), (16, .10), (28, -.30), (58, -.25), (90, 0)]))


# Replaces the claw: chin tucked, the whole body drives the top of the skull in, then heaves up and to the side.
HEADBUTT = dict(frames=34, tracks=dict(
    hx=[(0, 0), (10, -.36), (16, .54), (19, .50), (34, 0)], hz=[(0, 0), (10, -.24), (16, -.20), (23, -.02), (34, 0)],
    hips=[(0, 0), (10, .02), (16, .10), (23, -.02), (34, 0)], chest=[(0, 0), (10, .04), (16, .17), (23, -.05), (34, 0)],
    neck1=[(0, 0), (10, -.10), (16, .34), (23, -.12), (34, 0)], neck2=[(0, 0), (10, .06), (16, .44), (23, -.16), (34, 0)],
    head=[(0, 0), (10, .42), (16, .66), (18, .60), (24, -.16), (34, 0)], jaw=[(0, 0), (8, -.025), (24, -.025), (34, 0)],
    yaw=[(0, 0), (10, -.12), (16, 0), (23, .20), (34, 0)], roll=[(0, 0), (10, .06), (16, .02), (23, -.12), (34, 0)],
    tail=[(0, 0), (10, -.05), (17, .14), (24, -.03), (34, 0)], arms=[(0, 0), (10, -.20), (17, .15), (34, 0)]))


def action(spec, t, shake=None):
    f = t * spec["frames"]
    g = {k: curve(v, f, False) for k, v in spec["tracks"].items()}
    turn, off, feet = idle(0)
    base = {k: v.copy() for k, v in turn.items()}
    if shake:
        shake(g, f)
    jaw = base["head"].inverted() @ base["jaw"]
    for name, yaw, roll in (("hips", 0, 0), ("chest", .12, .08), ("neck1", .40, .25), ("neck2", .72, .55), ("head", 1, 1)):
        turn[name] = rz(g["yaw"] * yaw) @ rx(g["roll"] * roll) @ ry(g[name]) @ base[name]
    turn["jaw"] = turn["head"] @ jaw @ ry(g["jaw"])
    for i in range(6):
        late = curve(spec["tracks"]["tail"], max(0, f - 1.2 * i), False) if f < spec["frames"] else 0
        fade = min(1, (spec["frames"] - f) / 8)              # the tip trails, but is home by the last frame
        lift = g["tail"] * (1 - fade) + late * fade
        turn[f"tail{i + 1}"] = rz(-g["yaw"] * .25 * (i + 1) / 6) @ ry(lift * (1 + .12 * i)) @ base[f"tail{i + 1}"]
    for s in ("l", "r"):
        turn["arm_" + s] = turn["chest"] @ base["chest"].inverted() @ base["arm_" + s] @ ry(g["arms"])
        turn["hand_" + s] = turn["arm_" + s] @ base["arm_" + s].inverted() @ base["hand_" + s] @ ry(g["arms"] * .6)
    return turn, off + Vector((g["hx"], 0, g["hz"])), feet


def rumble(g, f):
    """The roar shakes the head and jaw, strongest just after it breaks out."""
    a = curve([(0, 0), (24, 0), (29, 1), (56, .55), (66, 0), (90, 0)], f, False)
    s = f / FPS
    g["yaw"] += .022 * a * math.sin(TAU * 5.3 * s)
    g["roll"] += .030 * a * math.sin(TAU * 4.1 * s + 1)
    g["head"] += .016 * a * math.sin(TAU * 6.2 * s)
    g["jaw"] += .030 * a * math.sin(TAU * 5.0 * s + .7)
    g["chest"] += .008 * a * math.sin(TAU * 4.6 * s)


TAIL_FRAMES = 36
SWING = [(0, 0), (9, 1), (18, -1.9), (22, -1.75), (36, 0)]       # winds up to the right, then whips round to the left


def tail_swipe(t):
    """The hips throw it and the wave runs down the tail, so the tip arrives last and fastest. Hits behind and left."""
    f = t * TAIL_FRAMES
    turn, off, feet = idle(0)
    base = {k: v.copy() for k, v in turn.items()}
    at = lambda lag: curve(SWING, f - lag if f < 22 else 22 - lag + (f - 22) * (14 + lag) / 14, False) if f - lag > 0 else 0
    track = lambda *keys: curve(list(keys), f, False)
    hip = at(0)
    lean = track((0, 0), (9, .5), (17, -1), (23, -.8), (36, 0))
    turn["hips"] = rz(.15 * hip) @ rx(-.05 * lean) @ ry(track((0, 0), (9, -.01), (17, .05), (36, 0))) @ base["hips"]
    turn["chest"] = rz(.04 * hip) @ rx(-.03 * lean) @ ry(track((0, 0), (17, .05), (36, 0))) @ base["chest"]
    look = track((0, 0), (8, .30), (17, .42), (23, .40), (36, 0))   # glances back at what it is hitting
    for name, share in (("neck1", .45), ("neck2", .8), ("head", 1.25)):
        turn[name] = rz(look * share) @ ry(track((0, 0), (17, .06), (36, 0))) @ base[name]
    turn["jaw"] = turn["head"] @ base["head"].inverted() @ base["jaw"] @ ry(track((0, 0), (10, .04), (17, .24), (26, .10), (36, 0)))
    low = track((0, 0), (9, .10), (17, -.03), (24, -.02), (36, 0))
    for i in range(6):
        turn[f"tail{i + 1}"] = rz((.20 + .085 * i) * at(.55 * (i + 1))) @ ry(low) @ base[f"tail{i + 1}"]
    for s in ("l", "r"):
        turn["arm_" + s] = turn["chest"] @ base["chest"].inverted() @ base["arm_" + s]
        turn["hand_" + s] = turn["arm_" + s] @ base["arm_" + s].inverted() @ base["hand_" + s]
    off = off + Vector((track((0, 0), (17, .10), (36, 0)), -.09 * lean, track((0, 0), (9, -.08), (17, -.14), (24, -.10), (36, 0))))
    return turn, off, feet


# ---------- holding poses the game needs ----------
def crouch(t):
    """Frozen mid-stalk: barely breathing, eyes ahead, only the tail tip moving."""
    w = TAU * t
    turn, off, _ = stalk(0)
    _, _, feet = idle(0)
    breath = math.sin(2 * w)
    off = Vector((-.04, .03 * math.sin(w), -.56 + .010 * breath))
    for name in ("chest", "neck1", "neck2"):
        turn[name] = ry(-.010 * math.sin(2 * w - .4)) @ turn[name]
    for i in range(6):
        turn[f"tail{i + 1}"] = rz(.02 * i * math.sin(w - .5 * i) + .05 * max(0, i - 3) * math.sin(3 * w - .6 * i)) @ ry(.055 - .012 * i)
    turn["hips"] = ry(.05)
    turn["chest"] = ry(.10 - .010 * math.sin(2 * w - .4))
    return turn, off, feet


def rest(t):
    """Lying on its belly, legs folded under it, chin near the ground, breathing slowly."""
    w = TAU * t
    breath = math.sin(w)
    off = Vector((-.15, 0, -1.50 + .018 * breath))
    turn = {"hips": ry(.03), "chest": ry(.05 - .018 * math.sin(w - .3)), "neck1": ry(.50 - .012 * math.sin(w - .6)),
            "neck2": ry(.52 - .008 * math.sin(w - .9)), "head": ry(.10)}
    turn["jaw"] = turn["head"] @ ry(.012)
    for i, a in enumerate((-.10, -.17, -.20, -.17, -.10, -.03)):
        turn[f"tail{i + 1}"] = rz(.10 + .09 * i + .010 * i * math.sin(w - .4 * i)) @ ry(a)
    feet = {}
    for s, side in (("l", 1), ("r", -1)):
        turn["arm_" + s] = turn["chest"] @ ry(-.5)
        turn["hand_" + s] = turn["arm_" + s] @ ry(-.5)
        feet[s] = (HEAD["toe_" + s] + Vector((.62, .10 * side, 0)) * K, ry(-1.05), Matrix.Identity(3))
    return turn, off, feet


def drink(t):
    """Head down at the water, lapping; also used for sniffing at the ground."""
    turn, off, feet = action(EAT, 29 / EAT["frames"])
    w = TAU * t
    dip = math.sin(2 * w)
    for name, k in (("neck1", .012), ("neck2", .018), ("head", .030)):
        turn[name] = ry(k * dip - (.02 if name == "head" else 0)) @ turn[name]
    turn["jaw"] = turn["head"] @ ry(.09 + .07 * math.sin(2 * w + 1.2))
    for i in range(6):
        turn[f"tail{i + 1}"] = rz(.018 * i * math.sin(w - .5 * i)) @ turn[f"tail{i + 1}"]
    return turn, off + Vector((0, 0, .03 + .01 * dip)), feet


# ---------- being young: the grown clips, scaled to shorter bodies and made clumsy ----------
FRONT = ("chest", "neck1", "neck2", "head", "jaw", "arm_l", "arm_r", "hand_l", "hand_r")
REACH = {"eat": 0.0, "drink": 0.0, "rest": 0.0}              # set by settle(): how much further down each must go
SWAY = {"walk": .105, "run": .075, "stalk": .030}


def lean(turn, roll, pitch=0.0, yaw=0.0):
    """Tips the whole body over its feet; the head lags behind and tries to stay level, not quite managing."""
    for name in turn:
        k = {"hips": 1, "chest": .85, "neck1": .45, "neck2": .15, "head": -.25, "jaw": -.25}.get(name, .85 if name[0] in "ah" else .6)
        turn[name] = rz(yaw * k) @ rx(roll * k) @ ry(pitch * (1 if name in FRONT else .3)) @ turn[name]


def childlike(name, fn, frames):
    if not AGE:
        return fn

    def young(t):
        turn, off, feet = fn(t)
        off = off * K
        w = TAU * t
        if name in SWAY:
            a = AGE * SWAY[name]
            lean(turn, a * math.sin(w - .55), 0, .5 * a * math.sin(w - 1.2))
            off += Vector((0, 1.1 * a * math.sin(w - .6), -.55 * a * math.cos(2 * w - (2.2 if name == "run" else 1.0)))) * K
            nod = a * .75
            for n, lag, k in (("neck1", 1.7, .6), ("neck2", 2.1, .9), ("head", 2.7, .7), ("jaw", 2.7, .7)):
                turn[n] = ry(nod * k * math.sin(2 * w - lag)) @ turn[n]
            for i in range(6):
                turn[f"tail{i + 1}"] = rz(a * (.25 + .22 * i) * math.sin(w - .2 - .5 * i)) @ turn[f"tail{i + 1}"]
            for s, side in (("l", 1), ("r", -1)):             # little arms flap for balance
                flap = a * 3.2 * math.sin(2 * w - 1.4) + a * 1.5 * side * math.sin(w)
                turn["arm_" + s] = turn["arm_" + s] @ ry(-1.5 * a + flap)
                turn["hand_" + s] = turn["arm_" + s] @ ry(-1.5 * a + .8 * flap)
        elif name == "idle":
            tilt = curve([(.10, 0), (.24, .20), (.36, .17), (.50, 0), (.64, 0), (.76, -.18), (.88, 0)], t)
            for n, k in (("neck2", .3), ("head", 1), ("jaw", 1)):
                turn[n] = turn[n] @ rx(tilt * k * AGE)        # a curious tilt of the head
            slip = curve([(0, 0), (.50, 0), (.56, 1), (.66, .35), (.74, 0)], t) * AGE   # shifts its weight, tips too far, catches itself
            wob = math.sin(TAU * 7 * (t - .50))
            lean(turn, .10 * slip * wob, .05 * slip)
            off += Vector((0, .10 * slip * wob, -.10 * slip)) * K
        elif name in ("bite", "headbutt", "tail_swipe", "roar"):
            hit = {"bite": .47, "headbutt": .50, "tail_swipe": .50, "roar": .30}[name]
            slip = curve([(0, 0), (hit, 0), (hit + .14, 1), (hit + .30, .5), (1, 0)], t, False) * AGE   # thrown off balance by its own effort
            wob = math.sin(TAU * 2.5 * (t - hit) * frames / FPS)
            lean(turn, .10 * slip * wob, .03 * slip)
            off += Vector((0, .11 * slip * wob, -.05 * slip)) * K
        if name in ("eat", "drink"):
            e = REACH[name] * (min(1, max(0, curve(EAT["tracks"]["chest"], t * frames, False) / .38)) if name == "eat" else 1)
            for n in turn:
                k = {"hips": .3, "chest": .6, "neck1": .9, "neck2": 1, "head": .7, "jaw": .7}.get(n, .6 if n[0] in "ah" else 0)
                turn[n] = ry(e * k) @ turn[n]
        elif name == "rest":
            off.z += REACH["rest"]
        return turn, off, feet
    return young


def settle(scene, arm):
    """Finds how far a young one must bend to get its mouth to the ground, and how low its belly lies."""
    if not AGE:
        return
    ob = scene.objects["rex_game_body"]
    arm.animation_data_clear()
    ids = {g.index for g in ob.vertex_groups if g.name in ("head", "jaw")}
    face = np.array([sum(g.weight for g in v.groups if g.group in ids) > .5 for v in ob.data.vertices])
    legs = {g.index for g in ob.vertex_groups if g.name.split("_")[0] in ("shin", "meta", "toe")}
    foot = np.array([sum(g.weight for g in v.groups if g.group in legs) > .05 for v in ob.data.vertices])
    for name, at, part, lo, hi, want in (("eat", [f / EAT["frames"] for f in (21, 24, 27, 30, 36, 42)], face, -.5, .7, .03), ("drink", [0, .2, .4, .6, .8], face, -.5, .7, .02), ("rest", [.75], ~foot, 0, 1, .0)):
        if name == "rest":
            lo, hi = -.9 * K, .7 * K
        for _ in range(9):
            REACH[name] = (lo + hi) / 2
            z = 9
            for t in at:
                Body(arm).pose(*CLIPS[name][0](t))
                bpy.context.view_layer.update()
                z = min(z, R["posed"](ob)[part, 2].min())
            deeper = z > want
            if name == "rest":
                lo, hi = (lo, REACH[name]) if deeper else (REACH[name], hi)
            else:
                lo, hi = (REACH[name], hi) if deeper else (lo, REACH[name])
        print("DONE settle", name, round(REACH[name], 3), "lowest", round(float(z), 3), flush=True)


# ---------- begging: only the young do these ----------
def limp(f, frames, g, feet_at):
    """Shared by the leaps: tracks as in action(), but the feet have their own paths and the arms flap."""
    turn, off, _ = action(dict(frames=frames, tracks=g), f / frames)
    at = lambda k: curve(g[k], f, False) if k in g else 0
    for s, side in (("l", 1), ("r", -1)):
        out = at("flap")
        turn["arm_" + s] = turn["arm_" + s] @ rx(side * .8 * out) @ ry(-.5 * out)
        turn["hand_" + s] = turn["arm_" + s] @ rx(side * .5 * at("wrist")) @ ry(-.5 * at("wrist"))
    sway = at("sway")
    lean(turn, sway)
    off = off * K + Vector((0, at("hy"), 0)) * K
    _, _, stood = idle(0)
    feet = {}
    for s, side in (("l", 1), ("r", -1)):
        dx, dy, dz, heel, toe = feet_at(s)
        p, meta, _ = stood[s]
        blend = min(1, min(f, frames - f) / 3)
        q, bent = p + Vector((dx, dy * side, dz)) * K, rz(OUT * side * blend) @ ry(toe)
        claw = Vector((CLAW.x, CLAW.y * side, CLAW.z))
        q.z += max(0, claw.z - (bent @ claw).z - (q.z - p.z))       # claws never go through the ground: the foot peels up off them
        feet[s] = (q, ry(heel) @ meta, bent)
    return turn, off, feet


JUMP = dict(frames=26, tracks=dict(        # squats, springs straight up with its legs tucked, lands too hard and sits back
    hx=[(0, 0), (6, -.10), (9, .16), (13, .12), (17, -.06), (20, -.16), (26, 0)],
    hz=[(0, 0), (6, -.62), (8, -.05), (12.5, 1.25), (16.5, .02), (19, -.74), (22.5, .06), (26, 0)],
    hips=[(0, 0), (6, .22), (9, -.22), (13, -.05), (17, .10), (19, .24), (23, -.06), (26, 0)],
    chest=[(0, 0), (6, .20), (9, -.18), (13, -.10), (17, .08), (19.5, .28), (23, -.06), (26, 0)],
    neck1=[(0, 0), (6, .10), (9, -.30), (13, -.26), (17, -.12), (20, .34), (23.5, -.10), (26, 0)],
    neck2=[(0, 0), (6, -.10), (9, -.34), (13, -.30), (17, -.20), (20.5, .30), (24, -.10), (26, 0)],
    head=[(0, 0), (6, -.30), (10, -.20), (13, -.28), (17, -.10), (21, .26), (24, -.08), (26, 0)],
    jaw=[(0, 0), (26, 0)], yaw=[(0, 0), (26, 0)], roll=[(0, 0), (13, .10), (20, -.12), (26, 0)],
    tail=[(0, 0), (6, -.10), (10, .22), (14, .02), (18, -.24), (22, .10), (26, 0)], arms=[(0, 0), (6, .35), (10, -.5), (19, .2), (26, 0)],
    flap=[(0, 0), (6, -.2), (9, 1.1), (11.5, .1), (14, 1.2), (16.5, .2), (19, .9), (26, 0)], wrist=[(0, 0), (7, -.2), (10, 1), (12.5, 0), (15, 1), (17.5, 0), (20, .7), (26, 0)],
    sway=[(0, 0), (13, .07), (18, .02), (20.5, -.14), (23.5, .06), (26, 0)], hy=[(0, 0), (17, 0), (20.5, .12), (23.5, -.05), (26, 0)]))
AIR = [(0, 0), (7.4, 0), (9, .34), (12.5, 1.70), (15.2, .52), (16.5, 0), (26, 0)]


def jump(t):
    f = t * JUMP["frames"]

    def feet_at(s):
        q = f + (.5 if s == "l" else -.3) if 7 < f < 18 else f      # not quite together
        up = curve(AIR, q, False)
        tuck = min(1, up / 1.4)
        return (.10 * tuck + curve([(0, 0), (15, 0), (16.5, .10), (22, .10), (26, 0)], q, False), .16 * curve([(0, 0), (9, 0), (16.5, 1), (22, 1), (26, 0)], q, False), up,
                curve([(0, 0), (6, .12), (8, .85), (12, .95), (15, .1), (16.5, -.10), (19, .10), (26, 0)], q, False), curve([(0, 0), (6.5, 0), (7.6, .3), (9, .9), (13, .7), (16, -.1), (17, 0), (26, 0)], q, False))
    return limp(f, JUMP["frames"], JUMP["tracks"], feet_at)


# Two hurried steps, the right toe catches, it pitches on to its chest, saves itself with a wide lunge and staggers upright.
STUMBLE = dict(frames=36, speed=2.6, tracks=dict(
    hx=[(0, 0), (5, .10), (11, .34), (16, .62), (21, .28), (27, -.10), (36, 0)],
    hz=[(0, 0), (3, .06), (6, -.10), (11, -.42), (16, -.80), (20, -.52), (25, .04), (30, -.12), (36, 0)],
    hips=[(0, 0), (6, .08), (11, .34), (16, .48), (21, .16), (26, -.12), (31, .03), (36, 0)],
    chest=[(0, 0), (6, .06), (11, .30), (16, .42), (21, .14), (26, -.14), (31, .03), (36, 0)],
    neck1=[(0, 0), (6, -.06), (11, -.02), (15.5, .22), (20, -.18), (26, -.16), (31, .05), (36, 0)],
    neck2=[(0, 0), (6, -.06), (11, -.30), (15.5, -.05), (20, -.30), (26, -.10), (31, .06), (36, 0)],
    head=[(0, 0), (6, 0), (11, -.52), (16, -.50), (19, -.10), (23, .22), (28, -.10), (36, 0)],
    jaw=[(0, 0), (36, 0)], yaw=[(0, 0), (11, .10), (17, -.10), (23, .28), (26, -.26), (29, .16), (32, -.06), (36, 0)],
    roll=[(0, 0), (12, .14), (18, -.16), (24, .16), (28, -.10), (36, 0)],
    tail=[(0, 0), (6, 0), (11, .30), (16, .44), (22, -.18), (28, .10), (36, 0)], arms=[(0, 0), (8, .2), (12, -.7), (18, -.5), (24, .3), (36, 0)],
    flap=[(0, 0), (7, .3), (11, 1.4), (14, .5), (17, 1.5), (20, .4), (23, 1.2), (27, .2), (30, .5), (36, 0)], wrist=[(0, 0), (8, .1), (12, 1), (15, .2), (18, 1.1), (21, .1), (24, .8), (36, 0)],
    sway=[(0, 0), (6, .08), (12, -.13), (18, .16), (24, -.17), (29, .10), (33, -.03), (36, 0)], hy=[(0, 0), (6, .05), (12, -.14), (18, .10), (24, -.16), (29, .06), (36, 0)]))
_GO = STUMBLE["speed"] * STUMBLE["frames"] / FPS                      # how far it gets, in its own metres
STEPS = {   # each foot: (lifts, lands, how far along it lands, how high, how wide)
    "l": [(0, 5, .30, .42, .1), (12.5, 18, .74, .70, .55), (27, 32, 1.0, .30, 0)],
    "r": [(4.5, 9.5, .27, .16, .1), (10.5, 14, .52, .34, .35), (20.5, 26, .97, .55, .30), (31.5, 35, 1.0, .10, 0)]}


def stumble(t):
    f = t * STUMBLE["frames"]

    def feet_at(s):
        x, wide, up, heel, toe = 0, 0, 0, 0, 0
        for a, b, far, high, w in STEPS[s]:
            if f >= b:
                x, wide = far, w
            elif f > a:
                u = (f - a) / (b - a)
                e = u * u * (3 - 2 * u)
                x, wide = x + (far - x) * e, wide + (w - wide) * e
                up = high * math.sin(math.pi * u) ** .8
                heel, toe = .85 * math.sin(math.pi * min(1, u * 1.15)) - .15 * u * math.sin(math.pi * u), .7 * math.sin(math.pi * u) * (1 - u)
        return (x * _GO - STUMBLE["speed"] * f / FPS) / K, wide, up / K, heel, toe
    return limp(f, STUMBLE["frames"], STUMBLE["tracks"], feet_at)


CLIPS = {"walk": (walk, WALK["frames"], WALK["speed"]), "run": (run, RUN["frames"], RUN["speed"]), "idle": (idle, IDLE["frames"], 0),
         "bite": (lambda t: action(BITE, t), BITE["frames"], 0), "eat": (lambda t: action(EAT, t), EAT["frames"], 0),
         "roar": (lambda t: action(ROAR, t, rumble), ROAR["frames"], 0),
         "headbutt": (lambda t: action(HEADBUTT, t), HEADBUTT["frames"], 0), "tail_swipe": (tail_swipe, TAIL_FRAMES, 0), "stalk": (stalk, STALK["frames"], STALK["speed"]),
         "crouch": (crouch, 96, 0), "rest": (rest, 120, 0), "drink": (drink, 48, 0)}
if not AGE:
    CLIPS["trudge"] = (trudge, TRUDGE["frames"], TRUDGE["speed"])
else:
    CLIPS["jump"], CLIPS["stumble"] = (jump, JUMP["frames"], 0), (stumble, STUMBLE["frames"], 0)
CLIPS = {n: (childlike(n, fn, frames), frames, speed) for n, (fn, frames, speed) in CLIPS.items()}
LOOPS = {"walk": WALK, "run": RUN, "idle": IDLE, "stalk": STALK, "trudge": TRUDGE, "crouch": {}, "rest": {}, "drink": {}}


def make(arm, name):
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    fn, frames, _ = CLIPS[name]
    body = Body(arm)
    for f in range(frames + 1):
        body.pose(*fn(f / frames), frame=f)
    act.use_frame_range, act.frame_start, act.frame_end, act.use_cyclic = True, 0, frames, name in LOOPS
    return body.short


def check(scene, arm, name, short):
    """Do planted feet stay put, does anything sink into the ground, does the loop close, is the motion smooth?"""
    fn, frames, speed = CLIPS[name]
    ob, coat = scene.objects["rex_game_body"], scene.objects["rex_game_feathers"]
    claws, teeth = scene.objects["rex_game_claws"], scene.objects["rex_game_teeth"]
    more = [scene.objects[n] for n in ("rex_game_feet", "rex_game_toeclaws") if n in scene.objects]
    kept, held = np.ones(len(ob.data.vertices), bool), np.ones(len(claws.data.vertices), bool)
    if more:                                                 # the old feet are still in there, but nobody sees them
        kept = np.array([d.value == 0 for d in ob.data.attributes["old_foot"].data])
        held = R["coords"](claws.data)[:, 2] > .5 * K
    jaws = []
    pose, low, high, marks = [], [], [], {"l": [], "r": []}
    for f in range(frames + 1):
        scene.frame_set(f)
        c = np.concatenate([R["posed"](ob)[kept], R["posed"](claws)[held]] + [R["posed"](o) for o in more])
        h, j = (arm.pose.bones[n].matrix.to_3x3() @ arm.data.bones[n].matrix_local.to_3x3().inverted() for n in ("head", "jaw"))
        jaws.append((h.inverted() @ j).to_euler().y)
        low.append(R["posed"](teeth)[:, 2].min())
        low[-1] = min(low[-1], c[:, 2].min())
        for s in marks:
            side = c[:, 1] > 0 if s == "l" else c[:, 1] < 0
            foot = c[side & (c[:, 2] < 1)]
            marks[s].append(foot[:, 2].min())
        pose.append([v for b in arm.pose.bones for v in (*b.head, *b.tail)])
    P = np.array(pose).reshape(frames + 1, -1, 3)
    ids = [b.name for b in arm.pose.bones]
    slide = 0
    for s, shift in (("l", 0), ("r", .5)):
        ball = P[:, ids.index("toe_" + s) * 2]
        for f in range(frames):
            a, b = [(f / frames + shift) % 1, ((f + 1) / frames + shift) % 1]
            if speed == 0 or (.0 <= a < b <= LOOPS[name]["flat"]):
                slide = max(slide, abs(np.hypot(*(ball[f + 1] - ball[f])[:2]) - speed / FPS))
    V = np.diff(np.concatenate([P[:-1], P[:2]]), axis=0)
    jerk = np.linalg.norm(np.diff(V, axis=0), axis=2)
    k = np.unravel_index(jerk.argmax(), jerk.shape)
    print("DONE check", name, "frames", frames, "slide mm/frame", round(slide * 1000, 2), "lowest mm", round(min(low) * 1000), "at", int(np.argmin(low)),
          "loop gap mm", round(float(abs(P[0] - P[-1]).max()) * 1000, 3), "leg too short mm", round(short * 1000, 1),
          "roughest", ids[k[1] // 2], "frame", int(k[0]) + 1, round(float(jerk.max()) * 1000), "mm;",
          "mouth", round(min(jaws), 3), "to", round(max(jaws), 3), "head height travel mm", round(float(np.ptp(P[:, ids.index("head") * 2, 2])) * 1000), flush=True)
    if name == "tail_swipe":
        tip = P[:, ids.index("tail6") * 2 + 1]
        v = np.linalg.norm(np.diff(tip, axis=0), axis=1) * FPS
        print("DONE tail tip: right", round(tip[:, 1].min(), 2), "left", round(tip[:, 1].max(), 2), "m, fastest", round(v.max(), 1), "m/s at frame", int(v.argmax()),
              "height", round(tip[:, 2].min(), 2), "to", round(tip[:, 2].max(), 2), flush=True)
    if speed:
        for s in marks:
            print("DONE ground gap", s, [round(v * 1000) for v in marks[s]], flush=True)


# ---------- pictures ----------
def stage(scene, samples, width, name):
    C = R["tools"]("build_rex_colours")
    C["WIDTH"] = width
    cam = C["studio"](scene, samples)
    r = scene.render
    r.resolution_x, r.resolution_y = width, round(width * .5625 / 2) * 2
    r.use_persistent_data = True
    # lines on the ground, one per step, so any sliding would show
    m = bpy.data.materials.new("lines")
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.12, .115, .10, 1)
    gap = CLIPS[name][2] * CLIPS[name][1] / FPS / 2 or 1.8
    v, f = [], []
    for i in range(-14, 15):
        v += [(i * gap + dx, y, .002) for dx, y in ((-.03, -14), (.03, -14), (.03, 14), (-.03, 14))]
        f.append(tuple(range(len(v) - 4, len(v))))
    me = bpy.data.meshes.new("lines")
    me.from_pydata(v, [], f)
    me.materials.append(m)
    scene.collection.objects.link(bpy.data.objects.new("lines", me))
    return cam


ANGLES = {"behind": ((-.62, 1, .42), 11.8, (-1.4, 0, 2.0)), "wide": ((.55, 1, .14), 11.6, (.1, 0, 2.35)), "side": ((.12, 1, .10), 9.6, (-.95, 0, 2.05)), "front": ((1, .42, .16), 9.6, (.2, 0, 2.2)), "hero": ((.80, 1, .22), 10.4, (-.45, 0, 2.05))}


def aim(cam, view, x):
    d, dist, loc = ANGLES[view]
    d, dist, loc = Vector(d).normalized(), dist * (1 + .22 * AGE), (loc[0] + .5 * AGE, 0, loc[2] + .75 * AGE)
    cam.location, cam.rotation_euler = Vector(loc) + d * dist + Vector((x, 0, 0)), d.to_track_quat("Z", "Y").to_euler()


def shoot(scene, arm, cam, name, view, frame, path):
    fn, frames, speed = CLIPS[name]
    scene.frame_set(frame)
    arm.location.x = speed * frame / FPS                     # walks over the lines, with the camera alongside
    aim(cam, view, arm.location.x)
    bpy.context.view_layer.update()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def pixels(path):
    img = bpy.data.images.load(path)
    a = np.empty(len(img.pixels), "f")
    img.pixels.foreach_get(a)
    a = a.reshape(img.size[1], img.size[0], 4)
    bpy.data.images.remove(img)
    return a


def main(out, mode, names, save):
    clock = time.time()
    say = lambda *a: print("DONE", *a, round(time.time() - clock, 1), flush=True)
    os.makedirs(out, exist_ok=True)
    scene = bpy.data.scenes["rex_game"]
    bpy.context.window.scene = scene
    scene.render.fps = FPS
    arm = scene.objects[R["RIG"]]
    settle(scene, arm)
    for name in CLIPS:
        short = make(arm, name)
        if name in names:
            check(scene, arm, name, short)
    arm["walk_speed"], arm["run_speed"], arm["stalk_speed"] = WALK["speed"], RUN["speed"], STALK["speed"]
    say("made")
    if save:
        arm.animation_data.action = bpy.data.actions["walk"]
        scene.frame_start, scene.frame_end = 0, WALK["frames"] - 1
        scene.frame_set(0)
        R["tools"]("build_rex_feathers")["save_portable"](save)
        say("saved")
    if mode == "none":
        return
    width = int(os.environ.get("REX_WIDTH", 420))
    cam = stage(scene, int(os.environ.get("REX_SAMPLES", 3)), width, names[0])
    views = os.environ.get("REX_VIEWS", "side").split(",")
    for name in names:
        arm.animation_data.action = bpy.data.actions[name]
        frames = CLIPS[name][1]
        if mode == "sheet":
            for view in views:
                shots = []
                for i in range(8):
                    p = os.path.join(out, "tile.png")
                    shoot(scene, arm, cam, name, view, round(frames * i / 8), p)
                    shots.append(pixels(p))
                grid = np.concatenate([np.concatenate(shots[i:i + 2], 1) for i in (6, 4, 2, 0)], 0)
                img = bpy.data.images.new("sheet", grid.shape[1], grid.shape[0])
                img.pixels.foreach_set(grid.ravel())
                img.filepath_raw, img.file_format = os.path.join(out, f"{name}_{view}_sheet.png"), "PNG"
                img.save()
                say("sheet", name, view)
        else:
            each = int(os.environ.get("REX_EVERY", 1))
            for view in views:
                d = os.path.join(out, f"{name}_{view}")
                os.makedirs(d, exist_ok=True)
                for n, f in enumerate(range(0, frames, each)):
                    p = os.path.join(d, f"{n:04d}.png")
                    if not os.path.isfile(p):
                        shoot(scene, arm, cam, name, view, f, p)
                say("frames", name, view)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    main(a[0], a[1], (a[2] if len(a) > 2 else "walk,idle").split(","), a[3] if len(a) > 3 else None)
