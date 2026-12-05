"""0.94: writes game/assets/progress/progress.json, the rewards' one source of truth, read by the game (names, goals,
progress bars) and by the accounts server (what each event pays, its caps, what unlocks, contracts, the level road).

    python -I tools/progress/build_progress.py

Names are plain on purpose (the owner's rule: no invented words): an achievement says what was done ("1,000
Infected"), a contract says what to do, a title is the name of the achievement that gave it. Every string is listed
in docs/v95/strings.md for the owner to rename.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "game", "assets", "progress", "progress.json")

# What each live event pays and how fast it can come (per minute of the game, plus a burst at once). The server
# refuses anything past `per_min * minutes + burst` for the game: farming can't outrun play.
EVENTS = {
    "kill":         {"coins": 1,  "xp": 8,   "stat": "kills",         "per_min": 90,  "burst": 60},
    "headshot":     {"coins": 1,  "xp": 4,   "stat": "headshots",     "per_min": 90,  "burst": 60},
    "special":      {"coins": 5,  "xp": 20,  "stat": "special",       "per_min": 30,  "burst": 15},
    "boss":         {"coins": 50, "xp": 200, "stat": "boss",          "per_min": 2,   "burst": 3},
    "pk":           {"coins": 10, "xp": 40,  "stat": "pk",            "per_min": 30,  "burst": 10},
    "pk_head":      {"coins": 5,  "xp": 10,  "stat": "pk_head",       "per_min": 30,  "burst": 10},
    "revive":       {"coins": 5,  "xp": 30,  "stat": "revives",       "per_min": 8,   "burst": 5},
    "heal":         {"coins": 2,  "xp": 10,  "stat": "heals",         "per_min": 8,   "burst": 5},
    "built":        {"coins": 0,  "xp": 1,   "stat": "built",         "per_min": 60,  "burst": 60},
    # A night pays 20 coins times its number in this game (night 1 20, night 5 100).
    "night":        {"coins": 20, "xp": 120, "stat": "nights",        "per_min": 0.5, "burst": 1, "scale": "run_count"},
    "chapter":      {"coins": 50, "xp": 150, "stat": "chapters",      "per_min": 0.5, "burst": 1},
    "round":        {"coins": 15, "xp": 40,  "stat": "rounds",        "per_min": 1,   "burst": 1},
    "grenade_kill": {"coins": 0,  "xp": 0,   "stat": "grenade_kills", "per_min": 90,  "burst": 60},
}
# Counted (stats, achievements, contracts) but paying nothing by themselves: which kind, which weapon, which chapter.
SPECIAL_KINDS = [  # key, plain name, first goal, second goal
    ("runner", "Runner", 1, 100), ("berserker", "Berserker", 1, 25), ("armored", "Armored", 1, 50),
    ("jumper", "Jumper", 1, 50), ("spitter", "Spitter", 1, 50), ("screamer", "Screamer", 1, 50),
    ("bloater", "Bloater", 1, 50), ("iron", "Iron Helmet", 1, 50), ("climber", "Climber", 1, 50),
    ("charger", "Charger", 1, 50), ("burrower", "Burrower", 1, 50), ("breaker", "Breaker", 1, 50),
    ("titan", "Titan", 1, 10), ("lucky", "Doctor Lucky", 1, 10), ("heavyarm", "Heavy-arm", 1, 5),
]
WEAPONS = [("pistol", "pistols"), ("smg", "submachine guns"), ("rifle", "rifles"), ("shotgun", "shotguns"),
           ("sniper", "sniper rifles")]
CHAPTERS = [("mart", "Store Road"), ("school", "PILCST"), ("outer", "Outer Street"), ("hospital", "the Hospital"),
            ("riproom", "the Rip Room")]
EXTRAS = ["sentry", "flood", "trap", "supply", "party", "contracts", "streak5"]
PREFIXED = {
    "k.": {"keys": [k[0] for k in SPECIAL_KINDS], "per_min": 90, "burst": 60},
    "w.": {"keys": [w[0] for w in WEAPONS] + ["grenade"], "per_min": 90, "burst": 60},
    "ch.": {"keys": [c[0] for c in CHAPTERS], "per_min": 0.5, "burst": 1},
    "chh.": {"keys": [c[0] for c in CHAPTERS], "per_min": 0.5, "burst": 1},
    "x.": {"keys": ["sentry", "flood", "trap", "supply", "streak5"], "per_min": 20, "burst": 20},
}
END = {"win": {"coins": 75, "xp": 250}, "first_win": {"coins": 75, "xp": 0}, "minute_xp": 12, "base_xp": 60,
       "min_seconds": 45, "party_share": 0.10, "accolade": {"coins": 25, "xp": 50}, "level_coins": 100}
ACCOLADES = {"mvp": "MVP", "kills": "Most kills", "heads": "Most headshots", "revives": "Most revives",
             "built": "Most built", "damage": "Most damage", "streak": "Longest streak"}
TIER_COINS = {"bronze": 25, "silver": 75, "gold": 200, "platinum": 500}

ACH = []


def num(n):
    return "{:,}".format(n)


def add(aid, name, desc, stat, goal, tier, group):
    ACH.append({"id": aid, "name": name, "desc": desc, "stat": stat, "goal": goal, "tier": tier,
                "coins": TIER_COINS[tier], "group": group, "title": tier in ("gold", "platinum")})


def ladder(prefix, stat, steps, name_fn, desc_fn, group):
    tiers = ["bronze", "bronze", "silver", "silver", "gold", "gold", "platinum", "platinum"]
    if len(steps) <= 3:
        tiers = ["bronze", "silver", "gold"]
    elif len(steps) <= 5:
        tiers = ["bronze", "silver", "silver", "gold", "platinum"]
    elif len(steps) <= 7:
        tiers = ["bronze", "bronze", "silver", "silver", "gold", "gold", "platinum"]
    for i, g in enumerate(steps):
        add("%s_%d" % (prefix, g), name_fn(g), desc_fn(g), stat, g, tiers[i], group)


def build():
    # The infected.
    ladder("kills", "kills", [1, 50, 250, 1000, 2500, 5000, 10000, 25000],
           lambda g: "First Infected" if g == 1 else "%s Infected" % num(g),
           lambda g: "Kill an infected." if g == 1 else "Kill %s infected." % num(g), "Infected")
    ladder("heads", "headshots", [10, 100, 500, 2000, 5000], lambda g: "%s Headshots" % num(g),
           lambda g: "Kill %s infected with a shot to the head." % num(g), "Infected")
    ladder("nades", "grenade_kills", [10, 100, 500], lambda g: "%s Grenade Kills" % num(g),
           lambda g: "Kill %s infected with grenades." % num(g), "Infected")
    ladder("special", "special", [1, 25, 100, 500, 1500],
           lambda g: "First Special" if g == 1 else "%s Specials" % num(g),
           lambda g: "Kill a special infected." if g == 1 else "Kill %s special infected." % num(g), "Infected")
    for key, name, a, b in SPECIAL_KINDS:
        if key in ("heavyarm",):
            continue
        add("k_%s_%d" % (key, a), name, "Kill a %s." % name if key != "lucky" else "Kill Doctor Lucky.",
            "k." + key, a, "bronze", "Specials")
        add("k_%s_%d" % (key, b), ("Doctor Lucky %s Times" % num(b)) if key == "lucky" else "%s %ss" % (num(b), name),
            "Kill %s %s." % (num(b), name + ("s" if key not in ("lucky",) else "")) if key != "lucky"
            else "Kill Doctor Lucky %s times." % num(b), "k." + key, b, "silver" if b <= 25 else "gold", "Specials")
    add("k_heavyarm_1", "Heavy-arm", "Kill Heavy-arm.", "k.heavyarm", 1, "silver", "Specials")
    add("k_heavyarm_5", "Heavy-arm Five Times", "Kill Heavy-arm five times.", "k.heavyarm", 5, "gold", "Specials")
    ladder("boss", "boss", [1, 10, 50], lambda g: "First Boss" if g == 1 else "%s Bosses" % num(g),
           lambda g: "Kill a boss." if g == 1 else "Kill %s bosses." % num(g), "Specials")
    # Story Missions.
    for key, name in CHAPTERS:
        add("ch_%s" % key, "Cleared %s" % name, "Clear %s in Story Missions." % name, "ch." + key, 1,
            "gold" if key == "riproom" else "silver", "Story Missions")
        add("chh_%s" % key, "Cleared %s on Hard" % name, "Clear %s in Story Missions on Hard." % name, "chh." + key, 1,
            "platinum" if key == "riproom" else "gold", "Story Missions")
    ladder("chapters", "chapters", [10, 50], lambda g: "%s Chapters" % num(g),
           lambda g: "Clear %s chapters in Story Missions." % num(g), "Story Missions")
    # Survive the Night.
    for g, tier in [(1, "bronze"), (3, "bronze"), (5, "silver"), (7, "silver"), (10, "gold"), (15, "gold"),
                    (20, "platinum")]:
        add("night_%d" % g, "Night %d" % g, "Survive night %d in one game of Survive the Night." % g, "best.nights", g,
            tier, "Survive the Night")
    ladder("nights", "nights", [10, 50, 200], lambda g: "%s Nights" % num(g),
           lambda g: "Survive %s nights in Survive the Night." % num(g), "Survive the Night")
    ladder("built", "built", [25, 250, 1000, 5000], lambda g: "%s Built" % num(g),
           lambda g: "Build %s pieces." % num(g), "Survive the Night")
    for key, one, many, big in [("sentry", "Sentry Gun", "Sentry Guns", 25), ("flood", "Floodlight", "Floodlights", 25),
                                ("trap", "Spike Trap", "Spike Traps", 50)]:
        add("x_%s_1" % key, one, "Put up a %s." % one.lower(), "x." + key, 1, "bronze", "Survive the Night")
        add("x_%s_%d" % (key, big), "%s %s" % (num(big), many), "Put up %s %s." % (num(big), many.lower()),
            "x." + key, big, "silver", "Survive the Night")
    ladder("supply", "x.supply", [1, 25], lambda g: "Supply Drop" if g == 1 else "%s Supply Drops" % num(g),
           lambda g: "Open a supply drop." if g == 1 else "Open %s supply drops." % num(g), "Survive the Night")
    # PvP.
    ladder("pk", "pk", [1, 25, 100, 500, 2000], lambda g: "First Player Kill" if g == 1 else "%s Player Kills" % num(g),
           lambda g: "Kill a player in PvP." if g == 1 else "Kill %s players in PvP." % num(g), "PvP")
    ladder("pkhead", "pk_head", [10, 100, 500], lambda g: "%s PvP Headshots" % num(g),
           lambda g: "Kill %s players in PvP with a shot to the head." % num(g), "PvP")
    ladder("pvpwins", "pvp.wins", [1, 10, 50, 100], lambda g: "First PvP Win" if g == 1 else "%s PvP Wins" % num(g),
           lambda g: "Win a PvP match." if g == 1 else "Win %s PvP matches." % num(g), "PvP")
    ladder("rounds", "rounds", [10, 100], lambda g: "%s Rounds Won" % num(g),
           lambda g: "Win %s PvP rounds." % num(g), "PvP")
    ladder("streak", "x.streak5", [1, 25], lambda g: "Five in a Row" if g == 1 else "%s Times Five in a Row" % num(g),
           lambda g: "Kill five players in PvP without going down." if g == 1 else
           "Kill five players in PvP without going down, %s times." % num(g), "PvP")
    # The squad.
    ladder("revives", "revives", [1, 25, 100, 500], lambda g: "First Revive" if g == 1 else "%s Revives" % num(g),
           lambda g: "Revive a teammate." if g == 1 else "Revive %s teammates." % num(g), "Squad")
    ladder("heals", "heals", [10, 100, 500], lambda g: "%s Heals" % num(g),
           lambda g: "Heal teammates %s times." % num(g), "Squad")
    ladder("party", "x.party", [1, 25], lambda g: "With Friends" if g == 1 else "%s Games With Friends" % num(g),
           lambda g: "Play a game in a party." if g == 1 else "Play %s games in a party." % num(g), "Squad")
    # Games played.
    ladder("matches", "matches", [1, 10, 50, 100, 500], lambda g: "First Game" if g == 1 else "%s Games" % num(g),
           lambda g: "Finish a game." if g == 1 else "Finish %s games." % num(g), "Career")
    ladder("wins", "wins", [1, 25, 100], lambda g: "First Win" if g == 1 else "%s Wins" % num(g),
           lambda g: "Win a game." if g == 1 else "Win %s games." % num(g), "Career")
    for h, tier in [(1, "bronze"), (10, "silver"), (50, "gold"), (100, "platinum")]:
        add("hours_%d" % h, "%d Hour%s" % (h, "" if h == 1 else "s"), "Play for %d hour%s." % (h, "" if h == 1 else "s"),
            "time", h * 3600, tier, "Career")
    for mode, name in [("mission", "Story Missions"), ("survive", "Survive the Night"), ("pvp", "Survive the Night PvP")]:
        add("mode_%s" % mode, name, "Finish a game of %s." % name, mode + ".matches", 1, "bronze", "Career")
    for lv, tier in [(5, "bronze"), (10, "bronze"), (20, "silver"), (30, "silver"), (40, "silver"), (50, "gold"),
                     (60, "gold"), (70, "gold"), (80, "platinum"), (90, "platinum"), (100, "platinum")]:
        add("level_%d" % lv, "Level %d" % lv, "Reach level %d." % lv, "level", lv, tier, "Career")
    ladder("owned", "owned", [1, 10, 25, 50], lambda g: "First Purchase" if g == 1 else "%s Store Items" % num(g),
           lambda g: "Buy something in the Sleepy Store." if g == 1 else "Own %s items from the Sleepy Store." % num(g),
           "Career")
    ladder("contracts", "x.contracts", [1, 25, 100], lambda g: "First Contract" if g == 1 else "%s Contracts" % num(g),
           lambda g: "Finish a contract." if g == 1 else "Finish %s contracts." % num(g), "Career")
    # Weapons.
    for key, name in WEAPONS:
        add("w_%s_100" % key, "100 With %s" % name.title(), "Kill 100 infected with %s." % name, "w." + key, 100,
            "bronze", "Weapons")
        add("w_%s_1000" % key, "1,000 With %s" % name.title(), "Kill 1,000 infected with %s." % name, "w." + key, 1000,
            "silver", "Weapons")
        add("w_%s_5000" % key, "5,000 With %s" % name.title(), "Kill 5,000 infected with %s." % name, "w." + key, 5000,
            "gold", "Weapons")


# Contracts: three a day and three a week from these, the same for nobody else (seeded by the account and the day).
DAILY = [
    ("d_kill", "Kill 150 infected.", "kill", 150, 100), ("d_head", "Get 40 headshot kills.", "headshot", 40, 120),
    ("d_special", "Kill 10 special infected.", "special", 10, 120), ("d_revive", "Revive 3 teammates.", "revive", 3, 100),
    ("d_night", "Survive 3 nights in Survive the Night.", "night", 3, 150),
    ("d_chapter", "Clear a chapter in Story Missions.", "chapter", 1, 150),
    ("d_pk", "Kill 10 players in PvP.", "pk", 10, 150), ("d_round", "Win 3 PvP rounds.", "round", 3, 120),
    ("d_built", "Build 60 pieces.", "built", 60, 100), ("d_heal", "Heal teammates 5 times.", "heal", 5, 100),
    ("d_nade", "Kill 15 infected with grenades.", "grenade_kill", 15, 120),
    ("d_shotgun", "Kill 60 infected with shotguns.", "w.shotgun", 60, 120),
    ("d_rifle", "Kill 80 infected with rifles.", "w.rifle", 80, 100),
    ("d_smg", "Kill 80 infected with submachine guns.", "w.smg", 80, 120),
    ("d_pistol", "Kill 40 infected with pistols.", "w.pistol", 40, 130),
    ("d_sniper", "Kill 30 infected with sniper rifles.", "w.sniper", 30, 130),
    ("d_win", "Win a game.", "win", 1, 150),
]
WEEKLY = [
    ("w_kill", "Kill 1,500 infected.", "kill", 1500, 600), ("w_head", "Get 300 headshot kills.", "headshot", 300, 600),
    ("w_special", "Kill 75 special infected.", "special", 75, 700),
    ("w_night", "Survive 15 nights in Survive the Night.", "night", 15, 800),
    ("w_chapter", "Clear 8 chapters in Story Missions.", "chapter", 8, 800),
    ("w_pk", "Kill 60 players in PvP.", "pk", 60, 800), ("w_revive", "Revive 20 teammates.", "revive", 20, 600),
    ("w_boss", "Kill 3 bosses.", "boss", 3, 900), ("w_built", "Build 500 pieces.", "built", 500, 500),
    ("w_win", "Win 5 games.", "win", 5, 1000),
]

# The level road: what each level gives beyond its coins (END.level_coins): an item from the Sleepy Store at these.
ROAD = {5: "frame.bone", 8: "head.cos_cap_red", 10: "banner.mart", 12: "hair_color.8", 15: "frame.sodium",
        18: "face.cos_glasses", 20: "banner.school", 22: "head.cos_hardhat_white", 25: "frame.cyan",
        28: "outfit.tracksuit", 30: "banner.hospital", 33: "face.cos_bandana_black", 35: "outfit.security",
        38: "head.cos_headlamp", 40: "frame.blood", 45: "outfit.urban_camo", 50: "banner.riproom",
        55: "head.helmet_tactical", 60: "outfit.black_tactical", 65: "face.cos_balaclava", 70: "head.helmet_riot",
        75: "frame.gold", 80: "outfit.tactical_blood", 85: "outfit.raincoat_blood", 90: "outfit.doctor_blood",
        100: "outfit.barong_blood"}

BOARDS = [("kills", "Infected kills", "kills"), ("headshots", "Headshots", "headshots"), ("pk", "Player kills", "pk"),
          ("nights", "Best night", "best.nights"), ("wins", "Wins", "wins"), ("level", "Level", "level")]


def main():
    build()
    ids = [a["id"] for a in ACH]
    assert len(ids) == len(set(ids)), "duplicate achievement ids"
    catalog = json.load(open(os.path.join(ROOT, "game", "assets", "store", "catalog.json"), encoding="utf-8"))
    have = {i["id"] for i in catalog["items"]}
    for lv, item in ROAD.items():
        assert item in have, "road item %s missing from the catalog" % item
    data = {
        "_doc": "0.94 rewards (tools/progress/build_progress.py writes this; edit there). Read by the game and the "
                "accounts server.",
        "version": 1,
        "events": EVENTS,
        "prefixed": PREFIXED,
        "end": END,
        "accolades": ACCOLADES,
        "achievements": ACH,
        "daily": [{"id": c[0], "text": c[1], "key": c[2], "goal": c[3], "coins": c[4]} for c in DAILY],
        "weekly": [{"id": c[0], "text": c[1], "key": c[2], "goal": c[3], "coins": c[4]} for c in WEEKLY],
        "contracts_a_period": 3,
        "rerolls_a_day": 1,
        "road": {str(k): v for k, v in sorted(ROAD.items())},
        "boards": [{"id": b[0], "name": b[1], "stat": b[2]} for b in BOARDS],
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    print("progress.json: %d achievements, %d daily, %d weekly contracts, %d road items" %
          (len(ACH), len(DAILY), len(WEEKLY), len(ROAD)))


if __name__ == "__main__":
    main()
