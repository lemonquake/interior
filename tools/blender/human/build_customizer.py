"""Builds modular multiplayer customization assets:
  - 17 standalone skinned hairstyles -> game/assets/characters/hair/hair_<style>.glb (tintable to any color)
  - 14 clean survivor outfits (hairless, ready for any modular hairstyle) -> game/assets/characters/survivors/outfits/outfit_<key>.glb
  - 0.89: 16 Sleepy Store outfits (STORE_OUTFITS: uniforms, shirts, suits, and four bloodied copies) -> the same folder

Run in Blender:
  blender -b --factory-startup --python tools/blender/human/build_customizer.py -- [hair] [outfits] [only=<key>,...]
          [preview]

  only=     builds (or previews) just those outfit keys; the other outfit files are not touched
  preview   renders each outfit (front and three-quarter, idle) -> work/v89/cosmetics/outfits_<n>.png
"""
import copy
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_human as bh
import build_zombies as town
import hair_kit

HAIR_OUT = os.path.join(town.ROOT, "game", "assets", "characters", "hair")
OUTFIT_OUT = os.path.join(town.ROOT, "game", "assets", "characters", "survivors", "outfits")
WORK_CUST = os.path.join(town.ROOT, "work", "v44", "customizer")
WORK_STORE = os.path.join(town.ROOT, "work", "v89", "cosmetics")

OUTFITS = [
    dict(key="tactical", seed=901,
         top=dict(kind="shirt", sleeve=0.68, color=(0.14, 0.16, 0.14), blood=0.0),
         bottom=dict(kind="pants", loose=0.012, color=(0.12, 0.13, 0.12), blood=0.0),
         shoes=dict(style="boot", color=(0.06, 0.06, 0.065)),
         gear=dict(vest=dict(color=(0.18, 0.22, 0.16), blood=0.0),
                   belt=dict(color=(0.08, 0.08, 0.085), pouches=True))),
    dict(key="hoodie_dark", seed=902,
         top=dict(kind="hoodie", sleeve=0.69, hem=0.91, color=(0.12, 0.13, 0.15), blood=0.0),
         bottom=dict(kind="pants", color=(0.10, 0.13, 0.20), pattern="denim", blood=0.0),
         shoes=dict(style="sneaker", color=(0.14, 0.14, 0.16))),
    dict(key="hoodie_crimson", seed=903,
         top=dict(kind="hoodie", sleeve=0.69, hem=0.91, color=(0.48, 0.10, 0.14), blood=0.0),
         bottom=dict(kind="pants", color=(0.09, 0.095, 0.11), pattern="denim", blood=0.0),
         shoes=dict(style="sneaker", color=(0.76, 0.76, 0.74))),
    dict(key="biker", seed=904,
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.93, color=(0.07, 0.07, 0.08),
                  under_color=(0.82, 0.82, 0.80), pattern="leather", blood=0.0),
         bottom=dict(kind="pants", color=(0.10, 0.12, 0.18), pattern="denim", blood=0.0),
         shoes=dict(style="boot", color=(0.06, 0.055, 0.055)),
         gear=dict(belt=dict(color=(0.07, 0.07, 0.075), pouches=False))),
    dict(key="paramedic", seed=905,
         top=dict(kind="shirt", sleeve=0.68, color=(0.10, 0.26, 0.60), color2=(0.82, 0.88, 0.18),
                  pattern="hivis", blood=0.0),
         bottom=dict(kind="pants", loose=0.012, color=(0.08, 0.12, 0.22), blood=0.0),
         shoes=dict(style="boot", color=(0.06, 0.06, 0.065)),
         gear=dict(belt=dict(color=(0.07, 0.07, 0.08), pouches=True))),
    dict(key="flannel", seed=906,
         top=dict(kind="shirt", sleeve=0.66, color=(0.60, 0.12, 0.12), color2=(0.09, 0.09, 0.10),
                  pattern="plaid", blood=0.0),
         bottom=dict(kind="pants", color=(0.18, 0.26, 0.42), pattern="denim", blood=0.0),
         shoes=dict(style="boot", color=(0.28, 0.17, 0.09))),
    dict(key="police", seed=907,
         top=dict(kind="shirt", sleeve=0.38, color=(0.08, 0.14, 0.28), color2=(0.78, 0.68, 0.24),
                  pattern="button_placket", blood=0.0),
         bottom=dict(kind="pants", color=(0.06, 0.09, 0.18), blood=0.0),
         shoes=dict(style="boot", color=(0.05, 0.05, 0.055)),
         gear=dict(belt=dict(color=(0.06, 0.06, 0.065), pouches=True))),
    dict(key="doctor", seed=908,
         top=dict(kind="open_jacket", sleeve=0.68, hem=0.92, color=(0.86, 0.87, 0.86),
                  under_color=(0.16, 0.52, 0.54), blood=0.0),
         bottom=dict(kind="pants", color=(0.14, 0.16, 0.20), blood=0.0),
         shoes=dict(style="dress", color=(0.09, 0.08, 0.08)),
         gear=dict(coat_tail=dict(z0=0.46, open_front=True, color=(0.86, 0.87, 0.86), blood=0.0),
                   stethoscope=dict(color=(0.10, 0.11, 0.13)))),
    dict(key="athlete", seed=909,
         top=dict(kind="sando", color=(0.70, 0.12, 0.14), color2=(0.10, 0.10, 0.12), pattern="jersey", blood=0.0),
         bottom=dict(kind="shorts", z0=0.48, loose=0.020, color=(0.10, 0.10, 0.12), color2=(0.70, 0.12, 0.14),
                     pattern="side_stripe", blood=0.0),
         shoes=dict(style="sneaker", color=(0.76, 0.16, 0.16))),
    dict(key="mechanic", seed=910,
         top=dict(kind="coveralls", sleeve=0.66, color=(0.14, 0.22, 0.36), color2=(0.72, 0.24, 0.12),
                  pattern="chest_band", blood=0.0),
         bottom=dict(kind="pants", color=(0.14, 0.22, 0.36), blood=0.0),
         shoes=dict(style="boot", color=(0.16, 0.11, 0.07))),
    dict(key="barong", seed=911,
         top=dict(kind="shirt", sleeve=0.68, hem=0.89, color=(0.88, 0.84, 0.72), color2=(0.72, 0.65, 0.48),
                  pattern="barong", blood=0.0),
         bottom=dict(kind="pants", color=(0.11, 0.11, 0.13), blood=0.0),
         shoes=dict(style="dress", color=(0.08, 0.06, 0.05))),
    dict(key="raincoat", seed=912,
         top=dict(kind="hoodie", sleeve=0.69, hem=0.90, color=(0.84, 0.68, 0.10), blood=0.0),
         bottom=dict(kind="pants", color=(0.14, 0.16, 0.18), blood=0.0),
         shoes=dict(style="boot", color=(0.14, 0.28, 0.16)),
         gear=dict(coat_tail=dict(z0=0.54, open_front=True, color=(0.84, 0.68, 0.10), blood=0.0))),
    dict(key="camo", seed=913,
         top=dict(kind="shirt", sleeve=0.68, color=(0.24, 0.32, 0.19), color2=(0.14, 0.18, 0.10),
                  pattern="camo", blood=0.0),
         bottom=dict(kind="pants", loose=0.014, color=(0.22, 0.30, 0.18), color2=(0.13, 0.17, 0.10),
                     pattern="camo", blood=0.0),
         shoes=dict(style="boot", color=(0.08, 0.075, 0.06)),
         gear=dict(vest=dict(color=(0.16, 0.20, 0.13), blood=0.0),
                   belt=dict(color=(0.11, 0.12, 0.09), pouches=True))),
    dict(key="office", seed=914,
         top=dict(kind="shirt", sleeve=0.68, color=(0.68, 0.78, 0.88), color2=(0.54, 0.64, 0.76),
                  pattern="button_placket", blood=0.0),
         bottom=dict(kind="pants", color=(0.13, 0.14, 0.16), blood=0.0),
         shoes=dict(style="dress", color=(0.06, 0.055, 0.055)),
         gear=dict(necktie=dict(color=(0.58, 0.10, 0.12), color2=(0.82, 0.70, 0.28), pattern="stripes_h", blood=0.0))),
]

