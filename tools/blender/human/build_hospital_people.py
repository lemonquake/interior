"""0.68: the living at the hospital: Doctor Berido (hiding on its second floor) and the doctors, nurses and police
who stay outside by the ambulances.

  blender -b --factory-startup --python tools/blender/human/build_hospital_people.py -- [preview] [only=berido,...]

Built like Ma'am Teves and her students (build_school_survivors.py): a town variant's body and garment shells, clean
skin, the layered hair kit. Three days of a night shift that did not end: creased, sweat-dark, other people's blood
on the sleeves and knees.
-> game/assets/characters/survivors/hosp_<name>.glb (+ work/v68/people/<name>_front.png with preview)
"""
import copy
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import build_zombies as town

town.WORK = os.path.join(town.ROOT, "work", "coop", "atlases")
PREV_DIR = os.path.join(town.ROOT, "work", "v68", "people")
os.makedirs(town.WORK, exist_ok=True)
os.makedirs(PREV_DIR, exist_ok=True)
ARGS = town.bh.args()
PREVIEW = "preview" in ARGS
ONLY = []
for a in ARGS:
    if a.startswith("only="):
        ONLY = a[5:].split(",")

COAT = (0.90, 0.91, 0.90)
PEOPLE = [
    # Doctor Berido: sixties, grey thinning hair, glasses, the long lab coat over a pale blue shirt and a dark tie.
    dict(src="doktor", name="berido", seed=2301, hair="thinning_receding", hair_col=(0.30, 0.30, 0.30), grey_mix=0.85,
         shapes={"build": -0.10, "belly": 0.30, "cheeks": -0.15, "nose_long": 0.30, "chin_long": 0.20},
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.92, color=COAT, under_color=(0.60, 0.70, 0.82), blood=0.25),
         bottom=dict(kind="pants", color=(0.20, 0.20, 0.22), blood=0.08),
         shoes=dict(style="dress", color=(0.06, 0.05, 0.045)),
         gear=dict(coat_tail=dict(z0=0.40, open_front=True, color=COAT, blood=0.2, ragged=False),
                   necktie=dict(color=(0.12, 0.14, 0.24), blood=0.0),
                   glasses=dict(color=(0.12, 0.12, 0.13), tilt=0.0)),
         wounds=[]),
    # The ER doctor: forties, short hair, lab coat over teal scrubs, stethoscope.
    dict(src="doktor", name="doctor_m", seed=2311, hair="textured_crop", hair_col=(0.03, 0.026, 0.024), grey_mix=0.2,
         shapes={"build": 0.10, "jaw_wide": 0.30, "brow_heavy": 0.30},
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.92, color=COAT, under_color=(0.16, 0.46, 0.48), blood=0.35),
         bottom=dict(kind="pants", color=(0.15, 0.44, 0.46), blood=0.2),
         shoes=dict(style="sneaker", color=(0.70, 0.70, 0.68)),
         gear=dict(coat_tail=dict(z0=0.42, open_front=True, color=COAT, blood=0.3, ragged=False),
                   stethoscope=dict(color=(0.08, 0.09, 0.11))),
         wounds=[]),
    # The resident: thirties, ponytail, lab coat over navy scrubs, glasses.
    dict(src="teacher_f2", name="doctor_f", seed=2323, hair="ponytail", hair_col=(0.03, 0.025, 0.022),
         shapes={"female": 1.0, "build": -0.10, "chin_long": 0.10},
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.90, color=COAT, under_color=(0.10, 0.14, 0.30), blood=0.3),
         bottom=dict(kind="pants", color=(0.10, 0.14, 0.30), blood=0.15),
         shoes=dict(style="sneaker", color=(0.74, 0.74, 0.72)),
         gear=dict(coat_tail=dict(z0=0.42, open_front=True, color=COAT, blood=0.25, ragged=False),
                   stethoscope=dict(color=(0.08, 0.09, 0.11)),
                   glasses=dict(color=(0.20, 0.16, 0.16), tilt=0.0)),
         wounds=[]),
    # A nurse: teal scrubs, mask pulled down, hair tied back.
    dict(src="nars", name="nurse_f", seed=2333, hair="ponytail", hair_col=(0.028, 0.023, 0.02),
         shapes={"female": 1.0, "belly": 0.15, "cheeks": 0.25},
         top=dict(kind="shirt", sleeve=0.36, color=(0.14, 0.52, 0.54), color2=(0.10, 0.40, 0.42),
                  pattern="button_placket", blood=0.3),
         bottom=dict(kind="pants", color=(0.13, 0.48, 0.50), blood=0.15),
         shoes=dict(style="sneaker", color=(0.76, 0.76, 0.74)),
         gear=dict(face_mask=dict(color=(0.56, 0.74, 0.76), blood=0.0, hanging=True)),
         wounds=[]),
    # A male nurse: navy scrubs, buzz cut.
    dict(src="nars", name="nurse_m", seed=2347, hair="buzz_fade", hair_col=(0.03, 0.026, 0.024),
         shapes={"build": 0.20, "muscle": 0.20},
         top=dict(kind="shirt", sleeve=0.36, color=(0.10, 0.14, 0.30), color2=(0.08, 0.11, 0.24),
                  pattern="button_placket", blood=0.4),
         bottom=dict(kind="pants", color=(0.10, 0.14, 0.30), blood=0.2),
         shoes=dict(style="sneaker", color=(0.70, 0.70, 0.70)),
         wounds=[]),
    # Police: navy uniform, cap, duty belt.
    dict(src="pulis", name="police_1", seed=2351, hair="buzz_fade", hair_col=(0.03, 0.028, 0.026),
         shapes={"build": 0.35, "muscle": 0.40, "jaw_wide": 0.45},
         top=dict(kind="shirt", sleeve=0.40, color=(0.07, 0.11, 0.22), color2=(0.75, 0.65, 0.22),
                  pattern="button_placket", blood=0.15),
         bottom=dict(kind="pants", color=(0.05, 0.07, 0.13), blood=0.05),
         shoes=dict(style="boot", color=(0.04, 0.04, 0.045)),
         gear=dict(cap=dict(color=(0.05, 0.08, 0.18), backwards=False, blood=0.0),
                   belt=dict(color=(0.05, 0.05, 0.055), pouches=True)),
         wounds=[]),
    dict(src="pulis", name="police_2", seed=2363, hair="textured_crop", hair_col=(0.03, 0.026, 0.024),
         shapes={"belly": 0.35, "cheeks": 0.30, "brow_heavy": 0.40},
         top=dict(kind="shirt", sleeve=0.40, color=(0.07, 0.11, 0.22), color2=(0.75, 0.65, 0.22),
                  pattern="button_placket", blood=0.3),
         bottom=dict(kind="pants", color=(0.05, 0.07, 0.13), blood=0.1),
         shoes=dict(style="boot", color=(0.04, 0.04, 0.045)),
         gear=dict(belt=dict(color=(0.05, 0.05, 0.055), pouches=True)),
         wounds=[]),
    # 0.74 Doctor Louie: late forties, dark hair grey at the temples, a short beard, brown-framed glasses; a clean lab
    # coat over a dark navy shirt, charcoal trousers.
    dict(src="doktor", name="louie", seed=2371, hair="side_part", hair_col=(0.034, 0.028, 0.025), grey_mix=0.06,
         temple_grey=0.62, beard=dict(color=(0.045, 0.037, 0.032), grey=0.16, thick=0.0045),
         shapes={"build": 0.05, "jaw_wide": 0.25, "brow_heavy": 0.20, "nose_long": 0.10, "cheeks": -0.05},
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.92, color=COAT, under_color=(0.07, 0.09, 0.17),
                  under_pattern="button_placket", blood=0.0, dirt=0.25),
         bottom=dict(kind="pants", color=(0.09, 0.09, 0.10), blood=0.0, dirt=0.35),
         shoes=dict(style="dress", color=(0.07, 0.05, 0.035), dirt=0.3),
         gear=dict(coat_tail=dict(z0=0.40, open_front=True, color=COAT, blood=0.0, dirt=0.25, ragged=False),
                   glasses=dict(color=(0.20, 0.12, 0.06), tilt=0.0)),
         wounds=[]),
]


