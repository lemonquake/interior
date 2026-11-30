from pathlib import Path
import re
from collections import Counter

ROOT = Path.cwd()
SCRIPTS = ROOT / "game/scripts"

def read(file):
    return (SCRIPTS / file).read_text(encoding="utf-8")

def block(text, start, left="{", right="}"):
    start = text.index(left, start)
    level = 0
    quoted = False
    previous = ""
    for i in range(start, len(text)):
        ch = text[i]
        if ch == '"' and previous != "\\":
            quoted = not quoted
        if not quoted:
            level += (ch == left) - (ch == right)
            if level == 0:
                return text[start + 1:i], i + 1
        previous = ch
    raise ValueError("Unclosed block")

def table(file, name):
    text = re.sub(r"(?m)\s*#.*$", "", read(file))
    body, _ = block(text, text.index(f"const {name} :="))
    i = 0
    result = {}
    while match := re.search(r'"(\w+)"\s*:\s*\{', body[i:]):
        props, end = block(body, i + match.end() - 1)
        result[match[1]] = props
        i = end
    return result

def simple(body, key, fallback=None):
    match = re.search(r'"' + key + r'"\s*:\s*("[^"]*"|true|false|-?(?:\d+(?:\.\d*)?|\.\d+)|[A-Z][A-Z_0-9]*)', body)
    if not match:
        return fallback
    val = match[1]
    if val.startswith('"'):
        return val[1:-1]
    if val in ("true", "false"):
        return val == "true"
    return float(val) if re.fullmatch(r"-?[.\d]+", val) else val

def values(body, keys):
    result = {}
    for key in keys:
        val = simple(body, key)
        if val is not None:
            result[key] = val
    return result

gun_code = read("gun.gd")
literal = lambda name: float(re.search(rf"(?m)^const {name} := ([.\d]+)", gun_code)[1])
profiles = table("gun.gd", "PROFILES")
WEAPONS = {}
for id, row in table("arsenal.gd", "WEAPONS").items():
    stats, _ = block(row, row.index('"stats"'))
    slot = simple(row, "class")
    keys = "mag interval round damage pellets burst automatic cycle scope_min scope_max".split()
    profile = values(profiles[slot], keys) | values(stats, keys)
    profile = {k: literal(v) if isinstance(v, str) and re.fullmatch(r"[A-Z][A-Z_0-9]*", v) else v for k, v in profile.items()}
    profile.update(id=id, name=simple(row, "name"), slot=slot, rarity=int(simple(row, "rarity")))
    if slot == "sniper":
        profile.setdefault("scope_min", literal("SCOPE_MIN"))
        profile.setdefault("scope_max", literal("SCOPE_MAX"))
    WEAPONS[id] = profile

GEAR = {}
for id, row in table("inventory/items.gd", "GEAR").items():
    detail = values(row, ["slot", "name", "armor"])
    detail["base"] = values(block(row, row.index('"base"'))[0], ["move", "reload", "handling", "recoil"]) if '"base"' in row else {}
    GEAR[id] = detail

ATT = {id: simple(row, "name") for id, row in table("inventory/items.gd", "ATTACHMENTS").items()}
SOLO = {}
for id, row in table("zombie.gd", "KINDS").items():
    ranges = {k: [float(v) for v in re.search(rf'"{k}"\s*:\s*\[([^\]]+)\]', row)[1].split(",")] for k in ["walk", "chase"]}
    SOLO[id] = values(row, ["label", "health"]) | ranges

mission = read("coop/mission.gd")
infected, _ = block(re.sub(r"(?m)\s*#.*$", "", mission), mission.index("const INFECTED :="), "[", "]")
INFECTED = re.findall(r'"([^"]+)"', infected)
assert len(INFECTED) == 93
assert len(SOLO) == 13 and len(WEAPONS) == 54 and len(GEAR) == 22 and len(ATT) == 13
if __name__ == "__main__":
    print(Counter(w["slot"] for w in WEAPONS.values()))
    for w in WEAPONS.values():
        print(w["id"], w["name"], w["mag"], w["damage"], w["interval"], w.get("scope_min", ""), w.get("scope_max", ""))