# 0.89: the Sleepy Store's outfits. Built like the 14 above (same body, the same garment shells), the detail
# (pockets, seams, shoulder boards, zips, lapels, camouflage) painted by the "look" painters below. No logos, no text.
# keep_blood: the blood is kept (the clean painter zeroes it for the others) and fresh wet blood is laid over it.
STORE_OUTFITS = [
    dict(key="scrubs", seed=915,
         top=dict(kind="shirt", sleeve=0.36, color=(0.15, 0.47, 0.49), look="scrubs_top", blood=0.0, dirt=0.35),
         bottom=dict(kind="pants", loose=0.016, color=(0.15, 0.47, 0.49), look="scrubs_pants", blood=0.0, dirt=0.35),
         shoes=dict(style="sneaker", color=(0.78, 0.78, 0.76), dirt=0.4)),
    dict(key="security", seed=916,
         top=dict(kind="shirt", sleeve=0.38, color=(0.86, 0.86, 0.84), pattern="button_placket", look="guard_shirt",
                  blood=0.0, dirt=0.3),
         bottom=dict(kind="pants", color=(0.045, 0.05, 0.085), look="dress_pants", blood=0.0, dirt=0.35),
         shoes=dict(style="dress", color=(0.03, 0.03, 0.032), dirt=0.25),
         gear=dict(belt=dict(color=(0.03, 0.03, 0.033), pouches=True))),
    dict(key="tracksuit", seed=917,
         top=dict(kind="shirt", sleeve=0.69, color=(0.06, 0.08, 0.19), color2=(0.86, 0.86, 0.84), look="track_top",
                  blood=0.0, dirt=0.3),
         bottom=dict(kind="pants", loose=0.010, color=(0.06, 0.08, 0.19), color2=(0.86, 0.86, 0.84), look="track_pants",
                     blood=0.0, dirt=0.35),
         shoes=dict(style="sneaker", color=(0.80, 0.80, 0.78), dirt=0.4)),
    dict(key="denim_jacket", seed=918,
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.93, color=(0.22, 0.34, 0.52), under_color=(0.88, 0.88, 0.86),
                  pattern="denim", look="denim_jacket", blood=0.0, dirt=0.35),
         bottom=dict(kind="pants", color=(0.09, 0.12, 0.21), pattern="denim", look="jeans", blood=0.0, dirt=0.4),
         shoes=dict(style="sneaker", color=(0.14, 0.13, 0.13), dirt=0.4),
         gear=dict(belt=dict(color=(0.20, 0.12, 0.07), pouches=False))),
    dict(key="batik", seed=919,
         top=dict(kind="shirt", sleeve=0.37, hem=0.92, color=(0.30, 0.13, 0.06), color2=(0.84, 0.70, 0.46),
                  pattern="batik", look="print_shirt", blood=0.0, dirt=0.3),
         bottom=dict(kind="pants", color=(0.09, 0.09, 0.10), look="dress_pants", blood=0.0, dirt=0.35),
         shoes=dict(style="dress", color=(0.10, 0.06, 0.04), dirt=0.3)),
    dict(key="floral", seed=920,
         top=dict(kind="shirt", sleeve=0.37, hem=0.92, color=(0.07, 0.20, 0.36), color2=(0.90, 0.84, 0.70),
                  pattern="floral", look="print_shirt", blood=0.0, dirt=0.3),
         bottom=dict(kind="shorts", z0=0.47, loose=0.020, color=(0.62, 0.55, 0.40), look="chino_shorts", blood=0.0,
                     dirt=0.35),
         shoes=dict(style="sneaker", color=(0.70, 0.68, 0.64), dirt=0.45)),
    dict(key="pinstripe", seed=921,
         top=dict(kind="open_jacket", sleeve=0.69, hem=0.89, color=(0.075, 0.08, 0.10), color2=(0.40, 0.42, 0.46),
                  under_color=(0.88, 0.88, 0.88), look="suit_jacket", blood=0.0, dirt=0.25),
         bottom=dict(kind="pants", color=(0.075, 0.08, 0.10), color2=(0.40, 0.42, 0.46), look="suit_pants", blood=0.0,
                     dirt=0.3),
         shoes=dict(style="dress", color=(0.025, 0.022, 0.022), dirt=0.2),
         gear=dict(necktie=dict(color=(0.36, 0.05, 0.08), blood=0.0, dirt=0.2))),
    dict(key="black_tactical", seed=922,
         top=dict(kind="shirt", sleeve=0.68, color=(0.045, 0.045, 0.05), look="tac_shirt", blood=0.0, dirt=0.4),
         bottom=dict(kind="pants", loose=0.012, color=(0.045, 0.045, 0.05), look="tac_pants", blood=0.0, dirt=0.45),
         shoes=dict(style="boot", color=(0.03, 0.03, 0.033)),
         gear=dict(vest=dict(color=(0.035, 0.035, 0.04), blood=0.0, dirt=0.4),
                   belt=dict(color=(0.03, 0.03, 0.033), pouches=True))),
    dict(key="urban_camo", seed=923,
         top=dict(kind="shirt", sleeve=0.68, color=(0.40, 0.41, 0.42), look="urban_camo_shirt", blood=0.0, dirt=0.4),
         bottom=dict(kind="pants", loose=0.014, color=(0.40, 0.41, 0.42), look="urban_camo_pants", blood=0.0, dirt=0.45),
         shoes=dict(style="boot", color=(0.04, 0.04, 0.045)),
         gear=dict(vest=dict(color=(0.13, 0.135, 0.14), blood=0.0, dirt=0.4),
                   belt=dict(color=(0.05, 0.05, 0.055), pouches=True))),
    dict(key="pyjamas", seed=924,
         top=dict(kind="shirt", sleeve=0.66, hem=0.91, color=(0.70, 0.77, 0.86), color2=(0.15, 0.21, 0.40),
                  pattern="pyjama", trim=(0.15, 0.21, 0.40), trim_z=1.37, trim_neck=0.118, trim_cuff=0.018,
                  blood=0.0, dirt=0.2),
         bottom=dict(kind="pants", loose=0.016, color=(0.70, 0.77, 0.86), color2=(0.15, 0.21, 0.40), pattern="pyjama",
                     trousers=True, blood=0.0, dirt=0.25),
         shoes=dict(style="dress", color=(0.08, 0.09, 0.14), dirt=0.2)),
    dict(key="hivis_shirt", seed=925,
         top=dict(kind="shirt", sleeve=0.66, color=(0.92, 0.40, 0.07), color2=(0.80, 0.82, 0.84), pattern="hivis",
                  look="hivis_shirt", blood=0.0, dirt=0.55),
         bottom=dict(kind="pants", loose=0.014, color=(0.11, 0.13, 0.19), color2=(0.80, 0.82, 0.84), look="work_pants",
                     blood=0.0, dirt=0.65),
         shoes=dict(style="boot", color=(0.22, 0.14, 0.07)),
         gear=dict(belt=dict(color=(0.08, 0.06, 0.045), pouches=False))),
    dict(key="school_uniform", seed=926,
         top=dict(kind="shirt", sleeve=0.36, color=(0.88, 0.87, 0.84), pattern="pilcst", blood=0.0, dirt=0.3),
         bottom=dict(kind="pants", color=(0.06, 0.08, 0.18), look="dress_pants", blood=0.0, dirt=0.35),
         shoes=dict(style="dress", color=(0.035, 0.035, 0.04), dirt=0.25),
         gear=dict(necktie=dict(color=(0.40, 0.05, 0.08), blood=0.0, dirt=0.2))),
    # The four bloodied copies: the same garments as tactical, raincoat, doctor and barong, new seeds.
    dict(key="tactical_blood", seed=927, keep_blood=True, fresh=0.85,
         top=dict(kind="shirt", sleeve=0.68, color=(0.14, 0.16, 0.14), blood=0.62),
         bottom=dict(kind="pants", loose=0.012, color=(0.12, 0.13, 0.12), blood=0.55),
         shoes=dict(style="boot", color=(0.06, 0.06, 0.065)),
         gear=dict(vest=dict(color=(0.18, 0.22, 0.16), blood=0.66),
                   belt=dict(color=(0.08, 0.08, 0.085), pouches=True))),
    dict(key="raincoat_blood", seed=928, keep_blood=True, fresh=0.85,
         top=dict(kind="hoodie", sleeve=0.69, hem=0.90, color=(0.84, 0.68, 0.10), blood=0.58),
         bottom=dict(kind="pants", color=(0.14, 0.16, 0.18), blood=0.5),
         shoes=dict(style="boot", color=(0.14, 0.28, 0.16)),
         gear=dict(coat_tail=dict(z0=0.54, open_front=True, color=(0.84, 0.68, 0.10), blood=0.62))),
    dict(key="doctor_blood", seed=929, keep_blood=True, fresh=0.9,
         top=dict(kind="open_jacket", sleeve=0.68, hem=0.92, color=(0.86, 0.87, 0.86),
                  under_color=(0.16, 0.52, 0.54), blood=0.56),
         bottom=dict(kind="pants", color=(0.14, 0.16, 0.20), blood=0.5),
         shoes=dict(style="dress", color=(0.09, 0.08, 0.08)),
         gear=dict(coat_tail=dict(z0=0.46, open_front=True, color=(0.86, 0.87, 0.86), blood=0.6),
                   stethoscope=dict(color=(0.10, 0.11, 0.13)))),
    dict(key="barong_blood", seed=930, keep_blood=True, fresh=0.9,
         top=dict(kind="shirt", sleeve=0.68, hem=0.89, color=(0.88, 0.84, 0.72), color2=(0.72, 0.65, 0.48),
                  pattern="barong", blood=0.56),
         bottom=dict(kind="pants", color=(0.11, 0.11, 0.13), blood=0.5),
         shoes=dict(style="dress", color=(0.08, 0.06, 0.05))),
]
OUTFITS = OUTFITS + STORE_OUTFITS
STORE_KEYS = [o["key"] for o in STORE_OUTFITS]