def beard_mask(p, v):
    """0.74: where a short full beard grows (moustache, cheeks below the line from the mouth corner to the
    sideburn, chin, under the jaw), from the shaped body's own mouth landmark. 0..1 per point."""
    m = v["mouth"]
    ax, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    yb = m[1] + 0.014
    z_side = m[2] + 0.009 + np.clip((y - yb) / 0.08, 0.0, 1.0) * 0.06
    z_top = np.where((ax < 0.026) & (y < yb), m[2] + 0.021, z_side)
    z_bot = m[2] - 0.064 + np.clip((y + 0.10) / 0.06, 0.0, 1.0) * 0.03
    k = town.smooth(z_top + 0.004, z_top - 0.004, z) * town.smooth(z_bot - 0.004, z_bot + 0.004, z)
    k = k * town.smooth(-0.036, -0.046, y) * (ax < 0.105)
    lips = town.smooth(0.030, 0.024, ax) * town.smooth(0.004, 0.0, np.abs(z - (m[2] + 0.0015)) - 0.0085) * (y < m[1] + 0.02)
    return k * (1.0 - lips)


def paint_beard(p, base, v, b):
    k = beard_mask(p, v)
    if not (k > 0.0).any():
        return base
    seed = v["seed"]
    hair = town.vnoise(p * np.array((1.0, 1.0, 0.4), np.float32), 320.0, seed + 71)
    col = np.asarray(b["color"], np.float32)[None, :] * (0.72 + 0.56 * hair)[:, None]
    grey = town.smooth(0.62, 0.84, town.vnoise(p, 260.0, seed + 73)) * float(b.get("grey", 0.0))
    col = town.mix(col, (0.56, 0.55, 0.53), grey)
    edge = town.smooth(0.0, 0.6, k) * (0.55 + 0.45 * town.vnoise(p, 180.0, seed + 75))
    return town.mix(base, col, np.clip(edge, 0.0, 1.0) * 0.95)


