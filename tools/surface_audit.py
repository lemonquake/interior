"""0.74: reads tests/surface_audit.gd's dump and lists
  ZFIGHT  faces of two pieces in different materials drawn in the same plane, facing the same way, overlapping
          (they flicker), unless something else covers them;
  FLOAT   pieces (and models) touching nothing at all: no other piece, no model, nothing solid.
Grouped by the code line that laid them. Positions are street-local.

    python -I tools/surface_audit.py work/v75/surface.json [--place=Rip Room] [--all] [--tol=.0003] [--skip-down-below=.2]
"""
import json, math, sys
from collections import defaultdict

import numpy as np

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
args = [a for a in sys.argv[1:] if not a.startswith("--")]
opts = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in sys.argv[1:] if a.startswith("--"))
data = json.load(open(args[0], encoding="utf-8"))
O = np.array(data["origin"])
place = opts.get("place")


def obb(e, model=False):
    c = np.array(e["c"], float)
    B = np.array(e["b"], float).T  # columns: axes
    s = np.abs(np.array(e["s"], float)) * .5
    return c, B, s


items = []
for e in data["boxes"]:
    if place and e["place"] != place: continue
    if "vis" in opts and not e.get("vis", True): continue
    c, B, s = obb(e)
    items.append(dict(c=c, B=B, h=s, id=e["id"], who=e["who"], round=e["round"], phys=e["phys"], kind="box"))
for e in data["models"]:
    if place and e["place"] != place: continue
    c, B, s = obb(e)
    # Model axes may carry scale: normalise, scale the half sizes.
    n = np.linalg.norm(B, axis=0)
    n[n == 0] = 1
    B = B / n
    s = s * n
    items.append(dict(c=c, B=B, h=s, id="model", who="model " + e["name"], round=False, phys=e["phys"], kind="model"))
print("pieces", len(items))

# Spatial grid of world AABBs.
CELL = 2.0
grid = defaultdict(list)
aabb = []
for i, it in enumerate(items):
    ext = np.abs(it["B"]) @ it["h"]
    lo, hi = it["c"] - ext, it["c"] + ext
    aabb.append((lo, hi))
    for x in range(int(math.floor(lo[0] / CELL)), int(math.floor(hi[0] / CELL)) + 1):
        for y in range(int(math.floor(lo[1] / CELL)), int(math.floor(hi[1] / CELL)) + 1):
            for z in range(int(math.floor(lo[2] / CELL)), int(math.floor(hi[2] / CELL)) + 1):
                grid[(x, y, z)].append(i)


def near(i, pad=.05):
    lo, hi = aabb[i]
    out = set()
    for x in range(int(math.floor((lo[0] - pad) / CELL)), int(math.floor((hi[0] + pad) / CELL)) + 1):
        for y in range(int(math.floor((lo[1] - pad) / CELL)), int(math.floor((hi[1] + pad) / CELL)) + 1):
            for z in range(int(math.floor((lo[2] - pad) / CELL)), int(math.floor((hi[2] + pad) / CELL)) + 1):
                out.update(grid.get((x, y, z), ()))
    out.discard(i)
    return out


def overlap(a, b, pad=.03):
    """OBB-OBB separating axis test, both grown by pad."""
    A, B = a["B"], b["B"]
    ha, hb = a["h"] + pad, b["h"] + pad
    t = b["c"] - a["c"]
    axes = [A[:, k] for k in range(3)] + [B[:, k] for k in range(3)]
    for i in range(3):
        for j in range(3):
            cr = np.cross(A[:, i], B[:, j])
            if np.linalg.norm(cr) > 1e-6: axes.append(cr / np.linalg.norm(cr))
    for L in axes:
        ra = np.sum(ha * np.abs(A.T @ L))
        rb = np.sum(hb * np.abs(B.T @ L))
        if abs(t @ L) > ra + rb: return False
    return True


def inside(p, it, pad=-.002):
    d = it["B"].T @ (p - it["c"])
    return np.all(np.abs(d) <= it["h"] + pad)


def loc(p):
    return "(%.1f, %.1f, %.1f)" % tuple(p - O)


# ---------------------------------------------------------------- floating
floating = defaultdict(list)
for i, it in enumerate(items):
    if it["phys"]: continue
    if any(overlap(it, items[j]) for j in near(i)): continue
    floating[it["who"].split(" < ")[0] + " < " + " < ".join(it["who"].split(" < ")[1:3]) if it["kind"] == "box" else it["who"]].append(it)