# ================================================================ 0.89 look painters
# paint_cloth (build_zombies) is affine in its starting colour: every step after the pattern (weave, fade, dirt, blood,
# trim) mixes towards fixed colours with per-texel weights the colour does not change. So a layout of several
# colours is painted as the same cloth in each colour and blended by the layout's masks, and the weathering stays one.

sm = town.smooth


def _paint_as(orig, p, spec, v, salt, color, keep_pattern=True):
    s = dict(spec)
    s["color"] = tuple(color)
    s.pop("look", None)
    if not keep_pattern:
        s["pattern"] = ""
    return orig(p, s, v, salt)


def layered(orig, p, spec, v, salt, layers, keep_pattern=True):
    """layers: [(colour, weight per texel or None for the base)], painted over each other in order."""
    cache = {}

    def get(col):
        k = tuple(round(float(x), 4) for x in col)
        if k not in cache:
            cache[k] = _paint_as(orig, p, spec, v, salt, col, keep_pattern)
        return cache[k]
    out = get(layers[0][0]).copy()
    for col, w in layers[1:]:
        if w is None or not np.any(w > 1e-4):
            continue
        out = out + (get(col) - out) * np.clip(w, 0.0, 1.0)[:, None]
    return out


def shade(c, k):
    return tuple(float(x) * k for x in c)


