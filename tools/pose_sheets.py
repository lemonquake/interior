"""Contact sheets of tests/squad_holds_views.gd renders: one sheet per weapon (its poses in order), or one per pose.

    python -I tools/pose_sheets.py <dir> [--by=weapon|pose] [--width=300] [--cols=7] [--only=ar15,glock17]

Writes <dir>/sheets/<weapon>.jpg (or <pose>.jpg) with each tile labelled.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

POSES = ["ready", "aim", "aim_side", "point", "recoil", "walk", "run", "kneel", "kneel_side", "squat", "reload", "cycle", "hit", "slung"]


def main():
    folder = sys.argv[1]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[2:] if a.startswith("--"))
    by = opts.get("by", "weapon")
    w = int(opts.get("width", 300))
    cols = int(opts.get("cols", 7))
    only = [x for x in opts.get("only", "").split(",") if x]
    files = sorted(glob.glob(os.path.join(folder, "*.jpg")))
    groups = {}
    for f in files:
        stem = os.path.basename(f)[:-4]
        pose = next((p for p in sorted(POSES, key=len, reverse=True) if stem.endswith("_" + p)), None)
        if pose is None:
            continue
        weapon = stem[: -len(pose) - 1]
        key, sub = (weapon, pose) if by == "weapon" else (pose, weapon)
        if only and weapon not in only:
            continue
        groups.setdefault(key, []).append((sub, f))
    out_dir = os.path.join(folder, "sheets")
    os.makedirs(out_dir, exist_ok=True)
    for key, items in groups.items():
        if by == "weapon":
            items.sort(key=lambda t: POSES.index(t[0]))
        first = Image.open(items[0][1])
        h = int(w * first.height / first.width)
        c = min(cols, len(items))
        rows = (len(items) + c - 1) // c
        sheet = Image.new("RGB", (w * c, h * rows), (30, 30, 30))
        for i, (sub, f) in enumerate(items):
            im = Image.open(f).resize((w, h))
            d = ImageDraw.Draw(im)
            d.rectangle((0, 0, 8 + 7 * len(sub), 16), fill=(0, 0, 0))
            d.text((4, 2), sub, fill=(255, 230, 90))
            sheet.paste(im, ((i % c) * w, (i // c) * h))
        path = os.path.join(out_dir, key + ".jpg")
        sheet.save(path, quality=85)
        print(path, len(items))


if __name__ == "__main__":
    main()
