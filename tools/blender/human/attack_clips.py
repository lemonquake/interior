"""0.79: attack clips for every kind of infected, in one file of their own (build_attacks.py `clips export` ->
game/assets/characters/zombies/zombie_attack_anims.glb: the town rig + these clips only; zombie_anims.glb and the
specials' files are never rebuilt).

Town infected (the townspeople, students, staff, lab staff, runners), from the stance the town's own attacks start
and end in (dual_1's first frame: left foot ahead, hands up in front):
  atk_lunge_bite   1.0 s  lurches in a long step, both hands clamp onto the target's shoulders, the head drives down
                          into the neck, worries it, tears back, steps back
  atk_grab_pull    1.1 s  steps in, two hands knot into the target's chest at chest height, throws its weight back
                          and yanks the target in toward itself
  atk_overhead     1.0 s  both fists up over the head together (arched back, up off the heels), hammered down onto
                          the target's head and collar
  atk_backhand     0.8 s  the right arm cocked across the chest, swung out backhand in a wide flat arc at head height
                          (from the target's view it crosses right to left), the body unwinding behind it
  atk_claw_left    0.6 s  the left shoulder drives forward, the left hand rakes down diagonally across the chest
  atk_shove        0.8 s  hands gathered at the chest, palms out, a step in and a two-handed shove
  atk_headbutt     0.7 s  the left hand grabs the collar and pulls, the head cocks back and snaps forward
  atk_tackle_low   1.0 s  drops low, dives at the legs with a long step, arms wrapping the thighs, rises back
  atk_flail        1.2 s  four frenzied alternating swipes, stumbling forward and to the side, losing its balance
  atk_bite_quick   0.5 s  the runners' short neck-snap bite: a half step, hands clutching, the head snaps in
The Berserker (starts and ends in bz_idle's crouch on all fours; posed exactly as berserker_clips.py poses him):
  bz_pounce_rake   0.9 s  coils, springs up off the floor onto his feet, both claws high, rakes them down through the
                          target, lands back down onto his hands into the crouch
  bz_bite          0.6 s  hands planted, the head and chest dart forward and up, the jaw snaps, he pulls back
  bz_double_swipe  0.8 s  rears up on the back legs, swipes left then right, drops back onto his hands
Doctor Lucky (from lucky_idle's hunch, his long arms and claws, in lucky_clips.py's way):
  lucky_backhand   0.9 s  the right claw cocked down by his left hip, swung out backhand in a low wide arc
  lucky_lunge      1.1 s  gathers, a long lunge, the claws reaching round the target, the hanging jaw bites
  lucky_double     1.0 s  rears up with both arms flung high and wide, both claws slash down crosswise
Heavy-arm (from heavy_idle, the heavy right arm the weapon):
  heavy_hammer     1.4 s  both fists up overhead, up on the toes, then hammered down into the ground in front
  heavy_backhand   1.1 s  the heavy arm cocked across to the left, swung out backhand in a wide flat arc, a step in
  heavy_stomp      1.2 s  the left knee raised high, the foot stamped down hard in front (a ground shock)

All in place: the game moves the body. A clip may step in (up to ~0.4 m) but ends where it began, in the stance it
began in (so a clip played after itself or another of its kind joins up).

How they are posed: the torso as in heavyarm_clips / lucky_clips (crawl_clips.pose_at's turns about each bone's head,
"f" flexion (a bone pointing up tilts back), "s" out to its side, "t" about the standing body's long axis toward its
left, "r" a roll toward its right) on top of the character's own start pose; hands and feet put where they should be
with berserker_clips' two-bone IK (the elbow and knee bent toward a pole), the hand turned from the forearm
("flex" toward the palm, "twist" about the forearm, "dev" sideways), every frame measured on the mesh: a planted foot
put on the floor (lowest vertex at z = 0), anything in the air kept off it. The keys are joined by a monotone cubic
per channel (no overshoot: a planted foot stays exactly put between keys that put it in the same place), the spine,
chest, neck and head sampled a little late (they drag behind the hips: overlap and follow-through), blows add a
damped jolt. Doctor Lucky and Heavy-arm are posed on their own rigs (lucky.glb, heavyarm.glb: longer arms, bigger),
so a claw or fist lands where it is drawn; their root moves are stored at town size (the game scales them back up
with Skeleton3D.motion_scale). Every bone but the root and hips keeps its rest offset (constant position tracks are
dropped on import, so the longer arms stay long).

The figure faces -Y, its left is +X, up is +Z; its origin on the floor where the game stands it.
"""
import copy
import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

import berserker_clips as bz
import crawl_clips as cc
import heavyarm_clips as hc

FPS = 30
LIMBS = ["hand.L", "hand.R", "foot.L", "foot.R"]
MOVERS = ("root", "hips")          # the bones whose position is animated (scaled by motion_scale in the game)
TORSO = ("spine", "chest", "neck", "head", "shoulder.L", "shoulder.R")
CLEAR = 0.006                      # a lifted foot or a hand is kept this far off the floor
FORE_TWIST = 0.75                  # the share of a hand's twist taken by the forearm's roll
Z = Vector((0.0, 0.0, 1.0))
WARN = []


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def mirror(v):
    return (-v[0], v[1], v[2])


# ---------------------------------------------------------------- the start pose

def local_pose(arm):
    """Every bone's local (location, rotation) as it stands now."""
    return {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in arm.pose.bones}


def chain(arm, local, scale=1.0):
    """Armature-space pose matrices from local values, the way the game shows a shared clip on this body: rotations as
    they are, the root's and hips' moves x `scale`, every other bone at its own rest offset."""
    rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
    out = {}
    for b in cc.depth_order(arm):
        name = b.name
        loc, q = local.get(name, (Vector(), Quaternion()))
        loc = Vector(loc) * scale if name in MOVERS else Vector()
        basis = Matrix.Translation(loc) @ Quaternion(q).to_matrix().to_4x4()
        p = b.parent
        if p is None:
            out[name] = rest[name] @ basis
        else:
            out[name] = out[p.name] @ (rest[p.name].inverted() @ rest[name]) @ basis
    return out


def ref_pose(arm, src, act, frame, scale):
    """`act` at `frame` (played on its own armature `src`) as it stands on `arm`."""
    ad = src.animation_data or src.animation_data_create()
    ad.action = act
    if len(act.slots):
        ad.action_slot = act.slots[0]
    bpy.context.scene.frame_set(int(frame))
    bpy.context.view_layer.update()
    for pb in src.pose.bones:
        pb.rotation_mode = "QUATERNION"
    out = chain(arm, local_pose(src), scale)
    ad.action = None
    return out


# ---------------------------------------------------------------- the body being posed

