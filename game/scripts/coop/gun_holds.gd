extends RefCounted
## 0.84: how a squadmate holds, fires, works and reloads each weapon, as the others see it (scripts/coop/
## squad_pose.gd poses the body from this).
##
## Owner (2026-11-30): "research deeply about gun holding poses and gun firing animations where the holder has
## animations on gun recoil and impact ... I wanna see this on all the player models and the players should be able
## to see each other firing and doing proper poses ... all guns and all types of guns have different poses and
## animations." The research (docs/v84/handoff.md, "Sources") set these: real stances by weapon family (modern
## isosceles and Weaver for handguns, the shouldered carbine with the butt in the pocket under the collarbone and
## the cheek down on the stock, the battle rifle's more upright spine, the pump gun's forward lean and push-pull,
## the bolt rifle's high firing elbow and cradling support hand), the measured recoil (a .308 standing: the rifle
## 0.10 m back, 4 degrees of lift, the shoulders turned 5 degrees; peaks at 40-60 ms; free recoil from 3.4 ft-lb for
## a 9 mm to 80 for a .50 BMG), the actions after a shot (the pump started in the recoil, the bolt lifted, back,
## forward, down with the butt kept in the shoulder), the reloads (revolver: cylinder out, muzzle up, ejector,
## muzzle down, speedloader) and how shooters are animated (the gun placed first, the hands pinned to it after; the
## recoil spread over the gun, the chest, the collarbone and the head; the first shot strongest).
##
## Every weapon id belongs to one FAMILY; a family's figures are in FAMILIES. Distances in metres, angles in radians,
## in the town rig's skeleton space (forward +Z, left +X, up +Y).

## The family of every weapon (a weapon missing here falls back by its class: `family_of`).
const FAMILY_OF := {
	"glock17": "pistol", "beretta_hi91": "pistol", "sauer_p9": "machine_pistol", "eruption_ad15": "hand_cannon",
	"magnum_vex": "revolver",
	"uzi": "smg_compact", "mamba_m10": "smg_compact", "scorpio_v61": "smg_compact",
	"hornet_mp9": "smg", "viper_v9": "smg", "talon_p90": "smg", "stinger_mp7": "smg", "drummer_t28": "smg",
	"volkov_pp41": "smg", "raptor_mpx": "smg", "eisen_mp40": "smg", "jackal_e3": "smg", "wasp_u45": "smg",
	"ar15": "rifle", "gtk44": "rifle", "kestrel_k74": "rifle", "corsair_m4": "rifle", "sentry_sk45": "rifle",
	"auger_a3": "rifle", "harrier_g36": "rifle", "clarion_f1": "rifle", "warden_acr": "rifle", "rampart_416": "rifle",
	"kestrel_k12": "rifle", "osprey_fnc": "rifle", "stormcrow_oc14": "rifle", "vulture_vhs2": "rifle",
	"bastion_s17": "battle_rifle", "lancer_l58": "battle_rifle", "bulwark_g3": "battle_rifle", "garrison_m1": "battle_rifle",
	"pump12": "pump", "ironside_m37": "pump", "spartan_s12": "pump", "ranger_87": "lever", "gausser_db": "break",
	"bruin_sg12": "auto_shotgun", "cyclone_aa12": "auto_shotgun", "tempest_a14": "auto_shotgun",
	"bolt338": "bolt", "longreach_m40": "bolt", "glacier_awm": "bolt", "sentinel_m24": "bolt", "jaeger_k98": "bolt",
	"titan_b50": "bolt_heavy",
	"drakon_svd": "dmr", "marshal_m110": "dmr", "whisper_vss": "dmr", "vigil_g28": "dmr",
}
## The magazine sits behind the grip (a bullpup): the reload goes back by the shoulder. The P90's lies on top.
const BULLPUP := ["auger_a3", "clarion_f1", "stormcrow_oc14", "vulture_vhs2", "talon_p90"]
const TOP_MAG := ["talon_p90"]
## Sockets set by hand where the model's own are wrong (model frame): the Bastion's grip and handguard sockets sat on
## the bore line and above it (its pistol grip is 12 cm under the bore, its angled foregrip under the handguard).
const SOCKETS := {"bastion_s17": {"grip_r": Vector3(0, -.118, .075), "grip_l": Vector3(0, -.045, -.215)}}
## The magazine goes up the pistol grip (the Uzi, the MAC).
const MAG_IN_GRIP := ["uzi", "mamba_m10"]
## Where the charging handle is (the last of a magazine reload): at the rear on top (the AR family), on the right
## (the Kalashnikovs, the Garand, the Dragunov, the SKS), forward on the left (the HK roller-locks, the FAL, the
## bullpups), on top (the Uzi's cover knob, the Thompson's). Anything else: "rear".
const CHARGE := {
	"gtk44": "right", "kestrel_k74": "right", "kestrel_k12": "right", "sentry_sk45": "right", "garrison_m1": "right",
	"drakon_svd": "right", "volkov_pp41": "right", "eisen_mp40": "left", "bulwark_g3": "left", "lancer_l58": "left",
	"raptor_mpx": "rear", "harrier_g36": "top", "auger_a3": "left", "clarion_f1": "top", "stormcrow_oc14": "left",
	"vulture_vhs2": "left", "talon_p90": "left", "stinger_mp7": "rear", "jackal_e3": "left", "wasp_u45": "left",
	"uzi": "top", "drummer_t28": "top", "mamba_m10": "top", "scorpio_v61": "top", "whisper_vss": "right",
	"vigil_g28": "rear", "marshal_m110": "rear", "bastion_s17": "left",
}

