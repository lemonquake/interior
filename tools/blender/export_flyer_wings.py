"""0.95: the Flyer's wings, from the CC0 "Vampire Bat (Animated)" by rubberduck (OpenGameArt).

Kept: the two wings (their bones W_01..W_11, the membrane and the thumb claws) on a root bone; dropped: the bat's
body, head, ears and feet. The hide is turned from the bat's brown to a cold stone grey. Its four clips go with it
(Bat_Flying, Bat_Idle, Bat_Attack, Bat_Die), the wing bones' channels only.

blender -b <bat_v5.blend> --python tools/blender/export_flyer_wings.py -- <out_dir>
"""
import bpy, bmesh, sys, os
import numpy as np

out_dir = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out_dir, exist_ok=True)
SPAN = 3.7  # m, tip to tip (the bat's is 10.3 units)

for name in ["Armature_Frost_Bat", "Frost_Bat_LP", "Frost_Bat_LP_Anim", "Bat_LP", "Plane", "Camera", "Sun"]:
    o = bpy.data.objects.get(name)
    if o: bpy.data.objects.remove(o, do_unlink=True)

# (The file keeps the animated bat's collection hidden: nothing hidden can be applied, selected or exported.)
for c in bpy.data.collections:
    c.hide_viewport = False
    c.hide_render = False
def _show(lc):
    lc.exclude = False
    lc.hide_viewport = False
    for c in lc.children: _show(c)
_show(bpy.context.view_layer.layer_collection)
arm = bpy.data.objects["Armature_Bat"]
mesh = bpy.data.objects["Bat_LP_Anim"]
bpy.context.view_layer.objects.active = mesh
for o in bpy.context.view_layer.objects: o.select_set(False)
mesh.select_set(True)
# The decimation the author kept live: applied (vertex weights carry through).
for m in list(mesh.modifiers):
    if m.type == 'DECIMATE':
        bpy.ops.object.modifier_apply(modifier=m.name)

names = {g.index: g.name for g in mesh.vertex_groups}
WING = lambda n: n.startswith("W_")
FLANK = {"Body_Main", "Body_Main.001", "Leg_1.R", "Leg_1.L"}
bm = bmesh.new()
bm.from_mesh(mesh.data)
deform = bm.verts.layers.deform.active
gone = []
for v in bm.verts:
    w = v[deform]
    if not w:
        gone.append(v); continue
    best = max(w.items(), key=lambda kv: kv[1])[0]
    n = names[best]
    wing_w = sum(x for k, x in w.items() if WING(names[k]))
    if WING(n) or wing_w > .35: continue
    if n in FLANK and abs(v.co.x) >= .46: continue
    gone.append(v)
bmesh.ops.delete(bm, geom=gone, context='VERTS')
# Loose bits left over (a claw's tip cut from its toe): dropped.
bm.to_mesh(mesh.data)
bm.free()
print("FLYER verts kept", len(mesh.data.vertices), "polys", len(mesh.data.polygons))

# Everything not on a wing bone moves to the root (Body_Main.001).
root_g = mesh.vertex_groups.get("Body_Main.001")
for v in mesh.data.vertices:
    extra = 0.0
    for g in list(v.groups):
        n = names.get(g.group, "")
        if not WING(n) and n != "Body_Main.001":
            extra += g.weight
            g.weight = 0.0
    if extra > 0: root_g.add([v.index], extra, 'ADD')
for g in list(mesh.vertex_groups):
    if not WING(g.name) and g.name != "Body_Main.001": mesh.vertex_groups.remove(g)

# Bones: the wings and their root.
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
for b in list(eb):
    if not WING(b.name) and b.name != "Body_Main.001": eb.remove(b)
eb["Body_Main.001"].name = "wing_root"
bpy.ops.object.mode_set(mode='OBJECT')
root_g.name = "wing_root"

# Scaled to the span (the armature and its mesh together).
s = SPAN / 10.3
arm.scale = (s, s, s)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True); mesh.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

# The hide: the bat's colour turned to a cold, mottled stone grey (its veins and folds kept).
def stone(src_name, dst_name, size):
    im = bpy.data.images[src_name]
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    lum = px[..., 0] * .3 + px[..., 1] * .59 + px[..., 2] * .11
    lum = np.clip((lum - lum.mean()) * 1.35 + .30, 0, 1)
    tint = np.array([.86, .9, .95], dtype=np.float32)
    rgb = lum[..., None] * tint[None, None, :]
    # (A little of the old warmth in the darkest folds, where blood would sit under thin skin.)
    dark = np.clip(.22 - lum, 0, .22)[..., None] * np.array([.35, .05, .04], dtype=np.float32)
    px[..., :3] = np.clip(rgb + dark, 0, 1)
    out = bpy.data.images.new(dst_name, w, h)
    out.pixels.foreach_set(px.ravel())
    out.scale(size, size)
    out.filepath_raw = os.path.join(out_dir, dst_name + ".jpg")
    out.file_format = 'JPEG'
    out.save()
    return out

col = stone("bat_tex.jpg", "flyer_wing_col", 1024)
parts = stone("bat_parts.jpg", "flyer_wing_parts", 256)
nrm = bpy.data.images["bat_tex_n.jpg"]
nrm.scale(1024, 1024)
nrm.filepath_raw = os.path.join(out_dir, "flyer_wing_nrm.jpg")
nrm.file_format = 'JPEG'
nrm.save()

for mat in mesh.data.materials:
    if mat is None or not mat.use_nodes: continue
    for node in mat.node_tree.nodes:
        if node.type == 'TEX_IMAGE' and node.image is not None:
            if node.image.name == "bat_tex.jpg": node.image = col
            elif node.image.name == "bat_parts.jpg": node.image = parts
            elif node.image.name == "bat_tex_n.jpg": node.image = nrm

# The clips: only the wings' channels (the rest would name bones that are gone).
keep = ["Bat_Flying", "Bat_Idle", "Bat_Attack", "Bat_Die"]
for ac in list(bpy.data.actions):
    if ac.name not in keep:
        bpy.data.actions.remove(ac); continue
    try:
        bags = [cb for layer in ac.layers for strip in layer.strips for cb in strip.channelbags]
    except AttributeError:
        bags = [ac]
    for bag in bags:
        for fc in list(bag.fcurves):
            dp = fc.data_path
            if '"' in dp:
                bone = dp.split('"')[1]
                if bone == "Body_Main.001": bone = "wing_root"
                if not WING(bone) and bone != "wing_root":
                    bag.fcurves.remove(fc); continue
                fc.data_path = dp.replace('"Body_Main.001"', '"wing_root"')
            elif dp in ("location", "rotation_euler", "rotation_quaternion", "scale"):
                bag.fcurves.remove(fc)
    # (The root stays where it is: the figure carries it.)
    for bag in bags:
        for fc in list(bag.fcurves):
            if '"wing_root"' in fc.data_path and fc.data_path.endswith("location"): bag.fcurves.remove(fc)
    ac.use_fake_user = True

# NLA: one track a clip, so the exporter writes each.
arm.animation_data_create()
arm.animation_data.action = None
for name in keep:
    ac = bpy.data.actions.get(name)
    if ac is None: continue
    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 0, ac)
    tr.mute = True

bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True); mesh.select_set(True)
out = os.path.join(out_dir, "flyer_wings.glb")
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format='GLB', export_animations=True,
    export_animation_mode='NLA_TRACKS', export_image_format='JPEG', export_jpeg_quality=88, export_apply=False,
    export_skins=True, export_def_bones=True)
print("FLYER exported", out)
