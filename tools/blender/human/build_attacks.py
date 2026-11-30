"""Interior 0.79: the infected's attack clips (attack_clips.py) -> zombie_attack_anims.glb (the town rig + the new clips).

  blender -b --factory-startup --python tools/blender/human/build_attacks.py -- [clips] [export] [preview] [only=a+b]

  clips     bake the clips: the town ones on the town rig, the Berserker's like berserker_clips.py (on the town body),
            Doctor Lucky's on lucky.glb's own rig and Heavy-arm's on heavyarm.glb's (their arms are longer: the
            rotations are what carries over; the root's move is stored at town size, as Skeleton3D.motion_scale wants)
  export    -> game/assets/characters/zombies/zombie_attack_anims.glb (zombie_anims.glb and the specials' own files
            are never touched)
  preview   the exported clips played on the real bodies the way the game plays them (local rotations, the root's
            move x the body's scale): a contact sheet per clip -> work/v79/attacks/sheet_<clip>.png, and the contacts
            measured on the bodies' meshes -> work/v79/attacks/clips.json
  only=     a subset (clip names joined by +); with `export` use out=<path> too, or the game's file holds only those
  out=      another glb path (default the game's)
  ref=      preview: existing clips to show on their bodies for comparison (e.g. ref=dual_1+lucky_swipe)
  quick     preview: side view only, smaller tiles
"""
import json
import os
import shutil
import subprocess
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_human as bh

ROOT = bh.ROOT
ZDIR = os.path.join(ROOT, "game", "assets", "characters", "zombies")
OUT = os.path.join(ZDIR, "zombie_attack_anims.glb")
WORK = os.path.join(ROOT, "work", "v79", "attacks")
SHEET_TOOL = os.path.join(ROOT, "tools", "blender", "contact_sheet.py")

# The bodies the clips are shown on, their size in the game (Skeleton3D.motion_scale) and the clips they live with.
BODIES = {
    "town": dict(glb=os.path.join(ZDIR, "z_obrero.glb"), scale=1.0, anims=os.path.join(ZDIR, "zombie_anims.glb")),
    "berserker": dict(glb=os.path.join(ZDIR, "z_rip_berserker.glb"), scale=1.0,
                      anims=os.path.join(ZDIR, "berserker_anims.glb")),
    "lucky": dict(glb=os.path.join(ZDIR, "lucky.glb"), scale=1.12, anims=os.path.join(ZDIR, "lucky_anims.glb")),
    "heavy": dict(glb=os.path.join(ZDIR, "heavyarm.glb"), scale=1.25, anims=os.path.join(ZDIR, "heavyarm_anims.glb")),
}
VICTIM_Y = -1.05       # where the target stands on the sheets (a standing adult, 1.75 m; the near end of 1.0-1.3)


def opt(a, key, default=None):
    for x in a:
        if x.startswith(key + "="):
            return x[len(key) + 1:]
    return default


# ---------------------------------------------------------------- importing

def import_glb(path):
    before = set(bpy.data.objects)
    acts = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    return new, [act for act in bpy.data.actions if act not in acts]


def load_body(path):
    """The armature and every mesh skinned to it (the importer's bone-display spheres dropped, its clips too)."""
    objs, acts = import_glb(path)
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and o.parent == arm]
    for o in objs:
        if o is not arm and o not in meshes:
            bpy.data.objects.remove(o, do_unlink=True)
    for act in acts:
        bpy.data.actions.remove(act)
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm, meshes


def clip_name(act):
    nm = act.name
    return nm.split("|")[-1] if "|" in nm else nm


def load_clips(path, names=None):
    """The clips of an anims glb on their own hidden armature: ({name: action}, armature)."""
    objs, acts = import_glb(path)
    arm = next(o for o in objs if o.type == "ARMATURE")
    for o in objs:
        if o is not arm:
            bpy.data.objects.remove(o, do_unlink=True)
    arm.hide_render = True
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    found = {}
    for act in acts:
        found.setdefault(clip_name(act), act)
    if names is None:
        return found, arm
    out = {}
    for want in names:
        hit = [act for n, act in found.items() if n == want] or \
              [act for n, act in sorted(found.items()) if n.startswith(want)]
        if hit:
            out[want] = hit[0]
    return out, arm


def set_action(arm, act):
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = act
    if act is not None and len(act.slots):
        ad.action_slot = act.slots[0]


def copy_pose(src, dst, scale):
    """What the game does with a shared clip: each bone's local rotation as it is, the root's move x the body's size
    (Skeleton3D.motion_scale); every other bone keeps its own rest offset (its constant position track is dropped on
    import: animation/remove_immutable_tracks)."""
    for pb in src.pose.bones:
        q = dst.pose.bones.get(pb.name)
        if q is None:
            continue
        q.rotation_mode = "QUATERNION"
        q.rotation_quaternion = pb.rotation_quaternion
        q.location = pb.location * scale if pb.name in ("root", "hips") else Vector((0.0, 0.0, 0.0))


