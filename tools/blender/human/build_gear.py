"""Wearable player gear: one GLB per piece, skinned to the town skeleton like the modular hair.

  blender -b --factory-startup --python tools/blender/human/build_gear.py -- [refs] [export] [preview] [icons] [check]
          [only=<id>[,<id>...]] [full]

  refs     cache the rest-pose triangles of the 5 survivors + 14 lobby outfits (once; work/v79/gear/cache)
  export   build the pieces -> game/assets/characters/gear/gear_<id>.glb (+ gear.json)
  preview  fit sheets: each piece on two survivors, idle and mid-run, front and three-quarter -> work/v79/gear/<id>.png
  full     the full-loadout sheet -> work/v79/gear/full_loadout.png
  icons    256 px item icons -> game/assets/ui/items/<id>.png (Blender; the 0.89 cos_ pieces only, unless
           iconsdir=<dir> says where else to put them)
  check    poke-through numbers for every piece on every survivor (and 3 bulky outfits) through the town clips
  fits     0.89: each face piece on all five survivors, their own hair on -> work/v89/cosmetics/gear/<id>_fit.png
  combos   0.89: head and face pieces worn together -> work/v89/cosmetics/gear/combos.png

0.89 (Sleepy Store): sixteen cos_ pieces, ten for the head and six for the face (slot "face"). Build them alone with
only=cos_...: their cache, textures and sheets go to work/v89/cosmetics/gear, gear.json gets their entries merged in
(every other entry is kept as it is) and each entry says hides_hair.

Pieces are built in layer order (trousers, boots, leg guards, jackets, shoulder plates, helmets, backpack): each layer is
fitted outside the bodies and outside the cached pieces of the layers under it.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_human as bh  # noqa: E402
import gear_kit as gk  # noqa: E402

LOWER_PANTS = ["pants_cargo", "jeans_black", "pants_tactical"]
FEET = ["boots_combat", "boots_work", "sneakers_high", "boots_rubber"]
LOWER = LOWER_PANTS + ["legguard_riot"]
BODY = ["jacket_hooded", "jacket_leather", "jacket_field", "vest_plate", "armor_riot_chest"]
SHOULDER = ["pauldron_leather", "pauldron_riot", "pauldron_tactical", "pauldron_scrap"]
HEAD = ["cap_baseball", "beanie", "hardhat", "helmet_tactical", "helmet_riot"]

ITEMS = {}


def item(gid, slot, name, refs=(), hides_hair=None):
    def deco(fn):
        ITEMS[gid] = dict(id=gid, slot=slot, name=name, build=fn, refs=list(refs),
                          hides_hair=(slot == "head") if hides_hair is None else bool(hides_hair))
        return fn
    return deco


TORSO_C_Y = -0.015
HEAD_C = Vector((0.0, -0.022, 1.665))


# ================================================================ shared shells

def neck_drop(neck_z=1.455, neck_r=0.094):
    return lambda co: (co.z > neck_z and bh.neck_r(co) < neck_r) or co.z > 1.535


def jacket_shell(body, trees, hem=0.90, sleeve=0.705, open_front=0.0, ratio=1.0, base=0.011, margin=0.008,
                 drape_rounds=4):
    nd = neck_drop()

    def drop(co):
        if nd(co):
            return True
        if open_front and co.y < -0.035 and abs(co.x) < open_front and co.z < 1.5:
            return True
        return False
    ob = gk.shell(body, "Jacket", [((0, 0, 1.56), (0, 0, 1)), ((0, 0, hem), (0, 0, -1)),
                                    ((sleeve, 0, 0), (1, 0, 0)), ((-sleeve, 0, 0), (-1, 0, 0))], drop, ratio)
    bh.inflate(ob, lambda co, n: base, smooth_iters=3)
    mg = gk.joint_margin(margin)
    gk.fit_shell(ob, trees, mg, iters=2, spread=8)
    gk.drape(ob, trees, mg, rounds=drape_rounds)
    # The hem hangs from the hips: the thighs only nudge it. The chest panels move like a vest (the arms pull them
    # less), and the weights are eased over the elbows and armpits.
    gk.damp_bones(ob, {"thigh.L", "thigh.R"}, lambda co: 0.08 + 0.92 * min(1.0, max(0.0, (co.z - hem) / 0.16)), "hips")
    gk.damp_bones(ob, {"upper_arm.L", "upper_arm.R"}, lambda co: 0.5 + 0.5 * min(1.0, max(0.0, (abs(co.x) - 0.14) / 0.06)),
                  "chest")
    gk.smooth_weights(ob, lambda c: max(0.0, 1.0 - abs(abs(c[0]) - 0.47) / 0.12) if c[2] > 1.3 else 0.0, iters=6)
    gk.smooth_weights(ob, lambda c: max(0.0, 1.0 - abs(abs(c[0]) - 0.20) / 0.08) if c[2] > 1.25 else 0.0, iters=4)
    print("  jacket verts", len(ob.data.vertices))
    return ob


def pants_shell(body, trees, top=1.0, z0=0.10, ratio=1.0, base=0.012, margin=0.008, drape_rounds=3):
    ob = gk.shell(body, "Pants", [((0, 0, top), (0, 0, 1)), ((0, 0, z0), (0, 0, -1))], None, ratio)
    bh.inflate(ob, lambda co, n: base, smooth_iters=3)
    mg = gk.joint_margin(margin)
    gk.fit_shell(ob, trees, mg, iters=2, spread=8)
    gk.drape(ob, trees, mg, rounds=drape_rounds)
    # The waistband moves with the hips and the small of the back (as tucked-in tops and vests do), not with the
    # thighs; the weights are eased over the knees and the hip creases.
    gk.damp_bones(ob, {"thigh.L", "thigh.R"}, lambda co: 1.0 - 0.85 * min(1.0, max(0.0, (co.z - 0.90) / 0.07)), "hips")
    gk.smooth_weights(ob, lambda c: max(0.0, 1.0 - abs(c[2] - 0.51) / 0.14), iters=6)
    gk.smooth_weights(ob, lambda c: max(0.0, 1.0 - abs(c[2] - 0.90) / 0.07), iters=3)
    print("  pants verts", len(ob.data.vertices))
    return ob


def boundary_loops(ob):
    """Open-edge loops of a mesh as lists of vertex indices."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bedges = [e for e in bm.edges if e.is_boundary]
    adj = {}
    for e in bedges:
        a, b = e.verts[0].index, e.verts[1].index
        adj.setdefault(a, []).append(b)
        adj.setdefault(b, []).append(a)
    seen, loops = set(), []
    for s in adj:
        if s in seen:
            continue
        loop, prev, cur = [s], None, s
        seen.add(s)
        while True:
            nxt = [v for v in adj[cur] if v != prev and v not in seen]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            seen.add(cur)
            loop.append(cur)
        loops.append(loop)
    co = [bm.verts[i].co.copy() for i in range(len(bm.verts))]
    bm.free()
    return loops, co


def neck_curve(ob, n=40, sigma=0.22):
    """The jacket's neckline as a smooth closed curve (azimuth-ordered points), from its highest open-edge loop."""
    loops, vco = boundary_loops(ob)
    neck = max(loops, key=lambda L: sum(vco[i].z for i in L) / len(L))
    pts = [vco[i] for i in neck]
    az = np.array([math.atan2(p.x, -(p.y - TORSO_C_Y)) for p in pts])
    rr = np.array([math.hypot(p.x, p.y - TORSO_C_Y) for p in pts])
    zz = np.array([p.z for p in pts])
    out = []
    for k in range(n):
        a = -math.pi + k / n * math.tau
        da = np.abs(((az - a + math.pi) % math.tau) - math.pi)
        w = np.exp(-(da / sigma) ** 2)
        r = float((w * rr).sum() / w.sum())
        z = float((w * zz).sum() / w.sum())
        out.append(Vector((r * math.sin(a), TORSO_C_Y - r * math.cos(a), z)))
    return out


def torso_hit(tr, z, a, cy=TORSO_C_Y, tries=8):
    """Outermost point of tr at height z (or a little lower when nothing is there) in azimuth a."""
    d = Vector((math.sin(a), -math.cos(a), 0.0))
    for k in range(tries):
        zz = z - 0.008 * k
        hit = gk.hull_hit(tr, Vector((0, cy, zz)) + d * 0.6, -d, 1.0)
        if hit is not None:
            return Vector((hit.x, hit.y, z))
    return Vector((0, cy, z)) + d * 0.15


def band_bump(ob, sel, amount):
    """Moves selected vertices out along their normals (cuffs, hem bands)."""
    co, _ = gk.arrays(ob)
    nor, _ = gk.vert_normals(ob)
    co = co + nor * (amount * sel.astype(np.float32))[:, None]
    gk.set_co(ob, co)


# ================================================================ torso / limb hull helpers

def torso_tree(refs):
    """Outermost hull of the torso only (arms, hands and head left out)."""
    return gk.union_tree(refs, keep=lambda c: ~(((np.abs(c[:, 0]) > 0.205) & (c[:, 2] > 1.25)) | (c[:, 2] > 1.56)
                                                | (np.abs(c[:, 0]) > 0.5)))


def leg_tree(refs, side):
    s = 1.0 if side == "L" else -1.0
    return gk.union_tree(refs, keep=lambda c: (c[:, 0] * s > 0.005) & (c[:, 2] < 1.05) & (np.abs(c[:, 0]) < 0.4))


def head_tree(refs):
    return gk.union_tree(refs, keep=lambda c: (c[:, 2] > 1.50) & (np.abs(c[:, 0]) < 0.2))


def arm_tree(refs, side):
    s = 1.0 if side == "L" else -1.0
    return gk.union_tree(refs, keep=lambda c: (c[:, 0] * s > 0.0) & (c[:, 2] > 1.10) & (c[:, 2] < 1.62))


def torso_rows(tr, z_list, a_list, clearance, cy=TORSO_C_Y, bulge=None):
    """Rows (per z) of points (per azimuth, 0 = front, + towards +x) on the torso hull."""
    spec = []
    for z in z_list:
        row = []
        for a in a_list:
            d = Vector((math.sin(a), -math.cos(a), 0.0))
            row.append((Vector((0, cy, z)) + d * 0.6, -d))
        spec.append(row)
    rows = gk.hull_rows(tr, spec, clearance)
    if bulge:
        for i, z in enumerate(z_list):
            for j, a in enumerate(a_list):
                d = Vector((math.sin(a), -math.cos(a), 0.0))
                rows[i][j] = rows[i][j] + d * bulge(i, j)
    return rows


# ================================================================ plates and straps on a limb / torso axis

def axis_frame(axis_dir, ref_dir, side_dir=None):
    ax = Vector(axis_dir).normalized()
    ref = Vector(ref_dir).normalized()
    side = Vector(side_dir).normalized() if side_dir is not None else ax.cross(ref).normalized()
    return ax, ref, side


def axis_patch(tr, origin, axis_dir, ref_dir, heights, angles_of, n_a, clear, bulge=None, side_dir=None, spread=4,
               r0=0.6, miss=0.09):
    """Rows of points over the outermost hull around an axis: row i at origin + axis*heights[i], columns at the
    angles angles_of(t) gives (a0, a1) for t = i/(rows-1); radius = hull + clear (+ bulge(u, t)), max-smoothed."""
    ax, ref, side = axis_frame(axis_dir, ref_dir, side_dir)
    n_r = len(heights)
    dirs, cents, req = [], [], np.zeros((n_r, n_a), np.float32)
    for i, h in enumerate(heights):
        t = i / max(n_r - 1, 1)
        a0, a1 = angles_of(t)
        c = Vector(origin) + ax * h
        rowd = []
        for j in range(n_a):
            u = j / max(n_a - 1, 1)
            a = a0 + (a1 - a0) * u
            d = (ref * math.cos(a) + side * math.sin(a)).normalized()
            hit = gk.hull_hit(tr, c + d * r0, -d, r0 * 1.5)
            rr = (hit - c).dot(d) if hit is not None else miss
            req[i, j] = rr + clear + (bulge(u, t) if bulge else 0.0)
            rowd.append(d)
        dirs.append(rowd)
        cents.append(c)
    r = req.copy()
    for _ in range(spread):
        avg = r.copy()
        avg[1:-1, 1:-1] = (r[:-2, 1:-1] + r[2:, 1:-1] + r[1:-1, :-2] + r[1:-1, 2:]) / 4
        r = np.maximum(req, avg)
    return [[cents[i] + dirs[i][j] * float(r[i, j]) for j in range(n_a)] for i in range(n_r)]


def plate(name, part_name, rows, axis_line, thick, bevel_w=0.003, closed=False):
    ob = gk.grid(name, rows, closed, part_name)
    gk.face_out(ob, axis=axis_line)
    gk.solidify(ob, thick)
    if bevel_w > 0:
        gk.bevel(ob, bevel_w, 1, 50.0)
    return ob


def box_on(tr, origin, direction, size, part_name, clear=0.002, up=(0, 0, 1), name="Box", bevel_w=0.002, sink=0.0):
    """A box lying on the hull where a ray from origin along -direction lands (size: along surface x, along up,
    outwards)."""
    d = Vector(direction).normalized()
    hit = gk.hull_hit(tr, Vector(origin) + d * 0.6, -d, 1.2)
    if hit is None:
        hit = Vector(origin) + d * 0.1
    fr = gk.frame_from(d, up)
    centre = hit + d * (clear + size[2] / 2 - sink)
    return gk.box(name, centre, size, part_name, rot=fr, bevel_w=bevel_w)


def rivet(centre, normal, r=0.004, h=0.003, part_name="metal"):
    n = Vector(normal).normalized()
    return gk.cylinder("Rivet", Vector(centre) + n * (h / 2), n, r, h, part_name, seg=8)


def side_dir_for(s):
    return Vector((0, -1, 0))


# ================================================================ HEAD

def head_dir(a, phi):
    return Vector((math.sin(phi) * math.sin(a), -math.sin(phi) * math.cos(a), math.cos(phi)))


def head_radius(tr, a, phi):
    d = head_dir(a, phi)
    hit = gk.hull_hit(tr, HEAD_C + d * 0.4, -d, 0.6)
    return (hit - HEAD_C).length if hit is not None else 0.09


def head_dome(tr, n_a, n_t, band_z, clear_top, clear_band, phi_extra=None, spread=6):
    """Rows from the crown (t=0) down to a band whose height per azimuth is band_z(a); radius = hull + clearance,
    max-smoothed so ears and brows only push it out gently."""
    azs = [k / n_a * math.tau for k in range(n_a)]
    phis_band = []
    for a in azs:
        lo, hi = 0.2, 2.4
        zt = band_z(a)
        for _ in range(22):
            mid = (lo + hi) / 2
            r = head_radius(tr, a, mid)
            z = (HEAD_C + head_dir(a, mid) * r).z
            if z > zt:
                lo = mid
            else:
                hi = mid
        phis_band.append((lo + hi) / 2)
    req = np.zeros((n_t, n_a), np.float32)
    for i in range(n_t):
        t = i / (n_t - 1)
        for j, a in enumerate(azs):
            phi = max(t * phis_band[j], 0.02)
            req[i, j] = head_radius(tr, a, phi) + clear_top + (clear_band - clear_top) * t
    r = req.copy()
    for _ in range(spread):
        avg = r.copy()
        avg[1:-1] = (r[:-2] + r[2:] + np.roll(r[1:-1], 1, 1) + np.roll(r[1:-1], -1, 1)) / 4
        avg[0] = r[0].mean()
        avg[-1] = (r[-2] + np.roll(r[-1], 1) + np.roll(r[-1], -1)) / 3
        r = np.maximum(req, avg)
    rows = []
    for i in range(n_t):
        t = i / (n_t - 1)
        rows.append([HEAD_C + head_dir(a, max(t * phis_band[j], 0.02)) * float(r[i, j]) for j, a in enumerate(azs)])
    return rows, azs, phis_band, r


def cap_ring(rows):
    """Closes the crown: rows[0] collapses onto its centre."""
    c = sum(rows[0], Vector()) / len(rows[0])
    rows[0] = [c.lerp(p, 0.02) for p in rows[0]]
    return rows


@item("cap_baseball", "head", "Baseball Cap")
def build_cap(arm, body, W, refs):
    tr = head_tree(refs)
    band = lambda a: 1.728 - 0.040 * (1 - math.cos(a)) / 2  # front 1.728, back 1.688
    rows, azs, phib, r = head_dome(tr, 36, 9, band, 0.010, 0.005)
    rows = cap_ring(rows)
    dome = gk.grid("CapDome", rows, True, "crown")
    gk.face_out(dome, centre=HEAD_C)
    gk.solidify(dome, 0.0035)
    # Pre-curved bill off the front of the band: a "D" outline, curved down at the sides, sloping down a little.
    brows = []
    n_b, a_max = 17, 1.12
    for ri in range(6):
        t = ri / 5
        row = []
        for k in range(n_b):
            a = -a_max + 2 * a_max * k / (n_b - 1)
            j = min(range(len(azs)), key=lambda q: abs(((azs[q] - a + math.pi) % math.tau) - math.pi))
            base_p = HEAD_C + head_dir(a, phib[j]) * float(r[-1, j])
            base_p.z = band(a) - 0.001
            h = Vector((math.sin(a), -math.cos(a), 0.0))
            span = math.cos(min(1.0, abs(a) / a_max) * math.pi / 2) ** 0.55
            ext = 0.074 * span * t
            side = (math.sin(a) / math.sin(a_max)) ** 2
            p = base_p + h * ext + Vector((0, 0, -ext * 0.30 - 0.022 * side * t - 0.004 * t))
            # The bill's own camber (crown in the middle, edges curled down).
            p.z += 0.006 * (1 - side) * math.sin(math.pi * t) * 0.5
            row.append(p)
        brows.append(row)
    bill = gk.grid("CapBill", brows, False, "bill")
    gk.face_out(bill, outward=lambda c: Vector((0, 0, 1)))
    gk.solidify(bill, 0.0045, offset=0.0)
    top = HEAD_C + Vector((0, 0, float(r[0].mean())))
    button = gk.cylinder("Button", top + Vector((0, 0, 0.001)), (0, 0, 1), 0.0075, 0.005, "crown", seg=10)
    ob = gk.join([dome, bill, button], "Cap")
    gk.rigid(ob, {"head": 1.0})
    seam_as = [0.0, math.pi / 3, 2 * math.pi / 3, math.pi, 4 * math.pi / 3, 5 * math.pi / 3]

    def extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - np.asarray(HEAD_C, np.float32)
        az = np.arctan2(rel[:, 0], -rel[:, 1])
        rxy = np.hypot(rel[:, 0], rel[:, 1])
        dmin = np.full(len(P), 9.0, np.float32)
        for s in seam_as:
            dmin = np.minimum(dmin, np.abs(((az - s + math.pi) % math.tau) - math.pi) * rxy)
        seam = gk.smooth(0.0022, 0.0, dmin) * (rel[:, 2] > 0.025)
        c = gk.mix(c, c * 0.55, seam)
        h -= 0.0004 * seam
        stitch = (np.abs(dmin - 0.0032) < 0.0007) & (np.sin(rxy * 0 + P[:, 2] * 1400.0) > 0)
        c = gk.mix(c, c * 1.5 + 0.02, stitch.astype(np.float32) * 0.6)
        # Sweat and salt line along the band.
        bandz = 1.712 - 0.026 * (1 - np.cos(az)) / 2
        near = gk.smooth(0.03, 0.0, P[:, 2] - bandz) * (rel[:, 2] < 0.06)
        c = gk.mix(c, np.array((0.20, 0.19, 0.17), np.float32), near * gk.smooth(0.45, 0.7, gk.fbm(P, 40.0, 3, 3)) * 0.45)
        return c, rough, metal, h

    def bill_extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - np.asarray(HEAD_C, np.float32)
        rr = np.hypot(rel[:, 0], rel[:, 1])
        for off in (0.006, 0.012, 0.018, 0.024):
            pass
        fray = gk.smooth(0.006, 0.0, B)
        c = gk.mix(c, np.array((0.22, 0.21, 0.20), np.float32), fray * 0.6)
        return c, rough, metal, h
    spec = {"crown": dict(kind="cloth", color=(0.032, 0.032, 0.035), rough=0.9, wear=0.7, dirt=0.3, extra=extra),
            "bill": dict(kind="cloth", color=(0.030, 0.030, 0.033), rough=0.88, wear=0.8, dirt=0.3, extra=bill_extra)}
    return ob, spec, dict(size=512)


# ================================================================ BODY

