"""Interior 0.75: the Berserker, the Rip Room's feral runner (floors 3 to 5): on all fours, leaping, clinging to walls.

  blender -b --factory-startup --python tools/blender/human/build_berserker.py -- [clips] [export] [preview]

  clips     his own clips on the 1x town rig (berserker_clips.py); with `export` -> berserker_anims.glb (rig + clips)
  preview   the exported clips played on the exported body (z_rip_berserker.glb): the contacts measured on his own
            mesh, frames of every clip (side and three-quarter, floor plane in) and the body -> work/v75/berserker/

The body is a town variant like any other (build_zombies.py VARIANTS[92] "rip_berserker"):
  blender -b --factory-startup --python tools/blender/human/build_zombies.py -- export preview noanims only=rip_berserker
"""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_human as bh

ROOT = bh.ROOT
OUT_DIR = os.path.join(ROOT, "game", "assets", "characters", "zombies")
WORK = os.path.join(ROOT, "work", "v75", "berserker")
ANIMS = os.path.join(OUT_DIR, "berserker_anims.glb")
BODY = os.path.join(OUT_DIR, "z_rip_berserker.glb")


def build_clips(a):
    import build_heavyarm as ha
    import berserker_clips
    bh.reset()
    arm, body = ha.load_rig(berserker_clips.BASES)
    made, facts = berserker_clips.make_all(arm, body)
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "clips.json"), "w") as f:
        json.dump(facts, f, indent=1)
    print("CLIPS", {k: (v["length"], v["loop"]) for k, v in facts.items()})
    if "export" in a:
        keep = {act.name for act in made}
        for act in list(bpy.data.actions):
            if act.name not in keep:
                bpy.data.actions.remove(act)
        ha.export(arm, ANIMS, True)


# ---------------------------------------------------------------- preview: the exported files, played together

def import_glb(path):
    before = set(bpy.data.objects)
    acts = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    return new, [act for act in bpy.data.actions if act not in acts]


def floor_and_marks():
    bpy.ops.mesh.primitive_plane_add(size=8.0, location=(0.0, 0.0, 0.0))
    fl = bpy.context.active_object
    fl.name = "Floor"
    m = bpy.data.materials.new("Floor")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Roughness"].default_value = 0.9
    tex = nt.nodes.new("ShaderNodeTexChecker")
    tex.inputs["Scale"].default_value = 16.0
    tex.inputs["Color1"].default_value = (0.42, 0.42, 0.40, 1.0)
    tex.inputs["Color2"].default_value = (0.30, 0.30, 0.29, 1.0)
    nt.links.new(tex.outputs["Color"], p.inputs["Base Color"])
    fl.data.materials.append(m)
    return fl