# ---------------------------------------------------------------- the scene for the sheets

def mat(name, color, rough=0.8, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1.0)
    p.inputs["Roughness"].default_value = rough
    if emit:
        p.inputs["Emission Color"].default_value = (*color, 1.0)
        p.inputs["Emission Strength"].default_value = emit
    return m


def floor_grid():
    """A 0.5 m checker floor with a bright line across at the origin and every metre ahead."""
    bpy.ops.mesh.primitive_plane_add(size=12.0, location=(0.0, 0.0, 0.0))
    fl = bpy.context.active_object
    fl.name = "Floor"
    m = bpy.data.materials.new("Floor")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Roughness"].default_value = 0.9
    tex = nt.nodes.new("ShaderNodeTexChecker")
    tex.inputs["Scale"].default_value = 24.0
    tex.inputs["Color1"].default_value = (0.44, 0.44, 0.42, 1.0)
    tex.inputs["Color2"].default_value = (0.31, 0.31, 0.30, 1.0)
    nt.links.new(tex.outputs["Color"], p.inputs["Base Color"])
    fl.data.materials.append(m)
    lines = mat("Marks", (0.9, 0.78, 0.2), emit=0.8)
    for y in (0.0, -1.0, -2.0):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, y, 0.001))
        ob = bpy.context.active_object
        ob.scale = (2.4, 0.012, 0.002)
        ob.data.materials.append(lines)


def victim(at_y):
    """A wire mannequin where the target stands: legs, torso, neck and head of a 1.75 m adult."""
    wire = mat("Victim", (0.95, 0.45, 0.15), emit=1.5)
    parts = []
    for z0, z1, r in ((0.0, 0.88, 0.14), (0.88, 1.47, 0.17), (1.47, 1.55, 0.06)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=z1 - z0, location=(0.0, at_y, (z0 + z1) / 2))
        parts.append(bpy.context.active_object)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.11, location=(0.0, at_y, 1.64))
    parts.append(bpy.context.active_object)
    for ob in parts:
        ob.name = "Victim"
        w = ob.modifiers.new("w", "WIREFRAME")
        w.thickness = 0.005
        ob.data.materials.append(wire)
    return parts


VIEWS = {
    # (eye, look, lens) for a figure ~1.8 m tall facing -Y with its target ~1.15 m ahead; scaled by the body's size
    "side": ((3.7, -0.45, 1.0), (0.0, -0.45, 0.86), 44),
    "q": ((2.5, -3.2, 1.65), (0.0, -0.4, 0.84), 44),
}


def shoot(cam, path, view, s):
    eye, look, lens = VIEWS[view]
    bh.shoot(cam, path, tuple(c * s for c in eye), tuple(c * s for c in look), lens=lens)


def compose(tiles, out, cols, tw):
    """The tiles into one sheet with tools/blender/contact_sheet.py (PIL, outside Blender)."""
    lst = os.path.splitext(out)[0] + ".txt"
    with open(lst, "w", encoding="utf-8") as fh:
        for p, label in tiles:
            fh.write("%s\t%s\n" % (p, label))
    py = shutil.which("python") or shutil.which("python3")
    if py is None:
        print("NO PYTHON for the sheet; tiles listed in", lst)
        return
    subprocess.run([py, SHEET_TOOL, lst, out, str(cols), str(tw)], check=False)


# ---------------------------------------------------------------- measuring a blow on the drawn body

class Parts:
    """Per mesh, the vertices of each bone (weight over a half), so a blow is measured on what is drawn."""

    def __init__(self, meshes):
        self.meshes = meshes
        self.idx = []
        for ob in meshes:
            names = {g.index: g.name for g in ob.vertex_groups}
            n = len(ob.data.vertices)
            w = {}
            for v in ob.data.vertices:
                for g in v.groups:
                    if g.weight > 0.5:
                        w.setdefault(names[g.group], []).append(v.index)
            self.idx.append({k: np.array(v, np.int64) for k, v in w.items()})

    def points(self, bones):
        deps = bpy.context.evaluated_depsgraph_get()
        out = []
        for ob, groups in zip(self.meshes, self.idx):
            sel = [groups[b] for b in bones if b in groups]
            if not sel:
                continue
            ev = ob.evaluated_get(deps)
            me = ev.to_mesh()
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            ev.to_mesh_clear()
            co = co.reshape(-1, 3) @ np.array(ob.matrix_world.to_3x3(), np.float32).T + \
                np.array(ob.matrix_world.translation, np.float32)
            out.append(co[np.concatenate(sel)])
        return np.concatenate(out) if out else np.zeros((0, 3), np.float32)

    def lowest(self, bones):
        p = self.points(bones)
        return float(p[:, 2].min()) if len(p) else 9.0