## A family's figures:
##   hold      "pistol" (both hands on the grip, arms out), "compact" (a stockless gun pushed out in both hands),
##             "shoulder" (a stocked gun, the butt in the shoulder pocket)
##   arm       pistol/compact: the grip's distance in front of the eye when aimed
##   weaver    pistol: the Weaver's push-pull (gun arm nearly straight, support elbow bent and down, body bladed)
##   blade     the chest's turn when aimed (right shoulder back), hips  the hips' share of it standing still
##   lean      the chest pitched forward when aimed; up  the spine kept more upright (battle rifles, bolt guns)
##   cheek     the head canted onto the stock with the sights up (rad), elbow  the firing elbow's height (0 tucked,
##             1 high: the bolt rifle's), reach  the support hand along the handguard (+ forward of the socket)
##   feet      [left (x, z), right (x, z)] standing still with the gun up; drop  the hips lowered
##   ready     "low" (muzzle down ahead), "low_pistol" (arms down at 45 degrees), "compressed" (at the chest)
##   ready_dip the muzzle's angle down at the ready, ready_in  turned in across the body
##   recoil    [muzzle rise (rad), back (m), chest rock (rad), spring rate (rad/s), damping ratio, climb per shot in
##             a burst (rad)]
##   action    after each shot by hand: "pump", "bolt", "lever"; else ""
##   reload    "pistol", "revolver", "mag", "shells", "break"
##   weight    1 a light gun (up fast), 2 a heavy one (up slowly)
const FAMILIES := {
	"pistol": {"hold": "pistol", "arm": .5, "weaver": false, "blade": -.06, "hips": .7, "lean": .17, "up": 0.0, "cheek": 0.0,
		"elbow": .5, "reach": 0.0, "feet": [Vector2(.15, .07), Vector2(-.16, -.09)], "drop": .045, "ready": "low_pistol",
		"ready_dip": .7, "ready_in": .1, "recoil": [.21, .026, .018, 26.0, .55, .0], "action": "", "reload": "pistol", "weight": .8},
	"machine_pistol": {"hold": "pistol", "arm": .48, "weaver": false, "blade": -.06, "hips": .7, "lean": .2, "up": 0.0, "cheek": 0.0,
		"elbow": .5, "reach": 0.0, "feet": [Vector2(.15, .09), Vector2(-.16, -.1)], "drop": .05, "ready": "low_pistol",
		"ready_dip": .7, "ready_in": .1, "recoil": [.15, .02, .014, 34.0, .5, .045], "action": "", "reload": "pistol", "weight": .8},
	"hand_cannon": {"hold": "pistol", "arm": .45, "weaver": true, "blade": -.5, "hips": .8, "lean": .12, "up": 0.0, "cheek": 0.0,
		"elbow": .5, "reach": 0.0, "feet": [Vector2(.12, .14), Vector2(-.16, -.12)], "drop": .04, "ready": "low_pistol",
		"ready_dip": .7, "ready_in": .1, "recoil": [.55, .055, .05, 15.0, .62, .0], "action": "", "reload": "pistol", "weight": 1.2},
	"revolver": {"hold": "pistol", "arm": .45, "weaver": true, "blade": -.45, "hips": .8, "lean": .12, "up": 0.0, "cheek": 0.0,
		"elbow": .5, "reach": 0.0, "feet": [Vector2(.12, .13), Vector2(-.16, -.12)], "drop": .04, "ready": "low_pistol",
		"ready_dip": .7, "ready_in": .1, "recoil": [.42, .045, .04, 17.0, .6, .0], "action": "", "reload": "revolver", "weight": 1.0},
	"smg_compact": {"hold": "compact", "arm": .4, "weaver": false, "blade": -.12, "hips": .7, "lean": .2, "up": 0.0, "cheek": 0.0,
		"elbow": .45, "reach": 0.0, "feet": [Vector2(.15, .1), Vector2(-.16, -.1)], "drop": .05, "ready": "low_pistol",
		"ready_dip": .6, "ready_in": .12, "recoil": [.075, .02, .014, 36.0, .5, .03], "action": "", "reload": "mag", "weight": .9},
	"smg": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.3, "hips": .6, "lean": .2, "up": 0.0, "cheek": .2,
		"elbow": .35, "reach": .0, "feet": [Vector2(.14, .13), Vector2(-.15, -.12)], "drop": .055, "ready": "low",
		"ready_dip": .62, "ready_in": .1, "recoil": [.045, .018, .012, 38.0, .5, .016], "action": "", "reload": "mag", "weight": .9},
	"rifle": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.36, "hips": .6, "lean": .18, "up": 0.0, "cheek": .24,
		"elbow": .45, "reach": .02, "feet": [Vector2(.14, .14), Vector2(-.15, -.13)], "drop": .05, "ready": "low",
		"ready_dip": .7, "ready_in": .1, "recoil": [.055, .032, .026, 32.0, .55, .014], "action": "", "reload": "mag", "weight": 1.0},
	"battle_rifle": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.4, "hips": .65, "lean": .1, "up": .5, "cheek": .2,
		"elbow": .6, "reach": 0.0, "feet": [Vector2(.15, .15), Vector2(-.16, -.14)], "drop": .045, "ready": "low",
		"ready_dip": .75, "ready_in": .1, "recoil": [.095, .065, .06, 22.0, .6, .024], "action": "", "reload": "mag", "weight": 1.3},
	"pump": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.28, "hips": .55, "lean": .26, "up": 0.0, "cheek": .22,
		"elbow": .45, "reach": .0, "feet": [Vector2(.14, .19), Vector2(-.15, -.15)], "drop": .065, "ready": "low",
		"ready_dip": .72, "ready_in": .12, "recoil": [.13, .085, .09, 18.0, .62, .0], "action": "pump", "reload": "shells", "weight": 1.2},
	"lever": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.32, "hips": .6, "lean": .2, "up": .2, "cheek": .2,
		"elbow": .5, "reach": .0, "feet": [Vector2(.14, .17), Vector2(-.15, -.14)], "drop": .055, "ready": "low",
		"ready_dip": .72, "ready_in": .12, "recoil": [.13, .09, .09, 17.0, .62, .0], "action": "lever", "reload": "shells", "weight": 1.2},
	"break": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.45, "hips": .7, "lean": .14, "up": .3, "cheek": .2,
		"elbow": .5, "reach": .0, "feet": [Vector2(.13, .16), Vector2(-.16, -.14)], "drop": .045, "ready": "low",
		"ready_dip": .78, "ready_in": .14, "recoil": [.14, .095, .1, 16.0, .62, .0], "action": "", "reload": "break", "weight": 1.1},
	"auto_shotgun": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.3, "hips": .55, "lean": .24, "up": 0.0, "cheek": .2,
		"elbow": .45, "reach": .0, "feet": [Vector2(.14, .18), Vector2(-.15, -.15)], "drop": .06, "ready": "low",
		"ready_dip": .72, "ready_in": .12, "recoil": [.1, .065, .065, 22.0, .58, .02], "action": "", "reload": "shells", "weight": 1.3},
	"bolt": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.44, "hips": .7, "lean": .08, "up": .6, "cheek": .3,
		"elbow": .9, "reach": -.02, "feet": [Vector2(.15, .14), Vector2(-.17, -.15)], "drop": .035, "ready": "low",
		"ready_dip": .82, "ready_in": .1, "recoil": [.15, .1, .1, 15.0, .66, .0], "action": "bolt", "reload": "mag", "weight": 1.5},
	"bolt_heavy": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.44, "hips": .7, "lean": .14, "up": .5, "cheek": .3,
		"elbow": .9, "reach": -.03, "feet": [Vector2(.16, .2), Vector2(-.17, -.18)], "drop": .06, "ready": "low",
		"ready_dip": .88, "ready_in": .1, "recoil": [.2, .14, .16, 11.0, .68, .0], "action": "bolt", "reload": "mag", "weight": 2.0},
	"dmr": {"hold": "shoulder", "arm": 0.0, "weaver": false, "blade": -.42, "hips": .65, "lean": .1, "up": .5, "cheek": .3,
		"elbow": .7, "reach": 0.0, "feet": [Vector2(.15, .15), Vector2(-.16, -.14)], "drop": .04, "ready": "low",
		"ready_dip": .78, "ready_in": .1, "recoil": [.1, .07, .065, 20.0, .62, .01], "action": "", "reload": "mag", "weight": 1.4},
}

