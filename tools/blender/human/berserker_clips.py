"""0.75: the Berserker's own clips, on the 1x town rig (build_berserker.py `clips` exports them to berserker_anims.glb;
the rig is the town's, so the game can play them on z_rip_berserker or any other infected).

  bz_idle   2.0 s loop   crouched on all fours: palms flat under the shoulders, knees bent wide, the torso low and
                         near level, the head up and cocked, twitching now and then
  bz_run    0.5 s loop   a four-limbed bound: the hands reach and land one just after the other, the feet land under
                         him and drive out behind, a flight after each; in place (the game moves him RUN_SPEED m/s)
  bz_wind   0.47 s loop  the leap coming: compressed low on all fours, the haunches loaded, trembling
  bz_leap   0.5 s loop   in the air: stretched out, the arms reaching ahead, the legs trailing
  bz_land   0.4 s        down on the hands, then the feet, absorbing it, up into the idle crouch
  bz_swipe  0.7 s        up off the floor a little, the right arm high and raking down, back down onto it
  bz_hit    0.37 s       the head and chest snapped back, back into the crouch (hands and feet stay down)
  bz_cling  1.6 s loop   splayed flat, face down (on a wall the game lays the figure's up along the wall's normal),
                         still, breathing, the head lifting and turning
  bz_crawl  1.0 s loop   the same splay, the limbs reaching and pulling in diagonal pairs, in place (CRAWL_SPEED m/s)

Unlike the Lucky and Heavy-arm clips (turns on the idle pose), these are posed from the rest pose with two-bone IK:
each hand and foot is put where it should be, and on a contact frame the deformed mesh is measured and the limb moved
until its lowest vertex lies on the floor (z = 0); a hand or foot in the air is kept off it. The torso takes turns as
in heavyarm_clips (crawl_clips.pose_at): "f" flexion (a bone pointing up tilts back), "s" out to its side, "t" about
the standing body's long axis, "r" a roll toward the body's right; the head is aimed (its face pitch is solved).

The figure faces -Y, its origin on the floor between its hands and feet (hips ~0.2 m behind it, shoulders ~0.25 m
ahead). Elbows bow out and knees splay wide: with the elbows out, a hand turned flat on the floor needs no wrist twist.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import crawl_clips as cc
import heavyarm_clips as hc

FPS = 30
BASES = []
RUN_SPEED = 5.5        # m/s the game moves the run at (the planted hands and feet slide back at this speed)
CRAWL_SPEED = 0.55     # m/s for the crawl
NAMES = ["bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_land", "bz_swipe", "bz_hit", "bz_cling", "bz_crawl"]
LOOPS = {"bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_cling", "bz_crawl"}
LIMBS = ["hand.L", "hand.R", "foot.L", "foot.R"]
CLEAR = 0.006          # a lifted hand or foot is kept at least this far off the floor
ZOFF = {"hand.L": 0.04, "hand.R": 0.04, "foot.L": 0.025, "foot.R": 0.025}
ZOFF_RANGE = {"hand": (0.0, 0.10), "foot": (0.0, 0.07)}
DEBUG = False          # True prints a few solved poses per clip (joint positions, reach, contacts)
Z = Vector((0.0, 0.0, 1.0))


# ---------------------------------------------------------------- the rig

class Rig:
    def __init__(self, arm, body):
        self.arm, self.body = arm, body
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
        self.length = {b.name: b.length for b in arm.data.bones}
        self.order = [pb.name for pb in cc.depth_order(arm)]
        names = {g.index: g.name for g in body.vertex_groups}
        n = len(body.data.vertices)
        w = {}
        for v in body.data.vertices:
            for g in v.groups:
                w.setdefault(names[g.group], np.zeros(n, np.float32))[v.index] = g.weight
        zero = np.zeros(n, np.float32)
        self.ends = {}
        for s in "LR":
            self.ends["hand." + s] = np.where(w.get("hand." + s, zero) > 0.05)[0]
            self.ends["foot." + s] = np.where(w.get("foot." + s, zero) + w.get("toe." + s, zero) > 0.05)[0]
        others = np.ones(n, bool)
        for idx in self.ends.values():
            others[idx] = False
        self.others = np.where(others)[0]
        # Each limb's lowest-vertex correction, carried from frame to frame (wrist / ball of the foot above the floor).
        self.zoff = dict(ZOFF)

    def head(self, b):
        return self.rest[b].translation.copy()


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def basis3(y, n):
    y = y.normalized()
    n = (n - y * n.dot(y)).normalized()
    return Matrix((y.cross(n), y, n)).transposed()


def orient(rig, bone, direction, sec, sec_rest, at):
    """The bone's pose matrix: its length along `direction`, the rest axis `sec_rest` turned to `sec`, head at `at`."""
    rr = rig.rest[bone].to_3x3()
    local = basis3(Vector((0.0, 1.0, 0.0)), rr.inverted() @ sec_rest)
    m = (basis3(direction, sec) @ local.inverted()).to_4x4()
    m.translation = at
    return m


