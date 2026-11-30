"""Draw a plan cut written by game/tests/plan_section.gd.

    python -I tools/plan_section.py <plan.json> <out.png> [--px=20] [--only=Bound,Siege] [--labels=all|bounds]

Green: floor a body reaches from the start spot. White: drawn solid surfaces crossed at the cut height. Green: soft
drawn surfaces (cloth, leaves, wire). Cyan outlines: bounds (names with Bound, Siege, Home exterior, BalconyBounds,
seals); yellow: other boxes; magenta dots: what stops a body (any shape) at the cut height. Grid every metre, labelled
every 5 m (street-local).
"""
import json
import sys

from PIL import Image, ImageDraw, ImageFont


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    data = json.load(open(args[0], encoding="utf-8"))
    px = float(opts.get("px", 20))
    x0, z0, x1, z1 = data["region"]
    w, h = int((x1 - x0) * px) + 1, int((z1 - z0) * px) + 1
    img = Image.new("RGB", (w, h), (28, 22, 30))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("arial.ttf", 11)
        big = ImageFont.truetype("arialbd.ttf", 12)
    except OSError:
        font = big = ImageFont.load_default()

    def at(x: float, z: float) -> tuple:
        # North (+z) up.
        return ((x - x0) * px, (z1 - z) * px)

    cell = float(data.get("reach_step", .5))
    for x, z in data["reach"]:
        a = at(x - cell / 2, z + cell / 2)
        b = at(x + cell / 2, z - cell / 2)
        d.rectangle([a, b], fill=(20, 62, 34))
    for gx in range(int(x0), int(x1) + 1):
        col = (70, 55, 60) if gx % 5 else (120, 80, 90)
        d.line([at(gx, z0), at(gx, z1)], fill=col, width=1)
        if gx % 5 == 0:
            d.text((at(gx, z1)[0] + 2, 2), str(gx), fill=(200, 150, 160), font=font)
    for gz in range(int(z0), int(z1) + 1):
        col = (70, 55, 60) if gz % 5 else (120, 80, 90)
        d.line([at(x0, gz), at(x1, gz)], fill=col, width=1)
        if gz % 5 == 0:
            d.text((2, at(x0, gz)[1] + 1), str(gz), fill=(200, 150, 160), font=font)
    r = max(1.0, px * .05)
    for x, z in data["cuts"]["soft"]:
        p = at(x, z)
        d.rectangle([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=(60, 150, 70))
    for x, z in data["cuts"]["solid"]:
        p = at(x, z)
        d.rectangle([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=(235, 235, 225))
    only = [s for s in opts.get("only", "").split(",") if s]
    bound_words = ["Bound", "Siege", "Home exterior", "BalconyBounds", "eal", "Fence wall", "Lot gate"]
    labels = opts.get("labels", "bounds")
    for b in data["boxes"]:
        path = b["path"]
        if only and not any(s in path for s in only):
            continue
        is_bound = any(s in path for s in bound_words[:5])
        col = (60, 200, 255) if is_bound else (240, 200, 40)
        pts = [at(x, z) for x, z in b["corners"]]
        d.line(pts + [pts[0]], fill=col, width=2 if is_bound else 1)
        if is_bound or labels == "all":
            cx = sum(p[0] for p in pts) / 4
            cy = sum(p[1] for p in pts) / 4
            name = path.split("/")[-1]
            d.text((cx - len(name) * 3, cy - 6), name, fill=col, font=big if is_bound else font)
    rr = max(1.0, px * .04)
    for x, z in data["cuts"]["phys"]:
        p = at(x, z)
        d.ellipse([p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr], fill=(255, 60, 220))
    sx, sz = data["start"]
    p = at(sx, sz)
    d.ellipse([p[0] - 6, p[1] - 6, p[0] + 6, p[1] + 6], outline=(255, 80, 80), width=3)
    img.save(args[1])
    print("PLAN_PNG", args[1], img.size)


if __name__ == "__main__":
    main()