def beard_shell(body, v, b):
    """A thin shell over the beard area, so the beard has a little body (chin, jaw line) and is not only paint. It
    keeps the skin's UVs and weights, so it takes the beard painted into the atlas and moves with the face."""
    ob = town.bh.duplicate(body, "Beard")
    bm = town.bmesh.new()
    bm.from_mesh(ob.data)
    town.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    co = np.array([bv.co[:] for bv in bm.verts], np.float32)
    k = beard_mask(co, v)
    keep = {bv for bv, kk in zip(bm.verts, k) if kk > 0.02}
    town.bmesh.ops.delete(bm, geom=[bv for bv in bm.verts if bv not in keep], context="VERTS")
    bm.normal_update()
    co = np.array([bv.co[:] for bv in bm.verts], np.float32)
    k = beard_mask(co, v)
    m = v["mouth"]
    thick = float(b.get("thick", 0.004))
    for bv, kk in zip(bm.verts, k):
        chin = float(town.smooth(0.05, 0.0, np.hypot(bv.co.x, bv.co.z - (m[2] - 0.040))))
        bv.co = bv.co + bv.normal * (thick * (1.0 + 0.6 * chin) * float(town.smooth(0.0, 0.7, kk)))
    bm.to_mesh(ob.data)
    bm.free()
    town.bh.set_material(ob, town.tag("skin"))
    return ob


def grey_temples(h_ob, spec, amount):
    """Dark hair going grey at the temples and over the ears: those locks take a second, mostly grey hair material."""
    g_mat = town.hair_kit.make_hair_material(spec["name"] + " hair temples", "z_" + spec["name"] + "_temples",
                                             spec["hair_col"], town.WORK, seed=spec["seed"] + 5, grey_mix=amount,
                                             zombie_grime=0.0)
    me = h_ob.data
    me.materials.append(g_mat)
    for poly in me.polygons:
        c = poly.center
        side = abs(c.x) - 0.052
        if side > 0.0 and c.z < 1.735 and c.y < 0.005 and (side > 0.016 or c.z < 1.70):
            poly.material_index = len(me.materials) - 1


