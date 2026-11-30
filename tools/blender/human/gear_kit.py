"""Shared machinery for the wearable player gear (build_gear.py).

Every piece is skinned to the one town skeleton (models/generic_body_rigged.glb) and must sit outside every player
body: the five survivors and the fourteen lobby outfits. Their rest-pose triangles are cached once ("refs" stage) and
each finished piece is cached too, so the layers above it (feet over trousers, jackets over trousers, shoulder plates
over jackets, the backpack over all of them) are fitted against it.

Two ways of fitting:
  - shells (jackets, trousers, boots): a copy of the body (so every vertex keeps the body's own weights), pushed out
    along its normals until it clears every reference layer by a margin (fit_shell). Each reference is its own BVH
    and a ray from just under the shell outwards counts the layers it leaves before it meets anything else.
  - hard pieces (helmets, plates, pads, the backpack): grids projected from outside onto the union "hull" of the
    references (hull_rows), then given thickness. They are bound to one bone or one fixed blend of bones.

Textures are painted per texel from the rest-pose position (as the town zombies are): base colour, an ORM map
(roughness G, metal B) and a normal map from a painted height field, plus per-vertex self-occlusion.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_human as bh  # noqa: E402
import build_zombies as town  # noqa: E402

ROOT = bh.ROOT
GAME = os.path.join(ROOT, "game")
OUT_DIR = os.path.join(GAME, "assets", "characters", "gear")
ICON_DIR = os.path.join(GAME, "assets", "ui", "items")
WORK = os.path.join(ROOT, "work", "v79", "gear")
CACHE = os.path.join(WORK, "cache")
TEX = os.path.join(WORK, "tex")
SURVIVORS = ["alex", "aljay", "louie", "anthony", "clyde"]
OUTFITS = ["tactical", "hoodie_dark", "hoodie_crimson", "biker", "paramedic", "flannel", "police", "doctor", "athlete",
           "mechanic", "barong", "raincoat", "camo", "office"]
REF_KEYS = SURVIVORS + ["outfit_" + k for k in OUTFITS]

# The rest pose (T-pose) bone segments, for telling which way a reference triangle faces.
SEGMENTS = [((0, 0, 0.84), (0, 0, 1.47)), ((0, 0, 1.47), (0, 0, 1.60)), ((0, -0.02, 1.60), (0, -0.02, 1.72)),
            ((0.035, 0, 1.44), (0.19, 0, 1.44)), ((0.19, 0, 1.44), (0.47, 0, 1.44)), ((0.47, 0, 1.44), (0.73, 0, 1.44)),
            ((0.73, 0, 1.44), (0.92, 0, 1.43)),
            ((-0.035, 0, 1.44), (-0.19, 0, 1.44)), ((-0.19, 0, 1.44), (-0.47, 0, 1.44)), ((-0.47, 0, 1.44), (-0.73, 0, 1.44)),
            ((-0.73, 0, 1.44), (-0.92, 0, 1.43)),
            ((0.1, 0, 0.94), (0.1, 0, 0.51)), ((0.1, 0, 0.51), (0.1, 0, 0.08)), ((0.1, 0, 0.08), (0.1, -0.13, 0.03)),
            ((0.1, -0.13, 0.03), (0.1, -0.27, 0.02)),
            ((-0.1, 0, 0.94), (-0.1, 0, 0.51)), ((-0.1, 0, 0.51), (-0.1, 0, 0.08)), ((-0.1, 0, 0.08), (-0.1, -0.13, 0.03)),
            ((-0.1, -0.13, 0.03), (-0.1, -0.27, 0.02))]
BONE_NAMES = ["root", "hips", "spine", "chest", "neck", "head", "shoulder.L", "upper_arm.L", "forearm.L", "hand.L",
              "weapon.L", "shoulder.R", "upper_arm.R", "forearm.R", "hand.R", "weapon.R", "thigh.L", "shin.L", "foot.L",
              "toe.L", "thigh.R", "shin.R", "foot.R", "toe.R"]


def args():
    return bh.args()


# ---------------------------------------------------------------- references

def _import(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def mesh_arrays(ob, world=True, evaluated=False):
    """Vertex positions and triangles (optionally of the evaluated, posed mesh)."""
    if evaluated:
        deps = bpy.context.evaluated_depsgraph_get()
        eo = ob.evaluated_get(deps)
        me = eo.to_mesh()
    else:
        me = ob.data
    me.calc_loop_triangles()
    co = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    tri = np.zeros(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", tri)
    tri = tri.reshape(-1, 3)
    mi = np.zeros(len(me.loop_triangles), np.int32)
    me.loop_triangles.foreach_get("material_index", mi)
    mats = [m.name if m else "" for m in me.materials]
    if evaluated:
        eo.to_mesh_clear()
    if world:
        mw = np.array(ob.matrix_world, np.float32)
        co = co @ mw[:3, :3].T + mw[:3, 3]
    return co, tri, mi, mats


def cache_refs():
    """Stage "refs": the rest-pose triangles of all 19 player bodies, with which ones are add-on gear."""
    os.makedirs(CACHE, exist_ok=True)
    data = {}
    for key in REF_KEYS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sub = "survivors/outfits" if key.startswith("outfit_") else "survivors"
        obs = _import(os.path.join(GAME, "assets", "characters", sub, key + ".glb"))
        body = [o for o in obs if o.type == "MESH" and o.name.startswith("Zombie")][0]
        co, tri, mi, mats = mesh_arrays(body)
        gear = np.array([1 if "gear" in m.lower() else 0 for m in mats], np.int32)[mi] if mats else np.zeros(len(tri), np.int32)
        data[key + "_co"], data[key + "_tri"], data[key + "_gear"] = co, tri, gear
        print("REF", key, len(co), len(tri), int(gear.sum()))
    np.savez_compressed(os.path.join(CACHE, "ref_bodies.npz"), **data)


def tri_normals(co, tri):
    n = np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]])
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]


def outward_dirs(pts):
    """Unit vectors from the nearest skeleton segment out to each point."""
    best = np.full(len(pts), 1e9, np.float32)
    q_best = np.zeros_like(pts)
    for a, b in SEGMENTS:
        a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
        ab = b - a
        t = np.clip(((pts - a) @ ab) / float(ab @ ab), 0.0, 1.0)
        q = a + t[:, None] * ab
        d = np.linalg.norm(pts - q, axis=1)
        m = d < best
        best[m], q_best[m] = d[m], q[m]
    out = pts - q_best
    return out / np.maximum(np.linalg.norm(out, axis=1), 1e-9)[:, None]


def orient(co, tri, mask=None):
    """Turns triangles (all, or the masked ones) to face away from the skeleton."""
    tri = tri.copy()
    sel = np.arange(len(tri)) if mask is None else np.where(mask)[0]
    if len(sel) == 0:
        return tri
    c = co[tri[sel]].mean(axis=1)
    flip = (tri_normals(co, tri[sel]) * outward_dirs(c)).sum(1) < 0.0
    tri[sel[flip]] = tri[sel[flip]][:, ::-1]
    return tri


def outward_only(co, tri, keep=0.05):
    """Drops the inner faces of a solid (they face the skeleton), keeping the outer skin."""
    c = co[tri].mean(axis=1)
    d = (tri_normals(co, tri) * outward_dirs(c)).sum(1)
    return tri[d > keep]


_REF_CACHE = {}


def body_refs(coat=True, belts=True):
    """[(name, co, tri)] of the 19 bodies; coat=False drops the long coat tails (doctor, raincoat) below the waist."""
    if "bodies" not in _REF_CACHE:
        _REF_CACHE["bodies"] = dict(np.load(os.path.join(CACHE, "ref_bodies.npz")))
    d = _REF_CACHE["bodies"]
    out = []
    for key in REF_KEYS:
        co, tri, gear = d[key + "_co"], d[key + "_tri"], d[key + "_gear"]
        tri = orient(co, tri, gear == 1)
        keep = np.ones(len(tri), bool)
        cz = co[tri].mean(axis=1)[:, 2]
        if not coat:
            keep &= ~((gear == 1) & (cz < 0.93))
        if not belts:
            keep &= ~((gear == 1) & (cz < 1.04) & (cz > 0.93))
        out.append((key, co, tri[keep]))
    return out


def gear_refs(ids):
    out = []
    for gid in ids:
        path = os.path.join(CACHE, "gear_%s.npz" % gid)
        if not os.path.exists(path):
            print("MISSING GEAR REF", gid)
            continue
        d = np.load(path)
        out.append((gid, d["co"], d["tri"]))
    return out


def save_gear_ref(gid, ob):
    co, tri, _, _ = mesh_arrays(ob)
    tri = outward_only(co, tri)
    os.makedirs(CACHE, exist_ok=True)
    np.savez_compressed(os.path.join(CACHE, "gear_%s.npz" % gid), co=co, tri=tri)


def tree(co, tri):
    return BVHTree.FromPolygons([tuple(map(float, c)) for c in co], [tuple(map(int, t)) for t in tri], all_triangles=True)


def trees_of(refs):
    return [tree(co, tri) for _, co, tri in refs if len(tri)]


def union_tree(refs, keep=None):
    """One BVH of every reference triangle (optionally only those whose centroid passes keep(c))."""
    cos, tris, base = [], [], 0
    for _, co, tri in refs:
        if keep is not None:
            c = co[tri].mean(axis=1)
            tri = tri[keep(c)]
        cos.append(co)
        tris.append(tri + base)
        base += len(co)
    return tree(np.concatenate(cos), np.concatenate(tris))


# ---------------------------------------------------------------- base body

def load_base(keep=("idle",)):
    bh.reset()
    arm, body = town.load(list(keep))
    body.shape_key_clear()
    body.name = body.data.name = "BaseBody"
    return arm, body


def body_weights(body):
    """(n_verts, n_bones) weights of the base body, columns in BONE_NAMES order."""
    idx = {g.index: BONE_NAMES.index(g.name) for g in body.vertex_groups if g.name in BONE_NAMES}
    W = np.zeros((len(body.data.vertices), len(BONE_NAMES)), np.float32)
    for v in body.data.vertices:
        for g in v.groups:
            if g.group in idx:
                W[v.index, idx[g.group]] = g.weight
    s = W.sum(1, keepdims=True)
    return W / np.maximum(s, 1e-9)


def shell(body, name, planes, drop=None, ratio=0.45):
    """A copy of the body cut to a region (it keeps the body's skin weights), then thinned out."""
    ob = bh.duplicate(body, name)
    bh.cut(ob, planes, drop)
    for m in list(ob.modifiers):
        if m.type == "ARMATURE":
            ob.modifiers.remove(m)
    if ratio < 1.0:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = False
        bh.apply_modifiers(ob)
    return ob


def arrays(ob):
    me = ob.data
    co = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    ed = np.zeros(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", ed)
    return co.reshape(-1, 3), ed.reshape(-1, 2)


def set_co(ob, co):
    ob.data.vertices.foreach_set("co", np.asarray(co, np.float32).ravel())
    ob.data.update()


def vert_normals(ob, fix_rim=True):
    """Vertex normals; on an open edge (a hem, a cuff) the normal tips along the limb, so there it is replaced by
    the mean normal of the inner neighbours."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    n = np.array([v.normal[:] for v in bm.verts], np.float32)
    bd = np.array([v.is_boundary for v in bm.verts], bool)
    if fix_rim and bd.any():
        for v in bm.verts:
            if not bd[v.index]:
                continue
            acc = Vector()
            for e in v.link_edges:
                w = e.other_vert(v)
                if not bd[w.index]:
                    acc += Vector(n[w.index])
            if acc.length > 1e-6:
                n[v.index] = acc.normalized()[:]
    bm.free()
    return n, bd


def neighbour_mean(val, ed, n):
    acc = np.zeros((n,) + val.shape[1:], np.float64)
    cnt = np.zeros(n, np.float64)
    np.add.at(acc, ed[:, 0], val[ed[:, 1]])
    np.add.at(acc, ed[:, 1], val[ed[:, 0]])
    np.add.at(cnt, ed[:, 0], 1)
    np.add.at(cnt, ed[:, 1], 1)
    cnt = np.maximum(cnt, 1)
    return (acc / (cnt if val.ndim == 1 else cnt[:, None])).astype(np.float32)


def relax(ob, iters=2, f=0.4, pin=None, normal_only=False):
    """Laplacian smoothing; normal_only keeps each vertex on its own line out from the body (so it keeps lying over
    the patch of body whose weights it carries)."""
    co, ed = arrays(ob)
    nor, bd = vert_normals(ob)
    fixed = bd if pin is None else (bd | pin)
    for _ in range(iters):
        m = neighbour_mean(co, ed, len(co))
        step = (m - co) * f
        if normal_only:
            step = nor * (step * nor).sum(1, keepdims=True)
        co = np.where(fixed[:, None], co, co + step)
    set_co(ob, co)


def exit_depth(tr, o, d, dist):
    """Along the ray o + t*d: the last surface left (normal along d) before any surface is entered."""
    t0, last, origin = 0.0, None, o
    for _ in range(8):
        hit, nor, _, dd = tr.ray_cast(origin, d, dist - t0)
        if hit is None:
            break
        t = t0 + dd
        if nor.dot(d) > 0.0:
            last = t
        else:
            break
        t0 = t + 2e-4
        origin = o + d * t0
        if t0 >= dist:
            break
    return last


def spread_max(req, ed, n, rounds):
    d = req.copy()
    for _ in range(rounds):
        d = np.maximum(req, neighbour_mean(d, ed, n))
    return d


def fit_shell(ob, trees, margin, iters=3, spread=10, back=0.035, reach=0.10, mask=None, relax_iters=1):
    """Pushes the shell out along its normals until every reference layer is cleared by `margin`."""
    worst = 0.0
    for it in range(iters):
        co, ed = arrays(ob)
        nor, _ = vert_normals(ob)
        req = np.zeros(len(co), np.float32)
        for i in range(len(co)):
            if mask is not None and not mask[i]:
                continue
            d = Vector(nor[i])
            o = Vector(co[i]) - d * back
            mg = margin(co[i]) if callable(margin) else margin
            best = 0.0
            for tr in trees:
                t = exit_depth(tr, o, d, back + reach)
                if t is not None:
                    need = t - back + mg
                    if need > best:
                        best = need
            req[i] = best
        worst = float(req.max())
        dd = spread_max(req, ed, len(co), spread)
        co = co + nor * dd[:, None]
        set_co(ob, co)
        if it < iters - 1 and relax_iters:
            relax(ob, relax_iters, 0.35, normal_only=True)
        print("  fit pass", it, "max push %.3f" % worst, "moved", int((req > 1e-4).sum()))
    return worst


def drape(ob, trees, margin, rounds=4, relax_iters=4, f=0.5, spread=4):
    """Cloth does not follow every muscle: alternately smooth the shell and push it back out, so it bridges the
    hollows (sternum, under the chest, small of the back) and stays clear of every layer."""
    for _ in range(rounds):
        relax(ob, relax_iters, f, normal_only=True)
        fit_shell(ob, trees, margin, iters=1, spread=spread)


def damp_bones(ob, bones, factor, to_bone):
    """Scales the named bones' weights by factor(co) (0..1) and gives what is taken to to_bone."""
    names = {g.index: g.name for g in ob.vertex_groups}
    if to_bone not in ob.vertex_groups:
        ob.vertex_groups.new(name=to_bone)
    gto = ob.vertex_groups[to_bone]
    for v in ob.data.vertices:
        k = factor(v.co)
        if k >= 0.999:
            continue
        moved = 0.0
        for g in v.groups:
            if names.get(g.group) in bones:
                nw = g.weight * k
                moved += g.weight - nw
                g.weight = nw
        if moved > 0:
            cur = 0.0
            for g in v.groups:
                if g.group == gto.index:
                    cur = g.weight
            gto.add([v.index], cur + moved, "REPLACE")


def penetration(ob, trees, back=0.03, reach=0.12):
    """How far each vertex of ob would still have to move out to clear the trees (0 = clear)."""
    co, _ = arrays(ob)
    nor, _ = vert_normals(ob)
    out = np.zeros(len(co), np.float32)
    for i in range(len(co)):
        d = Vector(nor[i])
        o = Vector(co[i]) - d * back
        for tr in trees:
            t = exit_depth(tr, o, d, back + reach)
            if t is not None and t - back > out[i]:
                out[i] = t - back
    return out


# ---------------------------------------------------------------- hull projection (hard pieces)

def hull_hit(tr, origin, direction, dist=1.0):
    hit, nor, _, d = tr.ray_cast(Vector(origin), Vector(direction), dist)
    return hit


def hull_rows(tr, rows_spec, clearance, fallback=None):
    """rows_spec: rows of (outside_point, inward_dir). Each becomes the first hull point hit from outside, moved back
    out by clearance; misses fall back to `fallback(outside, dir)` or the outside point."""
    rows = []
    for row in rows_spec:
        out = []
        for o, d in row:
            o, d = Vector(o), Vector(d).normalized()
            hit = hull_hit(tr, o, d, 2.0)
            if hit is None:
                out.append(fallback(o, d) if fallback else o)
            else:
                out.append(hit - d * clearance)
        rows.append(out)
    return rows


def smooth_rows(rows, iters=2, f=0.5, closed=False, pin_edges=False, keep_out=None):
    """Laplacian smoothing of a grid of Vectors. keep_out(p_old, p_new) may veto moving inwards."""
    R = [[Vector(p) for p in r] for r in rows]
    nr, nc = len(R), len(R[0])
    for _ in range(iters):
        new = [[p.copy() for p in r] for r in R]
        for i in range(nr):
            for j in range(nc):
                if pin_edges and (i in (0, nr - 1) or (not closed and j in (0, nc - 1))):
                    continue
                nb = []
                if i > 0:
                    nb.append(R[i - 1][j])
                if i < nr - 1:
                    nb.append(R[i + 1][j])
                if closed:
                    nb += [R[i][(j - 1) % nc], R[i][(j + 1) % nc]]
                else:
                    if j > 0:
                        nb.append(R[i][j - 1])
                    if j < nc - 1:
                        nb.append(R[i][j + 1])
                avg = sum(nb, Vector()) / len(nb)
                q = R[i][j].lerp(avg, f)
                new[i][j] = keep_out(R[i][j], q) if keep_out else q
        R = new
    return R


# ---------------------------------------------------------------- geometry helpers

def part(name):
    """Material slot standing for one painted part of a piece."""
    key = "part:" + name
    return bpy.data.materials.get(key) or bpy.data.materials.new(key)


def grid(name, rows, closed, part_name, closed_v=False):
    """Lofted quads from rows of points; the UVs (patch coordinates 0..1) are kept for painting."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    verts = [[bm.verts.new(tuple(p)) for p in row] for row in rows]
    n, m = len(rows[0]), len(rows)
    for r in range(m - 1 + (1 if closed_v else 0)):
        r2 = (r + 1) % m
        for c in range(n if closed else n - 1):
            d = (c + 1) % n
            try:
                f = bm.faces.new((verts[r][c], verts[r][d], verts[r2][d], verts[r2][c]))
            except ValueError:
                continue
            f.smooth = True
            den_u = n if closed else max(n - 1, 1)
            den_v = max(m - 1, 1)
            for loop, (cc, rr) in zip(f.loops, ((c, r), (c + 1, r), (c + 1, r + 1), (c, r + 1))):
                loop[uv].uv = (cc / den_u, 1.0 - rr / den_v)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(part(part_name))
    return ob


def face_out(ob, centre=None, axis=None, outward=None):
    """Turns every face of ob away from a point / an axis line / the skeleton."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    flip = []
    for f in bm.faces:
        c = f.calc_center_median()
        if outward is not None:
            o = outward(c)
        elif axis is not None:
            a, b = Vector(axis[0]), Vector(axis[1])
            ab = b - a
            t = max(0.0, min(1.0, (c - a).dot(ab) / ab.length_squared))
            o = c - (a + ab * t)
        elif centre is not None:
            o = c - Vector(centre)
        else:
            o = Vector(outward_dirs(np.array([c[:]], np.float32))[0])
        if f.normal.dot(o) < 0:
            flip.append(f)
    if flip:
        bmesh.ops.reverse_faces(bm, faces=flip)
    bm.to_mesh(ob.data)
    bm.free()


def solidify(ob, thick, offset=-1.0, rim=True, even=True):
    m = ob.modifiers.new("solid", "SOLIDIFY")
    m.thickness = thick
    m.offset = offset
    m.use_rim = rim
    m.use_even_offset = even
    m.use_quality_normals = True
    bh.apply_modifiers(ob)


def bevel(ob, width, segments=1, angle=40.0):
    m = ob.modifiers.new("bev", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.harden_normals = False
    bh.apply_modifiers(ob)


def tube(name, pts, radius, part_name, ring=6, closed=False, flat=1.0, up=None):
    """A tube (or a flat strap when flat < 1) through pts; `up` is the direction the flat side faces."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    rows = []
    for k in range(n):
        a = pts[k - 1] if (closed or k > 0) else pts[k]
        b = pts[(k + 1) % n] if (closed or k < n - 1) else pts[k]
        t = (b - a)
        t = t.normalized() if t.length > 1e-7 else Vector((0, 0, 1))
        if up is not None:
            u = Vector(up(pts[k]) if callable(up) else up)
        else:
            u = Vector(outward_dirs(np.array([pts[k][:]], np.float32))[0])
        u = (u - t * u.dot(t))
        if u.length < 1e-6:
            u = t.orthogonal()
        u.normalize()
        s = t.cross(u).normalized()
        r_k = radius[k] if isinstance(radius, (list, tuple)) else radius
        row = []
        for r in range(ring):
            a_ = r / ring * math.tau
            row.append(tuple(pts[k] + (u * math.cos(a_) * flat + s * math.sin(a_)) * r_k))
        rows.append(row)
    if closed:
        rows.append(rows[0])
    ob = grid(name, rows, True, part_name)
    if not closed:
        cap_ends(ob)
    return ob


def cap_ends(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    edges = [e for e in bm.edges if e.is_boundary]
    if edges:
        bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(ob.data)
    bm.free()


def box(name, centre, size, part_name, rot=None, bevel_w=0.0, seg=1):
    """Box of `size` (full extents) at centre; rot = 3x3 Matrix whose columns are the box's x, y, z in the world."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    bmesh.ops.create_cube(bm, size=1.0)
    R = rot if rot is not None else Matrix.Identity(3)
    for v in bm.verts:
        loc = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co = Vector(centre) + R @ loc
    for f in bm.faces:
        for loop, uvc in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = uvc
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(part(part_name))
    if bevel_w > 0:
        bevel(ob, bevel_w, seg, 30.0)
    return ob


def cylinder(name, centre, axis, radius, length, part_name, seg=10):
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    s = axis.cross(u)
    c = Vector(centre)
    rows = []
    for k in (-0.5, 0.5):
        rows.append([tuple(c + axis * (k * length) + (u * math.cos(a / seg * math.tau) + s * math.sin(a / seg * math.tau)) * radius)
                     for a in range(seg)])
    ob = grid(name, rows, True, part_name)
    cap_ends(ob)
    return ob


def join(objs, name=None):
    objs = [o for o in objs if o is not None]
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = objs[0]
    if name:
        ob.name = ob.data.name = name
    return ob


def frame_from(z_axis, y_hint):
    z = Vector(z_axis).normalized()
    x = Vector(y_hint).cross(z)
    if x.length < 1e-6:
        x = z.orthogonal()
    x.normalize()
    y = z.cross(x).normalized()
    return Matrix((x, y, z)).transposed()


# ---------------------------------------------------------------- weights

def weights_from(ob, src, allowed=None, fallback="chest"):
    """Skin weights copied from the nearest surface of src (a shell or the base body)."""
    bh.skin_to(ob, src, None)
    if allowed:
        town.limit_groups(ob, set(allowed), fallback)
    clean_groups(ob)


def clean_groups(ob):
    used = set()
    for v in ob.data.vertices:
        for g in v.groups:
            if g.weight > 1e-4:
                used.add(g.group)
    drop = [g.name for g in ob.vertex_groups if g.index not in used]
    for name in drop:
        ob.vertex_groups.remove(ob.vertex_groups[name])


def rigid(ob, wmap):
    """One fixed blend of bones for the whole piece ({bone: weight})."""
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    tot = sum(wmap.values())
    allv = list(range(len(ob.data.vertices)))
    for b, w in wmap.items():
        if w / tot > 1e-3:
            ob.vertex_groups.new(name=b).add(allv, w / tot, "REPLACE")


def region_blend(body, W, pts, allowed, k=6):
    """The average body weights under a set of points, kept to the allowed bones: a rigid piece then moves like the
    patch of body it covers."""
    co = np.array([v.co[:] for v in body.data.vertices], np.float32)
    kd = KDTree(len(co))
    for i, c in enumerate(co):
        kd.insert(c, i)
    kd.balance()
    acc = np.zeros(len(BONE_NAMES), np.float64)
    for p in pts:
        for _, i, _ in kd.find_n(Vector(p), k):
            acc += W[i]
    out = {}
    for b in allowed:
        w = acc[BONE_NAMES.index(b)]
        if w > 1e-6:
            out[b] = w
    s = sum(out.values())
    return {b: round(w / s, 3) for b, w in out.items() if w / s > 0.02}


def bones_of(ob):
    return sorted({g.name for g in ob.vertex_groups})


# ---------------------------------------------------------------- texturing

def boundary_distance(ob):
    """Distance along the surface to the nearest open edge, per vertex (Dijkstra over edges)."""
    import heapq
    co, ed = arrays(ob)
    _, bd = vert_normals(ob)
    n = len(co)
    adj = [[] for _ in range(n)]
    for a, b in ed:
        L = float(np.linalg.norm(co[a] - co[b]))
        adj[a].append((b, L))
        adj[b].append((a, L))
    dist = np.full(n, 1e3, np.float32)
    h = []
    for i in np.where(bd)[0]:
        dist[i] = 0.0
        h.append((0.0, int(i)))
    heapq.heapify(h)
    while h:
        d, i = heapq.heappop(h)
        if d > dist[i]:
            continue
        for j, L in adj[i]:
            nd = d + L
            if nd < dist[j]:
                dist[j] = nd
                heapq.heappush(h, (nd, j))
    return dist


def vertex_ao(ob, extra_trees=(), rays=20, dist=0.10):
    co, tri, _, _ = mesh_arrays(ob, world=False)
    me_tree = tree(co, tri)
    nor, _ = vert_normals(ob)
    rng = np.random.default_rng(7)
    dirs = rng.normal(size=(rays, 3)).astype(np.float32)
    dirs /= np.linalg.norm(dirs, axis=1)[:, None]
    ao = np.ones(len(co), np.float32)
    trees = [me_tree] + list(extra_trees)
    for i in range(len(co)):
        n = Vector(nor[i])
        o = Vector(co[i]) + n * 0.0015
        hits = 0.0
        cnt = 0
        for d in dirs:
            dv = Vector(d)
            c = dv.dot(n)
            if c < 0:
                dv = -dv
                c = -c
            cnt += 1
            for tr in trees:
                hit, _, _, dd = tr.ray_cast(o, dv, dist)
                if hit is not None:
                    hits += 1.0 - dd / dist
                    break
        ao[i] = 1.0 - hits / max(cnt, 1)
    return ao


def smart_uv(ob, margin=0.006):
    me = ob.data
    if "atlas" not in me.uv_layers:
        me.uv_layers.new(name="atlas")
    me.uv_layers.active = me.uv_layers["atlas"]
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=margin, area_weight=0.0, correct_aspect=True,
                             scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def rasterize(ob, size, vattrs, lattrs):
    """Per texel of the atlas: face part index, and barycentric blends of per-vertex arrays (vattrs) and per-loop
    arrays (lattrs)."""
    me = ob.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    uv = np.zeros(len(me.loops) * 2, np.float32)
    me.uv_layers["atlas"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    loops = np.zeros(n * 3, np.int32)
    me.loop_triangles.foreach_get("loops", loops)
    loops = loops.reshape(-1, 3)
    verts = np.zeros(n * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", verts)
    verts = verts.reshape(-1, 3)
    mi = np.zeros(n, np.int32)
    me.loop_triangles.foreach_get("material_index", mi)
    pid = -np.ones((size, size), np.int16)
    vout = {k: np.zeros((size, size) + v.shape[1:], np.float32) for k, v in vattrs.items()}
    lout = {k: np.zeros((size, size) + v.shape[1:], np.float32) for k, v in lattrs.items()}
    for t in range(n):
        a, b, c = uv[loops[t, 0]], uv[loops[t, 1]], uv[loops[t, 2]]
        x0 = int(max(0, math.floor(min(a[0], b[0], c[0]) - 1)))
        x1 = int(min(size - 1, math.ceil(max(a[0], b[0], c[0]) + 1)))
        y0 = int(max(0, math.floor(min(a[1], b[1], c[1]) - 1)))
        y1 = int(min(size - 1, math.ceil(max(a[1], b[1], c[1]) + 1)))
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12 or x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        sl = (slice(y0, y1 + 1), slice(x0, x1 + 1))
        pid[sl][inside] = mi[t]
        for k, v in vattrs.items():
            val = w0[..., None] * v[verts[t, 0]] + w1[..., None] * v[verts[t, 1]] + w2[..., None] * v[verts[t, 2]] if v.ndim > 1 else \
                w0 * v[verts[t, 0]] + w1 * v[verts[t, 1]] + w2 * v[verts[t, 2]]
            vout[k][sl][inside] = val[inside]
        for k, v in lattrs.items():
            val = w0[..., None] * v[loops[t, 0]] + w1[..., None] * v[loops[t, 1]] + w2[..., None] * v[loops[t, 2]] if v.ndim > 1 else \
                w0 * v[loops[t, 0]] + w1 * v[loops[t, 1]] + w2 * v[loops[t, 2]]
            lout[k][sl][inside] = val[inside]
    return pid, vout, lout


def dilate(img, filled, rounds=8):
    img = img.copy()
    filled = filled.copy()
    for _ in range(rounds):
        acc = np.zeros_like(img)
        cnt = np.zeros(filled.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            f = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(img, (dy, dx), (0, 1)) * (f[..., None] if img.ndim == 3 else f)
            cnt += f
        new = (~filled) & (cnt > 0)
        if img.ndim == 3:
            img[new] = acc[new] / cnt[new][:, None]
        else:
            img[new] = acc[new] / cnt[new]
        filled = filled | new
    return img


def height_to_normal(h, filled, texel_m, strength=1.0):
    """Tangent-space (OpenGL, +Y up) normal map from a height field in metres."""
    hh = dilate(h, filled, 3)
    gx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 0.5 / texel_m
    gy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 0.5 / texel_m
    n = np.stack([-gx * strength, -gy * strength, np.ones_like(hh)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save_png(path, rgb, alpha=None):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=alpha is not None)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :3] = np.clip(rgb, 0, 1)
    if alpha is not None:
        rgba[..., 3] = alpha
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def save_jpg(name, rgb, quality=90, non_color=False):
    os.makedirs(TEX, exist_ok=True)
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = os.path.join(TEX, name + ".jpg")
    img.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = quality
    img.save()
    img.pack()
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def pbr_material(name, col_img, orm_img, nrm_img, nrm_strength=1.0, alpha=None, rough=None, tint=None):
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    if col_img is not None:
        tc = nt.nodes.new("ShaderNodeTexImage")
        tc.image = col_img
        nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    elif tint is not None:
        bsdf.inputs["Base Color"].default_value = (*tint, 1.0)
    if orm_img is not None:
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = orm_img
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    elif rough is not None:
        bsdf.inputs["Roughness"].default_value = rough
    if nrm_img is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = nrm_img
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = nrm_strength
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if alpha is not None:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            pass
    m.use_backface_culling = False
    return m


# ---------------------------------------------------------------- paint library (all numpy, per texel)

fbm = town.fbm
vnoise = town.vnoise
smooth = town.smooth
DIRT = np.array((0.16, 0.13, 0.095), np.float32)
DUST = np.array((0.30, 0.28, 0.25), np.float32)
GRIME = np.array((0.05, 0.045, 0.04), np.float32)


def mix(c, target, m):
    return town.mix(c, target, m)


def lum_jitter(c, p, freq, amt, seed):
    return c * (1.0 + amt * (fbm(p, freq, seed, 3) - 0.5) * 2.0)[:, None]


def ridged(p, freq, seed):
    return 1.0 - np.abs(2.0 * fbm(p, freq, seed, 3) - 1.0)


def scratches(p, seed, freq=60.0, density=0.86, axis=(1.0, 0.15, 0.6)):
    """Thin straight-ish scratches: high-frequency noise squeezed along one axis, thresholded."""
    q = p * np.asarray(axis, np.float32)
    n = vnoise(q, freq, seed)
    lines = smooth(density, density + 0.04, n) * smooth(0.45, 0.6, vnoise(p, 9.0, seed + 3))
    return lines


def paint_part(kind, P, N, ao, bd, puv, spec, seed):
    """Returns colour (n,3), roughness (n,), metal (n,), height (n,) in metres for one kind of surface."""
    n = len(P)
    base = np.tile(np.asarray(spec["color"], np.float32), (n, 1))
    rough = np.full(n, float(spec.get("rough", 0.85)), np.float32)
    metal = np.full(n, float(spec.get("metal", 0.0)), np.float32)
    h = np.zeros(n, np.float32)
    wear = float(spec.get("wear", 0.5))
    dirt = float(spec.get("dirt", 0.5))
    z = P[:, 2]
    edge = smooth(0.012, 0.0, bd)  # near an open edge / rim
    if kind in ("cloth", "knit", "fleece", "denim", "cordura", "webbing", "nylon", "canvas"):
        c = lum_jitter(base, P, 7.0, 0.10, seed)
        fade = smooth(0.45, 0.8, fbm(P, 2.5, seed + 1, 3)) * 0.35 * wear
        c = mix(c, c * 1.45 + 0.012, fade)
        if kind == "denim":
            tw = np.sin((P[:, 0] * 0.7 + P[:, 2] * 0.7 + P[:, 1] * 0.7) * 2600.0)
            c = c * (1.0 + 0.10 * tw)[:, None]
            h += 0.00008 * tw
            c = mix(c, c * 1.9 + 0.02, smooth(0.55, 0.85, fbm(P * np.array((1, 1, 0.35), np.float32), 9.0, seed + 5)) * 0.35 * wear)
        if kind == "knit":
            pass
        if kind in ("cordura", "nylon", "webbing"):
            g = np.sin(P[:, 0] * 2200.0) * np.sin(P[:, 2] * 2200.0 + P[:, 1] * 2200.0)
            h += 0.00005 * g
        if kind == "canvas":
            g = np.sin(P[:, 0] * 1800.0 + P[:, 1] * 1800.0) + np.sin(P[:, 2] * 1800.0)
            h += 0.00005 * g
        wr = fbm(P, 16.0, seed + 2, 3)
        h += 0.0012 * (wr - 0.5) * float(spec.get("wrinkle", 1.0))
        c = mix(c, c * 1.6 + 0.015, edge * 0.45 * wear)
        c = c * (0.92 + 0.08 * smooth(0.4, 0.6, wr))[:, None]
        rough = np.clip(rough + 0.06 * (fbm(P, 11.0, seed + 4, 2) - 0.5), 0.3, 1.0)
    elif kind == "leather":
        cr = ridged(P * np.array((1.0, 1.0, 1.6), np.float32), 22.0, seed)
        h += 0.0010 * (fbm(P, 30.0, seed + 1, 3) - 0.5) - 0.0006 * smooth(0.8, 0.95, cr)
        c = lum_jitter(base, P, 9.0, 0.12, seed)
        c = mix(c, (0.20, 0.15, 0.11), smooth(0.86, 0.97, cr) * 0.55 * wear)
        rub = smooth(0.55, 0.8, fbm(P, 5.0, seed + 6, 3)) * wear
        c = mix(c, c * 2.2 + np.array((0.03, 0.025, 0.02), np.float32), (rub * 0.35 + edge * 0.5))
        rough = np.clip(rough - 0.2 * rub + 0.12 * smooth(0.85, 0.97, cr), 0.25, 0.9)
    elif kind in ("plastic", "hardshell"):
        c = lum_jitter(base, P, 6.0, 0.06, seed)
        sc = scratches(P, seed + 3) + scratches(P[:, [2, 0, 1]], seed + 9, 80.0)
        sc = np.clip(sc, 0, 1)
        c = mix(c, c * 2.4 + 0.07, sc * 0.6 * wear)
        h -= 0.00012 * sc
        c = mix(c, c * 1.8 + 0.05, edge * 0.6 * wear)
        scuff = smooth(0.62, 0.8, fbm(P, 8.0, seed + 5, 4))
        c = mix(c, DUST * 0.6, scuff * 0.35 * dirt)
        rough = np.clip(rough + 0.25 * scuff + 0.15 * sc, 0.2, 0.95)
        h += 0.00015 * (fbm(P, 40.0, seed + 8, 2) - 0.5)
    elif kind == "paint_plastic":  # painted hard hat shell
        c = lum_jitter(base, P, 5.0, 0.07, seed)
        sc = np.clip(scratches(P, seed + 3, 55.0, 0.84) + scratches(P[:, [1, 2, 0]], seed + 11, 70.0, 0.85), 0, 1)
        c = mix(c, (0.82, 0.80, 0.74), sc * 0.55 * wear)
        chip = smooth(0.78, 0.82, fbm(P, 14.0, seed + 7, 3))
        c = mix(c, (0.65, 0.63, 0.58), chip * 0.8 * wear)
        h -= 0.0002 * chip + 0.00012 * sc
        c = mix(c, c * 0.45, edge * 0.5)
        grime = smooth(0.5, 0.85, fbm(P, 6.0, seed + 5, 4)) * dirt
        c = mix(c, GRIME, grime * 0.45)
        rough = np.clip(rough + 0.3 * grime + 0.1 * sc, 0.2, 0.95)
    elif kind in ("metal", "steel"):
        c = lum_jitter(base, P, 12.0, 0.15, seed)
        rust = smooth(0.52, 0.72, fbm(P, 7.0, seed + 2, 4)) * float(spec.get("rust", 0.5))
        rcol = np.array((0.30, 0.12, 0.05), np.float32) * (0.7 + 0.6 * fbm(P, 40.0, seed + 3, 2))[:, None]
        c = mix(c, rcol, rust)
        sc = np.clip(scratches(P, seed + 4, 70.0, 0.83) + scratches(P[:, [2, 1, 0]], seed + 5, 90.0, 0.85), 0, 1)
        c = mix(c, (0.62, 0.62, 0.60), sc * 0.7 * (1 - rust))
        metal = np.clip(metal * (1.0 - rust * 1.1), 0, 1)
        rough = np.clip(rough + 0.45 * rust - 0.15 * sc, 0.15, 1.0)
        h += 0.0004 * (fbm(P, 25.0, seed + 6, 3) - 0.5) + 0.0004 * rust * fbm(P, 60.0, seed + 7, 2) - 0.0001 * sc
        c = mix(c, GRIME, edge * 0.4)
    elif kind == "rubber":
        c = lum_jitter(base, P, 8.0, 0.08, seed)
        rough = np.clip(rough + 0.08 * (fbm(P, 9.0, seed + 2, 2) - 0.5), 0.2, 1.0)
        h += 0.0003 * (fbm(P, 30.0, seed + 3, 2) - 0.5)
    elif kind == "visor":
        c = base
    elif kind == "foam":
        c = lum_jitter(base, P, 20.0, 0.15, seed)
        h += 0.0004 * (fbm(P, 90.0, seed + 1, 2) - 0.5)
    else:
        c = base
    # Dust and mud low down; general grime in hollows.
    if kind not in ("visor",):
        grime = (1.0 - ao) * float(spec.get("ao_dirt", 0.6))
        c = c * (1.0 - 0.55 * np.clip(1.0 - ao, 0, 1))[:, None]
        c = mix(c, GRIME, grime * 0.3)
        low = smooth(float(spec.get("mud_z", 0.35)), 0.0, z) * dirt
        mud = low * smooth(0.35, 0.65, fbm(P, 6.0, seed + 12, 4))
        c = mix(c, DIRT * 0.8, mud * 0.75)
        dust = smooth(0.55, 0.85, fbm(P, 3.5, seed + 13, 3)) * 0.25 * dirt
        c = mix(c, DUST, dust)
        rough = np.clip(rough + mud * 0.15, 0, 1)
    return c, rough, metal, h


def bake_and_material(ob, gid, parts_spec, size=512, nrm_size=None, ao_trees=(), visor_parts=("visor",), nrm_strength=1.0,
                      painter=None):
    """UV-packs the piece, paints every part and gives it one opaque material (and a clear one for a visor)."""
    me = ob.data
    slot_parts = [m.name[5:] if m and m.name.startswith("part:") else "cloth" for m in me.materials]
    # Patch coordinates from the build ("UVMap"), per loop.
    if "UVMap" in me.uv_layers:
        puv = np.zeros(len(me.loops) * 2, np.float32)
        me.uv_layers["UVMap"].data.foreach_get("uv", puv)
        puv = puv.reshape(-1, 2)
    else:
        puv = np.zeros((len(me.loops), 2), np.float32)
    smart_uv(ob)
    co, _ = arrays(ob)
    nor, _ = vert_normals(ob)
    print("  ao...")
    ao = vertex_ao(ob, ao_trees)
    bd = boundary_distance(ob)
    pid, va, la = rasterize(ob, size, {"P": co, "N": nor, "ao": ao, "bd": bd}, {"puv": puv})
    filled = pid >= 0
    col = np.zeros((size, size, 3), np.float32)
    orm = np.zeros((size, size, 3), np.float32)
    hgt = np.zeros((size, size), np.float32)
    orm[..., 0] = 1.0
    for k, pname in enumerate(slot_parts):
        where = pid == k
        if not where.any() or pname in visor_parts:
            continue
        spec = parts_spec.get(pname, parts_spec.get("default"))
        P, N, A, B, U = va["P"][where], va["N"][where], va["ao"][where], va["bd"][where], la["puv"][where]
        if painter is not None and painter(pname, spec, P, N, A, B, U) is not None:
            c, r, m, h = painter(pname, spec, P, N, A, B, U)
        else:
            c, r, m, h = paint_part(spec["kind"], P, N, A, B, U, spec, 1000 + 17 * k)
            extra = spec.get("extra")
            if extra:
                c, r, m, h = extra(P, N, A, B, U, c, r, m, h)
        col[where], orm[where, 1], orm[where, 2], hgt[where] = c, r, m, h
    col = dilate(col, filled, 10)
    orm = dilate(orm, filled, 10)
    # Texel size in metres, from the mesh area over the UV area actually used.
    me.calc_loop_triangles()
    area = sum(t.area for t in me.loop_triangles)
    uv_area = filled.mean()
    texel = math.sqrt(area / max(uv_area * size * size, 1))
    nrm = height_to_normal(hgt, filled, texel, 1.0)
    nrm = dilate(nrm, filled, 10)
    if nrm_size and nrm_size < size:
        step = size // nrm_size
        v = (nrm * 2.0 - 1.0).reshape(nrm_size, step, nrm_size, step, 3).mean(axis=(1, 3))
        v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-6)
        nrm = v * 0.5 + 0.5
    ci = save_jpg("gear_%s_col" % gid, col, 90)
    oi = save_jpg("gear_%s_orm" % gid, orm, 90, True)
    ni = save_jpg("gear_%s_nrm" % gid, nrm, 92, True)
    mat = pbr_material("gear_" + gid, ci, oi, ni, nrm_strength)
    mats = [mat]
    vis = None
    if any(p in visor_parts for p in slot_parts):
        vspec = parts_spec.get("visor", {"color": (0.6, 0.65, 0.7), "alpha": 0.28})
        vis = pbr_material("gear_%s_visor" % gid, None, None, None, alpha=vspec.get("alpha", 0.28), rough=0.08,
                           tint=vspec["color"])
        mats.append(vis)
    idx = [1 if p in visor_parts else 0 for p in slot_parts]
    new_index = [idx[p.material_index] for p in me.polygons]
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    for p, k in zip(me.polygons, new_index):
        p.material_index = k
    # Only the atlas UV is exported.
    for uvl in list(me.uv_layers):
        if uvl.name != "atlas":
            me.uv_layers.remove(uvl)
    me.uv_layers["atlas"].name = "UVMap"
    return col


# ---------------------------------------------------------------- finish and export

def finish(arm, ob, gid):
    ob.name = ob.data.name = "gear_" + gid
    ob.parent = arm
    ob.matrix_parent_inverse = Matrix.Identity(4)
    for m in list(ob.modifiers):
        ob.modifiers.remove(m)
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    clean_groups(ob)
    zero = [v.index for v in ob.data.vertices if not any(g.weight > 1e-4 for g in v.groups)]
    if zero:
        raise RuntimeError("%s: %d unweighted vertices" % (gid, len(zero)))
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def export(arm, gid):
    path = os.path.join(OUT_DIR, "gear_%s.glb" % gid)
    os.makedirs(OUT_DIR, exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o == arm or (o.type == "MESH" and o.parent == arm and o.name.startswith("gear_")))
    bh.set_action(arm, None)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_skins=True, export_morph=True, export_yup=True, export_apply=False,
                              export_def_bones=False, export_image_format="JPEG", export_jpeg_quality=88,
                              export_tangents=False)
    print("EXPORTED", path, os.path.getsize(path))
    return path


def joint_margin(base, elbow=0.008, knee=0.006, armpit=0.006, crotch=0.006):
    """Extra clearance where joints fold and skinning squeezes the layers together."""
    def f(co):
        m = base
        ax = abs(float(co[0]))
        z = float(co[2])
        if z > 1.30 and 0.36 < ax < 0.60:
            m += elbow * max(0.0, 1.0 - abs(ax - 0.47) / 0.11)
        if z > 1.28 and 0.13 < ax < 0.30:
            m += armpit * max(0.0, 1.0 - abs(ax - 0.21) / 0.08)
        if 0.38 < z < 0.64:
            m += knee * max(0.0, 1.0 - abs(z - 0.51) / 0.13)
        if 0.80 < z < 1.00 and ax < 0.16:
            m += crotch * max(0.0, 1.0 - abs(z - 0.88) / 0.10)
        return m
    return f


def get_weights(ob):
    names = [g.name for g in ob.vertex_groups]
    W = np.zeros((len(ob.data.vertices), len(names)), np.float32)
    for v in ob.data.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    return W, names


def set_weights(ob, W, names):
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    W = W / np.maximum(W.sum(1, keepdims=True), 1e-9)
    groups = [ob.vertex_groups.new(name=n) for n in names]
    for k, g in enumerate(groups):
        idx = np.where(W[:, k] > 1e-4)[0]
        for i in idx:
            g.add([int(i)], float(W[i, k]), "REPLACE")
    clean_groups(ob)


def smooth_weights(ob, region, iters=6, f=0.5):
    """Diffuses the skin weights over the mesh where region(co) > 0 (0..1): a thick layer bends over a joint more
    gently, so it does not fold in further than the thin layers under it."""
    W, names = get_weights(ob)
    co, ed = arrays(ob)
    r = np.array([region(c) for c in co], np.float32)
    for _ in range(iters):
        m = neighbour_mean(W, ed, len(co))
        W = W + (m - W) * (f * r)[:, None]
    set_weights(ob, W, names)


def limit_influences(ob, k=4):
    W, names = get_weights(ob)
    if W.shape[1] > k:
        idx = np.argsort(-W, axis=1)[:, k:]
        np.put_along_axis(W, idx, 0.0, axis=1)
    set_weights(ob, W, names)