@item("jacket_hooded", "body", "Hooded Jacket", refs=LOWER)
def build_jacket_hooded(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = jacket_shell(body, trees)
    co, _ = gk.arrays(ob)
    # Ribbed cuffs and hem band stand a little proud.
    cuff = (np.abs(co[:, 0]) > 0.655)
    hemb = co[:, 2] < 0.905
    band_bump(ob, cuff | hemb, 0.0035)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("fleece"))
    # Hood lying down on the upper back: a padded pouch from the neckline down the shoulder blades.
    jt = gk.union_tree([("j", *gk.mesh_arrays(ob)[:2])])
    neck = neck_curve(ob, 40)
    z_top = min(p.z for p in neck if abs(((math.atan2(p.x, -(p.y - TORSO_C_Y)) - math.pi + math.pi) % math.tau) - math.pi) < 0.9) - 0.012
    hood_rows = []
    for i in range(10):
        t = i / 9
        z = z_top + (1.25 - z_top) * t
        half = 1.0 - 0.5 * (t ** 1.6)
        out = []
        for k in range(13):
            u = k / 12
            a = math.pi - half + 2 * half * u
            p = torso_hit(jt, z, a)
            lift = 0.004 + 0.028 * (math.sin(math.pi * u) ** 0.8) * (math.sin(math.pi * min(1.0, t * 1.1 + 0.12)) ** 0.7)
            d = Vector((math.sin(a), -math.cos(a), 0.0))
            out.append(p + d * lift)
        hood_rows.append(out)
    hood = gk.grid("Hood", hood_rows, False, "hood")
    gk.face_out(hood, axis=((0, TORSO_C_Y, 0.8), (0, TORSO_C_Y, 1.7)))
    gk.solidify(hood, 0.008)
    # Rolled hood rim / collar along the neckline (open at the zip), the zip pull and the drawcords.
    rim_pts = []
    for p in neck:
        a = math.atan2(p.x, -(p.y - TORSO_C_Y))
        if abs(a) < 0.16:
            continue
        d = Vector((p.x, p.y - TORSO_C_Y, 0)).normalized()
        rim_pts.append((a % math.tau, p + d * 0.009 + Vector((0, 0, 0.004))))
    rim_pts = [q for _, q in sorted(rim_pts, key=lambda x: x[0])]
    rim = gk.tube("HoodRim", rim_pts, 0.012, "hood", ring=8, closed=False)
    parts = [ob, hood, rim]
    for s in (-1, 1):
        ht = gk.hull_hit(jt, Vector((0.045 * s, -0.6, 1.44)), Vector((0, 1, 0)))
        top = Vector((0.045 * s, (ht.y - 0.004) if ht is not None else -0.12, 1.44))
        hit = gk.hull_hit(jt, Vector((0.045 * s, -0.6, 1.36)), Vector((0, 1, 0)))
        yb = (hit.y - 0.006) if hit is not None else -0.13
        cord = gk.tube("Cord", [top, Vector((0.047 * s, yb, 1.40)), Vector((0.049 * s, yb - 0.002, 1.33))], 0.0028, "cord", ring=5)
        tip = gk.cylinder("Aglet", Vector((0.049 * s, yb - 0.002, 1.322)), (0, 0, 1), 0.0034, 0.018, "metal", seg=6)
        parts += [cord, tip]
    hit = gk.hull_hit(jt, Vector((0, -0.6, 1.43)), Vector((0, 1, 0)))
    pull = gk.box("ZipPull", (0.0, (hit.y if hit else -0.12) - 0.006, 1.415), (0.011, 0.004, 0.028), "metal")
    parts.append(pull)
    shell_ref = gk.mesh_arrays(ob)
    extras = gk.join(parts[1:], "HoodBits")
    gk.weights_from(extras, ob, ["chest", "spine", "neck", "shoulder.L", "shoulder.R"], "chest")
    ob = gk.join([ob, extras], "JacketHooded")

    def fleece_extra(P, N, A, B, U, c, rough, metal, h):
        ax = np.abs(P[:, 0])
        cuffm = (ax > 0.655).astype(np.float32)
        hemm = (P[:, 2] < 0.905).astype(np.float32)
        rib = np.maximum(cuffm, hemm)
        ribs = np.where(cuffm > 0, np.sin(np.arctan2(P[:, 2] - 1.44, P[:, 1]) * 60.0),
                        np.sin(np.arctan2(P[:, 0], -(P[:, 1] - TORSO_C_Y)) * 140.0))
        h += 0.0005 * ribs * rib
        c = gk.mix(c, c * 0.8, rib * 0.5)
        # Zip down the centre front.
        front = (P[:, 1] < -0.05) & (P[:, 2] > 0.84)
        zipm = front & (np.abs(P[:, 0]) < 0.0065)
        teeth = (np.sin(P[:, 2] * 2600.0) > 0) & (np.abs(P[:, 0]) < 0.0028)
        tape = front & (np.abs(P[:, 0]) < 0.011)
        c = gk.mix(c, c * 0.7, tape.astype(np.float32))
        c = gk.mix(c, np.array((0.35, 0.34, 0.32), np.float32), (zipm & teeth).astype(np.float32))
        metal = np.where(zipm & teeth, 0.9, metal)
        rough = np.where(zipm & teeth, 0.45, rough)
        h += np.where(zipm, 0.0008, 0.0) - np.where(tape & ~zipm, 0.0, 0.0)
        # Hand-warmer pocket welts, slanted.
        for s in (-1, 1):
            u = (P[:, 0] * s - 0.085) * 0.8 + (P[:, 2] - 0.93) * 0.6
            v = -(P[:, 0] * s - 0.085) * 0.6 + (P[:, 2] - 0.93) * 0.8
            welt = (np.abs(u) < 0.003) & (v > 0.0) & (v < 0.14) & (P[:, 1] < -0.04)
            c = gk.mix(c, c * 0.45, welt.astype(np.float32))
            h -= 0.0006 * welt
        # Seams: shoulders and side seams.
        side = np.abs(np.abs(np.arctan2(P[:, 0], -(P[:, 1] - TORSO_C_Y))) - math.pi / 2) * np.hypot(P[:, 0], P[:, 1] - TORSO_C_Y)
        seam = gk.smooth(0.003, 0.0, side) * (ax < 0.22)
        c = gk.mix(c, c * 0.6, seam * 0.7)
        h -= 0.0003 * seam
        return c, rough, metal, h
    spec = {"fleece": dict(kind="fleece", color=(0.105, 0.105, 0.115), rough=0.93, wear=0.55, dirt=0.45, mud_z=0.95,
                           extra=fleece_extra),
            "hood": dict(kind="fleece", color=(0.10, 0.10, 0.11), rough=0.93, wear=0.55, dirt=0.4),
            "cord": dict(kind="cloth", color=(0.12, 0.12, 0.12), rough=0.8, wear=0.3, dirt=0.2),
            "metal": dict(kind="metal", color=(0.30, 0.30, 0.30), rough=0.45, metal=1.0, rust=0.1)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ================================================================ LOWER

@item("pants_cargo", "lower", "Cargo Pants")
def build_pants_cargo(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = pants_shell(body, trees, base=0.020)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("cloth"))
    parts = [ob]
    pt = gk.mesh_arrays(ob)[:2]
    for side, s in (("L", 1.0), ("R", -1.0)):
        lt = gk.union_tree([("p", *pt)], keep=lambda c, s=s: c[:, 0] * s > 0.005)
        cx = 0.105 * s
        # Bellows pocket on the outer thigh with a flap.
        z_list = [0.73 - 0.17 * i / 8 for i in range(9)]
        a_c = math.pi / 2 * s + 0.12 * s
        a_list = [a_c - 0.42 + 0.84 * k / 8 for k in range(9)]
        spec_rows = []
        for z in z_list:
            row = []
            for a in a_list:
                d = Vector((math.sin(a), -math.cos(a), 0.0))
                row.append((Vector((cx, 0.0, z)) + d * 0.5, -d))
            spec_rows.append(row)
        rows = gk.hull_rows(lt, spec_rows, -0.001)
        for i in range(9):
            for k in range(9):
                u, v = k / 8, i / 8
                d = Vector((math.sin(a_list[k]), -math.cos(a_list[k]), 0.0))
                rows[i][k] = rows[i][k] + d * (0.016 * (math.sin(math.pi * u) ** 0.35) * (math.sin(math.pi * v) ** 0.35))
        pocket = gk.grid("Pocket", rows, False, "pocket")
        gk.face_out(pocket, axis=((cx, 0, 0), (cx, 0, 1)))
        gk.solidify(pocket, 0.003)
        frows = []
        for i in range(4):
            z = 0.745 - 0.065 * i / 3
            row = []
            for k in range(9):
                a = a_c - 0.46 + 0.92 * k / 8
                d = Vector((math.sin(a), -math.cos(a), 0.0))
                hit = gk.hull_hit(lt, Vector((cx, 0.0, z)) + d * 0.5, -d)
                u = k / 8
                lift = 0.018 * (math.sin(math.pi * u) ** 0.35) + 0.003
                row.append((hit if hit is not None else Vector((cx, 0, z)) + d * 0.1) + d * lift)
            frows.append(row)
        flap = gk.grid("Flap", frows, False, "flap")
        gk.face_out(flap, axis=((cx, 0, 0), (cx, 0, 1)))
        gk.solidify(flap, 0.004)
        parts += [pocket, flap]
    # Belt loops around the waistband.
    wt = gk.union_tree([("p", *pt)])
    for a in (-2.6, -1.35, -0.55, 0.55, 1.35, 2.6, math.pi):
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        hit = gk.hull_hit(wt, Vector((0, TORSO_C_Y, 0.945)) + d * 0.5, -d)
        if hit is None:
            continue
        fr = gk.frame_from(d, (0, 0, 1))
        parts.append(gk.box("Loop", hit + d * 0.002, (0.012, 0.045, 0.004), "pocket", rot=fr))
    extras = gk.join(parts[1:], "PantsBits")
    gk.weights_from(extras, ob, ["hips", "spine", "thigh.L", "thigh.R", "shin.L", "shin.R"], "hips")
    ob = gk.join([ob, extras], "PantsCargo")

    def cloth_extra(P, N, A, B, U, c, rough, metal, h):
        # Waistband, knee reinforcement panels, seams.
        wb = (P[:, 2] > 0.925).astype(np.float32)
        c = gk.mix(c, c * 0.85, wb)
        h += 0.0004 * (np.abs(P[:, 2] - 0.925) < 0.0015)
        for s in (-1, 1):
            cx = 0.105 * s
            rel = P - np.array((cx, 0, 0), np.float32)
            az = np.arctan2(rel[:, 0], -rel[:, 1])
            knee = (np.abs(az) < 0.9) & (P[:, 2] > 0.40) & (P[:, 2] < 0.62) & (P[:, 0] * s > 0.01)
            edge = knee & ((np.abs(P[:, 2] - 0.40) < 0.003) | (np.abs(P[:, 2] - 0.62) < 0.003) | (np.abs(np.abs(az) - 0.9) < 0.012))
            c = gk.mix(c, c * 0.92, knee.astype(np.float32) * 0.6)
            c = gk.mix(c, c * 0.55, edge.astype(np.float32))
            h += 0.0005 * knee - 0.0004 * edge
        return c, rough, metal, h

    def pocket_extra(P, N, A, B, U, c, rough, metal, h):
        e = np.minimum(np.minimum(U[:, 0], 1 - U[:, 0]), np.minimum(U[:, 1], 1 - U[:, 1]))
        st = (np.abs(e - 0.06) < 0.012).astype(np.float32)
        c = gk.mix(c, c * 0.6, st)
        h -= 0.0003 * st
        return c, rough, metal, h
    col = (0.20, 0.215, 0.13)
    spec = {"cloth": dict(kind="canvas", color=col, rough=0.9, wear=0.6, dirt=0.7, mud_z=0.45, extra=cloth_extra),
            "pocket": dict(kind="canvas", color=col, rough=0.9, wear=0.6, dirt=0.6, mud_z=0.45, extra=pocket_extra),
            "flap": dict(kind="canvas", color=(0.19, 0.205, 0.125), rough=0.9, wear=0.7, dirt=0.6, mud_z=0.45, extra=pocket_extra)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ================================================================ LOWER (the rest)

def leg_bits_weights(extras, shell):
    gk.weights_from(extras, shell, ["hips", "spine", "thigh.L", "thigh.R", "shin.L", "shin.R"], "hips")


def belt_loops(pt, part_name="loop", z=0.975):
    wt = gk.union_tree([("p", *pt)])
    out = []
    for a in (-2.6, -1.35, -0.55, 0.55, 1.35, 2.6, math.pi):
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        hit = gk.hull_hit(wt, Vector((0, TORSO_C_Y, z)) + d * 0.5, -d)
        if hit is None:
            continue
        fr = gk.frame_from(d, (0, 0, 1))
        out.append(gk.box("Loop", hit + d * 0.002, (0.012, 0.042, 0.004), part_name, rot=fr))
    return out


def pants_details(P, c, rough, metal, h):
    """Waistband, fly, side seams, front pocket mouths, back pockets: painted and in the height map."""
    wb = (P[:, 2] > 0.955).astype(np.float32)
    c = gk.mix(c, c * 0.88, wb)
    h += 0.0005 * (np.abs(P[:, 2] - 0.955) < 0.0016)
    front = P[:, 1] < -0.02
    fly = front & (np.abs(P[:, 0] + 0.012) < 0.0018) & (P[:, 2] > 0.86) & (P[:, 2] < 0.955)
    c = gk.mix(c, c * 0.55, fly.astype(np.float32))
    h -= 0.0004 * fly
    for s in (-1, 1):
        x = P[:, 0] * s
        rel_y = P[:, 1]
        az = np.arctan2(x - 0.10, -rel_y)
        side = np.abs(az - math.pi / 2) * np.hypot(x - 0.10, rel_y)
        seam = gk.smooth(0.0025, 0.0, side) * (x > 0.1)
        c = gk.mix(c, c * 0.62, seam)
        h -= 0.0003 * seam
        u = (x - 0.08) / 0.09
        curve = 0.955 - 0.075 * np.clip(u, 0, 1) ** 0.6
        pm = front & (u > 0.0) & (u < 1.0) & (np.abs(P[:, 2] - curve) < 0.0022)
        c = gk.mix(c, c * 0.5, pm.astype(np.float32))
        h -= 0.0005 * pm
        back = P[:, 1] > 0.05
        bx = np.abs(x - 0.085)
        bp = back & (bx < 0.065) & (P[:, 2] > 0.80) & (P[:, 2] < 0.93)
        edge = bp & ((bx > 0.058) | (P[:, 2] > 0.923) | (P[:, 2] < 0.80 + 0.02 * (1 - bx / 0.065)))
        c = gk.mix(c, c * 0.93, bp.astype(np.float32) * 0.5)
        c = gk.mix(c, c * 0.55, edge.astype(np.float32))
        h += 0.0004 * bp - 0.0003 * edge
    hem = P[:, 2] < 0.125
    c = gk.mix(c, c * 0.85, hem.astype(np.float32) * 0.6)
    h += 0.0004 * (np.abs(P[:, 2] - 0.125) < 0.0018)
    return c, rough, metal, h


@item("jeans_black", "lower", "Black Jeans")
def build_jeans(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = pants_shell(body, trees, base=0.009, margin=0.007)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("denim"))
    pt = gk.mesh_arrays(ob)[:2]
    wt = gk.union_tree([("p", *pt)])
    bits = belt_loops(pt, "denim")
    for s in (-1, 1):
        a = 0.62 * s
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        hit = gk.hull_hit(wt, Vector((0, TORSO_C_Y, 0.948)) + d * 0.5, -d)
        if hit is not None:
            bits.append(rivet(hit, d, 0.0035, 0.002, "metal"))
    d = Vector((0, -1, 0))
    hit = gk.hull_hit(wt, Vector((-0.012, -0.6, 0.975)), Vector((0, 1, 0)))
    if hit is not None:
        bits.append(gk.cylinder("Button", hit + d * 0.002, d, 0.0075, 0.004, "metal", seg=10))
    extras = gk.join(bits, "JeansBits")
    leg_bits_weights(extras, ob)
    ob = gk.join([ob, extras], "Jeans")

    def denim_extra(P, N, A, B, U, c, rough, metal, h):
        c, rough, metal, h = pants_details(P, c, rough, metal, h)
        for s in (-1, 1):
            x = P[:, 0] * s
            front = P[:, 1] < -0.03
            wh = front & (P[:, 2] > 0.80) & (P[:, 2] < 0.88) & (x > 0.03) & (x < 0.14)
            ln = np.abs(np.sin((P[:, 2] - 0.4 * x) * 160.0)) > 0.92
            c = gk.mix(c, c * 2.0 + 0.02, (wh & ln).astype(np.float32) * 0.5)
            knee = front & (np.abs(P[:, 2] - 0.52) < 0.07) & (x > 0.03)
            c = gk.mix(c, c * 1.6 + 0.012, knee.astype(np.float32) * 0.35 * gk.fbm(P, 12.0, 4, 2))
        return c, rough, metal, h
    spec = {"denim": dict(kind="denim", color=(0.034, 0.036, 0.044), rough=0.9, wear=0.8, dirt=0.55, mud_z=0.4,
                          extra=denim_extra),
            "metal": dict(kind="metal", color=(0.42, 0.38, 0.30), rough=0.4, metal=1.0, rust=0.25)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("pants_tactical", "lower", "Tactical Pants")
def build_pants_tactical(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = pants_shell(body, trees, base=0.011, margin=0.007)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("cloth"))
    pt = gk.mesh_arrays(ob)[:2]
    parts = belt_loops(pt, "cloth")
    pads = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        lt = gk.union_tree([("p", *pt)], keep=lambda c, s=s: c[:, 0] * s > 0.005)
        cx = 0.10 * s
        # Knee pad: a domed hard cap over the knee.
        heights = [0.44 + 0.17 * i / 8 for i in range(9)]
        rows = axis_patch(lt, (cx, -0.005, 0.0), (0, 0, 1), (0, -1, 0), heights,
                          lambda t: (-0.95 + 0.25 * (2 * t - 1) ** 2, 0.95 - 0.25 * (2 * t - 1) ** 2), 11, 0.016,
                          bulge=lambda u, t: 0.010 * (math.sin(math.pi * u) * math.sin(math.pi * t)) ** 0.6,
                          side_dir=(1, 0, 0))
        pad = plate("KneePad", "pad", rows, ((cx, -0.005, 0), (cx, -0.005, 1)), 0.012, 0.003)
        blend = gk.region_blend(body, W, [p for r in rows for p in r], ["thigh." + side, "shin." + side])
        gk.rigid(pad, blend)
        print("  knee pad", side, blend)
        pads.append(pad)
        # Thigh pocket, slanted on the front of the thigh.
        heights = [0.66 + 0.11 * i / 7 for i in range(8)]
        a_c = 0.75 * s
        rows = axis_patch(lt, (cx, 0.0, 0.0), (0, 0, 1), (0, -1, 0), heights,
                          lambda t, a_c=a_c, s=s: (a_c - 0.32 + 0.06 * t * s, a_c + 0.32 + 0.06 * t * s), 8, 0.0,
                          bulge=lambda u, t: 0.002 + 0.010 * (math.sin(math.pi * u) * math.sin(math.pi * t)) ** 0.4,
                          side_dir=(1, 0, 0), spread=0)
        pk = gk.grid("Pocket", rows, False, "pocket")
        gk.face_out(pk, axis=((cx, 0, 0), (cx, 0, 1)))
        gk.solidify(pk, 0.003)
        parts.append(pk)
    extras = gk.join(parts, "TacBits")
    leg_bits_weights(extras, ob)
    ob = gk.join([ob, extras] + pads, "PantsTactical")

    def cloth_extra(P, N, A, B, U, c, rough, metal, h):
        c, rough, metal, h = pants_details(P, c, rough, metal, h)
        g = (np.abs(np.sin(P[:, 0] * 520.0)) > 0.985) | (np.abs(np.sin(P[:, 2] * 520.0)) > 0.985)
        c = gk.mix(c, c * 1.12, g.astype(np.float32) * 0.6)
        h += 0.00008 * g
        seat = (P[:, 1] > 0.04) & (P[:, 2] > 0.80) & (P[:, 2] < 0.95) & (np.abs(P[:, 0]) < 0.15)
        c = gk.mix(c, c * 0.9, seat.astype(np.float32) * 0.5)
        return c, rough, metal, h

    def pad_extra(P, N, A, B, U, c, rough, metal, h):
        rim = gk.smooth(0.010, 0.002, B)
        c = gk.mix(c, np.array((0.03, 0.03, 0.03), np.float32), rim * 0.7)
        rough = np.clip(rough + 0.3 * rim, 0, 1)
        return c, rough, metal, h

    def pocket_extra(P, N, A, B, U, c, rough, metal, h):
        e = np.minimum(np.minimum(U[:, 0], 1 - U[:, 0]), np.minimum(U[:, 1], 1 - U[:, 1]))
        st = (np.abs(e - 0.07) < 0.014).astype(np.float32)
        c = gk.mix(c, c * 0.6, st)
        flap = (U[:, 1] > 0.68).astype(np.float32)
        c = gk.mix(c, c * 0.9, flap)
        h += 0.0006 * flap - 0.0003 * st
        return c, rough, metal, h
    grey = (0.155, 0.16, 0.165)
    spec = {"cloth": dict(kind="cordura", color=grey, rough=0.85, wear=0.55, dirt=0.65, mud_z=0.45, extra=cloth_extra),
            "pocket": dict(kind="cordura", color=grey, rough=0.85, wear=0.55, dirt=0.6, mud_z=0.45, extra=pocket_extra),
            "pad": dict(kind="plastic", color=(0.045, 0.045, 0.048), rough=0.5, wear=0.7, dirt=0.6, mud_z=0.6,
                        extra=pad_extra)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("legguard_riot", "lower", "Riot Leg Guards")
def build_legguard(arm, body, W, refs):
    parts = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        lt = leg_tree(refs, side)
        cx = 0.10 * s
        line = ((cx, 0, 0), (cx, 0, 1))
        # Thigh plate: front and outer thigh, its top kept under a jacket hem.
        heights = [0.60 + 0.23 * i / 9 for i in range(10)]
        rows = axis_patch(lt, (cx, 0.0, 0.0), (0, 0, 1), (0, -1, 0), heights,
                          lambda t: (-0.55, 1.55) if s > 0 else (-1.55, 0.55), 13, 0.024,
                          bulge=lambda u, t: 0.004 * math.sin(math.pi * u), side_dir=(1, 0, 0))
        thigh = plate("Thigh", "plate", rows, line, 0.008, 0.003)
        gk.rigid(thigh, gk.region_blend(body, W, [p for r in rows for p in r], ["thigh." + side, "hips"]))
        # Knee cup.
        heights = [0.445 + 0.17 * i / 8 for i in range(9)]
        rows = axis_patch(lt, (cx, -0.01, 0.0), (0, 0, 1), (0, -1, 0), heights,
                          lambda t: (-1.05 + 0.35 * (2 * t - 1) ** 2, 1.05 - 0.35 * (2 * t - 1) ** 2), 13, 0.026,
                          bulge=lambda u, t: 0.012 * (math.sin(math.pi * u) * math.sin(math.pi * t)) ** 0.6,
                          side_dir=(1, 0, 0))
        knee = plate("Knee", "plate", rows, line, 0.009, 0.003)
        gk.rigid(knee, gk.region_blend(body, W, [p for r in rows for p in r], ["thigh." + side, "shin." + side]))
        # Shin guard: wraps the front of the shin (over any boot shaft).
        heights = [0.16 + 0.27 * i / 10 for i in range(11)]
        rows = axis_patch(lt, (cx, 0.0, 0.0), (0, 0, 1), (0, -1, 0), heights,
                          lambda t: (-1.15, 1.15), 13, 0.022,
                          bulge=lambda u, t: 0.003 * math.sin(math.pi * u), side_dir=(1, 0, 0))
        shin = plate("Shin", "plate", rows, line, 0.008, 0.003)
        gk.rigid(shin, {"shin." + side: 1.0})
        for k in (3, 6):
            pts = []
            for j in range(2, 11):
                p = rows[k][j]
                pts.append(p + Vector((p.x - cx, p.y, 0)).normalized() * 0.002)
            rib = gk.tube("Rib", pts, 0.0045, "plate", ring=6, flat=0.5,
                          up=lambda q, cx=cx: Vector((q.x - cx, q.y, 0)))
            gk.rigid(rib, {"shin." + side: 1.0})
            parts.append(rib)
        # Straps round the back of the calf and the thigh.
        for zz, bone, a_half in ((0.22, "shin." + side, 1.1), (0.38, "shin." + side, 1.1), (0.70, "thigh." + side, 0.5)):
            pts = []
            for k in range(13):
                a = a_half + (math.tau - 2 * a_half) * k / 12
                d = Vector((math.sin(a), -math.cos(a), 0.0))
                hit = gk.hull_hit(lt, Vector((cx, 0, zz)) + d * 0.5, -d)
                pts.append((hit if hit is not None else Vector((cx, 0, zz)) + d * 0.07) + d * 0.007)
            st = gk.tube("Strap", pts, 0.013, "strap", ring=6, flat=0.2,
                         up=lambda q, cx=cx: Vector((q.x - cx, q.y, 0)))
            gk.rigid(st, {bone: 1.0})
            parts.append(st)
        parts += [thigh, knee, shin]
    ob = gk.join(parts, "LegGuards")

    def plate_extra(P, N, A, B, U, c, rough, metal, h):
        rim = gk.smooth(0.006, 0.0, B)
        c = gk.mix(c, c * 1.8 + 0.03, rim * 0.5)
        return c, rough, metal, h
    spec = {"plate": dict(kind="plastic", color=(0.032, 0.032, 0.035), rough=0.4, wear=0.75, dirt=0.6, mud_z=0.5,
                          extra=plate_extra),
            "strap": dict(kind="webbing", color=(0.05, 0.05, 0.052), rough=0.85, wear=0.4, dirt=0.6, mud_z=0.5)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ================================================================ FEET

def toe_box(ob, y_ball=-0.085, ramp=0.035, z_max=0.11):
    """0.78: a boot's toe is one rounded box, not five toes: each foot's front is pulled out onto its own convex hull
    (the hollows between the toes fill, the tips stay), eased in from the ball of the foot."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    co, _ = gk.arrays(ob)
    for s in (1.0, -1.0):
        sel = np.where((co[:, 0] * s > 0.0) & (co[:, 1] < y_ball + 0.01) & (co[:, 2] < z_max))[0]
        if len(sel) < 8:
            continue
        bm = bmesh.new()
        vs = [bm.verts.new(Vector(co[i])) for i in sel]
        res = bmesh.ops.convex_hull(bm, input=vs)
        bmesh.ops.delete(bm, geom=list(set(res["geom_interior"]) | set(res["geom_unused"])), context="VERTS")
        tree = BVHTree.FromBMesh(bm)
        for i in sel:
            w = min(1.0, max(0.0, (y_ball - co[i, 1]) / ramp))
            if w <= 0.0:
                continue
            w = w * w * (3.0 - 2.0 * w)
            hit = tree.find_nearest(Vector(co[i]))
            if hit[0] is not None:
                co[i] = co[i] * (1.0 - w) + np.array(hit[0], np.float32) * w
        bm.free()
    gk.set_co(ob, co)
    print("  toe box: front of the boot y %.3f" % co[:, 1].min())


def boot_shell(body, trees, z_top, base=0.010, margin=0.007, smooth=8, drape_rounds=3, sole_z=-0.021):
    ob = gk.shell(body, "Boot", [((0, 0, z_top), (0, 0, 1))], None, 1.0)
    bh.inflate(ob, lambda co, n: base, smooth_iters=smooth)
    gk.fit_shell(ob, trees, margin, iters=2, spread=6)
    gk.drape(ob, trees, margin, rounds=drape_rounds, relax_iters=5)
    toe_box(ob)
    # A flat sole a little under the ground line, and a welt standing out round its edge.
    co, _ = gk.arrays(ob)
    nor, _ = gk.vert_normals(ob)
    bottom = (nor[:, 2] < -0.55) | (co[:, 2] < sole_z + 0.004)
    co[bottom, 2] = np.minimum(co[bottom, 2], sole_z)
    co[bottom, 2] = sole_z
    gk.set_co(ob, co)
    welt = (co[:, 2] < sole_z + 0.024) & ~bottom
    band_bump(ob, welt, 0.0035)
    gk.fit_shell(ob, trees, margin, iters=1, spread=3)
    print("  boot verts", len(ob.data.vertices))
    return ob


def lace_rails(bt, cx, z_top, toe_y=-0.165, step=0.022, half=0.012, lift=0.003):
    """Pairs of eyelet points up the instep and the front of the shaft, on the boot's surface."""
    pairs = []
    # Path along the centre line: (y, z) from the toe box up the instep to the shaft front, then up the shaft.
    path = []
    for k in range(40):
        t = k / 39
        y = toe_y + (0.0 - toe_y) * t
        path.append(y)
    pts = []
    # Instep: rays from above-front onto the boot.
    y = toe_y
    while y < -0.075:
        d = Vector((0, -0.45, 0.89)).normalized()
        hit = gk.hull_hit(bt, Vector((cx, y, 0.06)) + d * 0.5, -d)
        if hit is not None:
            pts.append((hit, d))
        y += step * 0.85
    z = 0.12
    while z < z_top - 0.012:
        d = Vector((0, -1, 0.12)).normalized()
        hit = gk.hull_hit(bt, Vector((cx, 0.0, z)) + d * 0.5, -d)
        if hit is not None:
            pts.append((hit, d))
        z += step
    for p, d in pts:
        side = Vector((1, 0, 0))
        l = gk.hull_hit(bt, p + side * half + d * 0.05, -d, 0.2)
        r = gk.hull_hit(bt, p - side * half + d * 0.05, -d, 0.2)
        if l is not None and r is not None:
            pairs.append((l + d * lift, r + d * lift, d))
    return pairs


def laces(pairs, radius=0.0022, part_name="lace"):
    """Criss-cross laces through the eyelet pairs (two zigzag cords)."""
    out = []
    a = [pairs[k][k % 2] for k in range(len(pairs))]
    b = [pairs[k][1 - k % 2] for k in range(len(pairs))]
    for pts in (a, b):
        lifted = []
        for k, p in enumerate(pts):
            d = pairs[k][2]
            lifted.append(p + d * 0.0015)
        out.append(gk.tube("Lace", lifted, radius, part_name, ring=5))
    # The bow at the top.
    l, r, d = pairs[-1]
    mid = (l + r) / 2 + d * 0.004
    for s in (-1, 1):
        loop = [mid, mid + Vector((0.018 * s, 0, 0.004)) + d * 0.004, mid + Vector((0.026 * s, 0, -0.010)) + d * 0.006,
                mid + Vector((0.010 * s, 0, -0.008)) + d * 0.004, mid]
        out.append(gk.tube("Bow", loop, radius, part_name, ring=5))
        out.append(gk.tube("End", [mid, mid + Vector((0.008 * s, 0, -0.03)) + d * 0.006,
                                   mid + Vector((0.012 * s, 0, -0.055)) + d * 0.008], radius, part_name, ring=5))
    return out


def eyelets(pairs, part_name="metal", every=1, hooks_from=None):
    out = []
    for k, (l, r, d) in enumerate(pairs):
        if k % every:
            continue
        for p in (l, r):
            if hooks_from is not None and k >= hooks_from:
                out.append(gk.cylinder("Hook", p + d * 0.002, d, 0.0035, 0.006, part_name, seg=8))
            else:
                out.append(gk.cylinder("Eyelet", p, d, 0.0036, 0.002, part_name, seg=8))
    return out


def boot_common(body, ob, pairs_all, extras):
    ex = gk.join(extras, "BootBits")
    gk.weights_from(ex, ob, ["shin.L", "shin.R", "foot.L", "foot.R", "toe.L", "toe.R"], "foot.L")
    return gk.join([ob, ex], "Boots")


def sole_paint(P, c, rough, h, sole_col, z1=0.016, lug=True):
    sole = gk.smooth(z1 + 0.002, z1 - 0.001, P[:, 2])
    c = gk.mix(c, np.asarray(sole_col, np.float32), sole)
    rough = rough * (1 - sole) + 0.85 * sole
    if lug:
        lugs = (np.sin(P[:, 1] * 260.0) > 0.2).astype(np.float32) * (P[:, 2] < -0.015)
        h += 0.0012 * lugs
        groove = (np.abs(P[:, 2] - z1) < 0.0015).astype(np.float32)
        h -= 0.0004 * groove
    return c, rough, h


@item("boots_combat", "feet", "Combat Boots")
def build_boots_combat(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = boot_shell(body, trees, 0.245)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("leather"))
    extras = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        bt = gk.union_tree([("b", *gk.mesh_arrays(ob)[:2])], keep=lambda c, s=s: c[:, 0] * s > 0.0)
        pairs = lace_rails(bt, 0.10 * s, 0.245)
        extras += laces(pairs)
        extras += eyelets(pairs, hooks_from=len(pairs) - 3)
        # Pull tab at the back of the collar.
        hit = gk.hull_hit(bt, Vector((0.10 * s, 0.5, 0.235)), Vector((0, -1, 0)))
        if hit is not None:
            extras.append(gk.box("Tab", hit + Vector((0, 0.003, 0.012)), (0.020, 0.032, 0.004), "webbing",
                                 rot=gk.frame_from((0, 1, 0), (0, 0, 1))))
    ob = boot_common(body, ob, None, extras)

    def leather_extra(P, N, A, B, U, c, rough, metal, h):
        upper = gk.smooth(0.115, 0.125, P[:, 2])
        weave = np.sin(P[:, 0] * 1900.0) * np.sin(P[:, 2] * 1900.0)
        c = gk.mix(c, np.array((0.045, 0.047, 0.045), np.float32), upper * 0.8)
        h += 0.00006 * weave * upper
        rough = rough * (1 - upper) + 0.88 * upper
        c, rough, h = sole_paint(P, c, rough, h, (0.025, 0.025, 0.025))
        toe = (P[:, 1] < -0.17).astype(np.float32)
        c = gk.mix(c, c * 1.8 + 0.03, toe * gk.smooth(0.55, 0.8, gk.fbm(P, 30.0, 5, 3)) * 0.5)
        return c, rough, metal, h
    spec = {"leather": dict(kind="leather", color=(0.028, 0.026, 0.025), rough=0.62, wear=0.3, dirt=0.45, mud_z=0.08,
                            extra=leather_extra),
            "lace": dict(kind="cloth", color=(0.03, 0.03, 0.03), rough=0.8, wear=0.2, dirt=0.6),
            "metal": dict(kind="metal", color=(0.12, 0.12, 0.12), rough=0.4, metal=1.0, rust=0.2),
            "webbing": dict(kind="webbing", color=(0.04, 0.04, 0.04), rough=0.8, wear=0.3, dirt=0.5)}
    return ob, spec, dict(size=512)


@item("boots_work", "feet", "Work Boots")
def build_boots_work(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = boot_shell(body, trees, 0.195, base=0.012)
    # Steel toe cap: a little fuller over the toes.
    co, _ = gk.arrays(ob)
    band_bump(ob, (co[:, 1] < -0.17) & (co[:, 2] > -0.012), 0.004)
    gk.fit_shell(ob, trees, 0.007, iters=1, spread=2)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("leather"))
    extras = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        bt = gk.union_tree([("b", *gk.mesh_arrays(ob)[:2])], keep=lambda c, s=s: c[:, 0] * s > 0.0)
        pairs = lace_rails(bt, 0.10 * s, 0.195, toe_y=-0.15)
        extras += laces(pairs, 0.0024)
        extras += eyelets(pairs, hooks_from=len(pairs) - 2)
        hit = gk.hull_hit(bt, Vector((0.10 * s, 0.5, 0.185)), Vector((0, -1, 0)))
        if hit is not None:
            loop = [hit + Vector((0.008, 0.001, -0.012)), hit + Vector((0.008, 0.008, 0.012)),
                    hit + Vector((-0.008, 0.008, 0.012)), hit + Vector((-0.008, 0.001, -0.012))]
            extras.append(gk.tube("Loop", loop, 0.003, "lace", ring=5, flat=0.4, up=(0, 1, 0)))
    ob = boot_common(body, ob, None, extras)

    def leather_extra(P, N, A, B, U, c, rough, metal, h):
        # Toe cap worn through to the steel at the front.
        toe = gk.smooth(-0.175, -0.20, P[:, 1]) * gk.smooth(0.0, 0.01, P[:, 2])
        worn = toe * gk.smooth(0.5, 0.72, gk.fbm(P, 45.0, 9, 3))
        c = gk.mix(c, np.array((0.30, 0.30, 0.29), np.float32), worn * 0.9)
        metal = np.maximum(metal, worn * 0.9)
        rough = rough * (1 - worn) + 0.35 * worn
        seam = (np.abs(P[:, 1] + 0.175) < 0.0015) & (P[:, 2] > 0.012)
        c = gk.mix(c, c * 0.5, seam.astype(np.float32))
        h -= 0.0004 * seam
        # Thick wedge sole with a pale midsole line.
        c, rough, h = sole_paint(P, c, rough, h, (0.035, 0.028, 0.022), z1=0.020)
        mid = (np.abs(P[:, 2] - 0.012) < 0.003).astype(np.float32)
        c = gk.mix(c, np.array((0.36, 0.30, 0.20), np.float32), mid * 0.8)
        return c, rough, metal, h
    spec = {"leather": dict(kind="leather", color=(0.13, 0.075, 0.038), rough=0.55, wear=0.85, dirt=0.9, mud_z=0.12,
                            extra=leather_extra),
            "lace": dict(kind="cloth", color=(0.34, 0.24, 0.11), rough=0.8, wear=0.3, dirt=0.7),
            "metal": dict(kind="metal", color=(0.34, 0.30, 0.22), rough=0.45, metal=1.0, rust=0.35)}
    return ob, spec, dict(size=512)


@item("sneakers_high", "feet", "High-Top Sneakers")
def build_sneakers(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = boot_shell(body, trees, 0.15, base=0.010, sole_z=-0.019)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("canvas"))
    extras = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        bt = gk.union_tree([("b", *gk.mesh_arrays(ob)[:2])], keep=lambda c, s=s: c[:, 0] * s > 0.0)
        pairs = lace_rails(bt, 0.10 * s, 0.15, toe_y=-0.15, step=0.019, half=0.011)
        extras += laces(pairs, 0.0021)
        extras += eyelets(pairs)
    ob = boot_common(body, ob, None, extras)

    def canvas_extra(P, N, A, B, U, c, rough, metal, h):
        # Rubber foxing round the bottom, toe cap and a plain round ankle patch on the inner side.
        z = P[:, 2]
        fox = gk.smooth(0.026, 0.022, z)
        cap = gk.smooth(-0.19, -0.21, P[:, 1]) * gk.smooth(0.05, 0.04, z)
        rub = np.maximum(fox, cap)
        rubber = np.array((0.50, 0.48, 0.43), np.float32)
        c = gk.mix(c, rubber * (0.75 + 0.3 * gk.fbm(P, 20.0, 3, 2))[:, None], rub)
        rough = rough * (1 - rub) + 0.7 * rub
        stripe = (np.abs(z - 0.020) < 0.002).astype(np.float32)
        c = gk.mix(c, c * 0.45, stripe)
        h += 0.0006 * rub
        lugs = (np.sin(P[:, 1] * 420.0) * np.sin(P[:, 0] * 420.0) > 0.3) & (z < -0.015)
        h += 0.0008 * lugs
        for s in (-1, 1):
            inner = np.hypot((P[:, 1] - 0.005), (z - 0.105)) < 0.017
            patch = inner & (P[:, 0] * s > 0) & (np.abs(P[:, 0]) < 0.10)
            c = gk.mix(c, np.array((0.20, 0.20, 0.19), np.float32), patch.astype(np.float32) * 0.8)
        # Grime on the rubber.
        c = gk.mix(c, gk.DIRT * 0.6, rub * gk.smooth(0.45, 0.8, gk.fbm(P, 15.0, 6, 3)) * 0.55)
        return c, rough, metal, h
    spec = {"canvas": dict(kind="canvas", color=(0.055, 0.058, 0.064), rough=0.9, wear=0.6, dirt=0.8, mud_z=0.10,
                           extra=canvas_extra),
            "lace": dict(kind="cloth", color=(0.09, 0.09, 0.09), rough=0.85, wear=0.3, dirt=0.6),
            "metal": dict(kind="metal", color=(0.20, 0.20, 0.20), rough=0.45, metal=1.0, rust=0.2)}
    return ob, spec, dict(size=512)


@item("boots_rubber", "feet", "Rubber Boots")
def build_boots_rubber(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = boot_shell(body, trees, 0.40, base=0.012, smooth=10, drape_rounds=5)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("rubber"))
    extras = []
    loops, vco = boundary_loops(ob)
    for L in loops:
        pts = [vco[i] for i in L]
        if sum(p.z for p in pts) / len(pts) < 0.3:
            continue
        cx = sum(p.x for p in pts) / len(pts)
        cy = sum(p.y for p in pts) / len(pts)
        pts = sorted(pts, key=lambda p: math.atan2(p.x - cx, -(p.y - cy)))
        pts = [p + Vector((p.x - cx, p.y - cy, 0)).normalized() * 0.002 for p in pts]
        extras.append(gk.tube("Rim", pts, 0.006, "rubber", ring=6, closed=True,
                              up=lambda q, cx=cx, cy=cy: Vector((q.x - cx, q.y - cy, 0))))
    for side, s in (("L", 1.0), ("R", -1.0)):
        bt = gk.union_tree([("b", *gk.mesh_arrays(ob)[:2])], keep=lambda c, s=s: c[:, 0] * s > 0.0)
        hit = gk.hull_hit(bt, Vector((0.10 * s, 0.5, 0.012)), Vector((0, -1, 0)))
        if hit is not None:
            extras.append(gk.box("Spur", hit + Vector((0, 0.010, 0.0)), (0.05, 0.02, 0.022), "rubber",
                                 rot=gk.frame_from((0, 1, 0), (0, 0, 1)), bevel_w=0.004))
    ob = boot_common(body, ob, None, extras)

    def rubber_extra(P, N, A, B, U, c, rough, metal, h):
        z = P[:, 2]
        c, rough, h = sole_paint(P, c, rough, h, (0.02, 0.02, 0.02), z1=0.022)
        band = (np.abs(z - 0.075) < 0.012) & (P[:, 1] < -0.02)
        h += 0.0005 * band
        # Splashed mud drying up the shaft.
        mud = gk.smooth(0.30, 0.02, z) * gk.smooth(0.52, 0.66, gk.fbm(P * np.array((1, 1, 0.5), np.float32), 9.0, 7, 4))
        c = gk.mix(c, gk.DIRT * 0.75, mud * 0.85)
        rough = np.clip(rough + 0.5 * mud, 0, 1)
        h += 0.0006 * mud
        return c, rough, metal, h
    spec = {"rubber": dict(kind="rubber", color=(0.022, 0.022, 0.024), rough=0.38, wear=0.3, dirt=0.4, mud_z=0.05,
                           extra=rubber_extra)}
    return ob, spec, dict(size=512)


# ================================================================ build driver

# ================================================================ 0.78: the rest of the gear

def horiz(p):
    return Vector((p.x - HEAD_C.x, p.y - HEAD_C.y, 0.0)).normalized()


def ring_out(row, d, dz=0.0):
    """A row of head points pushed out sideways from the head's axis by d (and up by dz)."""
    return [p + horiz(p) * d + Vector((0, 0, dz)) for p in row]


def head_rows(refs, band, n_a=36, n_t=10, clear_top=0.010, clear_band=0.006):
    tr = head_tree(refs)
    rows, azs, phib, r = head_dome(tr, n_a, n_t, band, clear_top, clear_band)
    return tr, cap_ring(rows), azs, phib, r


def dome_part(name, rows, part_name, thick):
    ob = gk.grid(name, rows, True, part_name)
    gk.face_out(ob, centre=HEAD_C)
    gk.solidify(ob, thick)
    return ob


def meridian(rows, n_a, lift=0.004, start=3):
    """Front-to-back line over the crown (azimuth 0 up, then azimuth pi down)."""
    half = n_a // 2
    n_t = len(rows)
    pts = [rows[i][0] for i in range(n_t - start, 0, -1)] + [rows[0][0]] + [rows[i][half] for i in range(1, n_t - start + 1)]
    return [p + (p - HEAD_C).normalized() * lift for p in pts]


def az_of(p, cy=TORSO_C_Y):
    return math.atan2(p.x, -(p.y - cy))


def plate_rim(P, B, c, k=0.5, w=0.006):
    rim = gk.smooth(w, 0.0, B)
    return gk.mix(c, c * 1.8 + 0.03, rim * k)


@item("beanie", "head", "Knit Beanie")
def build_beanie(arm, body, W, refs):
    band = lambda a: 1.698 - 0.030 * (1 - math.cos(a)) / 2
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=11, clear_top=0.016, clear_band=0.0065)
    for i in range(5):
        k = (5 - i) / 5.0
        rows[i] = [p + Vector((0, 0.012 * k, 0.005 * k)) for p in rows[i]]
    dome = dome_part("BeanieDome", rows, "knit", 0.004)
    cuff_rows = [ring_out(rows[-1], 0.0045, -0.003), ring_out(rows[-1], 0.0072, 0.016), ring_out(rows[-1], 0.0068, 0.040),
                 ring_out(rows[-1], 0.0030, 0.046)]
    cuff = dome_part("Cuff", cuff_rows, "cuff", 0.004)
    ob = gk.join([dome, cuff], "Beanie")
    gk.rigid(ob, {"head": 1.0})

    def knit_extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - np.asarray(HEAD_C, np.float32)
        az = np.arctan2(rel[:, 0], -rel[:, 1])
        rib = np.sin(az * 70.0)
        h += 0.0006 * rib
        c = gk.mix(c, c * 0.75, (rib < -0.4).astype(np.float32) * 0.5)
        return c, rough, metal, h

    def cuff_extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - np.asarray(HEAD_C, np.float32)
        az = np.arctan2(rel[:, 0], -rel[:, 1])
        h += 0.0008 * np.sin(az * 90.0)
        fold = gk.smooth(0.006, 0.0, B)
        c = gk.mix(c, c * 0.7, fold * 0.6)
        return c, rough, metal, h
    spec = {"knit": dict(kind="knit", color=(0.030, 0.031, 0.034), rough=0.95, wear=0.5, dirt=0.3, extra=knit_extra),
            "cuff": dict(kind="knit", color=(0.030, 0.031, 0.034), rough=0.95, wear=0.6, dirt=0.3, extra=cuff_extra)}
    return ob, spec, dict(size=512)


@item("hardhat", "head", "Hard Hat")
def build_hardhat(arm, body, W, refs):
    band = lambda a: 1.724 - 0.012 * (1 - math.cos(a)) / 2
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=10, clear_top=0.036, clear_band=0.026)
    shell = dome_part("HatShell", rows, "shell", 0.0045)
    brim_rows = []
    for t in (0.0, 0.35, 0.7, 1.0):
        row = []
        for j, p in enumerate(rows[-1]):
            a = azs[j]
            ext = (0.008 + 0.046 * max(0.0, math.cos(a)) ** 1.6 + 0.024 * max(0.0, -math.cos(a)) ** 2) * t
            row.append(p + horiz(p) * ext + Vector((0, 0, -0.010 * t * t - 0.002 * t)))
        brim_rows.append(row)
    brim = gk.grid("Brim", brim_rows, True, "shell")
    gk.face_out(brim, outward=lambda c: Vector((0, 0, 1)))
    gk.solidify(brim, 0.004, offset=0.0)
    ridge = gk.tube("Ridge", meridian(rows, len(azs), 0.004, 3), 0.010, "shell", ring=8, flat=0.45,
                    up=lambda q: q - HEAD_C)
    parts = [shell, brim, ridge]
    st = gk.union_tree([("s", *gk.mesh_arrays(shell)[:2])])
    for s in (-1.0, 1.0):
        ok = []
        for p in meridian(rows, len(azs), 0.0, 4):
            q = Vector((p.x + 0.032 * s, p.y, p.z))
            d = (q - HEAD_C).normalized()
            hit = gk.hull_hit(st, HEAD_C + d * 0.3, -d, 0.4)
            if hit is not None:
                ok.append(hit + d * 0.003)
        if len(ok) > 3:
            parts.append(gk.tube("Rib", ok, 0.0055, "shell", ring=6, flat=0.5, up=lambda q: q - HEAD_C))
    ob = gk.join(parts, "HardHat")
    gk.rigid(ob, {"head": 1.0})

    def shell_extra(P, N, A, B, U, c, rough, metal, h):
        c = plate_rim(P, B, c, 0.35)
        scuff = gk.smooth(0.55, 0.8, gk.fbm(P, 22.0, 4, 7))
        c = gk.mix(c, c * 0.72, scuff * 0.5)
        return c, rough, metal, h
    spec = {"shell": dict(kind="hardshell", color=(0.55, 0.42, 0.06), rough=0.35, wear=0.75, dirt=0.65,
                          extra=shell_extra)}
    return ob, spec, dict(size=512)


@item("helmet_tactical", "head", "Tactical Helmet")
def build_helmet_tactical(arm, body, W, refs):
    def band(a):
        c = math.cos(a)
        return 1.684 + (0.024 * c if c > 0 else 0.044 * c)
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=11, clear_top=0.028, clear_band=0.021)
    shell = dome_part("HelmetShell", rows, "shell", 0.007)
    edge = gk.tube("Edge", ring_out(rows[-1], 0.0035, 0.0), 0.0042, "rubber", ring=6, closed=True)
    parts = [shell, edge]
    n_a = len(azs)
    for s in (-1.0, 1.0):
        pts = []
        for j in range(n_a):
            a = azs[j] if azs[j] <= math.pi else azs[j] - math.tau
            if 0.75 < a * s < 2.35:
                pts.append((a * s, rows[-3][j] + horiz(rows[-3][j]) * 0.006))
        pts = [p for _, p in sorted(pts, key=lambda x: x[0])]
        parts.append(gk.tube("Rail", pts, 0.0075, "rail", ring=6, flat=0.55, up=lambda q: horiz(q)))
    front = rows[-3][0]
    parts.append(gk.box("Shroud", front + horiz(front) * 0.010 + Vector((0, 0, -0.004)), (0.045, 0.030, 0.012), "rail",
                        rot=gk.frame_from(horiz(front), (0, 0, 1)), bevel_w=0.002))
    back = rows[-4][n_a // 2]
    parts.append(gk.box("Counterweight", back + horiz(back) * 0.012, (0.070, 0.040, 0.016), "pouch",
                        rot=gk.frame_from(horiz(back), (0, 0, 1)), bevel_w=0.004))
    ob = gk.join(parts, "HelmetTactical")
    gk.rigid(ob, {"head": 1.0})

    def shell_extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - np.asarray(HEAD_C, np.float32)
        top = (rel[:, 2] > 0.075).astype(np.float32) * (np.abs(rel[:, 0]) < 0.05)
        c = gk.mix(c, c * 1.25, top * 0.4)
        h += 0.0003 * top * np.sin(P[:, 1] * 900.0)
        return c, rough, metal, h
    spec = {"shell": dict(kind="hardshell", color=(0.075, 0.078, 0.062), rough=0.7, wear=0.6, dirt=0.5, extra=shell_extra),
            "rubber": dict(kind="rubber", color=(0.02, 0.02, 0.02), rough=0.8),
            "rail": dict(kind="plastic", color=(0.03, 0.03, 0.032), rough=0.55, wear=0.6, dirt=0.4),
            "pouch": dict(kind="cordura", color=(0.07, 0.072, 0.058), rough=0.85, wear=0.4, dirt=0.4)}
    return ob, spec, dict(size=512)


@item("helmet_riot", "head", "Riot Helmet")
def build_helmet_riot(arm, body, W, refs):
    def band(a):
        c = math.cos(a)
        return 1.640 + (0.112 * c ** 1.3 if c > 0 else 0.026 * c)
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=12, clear_top=0.030, clear_band=0.024)
    shell = dome_part("RiotShell", rows, "shell", 0.006)
    edge = gk.tube("Edge", ring_out(rows[-1], 0.004, 0.0), 0.0048, "rubber", ring=6, closed=True)
    # The visor: a smooth upright sheet in front of the face, clear of the nose and chin at every height.
    zs = [1.578 + (1.770 - 1.578) * i / 6 for i in range(7)]
    cols = [-1.30 + 2.60 * k / 14 for k in range(15)]
    rad = []
    for a in cols:
        best = 0.0
        for z in zs:
            d = Vector((math.sin(a), -math.cos(a), 0.0))
            hit = gk.hull_hit(tr, Vector((HEAD_C.x, HEAD_C.y, z)) + d * 0.4, -d, 0.6)
            if hit is not None:
                best = max(best, (hit - Vector((HEAD_C.x, HEAD_C.y, z))).length)
        rad.append(best + 0.030)
    m = max(rad)
    rad = [max(v, m * (0.86 + 0.14 * math.cos(a))) for v, a in zip(rad, cols)]
    vrows = []
    for i, z in enumerate(zs):
        bulge = 0.010 * math.sin(math.pi * i / 6)
        vrows.append([Vector((HEAD_C.x, HEAD_C.y, z)) + Vector((math.sin(a), -math.cos(a), 0.0)) * (rv + bulge)
                      for a, rv in zip(cols, rad)])
    visor = gk.grid("Visor", vrows, False, "visor")
    gk.face_out(visor, centre=HEAD_C)
    gk.solidify(visor, 0.003)
    parts = [shell, edge, visor]
    for s in (-1.0, 1.0):
        a = 1.30 * s
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        c = Vector((HEAD_C.x, HEAD_C.y, 1.705)) + d * (rad[-1 if s > 0 else 0] + 0.004)
        parts.append(gk.cylinder("Hub", c, d, 0.018, 0.010, "rubber", seg=14))
    ob = gk.join(parts, "HelmetRiot")
    gk.rigid(ob, {"head": 1.0})

    def shell_extra(P, N, A, B, U, c, rough, metal, h):
        return plate_rim(P, B, c, 0.4), rough, metal, h
    spec = {"shell": dict(kind="hardshell", color=(0.030, 0.031, 0.034), rough=0.38, wear=0.7, dirt=0.4, extra=shell_extra),
            "rubber": dict(kind="rubber", color=(0.02, 0.02, 0.02), rough=0.8),
            "visor": dict(color=(0.10, 0.12, 0.13), alpha=0.22)}
    return ob, spec, dict(size=512)


def collar_tube(ob, radius, part_name, gap=0.16, out=0.009, up=0.005):
    neck = neck_curve(ob, 40)
    pts = []
    for p in neck:
        a = az_of(p)
        if abs(a) < gap:
            continue
        d = Vector((p.x, p.y - TORSO_C_Y, 0)).normalized()
        pts.append((a % math.tau, p + d * out + Vector((0, 0, up))))
    return gk.tube("Collar", [q for _, q in sorted(pts, key=lambda x: x[0])], radius, part_name, ring=8, flat=0.6,
                   up=lambda q: Vector((q.x, q.y - TORSO_C_Y, 0.4)))


def zip_paint(P, c, rough, metal, h, z0=0.84):
    front = (P[:, 1] < -0.05) & (P[:, 2] > z0)
    zipm = front & (np.abs(P[:, 0]) < 0.0060)
    teeth = (np.sin(P[:, 2] * 2600.0) > 0) & (np.abs(P[:, 0]) < 0.0026)
    c = gk.mix(c, c * 0.65, (front & (np.abs(P[:, 0]) < 0.010)).astype(np.float32))
    c = gk.mix(c, np.array((0.33, 0.32, 0.30), np.float32), (zipm & teeth).astype(np.float32))
    metal = np.where(zipm & teeth, 0.9, metal)
    h += np.where(zipm, 0.0007, 0.0)
    return c, rough, metal, h


def seam_paint(P, c, h, ax_lim=0.22):
    side = np.abs(np.abs(np.arctan2(P[:, 0], -(P[:, 1] - TORSO_C_Y))) - math.pi / 2) * np.hypot(P[:, 0], P[:, 1] - TORSO_C_Y)
    seam = gk.smooth(0.003, 0.0, side) * (np.abs(P[:, 0]) < ax_lim)
    return gk.mix(c, c * 0.6, seam * 0.7), h - 0.0003 * seam


@item("jacket_leather", "body", "Leather Jacket", refs=LOWER)
def build_jacket_leather(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = jacket_shell(body, trees, hem=0.93, base=0.010)
    co, _ = gk.arrays(ob)
    band_bump(ob, (np.abs(co[:, 0]) > 0.665) | (co[:, 2] < 0.955), 0.004)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("leather"))
    collar = collar_tube(ob, 0.016, "leather", out=0.010, up=0.002)
    jt = gk.union_tree([("j", *gk.mesh_arrays(ob)[:2])])
    hit = gk.hull_hit(jt, Vector((0, -0.6, 1.40)), Vector((0, 1, 0)))
    pull = gk.box("ZipPull", (0.0, (hit.y if hit else -0.12) - 0.006, 1.39), (0.010, 0.004, 0.026), "metal")
    extras = gk.join([collar, pull], "Bits")
    gk.weights_from(extras, ob, ["chest", "spine", "neck", "shoulder.L", "shoulder.R"], "chest")
    ob = gk.join([ob, extras], "JacketLeather")

    def leather_extra(P, N, A, B, U, c, rough, metal, h):
        c, rough, metal, h = zip_paint(P, c, rough, metal, h, 0.90)
        c, h = seam_paint(P, c, h)
        yoke = gk.smooth(0.003, 0.0, np.abs(P[:, 2] - 1.33)) * (np.abs(P[:, 0]) < 0.2)
        c = gk.mix(c, c * 0.55, yoke * 0.7)
        elbow = gk.smooth(0.06, 0.0, np.abs(np.abs(P[:, 0]) - 0.44)) * gk.smooth(0.5, 0.75, gk.fbm(P, 18.0, 4, 9))
        c = gk.mix(c, c * 1.9 + 0.02, elbow * 0.45)
        crease = gk.smooth(0.6, 0.85, gk.fbm(P * np.array((1, 1, 4), np.float32), 30.0, 3, 5))
        c = gk.mix(c, c * 1.5, crease * 0.3)
        return c, rough, metal, h
    spec = {"leather": dict(kind="leather", color=(0.036, 0.026, 0.021), rough=0.5, wear=0.65, dirt=0.35, mud_z=0.95,
                            extra=leather_extra),
            "metal": dict(kind="metal", color=(0.32, 0.31, 0.30), rough=0.4, metal=1.0, rust=0.1)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("jacket_field", "body", "Field Jacket", refs=LOWER)
def build_jacket_field(arm, body, W, refs):
    trees = gk.trees_of(refs)
    ob = jacket_shell(body, trees, hem=0.86, base=0.013)
    co, _ = gk.arrays(ob)
    band_bump(ob, (np.abs(co[:, 0]) > 0.67), 0.003)
    ob.data.materials.clear()
    ob.data.materials.append(gk.part("canvas"))
    jt = gk.union_tree([("j", *gk.mesh_arrays(ob)[:2])])
    parts = [collar_tube(ob, 0.017, "canvas", out=0.011, up=0.004)]
    for s in (-1.0, 1.0):
        for z, x, size in ((1.29, 0.095, (0.095, 0.115, 0.014)), (0.965, 0.115, (0.120, 0.135, 0.016))):
            d = Vector((0.22 * s, -1.0, 0.0)).normalized()
            parts.append(box_on(jt, Vector((x * s, TORSO_C_Y, z)), d, size, "pocket", clear=0.0, name="Pocket",
                                bevel_w=0.003))
            parts.append(box_on(jt, Vector((x * s, TORSO_C_Y, z + size[1] * 0.5 - 0.012)), d,
                                (size[0] + 0.006, 0.034, 0.006), "pocket", clear=size[2] - 0.002, name="Flap",
                                bevel_w=0.002))
    extras = gk.join(parts, "Bits")
    gk.weights_from(extras, ob, ["chest", "spine", "hips", "neck", "shoulder.L", "shoulder.R"], "chest")
    ob = gk.join([ob, extras], "JacketField")

    def canvas_extra(P, N, A, B, U, c, rough, metal, h):
        c, rough, metal, h = zip_paint(P, c, rough, metal, h, 0.86)
        c, h = seam_paint(P, c, h)
        placket = (P[:, 1] < -0.05) & (np.abs(P[:, 0] - 0.016) < 0.012) & (P[:, 2] > 0.86)
        c = gk.mix(c, c * 0.8, placket.astype(np.float32))
        return c, rough, metal, h
    spec = {"canvas": dict(kind="canvas", color=(0.125, 0.132, 0.080), rough=0.9, wear=0.55, dirt=0.5, mud_z=0.95,
                           extra=canvas_extra),
            "pocket": dict(kind="canvas", color=(0.118, 0.125, 0.076), rough=0.9, wear=0.6, dirt=0.5)}
    return ob, spec, dict(size=1024, nrm_size=512)


def torso_panel(tr, name, part_name, z0, z1, a0, a1, clear, thick, n_z=8, n_a=13, bulge=None, bevel_w=0.004):
    zs = [z0 + (z1 - z0) * i / (n_z - 1) for i in range(n_z)]
    az = [a0 + (a1 - a0) * j / (n_a - 1) for j in range(n_a)]
    rows = torso_rows(tr, zs, az, clear, bulge=bulge)
    rows = gk.smooth_rows(rows, iters=2)
    ob = plate(name, part_name, rows, ((0, TORSO_C_Y, 0), (0, TORSO_C_Y, 2)), thick, bevel_w)
    return ob, rows


def over_shoulder(tr, s, x, y_front, y_back, lift, n=7):
    pts = []
    for k in range(n):
        y = y_front + (y_back - y_front) * k / (n - 1)
        hit = gk.hull_hit(tr, Vector((x * s, y, 2.0)), Vector((0, 0, -1)), 1.0)
        pts.append((hit if hit is not None else Vector((x * s, y, 1.45))) + Vector((0, 0, lift)))
    return pts


@item("vest_plate", "body", "Plate Carrier", refs=LOWER)
def build_vest_plate(arm, body, W, refs):
    tr = torso_tree(refs)
    front, frows = torso_panel(tr, "Front", "cordura", 1.00, 1.36, -0.78, 0.78, 0.030, 0.024,
                               bulge=lambda i, j: 0.006 * math.sin(math.pi * j / 12))
    back, brows = torso_panel(tr, "Back", "cordura", 1.02, 1.40, math.pi - 0.80, math.pi + 0.80, 0.026, 0.022)
    parts = [front, back]
    for s in (-1.0, 1.0):
        a0, a1 = (0.70, math.pi - 0.72) if s > 0 else (-(math.pi - 0.72), -0.70)
        cb, _ = torso_panel(tr, "Cummerbund", "cordura", 0.99, 1.13, a0, a1, 0.012, 0.010, n_z=3, n_a=9)
        parts.append(cb)
        pts = over_shoulder(tr, s, 0.105, -0.10, 0.10, 0.014)
        parts.append(gk.tube("Strap", pts, 0.026, "webbing", ring=6, flat=0.25, up=lambda q: Vector((0, 0, 1))))
    ft = gk.union_tree([("f", *gk.mesh_arrays(front)[:2])])
    for x in (-0.072, 0.0, 0.072):
        parts.append(box_on(ft, Vector((x, TORSO_C_Y, 1.075)), Vector((0, -1, 0)), (0.058, 0.110, 0.030), "pouch",
                            clear=0.0, name="MagPouch", bevel_w=0.004))
        parts.append(box_on(ft, Vector((x, TORSO_C_Y, 1.125)), Vector((0, -1, 0)), (0.060, 0.030, 0.010), "webbing",
                            clear=0.028, name="Flap", bevel_w=0.002))
    parts.append(box_on(ft, Vector((0.0, TORSO_C_Y, 1.27)), Vector((0, -1, 0)), (0.17, 0.070, 0.022), "pouch",
                        clear=0.0, name="Admin", bevel_w=0.004))
    ob = gk.join(parts, "PlateCarrier")
    gk.weights_from(ob, body, ["chest", "spine", "hips", "shoulder.L", "shoulder.R"], "chest")

    def cordura_extra(P, N, A, B, U, c, rough, metal, h):
        molle = ((np.sin(P[:, 2] * 240.0) > 0.55) & (np.sin(P[:, 0] * 160.0 + P[:, 1] * 160.0) > -0.6)).astype(np.float32)
        c = gk.mix(c, c * 0.7, molle * 0.6)
        h += 0.0006 * molle
        return plate_rim(P, B, c, 0.3, 0.004), rough, metal, h
    col = (0.040, 0.042, 0.036)
    spec = {"cordura": dict(kind="cordura", color=col, rough=0.85, wear=0.5, dirt=0.5, extra=cordura_extra),
            "pouch": dict(kind="cordura", color=col, rough=0.85, wear=0.55, dirt=0.5),
            "webbing": dict(kind="webbing", color=(0.03, 0.031, 0.028), rough=0.85, wear=0.4, dirt=0.4)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("armor_riot_chest", "body", "Riot Chest Guard", refs=LOWER)
def build_armor_riot_chest(arm, body, W, refs):
    tr = torso_tree(refs)
    chest, crows = torso_panel(tr, "Chest", "plate", 1.17, 1.43, -0.92, 0.92, 0.036, 0.009,
                               bulge=lambda i, j: 0.014 * math.sin(math.pi * j / 12) * (0.5 + 0.5 * math.sin(math.pi * i / 7)))
    parts = [chest]
    for k, (z0, z1) in enumerate(((1.085, 1.185), (1.000, 1.100))):
        seg, _ = torso_panel(tr, "Belly%d" % k, "plate", z0, z1, -0.80, 0.80, 0.040 + 0.008 * k, 0.008, n_z=4,
                             bulge=lambda i, j: 0.008 * math.sin(math.pi * j / 12))
        parts.append(seg)
    back, _ = torso_panel(tr, "BackPlate", "plate", 1.02, 1.43, math.pi - 0.90, math.pi + 0.90, 0.034, 0.009,
                          bulge=lambda i, j: 0.008 * math.sin(math.pi * j / 12))
    parts.append(back)
    for s in (-1.0, 1.0):
        for z in (1.07, 1.24):
            pts = [torso_hit(tr, z, (0.80 + (math.pi - 1.6) * k / 6) * s) for k in range(7)]
            pts = [p + Vector((math.sin(az_of(p)), -math.cos(az_of(p)), 0)) * 0.012 for p in pts]
            parts.append(gk.tube("Side", pts, 0.020, "strap", ring=6, flat=0.25,
                                 up=lambda q: Vector((q.x, q.y - TORSO_C_Y, 0))))
        pts = over_shoulder(tr, s, 0.11, -0.11, 0.11, 0.016)
        parts.append(gk.tube("Shoulder", pts, 0.030, "strap", ring=6, flat=0.25, up=lambda q: Vector((0, 0, 1))))
        for z in (1.21, 1.39):
            p = torso_hit(tr, z, 0.62 * s)
            d = Vector((math.sin(0.62 * s), -math.cos(0.62 * s), 0))
            parts.append(rivet(p + d * 0.046, d, 0.0045, 0.003, "metal"))
    ob = gk.join(parts, "RiotChest")
    gk.weights_from(ob, body, ["chest", "spine", "hips", "shoulder.L", "shoulder.R"], "chest")

    def plate_extra(P, N, A, B, U, c, rough, metal, h):
        return plate_rim(P, B, c, 0.5), rough, metal, h
    spec = {"plate": dict(kind="hardshell", color=(0.030, 0.031, 0.034), rough=0.4, wear=0.75, dirt=0.5, extra=plate_extra),
            "strap": dict(kind="webbing", color=(0.04, 0.04, 0.042), rough=0.85, wear=0.4, dirt=0.4),
            "metal": dict(kind="metal", color=(0.3, 0.3, 0.3), rough=0.4, metal=1.0, rust=0.2)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ---------------------------------------------------------------- shoulders (the arms lie out along x in the rest pose)

SHOULDER_Z = 1.432


def shoulder_tree(refs, s):
    return gk.union_tree(refs, keep=lambda c: (c[:, 0] * s > 0.06) & (c[:, 2] > 1.25) & (c[:, 2] < 1.62))


def pauldron_plate(tr, s, name, part_name, x0, x1, half, clear, thick, bulge=0.012, n_x=9, n_a=15, drop=0.0):
    origin = (0.0, TORSO_C_Y, SHOULDER_Z)
    heights = [x0 + (x1 - x0) * i / (n_x - 1) for i in range(n_x)]
    rows = axis_patch(tr, origin, (s, 0, 0), (0, 0, 1), heights, lambda t: (-half, half), n_a, clear,
                      bulge=lambda u, t: bulge * math.sin(math.pi * u) * (1.0 - 0.35 * t) + drop * t)
    ob = plate(name, part_name, rows, ((0, TORSO_C_Y, SHOULDER_Z), (s, TORSO_C_Y, SHOULDER_Z)), thick)
    return ob, rows


def arm_strap(tr, s, x, part_name, clear=0.005, width=0.020):
    pts = []
    for k in range(14):
        a = k / 14 * math.tau
        d = Vector((0.0, math.sin(a), math.cos(a)))
        c = Vector((x * s, TORSO_C_Y, SHOULDER_Z - 0.01))
        hit = gk.hull_hit(tr, c + d * 0.3, -d, 0.4)
        pts.append((hit if hit is not None else c + d * 0.05) + d * clear)
    return gk.tube("ArmStrap", pts, width, part_name, ring=6, closed=True, flat=0.22,
                   up=lambda q: Vector((0.0, q.y - TORSO_C_Y, q.z - SHOULDER_Z + 0.01)))


def pauldron_weights(body, W, ob, rows, side, x0=0.115, x1=0.215):
    """By where each point lies along the arm: the inner edge on the collarbone, the rest on the upper arm, so the
    plate hangs with the arm (copied skin gave it mostly collarbone and left it out like a shelf)."""
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    sh = ob.vertex_groups.new(name="shoulder." + side)
    ua = ob.vertex_groups.new(name="upper_arm." + side)
    for v in ob.data.vertices:
        w = min(1.0, max(0.0, (abs(v.co.x) - x0) / (x1 - x0)))
        w = w * w * (3.0 - 2.0 * w)
        if w < 1.0:
            sh.add([v.index], 1.0 - w, "REPLACE")
        if w > 0.0:
            ua.add([v.index], w, "REPLACE")


def shoulder_spec(kind, color, rough, extra_rim=0.4, **kw):
    def ex(P, N, A, B, U, c, rough_, metal, h):
        return plate_rim(P, B, c, extra_rim), rough_, metal, h
    d = dict(kind=kind, color=color, rough=rough, wear=0.6, dirt=0.4, extra=ex)
    d.update(kw)
    return d


@item("pauldron_leather", "shoulder", "Leather Shoulder Guards", refs=BODY)
def build_pauldron_leather(arm, body, W, refs):
    parts = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        tr = shoulder_tree(refs, s)
        pad, rows = pauldron_plate(tr, s, "Pad", "leather", 0.12, 0.27, 1.45, 0.007, 0.006, bulge=0.010)
        pauldron_weights(body, W, pad, rows, side)
        st = arm_strap(tr, s, 0.255, "strap")
        gk.rigid(st, {"upper_arm." + side: 1.0})
        parts += [pad, st]
    ob = gk.join(parts, "PauldronLeather")
    spec = {"leather": shoulder_spec("leather", (0.045, 0.030, 0.020), 0.55),
            "strap": dict(kind="leather", color=(0.03, 0.022, 0.016), rough=0.6, wear=0.5, dirt=0.4)}
    return ob, spec, dict(size=512)


@item("pauldron_riot", "shoulder", "Riot Shoulder Guards", refs=BODY)
def build_pauldron_riot(arm, body, W, refs):
    parts = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        tr = shoulder_tree(refs, s)
        cap, rows = pauldron_plate(tr, s, "Cap", "plate", 0.11, 0.25, 1.55, 0.020, 0.008, bulge=0.020)
        lame, rows2 = pauldron_plate(tr, s, "Lame", "plate", 0.21, 0.32, 1.35, 0.030, 0.007, bulge=0.012, n_x=6)
        pauldron_weights(body, W, cap, rows, side)
        pauldron_weights(body, W, lame, rows2, side)
        st = arm_strap(tr, s, 0.30, "strap", clear=0.008)
        gk.rigid(st, {"upper_arm." + side: 1.0})
        parts += [cap, lame, st]
    ob = gk.join(parts, "PauldronRiot")
    spec = {"plate": shoulder_spec("hardshell", (0.030, 0.031, 0.034), 0.4, 0.5),
            "strap": dict(kind="webbing", color=(0.04, 0.04, 0.042), rough=0.85, wear=0.4, dirt=0.4)}
    return ob, spec, dict(size=512)


@item("pauldron_tactical", "shoulder", "Tactical Shoulder Armor", refs=BODY)
def build_pauldron_tactical(arm, body, W, refs):
    parts = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        tr = shoulder_tree(refs, s)
        pad, rows = pauldron_plate(tr, s, "Pad", "cordura", 0.14, 0.29, 1.30, 0.010, 0.013, bulge=0.008)
        pauldron_weights(body, W, pad, rows, side)
        pt = gk.union_tree([("p", *gk.mesh_arrays(pad)[:2])])
        c = Vector((0.22 * s, TORSO_C_Y, SHOULDER_Z))
        patch = box_on(pt, c, Vector((0, 0, 1)), (0.070, 0.050, 0.004), "patch", clear=0.0, up=(0, -1, 0),
                       name="Patch", bevel_w=0.0015)
        pauldron_weights(body, W, patch, None, side)
        st = arm_strap(tr, s, 0.27, "webbing", clear=0.006)
        gk.rigid(st, {"upper_arm." + side: 1.0})
        parts += [pad, patch, st]
    ob = gk.join(parts, "PauldronTactical")
    spec = {"cordura": shoulder_spec("cordura", (0.060, 0.062, 0.050), 0.85, 0.25),
            "patch": dict(kind="cordura", color=(0.05, 0.052, 0.042), rough=0.9, wear=0.3, dirt=0.3),
            "webbing": dict(kind="webbing", color=(0.045, 0.046, 0.038), rough=0.85, wear=0.4, dirt=0.4)}
    return ob, spec, dict(size=512)


@item("pauldron_scrap", "shoulder", "Scrap Metal Shoulder Plates", refs=BODY)
def build_pauldron_scrap(arm, body, W, refs):
    parts = []
    for side, s in (("L", 1.0), ("R", -1.0)):
        tr = shoulder_tree(refs, s)
        for k, (x0, x1, clear, half) in enumerate(((0.10, 0.19, 0.012, 1.50), (0.16, 0.25, 0.018, 1.45),
                                                    (0.22, 0.31, 0.024, 1.35))):
            pl, rows = pauldron_plate(tr, s, "Scrap%d" % k, "metal", x0, x1, half, clear, 0.003, bulge=0.006, n_x=6,
                                      n_a=11)
            wmap = {"upper_arm." + side: 1.0}
            if k == 0:
                pauldron_weights(body, W, pl, rows, side)
            else:
                gk.rigid(pl, wmap)
            parts.append(pl)
            for (i, j) in ((1, 1), (1, len(rows[0]) - 2), (len(rows) - 2, len(rows[0]) // 2)):
                p = rows[i][j]
                d = Vector((0.0, p.y - TORSO_C_Y, p.z - SHOULDER_Z)).normalized()
                rv = rivet(p + d * 0.003, d, 0.0042, 0.003, "rivet")
                gk.rigid(rv, wmap)
                parts.append(rv)
        st = arm_strap(tr, s, 0.285, "strap", clear=0.010)
        gk.rigid(st, {"upper_arm." + side: 1.0})
        parts.append(st)
    ob = gk.join(parts, "PauldronScrap")
    spec = {"metal": dict(kind="metal", color=(0.16, 0.15, 0.14), rough=0.6, metal=0.8, rust=0.85, wear=0.8, dirt=0.6),
            "rivet": dict(kind="metal", color=(0.2, 0.19, 0.18), rough=0.5, metal=0.9, rust=0.6),
            "strap": dict(kind="leather", color=(0.04, 0.03, 0.022), rough=0.65, wear=0.6, dirt=0.5)}
    return ob, spec, dict(size=512)


# ---------------------------------------------------------------- the black backpack (always worn)

@item("backpack", "back", "Backpack")
def build_backpack(arm, body, W, refs):
    tr = torso_tree(refs)
    back_y = -1.0
    for z in (1.08, 1.18, 1.28, 1.38):
        for x in (-0.10, 0.0, 0.10):
            hit = gk.hull_hit(tr, Vector((x, 0.6, z)), Vector((0, -1, 0)), 1.0)
            if hit is not None:
                back_y = max(back_y, hit.y)
    depth, width, height = 0.150, 0.300, 0.400
    cy = back_y + 0.012 + depth / 2
    main = gk.box("Pack", (0.0, cy, 1.235), (width, depth, height), "nylon", bevel_w=0.035, seg=3)
    pocket = gk.box("Pocket", (0.0, cy + depth / 2 + 0.018, 1.13), (0.235, 0.050, 0.170), "nylon", bevel_w=0.018, seg=2)
    lid = gk.box("Lid", (0.0, cy + 0.006, 1.235 + height / 2 - 0.012), (width - 0.02, depth + 0.012, 0.030), "trim",
                 bevel_w=0.010, seg=2)
    handle = gk.tube("Handle", [Vector((-0.035, back_y + 0.03, 1.435)), Vector((0.0, back_y + 0.035, 1.462)),
                                Vector((0.035, back_y + 0.03, 1.435))], 0.008, "webbing", ring=6, flat=0.4,
                     up=lambda q: Vector((0, 1, 0)))
    pack = gk.join([main, pocket, lid, handle], "PackBody")
    gk.rigid(pack, {"chest": 0.75, "spine": 0.25})
    parts = [pack]
    for side, s in (("L", 1.0), ("R", -1.0)):
        pts = [Vector((0.075 * s, back_y + 0.006, 1.415))]
        pts += over_shoulder(tr, s, 0.10, 0.07, -0.08, 0.010, n=5)
        for z in (1.33, 1.22, 1.12):
            p = torso_hit(tr, z, 0.48 * s)
            pts.append(p + Vector((math.sin(0.48 * s), -math.cos(0.48 * s), 0)) * 0.010)
        p = torso_hit(tr, 1.06, 1.45 * s)
        pts.append(p + Vector((math.sin(1.45 * s), -math.cos(1.45 * s), 0)) * 0.010)
        pts.append(Vector((0.125 * s, back_y + 0.010, 1.06)))
        st = gk.tube("Strap", pts, 0.028, "webbing", ring=6, flat=0.22,
                     up=lambda q: Vector((q.x * 0.3, q.y - TORSO_C_Y, 0.25)))
        gk.weights_from(st, body, ["chest", "spine", "shoulder." + side], "chest")
        parts.append(st)
    ob = gk.join(parts, "Backpack")

    def nylon_extra(P, N, A, B, U, c, rough, metal, h):
        zipz = np.abs(P[:, 2] - 1.405) < 0.004
        c = gk.mix(c, np.array((0.12, 0.12, 0.12), np.float32), zipz.astype(np.float32) * 0.8)
        return plate_rim(P, B, c, 0.25, 0.005), rough, metal, h
    spec = {"nylon": dict(kind="nylon", color=(0.020, 0.020, 0.022), rough=0.8, wear=0.45, dirt=0.35, extra=nylon_extra),
            "trim": dict(kind="nylon", color=(0.016, 0.016, 0.018), rough=0.8, wear=0.4, dirt=0.3),
            "webbing": dict(kind="webbing", color=(0.018, 0.018, 0.02), rough=0.85, wear=0.4, dirt=0.3)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ================================================================ 0.89: Sleepy Store cosmetics (head and face)
#
# Ten head pieces and six face pieces. They are built, cached and previewed under work/v89/cosmetics/gear (the 0.78
# pieces' work/v79 cache is only read, never written). A face piece is worn with the hair showing (the balaclava
# aside), so what goes round the head (ties, temples, ear loops, the headlamp's strap) lies on the survivors' own hair
# where it is thin and presses into it where it is thick (scalp_point).

COS_WORK = os.path.join(gk.ROOT, "work", "v89", "cosmetics", "gear")
COS_CACHE = os.path.join(COS_WORK, "cache")
COS_TEX = os.path.join(COS_WORK, "tex")
COS_HEAD = ["cos_cap_red", "cos_cap_navy", "cos_cap_olive", "cos_beanie_red", "cos_beanie_olive", "cos_beanie_grey",
            "cos_hardhat_white", "cos_bucket_hat", "cos_bucket_hat_camo", "cos_headlamp"]
COS_FACE = ["cos_bandana_red", "cos_bandana_black", "cos_surgical_mask", "cos_sunglasses", "cos_glasses",
            "cos_balaclava"]
COS = COS_HEAD + COS_FACE
HC = np.asarray(HEAD_C, np.float32)
_COS = {}


def is_cos(gid):
    return gid.startswith("cos_")


def work_of(gid):
    return COS_WORK if is_cos(gid) else gk.WORK


def cache_of(gid):
    return COS_CACHE if is_cos(gid) else gk.CACHE


def save_cos_ref(gid, ob):
    co, tri, _, _ = gk.mesh_arrays(ob)
    tri = gk.outward_only(co, tri)
    os.makedirs(COS_CACHE, exist_ok=True)
    np.savez_compressed(os.path.join(COS_CACHE, "gear_%s.npz" % gid), co=co, tri=tri)


def cos_refs():
    """The five survivors' own hair (rest pose), cached once: what the straps of the face pieces go over."""
    path = os.path.join(COS_CACHE, "hair_refs.npz")
    if os.path.exists(path):
        return
    os.makedirs(COS_CACHE, exist_ok=True)
    data = {}
    for key in gk.SURVIVORS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        obs = gk._import(os.path.join(SURV_DIR, key + ".glb"))
        cl, tl, base = [], [], 0
        for o in obs:
            if o.type == "MESH" and "hair" in o.name.lower():
                co, tri, _, _ = gk.mesh_arrays(o)
                cl.append(co)
                tl.append(tri + base)
                base += len(co)
        if cl:
            data[key + "_co"] = np.concatenate(cl)
            data[key + "_tri"] = np.concatenate(tl)
        print("HAIR REF", key, base)
    np.savez_compressed(path, **data)


def hair_tree():
    if "hair" not in _COS:
        path = os.path.join(COS_CACHE, "hair_refs.npz")
        refs = []
        if os.path.exists(path):
            d = dict(np.load(path))
            refs = [(k, d[k + "_co"], d[k + "_tri"]) for k in gk.SURVIVORS if k + "_co" in d]
        _COS["hair"] = gk.union_tree(refs) if refs else None
    return _COS["hair"]


def noear_tree(refs):
    """The head hull without the ears: temples and ear loops pass over and behind the ears, not round their outside."""
    def keep(c):
        ear = (np.abs(c[:, 0]) > 0.079) & (c[:, 1] > -0.065) & (c[:, 1] < 0.02) & (c[:, 2] > 1.60) & (c[:, 2] < 1.72)
        return (c[:, 2] > 1.50) & (np.abs(c[:, 0]) < 0.2) & ~ear
    return gk.union_tree(refs, keep=keep)


def body_head_trees(refs):
    """One BVH per body (head and neck): a ray from inside leaves each body at its own skin, so the largest of those
    distances clears every body's skin while the collars and hoods outside it are left out."""
    out = []
    for _, co, tri in refs:
        c = co[tri].mean(axis=1)
        t = tri[(c[:, 2] > 1.45) & (np.abs(c[:, 0]) < 0.2)]
        if len(t):
            out.append(gk.tree(co, t))
    return out


def inside_out(trees, o, d, dist=0.3):
    best = None
    for tr in trees:
        hit = gk.hull_hit(tr, o, d, dist)
        if hit is not None:
            r = (hit - o).dot(d)
            best = r if best is None else max(best, r)
    return best


def scalp_point(tr, o, d_in, clear=0.0025, max_hair=0.006):
    """Where a ray from o along d_in meets the head, out by `clear`, or on the survivors' hair where that is thicker
    (up to max_hair: a strap presses thick hair down)."""
    d_in = Vector(d_in).normalized()
    o = Vector(o)
    h = gk.hull_hit(tr, o, d_in, 1.0)
    if h is None:
        return None
    off = clear
    ht = hair_tree()
    if ht is not None and max_hair > clear:
        hh = gk.hull_hit(ht, o, d_in, 1.0)
        if hh is not None:
            off = max(clear, min((h - hh).dot(d_in) + 0.0012, max_hair))
    return h - d_in * off


def ring_smooth(vals, rounds=4, closed=True):
    """Max-smoothing along a ring or a line: the dips filled a little, never moved inwards."""
    v = np.asarray(vals, np.float64)
    req = v.copy()
    for _ in range(rounds):
        if closed:
            avg = (np.roll(v, 1) + np.roll(v, -1) + 2 * v) / 4
        else:
            avg = v.copy()
            avg[1:-1] = (v[:-2] + v[2:] + 2 * v[1:-1]) / 4
        v = np.maximum(req, avg)
    return v


def envelope(R, orgs, dirs, iters=80, lock=()):
    """Radii along a line of rays (origin, direction) pushed out until each point is on or outside the chord of its
    two neighbours: cloth stretched over a nose or a chin instead of following every hollow."""
    R = [float(r) for r in R]
    n = len(R)
    P = [orgs[k] + dirs[k] * R[k] for k in range(n)]
    for _ in range(iters):
        moved = False
        for k in range(1, n - 1):
            if k in lock:
                continue
            a, b = P[k - 1], P[k + 1]
            o, u = orgs[k], dirs[k]
            e = b - a
            w = a - o
            uu, ue, ee, uw, ew = u.dot(u), u.dot(e), e.dot(e), u.dot(w), e.dot(w)
            det = ue * ue - uu * ee
            if abs(det) < 1e-12:
                continue
            t = (ue * ew - uw * ee) / det
            s = (ue * uw - uu * ew) / det
            if 0.0 <= s <= 1.0 and t > R[k] + 1e-5:
                R[k] = t
                P[k] = o + u * t
                moved = True
        if not moved:
            break
    return R


def spline(ctrl, n, closed=True):
    """Catmull-Rom through control points, n samples."""
    P = [np.asarray(c, np.float64) for c in ctrl]
    m = len(P)
    segs = m if closed else m - 1
    out = []
    for k in range(n):
        t = k / n * segs if closed else k / (n - 1) * segs
        i = min(int(math.floor(t)), segs - 1)
        f = t - i

        def g(q):
            return P[q % m] if closed else P[max(0, min(m - 1, q))]
        p0, p1, p2, p3 = g(i - 1), g(i), g(i + 1), g(i + 2)
        out.append(0.5 * (2 * p1 + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * f * f * f))
    return out


def blob(name, centre, axes, radii, part_name, n_u=14, n_v=9, lump=0.0, seed=0.0):
    """An ellipsoid on three axes (a knot, a nose pad), optionally lumpy."""
    c = Vector(centre)
    ax = [Vector(a).normalized() for a in axes]
    rows = []
    for i in range(n_v):
        th = math.pi * (0.03 + 0.94 * i / (n_v - 1))
        row = []
        for j in range(n_u):
            ph = math.tau * j / n_u
            k = 1.0 + lump * math.sin(3 * ph + seed) * math.sin(2 * th + seed * 0.7)
            row.append(c + (ax[0] * (math.sin(th) * math.cos(ph) * radii[0]) + ax[1] * (math.sin(th) * math.sin(ph) * radii[1])
                            + ax[2] * (math.cos(th) * radii[2])) * k)
        rows.append(row)
    ob = gk.grid(name, rows, True, part_name)
    gk.cap_ends(ob)
    gk.face_out(ob, centre=c)
    return ob


def merge(ob, dist=1e-6):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=dist)
    bm.to_mesh(ob.data)
    bm.free()


def torus(name, centre, normal, radius, tube_r, part_name, n=12):
    nrm = Vector(normal).normalized()
    u = nrm.orthogonal().normalized()
    v = nrm.cross(u)
    pts = [Vector(centre) + (u * math.cos(k / n * math.tau) + v * math.sin(k / n * math.tau)) * radius for k in range(n)]
    return gk.tube(name, pts, tube_r, part_name, ring=6, closed=True, up=lambda q: nrm)


def az_np(P):
    rel = P - HC
    return np.arctan2(rel[:, 0], -rel[:, 1])


def tint_like(c, base, target):
    """target colour carrying the light and dark of the painted cloth c (painted from base)."""
    lum = c.mean(axis=1) / max(float(np.mean(base)), 1e-4)
    return np.asarray(target, np.float32)[None, :] * lum[:, None]


def blend_to_bone(ob, bone, z0, z1):
    """Above z1 a vertex follows `bone` alone, below z0 it keeps its weights, blended between."""
    groups = {g.index: g.name for g in ob.vertex_groups}
    if bone not in [g.name for g in ob.vertex_groups]:
        ob.vertex_groups.new(name=bone)
    vg = {g.name: g for g in ob.vertex_groups}
    for v in ob.data.vertices:
        t = min(1.0, max(0.0, (v.co.z - z0) / max(z1 - z0, 1e-6)))
        t = t * t * (3 - 2 * t)
        if t <= 0.0:
            continue
        old = {groups[g.group]: g.weight for g in v.groups if g.group in groups}
        tot = sum(old.values()) or 1.0
        new = {k: (1 - t) * w / tot for k, w in old.items()}
        new[bone] = new.get(bone, 0.0) + t
        for k in list(old):
            vg[k].remove([v.index])
        for k, w in new.items():
            if w > 1e-4:
                vg[k].add([v.index], w, "REPLACE")
    gk.clean_groups(ob)


# ---------------------------------------------------------------- caps

def cos_cap(refs, color, under):
    """The 0.78 cap's crown with its bill rooted in the crown's own rim (tucked 2 mm in: no light between them), a
    sweatband inside, panel seams, stitched bill rows and an eyelet on each panel."""
    tr = head_tree(refs)
    band = lambda a: 1.728 - 0.040 * (1 - math.cos(a)) / 2
    rows, azs, phib, r = head_dome(tr, 36, 9, band, 0.010, 0.005)
    rows = cap_ring(rows)
    n_a = len(azs)
    dome = gk.grid("CapDome", rows, True, "crown")
    gk.face_out(dome, centre=HEAD_C)
    gk.solidify(dome, 0.0035)

    def rim_at(a, ri=-1):
        x = (a % math.tau) / math.tau * n_a
        j0 = int(math.floor(x)) % n_a
        f = x - math.floor(x)
        return rows[ri][j0].lerp(rows[ri][(j0 + 1) % n_a], f)
    brows = []
    n_b, a_max = 19, 1.12
    for ri in range(8):
        t = ri / 7
        row = []
        for k in range(n_b):
            a = -a_max + 2 * a_max * k / (n_b - 1)
            base_p = rim_at(a)
            base_p = base_p - horiz(base_p) * 0.002 + Vector((0, 0, -0.0012))
            h = Vector((math.sin(a), -math.cos(a), 0.0))
            span = math.cos(min(1.0, abs(a) / a_max) * math.pi / 2) ** 0.55
            ext = 0.072 * span * t
            side = (math.sin(a) / math.sin(a_max)) ** 2
            p = base_p + h * ext + Vector((0, 0, -ext * 0.28 - 0.020 * side * t * min(1.0, 2.2 * span) - 0.003 * t))
            p.z += 0.005 * (1 - side) * math.sin(math.pi * t) * 0.5
            row.append(p)
        brows.append(row)
    bill = gk.grid("CapBill", brows, False, "bill")
    gk.face_out(bill, outward=lambda c: Vector((0, 0, 1)))
    gk.solidify(bill, 0.0036, offset=0.0)
    sb0 = [p - (p - HEAD_C).normalized() * 0.0041 + Vector((0, 0, -0.0008)) for p in rows[-1]]
    sb1 = [rows[-1][j].lerp(rows[-2][j], 0.55) for j in range(n_a)]
    sb1 = [p - (p - HEAD_C).normalized() * 0.0041 for p in sb1]
    sweat = gk.grid("Sweatband", [sb1, sb0], True, "band")
    gk.face_out(sweat, centre=HEAD_C)
    gk.solidify(sweat, 0.0008)
    top = HEAD_C + Vector((0, 0, float(r[0].mean())))
    button = gk.cylinder("Button", top + Vector((0, 0, 0.0012)), (0, 0, 1), 0.0072, 0.0045, "crown", seg=12)
    ob = gk.join([dome, bill, sweat, button], "Cap")
    gk.rigid(ob, {"head": 1.0})
    seam_as = [k * math.pi / 3 for k in range(6)]
    E = np.array([rim_at(math.pi / 6 + k * math.pi / 3, 3)[:] for k in range(6)], np.float32)

    def crown_extra(P, N, A, B, U, c, rough, metal, h):
        rel = P - HC
        az = np.arctan2(rel[:, 0], -rel[:, 1])
        rxy = np.hypot(rel[:, 0], rel[:, 1])
        dmin = np.full(len(P), 9.0, np.float32)
        for s in seam_as:
            dmin = np.minimum(dmin, np.abs(((az - s + math.pi) % math.tau) - math.pi) * rxy)
        up = (rel[:, 2] > 0.022).astype(np.float32)
        seam = gk.smooth(0.0015, 0.0, dmin) * up
        c = gk.mix(c, c * 0.5, seam * 0.8)
        h -= 0.0005 * seam
        h += 0.0002 * gk.smooth(0.0050, 0.0018, dmin) * up
        dash = (np.sin(P[:, 2] * 1500.0) > -0.2).astype(np.float32)
        st = gk.smooth(0.0006, 0.0002, np.abs(dmin - 0.0030)) * dash * up
        c = gk.mix(c, c * 0.6, st * 0.75)
        h -= 0.0001 * st
        for e in E:
            d = np.linalg.norm(P - e, axis=1)
            ring = gk.smooth(0.0029, 0.0023, d) * gk.smooth(0.0011, 0.0017, d)
            c = gk.mix(c, c * 0.55, ring * 0.8)
            h += 0.00015 * ring
            c = gk.mix(c, np.array((0.012, 0.012, 0.012), np.float32), gk.smooth(0.0012, 0.0008, d))
        bz = 1.728 - 0.040 * (1 - np.cos(az)) / 2
        low = (rel[:, 2] < 0.08).astype(np.float32)
        bs = gk.smooth(0.0006, 0.0002, np.abs(P[:, 2] - bz - 0.0075)) * (np.sin(az * 260.0) > -0.3) * low
        c = gk.mix(c, c * 0.6, bs * 0.6)
        near = gk.smooth(0.020, 0.0, P[:, 2] - bz) * low
        c = gk.mix(c, c * 1.2 + 0.015, near * gk.smooth(0.5, 0.75, gk.fbm(P, 40.0, 3, 3)) * 0.30)
        return c, rough, metal, h

    def bill_extra(P, N, A, B, U, c, rough, metal, h):
        t = 1.0 - U[:, 1]
        dash = (np.sin(U[:, 0] * 900.0) > -0.25).astype(np.float32)
        st = np.zeros(len(P), np.float32)
        for k in range(7):
            st = np.maximum(st, gk.smooth(0.010, 0.004, np.abs(t - (0.40 + 0.09 * k))))
        st *= dash
        c = gk.mix(c, c * 0.6, st * 0.75)
        h -= 0.0001 * st
        c = gk.mix(c, np.asarray(under, np.float32), gk.smooth(-0.2, -0.6, N[:, 2]) * 0.9)
        c = gk.mix(c, c * 1.3 + 0.012, gk.smooth(0.05, 0.0, 1.0 - t) * 0.35)
        return c, rough, metal, h
    spec = {"crown": dict(kind="cloth", color=color, rough=0.9, wear=0.35, dirt=0.15, wrinkle=0.6, extra=crown_extra),
            "bill": dict(kind="cloth", color=color, rough=0.88, wear=0.45, dirt=0.15, wrinkle=0.4, extra=bill_extra),
            "band": dict(kind="cloth", color=(0.040, 0.038, 0.036), rough=0.92, wear=0.2, dirt=0.2)}
    return ob, spec, dict(size=512)


@item("cos_cap_red", "head", "Red Cap")
def build_cos_cap_red(arm, body, W, refs):
    return cos_cap(refs, (0.40, 0.030, 0.032), (0.30, 0.025, 0.026))


@item("cos_cap_navy", "head", "Navy Cap")
def build_cos_cap_navy(arm, body, W, refs):
    return cos_cap(refs, (0.028, 0.042, 0.105), (0.022, 0.032, 0.080))


@item("cos_cap_olive", "head", "Olive Cap")
def build_cos_cap_olive(arm, body, W, refs):
    return cos_cap(refs, (0.150, 0.160, 0.080), (0.110, 0.118, 0.060))


# ---------------------------------------------------------------- beanies

def cos_beanie(refs, color, heather=False, seed=0):
    """The 0.78 beanie's shape, knitted: ribs with stitches up them, a gathered crown, a folded cuff."""
    band = lambda a: 1.698 - 0.030 * (1 - math.cos(a)) / 2
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=11, clear_top=0.016, clear_band=0.0065)
    for i in range(5):
        k = (5 - i) / 5.0
        rows[i] = [p + Vector((0, 0.012 * k, 0.005 * k)) for p in rows[i]]
    dome = dome_part("BeanieDome", rows, "knit", 0.004)
    cuff_rows = [ring_out(rows[-1], 0.0045, -0.003), ring_out(rows[-1], 0.0072, 0.016), ring_out(rows[-1], 0.0068, 0.040),
                 ring_out(rows[-1], 0.0030, 0.046)]
    cuff = dome_part("Cuff", cuff_rows, "cuff", 0.004)
    ob = gk.join([dome, cuff], "Beanie")
    gk.rigid(ob, {"head": 1.0})

    def knit(P, c, h, ribs):
        az = az_np(P)
        rib = np.sin(az * ribs)
        h += 0.0006 * rib
        c = gk.mix(c, c * 0.68, gk.smooth(-0.1, -0.8, rib) * 0.55)
        loop = np.sin(P[:, 2] * 2600.0 + np.abs(np.sin(az * ribs * 0.5)) * 2.6)
        h += 0.00022 * loop
        c = c * (0.93 + 0.07 * loop)[:, None]
        if heather:
            c = c * (0.80 + 0.42 * gk.fbm(P, 420.0, seed + 5, 2))[:, None]
            c = gk.mix(c, np.array((0.42, 0.42, 0.42), np.float32), gk.smooth(0.70, 0.80, gk.fbm(P, 800.0, seed + 9, 1)) * 0.22)
        return c, h

    def knit_extra(P, N, A, B, U, c, rough, metal, h):
        c, h = knit(P, c, h, 70.0)
        rel = P - HC
        az = az_np(P)
        top = gk.smooth(0.088, 0.105, rel[:, 2])
        dmin = np.full(len(P), 9.0, np.float32)
        for k in range(4):
            dmin = np.minimum(dmin, np.abs(((az - (k + 0.5) * math.pi / 2 + math.pi) % math.tau) - math.pi))
        crease = gk.smooth(0.06, 0.0, dmin) * top
        c = gk.mix(c, c * 0.6, crease * 0.6)
        h -= 0.0005 * crease
        return c, rough, metal, h

    def cuff_extra(P, N, A, B, U, c, rough, metal, h):
        c, h = knit(P, c, h, 90.0)
        v = U[:, 1]
        fold = gk.smooth(0.12, 0.0, np.minimum(v, 1.0 - v))
        c = gk.mix(c, c * 0.7, fold * 0.5)
        return c, rough, metal, h
    spec = {"knit": dict(kind="knit", color=color, rough=0.95, wear=0.35, dirt=0.2, extra=knit_extra),
            "cuff": dict(kind="knit", color=color, rough=0.95, wear=0.45, dirt=0.2, extra=cuff_extra)}
    return ob, spec, dict(size=512)


@item("cos_beanie_red", "head", "Red Beanie")
def build_cos_beanie_red(arm, body, W, refs):
    return cos_beanie(refs, (0.36, 0.030, 0.034), seed=11)


@item("cos_beanie_olive", "head", "Olive Beanie")
def build_cos_beanie_olive(arm, body, W, refs):
    return cos_beanie(refs, (0.125, 0.135, 0.068), seed=12)


@item("cos_beanie_grey", "head", "Grey Beanie")
def build_cos_beanie_grey(arm, body, W, refs):
    return cos_beanie(refs, (0.150, 0.150, 0.155), heather=True, seed=13)


# ---------------------------------------------------------------- white hard hat

@item("cos_hardhat_white", "head", "White Hard Hat")
def build_cos_hardhat_white(arm, body, W, refs):
    """The 0.78 hard hat's shell and brim in white, with the suspension inside it: a headband and four straps."""
    band = lambda a: 1.724 - 0.012 * (1 - math.cos(a)) / 2
    tr, rows, azs, phib, r = head_rows(refs, band, n_t=10, clear_top=0.036, clear_band=0.026)
    shell = dome_part("HatShell", rows, "shell", 0.0045)
    brim_rows = []
    for t in (0.0, 0.35, 0.7, 1.0):
        row = []
        for j, p in enumerate(rows[-1]):
            a = azs[j]
            ext = (0.008 + 0.046 * max(0.0, math.cos(a)) ** 1.6 + 0.024 * max(0.0, -math.cos(a)) ** 2) * t
            row.append(p + horiz(p) * ext + Vector((0, 0, -0.010 * t * t - 0.002 * t)))
        brim_rows.append(row)
    brim = gk.grid("Brim", brim_rows, True, "shell")
    gk.face_out(brim, outward=lambda c: Vector((0, 0, 1)))
    gk.solidify(brim, 0.004, offset=0.0)
    ridge = gk.tube("Ridge", meridian(rows, len(azs), 0.004, 3), 0.010, "shell", ring=8, flat=0.45,
                    up=lambda q: q - HEAD_C)
    parts = [shell, brim, ridge]
    st = gk.union_tree([("s", *gk.mesh_arrays(shell)[:2])])
    for s in (-1.0, 1.0):
        ok = []
        for p in meridian(rows, len(azs), 0.0, 4):
            q = Vector((p.x + 0.032 * s, p.y, p.z))
            d = (q - HEAD_C).normalized()
            hit = gk.hull_hit(st, HEAD_C + d * 0.3, -d, 0.4)
            if hit is not None:
                ok.append(hit + d * 0.003)
        if len(ok) > 3:
            parts.append(gk.tube("Rib", ok, 0.0055, "shell", ring=6, flat=0.5, up=lambda q: q - HEAD_C))
    n_a = len(azs)
    hb0 = [p - (p - HEAD_C).normalized() * 0.0232 for p in rows[-1]]
    hb1 = [rows[-1][j].lerp(rows[-2][j], 0.5) for j in range(n_a)]
    hb1 = [p - (p - HEAD_C).normalized() * 0.0240 for p in hb1]
    harness = gk.grid("Harness", [hb1, hb0], True, "harness")
    gk.face_out(harness, centre=HEAD_C)
    gk.solidify(harness, 0.0015)
    parts.append(harness)
    for a_s in (0.8, -0.8, 2.35, -2.35):
        j = min(range(n_a), key=lambda q: abs(((azs[q] - a_s + math.pi) % math.tau) - math.pi))
        p0 = hb1[j] + (hb1[j] - HEAD_C).normalized() * 0.0005
        p2 = rows[4][j] - (rows[4][j] - HEAD_C).normalized() * 0.0068
        p1 = p0.lerp(p2, 0.5) - (p0.lerp(p2, 0.5) - HEAD_C).normalized() * 0.003
        parts.append(gk.tube("Strap", [p0, p1, p2], 0.0060, "harness", ring=6, flat=0.22, up=lambda q: q - HEAD_C))
    ob = gk.join(parts, "HardHat")
    gk.rigid(ob, {"head": 1.0})

    def shell_extra(P, N, A, B, U, c, rough, metal, h):
        c = plate_rim(P, B, c, 0.2)
        scuff = gk.smooth(0.58, 0.82, gk.fbm(P, 22.0, 4, 7))
        c = gk.mix(c, c * 0.84, scuff * 0.45)
        streak = gk.smooth(0.55, 0.75, gk.fbm(P * np.array((1.0, 1.0, 0.25), np.float32), 30.0, 5, 9))
        c = gk.mix(c, gk.GRIME * 3.0, streak * 0.10)
        return c, rough, metal, h
    spec = {"shell": dict(kind="hardshell", color=(0.78, 0.78, 0.75), rough=0.32, wear=0.35, dirt=0.4,
                          extra=shell_extra),
            "harness": dict(kind="plastic", color=(0.050, 0.050, 0.055), rough=0.55, wear=0.3, dirt=0.3)}
    return ob, spec, dict(size=512)


# ---------------------------------------------------------------- bucket hats

def woodland(P, c, base, seed):
    """Woodland camouflage: leafy blobs of green, brown and black over the khaki, a little wider than tall."""
    q = P * np.array((1.0, 1.0, 1.5), np.float32)
    out = c
    for k, (col, lo) in enumerate((((0.105, 0.125, 0.060), 0.50), ((0.175, 0.105, 0.050), 0.56),
                                   ((0.020, 0.020, 0.018), 0.62))):
        m = gk.smooth(lo, lo + 0.025, gk.fbm(q, 17.0 + 4 * k, seed + 7 * k, 4))
        out = gk.mix(out, tint_like(c, base, col), m)
    return out


def cos_bucket(refs, color, camo=False, seed=0):
    """A cotton bucket hat: a roomy crown (flat top, near-upright walls) on a band that rides over the ears, a sloping
    brim stitched round and round, brass eyelets on the sides, a band inside."""
    tr = head_tree(refs)
    n_a = 40
    azs = [k / n_a * math.tau for k in range(n_a)]
    band = lambda a: 1.722 - 0.030 * (1 - math.cos(a)) / 2 + 0.008 * math.sin(a) ** 2
    dirs = [Vector((math.sin(a), -math.cos(a), 0.0)) for a in azs]
    hull_r, hull_r2 = [], []
    for a, d in zip(azs, dirs):
        for z, out in ((band(a), hull_r), (band(a) + 0.017, hull_r2)):
            o = Vector((HEAD_C.x, HEAD_C.y, z))
            hit = gk.hull_hit(tr, o + d * 0.4, -d, 0.6)
            out.append((hit - o).length if hit is not None else 0.085)
    rad = ring_smooth([v + 0.0085 for v in hull_r], 6)
    base = [Vector((HEAD_C.x, HEAD_C.y, band(a))) + d * float(rr) for a, d, rr in zip(azs, dirs, rad)]
    cen = sum(base, Vector()) / n_a
    z_top = 1.818
    prof = [(0.02, z_top + 0.004), (0.30, z_top + 0.0037), (0.55, z_top + 0.0028), (0.76, z_top + 0.0017),
            (0.92, z_top + 0.0007), (1.0, z_top - 0.0012)]
    rows = []
    for q, z in prof:
        rows.append([Vector((cen.x + (p.x - cen.x) * 0.84 * q, cen.y + (p.y - cen.y) * 0.84 * q, z)) for p in base])
    for s in (0.07, 0.22, 0.42, 0.62, 0.82, 1.0):
        row = []
        for p in base:
            hd = Vector((p.x - cen.x, p.y - cen.y, 0.0))
            rho = hd.length
            hd.normalize()
            rr = rho * (0.852 + 0.148 * s) + 0.003 * math.sin(math.pi * s)
            row.append(Vector((cen.x, cen.y, 0.0)) + hd * rr + Vector((0, 0, z_top - 0.005 + (p.z - z_top + 0.005) * s)))
        rows.append(row)
    for row in rows:
        for k, p in enumerate(row):
            d = (p - HEAD_C).normalized()
            hit = gk.hull_hit(tr, HEAD_C + d * 0.4, -d, 0.6)
            need = (hit - HEAD_C).length + 0.006 if hit is not None else 0.0
            if (p - HEAD_C).length < need:
                row[k] = HEAD_C + d * need
    crown = gk.grid("Crown", rows, True, "crown")
    gk.face_out(crown, centre=Vector((cen.x, cen.y, 1.70)))
    gk.solidify(crown, 0.0025)
    ts = (0.0, 0.18, 0.36, 0.54, 0.72, 0.88, 1.0)
    brows = []
    for t in ts:
        row = []
        for p in base:
            hd = Vector((p.x - cen.x, p.y - cen.y, 0.0)).normalized()
            row.append(p + hd * (0.056 * t - 0.0018) + Vector((0, 0, -(0.021 * t ** 1.5 + 0.0015 * t) - 0.0008)))
        brows.append(row)
    brim = gk.grid("Brim", brows, True, "brim")
    gk.face_out(brim, outward=lambda c: Vector((0, 0, 1)))
    gk.solidify(brim, 0.0030, offset=0.0)
    seam = [p - Vector((p.x - cen.x, p.y - cen.y, 0.0)).normalized() * 0.0022 + Vector((0, 0, -0.0015)) for p in base]
    r1 = ring_smooth([v + 0.0013 for v in hull_r], 3)
    r2 = ring_smooth([v + 0.0013 for v in hull_r2], 3)
    in1 = [Vector((HEAD_C.x, HEAD_C.y, band(a) + 0.003)) + d * float(rr) for a, d, rr in zip(azs, dirs, r1)]
    in2 = [Vector((HEAD_C.x, HEAD_C.y, band(a) + 0.017)) + d * float(rr) for a, d, rr in zip(azs, dirs, r2)]
    sweat = gk.grid("Sweatband", [in2, in1, seam], True, "band")
    gk.face_out(sweat, centre=Vector((cen.x, cen.y, 1.70)))
    gk.solidify(sweat, 0.0008)
    parts = [crown, brim, sweat]
    for s in (-1.0, 1.0):
        for off in (-0.24, 0.24):
            a = s * math.pi / 2 + off
            j = int(round((a % math.tau) / math.tau * n_a)) % n_a
            p = base[j]
            hd = Vector((p.x - cen.x, p.y - cen.y, 0.0))
            rho = hd.length
            hd.normalize()
            sv = 0.50
            c = Vector((cen.x, cen.y, 0.0)) + hd * (rho * (0.852 + 0.148 * sv) + 0.003 * math.sin(math.pi * sv) + 0.0006)
            c.z = z_top - 0.005 + (p.z - z_top + 0.005) * sv
            parts.append(torus("Eyelet", c, hd, 0.0022, 0.0008, "metal", n=12))
    ob = gk.join(parts, "BucketHat")
    gk.rigid(ob, {"head": 1.0})
    eyes = []
    for s in (-1.0, 1.0):
        for off in (-0.24, 0.24):
            a = s * math.pi / 2 + off
            j = int(round((a % math.tau) / math.tau * n_a)) % n_a
            p = base[j]
            hd = Vector((p.x - cen.x, p.y - cen.y, 0.0))
            rho = hd.length
            hd.normalize()
            q = Vector((cen.x, cen.y, 0.0)) + hd * (rho * (0.852 + 0.148 * 0.5) + 0.003)
            q.z = z_top - 0.005 + (p.z - z_top + 0.005) * 0.5
            eyes.append(q[:])
    eyes = np.array(eyes, np.float32)
    rho_tab = np.array([Vector((p.x - cen.x, p.y - cen.y, 0)).length for p in base], np.float32)
    az_tab = np.array(azs, np.float32)
    bz_tab = np.array([band(a) for a in azs], np.float32)
    cen_np = np.array((cen.x, cen.y), np.float32)
    base_col = np.asarray(color, np.float32)

    def look(P, c):
        return woodland(P, c, base_col, seed) if camo else c

    def crown_extra(P, N, A, B, U, c, rough, metal, h):
        c = look(P, c)
        rel = P[:, :2] - cen_np
        az = np.arctan2(rel[:, 0], -rel[:, 1]) % math.tau
        rb = np.interp(az, az_tab, rho_tab, period=math.tau)
        bz = np.interp(az, az_tab, bz_tab, period=math.tau)
        rho = np.hypot(rel[:, 0], rel[:, 1])
        dash = (np.sin(az * 330.0) > -0.25).astype(np.float32)
        st = np.zeros(len(P), np.float32)
        topz = (P[:, 2] > z_top - 0.0005).astype(np.float32)
        for k in (0.79, 0.745):
            st = np.maximum(st, gk.smooth(0.0007, 0.0002, np.abs(rho - rb * k)) * topz)
        for dz in (0.006, 0.0105):
            st = np.maximum(st, gk.smooth(0.0007, 0.0002, np.abs(P[:, 2] - bz - dz)))
        st *= dash
        c = gk.mix(c, c * 0.6, st * 0.7)
        h -= 0.0001 * st
        edge = gk.smooth(0.004, 0.0, np.abs(P[:, 2] - (z_top - 0.0015))) * gk.smooth(0.80, 0.84, rho / np.maximum(rb, 1e-3))
        c = gk.mix(c, c * 0.7, edge * 0.5)
        h -= 0.0003 * edge
        for e in eyes:
            d = np.linalg.norm(P - e, axis=1)
            c = gk.mix(c, np.array((0.015, 0.014, 0.012), np.float32), gk.smooth(0.0016, 0.0011, d))
        return c, rough, metal, h

    def brim_extra(P, N, A, B, U, c, rough, metal, h):
        c = look(P, c)
        t = np.interp(6.0 * (1.0 - U[:, 1]), np.arange(7, dtype=np.float32), np.asarray(ts, np.float32))
        dash = (np.sin(U[:, 0] * math.tau * 300.0) > -0.25).astype(np.float32)
        st = np.zeros(len(P), np.float32)
        for k in range(7):
            st = np.maximum(st, gk.smooth(0.010, 0.0035, np.abs(t - (0.14 + 0.13 * k))))
        st *= dash
        c = gk.mix(c, c * 0.58, st * 0.75)
        h -= 0.00012 * st
        h += 0.00025 * np.cos((t - 0.075) / 0.13 * math.tau)
        c = gk.mix(c, c * 0.75, gk.smooth(-0.2, -0.6, N[:, 2]) * 0.4)
        c = gk.mix(c, c * 1.35 + 0.015, gk.smooth(0.04, 0.0, 1.0 - t) * 0.4)
        return c, rough, metal, h
    spec = {"crown": dict(kind="canvas", color=color, rough=0.9, wear=0.4, dirt=0.2, wrinkle=0.8, extra=crown_extra),
            "brim": dict(kind="canvas", color=color, rough=0.9, wear=0.5, dirt=0.2, wrinkle=0.6, extra=brim_extra),
            "band": dict(kind="cloth", color=tuple(0.55 * v for v in color), rough=0.92, wear=0.2, dirt=0.2),
            "metal": dict(kind="metal", color=(0.52, 0.42, 0.22), rough=0.35, metal=1.0, rust=0.05)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("cos_bucket_hat", "head", "Bucket Hat")
def build_cos_bucket_hat(arm, body, W, refs):
    return cos_bucket(refs, (0.34, 0.27, 0.16), seed=21)


@item("cos_bucket_hat_camo", "head", "Camo Bucket Hat")
def build_cos_bucket_hat_camo(arm, body, W, refs):
    return cos_bucket(refs, (0.31, 0.28, 0.18), camo=True, seed=22)


# ---------------------------------------------------------------- headlamp

@item("cos_headlamp", "head", "Headlamp", hides_hair=False)
def build_cos_headlamp(arm, body, W, refs):
    """An elastic strap round the head above the ears (on the hair) with a lamp on a tilting bracket at the forehead
    and a slider at the back."""
    tr = noear_tree(refs)
    n = 48
    azs = [k / n * math.tau for k in range(n)]
    zc = lambda a: 1.729 - 0.037 * (1 - math.cos(a)) / 2 + 0.011 * math.sin(a) ** 2
    hw = 0.0115
    dirs = [Vector((math.sin(a), -math.cos(a), 0.0)) for a in azs]
    R = np.zeros((3, n))
    for i, dz in enumerate((-hw, 0.0, hw)):
        for j, (a, d) in enumerate(zip(azs, dirs)):
            o = Vector((HEAD_C.x, HEAD_C.y, zc(a) + dz))
            p = scalp_point(tr, o + d * 0.3, -d, 0.0028, 0.011)
            R[i, j] = (p - o).length if p is not None else 0.09
    mean = R.mean(axis=0)
    for i in range(3):
        R[i] = ring_smooth(np.maximum(R[i], mean - 0.002), 6)
    srows = [[Vector((HEAD_C.x, HEAD_C.y, zc(a) + dz)) + d * float(R[i, j]) for j, (a, d) in enumerate(zip(azs, dirs))]
             for i, dz in enumerate((-hw, 0.0, hw))]
    strap = gk.grid("Strap", srows, True, "strap")
    gk.face_out(strap, centre=HEAD_C)
    gk.solidify(strap, 0.0016)
    S = srows[1][0]
    up_v = (srows[2][0] - srows[0][0]).normalized()
    side_v = (srows[1][1] - srows[1][-1]).normalized()
    nrm = side_v.cross(up_v).normalized()
    if nrm.y > 0:
        nrm = -nrm
    F = gk.frame_from(nrm, up_v)
    fx, fy = F.col[0].to_3d(), F.col[1].to_3d()
    t = 0.17
    n2 = (nrm * math.cos(t) - fy * math.sin(t)).normalized()
    F2 = gk.frame_from(n2, fy * math.cos(t) + nrm * math.sin(t))
    gx, gy = F2.col[0].to_3d(), F2.col[1].to_3d()
    parts = [strap, gk.box("Bracket", S + nrm * 0.0026, (0.052, 0.030, 0.0030), "bracket", rot=F, bevel_w=0.0012)]
    for s in (-1.0, 1.0):
        parts.append(gk.cylinder("Knuckle", S + nrm * 0.0062 + fx * (0.0225 * s), fx, 0.0045, 0.006, "bracket", seg=12))
    H = S + nrm * 0.0050 + n2 * 0.0115
    parts.append(gk.box("Housing", H, (0.042, 0.030, 0.021), "housing", rot=F2, bevel_w=0.0045, seg=2))
    parts.append(gk.cylinder("Bezel", H + n2 * 0.0108, n2, 0.0108, 0.0030, "housing", seg=24))
    parts.append(gk.cylinder("Reflector", H + n2 * 0.0126, n2, 0.0088, 0.0008, "lens", seg=24))
    parts.append(gk.cylinder("Cover", H + n2 * 0.0133, n2, 0.0091, 0.0006, "visor", seg=24))
    parts.append(gk.cylinder("Led", H + n2 * 0.0107 + gx * 0.0158 - gy * 0.0058, n2, 0.0028, 0.0020, "red", seg=10))
    parts.append(gk.cylinder("Button", H + gy * 0.0154, gy, 0.0050, 0.0030, "button", seg=14))
    jb = n // 2
    Sb = srows[1][jb]
    nb = (Sb - Vector((HEAD_C.x, HEAD_C.y, Sb.z))).normalized()
    parts.append(gk.box("Slider", Sb + nb * 0.0022, (0.026, 0.028, 0.0034), "bracket",
                        rot=gk.frame_from(nb, (0, 0, 1)), bevel_w=0.0010))
    ob = gk.join(parts, "Headlamp")
    gk.rigid(ob, {"head": 1.0})

    def strap_extra(P, N, A, B, U, c, rough, metal, h):
        v = U[:, 1]
        az = az_np(P)
        stripe = np.maximum(gk.smooth(0.07, 0.035, np.abs(v - 0.22)), gk.smooth(0.07, 0.035, np.abs(v - 0.78)))
        c = gk.mix(c, np.array((0.30, 0.30, 0.31), np.float32), stripe * 0.8)
        rough = rough - 0.35 * stripe
        weave = np.sin(az * 600.0) * np.sin(P[:, 2] * 3000.0)
        h += 0.00008 * weave
        c = gk.mix(c, c * 0.6, gk.smooth(0.06, 0.0, np.minimum(v, 1 - v)) * 0.6)
        return c, rough, metal, h

    def lens_extra(P, N, A, B, U, c, rough, metal, h):
        d = np.linalg.norm(P - np.asarray(H + n2 * 0.0126, np.float32), axis=1)
        h += 0.00015 * np.sin(d * 2600.0)
        c = gk.mix(c, c * 0.6, gk.smooth(0.0025, 0.0, d) * 0.5)
        return c, rough, metal, h
    spec = {"strap": dict(kind="webbing", color=(0.045, 0.045, 0.050), rough=0.85, wear=0.3, dirt=0.2, extra=strap_extra),
            "bracket": dict(kind="plastic", color=(0.022, 0.022, 0.025), rough=0.5, wear=0.3, dirt=0.2),
            "housing": dict(kind="plastic", color=(0.040, 0.041, 0.046), rough=0.42, wear=0.35, dirt=0.2),
            "lens": dict(kind="metal", color=(0.80, 0.80, 0.78), rough=0.12, metal=1.0, rust=0.0, extra=lens_extra),
            "red": dict(kind="plastic", color=(0.45, 0.02, 0.02), rough=0.3, wear=0.1, dirt=0.1),
            "button": dict(kind="rubber", color=(0.50, 0.13, 0.03), rough=0.6),
            "visor": dict(color=(0.92, 0.93, 0.95), alpha=0.22)}
    return ob, spec, dict(size=512)


# ---------------------------------------------------------------- bandanas

def _hash2(i, j, seed):
    h = np.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
    return h - np.floor(h)


def bandana_print(P, c, ink, ink2, seed, hem=None, a_max=9.0):
    """A bandana print: paisley teardrops with an inner line and an eye, small flowers between, a border of a line and
    dots along the hem."""
    az = az_np(P)
    s = az * 0.105
    t = P[:, 2].astype(np.float64)
    cell = 0.024
    rh = cell * 0.866
    row = np.floor(t / rh)
    s2 = s + (row % 2) * cell * 0.5
    col = np.floor(s2 / cell)
    ls = s2 - (col + 0.5) * cell
    lt = t - (row + 0.5) * rh
    hs = _hash2(row, col, seed)
    ang = hs * math.tau
    ca, sa = np.cos(ang), np.sin(ang)
    u = ls * ca + lt * sa
    v = -ls * sa + lt * ca
    Rr = 0.0068
    w = np.clip(0.30 + 0.70 * (Rr - u) / (2 * Rr), 0.18, 1.0)
    vv = v - 0.55 * np.maximum(u, 0.0) ** 2 / Rr
    f = np.sqrt(u ** 2 + (vv / w) ** 2) - Rr
    pais = (hs < 0.62).astype(np.float32)
    field = np.ones(len(P), np.float32)
    hemband = np.zeros(len(P), np.float32)
    if hem is not None:
        d = P[:, 2] - hem(az)
        on = ((d > -0.004) & (np.abs(az) < a_max)).astype(np.float32)
        hemband = on * (d < 0.0135)
        field = 1.0 - hemband
    outline = gk.smooth(0.0011, 0.0004, np.abs(f)) * pais * field
    inner = gk.smooth(0.0008, 0.0003, np.abs(f + 0.0026)) * pais * field
    eye = gk.smooth(0.0013, 0.0008, np.hypot(u + 0.0015, vv)) * pais * field
    rr = np.hypot(ls, lt)
    ph = np.arctan2(lt, ls)
    petal = 0.0042 * (0.55 + 0.45 * np.abs(np.cos(2.5 * ph + hs * 6)))
    flower = gk.smooth(0.0004, -0.0002, rr - petal) * (1 - pais) * field
    fcentre = gk.smooth(0.0012, 0.0008, rr) * (1 - pais) * field
    corner = np.hypot(np.abs(ls) - cell * 0.5, np.abs(lt) - rh * 0.5)
    dots = gk.smooth(0.0011, 0.0007, corner) * field
    out = gk.mix(c, np.asarray(ink, np.float32), np.clip(outline + flower + dots, 0, 1))
    out = gk.mix(out, np.asarray(ink2, np.float32), np.clip(inner + fcentre + eye, 0, 1))
    if hem is not None:
        d = P[:, 2] - hem(az)
        line = gk.smooth(0.0010, 0.0004, np.abs(d - 0.0105))
        bd = np.hypot(((s / 0.0065) % 1.0 - 0.5) * 0.0065, d - 0.0050)
        bdots = gk.smooth(0.0017, 0.0011, bd)
        out = gk.mix(out, np.asarray(ink, np.float32), np.clip(line + bdots, 0, 1) * hemband)
    return out


def cos_bandana(refs, base_col, ink, ink2, seed):
    """A bandana folded into a triangle over the nose and mouth: stretched from the nose to the cheeks, hanging below
    the chin, its ends tied under the ears and knotted at the back of the head with the two tails hanging down."""
    tr = head_tree(refs)
    A = 1.62
    n_c, n_r = 31, 17
    z_top = lambda a: 1.668 - 0.036 * (abs(a) / A) ** 1.3
    z_bot = lambda a: 1.525 + 0.087 * (abs(a) / A) ** 1.15 + 0.0015 * math.sin(a * 5.0)
    cols = [-A + 2 * A * k / (n_c - 1) for k in range(n_c)]
    R = np.zeros((n_r, n_c))
    Z = np.zeros((n_r, n_c))
    for j, a in enumerate(cols):
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        prev = 0.08
        for i in range(n_r):
            z = z_top(a) + (z_bot(a) - z_top(a)) * i / (n_r - 1)
            o = Vector((HEAD_C.x, HEAD_C.y, z))
            hit = gk.hull_hit(tr, o + d * 0.4, -d, 0.6)
            r = (hit - o).length if hit is not None else prev
            prev = r
            R[i, j] = r + 0.0035
            Z[i, j] = z
        for i in range(1, n_r):
            R[i, j] = max(R[i, j], R[i - 1, j] - 0.45 * (Z[i - 1, j] - Z[i, j]))
    dirs = [Vector((math.sin(a), -math.cos(a), 0.0)) for a in cols]
    for i in range(n_r):
        orgs = [Vector((HEAD_C.x, HEAD_C.y, Z[i, j])) for j in range(n_c)]
        R[i] = envelope(R[i], orgs, dirs)
    for j, a in enumerate(cols):
        for i in range(n_r):
            w = min(1.0, max(0.0, (1.588 - Z[i, j]) / 0.05))
            R[i, j] += 0.0026 * (0.5 + 0.5 * math.sin(a * 11.0 + 0.7)) * w * (1 - (abs(a) / A) ** 2)
    rows = [[Vector((HEAD_C.x, HEAD_C.y, Z[i, j])) + dirs[j] * float(R[i, j]) for j in range(n_c)] for i in range(n_r)]
    panel = gk.grid("Panel", rows, False, "cloth")
    gk.face_out(panel, centre=HEAD_C)
    gk.solidify(panel, 0.0022)
    parts = [panel]
    roll = [p + horiz(p) * 0.0004 + Vector((0, 0, 0.0006)) for p in rows[0]]
    parts.append(gk.tube("Fold", roll, 0.0019, "cloth", ring=6, flat=0.8, up=lambda q: horiz(q)))
    for s in (-1.0, 1.0):
        pts, rad = [], []
        for k in range(13):
            f = k / 12
            a = s * (1.46 + (math.pi - 0.09 - 1.46) * f)
            z = 1.6205 + (1.6335 - 1.6205) * f
            d = Vector((math.sin(a), -math.cos(a), 0.0))
            o = Vector((HEAD_C.x, HEAD_C.y, z))
            p = scalp_point(tr, o + d * 0.3, -d, 0.0034, 0.009)
            pts.append(p if p is not None else o + d * 0.07)
            rad.append(0.0108 - 0.0024 * f)
        rr = ring_smooth([(p - Vector((HEAD_C.x, HEAD_C.y, p.z))).length for p in pts], 3, closed=False)
        pts = [Vector((HEAD_C.x, HEAD_C.y, p.z)) + horiz(p) * float(r) for p, r in zip(pts, rr)]
        parts.append(gk.tube("Tie", pts, rad, "cloth", ring=8, flat=0.22, up=lambda q: horiz(q)))
    ob_ = Vector((HEAD_C.x, HEAD_C.y, 1.6335))
    kp = scalp_point(tr, ob_ + Vector((0, 0.3, 0)), Vector((0, -1, 0)), 0.0034, 0.009)
    if kp is None:
        kp = ob_ + Vector((0, 0.07, 0))
    K = kp + Vector((0, 0.0072, 0.0))
    parts.append(blob("Knot", K, ((1, 0, 0), (0, 0, 1), (0, 1, 0)), (0.0150, 0.0112, 0.0085), "cloth", lump=0.12, seed=1.3))
    for (x0, x1, z1, wr) in ((-0.004, -0.021, 1.577, 0.0115), (0.005, 0.014, 1.588, 0.0105)):
        tp, tr_rad = [], []
        for k in range(6):
            f = k / 5
            x = x0 + (x1 - x0) * f
            z = K.z - 0.006 + (z1 - K.z + 0.006) * f
            p = scalp_point(tr, Vector((x, 0.3, z)), Vector((0, -1, 0)), 0.0042, 0.009)
            p = p if p is not None else Vector((x, 0.06, z))
            if k == 0:
                p = Vector((x, max(p.y, K.y - 0.002), z))
            tp.append(p)
            tr_rad.append(wr * (1.0 - 0.72 * f ** 1.4))
        parts.append(gk.tube("Tail", tp, tr_rad, "cloth", ring=8, flat=0.16, up=lambda q: Vector((0, 1, 0))))
    ob = gk.join(parts, "Bandana")
    gk.rigid(ob, {"head": 1.0})

    def cloth_extra(P, N, A_, B, U, c, rough, metal, h):
        c = bandana_print(P, c, ink, ink2, seed, hem=lambda aa: 1.525 + 0.087 * (np.minimum(np.abs(aa), A) / A) ** 1.15 + 0.0015 * np.sin(aa * 5.0), a_max=A)
        crease = gk.fbm(P * np.array((1.0, 1.0, 5.0), np.float32), 26.0, seed + 3, 3)
        h += 0.0007 * (crease - 0.5)
        c = c * (0.92 + 0.16 * crease)[:, None]
        return c, rough, metal, h
    spec = {"cloth": dict(kind="cloth", color=base_col, rough=0.88, wear=0.35, dirt=0.12, wrinkle=1.2, extra=cloth_extra)}
    return ob, spec, dict(size=1024, nrm_size=512)


@item("cos_bandana_red", "face", "Red Bandana", hides_hair=False)
def build_cos_bandana_red(arm, body, W, refs):
    return cos_bandana(refs, (0.42, 0.016, 0.018), (0.78, 0.76, 0.70), (0.015, 0.012, 0.012), 31)


@item("cos_bandana_black", "face", "Black Bandana", hides_hair=False)
def build_cos_bandana_black(arm, body, W, refs):
    return cos_bandana(refs, (0.030, 0.030, 0.034), (0.72, 0.71, 0.68), (0.30, 0.30, 0.30), 32)


# ---------------------------------------------------------------- surgical mask

@item("cos_surgical_mask", "face", "Surgical Mask", hides_hair=False)
def build_cos_surgical_mask(arm, body, W, refs):
    """A pleated light blue mask from the bridge of the nose to under the chin, pulled taut by elastic loops over the
    ears; the nose wire keeps its top edge on the nose."""
    trs = body_head_trees(refs)
    ntr = noear_tree(refs)
    A = 1.05
    n_c, n_r = 27, 58
    O = Vector((HEAD_C.x, HEAD_C.y, 1.640))
    th_top = lambda a: 0.31 - 0.13 * (abs(a) / A) ** 2
    th_bot = lambda a: -0.98 + 0.36 * (abs(a) / A) ** 2
    cols = [-A + 2 * A * k / (n_c - 1) for k in range(n_c)]
    R = np.zeros((n_r, n_c))
    D = [[None] * n_c for _ in range(n_r)]
    TH = np.zeros((n_r, n_c))
    for j, a in enumerate(cols):
        for i in range(n_r):
            th = th_top(a) + (th_bot(a) - th_top(a)) * i / (n_r - 1)
            d = Vector((math.sin(a) * math.cos(th), -math.cos(a) * math.cos(th), math.sin(th)))
            r = inside_out(trs, O, d, 0.3)
            R[i, j] = (r if r is not None else 0.09) + 0.0028
            D[i][j] = d
            TH[i, j] = th
    for j in range(n_c):
        R[:, j] = envelope(R[:, j], [O] * n_r, [D[i][j] for i in range(n_r)])
    for i in range(n_r):
        env = envelope(R[i], [O] * n_c, D[i])
        w = min(1.0, max(0.0, (i - 1) / 5.0))
        R[i] = R[i] + w * (np.asarray(env) - R[i])
    for i in range(n_r):
        for j in range(n_c):
            th = TH[i, j]
            off = 0.0
            for thf in (0.02, -0.20, -0.42):
                x = (th - thf) / 0.09
                if 0.0 < x <= 1.0:
                    off = max(off, 0.0019 * (1.0 - x) ** 0.7)
            edge = min(1.0, (1.0 - abs(cols[j]) / A) / 0.05)
            R[i, j] += off * edge
    rows = [[O + D[i][j] * float(R[i, j]) for j in range(n_c)] for i in range(n_r)]
    mask = gk.grid("Mask", rows, False, "mask")
    gk.face_out(mask, centre=O)
    gk.solidify(mask, 0.0010)
    parts = [mask]
    for s, je in ((1.0, n_c - 1), (-1.0, 0)):
        tc = rows[3][je] + (rows[3][je] - O).normalized() * 0.0008
        bc = rows[n_r - 4][je] + (rows[n_r - 4][je] - O).normalized() * 0.0008

        def side(y, z):
            p = scalp_point(ntr, Vector((0.4 * s, y, z)), Vector((-s, 0, 0)), 0.0017, 0.004)
            return p if p is not None else Vector((0.077 * s, y, z))
        ctrl = [tc, side(-0.058, 1.684), side(-0.041, 1.6995), side(-0.026, 1.7040), side(-0.012, 1.7040),
                side(0.000, 1.6955), side(0.0065, 1.6805), side(0.0065, 1.6625), side(0.0, 1.6460),
                side(-0.014, 1.6370), side(-0.034, 1.6280), side(-0.050, 1.6150), bc]
        pts = [Vector(p) for p in spline([p[:] for p in ctrl], 44, closed=False)]
        parts.append(gk.tube("Loop", pts, 0.0011, "loop", ring=6))
    ob = gk.join(parts, "SurgicalMask")
    gk.rigid(ob, {"head": 1.0})

    def mask_extra(P, N, A_, B, U, c, rough, metal, h):
        u, v = U[:, 0], U[:, 1]
        bind_s = gk.smooth(0.032, 0.026, np.minimum(u, 1.0 - u))
        bind_t = gk.smooth(0.030, 0.024, np.minimum(v, 1.0 - v))
        bind = np.maximum(bind_s, bind_t)
        c = gk.mix(c, c * 1.12 + 0.02, bind * 0.6)
        h += 0.00035 * bind
        dash_s = (np.sin(v * 520.0) > -0.3).astype(np.float32)
        dash_t = (np.sin(u * 700.0) > -0.3).astype(np.float32)
        st = np.maximum(gk.smooth(0.004, 0.0015, np.abs(np.minimum(u, 1.0 - u) - 0.022)) * dash_s,
                        gk.smooth(0.004, 0.0015, np.abs(np.minimum(v, 1.0 - v) - 0.016)) * dash_t)
        c = gk.mix(c, c * 0.82, st * 0.6)
        wire = gk.smooth(0.20, 0.12, np.abs(u - 0.5)) * gk.smooth(0.955, 0.975, v)
        h += 0.0004 * wire
        fib = gk.fbm(P, 900.0, 41, 2)
        h += 0.00006 * (fib - 0.5)
        c = c * (0.97 + 0.06 * fib)[:, None]
        return c, rough, metal, h
    spec = {"mask": dict(kind="cloth", color=(0.30, 0.52, 0.70), rough=0.92, wear=0.08, dirt=0.06, wrinkle=0.35,
                         extra=mask_extra),
            "loop": dict(kind="cloth", color=(0.78, 0.80, 0.82), rough=0.8, wear=0.05, dirt=0.05)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ---------------------------------------------------------------- glasses

AVIATOR = [(0.0100, 1.7000), (0.0250, 1.7025), (0.0450, 1.7045), (0.0590, 1.7035), (0.0645, 1.6975),
           (0.0650, 1.6850), (0.0615, 1.6720), (0.0540, 1.6615), (0.0430, 1.6545), (0.0320, 1.6525),
           (0.0230, 1.6560), (0.0180, 1.6620), (0.0135, 1.6710), (0.0100, 1.6820), (0.0090, 1.6920)]
RECT = [(0.0085, 1.6990), (0.0300, 1.7005), (0.0520, 1.7000), (0.0585, 1.6965), (0.0590, 1.6860), (0.0575, 1.6705),
        (0.0520, 1.6665), (0.0300, 1.6655), (0.0210, 1.6668), (0.0160, 1.6710), (0.0115, 1.6790), (0.0090, 1.6900)]


def frame_y(x, z, y0, wrap, tilt, z0):
    """The frame's surface: flat across the nose, wrapping back towards the temples, its foot tipped in a little."""
    return y0 + wrap * max(0.0, abs(x) - 0.020) ** 2 + tilt * (z0 - z)


def lens_rows(outline, s, y0, wrap, tilt, z0, bulge, rings=6, grow=0.0):
    pts = [(s * p[0], p[1]) for p in outline]
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    rows = []
    for k in range(rings + 1):
        t = k / rings
        row = []
        for (x, z) in pts:
            if k == rings and grow:
                dx, dz = x - cx, z - cz
                L = math.hypot(dx, dz) or 1.0
                x, z = x + dx / L * grow, z + dz / L * grow
            xx, zz = cx + (x - cx) * t, cz + (z - cz) * t
            row.append(Vector((xx, frame_y(xx, zz, y0, wrap, tilt, z0) - bulge * (1 - t * t), zz)))
        rows.append(row)
    return rows


def temple_path(ntr, s, hinge, z_ear, rad, clear=0.0024, max_hair=0.0055):
    """The arm of a pair of glasses: straight back from the hinge to over the root of the ear (never inside the head
    or the survivors' thin hair), then down behind the ear."""
    def side(y, z):
        p = scalp_point(ntr, Vector((0.4 * s, y, z)), Vector((-s, 0, 0)), clear + rad, max_hair + rad)
        return p if p is not None else Vector((0.078 * s, y, z))
    ear = side(-0.030, z_ear)
    ctrl = []
    for k in range(8):
        f = k / 7
        q = hinge.lerp(ear, f)
        hp = side(q.y, q.z)
        ctrl.append(Vector((s * max(abs(q.x), abs(hp.x)), q.y, q.z)))
    for (y, dz) in ((-0.016, 0.0005), (-0.004, -0.0035), (0.0040, -0.0140), (0.0085, -0.0270), (0.0095, -0.0400),
                    (0.0075, -0.0480)):
        ctrl.append(side(y, z_ear + dz))
    return [Vector(p) for p in spline([p[:] for p in ctrl], 30, closed=False)]


def split_len(pts, tail):
    L = [0.0]
    for a, b in zip(pts, pts[1:]):
        L.append(L[-1] + (b - a).length)
    cut = L[-1] - tail
    k = next(i for i, v in enumerate(L) if v >= cut)
    return pts[:k + 1], pts[max(k - 1, 0):]


@item("cos_sunglasses", "face", "Aviator Sunglasses", hides_hair=False)
def build_cos_sunglasses(arm, body, W, refs):
    """Aviators: dark teardrop lenses in thin gold wire rims, a double bridge, nose pads on little arms, wire temples
    over the ears with dark tips behind them."""
    ntr = noear_tree(refs)
    y0, wrap, tilt, z0 = -0.1495, 4.8, 0.12, 1.704
    outline = spline(AVIATOR, 44)
    parts = []
    for s in (1.0, -1.0):
        rows = lens_rows(outline, s, y0, wrap, tilt, z0, 0.0015, rings=4)
        lens = gk.grid("Lens", rows, True, "visor")
        merge(lens)
        gk.face_out(lens, outward=lambda c: Vector((0, -1, 0)))
        gk.solidify(lens, 0.0012, offset=0.0)
        parts.append(lens)
        parts.append(gk.tube("Rim", rows[-1], 0.0009, "metal", ring=6, closed=True, up=lambda q: Vector((0, -1, 0))))
        pad_c = Vector((s * 0.0099, -0.1405, 1.6768))
        pa = [Vector((s * 0.0098, frame_y(0.0098, 1.6850, y0, wrap, tilt, z0), 1.6850)),
              Vector((s * 0.0113, -0.1448, 1.6818)), Vector((s * 0.0106, -0.1418, 1.6786)), pad_c]
        parts.append(gk.tube("PadArm", pa, 0.00048, "metal", ring=5))
        n_in = Vector((-s * 0.8, 0.55, 0.0)).normalized()
        upv = Vector((0, 0.15, 1.0)).normalized()
        parts.append(blob("Pad", pad_c + n_in * 0.0006, (n_in.cross(upv), upv, n_in), (0.0032, 0.0052, 0.0011), "pad",
                          n_u=10, n_v=6))
        hx = 0.0652
        hy = frame_y(hx, 1.6985, y0, wrap, tilt, z0)
        parts.append(gk.box("Hinge", Vector((s * hx, hy + 0.0022, 1.6985)), (0.0030, 0.0050, 0.0042), "metal",
                            bevel_w=0.0006))
        path = temple_path(ntr, s, Vector((s * (hx + 0.0012), hy + 0.0045, 1.6990)), 1.7025, 0.0010)
        arm_pts, tip_pts = split_len(path, 0.034)
        parts.append(gk.tube("Temple", arm_pts, 0.0010, "metal", ring=6, flat=0.75, up=lambda q: Vector((s, 0, 0))))
        parts.append(gk.tube("Tip", tip_pts, [0.0012] + [0.0016] * (len(tip_pts) - 2) + [0.0013], "tips", ring=8,
                             flat=0.7, up=lambda q: Vector((s, 0, 0))))
    bar = spline([(-0.026, 1.7037), (-0.012, 1.7049), (0.0, 1.7052), (0.012, 1.7049), (0.026, 1.7037)], 13, closed=False)
    parts.append(gk.tube("BrowBar", [Vector((p[0], frame_y(p[0], p[1], y0, wrap, tilt, z0) - 0.0009, p[1])) for p in bar],
                         0.0010, "metal", ring=6))
    br = spline([(-0.0094, 1.6925), (-0.0050, 1.6950), (0.0, 1.6962), (0.0050, 1.6950), (0.0094, 1.6925)], 11, closed=False)
    parts.append(gk.tube("Bridge", [Vector((p[0], y0 - 0.0004, p[1])) for p in br], 0.0009, "metal", ring=6))
    ob = gk.join(parts, "Sunglasses")
    gk.rigid(ob, {"head": 1.0})
    spec = {"metal": dict(kind="metal", color=(0.70, 0.53, 0.26), rough=0.22, metal=1.0, rust=0.0),
            "tips": dict(kind="plastic", color=(0.020, 0.020, 0.022), rough=0.35, wear=0.2, dirt=0.1),
            "pad": dict(kind="plastic", color=(0.55, 0.55, 0.52), rough=0.3, wear=0.1, dirt=0.1),
            "visor": dict(color=(0.030, 0.045, 0.036), alpha=0.86)}
    return ob, spec, dict(size=512)


@item("cos_glasses", "face", "Glasses", hides_hair=False)
def build_cos_glasses(arm, body, W, refs):
    """Everyday glasses: clear lenses in dark acetate rims (soft rectangles, a heavier brow line, the inner corners
    cut away for the nose), a keyhole bridge, flat temples on small metal hinges."""
    ntr = noear_tree(refs)
    y0, wrap, tilt, z0 = -0.1490, 3.0, 0.10, 1.7035
    outline = spline(RECT, 48)
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cz = sum(p[1] for p in outline) / n
    parts = []
    for s in (1.0, -1.0):
        inner, mid, outer = [], [], []
        for k, (x, z) in enumerate(outline):
            xa, za = outline[k - 1]
            xb, zb = outline[(k + 1) % n]
            tx, tz = xb - xa, zb - za
            L = math.hypot(tx, tz) or 1.0
            nx, nz = tz / L, -tx / L
            if nx * (x - cx) + nz * (z - cz) < 0:
                nx, nz = -nx, -nz
            wdt = 0.0034 + 0.0013 * max(0.0, min(1.0, (z - 1.693) / 0.006))
            if x < 0.0215 and z < 1.684:
                wdt = 0.0029
            for f, lst in ((0.0, inner), (0.5, mid), (1.0, outer)):
                px, pz = s * (x + nx * wdt * f), z + nz * wdt * f
                lst.append(Vector((px, frame_y(px, pz, y0, wrap, tilt, z0), pz)))
        rim = gk.grid("Rim", [inner, mid, outer], True, "frame")
        gk.face_out(rim, outward=lambda c: Vector((0, -1, 0)))
        gk.solidify(rim, 0.0040, offset=0.0)
        parts.append(rim)
        rows = lens_rows(outline, s, y0, wrap, tilt, z0, 0.0008, rings=4, grow=0.0006)
        lens = gk.grid("Lens", rows, True, "visor")
        merge(lens)
        gk.face_out(lens, outward=lambda c: Vector((0, -1, 0)))
        gk.solidify(lens, 0.0014, offset=0.0)
        parts.append(lens)
        ex = 0.0612
        ey = frame_y(ex, 1.697, y0, wrap, tilt, z0)
        parts.append(gk.box("EndPiece", Vector((s * ex, ey + 0.0040, 1.6970)), (0.0036, 0.0085, 0.0062), "frame",
                            bevel_w=0.0009))
        parts.append(gk.cylinder("Hinge", Vector((s * (ex + 0.0010), ey + 0.0083, 1.6970)), (0, 0, 1), 0.0011, 0.0058,
                                 "metal", seg=8))
        path = temple_path(ntr, s, Vector((s * (ex + 0.0014), ey + 0.0088, 1.6970)), 1.7005, 0.0016)
        rad = [0.0022 - 0.0005 * k / (len(path) - 1) for k in range(len(path))]
        parts.append(gk.tube("Temple", path, rad, "frame", ring=8, flat=0.48, up=lambda q: Vector((s, 0, 0))))
    xs = [-0.0108 + 0.0216 * k / 10 for k in range(11)]
    top = [Vector((x, frame_y(x, 1.7006, y0, wrap, tilt, z0), 1.7006 + 0.0004 * (1 - (x / 0.0108) ** 2))) for x in xs]
    bot = [Vector((x, frame_y(x, 1.6940, y0, wrap, tilt, z0), 1.6940 + 0.0024 * (1 - (x / 0.0108) ** 2))) for x in xs]
    bridge = gk.grid("Bridge", [top, bot], False, "frame")
    gk.face_out(bridge, outward=lambda c: Vector((0, -1, 0)))
    gk.solidify(bridge, 0.0040, offset=0.0)
    parts.append(bridge)
    ob = gk.join(parts, "Glasses")
    gk.rigid(ob, {"head": 1.0})

    def frame_extra(P, N, A_, B, U, c, rough, metal, h):
        tort = gk.fbm(P * np.array((1.0, 1.0, 3.0), np.float32), 160.0, 61, 3)
        c = gk.mix(c, np.array((0.060, 0.032, 0.014), np.float32), gk.smooth(0.55, 0.75, tort) * 0.55)
        return c, rough, metal, h
    spec = {"frame": dict(kind="plastic", color=(0.016, 0.014, 0.013), rough=0.22, wear=0.15, dirt=0.05,
                          extra=frame_extra),
            "metal": dict(kind="metal", color=(0.62, 0.62, 0.60), rough=0.25, metal=1.0, rust=0.0),
            "visor": dict(color=(0.86, 0.90, 0.92), alpha=0.10)}
    return ob, spec, dict(size=512)


# ---------------------------------------------------------------- balaclava

@item("cos_balaclava", "face", "Balaclava", hides_hair=True)
def build_cos_balaclava(arm, body, W, refs):
    """A black knit balaclava with one eye slot: over the whole head (ears and nose stretched over, not shrink-wrapped),
    down the neck under every collar; ribbed at the neck, a rolled edge round the slot. The face part moves with the
    head, the neck part with the neck."""
    tr = head_tree(refs)
    n_a = 56
    azs = [k / n_a * math.tau - math.pi for k in range(n_a)]
    n_p = 26
    phis = [0.02 + (1.80 - 0.02) * i / (n_p - 1) for i in range(n_p)]
    da, dp = math.tau / n_a, phis[1] - phis[0]
    clear = 0.0028
    # Every head's outermost point over each vertex's own patch (not just under the vertex): the flat faces between
    # the vertices then clear a nose tip or an ear's rim that falls between two of them.
    S = np.zeros((n_p, n_a))
    for i, phi in enumerate(phis):
        for j, a in enumerate(azs):
            best = 0.0
            for ka in (-0.5, 0.0, 0.5):
                for kp in (-0.5, 0.0, 0.5):
                    best = max(best, head_radius(tr, a + ka * da, max(phi + kp * dp, 0.02)))
            S[i, j] = best + clear
    S[0] = S[0].max()
    # The neck: below the jaw the rays start inside the collars and hoods (8.8 cm from the neck's axis), so the knit
    # goes under them.
    zb = lambda a: 1.522 - 0.007 * math.cos(a) + 0.024 * math.sin(a) ** 2
    n_k = 7
    NR = np.zeros((n_k, n_a))
    NZ = np.zeros((n_k, n_a))
    for j, a in enumerate(azs):
        z_last = (HEAD_C + head_dir(a, phis[-1]) * float(S[-1, j])).z
        for k in range(n_k):
            z = z_last + (zb(a) - z_last) * (k + 1) / n_k
            start = 0.25 if z >= 1.555 else 0.088
            best = 0.0
            for ka in (-0.5, 0.0, 0.5):
                dd = Vector((math.sin(a + ka * da), -math.cos(a + ka * da), 0.0))
                for dz in (-0.004, 0.0, 0.004):
                    o = Vector((0.0, -0.012, z + dz))
                    hit = gk.hull_hit(tr, o + dd * start, -dd, start)
                    if hit is not None:
                        best = max(best, (hit - o).length)
            NR[k, j] = (best if best > 0.0 else 0.055) + clear
            NZ[k, j] = z
    pts_o, pts_d = [], []
    for i, phi in enumerate(phis):
        pts_o.append([HEAD_C.copy() for _ in azs])
        pts_d.append([head_dir(a, max(phi, 0.0)) for a in azs])
    for k in range(n_k):
        pts_o.append([Vector((0.0, -0.012, NZ[k, j])) for j in range(n_a)])
        pts_d.append([Vector((math.sin(a), -math.cos(a), 0.0)) for a in azs])
    RR = np.vstack([S, NR])
    n_rows = n_p + n_k
    # Stretched knit: no hollow is followed (behind the ears, under the chin, round the nose), down and around.
    for _ in range(2):
        for j in range(n_a):
            RR[:, j] = envelope(RR[:, j], [pts_o[i][j] for i in range(n_rows)], [pts_d[i][j] for i in range(n_rows)])
        for i in range(1, n_rows):
            idx = list(range(n_a - 3, n_a)) + list(range(n_a)) + list(range(3))
            env = envelope([RR[i, j] for j in idx], [pts_o[i][j] for j in idx], [pts_d[i][j] for j in idx])
            RR[i] = np.asarray(env[3:3 + n_a])
    req = RR.copy()
    for _ in range(3):
        avg = RR.copy()
        avg[1:-1] = (RR[:-2] + RR[2:] + np.roll(RR[1:-1], 1, 1) + np.roll(RR[1:-1], -1, 1)) / 4
        RR = np.maximum(req, avg)
    rows = [[pts_o[i][j] + pts_d[i][j] * float(RR[i, j]) for j in range(n_a)] for i in range(n_rows)]
    rows = cap_ring(rows)
    PC, AW, PH = 1.40, 0.70, 0.215

    def sval(a, phi):
        return abs(a / AW) ** 3 + abs((phi - PC) / PH) ** 3

    def r_at(a, phi):
        fi = (phi - phis[0]) / (phis[1] - phis[0])
        fj = (a - azs[0]) / (azs[1] - azs[0])
        i_ = min(max(int(math.floor(fi)), 0), n_p - 2)
        j_ = int(math.floor(fj))
        ti, tj = fi - i_, fj - j_
        j0, j1 = j_ % n_a, (j_ + 1) % n_a
        return float((1 - ti) * ((1 - tj) * RR[i_, j0] + tj * RR[i_, j1]) + ti * ((1 - tj) * RR[i_ + 1, j0] + tj * RR[i_ + 1, j1]))
    ob = gk.grid("Balaclava", rows, True, "knit")
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    def param(vi):
        i, j = divmod(vi, n_a)
        return azs[j], (phis[i] if i < n_p else 9.0)
    kill = []
    for f in bm.faces:
        ps = [param(v.index) for v in f.verts]
        a_c = sum(p[0] for p in ps) / len(ps)
        p_c = sum(p[1] for p in ps) / len(ps)
        if max(abs(p[0]) for p in ps) < 2.0 and sval(a_c, p_c) < 1.0:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
    bm.verts.ensure_lookup_table()
    hole = [v for v in bm.verts if v.is_boundary and v.link_faces and param(v.index)[1] < 5.0 and v.index >= n_a]
    for v in hole:
        a, phi = param(v.index)
        val = sval(a, phi)
        lam = val ** (-1.0 / 3.0) if val > 1e-6 else 1.0
        a2, p2 = a * lam, PC + (phi - PC) * lam
        v.co = HEAD_C + head_dir(a2, p2) * r_at(a2, p2)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.0012)
    bm.verts.index_update()
    bm.verts.ensure_lookup_table()
    edges = [e for e in bm.edges if e.is_boundary and all(abs((v.co - HEAD_C).normalized().z) < 0.6 and
                                                          (v.co.z > 1.60) for v in e.verts)]
    loop = []
    if edges:
        adj = {}
        for e in edges:
            a_, b_ = e.verts
            adj.setdefault(a_.index, []).append(b_.index)
            adj.setdefault(b_.index, []).append(a_.index)
        start = edges[0].verts[0].index
        prev, cur = None, start
        while True:
            loop.append(bm.verts[cur].co.copy())
            nxt = [q for q in adj.get(cur, []) if q != prev]
            if not nxt or nxt[0] == start:
                break
            prev, cur = cur, nxt[0]
            if len(loop) > 400:
                break
    bm.to_mesh(me)
    bm.free()
    gk.face_out(ob, axis=((0.0, -0.012, 1.40), (HEAD_C.x, HEAD_C.y, HEAD_C.z)))
    gk.solidify(ob, 0.0024)
    parts = [ob]
    if len(loop) > 8:
        rim_pts = [p + (p - HEAD_C).normalized() * 0.0006 for p in loop]
        parts.append(gk.tube("EyeRim", rim_pts, 0.0028, "rim", ring=8, closed=True, flat=0.75,
                             up=lambda q: (q - HEAD_C).normalized()))
    ob = gk.join(parts, "Balaclava")
    gk.weights_from(ob, body, ("head", "neck", "chest"), "head")
    blend_to_bone(ob, "head", 1.565, 1.605)

    def knit_extra(P, N, A_, B, U, c, rough, metal, h):
        az = az_np(P)
        col = np.sin(az * 240.0)
        row = np.sin(P[:, 2] * 2600.0 + 2.2 * np.abs(np.sin(az * 120.0)))
        h += 0.00020 * col + 0.00016 * row
        c = c * (0.92 + 0.05 * col + 0.04 * row)[:, None]
        neck = gk.smooth(1.585, 1.565, P[:, 2])
        rib = np.sin(az * 110.0)
        h += 0.0006 * rib * neck
        c = gk.mix(c, c * 0.65, gk.smooth(-0.1, -0.8, rib) * neck * 0.5)
        lint = gk.smooth(0.74, 0.82, gk.fbm(P, 500.0, 71, 2))
        c = gk.mix(c, np.array((0.09, 0.09, 0.095), np.float32), lint * 0.25)
        return c, rough, metal, h

    def rim_extra(P, N, A_, B, U, c, rough, metal, h):
        rib = np.sin(U[:, 0] * math.tau * 160.0)
        h += 0.0004 * rib
        c = gk.mix(c, c * 0.7, gk.smooth(-0.1, -0.8, rib) * 0.4)
        return c, rough, metal, h
    spec = {"knit": dict(kind="knit", color=(0.020, 0.020, 0.023), rough=0.95, wear=0.25, dirt=0.12, extra=knit_extra),
            "rim": dict(kind="knit", color=(0.018, 0.018, 0.020), rough=0.95, wear=0.2, dirt=0.1, extra=rim_extra)}
    return ob, spec, dict(size=1024, nrm_size=512)


# ---------------------------------------------------------------- cosmetics previews and icons

COMBOS = [("cos_cap_red", "cos_sunglasses"), ("cos_beanie_olive", "cos_bandana_red"),
          ("cos_cap_navy", "cos_surgical_mask"), ("cos_hardhat_white", "cos_glasses"),
          ("cos_bucket_hat_camo", "cos_bandana_black"), ("cos_beanie_grey", "cos_balaclava"),
          ("cos_headlamp", "cos_bandana_black"), ("cos_bucket_hat", "cos_sunglasses"),
          ("cos_cap_olive", "cos_balaclava"), ("helmet_tactical", "cos_glasses")]


def hides(gid):
    it = ITEMS.get(gid)
    return bool(it and it.get("hides_hair"))


def dark_hair(meshes, col=(0.030, 0.024, 0.020)):
    """The game tints the hair (hair_color); the bare import shows it light grey. Black-brown for the sheets."""
    for m in meshes:
        if "hair" not in m.name.lower():
            continue
        for slot in m.material_slots:
            mat = slot.material
            if mat is None or not mat.use_nodes:
                continue
            for nd in mat.node_tree.nodes:
                inp = nd.inputs.get("Base Color") if hasattr(nd, "inputs") else None
                if inp is None:
                    continue
                for ln in list(inp.links):
                    mat.node_tree.links.remove(ln)
                inp.default_value = (*col, 1.0)


def _scene_with(people, gids, gap=4.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    load_clips()
    rigs = []
    bald = any(hides(g) for g in gids)
    for k, who in enumerate(people):
        arm, meshes = load_survivor(who, x_off=k * gap)
        dark_hair(meshes)
        if bald:
            for m in meshes:
                if "Hair" in m.name:
                    m.hide_render = True
        for g in gids:
            if os.path.exists(os.path.join(gk.OUT_DIR, "gear_%s.glb" % g)):
                wear(g, arm)
        rigs.append(arm)
    return rigs


def combos(sets=COMBOS, people=("alex", "louie")):
    """Head and face pieces worn together: front and three-quarter on two survivors, one row per pair."""
    tdir = os.path.join(COS_WORK, "tiles")
    os.makedirs(tdir, exist_ok=True)
    tiles = []
    for pair in sets:
        rigs = _scene_with(people, pair)
        cam = studio((360, 420))
        for a in rigs:
            bh.set_action(a, bpy.data.actions["idle"])
        bpy.context.scene.frame_set(12)
        for who, arm in zip(people, rigs):
            hips = arm.matrix_world @ arm.pose.bones["hips"].head
            for kind in ("front", "q"):
                eye, look, lens = view_points("face", hips, kind)
                p = os.path.join(tdir, "combo_%s_%s_%s.png" % ("-".join(pair), who, kind))
                shoot(cam, p, eye, look, lens)
                tiles.append((p, kind))
    sheet(tiles, 4, os.path.join(COS_WORK, "combos.png"))


def fits(gids, people=tuple(gk.SURVIVORS)):
    """Each face piece on all five survivors (front and side), their own hair on."""
    tdir = os.path.join(COS_WORK, "tiles")
    os.makedirs(tdir, exist_ok=True)
    for gid in gids:
        if not os.path.exists(os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid)):
            continue
        rigs = _scene_with(people, [gid])
        cam = studio((300, 380))
        for a in rigs:
            bh.set_action(a, bpy.data.actions["idle"])
        bpy.context.scene.frame_set(12)
        tiles = []
        for kind in ("front", "side"):
            for who, arm in zip(people, rigs):
                hips = arm.matrix_world @ arm.pose.bones["hips"].head
                eye, look, lens = view_points("face", hips, kind)
                p = os.path.join(tdir, "fit_%s_%s_%s.png" % (gid, who, kind))
                shoot(cam, p, eye, look, lens)
                tiles.append((p, kind))
        sheet(tiles, len(people), os.path.join(COS_WORK, gid + "_fit.png"))


def icons(gids, out_dir=None):
    """256 px item pictures, see-through, from the front three-quarter (the look bake_item_icons.gd gives the 0.78
    gear: an orthographic camera fitted to the piece, a warm key, a cool rim, a soft fill, filmic)."""
    dst = out_dir or gk.ICON_DIR
    os.makedirs(dst, exist_ok=True)
    for gid in gids:
        path = os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid)
        if not os.path.exists(path):
            continue
        if out_dir is None and not is_cos(gid):
            print("ICON SKIP", gid, "(0.78 piece: bake_item_icons.gd)")
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        obs = gk._import(path)
        for o in obs:
            if o.type == "ARMATURE":
                o.data.pose_position = "REST"
        meshes = []
        for o in obs:
            if o.type == "MESH" and not o.name.startswith("gear_"):
                bpy.data.objects.remove(o)
            elif o.type == "MESH":
                meshes.append(o)
        sc = bpy.context.scene
        for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
            try:
                sc.render.engine = eng
                break
            except TypeError:
                continue
        sc.render.resolution_x = sc.render.resolution_y = 256
        sc.render.film_transparent = True
        sc.render.image_settings.file_format = "PNG"
        sc.render.image_settings.color_mode = "RGBA"
        for vt in ("Filmic", "AgX"):
            try:
                sc.view_settings.view_transform = vt
                break
            except TypeError:
                continue
        world = bpy.data.worlds.new("w")
        sc.world = world
        bg = world.node_tree.nodes["Background"]
        bg.inputs[0].default_value = (0.20, 0.205, 0.225, 1)
        bg.inputs[1].default_value = 1.0
        for name, frm, energy, col in (("key", (0.37, -0.696, 0.616), 3.4, (1.0, 0.93, 0.84)),
                                       ("rim", (-0.325, 0.894, 0.309), 4.2, (0.6, 0.72, 1.0)),
                                       ("fill", (-0.62, -0.68, 0.40), 1.0, (0.9, 0.88, 0.95))):
            l = bpy.data.lights.new(name, "SUN")
            l.energy = energy
            l.color = col
            l.angle = math.radians(6)
            o = bpy.data.objects.new(name, l)
            o.rotation_euler = Vector(frm).normalized().to_track_quat("Z", "Y").to_euler()
            sc.collection.objects.link(o)
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()
        pts = []
        for m in meshes:
            eo = m.evaluated_get(deps)
            me = eo.to_mesh()
            mw = m.matrix_world
            pts += [mw @ v.co for v in me.vertices]
            eo.to_mesh_clear()
        D = Vector((0.55, -1.0, 0.32)).normalized()
        q = (-D).to_track_quat("-Z", "Y")
        right, up = q @ Vector((1, 0, 0)), q @ Vector((0, 1, 0))
        xs = [p.dot(right) for p in pts]
        ys = [p.dot(up) for p in pts]
        ds = [p.dot(D) for p in pts]
        cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.12
        cam.data.clip_start, cam.data.clip_end = 0.01, 20.0
        cam.rotation_euler = q.to_euler()
        cam.location = right * cx + up * cy + D * (max(ds) + 2.0)
        sc.render.filepath = os.path.join(dst, gid + ".png")
        bpy.ops.render.render(write_still=True)
        print("ICON", sc.render.filepath)



def refs_for(gid):
    slot = ITEMS[gid]["slot"]
    if slot == "lower" and gid in LOWER_PANTS:
        return gk.body_refs(coat=False)
    if slot == "feet":
        return gk.body_refs(coat=False) + gk.gear_refs(LOWER_PANTS)
    if gid == "legguard_riot":
        return gk.body_refs(coat=False) + gk.gear_refs(FEET)
    if slot == "body":
        return gk.body_refs(coat=True) + gk.gear_refs(LOWER)
    if slot == "shoulder":
        return gk.body_refs(coat=True) + gk.gear_refs(BODY)
    if slot == "back":
        return gk.body_refs(coat=True) + gk.gear_refs(BODY + SHOULDER)
    return gk.body_refs(coat=True)


def build_one(gid, do_export=True):
    tex0 = gk.TEX
    if is_cos(gid):
        gk.TEX = COS_TEX
    try:
        return _build_one(gid, do_export)
    finally:
        gk.TEX = tex0


def _build_one(gid, do_export=True):
    it = ITEMS[gid]
    print("=== BUILD", gid)
    arm, body = gk.load_base(("idle",))
    W = gk.body_weights(body)
    refs = refs_for(gid)
    if it["slot"] == "feet":
        # 0.78: footwear is shaped on the bare leg, not round every outfit's shoes and trouser hems (that made wide
        # buckets); the game hides what is inside a boot instead (gear_dress.gd, `covers_below`).
        refs = [("base", *gk.mesh_arrays(body)[:2])]
    ob, spec, opts = it["build"](arm, body, W, refs)
    body_tree = gk.tree(*gk.mesh_arrays(body)[:2])
    gk.bake_and_material(ob, gid, spec, size=opts.get("size", 512), nrm_size=opts.get("nrm_size"),
                         ao_trees=[body_tree], nrm_strength=opts.get("nrm_strength", 1.0))
    tris = gk.finish(arm, ob, gid)
    if is_cos(gid):
        save_cos_ref(gid, ob)
    else:
        gk.save_gear_ref(gid, ob)
    bpy.data.objects.remove(body)
    info = dict(id=gid, slot=it["slot"], name=it["name"], bones=gk.bones_of(ob), tris=tris,
                file="res://assets/characters/gear/gear_%s.glb" % gid)
    if it["slot"] == "head":
        info["hides_hair"] = True
    if is_cos(gid):
        info["hides_hair"] = bool(it["hides_hair"])
    if gid in BOOT_TOP:
        info["covers_below"] = BOOT_TOP[gid]
    if do_export:
        path = gk.export(arm, gid)
        info["bytes"] = os.path.getsize(path)
    print("ITEM", json.dumps(info))
    os.makedirs(cache_of(gid), exist_ok=True)
    with open(os.path.join(cache_of(gid), "info_%s.json" % gid), "w") as f:
        json.dump(info, f)
    return info


## How high each boot's collar stands (m above the ground): what is under it on the leg is hidden in the game.
BOOT_TOP = {"boots_combat": 0.245, "boots_work": 0.195, "sneakers_high": 0.15, "boots_rubber": 0.40}
ORDER = LOWER_PANTS + FEET + ["legguard_riot"] + BODY + SHOULDER + HEAD + ["backpack"]


def write_json(built):
    """0.89: gear.json keeps every entry it has; the pieces built now replace theirs in place or are added at the end."""
    path = os.path.join(gk.OUT_DIR, "gear.json")
    out = []
    if os.path.exists(path):
        with open(path) as f:
            out = json.load(f)
    if not isinstance(out, list):
        out = []
    at = {e.get("id"): k for k, e in enumerate(out) if isinstance(e, dict)}
    for gid in built:
        p = os.path.join(cache_of(gid), "info_%s.json" % gid)
        if not os.path.exists(p):
            continue
        d = json.load(open(p))
        e = {"id": d["id"], "slot": d["slot"], "name": d["name"]}
        if "hides_hair" in d:
            e["hides_hair"] = bool(d["hides_hair"])
        elif d["slot"] == "head":
            e["hides_hair"] = True
        if "covers_below" in d:
            e["covers_below"] = d["covers_below"]
        e.update(bones=d["bones"], tris=d["tris"], file=d["file"])
        if gid in at:
            out[at[gid]] = e
        else:
            at[gid] = len(out)
            out.append(e)
    with open(path, "w") as f:
        json.dump(out, f, indent=1)
    print("WROTE", path, len(out))


# ================================================================ previews

SURV_DIR = os.path.join(gk.GAME, "assets", "characters", "survivors")
ANIMS = os.path.join(gk.GAME, "assets", "characters", "zombies", "zombie_anims.glb")


def load_clips():
    obs = gk._import(ANIMS)
    for a in bpy.data.actions:
        a.use_fake_user = True
    for o in obs:
        bpy.data.objects.remove(o)


def load_survivor(key, x_off=0.0):
    sub = "outfits" if key.startswith("outfit_") else ""
    obs = gk._import(os.path.join(SURV_DIR, sub, key + ".glb"))
    arm = [o for o in obs if o.type == "ARMATURE"][0]
    keep = []
    for o in obs:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
        elif o.type == "MESH":
            keep.append(o)
    arm.location.x = x_off
    return arm, keep


def wear(gid, arm):
    obs = gk._import(os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid))
    meshes = [o for o in obs if o.type == "MESH"]
    for m in meshes:
        m.parent = arm
        m.matrix_parent_inverse = Matrix.Identity(4)
        m.matrix_basis = Matrix.Identity(4)
        for mod in m.modifiers:
            if mod.type == "ARMATURE":
                mod.object = arm
    for o in obs:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    return meshes


def pick_run_frame(arm):
    act = bpy.data.actions["run"]
    bh.set_action(arm, act)
    best, bf = -1, int(act.frame_range[0])
    for f in range(int(act.frame_range[0]), int(act.frame_range[1]) + 1):
        bpy.context.scene.frame_set(f)
        a = arm.pose.bones["foot.L"].head
        b = arm.pose.bones["foot.R"].head
        d = (arm.matrix_world @ a - arm.matrix_world @ b).length
        if d > best:
            best, bf = d, f
    return bf


VIEWS = {
    "head": ((0.0, -0.02, 1.68), 0.95, 0.20, 70),
    "body": ((0.0, 0.0, 1.18), 2.6, 0.25, 50),
    "shoulder": ((0.0, 0.0, 1.36), 1.9, 0.30, 50),
    "lower": ((0.0, 0.0, 0.55), 2.5, 0.10, 50),
    "feet": ((0.0, -0.06, 0.20), 1.25, 0.25, 50),
    "back": ((0.0, 0.04, 1.20), 2.6, 0.30, 50),
    "face": ((0.0, -0.03, 1.665), 0.62, 0.04, 85),
}


def studio(res):
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("w")
    sc.world = world
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.30, 0.31, 0.34, 1)
    bg.inputs[1].default_value = 0.7
    for name, rot, energy in (("key", (50, 0, 35), 3.0), ("fill", (60, 0, -60), 1.2), ("rim", (60, 0, 170), 2.4)):
        l = bpy.data.lights.new(name, "SUN")
        l.energy = energy
        l.angle = math.radians(8)
        o = bpy.data.objects.new(name, l)
        o.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(o)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, path, eye, look, lens):
    cam.data.lens = lens
    cam.location = eye
    d = (Vector(look) - Vector(eye)).normalized()
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def view_points(slot, centre, kind):
    look, dist, lift, lens = VIEWS[slot]
    look = Vector(look) + Vector((centre.x, centre.y, 0))
    if kind == "front":
        eye = look + Vector((0, -dist, lift))
    elif kind == "q":
        eye = look + Vector((-0.64 * dist, -0.77 * dist, lift))
    elif kind == "rq":
        eye = look + Vector((0.64 * dist, 0.77 * dist, lift))
    else:
        eye = look + Vector((dist, 0, lift))
    return eye, look, lens


def sheet(tiles, cols, out):
    """Pastes rendered tiles (list of (path, label)) into one image with Blender's image API."""
    imgs = []
    for p, label in tiles:
        im = bpy.data.images.load(p)
        w, h = im.size
        px = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
        imgs.append(px)
        bpy.data.images.remove(im)
    h, w = imgs[0].shape[:2]
    rows = (len(imgs) + cols - 1) // cols
    canvas = np.zeros((rows * h, cols * w, 4), np.float32)
    canvas[..., 3] = 1
    for k, px in enumerate(imgs):
        r, c = k // cols, k % cols
        canvas[(rows - 1 - r) * h:(rows - r) * h, c * w:(c + 1) * w] = px
    img = bpy.data.images.new("sheet", cols * w, rows * h)
    img.pixels.foreach_set(canvas.ravel())
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    print("SHEET", out)


def preview(gids, people=("alex", "aljay")):
    for gid in gids:
        if not os.path.exists(os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid)):
            continue
        work = work_of(gid)
        tdir = os.path.join(work, "tiles")
        os.makedirs(tdir, exist_ok=True)
        slot = ITEMS[gid]["slot"]
        bpy.ops.wm.read_factory_settings(use_empty=True)
        load_clips()
        rigs = []
        for k, who in enumerate(people):
            arm, meshes = load_survivor(who, x_off=k * 4.0)
            if is_cos(gid):
                dark_hair(meshes)
            if hides(gid):
                for m in meshes:
                    if "Hair" in m.name:
                        m.hide_render = True
            wear(gid, arm)
            rigs.append(arm)
        cam = studio((400, 520))
        rf = pick_run_frame(rigs[0])
        tiles = []
        for who, arm in zip(people, rigs):
            for pose, frame in (("idle", 12), ("run", rf)):
                for a in rigs:
                    bh.set_action(a, bpy.data.actions[pose])
                bpy.context.scene.frame_set(frame)
                hips = arm.matrix_world @ arm.pose.bones["hips"].head
                for kind in (("front", "rq") if slot == "back" else ("front", "q")):
                    eye, look, lens = view_points(slot, hips, kind)
                    p = os.path.join(tdir, "%s_%s_%s_%s.png" % (gid, who, pose, kind))
                    shoot(cam, p, eye, look, lens)
                    tiles.append((p, "%s %s %s" % (who, pose, kind)))
        sheet(tiles, 4, os.path.join(work, gid + ".png"))


# ================================================================ poke-through check

CHECK_BODIES = ["alex", "aljay", "louie", "anthony", "clyde", "outfit_tactical", "outfit_athlete", "outfit_doctor"]
CHECK_CLIPS = ["idle", "walk", "run", "crouch_walk", "launch", "hit_front", "hit_back", "hit_heavy", "stagger_small"]


def _posed(ob):
    co, tri, _, _ = gk.mesh_arrays(ob, world=False, evaluated=True)
    return co, tri


def _outer_mask(co, tri):
    c = co[tri].mean(axis=1)
    return (gk.tri_normals(co, tri) * gk.outward_dirs(c)).sum(1) > 0.05


def _bary(p, a, b, c):
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
    d20, d21 = v2 @ v0, v2 @ v1
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-14:
        return np.array((1.0, 0.0, 0.0))
    v = (d11 * d20 - d01 * d21) / den
    w = (d00 * d21 - d01 * d20) / den
    return np.array((1.0 - v - w, v, w))


def covered_set(under_co, gear_co, gear_tri, gear_bd, reach=0.07, under_nrm=None):
    """Vertices of the layer underneath that the piece covers in the rest pose (inside it, not by an open edge), each
    with the triangle over it and where on that triangle (so a pose is judged against the same patch)."""
    tr = gk.tree(gear_co, gear_tri)
    nrm = gk.tri_normals(gear_co, gear_tri)
    out = []
    for i, p in enumerate(under_co):
        hit = tr.find_nearest(Vector(p), reach)
        if hit[0] is None:
            continue
        f = hit[2]
        if gear_bd[gear_tri[f]].min() < 0.02:
            continue
        if under_nrm is not None and float(nrm[f] @ under_nrm[i]) < 0.5:
            continue
        if (Vector(p) - hit[0]).dot(Vector(nrm[f])) < 0.0:
            t = gear_tri[f]
            out.append((i, f, _bary(np.array(hit[0][:]), gear_co[t[0]], gear_co[t[1]], gear_co[t[2]])))
    return out


def poke(under_co, cov, gear_co, gear_tri, gear_bd, tol=0.003, where=None):
    nrm = gk.tri_normals(gear_co, gear_tri)
    n, worst = 0, 0.0
    for i, f, w in cov:
        t = gear_tri[f]
        q = w[0] * gear_co[t[0]] + w[1] * gear_co[t[1]] + w[2] * gear_co[t[2]]
        d = float((under_co[i] - q) @ nrm[f])
        if d > tol:
            n += 1
            worst = max(worst, d)
            if where is not None:
                where.append((d, i))
    return n, worst


def check(gids, bodies=CHECK_BODIES, clips=CHECK_CLIPS):
    results = {}
    for who in bodies:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        load_clips()
        arm, meshes = load_survivor(who)
        body = [m for m in meshes if m.name.startswith("Zombie")][0]
        gear = {}
        for gid in gids:
            if not os.path.exists(os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid)):
                continue
            ms = wear(gid, arm)
            g = ms[0]
            co, tri = _posed(g)
            mask = _outer_mask(co, tri)
            bd = gk.boundary_distance(g)
            gear[gid] = (g, tri[mask], bd)
        bh.set_action(arm, None)
        bpy.context.scene.frame_set(0)
        bco, _ = _posed(body)
        rest_co = bco.copy()
        bn, _ = gk.vert_normals(body, fix_rim=False)
        cov = {}
        for gid, (g, tri, bd) in gear.items():
            gco, _ = _posed(g)
            cov[gid] = covered_set(bco, gco, tri, bd, under_nrm=bn)
        for clip in clips:
            act = bpy.data.actions.get(clip)
            if act is None:
                continue
            bh.set_action(arm, act)
            f0, f1 = act.frame_range
            for frac in (0.15, 0.4, 0.65, 0.9):
                fr = int(round(f0 + (f1 - f0) * frac))
                bpy.context.scene.frame_set(fr)
                bco, _ = _posed(body)
                for gid, (g, tri, bd) in gear.items():
                    gco, _ = _posed(g)
                    wh = []
                    n, worst = poke(bco, cov[gid], gco, tri, bd, where=wh)
                    r = results.setdefault(gid, {}).setdefault(who, [0, 0.0, ""])
                    if n > r[0]:
                        r[0], r[2] = n, "%s@%d" % (clip, fr)
                    if worst > r[1]:
                        r[1] = worst
                        wh.sort(reverse=True)
                        print("WORST", gid, who, clip, fr, ["%.0fmm@%s" % (d * 1000, np.round(rest_co[i], 2).tolist()) for d, i in wh[:4]])
        print("CHECKED", who)
    lines = []
    for gid in gids:
        if gid not in results:
            continue
        cells = ["%s:%d/%.0fmm(%s)" % (w, v[0], v[1] * 1000, v[2]) for w, v in results[gid].items()]
        line = "POKE %-18s covered-verts-out(max over clips) " % gid + " ".join(cells)
        print(line)
        lines.append(line)
    work = COS_WORK if any(is_cos(g) for g in gids) else gk.WORK
    os.makedirs(work, exist_ok=True)
    with open(os.path.join(work, "check.txt"), "a") as f:
        f.write(chr(10).join(lines) + chr(10))


def shot(spec):
    """Debug: shot=<who>:<clip>:<frame>:<id>+<id>... renders that moment from four sides into work/v79/gear/shots."""
    who, clip, frame, ids = spec.split(":")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    load_clips()
    arm, meshes = load_survivor(who)
    for gid in ids.split("+"):
        wear(gid, arm)
    if any(hides(g) for g in ids.split("+")):
        for m in meshes:
            if "Hair" in m.name:
                m.hide_render = True
    cam = studio((420, 560))
    bh.set_action(arm, bpy.data.actions[clip])
    bpy.context.scene.frame_set(int(frame))
    hips = arm.matrix_world @ arm.pose.bones["hips"].head
    out = os.path.join(work_of(ids.split("+")[0]), "shots")
    os.makedirs(out, exist_ok=True)
    tiles = []
    slot = ITEMS[ids.split("+")[0]]["slot"]
    for kind in ("front", "q", "side", "rq"):
        eye, look, lens = view_points(slot, hips, kind)
        p = os.path.join(out, "%s_%s_%s_%s_%s.png" % (who, clip, frame, ids.replace("+", "-"), kind))
        shoot(cam, p, eye, look, lens)
        tiles.append((p, kind))
    sheet(tiles, 4, os.path.join(out, "%s_%s_%s_%s.png" % (who, clip, frame, ids.replace("+", "-"))))


def main():
    a = gk.args()
    only = []
    for x in a:
        if x.startswith("only="):
            only += x[5:].split(",")
    ids = [g for g in ORDER + COS if g in ITEMS and (not only or g in only)]
    if "refs" in a:
        gk.cache_refs()
    if any(is_cos(g) for g in ids) and ("export" in a or "cosrefs" in a):
        cos_refs()
    if "export" in a:
        for gid in ids:
            build_one(gid)
        write_json(ids)
    if "preview" in a:
        face_only = bool(ids) and all(ITEMS[g]["slot"] == "face" for g in ids)
        preview(ids, people=("louie", "anthony") if face_only else ("alex", "aljay"))
    if "fits" in a:
        fits([g for g in ids if ITEMS[g]["slot"] == "face"])
    if "combos" in a:
        combos()
    if "icons" in a:
        icons(ids, next((x[9:] for x in a if x.startswith("iconsdir=")), None))
    if "check" in a:
        bodies = CHECK_BODIES
        if any(is_cos(g) for g in ids):
            extra = ["outfit_" + k for k in ("hoodie_dark", "raincoat", "police", "barong", "biker", "security",
                                             "pinstripe", "hivis_shirt", "tactical_blood")]
            bodies = CHECK_BODIES + [b for b in extra if os.path.exists(os.path.join(SURV_DIR, "outfits", b + ".glb"))]
        check(ids, bodies=bodies)
    for x in a:
        if x.startswith("shot="):
            shot(x[5:])


if __name__ == "__main__":
    main()