## A mechanism's stock first-person punch (scripts/gun.gd PROFILES punch.x): a weapon's own over it scales its kick.
const BASE_PUNCH := {"pistol": .65, "rifle": 2.7, "shotgun": 6.5, "sniper": 7.5}

static var _cache := {}

static func family_of(id: String) -> String:
	if FAMILY_OF.has(id):
		return FAMILY_OF[id]
	match InteriorArsenal.class_of(id):
		"pistol": return "pistol"
		"shotgun": return "auto_shotgun" if str(InteriorArsenal.stats(id).get("cycle", "hand")) == "self" else "pump"
		"sniper": return "dmr" if str(InteriorArsenal.stats(id).get("cycle", "hand")) == "self" else "bolt"
	var round_name := str(InteriorArsenal.stats(id).get("round", ""))
	for small in ["9 mm", "ACP", "4.6x30", "5.7x28", "7.62x25"]:
		if small in round_name:
			return "smg"
	return "rifle"

## Everything the pose needs about weapon `id`: its family's figures, its own kick, where its magazine and charging
## handle are, whether the model is a handgun's (on the Glock's frame, forward +Z) or a long gun's (forward -Z).
static func spec(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var fam := family_of(id)
	var out: Dictionary = (FAMILIES[fam] as Dictionary).duplicate(true)
	out["id"] = id
	out["family"] = fam
	var cls := InteriorArsenal.class_of(id)
	out["class"] = cls
	var own: Dictionary = InteriorArsenal.stats(id)
	var base := float(BASE_PUNCH.get(cls, 2.7))
	var punch: Vector3 = own.get("punch", Vector3(base, 0, 0))
	out["kick"] = clampf(punch.x / base, .6, 1.8)
	out["interval"] = float(own.get("interval", {"pistol": .11, "rifle": .1, "shotgun": .82, "sniper": 1.05}.get(cls, .1)))
	out["automatic"] = bool(own.get("automatic", cls == "rifle"))
	out["bullpup"] = id in BULLPUP
	out["top_mag"] = id in TOP_MAG
	out["mag_in_grip"] = id in MAG_IN_GRIP
	out["charge"] = str(CHARGE.get(id, "slide" if cls == "pistol" else "rear"))
	out["handgun"] = cls == "pistol"
	out["pitch"] = float(own.get("pitch", {"pistol": 1.0, "rifle": .8, "shotgun": .58, "sniper": .5}.get(cls, 1.0)))
	_cache[id] = out
	return out

## 0.84: the attachments on a weapon as one number for the act (a bit each, in InteriorItems.ATTACHMENTS' order).
static func att_bit(att_id: String) -> int:
	var i := InteriorItems.ATTACHMENTS.keys().find(att_id)
	return 1 << i if i >= 0 else 0

static func att_ids(mask: int) -> Array:
	var out := []
	var keys := InteriorItems.ATTACHMENTS.keys()
	for i in keys.size():
		if mask & (1 << i):
			out.append(str(keys[i]))
	return out

## The weapon ids in a fixed order (the same build on every peer): what a squadmate's act names its weapon by.
## (0.91: kept: every figure asked twice a tick, and each time the whole list of ids was made and searched.)
static var _keys: Array = []
static var _index := {}
static func index_of(id: String) -> int:
	if _keys.is_empty(): _key_list()
	return int(_index.get(id, -1))

static func id_at(i: int) -> String:
	if _keys.is_empty(): _key_list()
	return str(_keys[i]) if i >= 0 and i < _keys.size() else ""

static func _key_list() -> void:
	_keys = InteriorArsenal.WEAPONS.keys()
	for i in _keys.size(): _index[_keys[i]] = i
