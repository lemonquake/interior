"""Interior 0.78: the weapon attachments, one GLB each -> game/assets/models/attachments/<id>.glb

  blender -b --factory-startup --python tools/blender/story/build_attachments.py -- [only=<id>[,<id>...]]

Same frame as build_ar15.py (Blender: bore along +Y toward the muzzle, +Z up; Godot: -Z toward the muzzle, +Y up).
Each model's origin is the point that goes onto its mount (scripts/inventory/gun_mounts.gd):
  an optic's under its base (on the rail top), a muzzle device's at its rear face (it runs forward, +Y),
  a foregrip's and a magazine extension's at their top (they hang down), the magazine coupler's beside the gun's
  magazine (`mag_side`), the shell carrier's on the receiver's left side (it stands out to -X), the recoil pad's on
  the butt's end (it runs back, -Y).
No maker's marks. Plain materials like the guns' own (scripts read them as they are).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# The AR-15 builder's primitives (box, tube, rod, prism, ring...), without running its build.
_source = open(os.path.join(HERE, "build_ar15.py"), encoding="utf-8").read()
exec(_source[:_source.index("def build():")] + _source[_source.index("def join("):_source.index("def assemble():")])

OUT_DIR = os.path.join(ROOT, "game", "assets", "models", "attachments")
MATERIALS.update({
    "att_black": ((0.030, 0.030, 0.033), 0.45, 0.42),
    "att_coat": ((0.050, 0.050, 0.047), 0.10, 0.62),
    "att_polymer": ((0.040, 0.040, 0.042), 0.0, 0.70),
    "att_steel": ((0.23, 0.23, 0.24), 0.5, 0.42),
    "att_bright": ((0.42, 0.41, 0.39), 1.0, 0.30),
    "att_choke": ((0.33, 0.31, 0.28), 0.9, 0.32),
    "att_rubber": ((0.016, 0.016, 0.016), 0.0, 0.85),
    "att_dark": ((0.003, 0.003, 0.003), 0.0, 0.95),
    "att_shell": ((0.50, 0.045, 0.035), 0.0, 0.45),
    "att_brass": ((0.70, 0.52, 0.22), 1.0, 0.35),
})
GROUPS.clear()
GROUPS["body"] = []


def special_materials():
    """The lens glass (see-through) and the reticle (glowing red), which the plain table cannot say."""
    if "att_glass" not in _materials:
        m = bpy.data.materials.new("att_glass")
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (0.55, 0.70, 0.76, 1.0)
        b.inputs["Metallic"].default_value = 0.0
        b.inputs["Roughness"].default_value = 0.04
        b.inputs["Alpha"].default_value = 0.12
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            m.blend_method = "BLEND"
        _materials["att_glass"] = m
    if "att_reticle" not in _materials:
        m = bpy.data.materials.new("att_reticle")
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (1.0, 0.08, 0.04, 1.0)
        b.inputs["Emission Color"].default_value = (1.0, 0.08, 0.04, 1.0)
        b.inputs["Emission Strength"].default_value = 6.0
        _materials["att_reticle"] = m
    MATERIALS.setdefault("att_glass", ((0, 0, 0), 0, 0))
    MATERIALS.setdefault("att_reticle", ((0, 0, 0), 0, 0))


def sleeve(name, radius, inner, y0, y1, z=0.0, mat="att_black", segments=36):
    """0.82: a hollow tube along the bore (Y): an optic's housing the eye looks through (tube() is a closed cylinder)."""
    bm = bmesh.new()
    outer_a, outer_b, inner_a, inner_b = [], [], [], []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        c, s_ = math.cos(a), math.sin(a)
        outer_a.append(bm.verts.new((c * radius, y0, s_ * radius)))
        outer_b.append(bm.verts.new((c * radius, y1, s_ * radius)))
        inner_a.append(bm.verts.new((c * inner, y0, s_ * inner)))
        inner_b.append(bm.verts.new((c * inner, y1, s_ * inner)))
    for i in range(segments):
        j = (i + 1) % segments
        bm.faces.new([outer_a[i], outer_a[j], outer_b[j], outer_b[i]])
        bm.faces.new([inner_a[j], inner_a[i], inner_b[i], inner_b[j]])
        bm.faces.new([outer_a[j], outer_a[i], inner_a[i], inner_a[j]])
        bm.faces.new([outer_b[i], outer_b[j], inner_b[j], inner_b[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, mat, "body", place((0.0, 0.0, z)), smooth_axis=(0, 1, 0))


def vrod(name, radius, x, y, z0, z1, mat="att_black", segments=20):
    """An upright cylinder (along Z)."""
    return rod(name, radius, (x, y, z0), (x, y, z1), mat=mat, segments=segments)


def xrod(name, radius, x0, x1, y, z, mat="att_black", segments=20):
    """A cylinder across the gun (along X)."""
    return rod(name, radius, (x0, y, z), (x1, y, z), mat=mat, segments=segments)


def ribs_y(prefix, radius, y0, y1, step, z=0.0, x=0.0, mat="att_black", minor=0.0007):
    """Raised rings round a tube along the bore: knurling, grip bands."""
    y = y0
    i = 0
    while y <= y1 + 1e-6:
        ring("%s_%d" % (prefix, i), radius, minor, (x, y, z), mat=mat)
        y += step
        i += 1


def clamp(prefix, length, width=0.026, z_top=0.009, side=1.0):
    """A rail clamp: the low base on the rail, its throw lever / knob on the right."""
    box(prefix + "_base", (width, length, z_top), (0.0, 0.0, z_top / 2.0), mat="att_black", bevel=0.0012)
    box(prefix + "_jaw", (0.006, length * 0.7, 0.007), (side * (width / 2.0 + 0.002), 0.0, 0.0035), mat="att_black",
        bevel=0.0008)
    xrod(prefix + "_knob", 0.0042, side * (width / 2.0 + 0.004), side * (width / 2.0 + 0.009), 0.0, 0.0035,
         mat="att_black", segments=16)
    xrod(prefix + "_screw", 0.0018, side * (width / 2.0 + 0.009), side * (width / 2.0 + 0.0098), 0.0, 0.0035,
         mat="att_bright", segments=10)


# ================================================================ optics

def red_dot():
    clamp("rd", 0.040, 0.024, 0.008)
    box("rd_riser", (0.021, 0.028, 0.012), (0.0, 0.0, 0.013), mat="att_black", bevel=0.002)
    z = 0.031
    sleeve("rd_housing", 0.0152, 0.0138, -0.016, 0.016, z=z, mat="att_black")
    sleeve("rd_hood", 0.0160, 0.0141, 0.012, 0.021, z=z, mat="att_black")
    ring("rd_lip_f", 0.0148, 0.0016, (0.0, 0.021, z), mat="att_black")
    ring("rd_lip_r", 0.0146, 0.0016, (0.0, -0.016, z), mat="att_black")
    tube("rd_lens_f", 0.0136, 0.0185, 0.0195, z=z, mat="att_glass", segments=36)
    tube("rd_lens_r", 0.0134, -0.0158, -0.0150, z=z, mat="att_glass", segments=36)
    tube("rd_dot", 0.0007, 0.0176, 0.0182, z=z, mat="att_reticle", segments=10)
    # Elevation on top, windage on the right, the battery cap on the left.
    vrod("rd_elev", 0.0062, 0.0, 0.0, z + 0.012, z + 0.0205, mat="att_black")
    vrod("rd_elev_cap", 0.0066, 0.0, 0.0, z + 0.0185, z + 0.0215, mat="att_black", segments=24)
    xrod("rd_wind", 0.0062, 0.012, 0.0205, 0.0, z, mat="att_black")
    xrod("rd_batt", 0.0074, -0.012, -0.0215, -0.002, z - 0.003, mat="att_black", segments=24)
    xrod("rd_batt_cap", 0.0060, -0.0215, -0.0225, -0.002, z - 0.003, mat="att_steel", segments=24)


def holo():
    clamp("ho", 0.060, 0.030, 0.007)
    box("ho_body", (0.032, 0.074, 0.016), (0.0, 0.0, 0.015), mat="att_black", bevel=0.0025)
    # The battery runs across the front, under the window; the buttons at the back.
    xrod("ho_batt", 0.0078, -0.0172, 0.0172, 0.026, 0.0215, mat="att_black", segments=24)
    xrod("ho_batt_cap", 0.0066, 0.0172, 0.0185, 0.026, 0.0215, mat="att_steel", segments=24)
    for i, x in enumerate((-0.007, 0.007)):
        box("ho_button_%d" % i, (0.008, 0.004, 0.006), (x, -0.0375, 0.019), mat="att_rubber", bevel=0.0012)
    # The hood: two side walls and a roof over the window.
    for i, x in enumerate((-0.0168, 0.0168)):
        box("ho_wall_%d" % i, (0.0034, 0.052, 0.034), (x, -0.006, 0.040), mat="att_black", bevel=0.0012)
    box("ho_roof", (0.0370, 0.054, 0.0040), (0.0, -0.006, 0.0575), mat="att_black", bevel=0.0014)
    for i, y in enumerate((0.0185, -0.0305)):
        box("ho_frame_top_%d" % i, (0.032, 0.004, 0.004), (0.0, y, 0.0535), mat="att_black", bevel=0.0008)
        box("ho_glass_%d" % i, (0.0296, 0.0014, 0.0285), (0.0, y, 0.0375), mat="att_glass", bevel=0.0)
    ring("ho_reticle", 0.0042, 0.00042, (0.0, 0.0172, 0.040), mat="att_reticle")
    tube("ho_reticle_dot", 0.0005, 0.0168, 0.0174, z=0.040, mat="att_reticle", segments=8)


def scope_4x():
    z = 0.037
    for i, y in enumerate((-0.036, 0.034)):
        clamp("sc_%d" % i, 0.016, 0.026, 0.009)
        GROUPS["body"][-4].location.y += y
        GROUPS["body"][-3].location.y += y
        GROUPS["body"][-2].location.y += y
        GROUPS["body"][-1].location.y += y
        box("sc_post_%d" % i, (0.018, 0.012, 0.016), (0.0, y, 0.0155), mat="att_black", bevel=0.0015)
        tube("sc_ring_%d" % i, 0.0156, y - 0.0065, y + 0.0065, z=z, mat="att_black", segments=36)
        box("sc_cap_%d" % i, (0.020, 0.012, 0.0036), (0.0, y, z + 0.0158), mat="att_black", bevel=0.0010)
        for j, x in enumerate((-0.0075, 0.0075)):
            vrod("sc_screw_%d_%d" % (i, j), 0.0016, x, y, z + 0.0170, z + 0.0182, mat="att_bright", segments=10)
    tube("sc_tube", 0.0127, -0.078, 0.062, z=z, mat="att_black", segments=36)
    tube("sc_bell_cone", 0.0127, 0.062, 0.084, z=z, radius_end=0.0208, mat="att_black", segments=40)
    tube("sc_bell", 0.0208, 0.084, 0.112, z=z, mat="att_black", segments=40)
    ring("sc_bell_lip", 0.0198, 0.0016, (0.0, 0.112, z), mat="att_black")
    tube("sc_obj_lens", 0.0186, 0.1108, 0.1114, z=z, mat="att_glass", segments=40)
    tube("sc_eye_cone", 0.0127, -0.078, -0.090, z=z, radius_end=0.0172, mat="att_black", segments=36)
    tube("sc_power", 0.0176, -0.090, -0.104, z=z, mat="att_black", segments=36)
    ribs_y("sc_power_rib", 0.0176, -0.1025, -0.0915, 0.0022, z=z, mat="att_black", minor=0.0006)
    tube("sc_eyepiece", 0.0180, -0.104, -0.122, z=z, mat="att_rubber", segments=36)
    tube("sc_eye_lens", 0.0160, -0.1216, -0.1210, z=z, mat="att_glass", segments=36)
    # The turret saddle with elevation on top and windage on the right; the parallax knob on the left.
    box("sc_saddle", (0.028, 0.030, 0.022), (0.0, -0.002, z), mat="att_black", bevel=0.0035)
    vrod("sc_elev", 0.0090, 0.0, -0.002, z + 0.010, z + 0.022, mat="att_black", segments=28)
    vrod("sc_elev_cap", 0.0094, 0.0, -0.002, z + 0.0185, z + 0.0235, mat="att_steel", segments=28)
    xrod("sc_wind", 0.0090, 0.012, 0.024, -0.002, z, mat="att_black", segments=28)
    xrod("sc_wind_cap", 0.0094, 0.0205, 0.0255, -0.002, z, mat="att_steel", segments=28)
    xrod("sc_side", 0.0080, -0.012, -0.022, -0.002, z, mat="att_black", segments=28)


# ================================================================ muzzle devices (rear face at y = 0, forward +Y)

def suppressor():
    tube("su_collar", 0.0186, 0.0, 0.024, mat="att_black", segments=36)
    ribs_y("su_knurl", 0.0186, 0.003, 0.021, 0.0026, mat="att_black", minor=0.0007)
    tube("su_body", 0.0172, 0.024, 0.150, mat="att_coat", segments=40)
    ring("su_seam", 0.0172, 0.0009, (0.0, 0.024, 0.0), mat="att_black")
    tube("su_cap", 0.0180, 0.150, 0.160, mat="att_black", segments=36)
    ring("su_crown", 0.0168, 0.0016, (0.0, 0.160, 0.0), mat="att_black")
    tube("su_bore", 0.0048, 0.1598, 0.1606, mat="att_dark", segments=20)
    tube("su_rear_bore", 0.0062, -0.0006, 0.0002, mat="att_dark", segments=20)


def compensator():
    tube("co_body", 0.0118, 0.0, 0.055, mat="att_black", segments=32)
    ring("co_crown", 0.0108, 0.0013, (0.0, 0.055, 0.0), mat="att_black")
    tube("co_bore", 0.0042, 0.0548, 0.0556, mat="att_dark", segments=16)
    # Ports on top (they hold the muzzle down) and two on each side.
    for i, y in enumerate((0.022, 0.032, 0.042)):
        box("co_top_%d" % i, (0.009, 0.005, 0.003), (0.0, y, 0.0108), mat="att_dark", bevel=0.0)
    for s in (-1.0, 1.0):
        for i, y in enumerate((0.027, 0.039)):
            box("co_side_%d_%d" % (int(s), i), (0.003, 0.007, 0.0065), (s * 0.0108, y, 0.0), mat="att_dark", bevel=0.0)
    for s in (-1.0, 1.0):
        box("co_flat_%d" % int(s), (0.002, 0.010, 0.012), (s * 0.0112, 0.006, 0.0), mat="att_black", bevel=0.0004)


def muzzle_brake():
    tube("mb_rear", 0.0130, 0.0, 0.014, mat="att_black", segments=32)
    tube("mb_front", 0.0130, 0.046, 0.060, mat="att_black", segments=32)
    tube("mb_bore", 0.0050, 0.014, 0.046, mat="att_dark", segments=16)
    for s in (-1.0, 1.0):
        box("mb_bar_%d" % int(s), (0.020, 0.034, 0.0055), (0.0, 0.030, s * 0.0102), mat="att_black", bevel=0.0010)
    for i, y in enumerate((0.0195, 0.030, 0.0405)):
        box("mb_baffle_%d" % i, (0.0262, 0.0035, 0.0205), (0.0, y, 0.0), mat="att_black", bevel=0.0006)
    ring("mb_crown", 0.0120, 0.0013, (0.0, 0.060, 0.0), mat="att_black")
    tube("mb_hole", 0.0045, 0.0598, 0.0606, mat="att_dark", segments=16)


def choke():
    tube("ch_knurl", 0.0132, 0.0, 0.012, mat="att_choke", segments=40)
    ribs_y("ch_rib", 0.0132, 0.0015, 0.0105, 0.0015, mat="att_choke", minor=0.0005)
    tube("ch_body", 0.0124, 0.012, 0.050, mat="att_choke", segments=36)
    for k in range(6):
        a = 2.0 * math.pi * k / 6.0 + math.pi / 6.0
        for i, y in enumerate((0.030, 0.038)):
            loc = (math.cos(a) * 0.0118, y, math.sin(a) * 0.0118)
            box("ch_port_%d_%d" % (k, i), (0.004, 0.0045, 0.004), loc, rot=(0.0, -math.degrees(a), 0.0),
                mat="att_dark", bevel=0.0)
    ring("ch_lip", 0.0116, 0.0012, (0.0, 0.050, 0.0), mat="att_choke")
    tube("ch_bore", 0.0090, 0.0498, 0.0504, mat="att_dark", segments=24)


# ================================================================ under the handguard (top at z = 0, hanging down)

def grip_vertical():
    box("gv_clamp", (0.024, 0.048, 0.012), (0.0, 0.0, -0.006), mat="att_black", bevel=0.0015)
    box("gv_lug", (0.0055, 0.034, 0.008), (0.0145, 0.0, -0.004), mat="att_black", bevel=0.0008)
    xrod("gv_screw", 0.0030, 0.017, 0.0195, 0.0, -0.004, mat="att_bright", segments=12)
    vrod("gv_neck", 0.0128, 0.0, 0.0, -0.012, -0.020, mat="att_polymer", segments=28)
    vrod("gv_grip", 0.0138, 0.0, 0.0, -0.020, -0.100, mat="att_polymer", segments=28)
    for i, z in enumerate((-0.034, -0.050, -0.066, -0.082)):
        vrod("gv_band_%d" % i, 0.0146, 0.0, 0.0, z - 0.0022, z + 0.0022, mat="att_rubber", segments=28)
    vrod("gv_cap", 0.0146, 0.0, 0.0, -0.100, -0.105, mat="att_black", segments=28)
    vrod("gv_cap_end", 0.0110, 0.0, 0.0, -0.105, -0.106, mat="att_black", segments=28)


def grip_angled():
    box("ga_clamp", (0.024, 0.074, 0.010), (0.0, 0.002, -0.005), mat="att_black", bevel=0.0015)
    # The wedge: thin at the front, a steep heel at the back for the hand to push on.
    prism("ga_wedge", [(-0.036, -0.008), (0.040, -0.008), (0.040, -0.013), (0.004, -0.024), (-0.024, -0.046),
                       (-0.034, -0.044), (-0.038, -0.020)], 0.022, mat="att_polymer", bevel=0.0022)
    for i in range(4):
        z = -0.016 - 0.007 * i
        box("ga_rib_%d" % i, (0.020, 0.0026, 0.0028), (0.0, -0.037 + 0.0028 * i, z), rot=(-22.0, 0.0, 0.0),
            mat="att_rubber", bevel=0.0004)
    for s in (-1.0, 1.0):
        xrod("ga_screw_%d" % int(s), 0.0022, s * 0.0118, s * 0.0128, 0.024, -0.005, mat="att_bright", segments=10)


# ================================================================ magazines (top at z = 0)

def mag_extended():
    # The magazine runs on below the gun's own: a curved body, then the base plate. It leans forward a touch.
    prism("me_body", [(-0.030, 0.002), (0.030, 0.002), (0.037, -0.052), (-0.023, -0.056)], 0.0225,
          mat="att_polymer", bevel=0.0018)
    for s in (-1.0, 1.0):
        for i in range(3):
            z = -0.012 - 0.013 * i
            prism("me_rib_%d_%d" % (int(s), i), [(-0.022 + 0.0012 * i, z + 0.002), (0.024 + 0.0012 * i, z + 0.002),
                                                   (0.0245 + 0.0012 * i, z - 0.002), (-0.0215 + 0.0012 * i, z - 0.002)],
                  0.0012, mat="att_polymer", bevel=0.0)
            GROUPS["body"][-1].location.x = s * 0.0118
    box("me_plate", (0.0275, 0.068, 0.009), (0.0, 0.007, -0.0595), rot=(-4.0, 0.0, 0.0), mat="att_black", bevel=0.0025)
    box("me_tab", (0.020, 0.012, 0.006), (0.0, -0.028, -0.062), mat="att_rubber", bevel=0.0015)


def ar_mag(prefix, x, top):
    prism(prefix + "_body", [(-0.031, top), (0.031, top), (0.052, top - 0.150), (-0.010, top - 0.158)], 0.0225,
          mat="att_polymer", bevel=0.0018)
    GROUPS["body"][-1].location.x = x
    box(prefix + "_plate", (0.0265, 0.066, 0.008), (x, 0.020, top - 0.157), rot=(-8.0, 0.0, 0.0), mat="att_black",
        bevel=0.0022)
    box(prefix + "_lips", (0.017, 0.050, 0.006), (x, 0.0, top + 0.003), mat="att_black", bevel=0.0012)
    tube(prefix + "_round", 0.0040, -0.018, 0.012, z=top + 0.0062, x=x + 0.003, mat="att_brass", segments=14)


def mag_coupler():
    # A second magazine beside the gun's, clamped to it: swap it in at the reload.
    ar_mag("mc_mag", 0.0165, 0.020)
    for i, z in enumerate((-0.012, -0.072)):
        box("mc_clamp_%d" % i, (0.050, 0.064, 0.012), (0.0, 0.018 + z * -0.15, z), mat="att_black", bevel=0.0022)
        for s in (-1.0, 1.0):
            xrod("mc_bolt_%d_%d" % (i, int(s)), 0.0028, s * 0.0250, s * 0.0262, 0.018 + z * -0.15 + s * 0.018, z,
                 mat="att_bright", segments=10)


# ================================================================ shotgun side saddle, recoil pad

def shell_carrier():
    box("sh_plate", (0.0050, 0.098, 0.040), (-0.0025, 0.0, 0.0), mat="att_black", bevel=0.0012)
    box("sh_band", (0.0040, 0.098, 0.010), (-0.0272, 0.0, 0.004), mat="att_rubber", bevel=0.0010)
    for i in range(5):
        y = -0.036 + i * 0.018
        vrod("sh_hull_%d" % i, 0.0103, -0.0158, y, -0.016, 0.015, mat="att_shell", segments=22)
        vrod("sh_brass_%d" % i, 0.0106, -0.0158, y, -0.0215, -0.0145, mat="att_brass", segments=22)
        vrod("sh_rim_%d" % i, 0.0112, -0.0158, y, -0.0222, -0.0212, mat="att_brass", segments=22)
        vrod("sh_crimp_%d" % i, 0.0085, -0.0158, y, 0.015, 0.0158, mat="att_shell", segments=22)
    for i, y in enumerate((-0.040, 0.040)):
        xrod("sh_screw_%d" % i, 0.0022, 0.0, 0.0008, y, 0.010, mat="att_bright", segments=10)


def recoil_pad():
    box("rp_pad", (0.044, 0.024, 0.134), (0.0, -0.012, -0.030), mat="att_rubber", bevel=0.0060)
    box("rp_plate", (0.040, 0.004, 0.126), (0.0, -0.002, -0.030), mat="att_black", bevel=0.0012)
    for i in range(9):
        z = -0.086 + i * 0.014
        box("rp_groove_%d" % i, (0.036, 0.0020, 0.0026), (0.0, -0.0241, z), mat="att_dark", bevel=0.0)


BUILDERS = {
    "red_dot": red_dot, "holo": holo, "scope_4x": scope_4x, "suppressor": suppressor, "compensator": compensator,
    "muzzle_brake": muzzle_brake, "choke": choke, "grip_vertical": grip_vertical, "grip_angled": grip_angled,
    "mag_extended": mag_extended, "mag_coupler": mag_coupler, "shell_carrier": shell_carrier, "recoil_pad": recoil_pad,
}


def build_one(att_id):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _materials.clear()
    GROUPS["body"] = []
    special_materials()
    BUILDERS[att_id]()
    obj = join(GROUPS["body"], att_id)
    m = obj.matrix_world.copy()
    obj.data.transform(m)
    obj.matrix_world = Matrix()
    faces = len(obj.data.polygons)
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, att_id + ".glb")
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_yup=True, export_apply=True)
    lo = [min(v.co[k] for v in obj.data.vertices) for k in range(3)]
    hi = [max(v.co[k] for v in obj.data.vertices) for k in range(3)]
    print("ATTACHMENT", att_id, "faces", faces, "bytes", os.path.getsize(path),
          "x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f" % (lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    for a in args:
        if a.startswith("only="):
            only = a[5:].split(",")
    for att_id in BUILDERS:
        if only is None or att_id in only:
            build_one(att_id)


main()