def build(person):
    source = next(v for v in town.VARIANTS if v["name"] == person["src"])
    spec = copy.deepcopy(source)
    spec.update(name="hosp_" + person["name"], seed=person["seed"], hair=person["hair"], hair_col=person["hair_col"],
                grey_mix=person.get("grey_mix", 0.0), clean_hair=True, shapes=person["shapes"], tone=(1.0, 1.0, 1.0))
    if "female" in person["shapes"]:
        spec["sex"] = "f"
    elif spec.get("sex") == "f":
        spec["sex"] = "m"
    spec.pop("horror", None)
    for key in ("top", "bottom", "skirt", "shoes", "gear"):
        spec.pop(key, None)
        if key in person:
            spec[key] = copy.deepcopy(person[key])
    hair_style = spec["hair"]
    spec["hair"] = "bald"
    town.bh.reset()
    arm, body = town.load(["walk", "walk_hurt"])
    town.shape_body(body, spec)
    co = np.array([v.co[:] for v in body.data.vertices], np.float32)

    def near(x, y, z):
        return co[np.argmin(np.linalg.norm(co - np.array((x, y, z), np.float32), axis=1))]

    spec["wounds"] = [(near(w[0], w[1], w[2]), w[3]) for w in person["wounds"]]
    if "beard" in person:
        town.paint_skin = lambda p, base, v: paint_beard(p, base, v, person["beard"])
    else:
        town.paint_skin = lambda p, base, v: base
    ref_head = town.bh.duplicate(body, "RefHead")
    beard = beard_shell(body, spec, person["beard"]) if "beard" in person else None
    body = town.dress(arm, body, spec)
    if beard is not None:
        for o in town.bpy.context.scene.objects:
            o.select_set(o in (body, beard))
        town.bpy.context.view_layer.objects.active = body
        town.bpy.ops.object.join()
    town.bake(body, spec)
    h_mat = town.hair_kit.make_hair_material(spec["name"] + " hair", "z_" + spec["name"], spec["hair_col"], town.WORK,
                                             seed=spec["seed"], grey_mix=spec["grey_mix"], zombie_grime=0.0)
    h_ob = town.hair_kit.build_hair(hair_style, ref_head, arm, h_mat, uv_name=town.UV_NAME[0], seed=spec["seed"])
    town.bpy.data.objects.remove(ref_head)
    if h_ob is not None and person.get("temple_grey"):
        grey_temples(h_ob, spec, float(person["temple_grey"]))
    if h_ob is not None:
        h_ob.name = h_ob.data.name = "DefaultHair"
        h_ob.parent = arm
        h_ob.modifiers.new("Armature", "ARMATURE").object = arm
        town.validate_mesh(arm, h_ob, spec["name"] + "_hair")
    town.validate_mesh(arm, body, spec["name"])
    town.export(arm, os.path.join(town.ROOT, "game/assets/characters/survivors", spec["name"] + ".glb"), False)
    if PREVIEW:
        cam = town.bh.setup_render((420, 640))
        town.bh.shoot(cam, os.path.join(PREV_DIR, person["name"] + "_front.png"), (0.0, -3.1, 1.0), (0.0, 0.0, 0.92), lens=50)
        town.bh.shoot(cam, os.path.join(PREV_DIR, person["name"] + "_side.png"), (3.1, 0.0, 1.0), (0.0, 0.0, 0.92), lens=50)
        town.bh.shoot(cam, os.path.join(PREV_DIR, person["name"] + "_face.png"), (-0.55, -1.25, 1.66), (0.0, -0.05, 1.62), lens=85)
    print("SURVIVOR DONE", spec["name"])


for person in PEOPLE:
    if ONLY and person["name"] not in ONLY:
        continue
    build(person)
print("HOSPITAL PEOPLE DONE")