def two_bone(s, w, l1, l2, pole):
    d = w - s
    want = d.length
    dn = d / max(want, 1e-6)
    dist = min(max(want, abs(l1 - l2) + 1e-3), l1 + l2 - 1e-4)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    r = math.sqrt(max(l1 * l1 - a * a, 0.0))
    p = pole - dn * pole.dot(dn)
    p.normalize()
    e = s + dn * a + p * r
    return e, s + dn * dist, p.cross(dn).normalized(), want / (l1 + l2)


ARM_SEC = {"L": Vector((0.0, 0.0, -1.0)), "R": Vector((0.0, 0.0, 1.0))}   # the elbow's hinge in the T pose
LEG_SEC = Vector((1.0, 0.0, 0.0))                                           # the knee's (and ankle's) hinge
PALM = Vector((0.0, 0.0, -1.0))                                             # the palms face down in the T pose


def hand_axes(spec, sx):
    """(direction, palm) of a hand from its pitch (up from level), heading out from forward and roll."""
    out = math.radians(spec.get("out", 0.0))
    fwd = Vector((sx * math.sin(out), -math.cos(out), 0.0))
    lat = Z.cross(fwd)
    th = math.radians(spec.get("pitch", 0.0))
    d = fwd * math.cos(th) + Z * math.sin(th)
    palm = lat.cross(d)
    roll = spec.get("roll", 0.0)
    if roll:
        palm = Matrix.Rotation(math.radians(sx * roll), 3, d) @ palm
    return d, palm


def foot_axes(spec, sx):
    out = math.radians(spec.get("out", 0.0))
    fwd = Vector((sx * math.sin(out), -math.cos(out), 0.0))
    lat = Z.cross(fwd)
    p, q = math.radians(spec.get("pitch", 23.0)), math.radians(spec.get("toe", 4.0))
    return fwd * math.cos(p) - Z * math.sin(p), fwd * math.cos(q) - Z * math.sin(q), lat


