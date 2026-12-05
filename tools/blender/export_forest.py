"""Export chosen vegetation from downloaded CC0 packs as clean GLBs.

blender -b --disable-autoexec --factory-startup -P export_forest.py -- <spec.json>

spec.json: {"out": dir, "jobs": [{"src": file, "items": [{"name": out_name, "objects": [names],
            "image": png/tga path, "normal": optional path, "scale": float}]}]}
Each item: the objects joined into one mesh, transforms applied, scaled, origin at the base centre (bottom of the
bounding box, centred in x/y), one material (base colour + alpha cut at .5, double sided; optional normal map),
exported alone as <out>/<name>.glb with the image embedded.
"""
import bpy, sys, os, json, bmesh
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
spec = json.load(open(argv[0], encoding="utf-8"))
out_dir = spec["out"]
os.makedirs(out_dir, exist_ok=True)


def open_source(path):
    if path.lower().endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=path, load_ui=False, use_scripts=False)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if path.lower().endswith(".fbx"):
            bpy.ops.import_scene.fbx(filepath=path)
        else:
            bpy.ops.wm.obj_import(filepath=path)


def make_material(name, image_path, normal_path):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.82
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(image_path, check_existing=True)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    # Alpha cut at .5: the glTF exporter writes alphaMode MASK for alpha through a Greater Than node.
    cut = nt.nodes.new("ShaderNodeMath")
    cut.operation = "GREATER_THAN"
    cut.inputs[1].default_value = 0.5
    nt.links.new(tex.outputs["Alpha"], cut.inputs[0])
    nt.links.new(cut.outputs["Value"], bsdf.inputs["Alpha"])
    if normal_path:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = bpy.data.images.load(normal_path, check_existing=True)
        ntex.image.colorspace_settings.name = "Non-Color"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


report = []
for job in spec["jobs"]:
    open_source(job["src"])
    scene = bpy.context.scene
    for item in job["items"]:
        missing = [n for n in item["objects"] if n not in bpy.data.objects]
        if missing:
            print("EXPORT_MISSING", item["name"], missing)
            continue
        # Copies of the source objects, made real (modifiers applied), into this scene.
        dg = bpy.context.evaluated_depsgraph_get()
        parts = []
        for oname in item["objects"]:
            src = bpy.data.objects[oname]
            me = bpy.data.meshes.new_from_object(src.evaluated_get(dg))
            me.transform(src.matrix_world)
            if item.get("up") == "Y":
                # This pack stands along world +Y: turned +90 deg about X, so +Y becomes +Z (up).
                from mathutils import Matrix
                import math
                me.transform(Matrix.Rotation(math.radians(90.0), 4, "X"))
            ob = bpy.data.objects.new(item["name"] + "_part", me)
            scene.collection.objects.link(ob)
            parts.append(ob)
        bpy.ops.object.select_all(action="DESELECT")
        for ob in parts:
            ob.hide_set(False)
            ob.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = item["name"]
        me = ob.data
        me.name = item["name"]
        # Scale, then the base centre to the origin.
        s = float(item.get("scale", 1.0))
        for v in me.vertices:
            v.co = v.co * s
        xs = [v.co.x for v in me.vertices]
        ys = [v.co.y for v in me.vertices]
        zs = [v.co.z for v in me.vertices]
        centre = Vector(((min(xs) + max(xs)) * .5, (min(ys) + max(ys)) * .5, min(zs)))
        for v in me.vertices:
            v.co = v.co - centre
        ob.location = (0, 0, 0)
        ob.rotation_euler = (0, 0, 0)
        ob.scale = (1, 1, 1)
        # One material for all of it.
        me.materials.clear()
        mat = make_material(item.get("material", item["name"] + "_leaf"), item["image"], item.get("normal"))
        me.materials.append(mat)
        for p in me.polygons:
            p.material_index = 0
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        size = (max(xs) - min(xs)), (max(ys) - min(ys)), (max(zs) - min(zs))
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        path = os.path.join(out_dir, item["name"] + ".gltf")
        # (One .gltf + .bin per model; the images in a shared textures/ folder: a family's models share one texture.)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", export_texture_dir="textures",
                                  use_selection=True, export_apply=True, export_yup=True, export_image_format="AUTO",
                                  export_materials="EXPORT")
        report.append((item["name"], tris, tuple(round(x, 2) for x in size), os.path.getsize(path) // 1024))
        print("EXPORT_OK %s tris=%d size=%s kb=%d" % report[-1])
        bpy.data.objects.remove(ob, do_unlink=True)
print("EXPORT_DONE", len(report))