def contact(parts, bones, direction):
    """The point of the striking part furthest along the blow's direction: (reach ahead, height)."""
    p = parts.points(bones)
    d = np.array(direction, np.float32)
    d /= np.linalg.norm(d)
    k = int(np.argmax(p @ d))
    return round(float(-p[k, 1]), 3), round(float(p[k, 2]), 3)


# ---------------------------------------------------------------- the preview

def preview(out, only, refs, a):
    import attack_clips as ac
    bh.reset()
    os.makedirs(WORK, exist_ok=True)
    quick = "quick" in a
    floor_grid()
    victim(VICTIM_Y)
    cam = bh.setup_render((300, 330) if quick else (360, 400))
    names = [c["clip"] for c in ac.CLIPS if only is None or c["clip"] in only]
    clips, src = load_clips(out, names) if names else ({}, None)
    jobs = [(name, ac.INFO[name], clips.get(name), src) for name in names]
    # Existing clips to compare with: from their own files.
    for r in (refs.split("+") if refs else []):
        for kind, b in BODIES.items():
            got, rsrc = load_clips(b["anims"], [r])
            if r in got:
                jobs.append((r, dict(clip=r, kind=kind, hits=[], strike=None), got[r], rsrc))
                break
            bpy.data.objects.remove(rsrc, do_unlink=True)
    bodies = {}
    for name, info, act, s in jobs:
        kind = info["kind"]
        if kind not in bodies:
            arm, meshes = load_body(BODIES[kind]["glb"])
            bodies[kind] = (arm, meshes, Parts(meshes))
    facts_path = os.path.join(WORK, "clips.json")
    facts = {}
    if os.path.exists(facts_path):
        for row in json.load(open(facts_path)):
            facts[row["clip"]] = row
    scn = bpy.context.scene
    for name, info, act, s in jobs:
        if act is None:
            print("MISSING", name)
            continue
        kind = info["kind"]
        scale = BODIES[kind]["scale"]
        for k, (arm, meshes, _p) in bodies.items():
            for ob in [arm] + meshes:
                ob.hide_render = k != kind
        arm, meshes, parts = bodies[kind]
        set_action(s, act)
        f0, f1 = (int(round(x)) for x in act.frame_range)

        def at(f):
            scn.frame_set(f)
            copy_pose(s, arm, scale)
            bpy.context.view_layer.update()

        hits = [int(round(h * ac.FPS)) for h in info.get("hits", [])]
        # Frames: the start, the wind-up, every hit, the follow-through and the end (6-8).
        picks = ac.sheet_frames(info, f0, f1)
        tiles = []
        for view in (("side",) if quick else ("side", "q")):
            for f in picks:
                at(f)
                path = os.path.join(WORK, "tiles", "%s_%03d_%s.png" % (name, f, view))
                os.makedirs(os.path.dirname(path), exist_ok=True)
                shoot(cam, path, view, scale)
                mark = "  HIT" if f in hits else ""
                tiles.append((path, "%s  f%d  %.2f s  %s%s" % (name, f, f / ac.FPS, view, mark)))
        compose(tiles, os.path.join(WORK, "sheet_%s.png" % name), len(picks), 300 if quick else 330)
        if info.get("strike") is None:
            continue
        # The blow measured on the drawn body, the floor contact of the feet over the whole clip.
        bones, direction = info["strike"]
        row = dict(clip=name, length=round((f1 - f0) / ac.FPS, 3), hit=info["hits"][0], **{"for": kind})
        pts = []
        for h in hits:
            at(h)
            pts.append(contact(parts, bones, direction))
        if len(hits) > 1:
            row["hits"] = list(info["hits"])
            row["hit_points"] = [{"reach": r, "height": z} for r, z in pts]
        row["reach"] = max(r for r, _z in pts)
        row["height"] = round(sum(z for _r, z in pts) / len(pts), 3)
        feet = []
        for f in range(f0, f1 + 1):
            at(f)
            feet.append([parts.lowest(["foot.L", "toe.L"]), parts.lowest(["foot.R", "toe.R"])])
        feet = np.array(feet)
        row["feet_lowest_z"] = [round(float(feet.min()), 3), round(float(feet.max()), 3)]
        facts[name] = row
        print("FACTS", row)
    order = [c["clip"] for c in ac.CLIPS]
    rows = [facts[n] for n in order if n in facts]
    with open(facts_path, "w") as fh:
        json.dump(rows, fh, indent=1)
    print("WROTE", facts_path, len(rows))


def main():
    a = bh.args()
    out = opt(a, "out", OUT)
    only = opt(a, "only")
    only = only.split("+") if only else None
    if "clips" in a:
        import attack_clips
        attack_clips.build(out, only, "export" in a, "dump" in a)
    if "preview" in a:
        preview(out, only, opt(a, "ref"), a)


if __name__ == "__main__":
    main()