def solve(rig, P, extra):
    """Pose spec -> ({bone: armature-space matrix}, {limb: reach as a fraction of the limb's length})."""
    hips0 = rig.head("hips")
    R = rz(P.get("yaw", 0.0)) @ cc.rot(cc.RIGHT, -P["lean"]) @ cc.rot(cc.UP, P.get("roll", 0.0))
    root = Matrix.Translation(Vector(P["hips"]) - hips0) @ cc.about(hips0, R)
    C = {"root": root, "hips": root}
    for b in ("spine", "chest", "shoulder.L", "shoulder.R"):
        C[b] = C[rig.parent[b]] @ cc.about(rig.head(b), hc.turn(b, P.get(b, {})))
    # The head aimed: neck and head extended together until the face is at the pitch wanted, then turned.
    look = P.get("look", {})
    share = look.get("share", 0.55)
    want = look.get("pitch", -10.0)
    ext = 60.0

    def neck_head(e):
        cn = C["chest"] @ cc.about(rig.head("neck"), cc.flex(e * share))
        return cn, cn @ cc.about(rig.head("head"), cc.flex(e * (1.0 - share)))

    for _ in range(5):
        cn, ch = neck_head(ext)
        face = (ch.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
        ext += want - math.degrees(math.asin(max(-1.0, min(1.0, face.z))))
        ext = max(-40.0, min(135.0, ext))
    cn, ch = neck_head(ext)
    yaw, roll = look.get("yaw", 0.0), look.get("roll", 0.0)
    pn = cn @ rig.head("neck")
    cn = cc.about(pn, rz(yaw * 0.35)) @ cn
    ch = cn @ cc.about(rig.head("head"), cc.flex(ext * (1.0 - share)))
    ph = ch @ rig.head("head")
    face = (ch.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
    ch = cc.about(ph, rz(yaw * 0.65) @ Matrix.Rotation(math.radians(roll), 4, face)) @ ch
    C["neck"], C["head"] = cn, ch
    M = {b: C[b] @ rig.rest[b] for b in C}
    reach = {}
    for key in LIMBS:
        spec = P["limbs"][key]
        s = key[-1]
        sx = 1.0 if s == "L" else -1.0
        x, y = spec["at"]
        z = rig.zoff[key] + spec.get("lift", 0.0) + extra.get(key, 0.0)
        pole = Vector(spec["pole"])
        if key.startswith("hand"):
            up, lo = "upper_arm." + s, "forearm." + s
            sh = C["shoulder." + s] @ rig.head(up)
            e, w, h, reach[key] = two_bone(sh, Vector((x, y, z)), rig.length[up], rig.length[lo], pole)
            M[up] = orient(rig, up, e - sh, h, ARM_SEC[s], sh)
            M[lo] = orient(rig, lo, w - e, h, ARM_SEC[s], e)
            d, palm = hand_axes(spec, sx)
            M[key] = orient(rig, key, d, palm, PALM, w)
            wb = "weapon." + s
            if wb in rig.rest:
                M[wb] = M[key] @ rig.rest[key].inverted() @ rig.rest[wb]
        else:
            th, sn, toe = "thigh." + s, "shin." + s, "toe." + s
            hip = C["hips"] @ rig.head(th)
            fd, td, lat = foot_axes(spec, sx)
            ankle = Vector((x, y, z)) - fd * rig.length[key]
            k, a, h, reach[key] = two_bone(hip, ankle, rig.length[th], rig.length[sn], pole)
            M[th] = orient(rig, th, k - hip, h, LEG_SEC, hip)
            M[sn] = orient(rig, sn, a - k, h, LEG_SEC, k)
            M[key] = orient(rig, key, fd, lat, LEG_SEC, a)
            M[toe] = orient(rig, toe, td, lat, LEG_SEC, a + fd * rig.length[key])
    for b in rig.order:          # anything left (none on the town rig) rides its parent
        if b not in M:
            p = rig.parent[b]
            M[b] = M[p] @ rig.rest[p].inverted() @ rig.rest[b] if p else rig.rest[b].copy()
    return M, reach


def apply(rig, M):
    vals = {}
    for name in rig.order:
        p = rig.parent[name]
        if p is None:
            basis = rig.rest[name].inverted() @ M[name]
        else:
            basis = (rig.rest[p].inverted() @ rig.rest[name]).inverted() @ M[p].inverted() @ M[name]
        loc, q, _s = basis.decompose()
        pb = rig.arm.pose.bones[name]
        pb.rotation_mode = "QUATERNION"
        pb.location, pb.rotation_quaternion, pb.scale = loc, q, (1.0, 1.0, 1.0)
        vals[name] = (loc.copy(), q.copy())
    return vals


def is_planted(spec):
    return spec.get("plant", True) and spec.get("lift", 0.0) <= 1e-4


def measure(rig):
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    ob = rig.body.evaluated_get(deps)
    me = ob.to_mesh()
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    ob.to_mesh_clear()
    co = co.reshape(-1, 3) @ np.array(rig.body.matrix_world.to_3x3(), np.float32).T
    co += np.array(rig.body.matrix_world.translation, np.float32)
    out = {k: float(co[idx, 2].min()) for k, idx in rig.ends.items()}
    out["body"] = float(co[rig.others, 2].min())
    return out


# ---------------------------------------------------------------- baking

def bake(rig, name, length_s, sample, loop):
    """`sample(t)` -> pose spec; each frame solved, its contacts measured on the mesh and corrected, then keyed."""
    frames = int(round(length_s * FPS))
    ad = rig.arm.animation_data or rig.arm.animation_data_create()
    ad.action = None
    stats = {k: dict(bone=[], tip=[], mesh_plant=[], mesh_air=[], reach=0.0) for k in LIMBS}
    stats["body_min"] = 9.0
    rig.zoff = dict(ZOFF)
    keyed = []
    short = []
    for f in range(frames + 1):
        P = sample(f / FPS)
        extra = {}
        for _it in range(8):
            M, reach = solve(rig, P, extra)
            apply(rig, M)
            m = measure(rig)
            worst = 0.0
            for key in LIMBS:
                planted = is_planted(P["limbs"][key])
                if planted and reach[key] < 0.999:
                    lo, hi = ZOFF_RANGE[key[:4]]
                    z0 = rig.zoff[key]
                    rig.zoff[key] = min(max(z0 - m[key], lo), hi)
                    dz = rig.zoff[key] - z0
                elif planted and m[key] < 0.0:
                    dz = -m[key]
                    extra[key] = extra.get(key, 0.0) + dz
                elif planted:
                    dz = 0.0
                elif m[key] < CLEAR:
                    dz = CLEAR - m[key]
                    extra[key] = extra.get(key, 0.0) + dz
                else:
                    dz = 0.0
                worst = max(worst, abs(dz))
            if worst < 0.0004:
                break
        M, reach = solve(rig, P, extra)
        vals = apply(rig, M)
        m = measure(rig)
        keyed.append(vals)
        if DEBUG and (f % max(1, frames // 4) == 0):
            print("POSE", name, f, "shoulder", tuple(round(c, 3) for c in M["upper_arm.L"].translation),
                  "hip", tuple(round(c, 3) for c in M["thigh.L"].translation),
                  "head", tuple(round(c, 3) for c in M["head"].translation),
                  "reach", {k: round(v, 2) for k, v in reach.items()}, "mesh", {k: round(v, 3) for k, v in m.items()})
        for key in LIMBS:
            if is_planted(P["limbs"][key]) and (reach[key] >= 0.999 or abs(m[key]) > 0.002):
                short.append((f, key, round(reach[key], 3), round(m[key], 4)))
        for key in LIMBS:
            st = stats[key]
            st["bone"].append(M[key].translation.z)
            tip = M["toe." + key[-1]].translation.z if key.startswith("foot") else (M[key] @ Vector((0.0, rig.length[key], 0.0))).z
            st["tip"].append(tip)
            (st["mesh_plant"] if is_planted(P["limbs"][key]) else st["mesh_air"]).append(m[key])
            st["reach"] = max(st["reach"], reach[key])
        stats["body_min"] = min(stats["body_min"], m["body"])
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    ad.action = act
    prev = {}
    for f, vals in enumerate(keyed):
        if loop and f == frames:
            vals = keyed[0]            # the loop closes exactly
        for bname, (loc, q) in vals.items():
            if bname in prev and prev[bname].dot(q) < 0.0:
                q = -q
            prev[bname] = q
            pb = rig.arm.pose.bones[bname]
            pb.location, pb.rotation_quaternion = loc, q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    ad.action = None
    summary = {"length": round(frames / FPS, 3), "loop": loop, "body_min_z": round(stats["body_min"], 4)}
    for key in LIMBS:
        st = stats[key]
        summary[key] = {
            "bone_z": [round(min(st["bone"]), 4), round(max(st["bone"]), 4)],
            "tip_z": [round(min(st["tip"]), 4), round(max(st["tip"]), 4)],
            "contact_frames": len(st["mesh_plant"]),
            "contact_mesh_z": [round(min(st["mesh_plant"]), 4), round(max(st["mesh_plant"]), 4)] if st["mesh_plant"] else None,
            "air_mesh_min_z": round(min(st["mesh_air"]), 4) if st["mesh_air"] else None,
            "max_reach": round(st["reach"], 3),
        }
    summary["contacts_missed"] = short
    if short:
        print("SHORT", name, short)
    print("CLIP", name, frames, summary)
    return act, summary


# ---------------------------------------------------------------- pose helpers

def hand(side, x, y, lift=0.0, pitch=10.0, out=14.0, roll=0.0, pole=(0.85, 0.30, 0.15), plant=None):
    s = 1.0 if side == "L" else -1.0
    return dict(at=(s * x, y), lift=lift, pitch=pitch, out=out, roll=roll, pole=(s * pole[0], pole[1], pole[2]),
                plant=(lift <= 1e-4) if plant is None else plant)


def foot(side, x, y, lift=0.0, pitch=50.0, toe=3.0, out=28.0, pole=(0.80, -0.45, 0.25), plant=None):
    s = 1.0 if side == "L" else -1.0
    return dict(at=(s * x, y), lift=lift, pitch=pitch, toe=toe, out=out, pole=(s * pole[0], pole[1], pole[2]),
                plant=(lift <= 1e-4) if plant is None else plant)


def lerp(a, b, k):
    if isinstance(a, dict):
        return {key: lerp(a[key], b[key], k) if key in b else a[key] for key in a}
    if isinstance(a, bool):
        return a if k < 0.5 else b
    if isinstance(a, (tuple, list)):
        return tuple(lerp(x, y, k) for x, y in zip(a, b))
    if isinstance(a, (int, float)):
        return a + (b - a) * k
    return a if k < 0.5 else b


def keyed(keys, t):
    for i in range(len(keys) - 1):
        t0, p0 = keys[i]
        t1, p1 = keys[i + 1]
        if t <= t1:
            return lerp(p0, p1, cc.smooth((t - t0) / max(t1 - t0, 1e-5)))
    return keys[-1][1]


def full(P):
    """Every torso key present (so poses lerp cleanly)."""
    out = dict(P)
    for b in ("spine", "chest", "shoulder.L", "shoulder.R"):
        out[b] = {k: out.get(b, {}).get(k, 0.0) for k in "fstr"}
    look = dict(pitch=-10.0, yaw=0.0, roll=0.0, share=0.55)
    look.update(P.get("look", {}))
    out["look"] = look
    out.setdefault("roll", 0.0)
    out.setdefault("yaw", 0.0)
    out["hips"] = tuple(out["hips"])
    return out


def shoulders(raise_=10.0, fwd=22.0):
    """Shoulder blades up (toward his back) and forward (toward the floor when he is down on all fours)."""
    return {"shoulder.L": {"s": raise_, "t": -fwd}, "shoulder.R": {"s": raise_, "t": fwd}}


def ptrack(keys, ph):
    """Periodic track over phase 0..1: keys [(phase, values, mode)]; the segment from a key is 'lin' or 'cr'."""
    n = len(keys)
    ph %= 1.0
    ps = [k[0] for k in keys]
    i = n - 1
    for j in range(n):
        if ps[j] <= ph:
            i = j
    p0 = ps[i]
    p1 = ps[(i + 1) % n] + (1.0 if i == n - 1 else 0.0)
    x = ph if ph >= p0 else ph + 1.0
    v0, v1 = keys[i][1], keys[(i + 1) % n][1]
    s = (x - p0) / max(p1 - p0, 1e-6)
    if keys[i][2] == "lin":
        return tuple(a + (b - a) * s for a, b in zip(v0, v1)), True
    pp = ps[i - 1] - (1.0 if i == 0 else 0.0)
    p2 = ps[(i + 2) % n] + (i + 2) // n
    vp, v2 = keys[i - 1][1], keys[(i + 2) % n][1]
    dt = p1 - p0
    h00, h10, h01, h11 = 2 * s ** 3 - 3 * s ** 2 + 1, s ** 3 - 2 * s ** 2 + s, -2 * s ** 3 + 3 * s ** 2, s ** 3 - s ** 2
    out = []
    for a, b, c, d in zip(vp, v0, v1, v2):
        m0 = (c - a) / max(p1 - pp, 1e-6)
        m1 = (d - b) / max(p2 - p0, 1e-6)
        out.append(h00 * b + h10 * dt * m0 + h01 * c + h11 * dt * m1)
    return tuple(out), False


def wave(ph, at, width):
    """A smooth bump (0..1..0) centred on phase `at`, `width` wide, periodic."""
    d = ((ph - at + 0.5) % 1.0) - 0.5
    return 0.5 + 0.5 * math.cos(min(abs(d) / (width * 0.5), 1.0) * math.pi)


# ---------------------------------------------------------------- the poses

def crouch(t=0.0, twitch=True):
    """The idle crouch."""
    b = math.sin(t / 2.0 * math.tau)
    jerk = 0.0
    if twitch:
        # Two sharp jerks of the head per 2 s loop, one each way, a slow cock between.
        jerk = math.sin(min(max((t - 0.55) / 0.12, 0.0), 1.0) * math.pi) - 0.8 * math.sin(min(max((t - 1.45) / 0.10, 0.0), 1.0) * math.pi)
    P = dict(hips=(0.0, 0.21, 0.52 + 0.006 * b), lean=80.0,
             spine={"f": -10.0 + 1.0 * b}, chest={"f": -10.0 + 2.0 * b},
             look=dict(pitch=-6.0 + 10.0 * jerk, yaw=8.0 * math.sin(t / 2.0 * math.tau) - 14.0 * jerk,
                       roll=16.0 + 22.0 * jerk))
    P.update(shoulders(12.0 + 2.0 * b, 24.0))
    P["limbs"] = {"hand.L": hand("L", 0.22, -0.31, pitch=HAND_FLAT), "hand.R": hand("R", 0.22, -0.31, pitch=HAND_FLAT),
                  "foot.L": foot("L", 0.27, 0.34, pitch=55.0), "foot.R": foot("R", 0.27, 0.34, pitch=55.0)}
    return full(P)


def wind_pose(t=0.0):
    sh = math.sin(t * 71.0) * 1.4 + math.sin(t * 113.0) * 0.8
    P = dict(hips=(0.0, 0.25 + 0.003 * sh, 0.43 + 0.004 * sh), lean=74.0 + 0.8 * sh,
             spine={"f": -16.0}, chest={"f": -12.0 + 1.2 * sh},
             look=dict(pitch=4.0 + 1.0 * sh, yaw=0.6 * sh, roll=3.0))
    P.update(shoulders(18.0 + sh, 30.0))
    P["limbs"] = {"hand.L": hand("L", 0.24, -0.29, pitch=HAND_FLAT), "hand.R": hand("R", 0.24, -0.29, pitch=HAND_FLAT),
                  "foot.L": foot("L", 0.28, 0.20, pitch=60.0, out=32.0), "foot.R": foot("R", 0.28, 0.20, pitch=60.0, out=32.0)}
    return full(P)


def leap_pose(t=0.0):
    w = math.sin(t / 0.5 * math.tau)
    P = dict(hips=(0.0, 0.26, 0.74), lean=86.0, spine={"f": 6.0}, chest={"f": 8.0 + w},
             look=dict(pitch=-4.0, roll=2.0 * w))
    P.update(shoulders(2.0, -6.0))
    P["limbs"] = {"hand.L": hand("L", 0.24, -0.80 + 0.02 * w, lift=0.26, pitch=-5.0, out=6.0, pole=(0.7, 0.6, 0.4)),
                  "hand.R": hand("R", 0.24, -0.78 - 0.02 * w, lift=0.23, pitch=-5.0, out=6.0, pole=(0.7, 0.6, 0.4)),
                  "foot.L": foot("L", 0.20, 1.09 - 0.02 * w, lift=0.44, pitch=150.0, toe=158.0, out=10.0,
                                 pole=(0.4, 0.2, -0.9)),
                  "foot.R": foot("R", 0.18, 1.06 + 0.02 * w, lift=0.40, pitch=146.0, toe=154.0, out=10.0,
                                 pole=(0.4, 0.2, -0.9))}
    return full(P)


def run_pose(t):
    """The bound, at phase t / 0.5 s. Hands down 0.00-0.18 (L) and 0.07-0.25 (R), feet 0.42-0.60 (L) and 0.48-0.66
    (R); a gathered flight between, an extended one after the feet push off."""
    ph = (t / RUN_LEN) % 1.0
    sweep = RUN_SPEED * RUN_LEN * 0.18
    P = {}
    gather = wave(ph, 0.33, 0.45)          # back rounded, hips drawn in
    stretch = wave(ph, 0.80, 0.40)         # back long, arms reaching, legs out behind
    fore = wave(ph, 0.10, 0.5)              # the hands' stance: the front end down on them
    P["hips"] = (0.0, 0.24 - 0.05 * gather + 0.04 * stretch,
                 0.72 + 0.03 * stretch - 0.03 * wave(ph, 0.53, 0.3) - 0.02 * fore)
    P["lean"] = 86.0 + 16.0 * fore - 6.0 * wave(ph, 0.55, 0.35)
    P["spine"] = {"f": -6.0 - 10.0 * gather + 8.0 * stretch}
    P["chest"] = {"f": -8.0 - 8.0 * gather + 8.0 * stretch, "t": 6.0 * math.sin(ph * math.tau)}
    P["look"] = dict(pitch=-4.0, yaw=0.0, roll=0.0)
    P.update(shoulders(12.0, 24.0 + 8.0 * fore - 10.0 * stretch))
    limbs = {}
    for side, off in (("L", 0.0), ("R", 0.07)):
        q = (ph - off) % 1.0
        keys = [(0.00, (0.20, -0.43, 0.00), "lin"),
                (0.18, (0.20, -0.43 + sweep, 0.00), "cr"),
                (0.30, (0.21, -0.02, 0.15), "cr"),
                (0.48, (0.21, -0.22, 0.28), "cr"),
                (0.68, (0.20, -0.48, 0.30), "cr"),
                (0.86, (0.19, -0.66, 0.20), "cr")]
        (x, y, lift), planted = ptrack(keys, q)
        pk = [(0.00, (HAND_FLAT,), "lin"), (0.12, (HAND_FLAT - 6.0,), "cr"), (0.18, (-35.0,), "cr"), (0.30, (-105.0,), "cr"),
              (0.50, (-75.0,), "cr"), (0.70, (-20.0,), "cr"), (0.88, (8.0,), "cr")]
        pitch = ptrack(pk, q)[0][0] if not planted or q > 0.12 else HAND_FLAT - 6.0 * q / 0.12
        limbs["hand." + side] = hand(side, x, y, lift=max(lift, 0.0), pitch=pitch, plant=planted)
    for side, off in (("L", 0.42), ("R", 0.48)):
        q = (ph - off) % 1.0
        keys = [(0.00, (0.24, 0.10, 0.00), "lin"),
                (0.18, (0.24, 0.10 + sweep, 0.00), "cr"),
                (0.32, (0.22, 0.78, 0.16), "cr"),
                (0.46, (0.20, 0.74, 0.30), "cr"),
                (0.66, (0.22, 0.40, 0.28), "cr"),
                (0.84, (0.25, 0.10, 0.18), "cr"),
                (0.94, (0.25, 0.04, 0.07), "cr")]
        (x, y, lift), planted = ptrack(keys, q)
        fk = [(0.00, (48.0, 3.0), "lin"), (0.12, (58.0, 3.0), "cr"), (0.18, (74.0, 3.0), "cr"),
              (0.32, (112.0, 80.0), "cr"), (0.46, (122.0, 110.0), "cr"), (0.66, (92.0, 70.0), "cr"),
              (0.84, (62.0, 30.0), "cr"), (0.94, (46.0, 8.0), "cr")]
        (pitch, toe), _ = ptrack(fk, q)
        if planted:
            toe = 3.0
        limbs["foot." + side] = foot(side, x, y, lift=max(lift, 0.0), pitch=pitch, toe=toe, plant=planted)
    P["limbs"] = limbs
    return full(P)


RUN_LEN = 0.5
HAND_FLAT = 22.0       # a planted hand's pitch: the heel of the palm and the curled fingertips both near the floor
CRAWL_LEN = 1.0


def splay(t, still):
    """Flat and splayed face down, hands ahead and out, the legs bent out like a frog's (the wall's plane is z = 0)."""
    ph = (t / (1.6 if still else CRAWL_LEN)) % 1.0
    breathe = math.sin(ph * math.tau)
    P = dict(hips=(0.0, 0.30, 0.24 + (0.006 * breathe if still else 0.0)), lean=90.0,
             spine={"f": -2.0 - 1.5 * breathe if still else -2.0}, chest={"f": 2.0 - 3.0 * breathe if still else 2.0})
    P.update(shoulders(16.0, 18.0))
    if still:
        look = smooth_look(ph)
        P["look"] = look
        P["limbs"] = {"hand.L": hand("L", 0.42, -0.46, pitch=HAND_FLAT, out=34.0, pole=(0.6, 0.1, 0.8)),
                      "hand.R": hand("R", 0.40, -0.40, pitch=HAND_FLAT, out=30.0, pole=(0.6, 0.1, 0.8)),
                      "foot.L": foot("L", 0.42, 0.78, pitch=40.0, out=55.0, pole=(0.75, -0.15, 0.65)),
                      "foot.R": foot("R", 0.40, 0.82, pitch=40.0, out=55.0, pole=(0.75, -0.15, 0.65))}
        return full(P)
    sweep = CRAWL_SPEED * CRAWL_LEN * 0.68
    limbs = {}
    # Diagonal pairs: the left hand with the right foot, then the right hand with the left foot.
    for key, side, off in (("hand", "L", 0.0), ("foot", "R", 0.04), ("hand", "R", 0.5), ("foot", "L", 0.54)):
        q = (ph - off) % 1.0
        if key == "hand":
            keys = [(0.00, (0.42, -0.62, 0.0), "lin"), (0.68, (0.42, -0.62 + sweep, 0.0), "cr"),
                    (0.84, (0.46, -0.44, 0.10), "cr")]
            (x, y, lift), planted = ptrack(keys, q)
            limbs["hand." + side] = hand(side, x, y, lift=max(lift, 0.0), pitch=HAND_FLAT if planted else -10.0, out=32.0,
                                         pole=(0.6, 0.1, 0.8), plant=planted)
        else:
            keys = [(0.00, (0.40, 0.62, 0.0), "lin"), (0.68, (0.40, 0.62 + sweep, 0.0), "cr"),
                    (0.84, (0.44, 0.78, 0.10), "cr")]
            (x, y, lift), planted = ptrack(keys, q)
            limbs["foot." + side] = foot(side, x, y, lift=max(lift, 0.0), pitch=40.0 if planted else 60.0,
                                         toe=3.0 if planted else 30.0, out=55.0, pole=(0.75, -0.15, 0.65), plant=planted)
    s2 = math.sin(ph * math.tau)
    P["chest"] = {"f": 2.0, "r": 7.0 * s2, "t": 4.0 * s2}
    P["spine"] = {"f": -2.0, "r": -5.0 * s2}
    P["yaw"] = 3.0 * s2
    P["hips"] = (0.0, 0.30, 0.24 + 0.01 * abs(s2))
    P["look"] = dict(pitch=-4.0, yaw=-6.0 * s2, roll=0.0)
    P["limbs"] = limbs
    return full(P)


def smooth_look(ph):
    """The cling's head: lifted, slowly turning to one side, back, then the other, a twitch at the turn."""
    yaw = 38.0 * math.sin(ph * math.tau) + 10.0 * math.sin(ph * math.tau * 3.0)
    return dict(pitch=-2.0 + 6.0 * math.sin(ph * math.tau * 2.0), yaw=yaw, roll=10.0 * math.sin(ph * math.tau + 1.0))


def swipe_up():
    P = crouch(0.0, False)
    P = dict(P, hips=(0.0, 0.29, 0.56), lean=62.0, spine={"f": -4.0, "s": 0.0, "t": 8.0, "r": 0.0},
             chest={"f": 0.0, "s": 0.0, "t": 16.0, "r": -4.0}, look=dict(pitch=-12.0, yaw=-6.0, roll=8.0, share=0.55))
    P.update({k: dict(v) for k, v in shoulders(20.0, 6.0).items()})
    P = full(P)
    P["shoulder.R"] = {"f": 0.0, "s": 34.0, "t": 0.0, "r": 0.0}
    P["limbs"] = dict(P["limbs"], **{"hand.R": hand("R", 0.30, -0.34, lift=0.80, pitch=60.0, out=40.0,
                                                  pole=(0.6, 0.6, 0.4)),
                                     "hand.L": hand("L", 0.20, -0.36, lift=0.10, pitch=-30.0, pole=(0.85, 0.3, 0.1))})
    return P


def swipe_rake(y, x, pitch, lean=86.0, chest_t=-14.0):
    """The right claw down on the floor ahead and to the left, raking back toward him."""
    P = crouch(0.0, False)
    P = dict(P, hips=(0.0, 0.23, 0.53), lean=lean, spine={"f": -10.0, "s": 0.0, "t": -8.0, "r": 0.0},
             chest={"f": -12.0, "s": 0.0, "t": chest_t, "r": 4.0}, look=dict(pitch=-14.0, yaw=8.0, roll=-6.0, share=0.55))
    P = full(P)
    P["limbs"] = dict(P["limbs"], **{"hand.R": hand("R", x, y, pitch=pitch, out=-20.0, pole=(0.8, 0.3, 0.3))})
    return P


def hit_pose():
    P = crouch(0.0, False)
    P = dict(P, hips=(0.0, 0.26, 0.50), lean=79.0, spine={"f": -3.0, "s": 0.0, "t": 0.0, "r": 0.0},
             chest={"f": 5.0, "s": 0.0, "t": 0.0, "r": 0.0}, look=dict(pitch=36.0, yaw=-12.0, roll=-16.0, share=0.45))
    P = full(P)
    return P


def land_hands():
    """The hands just down (the feet still in the air)."""
    P = crouch(0.0, False)
    L = leap_pose(0.0)
    P = dict(P, hips=(0.0, 0.25, 0.64), lean=92.0, spine={"f": -2.0, "s": 0.0, "t": 0.0, "r": 0.0},
             chest={"f": -4.0, "s": 0.0, "t": 0.0, "r": 0.0}, look=dict(pitch=-8.0, yaw=0.0, roll=0.0, share=0.55))
    P = full(P)
    P["limbs"] = dict(P["limbs"], **{"foot.L": dict(L["limbs"]["foot.L"], at=(0.24, 0.80), lift=0.16, pitch=95.0,
                                                    toe=70.0),
                                     "foot.R": dict(L["limbs"]["foot.R"], at=(-0.22, 0.78), lift=0.14, pitch=92.0,
                                                    toe=66.0)})
    return P


def absorb():
    P = crouch(0.0, False)
    P = dict(P, hips=(0.0, 0.23, 0.50), lean=80.0, spine={"f": -14.0, "s": 0.0, "t": 0.0, "r": 0.0},
             chest={"f": -12.0, "s": 0.0, "t": 0.0, "r": 0.0}, look=dict(pitch=-2.0, yaw=0.0, roll=6.0, share=0.55))
    return full(P)


# ---------------------------------------------------------------- the clips

def make_all(arm, body):
    rig = Rig(arm, body)
    made, facts = [], {}

    def add(name, length, fn, loop):
        act, summary = bake(rig, name, length, fn, loop)
        made.append(act)
        facts[name] = summary

    add("bz_idle", 2.0, lambda t: crouch(t), True)
    add("bz_run", RUN_LEN, run_pose, True)
    add("bz_wind", 0.45, wind_pose, True)
    add("bz_leap", 0.5, leap_pose, True)
    add("bz_land", 0.4, lambda t: keyed([(0.0, leap_pose(0.0)), (0.07, land_hands()), (0.15, dict(absorb(), limbs=dict(
        absorb()["limbs"]))), (0.24, absorb()), (0.4, crouch(0.0, False))], t), False)
    add("bz_swipe", 0.7, lambda t: keyed([(0.0, crouch(0.0, False)), (0.2, swipe_up()),
                                          (0.33, swipe_rake(-0.52, 0.10, -20.0, 94.0)),
                                          (0.47, swipe_rake(-0.38, 0.17, HAND_FLAT, 86.0, -6.0)),
                                          (0.7, crouch(0.0, False))], t), False)
    add("bz_hit", 11 / FPS, lambda t: keyed([(0.0, crouch(0.0, False)), (0.08, hit_pose()), (11 / FPS, crouch(0.0, False))],
                                            t), False)
    add("bz_cling", 1.6, lambda t: splay(t, True), True)
    add("bz_crawl", CRAWL_LEN, lambda t: splay(t, False), True)
    return made, facts
