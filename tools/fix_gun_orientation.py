"""0.84: turn a weapon model's mesh over on its bore (and level it) inside its .glb, and put its sockets back on the
turned shape. Made for the Gausser Double-Barrel, which came in upside down (grip hooking up, fore-end on top) and
tilted 6 degrees down at the muzzle; the owner saw it upside down in a squadmate's hands.

    python -I tools/fix_gun_orientation.py game/assets/models/guns/gausser_db.glb --roll=180 --pitch=auto [--dry]

The mesh node gets the turn (its vertices are not rewritten). The sockets (muzzle, grip_r, grip_l, butt, rear_sight,
front_sight, eject, bolt_handle, mag) are found again on the turned shape: the muzzle at the middle of the barrels'
end (the bore at y = 0), the gun hand's grip in the middle of the pistol grip, the support hand's under the fore-end,
the butt at the grip's end, the sights on the rib. Prints the old and new sockets. Afterwards: re-import the model,
re-measure its sights (tests/sight_measure.gd --only=<id>) and its mounts (tests/gun_mounts_dump.gd).
"""
import json
import math
import struct
import sys


def quat_mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz)


def rot(q, v):
    x, y, z, w = q
    vx, vy, vz = v
    # q * v * q^-1
    tx = 2 * (y * vz - z * vy)
    ty = 2 * (z * vx - x * vz)
    tz = 2 * (x * vy - y * vx)
    return (vx + w * tx + (y * tz - z * ty), vy + w * ty + (z * tx - x * tz), vz + w * tz + (x * ty - y * tx))