def box2(a, lo, hi, soft=0.0012):
    """1 inside [lo, hi] (soft edges), per texel."""
    return sm(lo - soft, lo + soft, a) * sm(hi + soft, hi - soft, a)


def line(d, w=0.0012, soft=0.0007):
    """A thin line where |d| < w."""
    return sm(w + soft, w - soft, np.abs(d))


def stitch(d, along, w=0.0007, pitch=0.006):
    """A dashed stitch line where |d| < w, dashed along `along`."""
    return line(d, w, 0.0004) * (((along / pitch) % 1.0) < 0.62)


def front_of(p, y=-0.02):
    return (p[:, 1] < y).astype(np.float32)


def rect_outline(x, z, x0, x1, z0, z1, w=0.0012):
    inside = box2(x, x0, x1) * box2(z, z0, z1)
    edge = np.maximum(np.maximum(line(x - x0, w), line(x - x1, w)) * box2(z, z0, z1),
                      np.maximum(line(z - z0, w), line(z - z1, w)) * box2(x, x0, x1))
    return inside, edge


def arm_frame(p):
    """For texels on a T-pose sleeve: distance along the arm, and the across-arm coordinate on its top (outer) side."""
    ax = np.abs(p[:, 0])
    across = p[:, 1] + 0.006
    up = p[:, 2] - 1.44
    return ax, across, up


def torso_s(p):
    """Around-the-body coordinate (m) for stripes that run down the torso and along the legs and sleeves."""
    n = len(p)
    legs = p[:, 2] < 0.90
    arm_m = (np.abs(p[:, 0]) > 0.21) & (p[:, 2] > 1.20)
    cx = np.where(legs, np.sign(p[:, 0]) * 0.092, 0.0)
    s = np.arctan2(p[:, 0] - cx, p[:, 1] + 0.01) * np.where(legs, 0.075, 0.15)
    s_arm = np.arctan2(p[:, 2] - 1.44, p[:, 1] + 0.005) * 0.045
    return np.where(arm_m, s_arm, s)


def buttons(c, p, xs, zs, r=0.0052, col=(0.10, 0.10, 0.11), front=True):
    for x in xs:
        for z in zs:
            d = np.hypot(p[:, 0] - x, p[:, 2] - z)
            m = sm(r + 0.0008, r - 0.0008, d) * (front_of(p) if front else 1.0)
            c = town.mix(c, col, m)
            c = town.mix(c, np.asarray(col, np.float32) * 1.9 + 0.06, sm(r * 0.45, r * 0.2, np.abs(d - r * 0.55)) * m * 0.5)
            hole = sm(0.0011, 0.0006, np.hypot(np.abs(p[:, 0] - x) - 0.0014, p[:, 2] - z)) * m
            c = town.mix(c, np.asarray(col, np.float32) * 0.35, hole * 0.8)
    return c