def preview(a):
    bh.reset()
    os.makedirs(WORK, exist_ok=True)
    objs, _ = import_glb(BODY)
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH" and o.parent == arm)
    for o in objs:
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)     # the importer's bone-display sphere
    bpy.context.view_layer.update()
    aobjs, acts = import_glb(ANIMS)
    for o in aobjs:
        bpy.data.objects.remove(o, do_unlink=True)
    clips = {}
    for act in acts:
        nm = act.name.split("|")[-1] if "|" in act.name else act.name
        for want in ("bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_land", "bz_swipe", "bz_hit", "bz_cling", "bz_crawl"):
            if nm.startswith(want):
                clips[want] = act
    print("IMPORTED CLIPS", {k: v.name for k, v in clips.items()})
    # Vertex sets for the contacts, on his own (dressed) mesh.
    names = {g.index: g.name for g in body.vertex_groups}
    n = len(body.data.vertices)
    w = {}
    for v in body.data.vertices:
        for g in v.groups:
            w.setdefault(names[g.group], np.zeros(n, np.float32))[v.index] = g.weight
    zero = np.zeros(n, np.float32)
    ends = {}
    for s in "LR":
        ends["hand." + s] = np.where(w.get("hand." + s, zero) > 0.05)[0]
        ends["foot." + s] = np.where(w.get("foot." + s, zero) + w.get("toe." + s, zero) > 0.05)[0]
    others = np.ones(n, bool)
    for idx in ends.values():
        others[idx] = False

    ad = arm.animation_data or arm.animation_data_create()
    report = {}
    order = ["bz_idle", "bz_run", "bz_wind", "bz_leap", "bz_land", "bz_swipe", "bz_hit", "bz_cling", "bz_crawl"]
    for name in order:
        act = clips.get(name)
        if act is None:
            print("MISSING", name)
            continue
        ad.action = act
        if len(act.slots) and ad.action_slot is None:
            ad.action_slot = act.slots[0]
        elif len(act.slots):
            ad.action_slot = act.slots[0]
        f0, f1 = (int(round(x)) for x in act.frame_range)
        rows = []
        for f in range(f0, f1 + 1):
            bpy.context.scene.frame_set(f)
            deps = bpy.context.evaluated_depsgraph_get()
            ob = body.evaluated_get(deps)
            me = ob.to_mesh()
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            ob.to_mesh_clear()
            co = co.reshape(-1, 3) @ np.array(body.matrix_world.to_3x3(), np.float32).T + np.array(body.matrix_world.translation, np.float32)
            row = {k: round(float(co[idx, 2].min()), 4) for k, idx in ends.items()}
            row["body"] = round(float(co[others, 2].min()), 4)
            for k in ("hand.L", "hand.R", "foot.L", "foot.R", "hips", "upper_arm.L", "thigh.L"):
                pb = arm.pose.bones[k]
                row[k + "_bone"] = round((arm.matrix_world @ pb.head).z, 4)
            rows.append(row)
        report[name] = rows
        print("MESH", name, "frames", len(rows),
              {k: (min(r[k] for r in rows), max(r[k] for r in rows)) for k in ("hand.L", "hand.R", "foot.L", "foot.R", "body")})
    with open(os.path.join(WORK, "preview_contacts.json"), "w") as f:
        json.dump(report, f, indent=1)

    if "norender" in a:
        return
    floor_and_marks()
    cam = bh.setup_render((480, 360))
    sheet = []
    picks = {"bz_idle": (0.0, 0.3, 0.6), "bz_run": (0.0, 1 / 15, 2 / 15, 4 / 15, 6 / 15, 8 / 15, 10 / 15, 12 / 15),
             "bz_wind": (0.0, 0.5), "bz_leap": (0.0, 0.5), "bz_land": (0.0, 0.25, 0.5, 0.75, 1.0),
             "bz_swipe": (0.0, 0.3, 0.5, 0.65, 1.0), "bz_hit": (0.0, 0.25, 1.0), "bz_cling": (0.0, 0.25, 0.5, 0.75),
             "bz_crawl": (0.0, 0.25, 0.5, 0.75)}
    only = [x[5:].split("+") for x in a if x.startswith("only=")]
    only = only[0] if only else order
    views = [v for v in (("side", (2.5, -0.05, 0.5), (0.0, -0.05, 0.38), 48), ("q", (1.45, -1.75, 0.95), (0.0, -0.08, 0.34), 44))
             if "sideonly" not in a or v[0] == "side"]
    for name in order:
        act = clips.get(name)
        if act is None or name not in only:
            continue
        ad.action = act
        if len(act.slots):
            ad.action_slot = act.slots[0]
        f0, f1 = act.frame_range
        for k, t in enumerate(picks[name]):
            f = int(round(f0 + (f1 - f0) * t))
            bpy.context.scene.frame_set(f)
            for view, eye, look, lens in views:
                path = os.path.join(WORK, "clip_%s_%d_%s.png" % (name, k, view))
                bh.shoot(cam, path, eye, look, lens=lens)
                sheet.append((path, "%s f%d %s" % (name, f, view)))
    # Face-on, low, at his head height: the idle crouch and the cling.
    for name, f_t, eye, look in (("bz_idle", 0.3, (0.35, -1.75, 0.62), (0.0, -0.30, 0.48)),
                                 ("bz_run", 0.0, (0.45, -2.1, 0.75), (0.0, -0.20, 0.48)),
                                 ("bz_cling", 0.25, (0.35, -1.7, 0.55), (0.0, -0.20, 0.22))):
        act = clips.get(name)
        if act is None or name not in only:
            continue
        ad.action = act
        if len(act.slots):
            ad.action_slot = act.slots[0]
        f0, f1 = act.frame_range
        f = int(round(f0 + (f1 - f0) * f_t))
        bpy.context.scene.frame_set(f)
        path = os.path.join(WORK, "clip_%s_face.png" % name)
        bh.shoot(cam, path, eye, look, lens=50)
        sheet.append((path, "%s f%d front" % (name, f)))
    with open(os.path.join(WORK, "sheet.txt"), "w", encoding="utf-8") as fh:
        for p, label in sheet:
            fh.write("%s\t%s\n" % (p, label))
    if "nobody" in a:
        return
    # The body itself, standing in its rest pose (front, three-quarter, face).
    ad.action = None
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
    bpy.context.view_layer.update()
    cam2 = bpy.context.scene.camera
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 520, 760
    body_shots = []
    for view, eye, look, lens in (("front", (0.0, -4.0, 1.0), (0.0, 0.0, 0.92), 45),
                                  ("q", (-2.3, -2.9, 1.3), (0.0, 0.0, 0.92), 45),
                                  ("back", (1.5, 3.6, 1.2), (0.0, 0.0, 0.92), 45),
                                  ("face", (-0.35, -1.0, 1.62), (0.0, 0.0, 1.55), 65)):
        path = os.path.join(WORK, "model_%s.png" % view)
        bh.shoot(cam2, path, eye, look, lens=lens)
        body_shots.append((path, "rip_berserker " + view))
    with open(os.path.join(WORK, "sheet_model.txt"), "w", encoding="utf-8") as fh:
        for p, label in body_shots:
            fh.write("%s\t%s\n" % (p, label))


def main():
    a = bh.args()
    if "clips" in a:
        build_clips(a)
    if "preview" in a:
        preview(a)


if __name__ == "__main__":
    main()
