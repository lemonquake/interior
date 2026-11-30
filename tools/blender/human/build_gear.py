"""Wearable player gear: one GLB per piece, skinned to the town skeleton like the modular hair.

  blender -b --factory-startup --python tools/blender/human/build_gear.py -- [refs] [export] [preview] [icons] [check]
          [only=<id>[,<id>...]] [full]

  refs     cache the rest-pose triangles of the 5 survivors + 14 lobby outfits (once; work/v79/gear/cache)
  export   build the pieces -> game/assets/characters/gear/gear_<id>.glb (+ gear.json)
  preview  fit sheets: each piece on two survivors, idle and mid-run, front and three-quarter -> work/v79/gear/<id>.png
  full     the full-loadout sheet -> work/v79/gear/full_loadout.png
  icons    256 px item icons -> game/assets/ui/items/<id>.png
  check    poke-through numbers for every piece on every survivor (and 3 bulky outfits) through the town clips

Pieces are built in layer order (trousers, boots, leg guards, jackets, shoulder plates, helmets, backpack): each layer is
fitted outside the bodies and outside the cached pieces of the layers under it.
"""
import json
import math
import os
import sys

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


def item(gid, slot, name, refs=()):
    def deco(fn):
        ITEMS[gid] = dict(id=gid, slot=slot, name=name, build=fn, refs=list(refs))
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
    gk.save_gear_ref(gid, ob)
    bpy.data.objects.remove(body)
    info = dict(id=gid, slot=it["slot"], name=it["name"], bones=gk.bones_of(ob), tris=tris,
                file="res://assets/characters/gear/gear_%s.glb" % gid)
    if it["slot"] == "head":
        info["hides_hair"] = True
    if gid in BOOT_TOP:
        info["covers_below"] = BOOT_TOP[gid]
    if do_export:
        path = gk.export(arm, gid)
        info["bytes"] = os.path.getsize(path)
    print("ITEM", json.dumps(info))
    os.makedirs(gk.CACHE, exist_ok=True)
    with open(os.path.join(gk.CACHE, "info_%s.json" % gid), "w") as f:
        json.dump(info, f)
    return info


## How high each boot's collar stands (m above the ground): what is under it on the leg is hidden in the game.
BOOT_TOP = {"boots_combat": 0.245, "boots_work": 0.195, "sneakers_high": 0.15, "boots_rubber": 0.40}
ORDER = LOWER_PANTS + FEET + ["legguard_riot"] + BODY + SHOULDER + HEAD + ["backpack"]


def write_json():
    out = []
    for gid in ORDER:
        p = os.path.join(gk.CACHE, "info_%s.json" % gid)
        if not os.path.exists(p):
            continue
        d = json.load(open(p))
        e = {"id": d["id"], "slot": d["slot"], "name": d["name"]}
        if d["slot"] == "head":
            e["hides_hair"] = True
        if "covers_below" in d:
            e["covers_below"] = d["covers_below"]
        e.update(bones=d["bones"], tris=d["tris"], file=d["file"])
        out.append(e)
    path = os.path.join(gk.OUT_DIR, "gear.json")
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
    os.makedirs(gk.WORK, exist_ok=True)
    tdir = os.path.join(gk.WORK, "tiles")
    os.makedirs(tdir, exist_ok=True)
    for gid in gids:
        if not os.path.exists(os.path.join(gk.OUT_DIR, "gear_%s.glb" % gid)):
            continue
        slot = ITEMS[gid]["slot"]
        bpy.ops.wm.read_factory_settings(use_empty=True)
        load_clips()
        rigs = []
        for k, who in enumerate(people):
            arm, meshes = load_survivor(who, x_off=k * 4.0)
            if slot == "head":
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
        sheet(tiles, 4, os.path.join(gk.WORK, gid + ".png"))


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
    with open(os.path.join(gk.WORK, "check.txt"), "a") as f:
        f.write(chr(10).join(lines) + chr(10))


def shot(spec):
    """Debug: shot=<who>:<clip>:<frame>:<id>+<id>... renders that moment from four sides into work/v79/gear/shots."""
    who, clip, frame, ids = spec.split(":")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    load_clips()
    arm, meshes = load_survivor(who)
    for gid in ids.split("+"):
        wear(gid, arm)
    if any(ITEMS.get(g, {}).get("slot") == "head" for g in ids.split("+")):
        for m in meshes:
            if "Hair" in m.name:
                m.hide_render = True
    cam = studio((420, 560))
    bh.set_action(arm, bpy.data.actions[clip])
    bpy.context.scene.frame_set(int(frame))
    hips = arm.matrix_world @ arm.pose.bones["hips"].head
    out = os.path.join(gk.WORK, "shots")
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
    ids = [g for g in ORDER if g in ITEMS and (not only or g in only)]
    if "refs" in a:
        gk.cache_refs()
    if "export" in a:
        for gid in ids:
            build_one(gid)
        write_json()
    if "preview" in a:
        preview(ids)
    if "check" in a:
        check(ids)
    for x in a:
        if x.startswith("shot="):
            shot(x[5:])


if __name__ == "__main__":
    main()