def look_layers(look, p, spec):
    """The colour layout of a look: [(colour, mask)] (base first) and keep_pattern."""
    col = spec["color"]
    c2 = spec.get("color2", col)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    fr = front_of(p)
    if look == "scrubs_top":
        # V-neck with a darker binding, a dark undershirt in the V, a chest pocket with a pen slot, side seams.
        vz = 1.345
        t = np.clip((z - vz) / (1.50 - vz), 0.0, 1.0)
        v_edge = ax - 0.062 * t
        in_v = (v_edge < 0.0) & (z > vz) & (z < 1.52)
        bind = sm(0.0135, 0.0105, np.abs(v_edge + 0.006)) * (z > vz - 0.006) * (z < 1.52) * fr
        pocket, pe = rect_outline(x, z, 0.048, 0.118, 1.205, 1.290)
        slot = line(x - 0.072, 0.0011) * box2(z, 1.255, 1.290)
        seams = line(y - 0.004, 0.0013) * (ax > 0.12) * (ax < 0.20) * (z < 1.38)
        hem = (z < spec.get("hem", 0.93) + 0.016).astype(np.float32) * 0.45 + (ax > spec["sleeve"] - 0.016) * 0.45
        dark = shade(col, 0.72)
        return [(col, None), (shade(col, 0.88), np.maximum(pocket * fr * 0.6, hem)), (dark, np.maximum(pe * fr, np.maximum(slot * fr, seams))),
                (dark, bind), ((0.07, 0.075, 0.08), in_v.astype(np.float32) * fr)], True
    if look == "scrubs_pants":
        band = box2(z, 0.952, 1.10).astype(np.float32)
        cord = np.maximum(line(x - 0.012, 0.0016), line(x + 0.012, 0.0016)) * box2(z, 0.905, 0.966) * fr
        knot = sm(0.006, 0.004, np.hypot(x, z - 0.968)) * fr
        seam_o = line(y - 0.004, 0.0013) * (ax > 0.11)
        pocket, pe = rect_outline(y, z, -0.050, 0.035, 0.60, 0.72)
        side_p = pe * (x < -0.11)
        hem = (z < spec.get("z0", 0.108) + 0.02).astype(np.float32)
        return [(col, None), (shade(col, 0.82), np.maximum(band * 0.55, hem * 0.45)), (shade(col, 0.70), np.maximum(seam_o, side_p)),
                (shade(col, 1.25), np.maximum(cord, knot))], True
    if look == "guard_shirt":
        navy = (0.05, 0.07, 0.17)
        # Shoulder boards along the top of each shoulder, with a button at the collar end.
        board = box2(ax, 0.098, 0.205) * box2(y + 0.012, -0.024, 0.024) * (z > 1.42)
        # A second chest pocket (the pattern draws the left one) and flaps on both.
        pocket_r, pe_r = rect_outline(x, z, -0.130, -0.055, 1.22, 1.31)
        flap = box2(ax, 0.055, 0.130) * box2(z, 1.285, 1.312) * fr
        flap_e = line(z - 1.285, 0.0012) * box2(ax, 0.055, 0.130) * fr
        # The agency patch high on the left sleeve: a navy shield edged in gold (no lettering).
        u = ax - 0.285
        w = y + 0.006
        half = np.where(u < 0.004, 0.022, 0.022 * np.clip((0.030 - u) / 0.026, 0.0, 1.0))
        shield = box2(u, -0.030, 0.030) * sm(0.0006, -0.0006, np.abs(w) - half) * (z > 1.43) * (x > 0)
        rim = shield * (1.0 - box2(u, -0.0275, 0.0265) * sm(0.0006, -0.0006, np.abs(w) - (half - 0.0028)))
        return [(col, None), (shade(col, 0.88), pocket_r * fr), (shade(col, 0.70), pe_r * fr),
                (shade(col, 0.93), flap), (shade(col, 0.68), flap_e), (navy, board), (navy, shield), ((0.74, 0.60, 0.22), rim)], True
    if look == "dress_pants":
        crease = line(ax - 0.094, 0.0011) * fr * (z < 0.88)
        crease_b = line(ax - 0.090, 0.0011) * (y > 0.02) * (z < 0.80)
        seam_o = line(y - 0.004, 0.0012) * (ax > 0.11)
        band = box2(z, 0.958, 1.10)
        welt = line(z - 0.935, 0.0012) * box2(ax, 0.05, 0.12) * (y > 0.04)
        return [(col, None), (shade(col, 0.80), band * 0.5), (shade(col, 1.45), np.maximum(crease, crease_b) * 0.55),
                (shade(col, 0.62), np.maximum(seam_o, welt))], True
    if look == "track_top":
        sx = spec["sleeve"]
        stripe = box2(y + 0.006, -0.0075, 0.0075) * (ax > 0.20) * (ax < sx - 0.035) * (z > 1.42)
        pipe = np.maximum(line(y + 0.006 - 0.0108, 0.0012), line(y + 0.006 + 0.0108, 0.0012)) * (ax > 0.20) * (ax < sx - 0.035) * (z > 1.42)
        cuff = (ax > sx - 0.032).astype(np.float32)
        hem = (z < spec.get("hem", 0.93) + 0.035).astype(np.float32)
        nr = np.hypot(x, y + 0.025)
        collar = (z > 1.40) * sm(0.128, 0.120, nr)
        tip = (z > 1.40) * sm(0.0030, 0.0015, np.abs(nr - 0.112))
        tape = box2(x, -0.0065, 0.0065) * fr * (z < 1.50)
        return [(col, None), (shade(col, 0.70), np.maximum(np.maximum(cuff, hem) * 0.7, collar * 0.5)), (shade(col, 0.6), tape),
                (c2, np.maximum(stripe, tip)), ((0.62, 0.10, 0.10), pipe)], True
    if look == "track_pants":
        s = box2(y - 0.004, -0.0085, 0.0085) * (ax > 0.11) * (z < 0.99)
        pipe = np.maximum(line(y - 0.004 - 0.0118, 0.0012), line(y - 0.004 + 0.0118, 0.0012)) * (ax > 0.11) * (z < 0.99)
        band = box2(z, 0.95, 1.10)
        cuff = (z < spec.get("z0", 0.108) + 0.035).astype(np.float32)
        return [(col, None), (shade(col, 0.70), np.maximum(band, cuff) * 0.7), (c2, s), ((0.62, 0.10, 0.10), pipe)], True
    if look == "suit_jacket":
        s = torso_s(p)
        pin = sm(0.0012, 0.0004, np.abs(((s / 0.0175) % 1.0) - 0.5) * 0.0175)
        # Lapels: the facing along the open front, wide at the chest and narrowing to the top button, with a notch.
        lz = np.clip((z - 1.05) / (1.42 - 1.05), 0.0, 1.0)
        lap_w = 0.010 + 0.040 * lz ** 1.3
        lapel = fr * (z > 1.05) * (z < 1.47) * sm(0.0016, -0.0016, (ax - 0.056) - lap_w)
        lapel *= 1.0 - (box2(z, 1.385, 1.405) * box2(ax - 0.056, lap_w - 0.016, lap_w + 0.01))
        lap_e = fr * (z > 1.05) * (z < 1.47) * line((ax - 0.056) - lap_w, 0.0011)
        breast = line(z - 1.295, 0.0014) * box2(x, 0.075, 0.135) * fr
        hip = np.maximum(line(z - 1.015, 0.0014), line(z - 1.04, 0.001) * 0.6) * box2(ax, 0.085, 0.165) * fr
        return [(col, None), (c2, pin * 0.55 * (1.0 - lapel)), (shade(col, 1.35), lapel * 0.6),
                (shade(col, 0.55), np.maximum(np.maximum(lap_e, breast), hip))], True
    if look == "suit_pants":
        s = torso_s(p)
        pin = sm(0.0012, 0.0004, np.abs(((s / 0.0175) % 1.0) - 0.5) * 0.0175)
        crease = line(ax - 0.094, 0.0011) * fr * (z < 0.88)
        band = box2(z, 0.958, 1.10)
        return [(col, None), (c2, pin * 0.55), (shade(col, 0.75), band * 0.6), (shade(col, 1.6), crease * 0.5)], True
    if look == "tac_shirt":
        ua = box2(ax, 0.235, 0.325) * box2(y + 0.004, -0.030, 0.030) * (z > 1.43)
        _, ue = rect_outline(ax, y + 0.004, 0.235, 0.325, -0.030, 0.030)
        velcro = box2(ax, 0.245, 0.300) * box2(y + 0.004, -0.019, 0.019) * (z > 1.43)
        elbow = box2(ax, 0.43, 0.52) * (z < 1.44) * (y < 0.0)
        cuff = (ax > spec["sleeve"] - 0.03).astype(np.float32)
        return [(col, None), (shade(col, 1.35), np.maximum(ua * 0.6, elbow * 0.5)), (shade(col, 0.6), ue * (z > 1.43) * box2(ax, 0.2, 0.36)),
                (shade(col, 1.9), velcro * 0.7), (shade(col, 0.75), cuff * 0.6)], True
    if look == "tac_pants":
        cargo, ce = rect_outline(y, z, -0.052, 0.040, 0.56, 0.71)
        cargo = cargo * (ax > 0.115)
        ce = ce * (ax > 0.115)
        flap = box2(y, -0.055, 0.043) * box2(z, 0.685, 0.715) * (ax > 0.115)
        knee = box2(z, 0.46, 0.58) * fr * box2(ax, 0.04, 0.15)
        _, ke = rect_outline(ax, z, 0.045, 0.145, 0.46, 0.58)
        band = box2(z, 0.955, 1.10)
        seam = line(y - 0.004, 0.0012) * (ax > 0.11)
        return [(col, None), (shade(col, 1.4), np.maximum(cargo, knee) * 0.55), (shade(col, 1.25), flap * 0.8),
                (shade(col, 0.55), np.maximum(np.maximum(ce, ke * fr), np.maximum(seam, band * 0.4)))], True
    if look in ("urban_camo_shirt", "urban_camo_pants"):
        seed = 7300 + (0 if look.endswith("shirt") else 40)
        q = p * np.array((1.0, 1.0, 0.75), np.float32)
        n1 = town.fbm(q, 7.0, seed + 11, octaves=3)
        n2 = town.fbm(q, 8.5, seed + 23, octaves=3)
        n3 = town.fbm(q, 10.0, seed + 31, octaves=3)
        light = sm(0.555, 0.565, n1)
        darkm = sm(0.585, 0.595, n2)
        black = sm(0.615, 0.625, n3) * (1.0 - light)
        layers = [((0.44, 0.45, 0.46), None), ((0.64, 0.65, 0.65), light), ((0.25, 0.26, 0.27), darkm), ((0.07, 0.072, 0.08), black)]
        if look.endswith("shirt"):
            ua = box2(ax, 0.235, 0.32) * box2(y + 0.004, -0.028, 0.028) * (z > 1.43)
            _, ue = rect_outline(ax, y + 0.004, 0.235, 0.32, -0.028, 0.028)
            layers.append(((0.12, 0.125, 0.13), ue * (z > 1.43) * box2(ax, 0.2, 0.36)))
            layers.append(((0.30, 0.30, 0.31), sm(0.0016, 0.0006, np.abs(ax - 0.0)) * fr * (z > 0.95) * (z < 1.46)))
        else:
            _, ce = rect_outline(y, z, -0.052, 0.040, 0.56, 0.71)
            layers.append(((0.12, 0.125, 0.13), ce * (ax > 0.115)))
            layers.append(((0.12, 0.125, 0.13), line(y - 0.004, 0.0012) * (ax > 0.11)))
        return layers, False
    if look == "hivis_shirt":
        silver = spec.get("color2", (0.8, 0.8, 0.8))
        bands = (box2(ax, 0.505, 0.530) + box2(ax, 0.570, 0.595)) * (ax < spec["sleeve"] - 0.03)
        placket = box2(x, -0.016, 0.016) * fr * (z > 1.30) * (z < 1.47)
        pe = (line(x - 0.016, 0.0011) + line(x + 0.016, 0.0011)) * fr * (z > 1.30) * (z < 1.47)
        cuff = (ax > spec["sleeve"] - 0.025).astype(np.float32)
        nr = np.hypot(x, y + 0.025)
        collar = (z > 1.40) * sm(0.125, 0.117, nr)
        return [(col, None), (shade(col, 0.86), np.maximum(placket, np.maximum(cuff, collar) * 0.8)), (shade(col, 0.6), pe),
                (silver, np.clip(bands, 0, 1) * 0.92)], True
    if look == "work_pants":
        silver = spec.get("color2", (0.8, 0.8, 0.8))
        cargo, ce = rect_outline(y, z, -0.050, 0.040, 0.57, 0.71)
        band = box2(z, 0.955, 1.10)
        refl = box2(z, 0.285, 0.315) + box2(z, 0.345, 0.375)
        knee = box2(z, 0.47, 0.57) * fr * box2(ax, 0.045, 0.145)
        return [(col, None), (shade(col, 1.3), np.maximum(cargo * (ax > 0.115), knee) * 0.5),
                (shade(col, 0.55), np.maximum(ce * (ax > 0.115), np.maximum(band * 0.4, line(y - 0.004, 0.0012) * (ax > 0.11)))),
                (silver, np.clip(refl, 0, 1) * 0.92)], True
    if look == "denim_jacket":
        thread = (0.74, 0.50, 0.20)
        ex = ax - 0.056
        yoke_f = (z > 1.36) * fr
        yoke_b = (z > 1.33) * (y > 0.02)
        pocket = box2(ax, 0.072, 0.136) * box2(z, 1.23, 1.325) * fr
        flap = box2(ax, 0.070, 0.138) * box2(z, 1.30, 1.335) * fr
        flap_p = flap * sm(0.0012, -0.0012, (1.30 + 0.012 * (1.0 - np.abs(ax - 0.104) / 0.034)) - z)
        st = np.zeros(len(p), np.float32)
        for off in (0.0035, 0.0075):
            st = np.maximum(st, stitch(ex - off, z) * fr * (z < 1.44))
            st = np.maximum(st, stitch(z - (1.36 - off), x) * fr * (ax > 0.06) * (ax < 0.20))
            st = np.maximum(st, stitch(z - (1.33 - off), x) * (y > 0.02) * (ax < 0.20))
            st = np.maximum(st, stitch(z - (spec.get("hem", 0.93) + 0.045 + off), x) * (ax < 0.24))
            st = np.maximum(st, stitch(ax - (spec["sleeve"] - 0.05 - off), z))
        _, pe = rect_outline(ax, z, 0.075, 0.133, 1.235, 1.30, 0.0008)
        st = np.maximum(st, pe * fr * 0.8)
        band = (z < spec.get("hem", 0.93) + 0.045).astype(np.float32) * (ax < 0.24)
        cuff = (ax > spec["sleeve"] - 0.05).astype(np.float32)
        return [(col, None), (shade(col, 1.12), np.maximum(yoke_f, yoke_b) * 0.6), (shade(col, 0.9), np.maximum(band, cuff) * 0.5),
                (shade(col, 0.86), pocket * 0.5), (shade(col, 1.08), flap_p), (thread, st * 0.85)], True
    if look == "jeans":
        thread = (0.70, 0.48, 0.20)
        st = stitch(y - 0.004, z) * (ax > 0.11) * (z < 0.97)
        st = np.maximum(st, stitch(z - 0.985, x) * (ax < 0.20))
        arc = fr * line(np.hypot(ax - 0.165, z - 1.0) - 0.065, 0.0009) * (z > 0.94) * (ax > 0.10)
        bp, bpe = rect_outline(ax, z, 0.045, 0.125, 0.84, 0.94, 0.0008)
        return [(col, None), (shade(col, 0.85), bp * (y > 0.03) * 0.4), (thread, np.maximum(np.maximum(st, arc), bpe * (y > 0.03)) * 0.85)], True
    if look == "print_shirt":
        placket = box2(x, -0.014, 0.014) * fr * (z > 0.94) * (z < 1.46)
        pe = (line(x - 0.014, 0.001) + line(x + 0.014, 0.001)) * fr * (z > 0.94) * (z < 1.46)
        nr = np.hypot(x, y + 0.025)
        collar = (z > 1.41) * sm(0.124, 0.116, nr)
        hem = (z < spec.get("hem", 0.93) + 0.012).astype(np.float32) + (ax > spec["sleeve"] - 0.014)
        return [(col, None), (shade(col, 0.80), np.clip(pe + collar * 0.25 + hem * 0.35, 0, 1))], True
    if look == "chino_shorts":
        crease = line(ax - 0.094, 0.0011) * fr
        seam_o = line(y - 0.004, 0.0012) * (ax > 0.11)
        band = box2(z, 0.958, 1.10)
        slant = fr * line((ax - 0.13) - (z - 0.90) * 0.55, 0.0012) * box2(z, 0.89, 0.985)
        hem = (z < spec.get("z0", 0.48) + 0.03).astype(np.float32)
        return [(col, None), (shade(col, 0.85), np.maximum(band, hem) * 0.55), (shade(col, 1.25), crease * 0.5),
                (shade(col, 0.65), np.maximum(seam_o, slant))], True
    return [(col, None)], True


