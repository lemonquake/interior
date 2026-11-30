class_name InteriorItems
extends RefCounted
## 0.78: what can be carried. The owner asked for an inventory "a replica of ... Diablo and Torchlight 2": five gear
## slots (head, body, shoulder, lower body, feet) shown on the character, a bag of 32, and the weapons' attachments.
##
## An item in the bag or worn is a small dictionary (it goes into the save file and over the network as is):
##   {"u": unique number, "id": GEAR or ATTACHMENTS key, "r": rarity 0-3, "m": {stat: value}}
## Gear has armour and, from Uncommon up, rolled stats (`roll`: the same seed always gives the same item, so a drop
## on the host and the item in a player's bag agree). Attachments have no roll: their effects are fixed by kind.
##
## What the stats do (all on the wearer's own game except armour, which the host reads from the team table):
##   armor     every point takes a share off what the infected do to you: reduction = armor / (armor + ARMOR_K)
##   move      % faster on foot
##   reload    % faster reloads (the timeline of the hands runs faster)
##   recoil    % less climb and kick on every weapon
##   handling  % faster onto the sights

const BAG_SIZE := 32
const SLOTS := ["head", "body", "shoulder", "lower", "feet"]
const SLOT_NAMES := {"head": "Head", "body": "Body", "shoulder": "Shoulder", "lower": "Lower body", "feet": "Feet"}
const ARMOR_K := 200.0

const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Legendary"]
const RARITY_COLORS := [Color(.82, .8, .74), Color(.55, .7, .95), Color(.98, .72, .3), Color(.93, .38, .24)]
## How much more armour each rarity carries, and how many rolled stats.
const RARITY_ARMOR := [1.0, 1.15, 1.3, 1.5]
const RARITY_ROLLS := [0, 1, 2, 3]

const STAT_NAMES := {"armor": "Armor", "move": "Move speed", "reload": "Reload speed", "recoil": "Recoil control",
	"handling": "Aim speed"}
## What a rolled stat can come out at, per rarity step above Common ([low, high] at Uncommon; +40% per step).
const ROLL_RANGE := {"armor": [2, 6], "move": [1, 3], "reload": [3, 7], "recoil": [3, 7], "handling": [3, 7]}

## slot, name, armour; `base` is what the piece itself always gives besides armour (a trade-off for the heavy ones).
const GEAR := {
	"cap_baseball": {"slot": "head", "name": "Baseball Cap", "armor": 3},
	"beanie": {"slot": "head", "name": "Knit Beanie", "armor": 3},
	"hardhat": {"slot": "head", "name": "Hard Hat", "armor": 8},
	"helmet_tactical": {"slot": "head", "name": "Tactical Helmet", "armor": 14},
	"helmet_riot": {"slot": "head", "name": "Riot Helmet", "armor": 16, "base": {"handling": -3}},
	"jacket_hooded": {"slot": "body", "name": "Hooded Jacket", "armor": 6},
	"jacket_leather": {"slot": "body", "name": "Leather Jacket", "armor": 10},
	"jacket_field": {"slot": "body", "name": "Field Jacket", "armor": 9, "base": {"reload": 3}},
	"vest_plate": {"slot": "body", "name": "Plate Carrier", "armor": 22, "base": {"move": -3, "reload": 4}},
	"armor_riot_chest": {"slot": "body", "name": "Riot Chest Guard", "armor": 24, "base": {"move": -4}},
	"pauldron_leather": {"slot": "shoulder", "name": "Leather Shoulder Guards", "armor": 5},
	"pauldron_riot": {"slot": "shoulder", "name": "Riot Shoulder Guards", "armor": 9, "base": {"handling": -2}},
	"pauldron_tactical": {"slot": "shoulder", "name": "Tactical Shoulder Armor", "armor": 8, "base": {"recoil": 3}},
	"pauldron_scrap": {"slot": "shoulder", "name": "Scrap Metal Shoulder Plates", "armor": 11, "base": {"move": -2}},
	"pants_cargo": {"slot": "lower", "name": "Cargo Pants", "armor": 5, "base": {"reload": 3}},
	"jeans_black": {"slot": "lower", "name": "Black Jeans", "armor": 4},
	"pants_tactical": {"slot": "lower", "name": "Tactical Pants", "armor": 8},
	"legguard_riot": {"slot": "lower", "name": "Riot Leg Guards", "armor": 13, "base": {"move": -3}},
	"boots_combat": {"slot": "feet", "name": "Combat Boots", "armor": 6},
	"boots_work": {"slot": "feet", "name": "Work Boots", "armor": 7},
	"sneakers_high": {"slot": "feet", "name": "High-Top Sneakers", "armor": 2, "base": {"move": 4}},
	"boots_rubber": {"slot": "feet", "name": "Rubber Boots", "armor": 4},
}
## Always worn, never in the bag (the owner: "the players will always wear a black Backpack").
const BACKPACK := "backpack"