class Kit:
    """A body to pose: its rig (berserker_clips.Rig: rest, lengths, the hand and foot vertices), its start pose and
    its size against the town's."""

    def __init__(self, arm, body, base, scale, name):
        self.rig = bz.Rig(arm, body)
        self.base = base
        self.scale = scale
        self.name = name
        self.zoff0 = {}
        self.tw0 = {"L": 0.0, "R": 0.0}
        self.ready = self.derive()
        self.tw_prev = dict(self.tw0)

    # The start pose said in this file's terms (hands and feet as IK targets), so frame 0 is the start pose.
    def derive(self):
        rig, B = self.rig, self.base
        P = {"hips": tuple(B["hips"].translation), "lean": 0.0, "roll": 0.0, "yaw": 0.0,
             "turns": {b: {"f": 0.0, "s": 0.0, "t": 0.0, "r": 0.0} for b in TORSO}, "limbs": {}}
        for s in "LR":
            sh = B["upper_arm." + s].translation
            e = B["forearm." + s].translation
            w = B["hand." + s].translation
            dn = (w - sh).normalized()
            pole = (e - sh) - dn * (e - sh).dot(dn)
            pole.normalize()
            spec = {"at": tuple(w), "pole": tuple(pole), "palm": (0.0, 0.0, -1.0), "flex": 0.0, "dev": 0.0}
            # The hand's own turn from the forearm, found by a few Gauss-Newton steps.
            _e, w2, h, _r = bz.two_bone(sh, w, rig.length["upper_arm." + s], rig.length["forearm." + s], pole)
            dF = (w2 - e).normalized()
            palm0 = h if s == "L" else -h
            want_d = (B["hand." + s].to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
            want_p = (B["hand." + s].to_3x3() @ rig.rest["hand." + s].to_3x3().inverted() @ bz.PALM).normalized()
            x = np.zeros(3)

            def err(x):
                d, p = hand_frame(dF, palm0, dict(flex=x[0], twist=x[1], dev=x[2]), s)
                return np.array(list(d - want_d) + list(p - want_p))

            for _ in range(30):
                r0 = err(x)
                J = np.zeros((6, 3))
                for i in range(3):
                    dx = np.zeros(3)
                    dx[i] = 0.5
                    J[:, i] = (err(x + dx) - r0) / 0.5
                step = np.linalg.lstsq(J, -r0, rcond=None)[0]
                x = x + np.clip(step, -20.0, 20.0)
                if np.abs(step).max() < 1e-3:
                    break
            sgn = 1.0 if s == "L" else -1.0
            p0 = (palm0 - dF * palm0.dot(dF)).normalized()
            palm = Matrix.Rotation(math.radians(x[1] * sgn), 3, dF) @ p0
            spec.update(palm=tuple(palm), flex=float(x[0]), dev=float(x[2]))
            self.tw0[s] = math.radians(x[1] * sgn)
            P["limbs"]["hand." + s] = spec
        for s in "LR":
            sx = 1.0 if s == "L" else -1.0
            ball = B["toe." + s].translation
            fd = (B["foot." + s].to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
            td = (B["toe." + s].to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
            hd = Vector((fd.x, fd.y, 0.0)).normalized()
            hip = B["thigh." + s].translation
            k = B["shin." + s].translation
            ank = B["foot." + s].translation
            dn = (ank - hip).normalized()
            pole = (k - hip) - dn * (k - hip).dot(dn)
            pole.normalize()
            P["limbs"]["foot." + s] = {"at": (ball.x, ball.y), "lift": 0.0,
                                       "pitch": math.degrees(math.asin(max(-1.0, min(1.0, -fd.z)))),
                                       "toe": math.degrees(math.asin(max(-1.0, min(1.0, -td.z)))),
                                       "out": math.degrees(math.atan2(sx * hd.x, -hd.y)), "pole": tuple(pole)}
            self.zoff0["foot." + s] = ball.z
        self.zoff0["hand.L"] = self.zoff0["hand.R"] = 0.0
        return P

    def mod(self, P, **kw):
        """A copy of pose P with changes: hips / dhips (a move from P's), lean, roll, yaw; spine, chest, neck, head,
        shL, shR (turns, the kinds given replace P's); hand_L, hand_R, foot_L, foot_R (the entries given replace
        P's)."""
        Q = copy.deepcopy(P)
        names = {"shL": "shoulder.L", "shR": "shoulder.R"}
        for k, v in kw.items():
            if k == "dhips":
                Q["hips"] = tuple(a + b for a, b in zip(P["hips"], v))
            elif k in ("hips", "lean", "roll", "yaw"):
                Q[k] = tuple(v) if isinstance(v, (tuple, list)) else float(v)
            elif k in ("spine", "chest", "neck", "head", "shL", "shR"):
                t = Q["turns"][names.get(k, k)]
                for kind, deg in v.items():
                    assert kind in t, (k, kind)
                    t[kind] = float(deg)
            elif k in ("hand_L", "hand_R", "foot_L", "foot_R"):
                spec = Q["limbs"][k.replace("_", ".")]
                for kind, val in v.items():
                    assert kind in spec, (k, kind)
                    spec[kind] = tuple(val) if isinstance(val, (tuple, list)) else float(val)
            else:
                raise KeyError(k)
        return Q

    def pose(self, **kw):
        return self.mod(self.ready, **kw)


# ---------------------------------------------------------------- solving a pose

def hand_frame(dF, palm0, spec, side):
    """The hand's (direction, palm) from the forearm's: twisted about it, flexed toward the palm, deviated sideways
    (twist and dev mirrored for the right hand, so a spec means the same on either side)."""
    sgn = 1.0 if side == "L" else -1.0
    d = dF.normalized()
    p = (palm0 - d * palm0.dot(d)).normalized()
    tw = spec.get("twist", 0.0) * sgn
    if tw:
        p = Matrix.Rotation(math.radians(tw), 3, d) @ p
    fl = spec.get("flex", 0.0)
    if fl:
        R = Matrix.Rotation(math.radians(fl), 3, d.cross(p).normalized())
        d, p = R @ d, R @ p
    dev = spec.get("dev", 0.0) * sgn
    if dev:
        d = Matrix.Rotation(math.radians(dev), 3, p) @ d
    return d.normalized(), p.normalized()


def solve(kit, P, extra, commit=False):
    """Pose spec -> ({bone: armature-space matrix}, {limb: reach as a fraction of the limb's length})."""
    rig, B = kit.rig, kit.base
    hips0 = B["hips"].translation
    R = rz(P["yaw"]) @ cc.rot(cc.RIGHT, -P["lean"]) @ cc.rot(cc.F, P["roll"])
    root = Matrix.Translation(Vector(P["hips"]) - hips0) @ cc.about(hips0, R)
    carried, M = {}, {}
    for b in rig.order:
        p = rig.parent[b]
        turn = hc.turn(b, P["turns"][b]) if b in P["turns"] else Matrix.Identity(4)
        t = (carried[p] if p else root) @ cc.about(B[b].translation, turn)
        carried[b] = t
        M[b] = t @ B[b]
    reach, twists = {}, dict(kit.tw_prev)
    for key in LIMBS:
        spec = P["limbs"][key]
        s = key[-1]
        if key.startswith("hand"):
            up, lo = "upper_arm." + s, "forearm." + s
            sh = M[up].translation.copy()
            w = Vector(spec["at"]) + Vector((0.0, 0.0, extra.get(key, 0.0)))
            e, w2, h, reach[key] = bz.two_bone(sh, w, rig.length[up], rig.length[lo], Vector(spec["pole"]))
            M[up] = bz.orient(rig, up, e - sh, h, bz.ARM_SEC[s], sh)
            # The palm turned toward the one wanted about the forearm (the turn kept near the last frame's, so it
            # never spins round); most of the turn is the forearm's roll (pronation), the rest at the wrist.
            dF = (w2 - e).normalized()
            palm0 = h if s == "L" else -h
            palm0 = (palm0 - dF * palm0.dot(dF)).normalized()
            want = Vector(spec["palm"])
            want = want - dF * want.dot(dF)
            prev = kit.tw_prev[s]
            if want.length < 1e-4:
                tw = prev
            else:
                want.normalize()
                tw = math.atan2(dF.dot(palm0.cross(want)), palm0.dot(want))
                while tw - prev > math.pi:
                    tw -= math.tau
                while tw - prev < -math.pi:
                    tw += math.tau
            twists[s] = tw
            hf = Matrix.Rotation(tw * FORE_TWIST, 3, dF) @ h
            M[lo] = bz.orient(rig, lo, w2 - e, hf, bz.ARM_SEC[s], e)
            d, palm = hand_frame(dF, Matrix.Rotation(tw, 3, dF) @ palm0, dict(flex=spec["flex"], dev=spec["dev"]), s)
            M[key] = bz.orient(rig, key, d, palm, bz.PALM, w2)
            wb = "weapon." + s
            if wb in M:
                M[wb] = M[key] @ B[key].inverted() @ B[wb]
        else:
            th, sn, toe = "thigh." + s, "shin." + s, "toe." + s
            hip = M[th].translation.copy()
            sx = 1.0 if s == "L" else -1.0
            fd, td, lat = bz.foot_axes(spec, sx)
            x, y = spec["at"]
            z = rig.zoff[key] + spec["lift"] + extra.get(key, 0.0)
            ankle = Vector((x, y, z)) - fd * rig.length[key]
            k, a, h, reach[key] = bz.two_bone(hip, ankle, rig.length[th], rig.length[sn], Vector(spec["pole"]))
            M[th] = bz.orient(rig, th, k - hip, h, bz.LEG_SEC, hip)
            M[sn] = bz.orient(rig, sn, a - k, h, bz.LEG_SEC, k)
            M[key] = bz.orient(rig, key, fd, lat, bz.LEG_SEC, a)
            M[toe] = bz.orient(rig, toe, td, lat, bz.LEG_SEC, a + fd * rig.length[key])
    if commit:
        kit.tw_prev = twists
    return M, reach


def apply(rig, M):
    """Local values from the armature-space matrices; every bone but the root and hips at its rest offset."""
    vals = {}
    for name in rig.order:
        p = rig.parent[name]
        if p is None:
            basis = rig.rest[name].inverted() @ M[name]
        else:
            basis = (rig.rest[p].inverted() @ rig.rest[name]).inverted() @ M[p].inverted() @ M[name]
        loc, q, _s = basis.decompose()
        if name not in MOVERS:
            loc = Vector((0.0, 0.0, 0.0))
        pb = rig.arm.pose.bones[name]
        pb.rotation_mode = "QUATERNION"
        pb.location, pb.rotation_quaternion, pb.scale = loc, q, (1.0, 1.0, 1.0)
        vals[name] = (loc.copy(), q.copy())
    return vals


def planted(key, spec):
    return key.startswith("foot") and spec["lift"] <= 1e-4


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def through_torso(kit, M):
    """Points of each forearm and hand inside a capsule round the spine (a coarse check for an arm through the
    chest): the worst depth (m) per side."""
    s = kit.scale
    a = M["spine"].translation
    b = M["neck"].translation
    out = {}
    for side in "LR":
        worst = 0.0
        pts = []
        e = M["forearm." + side].translation
        w = M["hand." + side].translation
        tip = M["hand." + side] @ Vector((0.0, kit.rig.length["hand." + side], 0.0))
        for k in range(6):
            pts.append(e.lerp(w, k / 5.0))
        pts.append(tip)
        for p in pts:
            depth = 0.11 * s - seg_dist(p, a, b)
            worst = max(worst, depth)
        out[side] = worst
    return out


def bake(kit, name, length, sample, probes=()):
    """`sample(t)` -> pose spec; every frame solved, its contacts measured on the mesh and corrected. Returns the
    frames' local values (town size: root and hips moves / the kit's scale)."""
    rig = kit.rig
    frames = int(round(length * FPS))
    rig.zoff = dict(kit.zoff0)
    kit.tw_prev = dict(kit.tw0)
    keyed, notes = [], []
    worst_reach = {k: 0.0 for k in LIMBS}
    for f in range(frames + 1):
        P = sample(f / FPS)
        extra = {}
        for _it in range(10):
            M, reach = solve(kit, P, extra)
            apply(rig, M)
            m = bz.measure(rig)
            worst = 0.0
            for key in LIMBS:
                spec = P["limbs"][key]
                if planted(key, spec):
                    z0 = rig.zoff[key]
                    rig.zoff[key] = min(max(z0 - m[key], -0.03 * kit.scale), 0.12 * kit.scale)
                    dz = rig.zoff[key] - z0
                elif m[key] < CLEAR:
                    dz = CLEAR - m[key]
                    extra[key] = extra.get(key, 0.0) + dz
                else:
                    dz = 0.0
                worst = max(worst, abs(dz))
            if worst < 0.0004:
                break
        M, reach = solve(kit, P, extra, commit=True)
        vals = apply(rig, M)
        m = bz.measure(rig)
        for t_hit, label, bone, local in probes:
            if abs(f / FPS - t_hit) < 0.5 / FPS:
                p = M[bone] @ (Vector(local) * kit.scale)
                notes.append("PROBE %.2fs %s at x %.3f  ahead %.3f  up %.3f" % (t_hit, label, p.x, -p.y, p.z))
        for key in LIMBS:
            worst_reach[key] = max(worst_reach[key], reach[key])
            if reach[key] > 0.985:
                notes.append("f%d %s straight (%.3f)" % (f, key, reach[key]))
            if planted(key, P["limbs"][key]) and abs(m[key]) > 0.003:
                notes.append("f%d %s off the floor %.3f" % (f, key, m[key]))
        if m["body"] < 0.0:
            notes.append("f%d body under the floor %.3f" % (f, m["body"]))
        tt = through_torso(kit, M)
        for side, depth in tt.items():
            if depth > 0.0:
                notes.append("f%d arm %s into the torso %.3f" % (f, side, depth))
        keyed.append({b: ((loc / kit.scale) if b in MOVERS else loc, q) for b, (loc, q) in vals.items()})
    print("BAKED", kit.name, name, frames, "reach", {k: round(v, 3) for k, v in worst_reach.items()})
    for n in notes:
        print("  NOTE", name, n)
    if notes:
        WARN.append((name, len(notes)))
    return keyed


def key_action(arm, name, keyed):
    """The frames as an action on `arm` (the town rig the glb is exported with)."""
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = None
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    ad.action = act
    if len(act.slots):
        ad.action_slot = act.slots[0]
    prev = {}
    for f, vals in enumerate(keyed):
        for bname, (loc, q) in vals.items():
            pb = arm.pose.bones.get(bname)
            if pb is None:
                continue
            q = Quaternion(q)
            if bname in prev and prev[bname].dot(q) < 0.0:
                q = -q
            prev[bname] = q
            pb.rotation_mode = "QUATERNION"
            pb.location, pb.rotation_quaternion = loc, q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    ad.action = None
    return act


# ---------------------------------------------------------------- joining the keys

def flat(P, path=()):
    out = {}
    for k, v in P.items():
        if isinstance(v, dict):
            out.update(flat(v, path + (k,)))
        elif isinstance(v, bool):
            continue
        elif isinstance(v, (tuple, list)):
            for i, x in enumerate(v):
                out[path + (k, i)] = float(x)
        else:
            out[path + (k,)] = float(v)
    return out


def set_path(P, path, value):
    """The inverse of flat() for one channel (a tuple entry is replaced in its tuple)."""
    d = P
    if isinstance(path[-1], int):
        for k in path[:-2]:
            d = d[k]
        v = list(d[path[-2]])
        v[path[-1]] = value
        d[path[-2]] = tuple(v)
        return
    for k in path[:-1]:
        d = d[k]
    d[path[-1]] = value


def pchip_slopes(ts, ys):
    """Fritsch-Carlson slopes (monotone between keys, zero at a turn and at both ends)."""
    n = len(ts)
    h = np.diff(ts)
    delta = np.diff(ys, axis=0) / h[:, None]
    d = np.zeros_like(ys)
    for k in range(1, n - 1):
        a, b = delta[k - 1], delta[k]
        w1 = 2.0 * h[k] + h[k - 1]
        w2 = h[k] + 2.0 * h[k - 1]
        same = (a * b) > 0.0
        with np.errstate(divide="ignore", invalid="ignore"):
            hm = (w1 + w2) / (w1 / a + w2 / b)
        d[k] = np.where(same, hm, 0.0)
    return d


DELAY = {"spine": 1.0, "chest": 1.6, "shoulder.L": 1.4, "shoulder.R": 1.4, "neck": 2.0, "head": 2.6, "look": 2.4}


class Track:
    """Keys [(t, pose)] joined per channel; the torso's channels sampled `delay` frames late (overlap)."""

    def __init__(self, keys, delays=None, layers=()):
        self.ts = np.array([t for t, _ in keys], float)
        self.template = keys[0][1]
        flats = [flat(P) for _, P in keys]
        self.paths = list(flats[0].keys())
        for fl in flats:
            assert list(fl.keys()) == self.paths, "keys differ in their channels"
        self.ys = np.array([[fl[p] for p in self.paths] for fl in flats])
        self.ds = pchip_slopes(self.ts, self.ys)
        dl = dict(DELAY)
        dl.update(delays or {})
        self.delay = np.array([self.delay_of(p, dl) / FPS for p in self.paths])
        self.layers = layers
        self.end = float(self.ts[-1])

    @staticmethod
    def delay_of(path, dl):
        for part in path:
            if isinstance(part, str) and part in dl:
                return dl[part]
        return 0.0

    def value(self, j, t):
        ts = self.ts
        t = min(max(t, ts[0]), ts[-1])
        i = min(int(np.searchsorted(ts, t, side="right")) - 1, len(ts) - 2)
        h = ts[i + 1] - ts[i]
        s = (t - ts[i]) / h
        y0, y1 = self.ys[i, j], self.ys[i + 1, j]
        d0, d1 = self.ds[i, j], self.ds[i + 1, j]
        h00, h10, h01, h11 = 2 * s ** 3 - 3 * s ** 2 + 1, s ** 3 - 2 * s ** 2 + s, -2 * s ** 3 + 3 * s ** 2, s ** 3 - s ** 2
        return h00 * y0 + h10 * h * d0 + h01 * y1 + h11 * h * d1

    def __call__(self, t):
        P = copy.deepcopy(self.template)
        vals = {}
        for j, path in enumerate(self.paths):
            vals[path] = self.value(j, t - self.delay[j])
        for layer in self.layers:
            layer(t, vals)
        for path, v in vals.items():
            set_path(P, path, v)
        return P


def jolt(t0, amount, chans, decay=0.07, freq=9.0):
    """A blow landing at t0: a damped shake added to the channels {path: degrees or metres per unit}."""
    def layer(t, vals):
        if t < t0:
            return
        u = t - t0
        env = math.exp(-u / decay) * math.sin(math.tau * freq * u + 0.6) * amount
        for path, k in chans.items():
            if path in vals:
                vals[path] += k * env
    return layer


def tremble(length, amount, chans, seed=0.0):
    """A zombie's twitching: a few incommensurate sines on the channels, faded in and out at the clip's ends."""
    def layer(t, vals):
        w = math.sin(math.pi * min(max(t / length, 0.0), 1.0)) ** 2
        for i, (path, k) in enumerate(chans.items()):
            if path in vals:
                ph = seed + i * 1.7
                vals[path] += w * amount * k * (math.sin(t * 23.0 + ph) * 0.6 + math.sin(t * 37.0 + 2 * ph) * 0.4)
    return layer


def T(bone, kind):
    return ("turns", bone, kind)


# ---------------------------------------------------------------- the town's clips
#
# The start (dual_1's first frame on the town rig): hips (-0.01, 0, 0.915), left foot ahead (ball 0.157, -0.257),
# right behind (ball -0.219, 0.040), shoulders at 1.37, wrists up in front at ~1.05. A 1.8 m body's mouth is only
# ~0.3 m ahead of its hips when it is upright enough to bite at neck height, so with a step of <= 0.4 m (and the back
# foot dragged after it) a bite lands ~0.8-0.9 m ahead; a hand ~1.0 m.

OUT_DOWN = (0.62, 0.30, -0.72)       # an elbow out, back and down (left; mirror() for the right)
DOWN = (0.0, 0.0, -1.0)              # palms (before the wrist bends): down
IN = (-1.0, 0.0, 0.0)                # toward the middle (left hand; mirrored for the right)
FWD = (0.0, -1.0, 0.0)
MOUTH = (0.0, -0.03, 0.10)           # in the head bone (town size): the mouth, the forehead
BROW = (0.0, 0.10, 0.11)
TIP = (0.0, 0.12, 0.0)               # in a hand bone: the fingertips


class Town:
    """Shorthands for the town's keys: feet moved from where they start, hands in pairs (the right mirrored)."""

    def __init__(self, K):
        self.K = K
        self.R0 = K.ready
        L, R = self.R0["limbs"]["foot.L"], self.R0["limbs"]["foot.R"]
        self.fL, self.fR, self.pL, self.pR = L["at"], R["at"], L["pitch"], R["pitch"]

    def footL(self, dx=0.0, dy=0.0, lift=0.0, pitch=None):
        return dict(at=(self.fL[0] + dx, self.fL[1] + dy), lift=lift, pitch=self.pL if pitch is None else pitch)

    def footR(self, dx=0.0, dy=0.0, lift=0.0, pitch=None):
        return dict(at=(self.fR[0] + dx, self.fR[1] + dy), lift=lift, pitch=self.pR if pitch is None else pitch)

    @staticmethod
    def L(x, y, z, pole=OUT_DOWN, palm=DOWN, flex=0.0, dev=0.0):
        return dict(at=(x, y, z), pole=tuple(pole), palm=tuple(palm), flex=flex, dev=dev)

    @staticmethod
    def R(x, y, z, pole=OUT_DOWN, palm=DOWN, flex=0.0, dev=0.0):
        """Pole and palm given as for the left hand (mirrored here)."""
        return dict(at=(x, y, z), pole=mirror(pole), palm=mirror(palm), flex=flex, dev=dev)

    def pair(self, x, y, z, pole=OUT_DOWN, palm=DOWN, flex=0.0, dev=0.0, cx=-0.01):
        return dict(hand_L=self.L(cx + x, y, z, pole, palm, flex, dev), hand_R=self.R(cx - x, y, z, pole, palm, flex, dev))


def town_layers(length, hits, amp=1.0):
    layers = [tremble(length, 1.0, {T("head", "r"): 2.0, T("neck", "t"): 1.5, T("head", "f"): 1.0}, seed=len(hits))]
    for t0, a in hits:
        layers.append(jolt(t0, a * amp, {T("chest", "f"): -3.0, T("head", "f"): -5.0, T("neck", "f"): -2.0,
                                         ("hips", 2): -0.008}))
    return layers


def atk_lunge_bite(K):
    """Lurches in (the left foot a long step, the right dragged after it), both hands clamp onto the shoulders, the
    head comes up over them and drives down into the neck, worries, tears back; steps back the way it came."""
    W = Town(K)
    R0 = W.R0
    clamp_pole = (0.75, 0.30, -0.60)
    gather = K.pose(dhips=(0.0, 0.05, -0.05), lean=-4, chest={"f": 4}, neck={"f": 6}, head={"f": 10},
                    shL={"s": 8}, shR={"s": 8}, **W.pair(0.29, -0.27, 1.20, flex=25))
    reach = K.mod(gather, hips=(-0.01, -0.16, 0.86), lean=10, chest={"f": -4}, neck={"f": -6}, head={"f": 8},
                  **W.pair(0.25, -0.62, 1.38, flex=-5), foot_L=W.footL(-0.01, -0.20, 0.10, 8))
    land = K.mod(reach, hips=(-0.01, -0.34, 0.82), lean=12, chest={"f": -6},
                 **W.pair(0.21, -0.88, 1.50, flex=-15), foot_L=W.footL(-0.02, -0.38), foot_R=W.footR(pitch=45))
    clamp = K.mod(land, hips=(-0.01, -0.44, 0.84), lean=8, chest={"f": -6}, neck={"f": -6}, head={"f": 10},
                  shL={"t": -10}, shR={"t": 10}, **W.pair(0.19, -0.97, 1.50, clamp_pole, flex=45),
                  foot_R=W.footR(0.02, -0.14, 0.06, 30))
    cock = K.mod(clamp, hips=(-0.01, -0.48, 0.86), lean=6, neck={"f": -2}, head={"f": 20, "t": -8, "r": -6},
                 foot_R=W.footR(0.02, -0.24))
    bite = K.mod(cock, hips=(-0.01, -0.50, 0.86), lean=8, roll=3, spine={"f": -5}, chest={"f": -10, "t": 4},
                 neck={"f": -12, "t": -4}, head={"f": 10, "t": -14, "r": -12},
                 **W.pair(0.18, -0.94, 1.46, clamp_pole, flex=55))
    worry = K.mod(bite, roll=-3, chest={"t": -4}, neck={"f": -10, "t": 4}, head={"f": 12, "t": 6, "r": 8})
    tear = K.mod(worry, hips=(-0.01, -0.44, 0.86), lean=5, roll=0, spine={"f": -4}, chest={"f": -6, "t": 0},
                 neck={"f": -6, "t": 0}, head={"f": 26, "t": -6, "r": -4},
                 **W.pair(0.19, -0.95, 1.48, clamp_pole, flex=40))
    off = K.mod(tear, hips=(-0.01, -0.32, 0.86), lean=6, spine={"f": 0}, chest={"f": -4}, neck={"f": -2},
                head={"f": 6, "t": 0, "r": 0}, shL={"t": 0}, shR={"t": 0},
                **W.pair(0.26, -0.60, 1.30, flex=15), foot_R=W.footR(0.0, -0.12, 0.07, 30))
    rback = K.mod(off, hips=(-0.01, -0.20, 0.88), lean=5, foot_R=W.footR())
    lmid = K.mod(rback, hips=(-0.01, -0.08, 0.90), lean=3, foot_L=W.footL(-0.01, -0.18, 0.08, 12))
    keys = [(0.0, R0), (0.12, gather), (0.22, reach), (0.30, land), (0.38, clamp), (0.44, cock), (0.52, bite),
            (0.60, worry), (0.68, tear), (0.76, off), (0.82, rback), (0.88, lmid), (0.94, R0), (1.0, R0)]
    return Track(keys, {"neck": 1.0, "head": 1.2}, town_layers(1.0, [(0.52, 1.0), (0.38, 0.4)]))


def atk_grab_pull(K):
    """Hands drawn back and spread, a step in, both hands knot into the chest, then the whole body is thrown back and
    the target yanked in toward it; it lets go and steps back."""
    W = Town(K)
    R0 = W.R0
    grip_pole = (0.60, 0.35, -0.70)
    yank_pole = (0.50, 0.85, -0.20)
    draw = K.pose(dhips=(0.0, 0.05, -0.04), lean=-2, chest={"f": 2, "t": -6}, head={"f": 4},
                  hand_L=W.L(0.32, -0.16, 1.16, flex=-25), hand_R=W.R(-0.36, -0.10, 1.13, flex=-25))
    step = K.mod(draw, hips=(-0.01, -0.12, 0.87), lean=10, chest={"f": -4, "t": 0}, head={"f": 2},
                 **W.pair(0.24, -0.62, 1.24, palm=FWD, flex=-20), foot_L=W.footL(-0.01, -0.16, 0.08, 10))
    plant = K.mod(step, hips=(-0.01, -0.26, 0.85), lean=15, **W.pair(0.18, -0.88, 1.27, palm=FWD, flex=-10),
                  foot_L=W.footL(-0.02, -0.28), foot_R=W.footR(pitch=35))
    grab = K.mod(plant, hips=(-0.01, -0.34, 0.84), lean=16, chest={"f": -6}, neck={"f": -4}, head={"f": -2},
                 shL={"t": -10}, shR={"t": 10}, **W.pair(0.15, -0.92, 1.25, grip_pole, palm=FWD, flex=40),
                 foot_R=W.footR(pitch=46))
    set_ = K.mod(grab, hips=(-0.01, -0.31, 0.83), lean=13, **W.pair(0.15, -0.90, 1.24, grip_pole, palm=FWD, flex=50))
    yank = K.mod(set_, hips=(-0.01, -0.06, 0.82), lean=-16, spine={"f": 6}, chest={"f": 12, "t": 6},
                 neck={"f": -12}, head={"f": -6}, shL={"t": 14, "s": 6}, shR={"t": -14, "s": 6},
                 **W.pair(0.16, -0.38, 1.16, yank_pole, palm=FWD, flex=55), foot_R=W.footR())
    hold = K.mod(yank, hips=(-0.01, -0.04, 0.83), lean=-12, chest={"f": 9, "t": -4},
                 **W.pair(0.16, -0.35, 1.14, yank_pole, palm=FWD, flex=55))
    loose = K.mod(hold, hips=(-0.01, -0.02, 0.88), lean=0, spine={"f": 0}, chest={"f": 0, "t": 0}, neck={"f": 0},
                  head={"f": 2}, shL={"t": 0, "s": 0}, shR={"t": 0, "s": 0}, **W.pair(0.22, -0.40, 1.10, flex=10),
                  foot_L=W.footL(-0.01, -0.13, 0.07, 14))
    keys = [(0.0, R0), (0.12, draw), (0.24, step), (0.33, plant), (0.40, grab), (0.48, set_), (0.66, yank),
            (0.76, hold), (0.90, loose), (0.98, R0), (1.1, R0)]
    return Track(keys, {}, town_layers(1.1, [(0.40, 0.5), (0.66, 0.8)]))


def atk_overhead(K):
    """Both fists up over the head together (back arched, the rear heel up, a short step in), hammered down onto the
    head and collar, followed through to the chest; back up and back."""
    W = Town(K)
    R0 = W.R0
    up_pole = (0.85, -0.35, 0.30)
    lift = K.pose(dhips=(0.0, 0.02, -0.02), lean=-2, chest={"f": 3}, head={"f": 4}, shL={"s": 8}, shR={"s": 8},
                  hand_L=W.L(0.22, -0.20, 1.50, (0.85, 0.2, -0.45), flex=20),
                  hand_R=W.R(-0.24, -0.16, 1.50, (0.85, 0.2, -0.45), flex=20))
    high = K.mod(lift, hips=(-0.01, 0.02, 0.90), lean=-8, spine={"f": 7}, chest={"f": 12}, neck={"f": 4},
                 head={"f": 10}, shL={"s": 22}, shR={"s": 22}, **W.pair(0.07, 0.02, 1.83, up_pole, palm=FWD, flex=30),
                 foot_L=W.footL(-0.01, -0.12, 0.07, 14), foot_R=W.footR(pitch=40))
    plant = K.mod(high, hips=(-0.01, -0.07, 0.91), lean=-6, foot_L=W.footL(-0.02, -0.24))
    down = K.mod(plant, hips=(-0.01, -0.22, 0.88), lean=12, spine={"f": -4}, chest={"f": -6}, neck={"f": -2},
                 head={"f": 4}, shL={"s": 8, "t": -8}, shR={"s": 8, "t": 8},
                 **W.pair(0.08, -0.62, 1.78, (0.85, 0.1, 0.1), palm=FWD, flex=15))
    hit = K.mod(down, hips=(-0.01, -0.30, 0.83), lean=24, spine={"f": -10}, chest={"f": -14}, neck={"f": -6},
                head={"f": -4}, shL={"s": -2, "t": -14}, shR={"s": -2, "t": 14},
                **W.pair(0.07, -0.86, 1.58, (0.8, 0.3, -0.2), palm=FWD, flex=5), foot_R=W.footR(pitch=48))
    follow = K.mod(hit, hips=(-0.01, -0.32, 0.80), lean=32, chest={"f": -18},
                   **W.pair(0.10, -0.90, 1.16, (0.8, 0.4, -0.3), palm=FWD, flex=10))
    rise = K.mod(follow, hips=(-0.01, -0.22, 0.86), lean=14, spine={"f": -3}, chest={"f": -6}, neck={"f": 0},
                 head={"f": 4}, shL={"s": 0, "t": 0}, shR={"s": 0, "t": 0}, **W.pair(0.20, -0.52, 1.10, flex=15),
                 foot_R=W.footR())
    back = K.mod(rise, hips=(-0.01, -0.08, 0.90), lean=6, foot_L=W.footL(-0.01, -0.12, 0.07, 14))
    keys = [(0.0, R0), (0.10, lift), (0.26, high), (0.34, plant), (0.44, down), (0.52, hit), (0.60, follow),
            (0.72, rise), (0.82, back), (0.90, R0), (1.0, R0)]
    return Track(keys, {}, town_layers(1.0, [(0.52, 1.2)]))


def atk_backhand(K):
    """The right arm cocked across the chest to the left shoulder (the body wound to the left, the left foot a short
    step in), swung out backhand in a wide flat arc at head height, the body unwinding after it to the right."""
    W = Town(K)
    R0 = W.R0
    cock = K.pose(dhips=(0.0, 0.05, -0.04), lean=2, yaw=14, spine={"t": 14}, chest={"t": 34, "f": -2},
                  neck={"t": -16}, head={"t": -20, "f": 4}, shR={"t": 18, "s": 12},
                  hand_R=W.R(0.20, -0.36, 1.52, (0.30, -0.70, -0.6), palm=FWD, flex=25),
                  hand_L=W.L(0.34, -0.06, 1.02, flex=10), foot_L=W.footL(0.0, -0.08, 0.06, 15))
    plant = K.mod(cock, hips=(-0.01, -0.06, 0.88), foot_L=W.footL(0.02, -0.16))
    swing = K.mod(plant, hips=(-0.01, -0.20, 0.86), lean=12, yaw=2, spine={"t": 2}, chest={"t": 2, "f": -4},
                  neck={"t": -2}, head={"t": -4, "f": 2}, shR={"t": 18, "s": 6},
                  hand_R=W.R(0.0, -0.84, 1.46, (-0.1, 0.3, -0.95), palm=IN, flex=0))
    hit = K.mod(swing, hips=(-0.01, -0.22, 0.86), lean=13, yaw=-8, spine={"t": -8}, chest={"t": -18},
                neck={"t": 8}, head={"t": 10}, shR={"t": 6},
                hand_R=W.R(-0.24, -0.84, 1.45, (0.0, 0.4, -0.92), palm=IN, flex=-5),
                hand_L=W.L(0.30, -0.12, 1.06, flex=10))
    follow = K.mod(hit, hips=(-0.01, -0.18, 0.86), lean=9, yaw=-18, spine={"t": -16}, chest={"t": -36},
                   neck={"t": 10}, head={"t": 14, "r": 6}, shR={"t": -8, "s": 4},
                   hand_R=W.R(-0.55, -0.40, 1.36, (-0.3, 0.6, -0.75), palm=IN, flex=-10),
                   hand_L=W.L(0.30, -0.36, 1.10))
    after = K.mod(follow, hips=(-0.01, -0.14, 0.87), lean=7, yaw=-18, chest={"t": -38}, head={"t": 20, "r": 2},
                  hand_R=W.R(-0.52, -0.12, 1.22, (-0.3, 0.8, -0.5), palm=IN, flex=-5))
    back = K.mod(after, hips=(-0.01, -0.06, 0.89), lean=4, yaw=-6, spine={"t": -4}, chest={"t": -10}, neck={"t": 2},
                 head={"t": 4, "r": 0}, shR={"t": 0, "s": 0}, hand_R=W.R(-0.36, -0.24, 1.08, flex=10),
                 foot_L=W.footL(0.01, -0.08, 0.06, 15))
    keys = [(0.0, R0), (0.14, cock), (0.22, plant), (0.32, swing), (0.38, hit), (0.46, follow), (0.54, after),
            (0.64, back), (0.70, R0), (0.8, R0)]
    return Track(keys, {}, town_layers(0.8, [(0.38, 0.9)]))


def atk_claw_left(K):
    """The left arm up and back, the left shoulder driving forward behind it, the hand raking diagonally down across
    the chest from the target's right shoulder to its left hip."""
    W = Town(K)
    R0 = W.R0
    wind = K.pose(dhips=(0.0, 0.04, -0.02), yaw=6, spine={"t": 8}, chest={"t": 18, "f": 2}, neck={"t": -8},
                  head={"t": -10, "f": 4}, shL={"t": 12, "s": 14},
                  hand_L=W.L(0.40, -0.02, 1.66, (0.75, 0.35, -0.55), palm=FWD, flex=-25),
                  hand_R=W.R(-0.30, -0.26, 1.12, flex=15), foot_L=W.footL(0.0, -0.06, 0.05, 15))
    rake = K.mod(wind, hips=(-0.01, -0.18, 0.86), lean=14, yaw=-4, spine={"t": -6}, chest={"t": -14, "f": -6},
                 neck={"t": 6}, head={"t": 6, "f": 0}, shL={"t": -20, "s": 6},
                 hand_L=W.L(0.12, -0.84, 1.44, (0.8, 0.25, -0.55), palm=FWD, flex=10), foot_L=W.footL(0.01, -0.14))
    hit = K.mod(rake, hips=(-0.01, -0.19, 0.85), lean=17, yaw=-8, spine={"t": -9}, chest={"t": -20, "f": -8},
                shL={"t": -24, "s": 2}, hand_L=W.L(-0.08, -0.86, 1.22, (0.75, 0.0, -0.65), palm=FWD, flex=25))
    follow = K.mod(hit, hips=(-0.01, -0.18, 0.85), lean=19, yaw=-12, spine={"t": -12}, chest={"t": -26, "f": -10},
                   neck={"t": 10}, head={"t": 10, "r": 6},
                   hand_L=W.L(-0.26, -0.56, 0.96, (0.6, -0.3, -0.75), palm=DOWN, flex=30))
    back = K.mod(follow, hips=(-0.01, -0.06, 0.89), lean=6, yaw=-3, spine={"t": -3}, chest={"t": -6, "f": -2},
                 neck={"t": 2}, head={"t": 2, "r": 0}, shL={"t": 0, "s": 0}, hand_L=W.L(0.20, -0.40, 1.05, flex=10),
                 foot_L=W.footL(0.0, -0.07, 0.05, 15))
    keys = [(0.0, R0), (0.12, wind), (0.22, rake), (0.28, hit), (0.36, follow), (0.44, back), (0.50, R0), (0.6, R0)]
    return Track(keys, {}, town_layers(0.6, [(0.28, 0.7)]))


def atk_shove(K):
    """Hands gathered at the chest, palms out, the head down; a step in and both arms driven out straight into the
    chest, a lean after it; back."""
    W = Town(K)
    R0 = W.R0
    sp = (0.45, 0.25, -0.85)
    gather = K.pose(dhips=(0.0, 0.06, -0.06), lean=8, chest={"f": -4}, neck={"f": -4}, head={"f": -2},
                    shL={"t": 8}, shR={"t": -8}, **W.pair(0.14, -0.30, 1.18, sp, palm=DOWN, flex=-55))
    step = K.mod(gather, hips=(-0.01, -0.14, 0.87), lean=10, **W.pair(0.15, -0.48, 1.22, sp, flex=-60),
                 foot_L=W.footL(-0.01, -0.16, 0.08, 10))
    plant = K.mod(step, hips=(-0.01, -0.22, 0.86), lean=12, foot_L=W.footL(-0.02, -0.30), foot_R=W.footR(pitch=38))
    hit = K.mod(plant, hips=(-0.01, -0.26, 0.85), lean=14, spine={"t": 4}, chest={"f": -4, "t": 8}, neck={"f": -2,
                "t": -6}, head={"f": 2, "t": -6}, shL={"t": -16}, shR={"t": 16},
                hand_L=W.L(0.14, -0.93, 1.26, sp, flex=-65), hand_R=W.R(-0.16, -0.90, 1.26, sp, flex=-65),
                foot_R=W.footR(pitch=46))
    push = K.mod(hit, hips=(-0.01, -0.29, 0.84), lean=16, hand_L=W.L(0.14, -0.97, 1.27, sp, flex=-60),
                 hand_R=W.R(-0.16, -0.94, 1.27, sp, flex=-60))
    recoil = K.mod(push, hips=(-0.01, -0.20, 0.87), lean=8, spine={"t": 0}, chest={"f": -2, "t": 0}, neck={"t": 0},
                   head={"t": 0}, shL={"t": 0}, shR={"t": 0},
                   **W.pair(0.20, -0.56, 1.16, flex=-10), foot_R=W.footR())
    back = K.mod(recoil, hips=(-0.01, -0.08, 0.89), lean=5, foot_L=W.footL(-0.01, -0.15, 0.08, 12))
    keys = [(0.0, R0), (0.14, gather), (0.26, step), (0.34, plant), (0.40, hit), (0.46, push), (0.56, recoil),
            (0.64, back), (0.70, R0), (0.8, R0)]
    return Track(keys, {}, town_layers(0.8, [(0.40, 1.0)]))


def atk_headbutt(K):
    """A step in, the left hand grabs the collar and pulls (the right foot dragged up), the head cocks back and snaps
    forward into the face, bounces off; it lets go and steps back."""
    W = Town(K)
    R0 = W.R0
    reach = K.pose(dhips=(0.0, -0.06, -0.02), lean=6, chest={"t": -4}, shL={"t": -8},
                   hand_L=W.L(0.10, -0.62, 1.36, (0.75, 0.3, -0.6), palm=FWD, flex=-10),
                   foot_L=W.footL(-0.01, -0.15, 0.08, 10))
    grab = K.mod(reach, hips=(-0.01, -0.22, 0.88), lean=10, chest={"f": -4, "t": -6}, neck={"f": -2}, head={"f": 4},
                 shL={"t": -12}, hand_L=W.L(0.06, -0.92, 1.42, (0.75, 0.3, -0.6), palm=FWD, flex=40),
                 hand_R=W.R(-0.30, -0.26, 1.10, flex=15), foot_L=W.footL(-0.01, -0.30), foot_R=W.footR(pitch=40))
    pull = K.mod(grab, hips=(-0.01, -0.30, 0.89), lean=4, spine={"f": 4}, chest={"f": 8, "t": -4}, neck={"f": 14},
                 head={"f": 12}, hand_L=W.L(0.06, -0.84, 1.40, (0.75, 0.3, -0.6), palm=FWD, flex=50),
                 foot_R=W.footR(0.01, -0.16, 0.06, 30))
    hit = K.mod(pull, hips=(-0.01, -0.42, 0.90), lean=14, spine={"f": -4}, chest={"f": -8, "t": 0},
                neck={"f": -14}, head={"f": 14}, hand_L=W.L(0.06, -0.80, 1.40, (0.75, 0.3, -0.6), palm=FWD, flex=50),
                foot_R=W.footR(0.02, -0.22))
    recoil = K.mod(hit, hips=(-0.01, -0.38, 0.89), lean=12, chest={"f": -4}, neck={"f": -2}, head={"f": 22},
                   hand_L=W.L(0.07, -0.82, 1.39, (0.75, 0.3, -0.6), palm=FWD, flex=35))
    let = K.mod(recoil, hips=(-0.01, -0.26, 0.89), lean=8, spine={"f": 0}, chest={"f": -2}, neck={"f": 0},
                head={"f": 4}, shL={"t": 0}, hand_L=W.L(0.22, -0.46, 1.12, flex=15),
                foot_R=W.footR(0.0, -0.08, 0.06, 30))
    rdown = K.mod(let, hips=(-0.01, -0.16, 0.89), foot_R=W.footR())
    lmid = K.mod(rdown, hips=(-0.01, -0.06, 0.90), lean=4, foot_L=W.footL(-0.01, -0.14, 0.07, 14))
    keys = [(0.0, R0), (0.08, reach), (0.16, grab), (0.26, pull), (0.36, hit), (0.42, recoil), (0.49, let),
            (0.54, rdown), (0.58, lmid), (0.62, R0), (0.7, R0)]
    return Track(keys, {"neck": 0.6, "head": 0.6}, town_layers(0.7, [(0.36, 1.4)]))


def atk_tackle_low(K):
    """Drops low, arms spread, then dives at the legs with a long step, the arms wrapping the thighs and squeezing,
    the head up; rises and steps back."""
    W = Town(K)
    R0 = W.R0
    low_pole = (0.80, 0.30, 0.35)
    drop = K.pose(dhips=(0.0, 0.05, -0.20), lean=28, spine={"f": -8}, chest={"f": -8}, neck={"f": 16}, head={"f": 14},
                  shL={"t": -6}, shR={"t": 6}, hand_L=W.L(0.34, -0.38, 0.66, low_pole, flex=15),
                  hand_R=W.R(-0.36, -0.34, 0.64, low_pole, flex=15), foot_R=W.footR(pitch=40))
    dive = K.mod(drop, hips=(-0.01, -0.22, 0.66), lean=48, spine={"f": -12}, chest={"f": -12}, neck={"f": 26},
                 head={"f": 18}, **W.pair(0.27, -0.80, 0.65, low_pole, palm=IN, flex=-10),
                 foot_L=W.footL(-0.01, -0.20, 0.07, 10), foot_R=W.footR(pitch=55))
    plant = K.mod(dive, hips=(-0.01, -0.36, 0.60), lean=56, foot_L=W.footL(-0.02, -0.38))
    hit = K.mod(plant, hips=(-0.05, -0.40, 0.58), lean=60, neck={"f": 30, "t": -10}, head={"f": 16, "t": -18},
                **W.pair(0.20, -1.00, 0.55, low_pole, palm=IN, flex=30))
    squeeze = K.mod(hit, hips=(-0.05, -0.37, 0.58), lean=56, chest={"f": -16},
                    **W.pair(0.15, -0.96, 0.55, low_pole, palm=IN, flex=45))
    rise = K.mod(squeeze, hips=(-0.01, -0.26, 0.72), lean=30, spine={"f": -6}, chest={"f": -6}, neck={"f": 10, "t": 0},
                 head={"f": 6, "t": -6}, **W.pair(0.27, -0.55, 0.85, flex=15), foot_R=W.footR(pitch=34))
    back = K.mod(rise, hips=(-0.01, -0.08, 0.84), lean=12, spine={"f": -2}, chest={"f": -2}, neck={"f": 2},
                 head={"f": 2, "t": 0}, **W.pair(0.24, -0.40, 0.98, flex=15),
                 foot_L=W.footL(-0.01, -0.18, 0.08, 14), foot_R=W.footR())
    keys = [(0.0, R0), (0.14, drop), (0.28, dive), (0.36, plant), (0.46, hit), (0.56, squeeze), (0.70, rise),
            (0.82, back), (0.90, R0), (1.0, R0)]
    return Track(keys, {}, town_layers(1.0, [(0.46, 1.0)]))


def atk_flail(K):
    """Four wild alternating swipes, right, left, right, left, the body thrown about by them: a stumble forward on
    the left foot, the right foot caught out to the side, rolling; it steps back."""
    W = Town(K)
    R0 = W.R0
    up = (0.75, 0.40, -0.50)

    def hitR(y, z, x=-0.04):
        return W.R(x, y, z, (0.7, 0.2, -0.7), palm=FWD, flex=15)

    def hitL(y, z, x=0.02):
        return W.L(x, y, z, (0.7, 0.2, -0.7), palm=FWD, flex=15)

    def upR(hy):
        return W.R(-0.40, hy + 0.02, 1.56, up, palm=FWD, flex=-20)

    def upL(hy):
        return W.L(0.38, hy + 0.02, 1.54, up, palm=FWD, flex=-20)

    lowR = W.R(0.20, -0.64, 1.00, (0.5, -0.3, -0.8), palm=DOWN, flex=25)
    lowL = W.L(-0.22, -0.64, 1.00, (0.5, -0.3, -0.8), palm=DOWN, flex=25)
    k1 = K.pose(dhips=(0.0, 0.03, -0.03), yaw=-8, spine={"t": -8}, chest={"t": -18}, head={"t": 10, "f": 4},
                hand_R=upR(0.03), hand_L=W.L(0.24, -0.50, 1.24, flex=10))
    h1 = K.mod(k1, hips=(-0.01, -0.16, 0.87), lean=12, yaw=8, roll=4, spine={"t": 8}, chest={"t": 18},
               head={"t": -8}, hand_R=hitR(-0.82, 1.36), hand_L=upL(-0.12), foot_L=W.footL(-0.01, -0.10, 0.06, 15))
    f1 = K.mod(h1, hips=(-0.02, -0.18, 0.86), lean=14, yaw=12, chest={"t": 24}, hand_R=lowR,
               foot_L=W.footL(-0.01, -0.20))
    h2 = K.mod(f1, hips=(0.01, -0.22, 0.85), lean=16, yaw=-8, roll=-5, spine={"t": -8}, chest={"t": -20},
               head={"t": 10}, hand_L=hitL(-0.88, 1.30), hand_R=upR(-0.22))
    f2 = K.mod(h2, yaw=-12, chest={"t": -26}, hand_L=lowL, foot_R=W.footR(-0.04, -0.12, 0.07, 30))
    h3 = K.mod(f2, hips=(-0.05, -0.26, 0.82), lean=18, yaw=6, roll=7, spine={"t": 6}, chest={"t": 16},
               head={"t": -12, "r": 10}, hand_R=hitR(-0.86, 1.20, -0.08),
               hand_L=W.L(0.44, -0.36, 1.48, up, palm=FWD, flex=-20),
               foot_R=W.footR(-0.06, -0.22))
    f3 = K.mod(h3, yaw=10, chest={"t": 24}, hand_R=lowR)
    h4 = K.mod(f3, hips=(0.0, -0.24, 0.83), lean=16, yaw=-10, roll=-7, spine={"t": -8}, chest={"t": -22},
               head={"t": 12, "r": -8}, hand_L=hitL(-0.88, 1.40), hand_R=W.R(-0.38, -0.12, 1.30, up, flex=0))
    f4 = K.mod(h4, hips=(-0.01, -0.20, 0.84), yaw=-14, chest={"t": -26}, hand_L=lowL)
    rb = K.mod(f4, hips=(-0.01, -0.14, 0.87), lean=10, yaw=-4, roll=0, spine={"t": -2}, chest={"t": -6},
               head={"t": 2, "r": 0}, hand_L=W.L(0.22, -0.46, 1.08, flex=10), hand_R=W.R(-0.30, -0.30, 1.06, flex=10),
               foot_R=W.footR(-0.03, -0.10, 0.07, 30))
    rp = K.mod(rb, hips=(-0.01, -0.10, 0.88), foot_R=W.footR())
    lb = K.mod(rp, hips=(-0.01, -0.05, 0.90), lean=5, foot_L=W.footL(-0.01, -0.10, 0.07, 15))
    keys = [(0.0, R0), (0.14, k1), (0.30, h1), (0.38, f1), (0.48, h2), (0.56, f2), (0.66, h3), (0.74, f3),
            (0.84, h4), (0.90, f4), (0.96, rb), (1.00, rp), (1.04, lb), (1.08, R0), (1.2, R0)]
    return Track(keys, {"neck": 2.6, "head": 3.4}, town_layers(1.2, [(0.30, 0.6), (0.48, 0.6), (0.66, 0.6),
                                                                      (0.84, 0.6)]))


def atk_bite_quick(K):
    """The runners' bite: a half step, the hands clutching, the head cocked back then snapped in, a tear back."""
    W = Town(K)
    R0 = W.R0
    grip = (0.7, 0.3, -0.6)
    cock = K.pose(dhips=(0.0, 0.02, -0.03), lean=0, chest={"f": 4}, neck={"f": 12}, head={"f": 14, "r": 6},
                  shL={"s": 12}, shR={"s": 12}, **W.pair(0.23, -0.38, 1.10, flex=20),
                  foot_L=W.footL(-0.01, -0.10, 0.07, 12))
    snap = K.mod(cock, hips=(-0.01, -0.24, 0.87), lean=10, spine={"f": -3}, chest={"f": -6}, neck={"f": -16},
                 head={"f": 10, "r": -4, "t": -6}, **W.pair(0.22, -0.74, 1.12, grip, palm=IN, flex=45),
                 foot_L=W.footL(-0.01, -0.22), foot_R=W.footR(pitch=40))
    bite = K.mod(snap, hips=(-0.01, -0.32, 0.86), lean=13, chest={"f": -8}, neck={"f": -24},
                 head={"f": 16, "t": -10, "r": -8})
    tear = K.mod(bite, hips=(-0.01, -0.22, 0.87), lean=8, neck={"f": -8}, head={"f": 26, "t": 4, "r": 4},
                 **W.pair(0.22, -0.72, 1.10, grip, palm=IN, flex=35))
    back = K.mod(tear, hips=(-0.01, -0.08, 0.89), lean=4, spine={"f": 0}, chest={"f": -2}, neck={"f": 0},
                 head={"f": 4, "t": 0, "r": 0}, shL={"s": 0}, shR={"s": 0},
                 hand_L=W.L(0.18, -0.42, 1.08, flex=10), hand_R=W.R(-0.24, -0.30, 1.05, flex=10),
                 foot_L=W.footL(-0.01, -0.10, 0.07, 12), foot_R=W.footR())
    keys = [(0.0, R0), (0.08, cock), (0.18, snap), (0.24, bite), (0.31, tear), (0.37, back), (0.41, R0), (0.5, R0)]
    return Track(keys, {"spine": 0.6, "chest": 0.8, "neck": 0.6, "head": 0.8}, town_layers(0.5, [(0.24, 1.0)]))


TOWN = {f.__name__: f for f in (atk_lunge_bite, atk_grab_pull, atk_overhead, atk_backhand, atk_claw_left, atk_shove,
                                atk_headbutt, atk_tackle_low, atk_flail, atk_bite_quick)}


# ---------------------------------------------------------------- the clips' list (names, kinds, timing, blows)
#
# strike: the bones that land the blow and the way it travels (the contact point is the furthest point of those
# bones' drawn mesh that way); probes: points printed at the hits while baking (bone, point in its frame, town size).

BERSERKER, LUCKY, HEAVY = {}, {}, {}
HANDS = ["hand.L", "hand.R"]
CLIPS = [
    dict(clip="atk_lunge_bite", kind="town", length=1.0, hits=[0.52], strike=(["head"], (0.0, -1.0, -0.4)),
         probes=[("head", MOUTH)], sheet=[0.0, 0.12, 0.22, 0.30, 0.38, 0.52, 0.68, 0.84]),
    dict(clip="atk_grab_pull", kind="town", length=1.1, hits=[0.40], strike=(HANDS, (0.0, -1.0, 0.0)),
         probes=[("hand.L", TIP), ("hand.R", TIP)], sheet=[0.0, 0.12, 0.24, 0.40, 0.52, 0.66, 0.80, 0.94]),
    dict(clip="atk_overhead", kind="town", length=1.0, hits=[0.52], strike=(HANDS, (0.0, -0.5, -1.0)),
         probes=[("hand.L", TIP), ("hand.R", TIP)], sheet=[0.0, 0.14, 0.26, 0.40, 0.48, 0.52, 0.60, 0.80]),
    dict(clip="atk_backhand", kind="town", length=0.8, hits=[0.38], strike=(["hand.R"], (-1.0, -0.6, 0.0)),
         probes=[("hand.R", TIP)], sheet=[0.0, 0.14, 0.26, 0.34, 0.38, 0.44, 0.54, 0.66]),
    dict(clip="atk_claw_left", kind="town", length=0.6, hits=[0.28], strike=(["hand.L"], (-0.4, -1.0, -0.4)),
         probes=[("hand.L", TIP)], sheet=[0.0, 0.10, 0.18, 0.24, 0.28, 0.32, 0.40, 0.50]),
    dict(clip="atk_shove", kind="town", length=0.8, hits=[0.40], strike=(HANDS, (0.0, -1.0, 0.0)),
         probes=[("hand.L", TIP), ("hand.R", TIP)], sheet=[0.0, 0.14, 0.26, 0.34, 0.40, 0.46, 0.56, 0.66]),
    dict(clip="atk_headbutt", kind="town", length=0.7, hits=[0.36], strike=(["head"], (0.0, -1.0, 0.0)),
         probes=[("head", BROW), ("hand.L", TIP)], sheet=[0.0, 0.08, 0.16, 0.26, 0.32, 0.36, 0.42, 0.54]),
    dict(clip="atk_tackle_low", kind="town", length=1.0, hits=[0.46], strike=(HANDS, (0.0, -1.0, 0.0)),
         probes=[("hand.L", TIP), ("hand.R", TIP), ("head", BROW)], sheet=[0.0, 0.14, 0.28, 0.38, 0.46, 0.56, 0.70, 0.84]),
    dict(clip="atk_flail", kind="town", length=1.2, hits=[0.30, 0.48, 0.66, 0.84],
         strike=(HANDS, (0.0, -1.0, -0.3)), probes=[("hand.L", TIP), ("hand.R", TIP)],
         sheet=[0.0, 0.14, 0.30, 0.40, 0.48, 0.66, 0.84, 1.00]),
    dict(clip="atk_bite_quick", kind="town", length=0.5, hits=[0.24], strike=(["head"], (0.0, -1.0, -0.4)),
         probes=[("head", MOUTH)], sheet=[0.0, 0.08, 0.14, 0.20, 0.24, 0.30, 0.36, 0.42]),
]
INFO = {c["clip"]: c for c in CLIPS}


def sheet_frames(info, f0, f1):
    if info.get("sheet"):
        return sorted(set(int(round(t * FPS)) for t in info["sheet"]))
    n = f1 - f0
    return sorted(set(int(round(f0 + n * k / 7.0)) for k in range(8)))


# ---------------------------------------------------------------- building

def build(out, only, export, dump=False):
    import build_attacks as ba
    import build_heavyarm as ha
    import build_human as bh
    bh.reset()
    arm, body = ha.load_rig(["idle", "dual_1"])
    made = []
    want = [c for c in CLIPS if only is None or c["clip"] in only]
    kinds = {c["kind"] for c in want} | ({"town", "lucky", "heavy"} if dump else set())
    if "town" in kinds:
        act = bpy.data.actions["dual_1"]
        kit = Kit(arm, body, ref_pose(arm, arm, act, act.frame_range[0], 1.0), 1.0, "town")
        check_ready(kit)
        if dump:
            show(kit)
        for c in want:
            if c["kind"] == "town":
                keyed = bake(kit, c["clip"], c["length"], TOWN[c["clip"]](kit), probes_of(c))
                made.append(key_action(arm, c["clip"], keyed))
    if "berserker" in kinds:
        # Exactly as berserker_clips.py poses him (its solver, its contacts, on the town body): bz_idle's crouch.
        rig = bz.Rig(arm, body)
        for c in want:
            if c["kind"] == "berserker":
                act, _summary = bz.bake(rig, c["clip"], c["length"], BERSERKER[c["clip"]](), False)
                made.append(act)
    for kind, start in (("lucky", "lucky_idle"), ("heavy", "heavy_idle")):
        if kind not in kinds:
            continue
        # On the special's own rig (lucky.glb / heavyarm.glb), from its own start pose as the game shows it.
        barm, meshes = ba.load_body(ba.BODIES[kind]["glb"])
        bbody = max(meshes, key=lambda o: len(o.data.vertices))
        clips, src = ba.load_clips(ba.BODIES[kind]["anims"], [start])
        act = clips[start]
        scale = ba.BODIES[kind]["scale"]
        kit = Kit(barm, bbody, ref_pose(barm, src, act, act.frame_range[0], scale), scale, kind)
        check_ready(kit)
        if dump:
            show(kit)
        for c in want:
            if c["kind"] == kind:
                fn = LUCKY[c["clip"]] if kind == "lucky" else HEAVY[c["clip"]]
                keyed = bake(kit, c["clip"], c["length"], fn(kit), probes_of(c))
                made.append(key_action(arm, c["clip"], keyed))
        for ob in [barm, src] + meshes:
            bpy.data.objects.remove(ob, do_unlink=True)
    keep = {act.name for act in made}
    print("MADE", len(keep), sorted(keep))
    if WARN:
        print("WARNINGS", WARN)
    if export:
        for act in list(bpy.data.actions):
            if act.name not in keep:
                bpy.data.actions.remove(act)
        ha.export(arm, out, True)


def show(kit):
    """The start pose's joints (for posing by hand): where each is, in this body's own size."""
    rig = kit.rig
    rig.zoff = dict(kit.zoff0)
    kit.tw_prev = dict(kit.tw0)
    M, _r = solve(kit, kit.ready, {})
    s = kit.scale
    pts = {"hips": M["hips"].translation, "neck": M["neck"].translation, "head": M["head"].translation,
           "mouth": M["head"] @ (Vector(MOUTH) * s)}
    for side in "LR":
        for b in ("upper_arm", "forearm", "hand", "thigh", "shin", "foot", "toe"):
            pts["%s.%s" % (b, side)] = M["%s.%s" % (b, side)].translation
        pts["tip." + side] = M["hand." + side] @ Vector((0.0, rig.length["hand." + side] * 1.6, 0.0))
    for k, v in pts.items():
        print("JOINT %-6s %-12s (%.3f, %.3f, %.3f)" % (kit.name, k, v.x, v.y, v.z))
    print("LENGTHS", kit.name, {b: round(rig.length[b], 3) for b in ("upper_arm.R", "forearm.R", "hand.R", "upper_arm.L",
                                                                    "forearm.L", "thigh.L", "shin.L", "foot.L")})


def probes_of(c):
    return [(h, "%s %s" % (bone, "tip" if bone.startswith("hand") else ("mouth" if pt == MOUTH else "brow")), bone, pt)
            for h in c["hits"] for bone, pt in c.get("probes", [])]


def check_ready(kit):
    """Frame 0 against the start pose it was derived from: the furthest any joint is off (m)."""
    rig = kit.rig
    rig.zoff = dict(kit.zoff0)
    kit.tw_prev = dict(kit.tw0)
    M, reach = solve(kit, kit.ready, {})
    worst = max((M[b].translation - kit.base[b].translation).length for b in M)
    tips = max(((M[b] @ Vector((0.0, rig.length[b], 0.0))) - (kit.base[b] @ Vector((0.0, rig.length[b], 0.0)))).length
               for b in M)
    print("READY", kit.name, "joints off by", round(worst, 4), "bone tips by", round(tips, 4),
          "reach", {k: round(v, 3) for k, v in reach.items()})
    for k in LIMBS:
        print("  ", k, {a: (tuple(round(x, 3) for x in v) if isinstance(v, tuple) else round(v, 2))
                        for a, v in kit.ready["limbs"][k].items()})
    print("   hips", tuple(round(x, 3) for x in kit.ready["hips"]))