def main():
    path = sys.argv[1]
    opts = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in sys.argv[2:] if a.startswith("--"))
    roll = math.radians(float(opts.get("roll", 180)))
    data = open(path, "rb").read()
    jlen = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + jlen])
    bin_chunk = data[20 + jlen:]
    binstart = 20 + jlen + 8
    mesh_node = next(i for i, n in enumerate(j["nodes"]) if "mesh" in n)
    pts = []
    for pr in j["meshes"][j["nodes"][mesh_node]["mesh"]]["primitives"]:
        acc = j["accessors"][pr["attributes"]["POSITION"]]
        bv = j["bufferViews"][acc["bufferView"]]
        off = binstart + bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        st = bv.get("byteStride", 12)
        for i in range(acc["count"]):
            pts.append(struct.unpack("<3f", data[off + i * st:off + i * st + 12]))
    q_roll = (0.0, 0.0, math.sin(roll / 2), math.cos(roll / 2))
    turned = [rot(q_roll, p) for p in pts]

    def axis_slope(P):
        # The barrels' middle line: the mid of the top and bottom along the front 60% of the gun.
        zmin = min(p[2] for p in P)
        zmax = max(p[2] for p in P)
        xs, ys = [], []
        z = zmin + .02
        while z < zmin + .6 * (zmax - zmin):
            band = [p[1] for p in P if abs(p[2] - z) < .02]
            if band:
                xs.append(z)
                ys.append((min(band) + max(band)) * .5)
            z += .04
        n = len(xs)
        mx = sum(xs) / n
        my = sum(ys) / n
        return sum((a - mx) * (b - my) for a, b in zip(xs, ys)) / sum((a - mx) ** 2 for a in xs)

    pitch = 0.0
    if opts.get("pitch", "auto") == "auto":
        # dy/dz of the barrels' line: rotating about +X by atan(slope) levels it (z forward is -z here).
        pitch = math.atan(axis_slope(turned))
    else:
        pitch = math.radians(float(opts["pitch"]))
    q_pitch = (math.sin(pitch / 2), 0.0, 0.0, math.cos(pitch / 2))
    q = quat_mul(q_pitch, q_roll)
    turned = [rot(q, p) for p in pts]
    zmin = min(p[2] for p in turned)
    zmax = max(p[2] for p in turned)
    end = [p for p in turned if p[2] < zmin + .012]
    bore_y = (min(p[1] for p in end) + max(p[1] for p in end)) * .5
    turned = [(p[0], p[1] - bore_y, p[2]) for p in turned]
    shift = (0.0, -bore_y, 0.0)

    # (Long straight parts have vertices only at their ends: the shape is sampled along every triangle's edges.)
    samples = []
    for pr in j["meshes"][j["nodes"][mesh_node]["mesh"]]["primitives"]:
        acc = j["accessors"][pr["indices"]]
        bv = j["bufferViews"][acc["bufferView"]]
        off = binstart + bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        fmt = {5121: "B", 5123: "H", 5125: "I"}[acc["componentType"]]
        size = struct.calcsize(fmt)
        idx = [struct.unpack("<" + fmt, data[off + i * size:off + i * size + size])[0] for i in range(acc["count"])]
        for k in range(0, len(idx) - 2, 3):
            tri = [turned[idx[k]], turned[idx[k + 1]], turned[idx[k + 2]]]
            for a_, b_ in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
                for t in range(9):
                    f = t / 8
                    samples.append(tuple(a_[i] + (b_[i] - a_[i]) * f for i in range(3)))

    def band(z0, z1):
        return [p for p in samples if z0 <= p[2] <= z1]

    def top_at(z, dz=.015):
        b = band(z - dz, z + dz)
        return max(p[1] for p in b) if b else 0.0

    def bottom_at(z, dz=.015):
        b = band(z - dz, z + dz)
        return min(p[1] for p in b) if b else 0.0

    grip_z = zmax - .07
    g = band(grip_z - .02, grip_z + .02)
    grip_y = (min(p[1] for p in g) + max(p[1] for p in g)) * .5
    butt_b = band(zmax - .02, zmax)
    butt_y = (min(p[1] for p in butt_b) + max(p[1] for p in butt_b)) * .5
    fore_z = zmin + .38 * (zmax - zmin)
    new = {
        "muzzle": [0.0, 0.0, zmin],
        "grip_r": [0.0, grip_y, grip_z],
        "grip_l": [0.0, bottom_at(fore_z) + .012, fore_z],
        "butt": [0.0, butt_y, zmax],
        "rear_sight": [0.0, top_at(zmin + .78 * (zmax - zmin)) + .004, zmin + .78 * (zmax - zmin)],
        "front_sight": [0.0, top_at(zmin + .1) + .004, zmin + .1],
        "eject": [0.0, top_at(zmin + .7 * (zmax - zmin)), zmin + .7 * (zmax - zmin)],
        "bolt_handle": [0.0, top_at(zmin + .74 * (zmax - zmin)) + .01, zmin + .74 * (zmax - zmin)],
        "mag": [0.0, bottom_at(zmin + .7 * (zmax - zmin)), zmin + .7 * (zmax - zmin)],
    }
    print("pitch %.2f deg, bore moved %.4f" % (math.degrees(pitch), -bore_y))
    for i, n in enumerate(j["nodes"]):
        name = n.get("name")
        if name in new:
            print("%-12s %s -> %s" % (name, n.get("translation"), [round(v, 4) for v in new[name]]))
            if "dry" not in opts:
                n["translation"] = [float(v) for v in new[name]]
    node = j["nodes"][mesh_node]
    print("mesh node", node.get("name"), "rotation", [round(v, 5) for v in q], "translation", [round(v, 5) for v in shift])
    if "dry" in opts:
        return
    node["rotation"] = [float(v) for v in q]
    node["translation"] = [float(v) for v in shift]
    text = json.dumps(j, separators=(",", ":")).encode("utf-8")
    text += b" " * ((4 - len(text) % 4) % 4)
    out = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + len(bin_chunk)) + struct.pack("<I4s", len(text), b"JSON") + text + bin_chunk
    open(path, "wb").write(out)
    print("written", path, len(out))


if __name__ == "__main__":
    main()