## ---------------------------------------------------------------- attachments
## Where each sits on a weapon, in the order the weapons screen lists them.
const MOUNTS := ["optic", "muzzle", "under", "mag", "stock"]
const MOUNT_NAMES := {"optic": "Optic", "muzzle": "Muzzle", "under": "Underbarrel", "mag": "Magazine", "stock": "Stock"}
## name, mount, the weapon classes it fits, what it does to the weapon's figures (`mul`: multiplied, `add`: added; the
## keys are scripts/gun.gd PROFILES keys, "reload" is the reload's own time), and how it goes on (`insert`: the way
## it travels the last few centimetres onto its mount, in the weapon's frame: +y from above, -y from below, -z along
## the bore from the front, +z from behind; `spin`: turns as it goes, screwed on).
const ATTACHMENTS := {
	"red_dot": {"name": "Red Dot Sight", "mount": "optic", "classes": ["rifle", "shotgun"], "insert": Vector3(0, 1, 0),
		"mul": {"ads_pace": 1.18}, "add": {"ads_fov": -2.0}},
	"holo": {"name": "Holographic Sight", "mount": "optic", "classes": ["rifle", "shotgun"], "insert": Vector3(0, 1, 0),
		"mul": {"ads_pace": 1.1, "spread_ads": .85}, "add": {"ads_fov": -4.0}},
	"scope_4x": {"name": "4x Scope", "mount": "optic", "classes": ["rifle"], "insert": Vector3(0, 1, 0),
		"mul": {"ads_pace": .78, "spread_ads": .7}, "add": {"ads_fov": -8.0},
		# 0.82: the eye goes into the scope's own view, as on the sniper rifles (a fixed 4x with a chevron).
		"set": {"scope": true, "scope_min": 4.0, "scope_max": 4.0, "reticle": 1, "scope_radius": .44}},
	"suppressor": {"name": "Suppressor", "mount": "muzzle", "classes": ["pistol", "rifle", "sniper"], "insert": Vector3(0, 0, -1), "spin": true,
		"mul": {"volume": .32, "flash": .15, "flash_range": .3, "damage": .95, "velocity": 1.04}},
	"compensator": {"name": "Compensator", "mount": "muzzle", "classes": ["pistol", "rifle"], "insert": Vector3(0, 0, -1), "spin": true,
		"mul": {"climb_y": .75, "flip": .8, "flash": 1.25}},
	"muzzle_brake": {"name": "Muzzle Brake", "mount": "muzzle", "classes": ["rifle", "sniper"], "insert": Vector3(0, 0, -1), "spin": true,
		"mul": {"climb_x": .72, "punch": .82, "volume": 1.2}},
	"choke": {"name": "Choke", "mount": "muzzle", "classes": ["shotgun"], "insert": Vector3(0, 0, -1), "spin": true,
		"mul": {"pattern": .7, "knock": 1.08}},
	"grip_vertical": {"name": "Vertical Foregrip", "mount": "under", "classes": ["rifle", "shotgun"], "insert": Vector3(0, -1, 0),
		"mul": {"climb_x": .7, "spread_bloom": .85}},
	"grip_angled": {"name": "Angled Foregrip", "mount": "under", "classes": ["rifle", "shotgun", "sniper"], "insert": Vector3(0, -1, 0),
		"mul": {"ads_pace": 1.2, "climb_y": .9}},
	"mag_extended": {"name": "Extended Magazine", "mount": "mag", "classes": ["pistol", "rifle", "sniper"], "insert": Vector3(0, -1, 0),
		"mul": {"mag": 1.5, "reload": 1.12}},
	"mag_coupler": {"name": "Magazine Coupler", "mount": "mag", "classes": ["rifle"], "insert": Vector3(0, -1, 0),
		"mul": {"reload": .72, "ads_pace": .94}},
	"shell_carrier": {"name": "Shell Carrier", "mount": "mag", "classes": ["shotgun"], "insert": Vector3(-1, 0, 0),
		"mul": {"reload": .75}},
	"recoil_pad": {"name": "Recoil Pad", "mount": "stock", "classes": ["rifle", "shotgun", "sniper"], "insert": Vector3(0, 0, 1),
		"mul": {"climb_y": .85, "punch": .8, "kick": .8}},
}
## Weapons whose shape leaves no room for a mount (a fixed scope, a magazine on top, two barrels, a cylinder).
const NO_MOUNT := {
	"bastion_s17": ["optic"], "auger_a3": ["optic"], "talon_p90": ["mag", "optic"], "gausser_db": ["mag", "under", "muzzle", "optic"],
	# 0.82: their own reflex sights stand on the rail.
	"gtk44": ["optic"], "hornet_mp9": ["optic"],
	"magnum_vex": ["mag"], "glock17": [], "garrison_m1": ["mag"], "longreach_m40": [], "titan_b50": ["muzzle"],
	"eruption_ad15": ["mag"],
}