def look_post(look, c, p, spec):
    """Small hard parts painted over the weathered cloth: buttons, zips, rivets."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    fr = front_of(p)
    if look == "guard_shirt":
        c = buttons(c, p, (0.105, -0.105), (1.465,), r=0.0045, col=(0.62, 0.52, 0.22), front=False)
        c = buttons(c, p, (0.0925, -0.0925), (1.297,), r=0.0045, col=(0.80, 0.80, 0.78))
        # The silver badge over the left pocket (a plain shield).
        u, w = z - 1.345, x - 0.092
        half = np.where(u > -0.004, 0.012, 0.012 * np.clip((u + 0.020) / 0.016, 0.0, 1.0))
        badge = box2(u, -0.020, 0.012) * sm(0.0005, -0.0005, np.abs(w) - half) * fr
        c = town.mix(c, (0.70, 0.70, 0.68), badge)
        c = town.mix(c, (0.42, 0.42, 0.40), badge * line(np.abs(w) - (half - 0.0025), 0.0007))
    elif look == "track_top":
        teeth = box2(x, -0.0028, 0.0028) * fr * (z < 1.50) * (((z * 650.0) % 1.0) < 0.55)
        c = town.mix(c, (0.62, 0.63, 0.65), teeth * 0.85)
        pull = box2(x - 0.004, -0.004, 0.004) * box2(z, 1.405, 1.44) * fr
        c = town.mix(c, (0.70, 0.71, 0.73), pull)
    elif look == "denim_jacket":
        zs = [1.0 + 0.075 * k for k in range(5)]
        c = buttons(c, p, (0.066,), zs, r=0.0058, col=(0.52, 0.36, 0.20))
        c = buttons(c, p, (0.104, -0.104), (1.305,), r=0.0052, col=(0.52, 0.36, 0.20))
        c = buttons(c, p, (0.200, -0.200), (spec.get("hem", 0.93) + 0.022,), r=0.0052, col=(0.52, 0.36, 0.20))
    elif look == "jeans":
        c = buttons(c, p, (0.0,), (0.985,), r=0.0062, col=(0.55, 0.40, 0.22))
        rv = np.zeros(len(p), np.float32)
        for sx in (0.10, -0.10):
            rv = np.maximum(rv, sm(0.0026, 0.0016, np.hypot(x - sx, z - 0.945)) * fr)
        c = town.mix(c, (0.62, 0.48, 0.28), rv)
    elif look == "print_shirt":
        c = buttons(c, p, (0.0,), [1.00 + 0.075 * k for k in range(6)], r=0.0048, col=(0.86, 0.84, 0.78))
    elif look == "hivis_shirt":
        c = buttons(c, p, (0.0,), (1.33, 1.40), r=0.0045, col=(0.10, 0.10, 0.11))
    elif look == "suit_jacket":
        c = buttons(c, p, (-0.066,), (1.02, 1.095), r=0.0075, col=(0.06, 0.06, 0.07))
    return c


def fresh_blood(c, p, v, salt, amt):
    """Fresh wet blood over the dried: smears and drips on the front and the sleeves, spatter, the knees."""
    seed = int(v["seed"]) + salt + 913
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    reach = 0.45 + 0.55 * sm(0.03, -0.06, y)
    reach = np.maximum(reach, sm(0.42, 0.62, ax) * 0.9)
    reach = np.maximum(reach, sm(0.66, 0.50, z) * sm(0.36, 0.48, z) * 0.85)
    smear = sm(0.640, 0.700, town.fbm(p, 4.2, seed, octaves=4)) * reach
    streak = sm(0.60, 0.72, town.vnoise(p * np.array((1.0, 1.0, 0.07), np.float32), 120.0, seed + 3))
    drip = streak * sm(0.53, 0.63, town.fbm(p + np.array((0, 0, 0.05), np.float32), 4.2, seed, octaves=4)) * reach
    clus = sm(0.52, 0.64, town.fbm(p, 2.6, seed + 5, octaves=3)) * reach
    dots = sm(0.80, 0.86, town.vnoise(p, 75.0, seed + 7)) * clus
    mist = sm(0.86, 0.90, town.vnoise(p, 190.0, seed + 9)) * clus
    wet = np.clip(smear * 0.92 + drip * 0.80 + dots * 0.95 + mist * 0.7, 0.0, 1.0) * float(amt)
    tone = (0.78 + 0.40 * town.vnoise(p, 28.0, seed + 11))[:, None]
    red = np.array((0.36, 0.022, 0.020), np.float32)[None, :] * tone
    c = c + (red - c) * wet[:, None]
    core = sm(0.70, 0.74, town.fbm(p, 4.2, seed, octaves=4)) * reach * float(amt)
    return c + (np.array((0.17, 0.008, 0.008), np.float32) - c) * (core * 0.6)[:, None]


def build_modular_hairs():
    os.makedirs(HAIR_OUT, exist_ok=True)
    os.makedirs(WORK_CUST, exist_ok=True)
    for idx, st in enumerate(hair_kit.STYLES):
        bh.reset()
        arm, body = town.load(["walk_hurt"])
        body.shape_key_clear()
        # Neutral light base color so Godot can tint albedo_color cleanly to any of the 8 hair colors!
        mat = hair_kit.make_hair_material(
            "ModHair_" + st, "mod_" + st, (0.76, 0.76, 0.76), WORK_CUST,
            seed=900 + idx * 13, grey_mix=0.0, zombie_grime=0.0
        )
        h_ob = hair_kit.build_hair(st, body, arm, mat, uv_name=body.data.uv_layers[0].name, seed=900 + idx * 13)
        bpy.data.objects.remove(body)
        h_ob.name = h_ob.data.name = "CustomHair"
        h_ob.parent = arm
        h_ob.modifiers.new("Armature", "ARMATURE").object = arm
        town.validate_mesh(arm, h_ob, "hair_" + st)
        town.export(arm, os.path.join(HAIR_OUT, f"hair_{st}.glb"), False)


def build_modular_outfits(only=()):
    os.makedirs(OUTFIT_OUT, exist_ok=True)
    town.WORK = os.path.join(WORK_CUST, "outfits")
    os.makedirs(town.WORK, exist_ok=True)
    orig_paint_skin = town.paint_skin
    orig_paint_cloth = town.paint_cloth
    current = {}

    # Clean survivor cloth painter: strips heavy dirt/mud so multiplayer outfits look crisp and wearable!
    def clean_cloth(p, spec, v, salt):
        o = current.get("o", {})
        if "look" in spec or o.get("keep_blood"):
            return store_cloth(p, spec, v, salt, o)
        s2 = copy.deepcopy(spec)
        s2["blood"] = 0.0
        col = orig_paint_cloth(p, s2, v, salt)
        return col

    # 0.89: the store outfits' painter (look layouts, the hard parts, kept and fresh blood).
    def store_cloth(p, spec, v, salt, o):
        s2 = copy.deepcopy(spec)
        if not o.get("keep_blood"):
            s2["blood"] = 0.0
        look = s2.get("look")
        if look:
            layers, keep_pattern = look_layers(look, p, s2)
            col = layered(orig_paint_cloth, p, s2, v, salt, layers, keep_pattern)
            col = look_post(look, col, p, s2)
        else:
            col = orig_paint_cloth(p, s2, v, salt)
        if o.get("keep_blood") and float(s2.get("blood", 0.0)) > 0.0:
            col = fresh_blood(col, p, v, salt, float(o.get("fresh", 0.8)) * min(1.0, float(s2["blood"]) / 0.6))
        return col

    for o in OUTFITS:
        if only and o["key"] not in only:
            continue
        current["o"] = o
        town.WORK = os.path.join(WORK_STORE, "outfits") if o["key"] in STORE_KEYS else os.path.join(WORK_CUST, "outfits")
        os.makedirs(town.WORK, exist_ok=True)
        spec = copy.deepcopy(o)
        spec.update(name="outfit_" + o["key"], sex="m", shapes={"muscle": 0.25}, tone=(1.0, 1.0, 1.0),
                    hair="bald", hair_col=(0.03, 0.03, 0.03), clean_hair=True)
        bh.reset()
        arm, body = town.load(["walk_hurt"])
        town.shape_body(body, spec)
        spec["wounds"] = []
        town.paint_skin = lambda p, base, v: base
        town.paint_cloth = clean_cloth
        body = town.dress(arm, body, spec)
        town.bake(body, spec)
        town.validate_mesh(arm, body, spec["name"])
        town.export(arm, os.path.join(OUTFIT_OUT, f"outfit_{o['key']}.glb"), False)

    town.paint_skin = orig_paint_skin
    town.paint_cloth = orig_paint_cloth


def _hair_on(arm, style="textured_crop", col=(0.030, 0.024, 0.020)):
    """A modular hairstyle on a preview rig, its albedo set dark (the game tints it)."""
    import build_gear as bg
    obs = bg.gk._import(os.path.join(HAIR_OUT, "hair_%s.glb" % style))
    for o in obs:
        if o.type == "MESH":
            o.parent = arm
            o.matrix_parent_inverse.identity()
            o.matrix_basis.identity()
            for mod in o.modifiers:
                if mod.type == "ARMATURE":
                    mod.object = arm
            for m in o.data.materials:
                nt = m.node_tree if m else None
                bsdf = nt.nodes.get("Principled BSDF") if nt else None
                if bsdf is not None:
                    for lk in list(bsdf.inputs["Base Color"].links):
                        nt.links.remove(lk)
                    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        else:
            bpy.data.objects.remove(o)


def preview_outfits(keys, out_dir=WORK_STORE):
    """Each outfit idle, front and three-quarter (full length), and an upper-body close-up, on sheets of four."""
    import build_gear as bg
    from mathutils import Vector
    tdir = os.path.join(out_dir, "tiles")
    os.makedirs(tdir, exist_ok=True)
    keys = [k for k in keys if os.path.exists(os.path.join(OUTFIT_OUT, "outfit_%s.glb" % k))]
    for g in range(0, len(keys), 4):
        group = keys[g:g + 4]
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bg.load_clips()
        rigs = []
        for k, key in enumerate(group):
            arm, _ = bg.load_survivor("outfit_" + key, x_off=k * 4.0)
            _hair_on(arm)
            bh.set_action(arm, bpy.data.actions["idle"])
            rigs.append((key, arm))
        bpy.context.scene.frame_set(12)
        cam = bg.studio((360, 640))
        tiles, close = [], []
        for key, arm in rigs:
            c = Vector((arm.location.x, 0.0, 0.0))
            look = c + Vector((0.0, 0.0, 0.93))
            for kind, eye in (("front", look + Vector((0.0, -3.4, 0.25))), ("q", look + Vector((-2.2, -2.6, 0.30))),
                              ("back", look + Vector((1.9, 2.8, 0.30)))):
                pth = os.path.join(tdir, "outfit_%s_%s.png" % (key, kind))
                bg.shoot(cam, pth, eye, look, 50)
                tiles.append((pth, kind))
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 480, 480
        for key, arm in rigs:
            c = Vector((arm.location.x, 0.0, 0.0))
            look = c + Vector((0.0, 0.0, 1.25))
            for kind, eye in (("cf", look + Vector((0.0, -1.35, 0.10))), ("cq", look + Vector((-0.95, -1.0, 0.12)))):
                pth = os.path.join(tdir, "outfit_%s_%s.png" % (key, kind))
                bg.shoot(cam, pth, eye, look, 50)
                close.append((pth, kind))
        n = g // 4 + 1
        bg.sheet(tiles, 6, os.path.join(out_dir, "outfits_%d.png" % n))
        bg.sheet(close, 4, os.path.join(out_dir, "outfits_%d_close.png" % n))


def main():
    a = bh.args()
    only = []
    for x in a:
        if x.startswith("only="):
            only += [k for k in x[5:].split(",") if k]
    flags = [x for x in a if not x.startswith("only=")]
    do_hair = "hair" in flags or (not flags and not only)
    do_outfits = "outfits" in flags or not flags
    if do_hair:
        build_modular_hairs()
    if do_outfits:
        build_modular_outfits(only)
    if "preview" in flags:
        preview_outfits(only or STORE_KEYS)


if __name__ == "__main__":
    main()