print("\nFLOAT: %d pieces touching nothing, %d code lines" % (sum(len(v) for v in floating.values()), len(floating)))
for who, its in sorted(floating.items(), key=lambda kv: -len(kv[1])):
    print("  %3d  %s\n        e.g. %s" % (len(its), who, "; ".join("%s %s size %s" % (x["id"], loc(x["c"]), np.round(x["h"] * 2, 2).tolist()) for x in its[:None if "all" in opts else 3])))

# ---------------------------------------------------------------- z-fighting
faces = defaultdict(list)
for i, it in enumerate(items):
    if it["kind"] != "box" or it["round"]: continue
    for k in range(3):
        for sgn in (1, -1):
            n = it["B"][:, k] * sgn
            ctr = it["c"] + n * it["h"][k]
            u, v = [m for m in range(3) if m != k]
            if it["h"][u] < .004 or it["h"][v] < .004: continue
            # (0.76, `--skip-down-below=Y`: faces turned down within Y m over the street-local ground (y 0) are under the
            # ground they stand in, never seen.)
            if "skip-down-below" in opts and n[1] < -.9 and (ctr - O)[1] < float(opts["skip-down-below"]): continue
            d = float(n @ ctr)
            key = (tuple(np.round(n * 50).astype(int)), int(round(d / .004)))
            faces[key].append((i, ctr, n, it["B"][:, u], it["h"][u], it["B"][:, v], it["h"][v]))


def rect_overlap(f, g):
    """Overlap area (approx: SAT on the 2D rectangles; area of the projected box overlap) of two coplanar faces."""
    _, c1, n, u1, a1, v1, b1 = f
    _, c2, _, u2, a2, v2, b2 = g
    # 2D frame: f's own axes.
    P = lambda p: np.array([(p - c1) @ u1, (p - c1) @ v1])
    q = [P(c2 + su * u2 * a2 + sv * v2 * b2) for su in (-1, 1) for sv in (-1, 1)]
    q = np.array(q)
    # Separating axes: f's (x, y) and g's edges.
    axes = [np.array([1.0, 0]), np.array([0, 1.0])]
    for e in (q[1] - q[0], q[2] - q[0]):
        if np.linalg.norm(e) > 1e-9: axes.append(np.array([-e[1], e[0]]) / np.linalg.norm(e))
    p = np.array([[sx * a1, sy * b1] for sx in (-1, 1) for sy in (-1, 1)])
    w = []
    for L in axes:
        pa, qa = p @ L, q @ L
        lo, hi = max(pa.min(), qa.min()), min(pa.max(), qa.max())
        if hi - lo <= .01: return 0.0
        w.append(hi - lo)
    return w[0] * w[1]


fights = defaultdict(list)
done = set()
for key, fs in faces.items():
    cand = list(fs)
    for dk in (-1, 1):
        cand_other = faces.get((key[0], key[1] + dk), [])
        cand += [x for x in cand_other]
    if len(cand) < 2: continue
    for a in range(len(fs)):
        f = fs[a]
        for g in cand:
            if g[0] == f[0]: continue
            pair = (min(f[0], g[0]), max(f[0], g[0]))
            if pair in done: continue
            ia, ib = items[f[0]], items[g[0]]
            if ia["id"] == ib["id"]: continue
            if abs((g[1] - f[1]) @ f[2]) > float(opts.get("tol", ".0003")): continue
            area = rect_overlap(f, g)
            if area < .0025: continue
            done.add(pair)
            # Covered by a third piece just in front of the faces' middle (both buried in a wall)?
            mid = (f[1] + g[1]) * .5 + f[2] * .01
            if any(inside(mid, items[j]) for j in near(f[0]) | near(g[0]) if j not in pair): continue
            k1 = ia["who"].split(" < ")[:3]
            k2 = ib["who"].split(" < ")[:3]
            fights[" < ".join(k1[1:3]) + "  vs  " + " < ".join(k2[1:3])].append((ia, ib, area, f[1]))
print("\nZFIGHT: %d face pairs, %d code pairs" % (sum(len(v) for v in fights.values()), len(fights)))
for who, fl in sorted(fights.items(), key=lambda kv: -sum(x[2] for x in kv[1])):
    print("  %3d  %.2f m2  %s\n        e.g. %s" % (len(fl), sum(x[2] for x in fl), who, "; ".join("%s/%s at %s %.2f m2" % (a["id"], b["id"], loc(p), ar) for a, b, ar, p in fl[:None if "all" in opts else 3])))