static func model_path(id: String) -> String:
	if GEAR.has(id) or id == BACKPACK:
		return "res://assets/characters/gear/gear_%s.glb" % id
	return "res://assets/models/attachments/%s.glb" % id

static func icon_path(id: String) -> String:
	return "res://assets/ui/items/%s.png" % id

static var _icons := {}
static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path := icon_path(id)
		_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[id]

static func is_gear(item: Dictionary) -> bool: return GEAR.has(str(item.get("id", "")))
static func is_attachment(item: Dictionary) -> bool: return ATTACHMENTS.has(str(item.get("id", "")))

static func name_of(item: Dictionary) -> String:
	var id := str(item.get("id", ""))
	if GEAR.has(id): return str(GEAR[id].name)
	if ATTACHMENTS.has(id): return str(ATTACHMENTS[id].name)
	return id

static func slot_of(item: Dictionary) -> String:
	var id := str(item.get("id", ""))
	if GEAR.has(id): return str(GEAR[id].slot)
	if ATTACHMENTS.has(id): return str(ATTACHMENTS[id].mount)
	return ""

static func rarity_color(item: Dictionary) -> Color:
	return RARITY_COLORS[clampi(int(item.get("r", 0)), 0, 3)]

## ---------------------------------------------------------------- making items

## A gear piece of rarity `r` rolled from `seed`: the same three always give the same item.
static func roll(id: String, r: int, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var spec: Dictionary = GEAR.get(id, {})
	var m := {}
	m["armor"] = roundi(float(spec.get("armor", 0)) * float(RARITY_ARMOR[clampi(r, 0, 3)]))
	for k: String in (spec.get("base", {}) as Dictionary):
		m[k] = int(spec.base[k])
	var pool := ["armor", "move", "reload", "recoil", "handling"]
	for i in int(RARITY_ROLLS[clampi(r, 0, 3)]):
		var k: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		var lo_hi: Array = ROLL_RANGE[k]
		var grow := 1.0 + .4 * float(r - 1)
		var v := roundi(rng.randf_range(float(lo_hi[0]), float(lo_hi[1])) * grow)
		m[k] = int(m.get(k, 0)) + maxi(1, v)
	return {"id": id, "r": clampi(r, 0, 3), "m": m}

static func attachment(id: String) -> Dictionary:
	return {"id": id, "r": 1 if id in ["scope_4x", "suppressor", "mag_coupler"] else 0, "m": {}}

## 0.80: a new item of `id`: a gear piece rolled at rarity `r` (its seed kept, so dropping it lays the same piece), an
## attachment as it always is; {} for an unknown id. `s0` < 0: a random seed.
static func make(id: String, r := 0, s0 := -1) -> Dictionary:
	if ATTACHMENTS.has(id): return attachment(id)
	if not GEAR.has(id): return {}
	var s := s0 if s0 >= 0 else randi()
	var item := roll(id, r, s)
	item["s"] = s
	return item

## 0.80: the gear for one slot / the attachments for one mount, in the tables' order.
static func gear_for(slot: String) -> Array:
	var out: Array = []
	for id: String in GEAR:
		if str(GEAR[id].slot) == slot: out.append(id)
	return out

static func attachments_for(mount: String) -> Array:
	var out: Array = []
	for id: String in ATTACHMENTS:
		if str(ATTACHMENTS[id].mount) == mount: out.append(id)
	return out

## 0.80: an item id from what a person types: the id itself, or a name, whole or the start of one ("red dot", "riot
## helmet"); "" when nothing or more than one thing matches.
static func find_id(words: String) -> String:
	var w := words.strip_edges().to_lower().replace("_", " ")
	if w == "": return ""
	if GEAR.has(w.replace(" ", "_")) or ATTACHMENTS.has(w.replace(" ", "_")): return w.replace(" ", "_")
	var hits: Array = []
	for table: Dictionary in [GEAR, ATTACHMENTS]:
		for id: String in table:
			var nm := str(table[id].name).to_lower()
			if nm == w: return id
			if nm.begins_with(w) or nm.contains(w) or id.replace("_", " ").begins_with(w): hits.append(id)
	return str(hits[0]) if hits.size() == 1 else ""

## A drop's kind string ("gear:<id>:<rarity>:<seed>" / "attach:<id>") and back.
static func drop_kind(item: Dictionary) -> String:
	if is_attachment(item): return "attach:%s" % item.id
	return "gear:%s:%d:%d" % [item.id, int(item.get("r", 0)), int(item.get("s", 0))]

static func from_drop(kind: String) -> Dictionary:
	var parts := kind.split(":")
	if parts.size() >= 2 and parts[0] == "attach" and ATTACHMENTS.has(parts[1]): return attachment(parts[1])
	if parts.size() >= 4 and parts[0] == "gear" and GEAR.has(parts[1]):
		var item := roll(parts[1], int(parts[2]), int(parts[3]))
		item["s"] = int(parts[3])
		return item
	return {}

## A random drop for the host: what kind of infected was killed decides how good it can be.
## `tier` 0 ordinary, 1 a special (runner, Berserker), 2 a boss.
static func random_drop(rng: RandomNumberGenerator, tier := 0) -> String:
	if rng.randf() < (.3 if tier == 0 else .4):
		return "attach:" + str(ATTACHMENTS.keys()[rng.randi_range(0, ATTACHMENTS.size() - 1)])
	var id: String = GEAR.keys()[rng.randi_range(0, GEAR.size() - 1)]
	var roll_r := rng.randf()
	var r := 0
	match tier:
		0: r = 3 if roll_r < .02 else (2 if roll_r < .1 else (1 if roll_r < .35 else 0))
		1: r = 3 if roll_r < .08 else (2 if roll_r < .3 else 1)
		_: r = 3 if roll_r < .45 else 2
	return "gear:%s:%d:%d" % [id, r, rng.randi()]

## ---------------------------------------------------------------- what it all adds up to

## The wearer's totals from what is worn: {"armor": .., "move": .., ...}.
static func totals(worn: Dictionary) -> Dictionary:
	var out := {"armor": 0, "move": 0, "reload": 0, "recoil": 0, "handling": 0}
	for slot: String in SLOTS:
		var item = worn.get(slot)
		if item is Dictionary:
			for k: String in (item.get("m", {}) as Dictionary):
				out[k] = int(out.get(k, 0)) + int(item.m[k])
	return out

static func reduction(armor: float) -> float:
	return maxf(armor, 0.0) / (maxf(armor, 0.0) + ARMOR_K)

## Does `att` fit weapon `weapon_id` (an InteriorArsenal id)?
static func fits(att_id: String, weapon_id: String) -> bool:
	if not ATTACHMENTS.has(att_id): return false
	var spec: Dictionary = ATTACHMENTS[att_id]
	var cls := InteriorArsenal.class_of(weapon_id)
	if not cls in (spec.classes as Array): return false
	if str(spec.mount) in (NO_MOUNT.get(InteriorArsenal.resolve(weapon_id), []) as Array): return false
	# 0.79: and the gun has somewhere for it (no magazine to extend, no rail under it: not offered at all).
	var mounts := InteriorGunMounts.for_weapon(weapon_id)
	if not mounts.is_empty() and InteriorGunMounts.mount_for(att_id, mounts) == null: return false
	return true

static func mounts_of(weapon_id: String) -> Array:
	var out: Array = []
	for mount: String in MOUNTS:
		for a: String in ATTACHMENTS:
			if str(ATTACHMENTS[a].mount) == mount and fits(a, weapon_id):
				out.append(mount)
				break
	return out

## A weapon's figures (gun.gd profile_of) with its attachments and the wearer's gear applied. `attached`: mount -> item.
static func apply(profile: Dictionary, attached: Dictionary, gear := {}) -> Dictionary:
	var p := profile.duplicate(true)
	var reload_mul := 1.0
	for mount: String in attached:
		var item = attached[mount]
		if not item is Dictionary or not ATTACHMENTS.has(str(item.get("id", ""))): continue
		var spec: Dictionary = ATTACHMENTS[item.id]
		for k: String in (spec.get("mul", {}) as Dictionary):
			var f := float(spec.mul[k])
			match k:
				"climb_x": p.climb = Vector2(p.climb.x * f, p.climb.y)
				"climb_y": p.climb = Vector2(p.climb.x, p.climb.y * f)
				"spread_bloom":
					var s: Array = (p.spread as Array).duplicate()
					s[1] = float(s[1]) * f
					s[2] = float(s[2]) * f
					p.spread = s
				"spread_ads": p["ads_spread"] = float(p.get("ads_spread", 1.0)) * f
				"reload": reload_mul *= f
				"mag": p.mag = maxi(int(p.mag) + 1, int(ceil(float(p.mag) * f)))
				"punch": p.punch = (p.punch as Vector3) * f
				_:
					if p.has(k): p[k] = float(p[k]) * f
		for k: String in (spec.get("add", {}) as Dictionary):
			p[k] = float(p.get(k, 0.0)) + float(spec.add[k])
		# 0.82: figures the attachment sets outright (the 4x scope's view).
		for k: String in (spec.get("set", {}) as Dictionary):
			p[k] = spec.set[k]
	var t := totals(gear)
	if int(t.recoil) != 0:
		var f := 1.0 - clampf(float(t.recoil) / 100.0, -.5, .6)
		p.climb = (p.climb as Vector2) * f
		p.flip = float(p.flip) * f
		p.punch = (p.punch as Vector3) * f
	if int(t.handling) != 0:
		p.ads_pace = float(p.ads_pace) * (1.0 + clampf(float(t.handling) / 100.0, -.5, 1.0))
	if int(t.reload) != 0:
		reload_mul /= 1.0 + clampf(float(t.reload) / 100.0, -.5, 1.0)
	p["reload_mul"] = reload_mul
	return p

## The reload's own time for a weapon class (scripts/gun.gd's timelines), before any change.
static func reload_time(cls: String) -> float:
	match cls:
		"pistol": return InteriorGun.RELOAD_TIME
		"shotgun": return InteriorGun.SHELL_TIME
	return float(InteriorGun.RIFLE_RELOAD[4])

## The rows the weapons screen shows: [key, label, value, better-when ("hi"/"lo"), shown as, bar top].
static func weapon_rows(p: Dictionary, cls: String) -> Array:
	var pellets := int(p.get("pellets", 1))
	var burst := int(p.get("burst", 1))
	var rpm := 60.0 / maxf(float(p.interval), .01)
	var dmg := float(p.damage) * pellets
	var spread: Array = p.spread
	var climb: Vector2 = p.climb
	var reload := reload_time(cls) * float(p.get("reload_mul", 1.0))
	var rows := [
		["damage", "Damage", dmg, "hi", "%.0f" % dmg + ("  (%d x %.0f)" % [pellets, float(p.damage)] if pellets > 1 else ""), 340.0],
		["rate", "Fire rate", rpm, "hi", "%.0f rpm" % rpm, 1200.0],
		["mag", "Magazine", float(p.mag), "hi", "%d" % int(p.mag), 50.0],
		["reload", "Reload time", reload, "lo", ("%.2f s / shell" if cls == "shotgun" else "%.2f s") % reload, 3.0],
		["recoil_v", "Vertical recoil", climb.y * 1000.0 + float(p.flip) * .4, "lo", "%.1f" % (climb.y * 1000.0 + float(p.flip) * .4), 75.0],
		["recoil_h", "Horizontal recoil", climb.x * 1000.0, "lo", "%.1f" % (climb.x * 1000.0), 32.0],
		["spread", "Spread", (float(spread[0]) + float(p.get("pattern", 0.0))) * 1000.0, "lo", "%.1f mrad" % ((float(spread[0]) + float(p.get("pattern", 0.0))) * 1000.0), 25.0],
		["bloom", "Spread per shot", float(spread[1]) * 1000.0, "lo", "%.1f mrad" % (float(spread[1]) * 1000.0), 14.0],
		["ads", "Aim speed", float(p.ads_pace) * 100.0, "hi", "%.0f" % (float(p.ads_pace) * 100.0), 90.0],
		["zoom", "Zoom", -float(p.get("ads_fov", 0.0)), "hi", "%.0f°" % -float(p.get("ads_fov", 0.0)), 40.0],
		["velocity", "Muzzle velocity", float(p.velocity), "hi", "%.0f m/s" % float(p.velocity), 1000.0],
		["knock", "Stopping power", float(p.knock), "hi", "%.0f" % float(p.knock), 650.0],
		["sever", "Dismemberment", float(p.sever), "hi", "%.2f" % float(p.sever), 3.0],
		["noise", "Noise", float(p.volume), "lo", "%.1f" % float(p.volume), 10.0],
	]
	if burst > 1: rows[1][4] += "  (%d-round burst)" % burst
	return rows
