"""Table of a perf sweep log (tests/coop_perf_sweep.gd INTERIOR_SWEEP_ROW lines), optionally against a second one.

    python -I tools/sweep_table.py <log> [<before log>] [--md]

Columns: fps (median), 1% low, worst ms, draws, objects, render ms, physics-script ms, process ms, physics engine ms.
With a before log each cell reads "before -> after".
"""
import json
import sys

COLS = [("fps", "fps"), ("low1", "1% low"), ("worst_ms", "worst ms"), ("draws", "draws"), ("objects", "objects"),
        ("a_render_ms", "render"), ("a_phys_scripts_ms", "phys scripts"), ("a_process_ms", "process"),
        ("a_phys_engine_ms", "phys engine")]


def rows(path):
    out = {}
    for line in open(path, encoding="utf-8", errors="replace"):
        if "INTERIOR_SWEEP_ROW " in line:
            r = json.loads(line.split("INTERIOR_SWEEP_ROW ", 1)[1])
            out[r["place"]] = r
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    md = "--md" in sys.argv
    after = rows(args[0])
    before = rows(args[1]) if len(args) > 1 else {}
    head = ["place"] + [c[1] for c in COLS]
    if md:
        print("| " + " | ".join(head) + " |")
        print("|" + "---|" * len(head))
    else:
        print("%-20s" % "place" + "".join("%17s" % h for h in head[1:]))
    for place, r in after.items():
        cells = []
        for key, _ in COLS:
            a = r.get(key, "")
            b = before.get(place, {}).get(key, None)
            cells.append("%s -> %s" % (b, a) if b is not None else str(a))
        if md:
            print("| " + " | ".join([place] + cells) + " |")
        else:
            print("%-20s" % place[:20] + "".join("%17s" % c for c in cells))


if __name__ == "__main__":
    main()
