extends CharacterBody3D
## The host moves infected bodies. Everyone plays the same clips on the shared town skeleton.
##
## 0.40: the infected carry the same hit boxes as the solo zombies (InteriorZombie.build_ragdoll): a round from any
## peer's own gun lands on the body it struck there (`shot`), blood flies on that peer at once and the hit goes to
## the host, which owns health and the push. Every hit shoves the body back and jerks it by where it was struck;
## enough at once (buckshot close up) puts it on the ground for a moment. On death every peer lets the same bodies
## fall as a ragdoll, pushed the way the last round went (`go_limp`).
## Survivors (players and squad AI) get a muzzle flash, their own voice, and a smooth follow of the host's state.
## Every body the solo infected have (hands and feet too): the same ragdoll, nothing left out.
const HIT_BONES := []
const MASS := 68.0
const REELS := {"front": "hit_front", "back": "hit_back", "heavy": "stagger_heavy", "small": "stagger_small"}
const OUTFITS := [
	["default", "Default Outfit"],
	["tactical", "Tactical Vest"],
	["hoodie_dark", "Charcoal Hoodie"],
	["hoodie_crimson", "Crimson Hoodie"],
	["biker", "Leather Biker"],
	["paramedic", "EMS Paramedic"],
	["flannel", "Red Flannel"],
	["police", "Patrol Uniform"],
	["doctor", "Clinic Lab Coat"],
	["athlete", "Street Jersey"],
	["mechanic", "Mechanic Coveralls"],
	["barong", "Barong Tagalog"],
	["raincoat", "Yellow Raincoat"],
	["camo", "Woodland Camo"],
	["office", "Shirt & Necktie"],
	# 0.89: the Sleepy Store's (game/assets/store/catalog.json; asset_for falls back to the survivor when a file is missing).
	["scrubs", "Hospital Scrubs"],
	["security", "Security Guard Uniform"],
	["tracksuit", "Track Suit"],
	["denim_jacket", "Denim Jacket"],
	["batik", "Batik Shirt"],
	["floral", "Floral Shirt"],
	["pyjamas", "Pyjamas"],
	["hivis_shirt", "Hi-Vis Work Shirt"],
	["school_uniform", "School Uniform"],
	["pinstripe", "Pinstripe Suit"],
	["black_tactical", "Black Tactical"],
	["urban_camo", "Urban Camo"],
	["tactical_blood", "Tactical Vest, Bloodied"],
	["raincoat_blood", "Yellow Raincoat, Bloodied"],
	["doctor_blood", "Clinic Lab Coat, Bloodied"],
	["barong_blood", "Barong Tagalog, Bloodied"],
]
const HAIRSTYLES := [
	["default", "Default Hair"],
	["buzz_fade", "Buzz Fade"],
	["textured_crop", "Textured Crop"],
	["side_part", "Side Part"],
	["slick_back", "Slick Back"],
	["textured_spiky", "Textured Spiky"],
	["undercut_quiff", "Undercut Quiff"],
	["curtain_part", "Curtain Part"],
	["wavy_shag", "Wavy Shag"],
	["curly_afro", "Curly Afro"],
	["chin_bob", "Chin Bob"],
	["long_straight", "Long Straight"],
	["long_disheveled", "Long Wild"],
	["high_bun", "High Bun"],
	["ponytail", "Ponytail"],
	["twin_pigtails", "Twin Pigtails"],
	["thinning_receding", "Receding"],
	["patchy_rotted", "Wild Patchy"],
	["bald", "Bald / Shaved"],
]
const HAIR_COLORS := [
	["Jet Black", Color(0.11, 0.10, 0.10)],
	["Dark Brown", Color(0.24, 0.16, 0.12)],
	["Chestnut", Color(0.42, 0.24, 0.14)],
	["Auburn Red", Color(0.56, 0.18, 0.12)],
	["Ash Blonde", Color(0.76, 0.65, 0.42)],
	["Silver Grey", Color(0.74, 0.75, 0.78)],
	["Bleached White", Color(0.92, 0.91, 0.88)],
	["Midnight Blue", Color(0.14, 0.22, 0.44)],
	# 0.89: the Sleepy Store's.
	["Crimson", Color(0.55, 0.05, 0.07)],
	["Copper", Color(0.72, 0.33, 0.12)],
	["Emerald", Color(0.07, 0.36, 0.20)],
	["Violet", Color(0.34, 0.14, 0.50)],
	["Rose", Color(0.80, 0.36, 0.46)],
	["Teal", Color(0.08, 0.40, 0.44)],
]
const DEFAULT_HAIR := {
	"Alex": "textured_crop",
	"Aljay": "undercut_quiff",
	"Louie": "side_part",
	"Anthony": "slick_back",
	"Clyde": "wavy_shag",
}
static var _hair_scenes := {}
var _custom_hair: MeshInstance3D
var hand: BoneAttachment3D
var carried: Node3D
var held_kind := ""
## 0.84: the weapon in this survivor's hands (arsenal id) and its points in its hold frame (squad_pose.gd kit_of).
var held_id := ""
var gun_kit := {}
var _flash_mesh: MeshInstance3D
var _shots_due := 0
var _att_mask := 0
var _shot_wait := 0.0
var _shot_gap := .1
var voice := AudioStreamPlayer3D.new()
var talk: AudioStreamPlayer3D
var clips: AnimationPlayer
var lamp: SpotLight3D
var flash: OmniLight3D
var flash_time := 0.0
var goal := Vector3.ZERO
var goal_yaw := 0.0
## 0.40: the host's figures move between its updates: how fast the last two said it went (dead reckoning).
var goal_velocity := Vector3.ZERO
var goal_age := 0.0
var _last_goal_at := -1.0
var replicated := false
var hp := 90.0
var attack_wait := 0.0
var nav_wait := 0.0
var path := PackedVector3Array()
var vault_time := -1.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var anim_name := "idle"
var caption: Label3D
var speed := 2.3
## 0.86: how close it must be to strike, and the pause between its blows (Survive the Night's Titan reaches far and
## swings slowly; everyone else as before).
var reach := 1.32
var attack_gap := 3.3
## 0.86: how fast its clips play (the Titan's at a third: a man's stride at four times the size); its blows' timing
## follows.
var anim_rate := 1.0
var asleep := false
var stalled := 0.0
## 0.40: hit boxes, the ragdoll, and what the last rounds did.
var infected := false
var key := -1
var session: Node
var skeleton: Skeleton3D
var sim: PhysicalBoneSimulator3D
var bodies := {}
var dead := false
## 0.97 (swarms): hit boxes told where they are when asked (InteriorZombie.lazy_hits; `set_lazy_hits`).
var _hits_lazy := false
var _hits_ask := false            # decided on its first drawn frame, once its size is set
var _hits_awake := 0              # ms: until then its hit boxes follow every move and pose as before
var _hits_keep := false           # a crater on a hit box, a wound bleeding from one: the simulator never rests
const HITS_AWAKE_MS := 1500
const HITS_PARK := Vector3(0, -6000, 0)
## 0.98 (the horde): drawn from the baked clips while nothing needs its skeleton (scripts/crowd/crowd_body.gd): no
## AnimationPlayer, no Skeleton3D, no skin worked out for it; its hit boxes put where the drawn body is when asked.
## Survive the Night's infected whose hit boxes are lazy (`_crowd_try`, on their first drawn frame). Null: drawn whole.
var crowd = null
var crowd_ok := true                # (tests: false keeps one whole beside a crowd one to compare)
var _told_key := -1
var _told_at := Transform3D()
const CROWD_BODY := preload("res://scripts/crowd/crowd_body.gd")
const CROWD_ANIM := preload("res://scripts/crowd/crowd_anim.gd")
var shove := Vector3.ZERO
var stun := 0.0
var stun_clip := ""
var hit_frame := -1
var hit_sum := 0.0
var flinch_until := 0.0
## 0.40: animation level of detail. Near figures are posed every frame; farther or out of view ones every 2nd to
## 4th frame (at 200 FPS that is still 50-100 poses a second). (Switching shadows off far away was tried and cost
## four times the draw calls.)
var anim_step := 1
var _manual := false
var _anim_acc := 0.0
var _lod_wait := randf()*.3
## 0.97: other clips on this figure posed on its own clock (the Flyer's wings, stalkers.gd): advanced by the same time
## whenever its pose is, run by themselves whenever it runs by itself (`add_rig`).
var _rigs: Array[AnimationPlayer] = []
var _meshes: Array[GeometryInstance3D] = []
var _seen_at := Vector3.ZERO
var _seen_velocity := Vector3.ZERO
var _rested := 0.0
## 0.41: how it gets past things (host): a vault's arc, shoving a loose table, tripping over the dead.
var vault_dur := 1.0
var vault_top := 0.0
var push_body: RigidBody3D
## 0.57: light props (school chairs, doors) it is walking through for a moment: body -> until (msec).
var _wading := {}
var push_time := 0.0
var push_from := Vector3.ZERO
var _lean_grace := 0.0
## 0.56: a stalled figure looks for a top to climb over at most every quarter second (it used to cast six rays and
## three body shapes every tick while it stood pressed against a wall it could not climb).
var _vault_look := 0.0
var bash_wait := 0.0
var trip_wait := 0.0
## Climbers go over sooner; the rest lean into what is in the way until it gives or they lose patience.
var nerve := randf()
var sway := randf_range(.08, .32)
var _sway_phase := randf() * TAU
## 0.41: not yet hunting anyone (`asleep`): sleeping it off, wandering about a spot, or eating.
var idle_mode := "sleep"
var home := Vector3.ZERO
## 0.52: a horde on the move (idle_mode "march"): the points it walks through, how far along, at what pace, and
## what it does when it gets there.
var march: Array[Vector3] = []
var march_i := 0
var march_pace := 1.05
var march_then := "sleep"
var wander_goal := Vector3.INF
var wander_wait := 0.0
var back := false
## 0.74: clips played in place of the usual ones (scripts/coop/berserker.gd CLIP_MAP).
var clip_map := {}
## 0.78: how it attacks (the owner: "variations of animations to how Zombies attack ... all kinds of Zombies"). Each
## blow is one of `attacks` (set by its kind, mission.gd `make_enemy`), played whole: it lands at the clip's own moment
## of contact (`attack_facts`, tools/blender/human/attack_clips.py), not when the swing starts, and only if the target
## is still in reach then (mission.gd). Between blows it keeps grabbing at them with the short `menace` clips.
var attacks: Array = []
var menace: Array = []
var swing := ""
var swing_t := 0.0
var swing_len := 0.0
var swing_hit := 0.0
var _swing_done := false
var _last_swing := ""
const ATTACK_FACTS := "res://assets/characters/zombies/zombie_attack_anims.json"
## The library's own attack clips: when the blow lands (s).
const OLD_HITS := {"dual_1": .26, "dual_2": .26, "dual_3": .32, "dual_heavy": .62, "special_attack": .7, "boss_sweep": .55,
	"boss_slam": .8, "bz_swipe": .38, "lucky_swipe": .32}
static var _facts := {}

## {clip: {"length", "hit", "hits", "reach", "height"}} from the attack clips' own file, the old ones added.
static func attack_facts() -> Dictionary:
	if _facts.is_empty():
		_facts["_"] = {}
		for k: String in OLD_HITS: _facts[k] = {"hit": OLD_HITS[k], "hits": [OLD_HITS[k]]}
		if FileAccess.file_exists(ATTACK_FACTS):
			var data = JSON.parse_string(FileAccess.get_file_as_string(ATTACK_FACTS))
			if data is Array:
				for e in data:
					if e is Dictionary and e.has("clip"):
						var hits: Array = e.get("hits", [e.get("hit", .5)])
						_facts[str(e.clip)] = {"length": float(e.get("length", 1.0)), "hit": float(e.get("hit", hits[0])), "hits": hits,
							"reach": float(e.get("reach", 1.2)), "height": float(e.get("height", 1.3))}
	return _facts

## One of `list` its library has, never the same twice running when there is a choice.
func pick_clip(list: Array, fallback := "dual_1") -> String:
	var have: Array = []
	for c in list:
		if clips.has_animation(str(clip_map.get(c, c))): have.append(str(c))
	if have.is_empty(): return fallback
	if have.size() > 1: have.erase(_last_swing)
	return str(have[randi() % have.size()])
## 0.41: parts come off (every peer, on the host's word: `cut`); the host keeps what each part has taken.
var severed := {}
var sever_load := {}
var chunked := {}
var arms_lost := 0
var _scene: PackedScene
var _sever_mod: InteriorZombieGore.Sever
## 0.75: a survivor with a gun: the armed upper body, the reloads, the flinch and the vault over the clips
## (scripts/coop/squad_pose.gd). Made with the first gun carried.
var squad_pose = null
const SQUAD_POSE := preload("res://scripts/coop/squad_pose.gd")
const SQUAD_HOLDS := preload("res://scripts/coop/gun_holds.gd")

func setup(asset: String, at: Vector3, title: String, is_infected := false) -> void:
	infected = is_infected
	position = at
	goal = at
	collision_layer = 0
	# 0.41: loose things too (layer 4: the forecourt tables), so they are pushed and climbed, not walked through.
	# (0.57: and the school's chairs, layer 32, which they shove aside: school_props.gd.)
	collision_mask = 2 | 4 | 32 if is_infected else 2
	var capsule := CapsuleShape3D.new()
	capsule.radius = .25
	capsule.height = 1.52
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = .76
	add_child(shape)
	_scene = load(asset) as PackedScene
	var model := _scene.instantiate() as Node3D
	model.rotation.y = PI
	add_child(model)
	InteriorZombie._load_shared()
	clips = AnimationPlayer.new()
	model.add_child(clips)
	clips.add_animation_library("",InteriorZombie._library)
	clips.playback_default_blend_time = .15
	clips.play("idle_hurt" if infected else "idle")
	skeleton = model.find_child("Skeleton3D",true,false) as Skeleton3D
	if title != "":
		caption = Label3D.new()
		caption.text = title
		caption.position.y = 2.06
		caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		caption.pixel_size = .004
		caption.font_size = 38
		caption.visibility_range_end = 24
		caption.outline_size = 8
		add_child(caption)
	if title!="" and not title.begins_with("Dodong"):
		if skeleton!=null:
			hand = BoneAttachment3D.new()
			skeleton.add_child(hand)
			hand.bone_name = "hand.R"
		talk = AudioStreamPlayer3D.new()
		talk.unit_size = 6.0
		talk.max_distance = 45
		talk.volume_db = 2.0
		talk.position.y = 1.6
		add_child(talk)
	if infected and skeleton!=null:
		# The same bodies the solo infected are hit on and fall as: rounds from any gun land on them.
		sim = InteriorZombie.build_ragdoll(skeleton,self,bodies,HIT_BONES)
		_hits_ask = InteriorZombie.lazy_hits
		_sever_mod = InteriorZombieGore.Sever.new()
		_sever_mod.name = "Severed"
		skeleton.add_child(_sever_mod)
		for mesh in model.find_children("*","MeshInstance3D",true,false):
			(mesh as MeshInstance3D).layers = 1 | 2 | InteriorZombie.RENDER_LAYER
	for mesh in model.find_children("*","GeometryInstance3D",true,false):
		_meshes.append(mesh)
		if _skin==null and mesh is MeshInstance3D and (mesh as MeshInstance3D).skin!=null and mesh.get_parent()==skeleton: _skin = (mesh as MeshInstance3D).skin
	_share_skins(_meshes)
	if not "--no-figure-lod" in OS.get_cmdline_user_args(): _drive_by_hand(true)
	voice.unit_size = 3.5
	voice.max_distance = 34
	voice.volume_db = -8
	add_child(voice)
	floor_snap_length = .36
	speed = randf_range(1.8,3.15)
	_seen_at = at
	reset_physics_interpolation()

static func valid_outfit(key: String) -> String:
	for entry: Array in OUTFITS:
		if entry[0] == key:
			return key
	return "default"

static func valid_hair(key: String) -> String:
	for entry: Array in HAIRSTYLES:
		if entry[0] == key:
			return key
	return "default"

static func asset_for(who: String, outfit: String) -> String:
	var key := valid_outfit(outfit)
	if key != "default":
		var path := "res://assets/characters/survivors/outfits/outfit_%s.glb" % key
		if ResourceLoader.exists(path):
			return path
	return "res://assets/characters/survivors/%s.glb" % who.to_lower()

func apply_hair(hair_style: String, hair_color_idx: int, who := "Alex") -> void:
	if skeleton == null:
		return
	# (0.98: a new look on its skeleton: drawn whole.)
	if crowd!=null: _crowd_leave("look")
	if is_instance_valid(_custom_hair):
		_meshes.erase(_custom_hair)
		_custom_hair.queue_free()
		_custom_hair = null
	var def_hair := skeleton.find_child("DefaultHair", true, false) as MeshInstance3D
	var style := valid_hair(hair_style)
	var color_idx := clampi(hair_color_idx, 0, HAIR_COLORS.size() - 1)
	var tint: Color = HAIR_COLORS[color_idx][1]
	# If using Default Hair on a Default Outfit and Default Color (0), keep built-in DefaultHair untouched!
	if style == "default" and def_hair != null and color_idx == 0:
		def_hair.visible = true
		return
	if def_hair != null:
		def_hair.visible = false
	var chosen := str(DEFAULT_HAIR.get(who, "textured_crop")) if style == "default" else style
	if chosen == "bald":
		return
	var path := "res://assets/characters/hair/hair_%s.glb" % chosen
	if not ResourceLoader.exists(path):
		if def_hair != null:
			def_hair.visible = true
		return
	if not _hair_scenes.has(chosen):
		_hair_scenes[chosen] = load(path)
	var ps := _hair_scenes[chosen] as PackedScene
	if ps == null:
		return
	var tmp := ps.instantiate() as Node3D
	var hmesh := tmp.find_child("CustomHair", true, false) as MeshInstance3D
	if hmesh == null:
		var found := tmp.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			hmesh = found[0] as MeshInstance3D
	if hmesh != null:
		hmesh.owner = null
		hmesh.get_parent().remove_child(hmesh)
		skeleton.add_child(hmesh)
		hmesh.transform = Transform3D.IDENTITY
		hmesh.skeleton = NodePath("..")
		if hmesh.mesh != null and hmesh.mesh.get_surface_count() > 0:
			var src_mat := hmesh.get_active_material(0) as BaseMaterial3D
			if src_mat != null:
				var copy := src_mat.duplicate() as BaseMaterial3D
				copy.albedo_color = tint
				hmesh.set_surface_override_material(0, copy)
		_custom_hair = hmesh
		_meshes.append(hmesh)
		_share_skins([hmesh])
	tmp.free()

## 0.91: a piece skinned to the same binds as the body (the hair, the gear, the cosmetics, the bands: the same rig)
## takes the body's own skin, so each figure is one skeleton to the renderer: its bones sent once a pose, not once for
## every piece it wears (four or five times a figure, every frame).
var _skin: Skin
static var _skin_match := {}
func _share_skins(meshes: Array) -> void:
	if _skin==null: return
	for mi in meshes:
		if not (mi is MeshInstance3D) or not is_instance_valid(mi): continue
		var m := mi as MeshInstance3D
		if m.skin==null or m.skin==_skin: continue
		if not (m.get_parent()==skeleton and m.transform.is_equal_approx(Transform3D.IDENTITY)): continue
		var key := "%d:%d"%[m.skin.get_instance_id(),_skin.get_instance_id()]
		if not _skin_match.has(key): _skin_match[key] = _same_binds(m.skin,_skin)
		if _skin_match[key]: m.skin = _skin

static func _same_binds(a: Skin, b: Skin) -> bool:
	if a.get_bind_count()!=b.get_bind_count(): return false
	for i in a.get_bind_count():
		if a.get_bind_name(i)!=b.get_bind_name(i) or a.get_bind_bone(i)!=b.get_bind_bone(i): return false
		if not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)): return false
	return true

## 0.78: the gear it wears (the five slots' ids, "" for none; scripts/inventory/gear_dress.gd) and the black backpack
## every survivor carries. Dressed again only when it changes.
var gear_sig := "?"
func apply_gear(ids: Array, backpack := true) -> void:
	if skeleton==null: return
	# (0.91: the same list as last time, asked every tick: no signature built.)
	if gear_sig!="?" and backpack==_gear_bp and ids==_gear_ids: return
	var sig := ",".join(PackedStringArray(ids.map(func(v): return str(v))))+("+" if backpack else "")
	_gear_bp = backpack
	if sig==gear_sig:
		_gear_ids = ids.duplicate()
		return
	gear_sig = sig
	_gear_ids = ids.duplicate()
	_gear_ver += 1
	# (0.98: gear dressed on its skeleton: drawn whole.)
	if crowd!=null: _crowd_leave("look")
	for m in skeleton.get_meta(InteriorGearDress.META,[]): _meshes.erase(m)
	var dressed := InteriorGearDress.dress(skeleton,ids,backpack)
	for m in dressed: _meshes.append(m)
	_share_skins(dressed)
	quiet_small_shadows(skeleton,.22)
	if _cos_head!="" or _cos_face!="":
		cos_sig = "?"
		apply_cosmetics(_cos_head,_cos_face)

## 0.89: the headwear and face piece the player picked in their profile (scripts/account/cosmetics.gd). A helmet or hat
## taken up in a game (gear) is worn over it: the headwear goes while one is on.
var cos_sig := "?"
var _gear_ids: Array = []
var _gear_bp := true
var _gear_ver := 0
var _cos_ver := -1
var _cos_head := ""
var _cos_face := ""
func apply_cosmetics(head: String, face: String) -> void:
	# (0.91: nothing new since the last time: asked every tick.)
	if cos_sig!="?" and head==_cos_head and face==_cos_face and _cos_ver==_gear_ver: return
	_cos_head = head
	_cos_face = face
	if skeleton==null: return
	_cos_ver = _gear_ver
	var helmet := false
	for id in _gear_ids:
		var g := str(id)
		if g!="" and InteriorItems.GEAR.has(g) and str(InteriorItems.GEAR[g].slot)=="head": helmet = true
	var h := "" if helmet else head
	var sig := h+"|"+face
	if sig==cos_sig: return
	cos_sig = sig
	if crowd!=null: _crowd_leave("look")
	for m in skeleton.get_meta(SleepCosmetics.META,[]): _meshes.erase(m)
	var worn := SleepCosmetics.dress(skeleton,h,face)
	for m in worn: _meshes.append(m)
	_share_skins(worn)
	quiet_small_shadows(skeleton,.22)

## 0.89: a player's whole look from their profile (outfit is the scene setup() was given): hair, colour, pieces.
func apply_look(look: Dictionary, who: String) -> void:
	apply_hair(str(look.get("hair","default")),int(look.get("hair_color",0)),who)
	cos_sig = "?"
	apply_cosmetics(str(look.get("head","")),str(look.get("face","")))

## 0.81: the shadow budget for what a survivor carries and wears (scripts/coop/stream_ring.gd keeps the world's): a
## piece shorter than `under` metres (or, `of_whole`, than that share of the whole thing's longest side) throws no
## shadow. Each one was a draw call in every face of every lamp's shadow it stood under, every frame it moved.
static func quiet_small_shadows(root: Node, under: float, of_whole := false) -> void:
	if root==null: return
	var limit := under
	var gs := root.find_children("*","GeometryInstance3D",true,false)
	if of_whole:
		var whole := AABB()
		var first := true
		for g: GeometryInstance3D in gs:
			var b: AABB = g.get_global_transform()*g.get_aabb() if g.is_inside_tree() else g.get_aabb()
			whole = b if first else whole.merge(b)
			first = false
		# (A whole pistol in a hand is too small to throw a shadow anyone could see: under 0.2 m, nothing of it does.)
		limit = maxf(whole.get_longest_axis_size()*under,.2)
	for g: GeometryInstance3D in gs:
		if g is MeshInstance3D and (g as MeshInstance3D).skeleton!=NodePath() and (g as MeshInstance3D).skin!=null: continue
		var b: AABB = g.get_global_transform()*g.get_aabb() if g.is_inside_tree() else g.get_aabb()
		if b.get_longest_axis_size()<limit: g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The stock gun of a kind (0.40-0.83 callers: a rifle or the Glock).
func carry(rifle: bool) -> void:
	carry_weapon("ar15" if rifle else "glock17")

## 0.84: the weapon a squadmate really has in their hands, as its own model (every peer sees the same gun), held as
## its kind is held (scripts/coop/squad_pose.gd, gun_holds.gd).
const STOCK_MODELS := {"glock17": "res://assets/models/story/glock17.glb", "ar15": "res://assets/models/story/ar15.glb",
	"pump12": "res://assets/models/story/shotgun.glb", "bolt338": "res://assets/models/story/sniper.glb"}
func carry_weapon(id: String) -> void:
	if hand==null or id=="" or held_id==id or not InteriorArsenal.WEAPONS.has(id): return
	# (A stock model is in the build's preloads; another weapon's is the arsenal's kept copy, read at boot on a PC.)
	var packed: PackedScene = load(STOCK_MODELS[id]) if STOCK_MODELS.has(id) else InteriorArsenal.scene(id)
	if packed==null: return
	held_id = id
	held_kind = "pistol" if InteriorArsenal.class_of(id)=="pistol" else "rifle"
	if carried!=null: carried.queue_free()
	_flash_mesh = null
	carried = packed.instantiate()
	var posed := skeleton!=null and not infected and not "--no-squad-pose" in OS.get_cmdline_user_args()
	# 0.84: hung off the skeleton, placed by the pose each frame (the hands are pinned to it, and the right hand can
	# leave the grip to work a bolt or a lever); `--no-squad-pose`: in the hand as before.
	if posed: skeleton.add_child(carried)
	else: hand.add_child(carried)
	# 0.81: the gun's small parts (trigger, safety, pins, sights) throw no shadow under the street lamps (each was a draw
	# in every face of every lamp's shadow, every frame the squad moved); its body still does.
	quiet_small_shadows(carried,.3,true)
	gun_kit = SQUAD_POSE.kit_of(id,carried)
	_att_mask = 0
	if not posed:
		carried.transform = SQUAD_POSE.grip_hand().affine_inverse()*(gun_kit.to_g as Transform3D)
		return
	if squad_pose==null:
		squad_pose = SQUAD_POSE.new(self)
		skeleton.add_child(squad_pose)
	squad_pose.gun_changed(id)
	_shot_gap = maxf(.05,float(squad_pose.spec.get("interval",.1)))

## 0.75 (every peer, from the team table): what the owner of this figure is doing with the gun and their body.
func squad_act(act: PackedFloat32Array, rifle: bool, look_pitch: float, is_down: bool) -> void:
	if squad_pose!=null: squad_pose.set_act(act,rifle,look_pitch,is_down)

## 0.84: the attachments on the weapon in their hands (act[15]: a bit each, gun_holds.gd att_bit), on the same mounts
## as on the owner's own (scripts/inventory/gun_mounts.gd); the pose takes the optic's line, the foregrip, the
## muzzle device (squad_pose.gd kit_with).
func fit_attachments(mask: int) -> void:
	if carried==null or held_id=="" or mask==_att_mask: return
	_att_mask = mask
	for c in carried.get_children():
		if str(c.name).begins_with("Att_"): c.queue_free()
	var base: Dictionary = SQUAD_POSE.kit_of(held_id,carried)
	gun_kit = base
	if mask==0: return
	var mounts := InteriorGunMounts.for_weapon(held_id,carried)
	var placed := {}
	for att: String in SQUAD_HOLDS.att_ids(mask):
		var t = InteriorGunMounts.mount_for(att,mounts)
		if t==null: continue
		var model := InteriorGunMounts.attachment_model(att)
		if model==null: continue
		model.name = "Att_"+att
		carried.add_child(model)
		model.transform = t
		quiet_small_shadows(model,.3,true)
		placed[att] = t
	gun_kit = SQUAD_POSE.kit_with(base,placed)

## 0.75: hurt: the flinch (which way they reel: -1..1; 1 struck from the front, -1 from behind); 0.84: how hard.
func squad_hit(side := 0.0, back := 1.0, amount := 8.0) -> void:
	if squad_pose!=null: squad_pose.hit(side,back,amount)

## 0.84: `n` shots arrived together (the team table comes 20 times a second; a fast gun fires two or three between):
## played out at the weapon's own rate.
func shots_fired(n: int) -> void:
	if n<=0: return
	if _shots_due==0 and _shot_wait<=0.0:
		fire_flash(held_kind=="rifle")
		n -= 1
		_shot_wait = _shot_gap
	_shots_due = mini(_shots_due+n,8)

func sound(stream: AudioStream, volume := -8.0) -> void:
	# (0.91: a short one as samples, scripts/quick_sound.gd: every shot a figure fired set up an Ogg decoder.)
	voice.stream = InteriorQuickSound.of(stream)
	voice.volume_db = volume
	voice.pitch_scale = randf_range(.91,1.07)
	voice.play()

## 0.40: a line of radio chatter, from where this survivor stands.
func say(stream: AudioStream) -> void:
	if talk==null or stream==null: return
	talk.stream = stream
	talk.play()

## 0.40: the shot seen from outside: a short flash and the report; 0.84: the flash at the gun's own muzzle (a light
## and a burst of flame), the kick through the body (squad_pose.gd), the report at the weapon's own pitch.
const FLASH_SHADER := "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;\nuniform float heat = 1.0;\nvoid fragment() {\n\tvec2 d = UV - vec2(.5);\n\tfloat r = length(d * vec2(1.0, 2.2));\n\tfloat a = smoothstep(.5, .05, r);\n\tALBEDO = mix(vec3(1.0, .42, .1), vec3(1.0, .93, .7), smoothstep(.35, .0, r)) * heat * a;\n}\n"
static var _flash_mat: ShaderMaterial
func fire_flash(rifle: bool) -> void:
	if flash==null:
		flash = OmniLight3D.new()
		flash.light_color = Color(1.0,.78,.45)
		flash.omni_range = 5.5
		flash.shadow_enabled = false
		add_child(flash)
		flash.position = Vector3(.12,1.35,-.55)
	var family := ""
	if squad_pose!=null and not squad_pose.spec.is_empty(): family = str(squad_pose.spec.family)
	var big := 1.0
	match family:
		"pistol","machine_pistol","smg_compact","smg": big = .7
		"pump","lever","break","auto_shotgun","bolt_heavy","hand_cannon": big = 1.45
		"bolt","dmr","battle_rifle","revolver": big = 1.2
	flash.light_energy = (6.0 if rifle else 4.0)*big
	flash.visible = true
	if squad_pose!=null: squad_pose.kick()
	if carried!=null and not gun_kit.is_empty() and carried.is_inside_tree():
		if _flash_mesh==null: _make_flash()
		var muzzle: Vector3 = (gun_kit.to_g as Transform3D).affine_inverse()*(gun_kit.muzzle as Vector3)
		var fwd := Vector3(0,0,1) if bool(gun_kit.handgun) else Vector3(0,0,-1)
		_flash_mesh.position = muzzle+fwd*.01
		_flash_mesh.basis = Basis.looking_at(fwd,Vector3.UP).rotated(fwd,randf()*TAU).scaled(Vector3.ONE*big*randf_range(.8,1.15))
		_flash_mesh.visible = true
		# (The Whisper and the Stormcrow: integral silencers, a faint flash.)
		var heat := .3 if held_id=="whisper_vss" or held_id=="stormcrow_oc14" or bool(gun_kit.get("quiet",false)) else 1.0
		(_flash_mesh.material_override as ShaderMaterial).set_shader_parameter("heat",heat)
		flash.global_position = carried.global_transform*muzzle
		flash.light_energy *= heat
	flash_time = .05
	# 0.88: the muzzle's flame, sparks and smoke, and the report near and far (scripts/gun_fx.gd).
	var gfx := InteriorGunFx.of(session.main) if session!=null and session.get("main")!=null else null
	if gfx!=null and held_id!="":
		var out_at: Vector3 = flash.global_position if carried!=null and not gun_kit.is_empty() else global_position+Vector3.UP*1.35
		gfx.shot(out_at,-global_basis.z,held_id,InteriorGunFx.figures(held_id) if not bool(gun_kit.get("quiet",false)) else {"volume":1.0})
		return
	var pitch := float(squad_pose.spec.get("pitch",1.0)) if squad_pose!=null else 1.0
	sound(preload("res://assets/audio/sfx/gun_shot.ogg"),(-2.0 if rifle else -5.0)+(2.0 if big>1.3 else 0.0))
	voice.pitch_scale = clampf(pitch*randf_range(.95,1.05)*(1.15 if rifle else 1.0),.45,1.6)

## The flame at the muzzle: two crossed cards along the bore and one across it, added light (no shadow, no depth).
func _make_flash() -> void:
	if _flash_mat==null:
		var sh := Shader.new()
		sh.code = FLASH_SHADER
		_flash_mat = ShaderMaterial.new()
		_flash_mat.shader = sh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# (Along the bore (-Z here): two cards, 0.17 long, 0.07 wide; across it: one 0.08 square.)
	var cards := [[Vector3(.035,0,0),Vector3(0,0,-.17),true],[Vector3(0,.035,0),Vector3(0,0,-.17),true],[Vector3(.04,0,0),Vector3(0,.08,0),false]]
	for card: Array in cards:
		var u: Vector3 = card[0]
		var v: Vector3 = card[1]
		var along: bool = card[2]
		var base := Vector3.ZERO if along else -v*.5
		var quad := [base-u,base+u,base+u+v,base-u+v]
		var uvs := [Vector2(0,.5),Vector2(1,.5),Vector2(1,1),Vector2(0,1)] if along else [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
		for i: int in [0,1,2,0,2,3]:
			st.set_uv(uvs[i])
			st.add_vertex(quad[i])
	_flash_mesh = MeshInstance3D.new()
	_flash_mesh.mesh = st.commit()
	_flash_mesh.material_override = (_flash_mat as ShaderMaterial).duplicate()
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	carried.add_child(_flash_mesh)

## 0.84: the empty cases out of the port (squad_pose.gd counts them: a shot, a pump or bolt stroke, a revolver's six):
## a few drawn as one MultiMesh, thrown, falling and lying a moment on the ground at the feet, then gone.
const BRASS_MAX := 12
const BRASS_LIFE := 2.2
static var _brass_mesh: Mesh
static var _shell_mesh: Mesh
var _brass_mm: MultiMeshInstance3D
var _brass: Array = []
func _throw_brass(n: int) -> void:
	if carried==null or gun_kit.is_empty() or not is_inside_tree() or not carried.is_inside_tree(): return
	var shell := false
	if squad_pose!=null: shell = str(squad_pose.spec.get("reload","")) in ["shells","break"]
	if _brass_mesh==null:
		_brass_mesh = _case_mesh(.0055,.026,Color(.78,.6,.28),.8)
		_shell_mesh = _case_mesh(.0115,.068,Color(.55,.1,.07),.1)
	var mesh: Mesh = _shell_mesh if shell else _brass_mesh
	if _brass_mm==null or _brass_mm.multimesh.mesh!=mesh:
		if _brass_mm!=null: _brass_mm.queue_free()
		_brass.clear()
		_brass_mm = MultiMeshInstance3D.new()
		_brass_mm.top_level = true
		# (Moved every drawn frame by script: no physics-tick interpolation for it.)
		_brass_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_brass_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = BRASS_MAX
		mm.visible_instance_count = 0
		_brass_mm.multimesh = mm
		add_child(_brass_mm)
		_brass_mm.global_transform = Transform3D.IDENTITY
	var port: Transform3D = carried.global_transform*(gun_kit.to_g as Transform3D).affine_inverse()
	var at: Vector3 = port*(gun_kit.eject as Vector3)
	var right: Vector3 = -port.basis.x.normalized()
	for i in n:
		var v := right*randf_range(1.6,2.6)+port.basis.y.normalized()*randf_range(1.2,2.0)-port.basis.z.normalized()*randf_range(.1,.6)
		if shell: v *= .6
		if _brass.size()>=BRASS_MAX: _brass.pop_front()
		_brass.append({"at": at, "v": v, "spin": Vector3(randf_range(-30,30),randf_range(-30,30),randf_range(-30,30)), "turn": Basis.from_euler(Vector3(randf()*TAU,randf()*TAU,0)), "age": 0.0})

## The cases in the air and on the ground: thrown, falling, a bounce, lying still, gone (no physics bodies).
func _brass_tick(delta: float) -> void:
	if _brass.is_empty(): return
	var floor_y := global_position.y+.006
	var mm := _brass_mm.multimesh
	var i := 0
	while i<_brass.size():
		var c: Dictionary = _brass[i]
		c.age = float(c.age)+delta
		if float(c.age)>BRASS_LIFE:
			_brass.remove_at(i)
			continue
		var at: Vector3 = c.at
		var v: Vector3 = c.v
		if at.y>floor_y or v.y>0.0:
			v.y -= 9.8*delta
			at += v*delta
			c.turn = (Basis.from_euler((c.spin as Vector3)*delta)*(c.turn as Basis)).orthonormalized()
			if at.y<=floor_y:
				at.y = floor_y
				v = Vector3(v.x*.3,-v.y*.25 if v.y<-1.5 else 0.0,v.z*.3)
				c.spin = (c.spin as Vector3)*.3
		c.at = at
		c.v = v
		i += 1
	mm.visible_instance_count = _brass.size()
	for k in _brass.size():
		var c: Dictionary = _brass[k]
		mm.set_instance_transform(k,Transform3D(c.turn,c.at))

static func _case_mesh(radius: float, length: float, colour: Color, metal: float) -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 6
	c.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = metal
	m.roughness = .4
	c.material = m
	return c

func flashlight(on: bool, pitch: float) -> void:
	if on and lamp == null:
		lamp = SpotLight3D.new()
		lamp.position = Vector3(.16,1.44,0)
		lamp.spot_range = 18
		lamp.spot_angle = 22
		lamp.light_energy = 3.0
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 30.0
		lamp.distance_fade_length = 10.0
		add_child(lamp)
	if lamp != null:
		lamp.visible = on
		lamp.rotation.x = pitch

func pose(clip: String) -> void:
	if dead: return
	if clip=="dual_1" and anim_name!=clip: sound(preload("res://assets/audio/zombies/attack_1.ogg"))
	# 0.78: every blow of the varied attacks is voiced (every peer sees the clip start).
	elif anim_name!=clip and (clip.begins_with("atk_") or clip in ["dual_heavy","special_attack","bz_pounce_rake","bz_bite","bz_double_swipe"]):
		sound(InteriorZombie._stream("attack_%d"%(1+randi()%2)),-5.0)
	if clip=="alert" and anim_name!=clip: sound(InteriorZombie._stream("scream_%d"%(1+randi()%3)),-2.0)
	if clip=="wall_impact" and anim_name!=clip and randf()<.5: sound(InteriorZombie._stream("growl_%d"%(1+randi()%3)),-7.0)
	# 0.74: one with clips of its own (the Berserker on all fours) plays them in place of the usual ones.
	if not clip_map.is_empty(): clip = clip_map.get(clip,clip)
	# A flinch played here a moment ago runs out before the host's own clip takes over.
	if Time.get_ticks_msec()<flinch_until and clip!=stun_clip: return
	var fresh := anim_name!=clip
	anim_name = clip
	if crowd!=null:
		if crowd.current()==clip or crowd.play(clip): return
		_crowd_leave("clip")
	if clips.current_animation != clip and clips.has_animation(clip):
		clips.play(clip)
		# (A blow starts at its beginning: the clip the last one ended on is not carried on from where it stopped.)
		if fresh and (clip.begins_with("atk_") or clip.begins_with("bz_") or clip.begins_with("dual")): clips.seek(0.0,not _manual)

## 0.40: where the host says it is now. Two updates apart give how fast it goes, carried on between them.
## `host_t` (0.94): when the host had it there, on its clock (NetClock): kept with the last few, and drawn between
## them a little behind the newest. Without one (or before two have come), the old way: chased and led a little.
func follow(at: Vector3, yaw: float, host_t := -1.0) -> void:
	if host_t>=0.0: _sample(at,yaw,host_t)
	var now := Time.get_ticks_msec()/1000.0
	if _last_goal_at>0.0:
		var gap := now-_last_goal_at
		if gap>.02 and gap<.5: goal_velocity = goal_velocity.lerp(((at-goal)/gap).limit_length(7.0),.6)
		if at.distance_to(goal)>3.0: goal_velocity = Vector3.ZERO
	if physics_interpolation_mode!=Node.PHYSICS_INTERPOLATION_MODE_OFF:
		# Drawn every frame from here: the engine's own tick-to-tick blend would hold it to the physics rate.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_last_goal_at = now
	goal_age = 0.0
	goal = at
	goal_yaw = yaw

## The clips and the skeleton advanced from here (`_animate`), or by themselves (a ragdoll must run by itself:
## the simulator only reaches the drawn mesh then; see docs/v38).
func _drive_by_hand(on: bool) -> void:
	if on==_manual or clips==null: return
	_manual = on
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if on else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	for r in _rigs: r.callback_mode_process = clips.callback_mode_process
	if skeleton!=null:
		skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if on else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	_anim_acc = 0.0

## 0.91: how many times a second the pose is worked out, by how big the figure is on the screen (its distance over the
## lens's zoom: through a 4x scope it counts four times nearer) and whether it is in view at all, not by frames (at 200
## frames a second a figure 40 m off was posed 67 times a second, and one behind the camera 50). Near and in view: every
## frame. Each time, its hit boxes (the bodies on its bones) take the new pose; they go wherever the figure goes between.
const POSE_HZ := [0.0, 60.0, 40.0, 24.0, 15.0]
var _pose_due := randf()*.05

func _animate(delta: float) -> void:
	# 0.98: drawn from the bake: nothing to pose here; a rate set on its clips (a Charger's charge) carried over.
	if crowd!=null:
		if clips.speed_scale!=crowd.rate: crowd.set_rate(clips.speed_scale)
		return
	# 0.51: not drawn (another floor of the school): the pose waits until it is.
	if not visible:
		_anim_acc = minf(_anim_acc+delta,.3)
		return
	_lod_wait -= delta
	if _lod_wait<=0.0:
		_lod_wait = .25
		var camera := get_viewport().get_camera_3d()
		if camera!=null:
			var zoom := maxf(.7673/maxf(tan(deg_to_rad(camera.fov)*.5),.02),1.0)
			var d := camera.global_position.distance_to(global_position)/zoom
			var seen := d<4.0 or camera.is_position_in_frustum(global_position+Vector3.UP) or camera.is_position_in_frustum(global_position+Vector3.UP*.2) or camera.is_position_in_frustum(global_position+Vector3.UP*1.8)
			anim_step = (0 if d<14.0 else (1 if d<28.0 else (2 if d<50.0 else 3))) if seen else 4
	_anim_acc += delta
	if anim_step>0:
		_pose_due -= delta
		if _pose_due>0.0: return
		_pose_due = maxf(_pose_due+1.0/float(POSE_HZ[anim_step]),0.0)
	clips.advance(_anim_acc)
	if skeleton!=null: skeleton.advance(_anim_acc)
	for r in _rigs: r.advance(_anim_acc)
	_anim_acc = 0.0

## 0.97: clips `rig` posed with this figure from now on (by hand with it, by themselves when it is).
func add_rig(rig: AnimationPlayer) -> void:
	_rigs.append(rig)
	rig.callback_mode_process = clips.callback_mode_process if clips!=null else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE

func _process(delta: float) -> void:
	if _hits_ask or _hits_awake>0: _hits_tick()
	if flash!=null and flash.visible:
		flash_time -= delta
		if flash_time<=0:
			flash.visible = false
			if _flash_mesh!=null: _flash_mesh.visible = false
	# 0.84: shots that came together, at the gun's rate; the cases the pose says are out.
	if _shot_wait>0.0: _shot_wait -= delta
	if _shots_due>0 and _shot_wait<=0.0:
		_shots_due -= 1
		_shot_wait = _shot_gap
		fire_flash(held_kind=="rifle")
	if squad_pose!=null and squad_pose.cases_due>0:
		_throw_brass(mini(squad_pose.cases_due,6))
		squad_pose.cases_due = 0
	_brass_tick(delta)
	if _manual and not dead: _animate(delta)
	if dead or not replicated: return
	if physics_interpolation_mode!=Node.PHYSICS_INTERPOLATION_MODE_OFF:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	goal_age += delta
	if _samples.size()>=2 and NetClock.ok:
		# 0.94: where the host had it at the moment drawn (NetClock.DELAY behind its newest word), between the two
		# samples either side; the small chase left only takes up corrections.
		var at: Array = _sample_at(NetClock.render_t())
		position = position.lerp(at[0],1.0-exp(-45*delta))
		rotation.y = lerp_angle(rotation.y,float(at[1]),1.0-exp(-30*delta))
		return
	var ahead := goal+goal_velocity*minf(goal_age,.12)
	position = position.lerp(ahead,1.0-exp(-18*delta))
	rotation.y = lerp_angle(rotation.y,goal_yaw,1.0-exp(-14*delta))

## 0.94: the host's last few words on where this is: [host seconds, place, yaw], oldest first.
var _samples: Array = []
const SAMPLES := 10

func newest_t() -> float: return float(_samples[-1][0]) if not _samples.is_empty() else -1.0

func _sample(at: Vector3, yaw: float, host_t: float) -> void:
	if not _samples.is_empty():
		var last: Array = _samples[-1]
		if host_t<=float(last[0]):
			# An older one come late is left out; a clock gone back a long way (a new game) starts again.
			if host_t<float(last[0])-1.0: _samples.clear()
			else: return
		# A jump (a teleport, a respawn): drawn there at once, not slid across.
		elif at.distance_to(last[1])>4.0: _samples.clear()
	_samples.append([host_t,at,yaw])
	if _samples.size()>SAMPLES: _samples.pop_front()

## Place and yaw at host time `t`: between the samples either side; past the newest, on along its way a little
## (at most .15 s, then held); before the oldest, the oldest.
func _sample_at(t: float) -> Array:
	var n := _samples.size()
	var first: Array = _samples[0]
	if t<=float(first[0]): return [first[1],float(first[2])]
	var last: Array = _samples[n-1]
	if t<=float(last[0]):
		for i in range(n-1,0,-1):
			var a: Array = _samples[i-1]
			if t>=float(a[0]):
				var b: Array = _samples[i]
				var k := clampf((t-float(a[0]))/maxf(float(b[0])-float(a[0]),.001),0.0,1.0)
				return [(a[1] as Vector3).lerp(b[1],k),lerp_angle(float(a[2]),float(b[2]),k)]
	var prev: Array = _samples[n-2]
	var v: Vector3 = ((last[1] as Vector3)-(prev[1] as Vector3))/maxf(float(last[0])-float(prev[0]),.001)
	if v.length()>9.0: v = Vector3.ZERO
	return [(last[1] as Vector3)+v*minf(t-float(last[0]),.15),float(last[2])]

func _physics_process(delta: float) -> void:
	# The dead stay ragdolls for good: every body keeps its physics (rounds and feet still move them).
	if dead: return
	# How fast it is going as drawn: a ragdoll carries it on.
	_seen_velocity = _seen_velocity.lerp((global_position-_seen_at)/maxf(delta,.001),.35)
	_seen_at = global_position

# ---------------------------------------------------------------- hits

func hit_rids() -> Array[RID]:
	var out: Array[RID] = []
	for body: PhysicalBone3D in bodies.values(): out.append(body.get_rid())
	return out

func alive() -> bool: return (infected or fighter) and not dead

## 0.88 (Survive the Night PvP): a survivor rounds land on: the infected's own hit boxes, on their own body; who they are
## on the team table; nothing is decided here (the host weighs the hit).
var fighter := false
var member_id := 0
var fighter_marks: Array = []
func arm(id: int) -> void:
	if fighter or skeleton==null: return
	fighter = true
	member_id = id
	sim = InteriorZombie.build_ragdoll(skeleton,self,bodies,HIT_BONES)
	_hits_ask = InteriorZombie.lazy_hits
	# (0.97: a survivor's own pose (squad_pose) comes before the simulator in its skeleton: it keeps the simulator on.)
	_hits_keep = true
	# (A limb can come off one of them once they are down.)
	_sever_mod = InteriorZombieGore.Sever.new()
	_sever_mod.name = "Severed"
	skeleton.add_child(_sever_mod)
	for mesh in _meshes:
		if mesh is MeshInstance3D and (mesh as MeshInstance3D).skin!=null: (mesh as MeshInstance3D).layers = 1 | 2 | InteriorZombie.RENDER_LAYER

## The side's colours: a band round both upper arms and one round the head, in the team's own cloth.
## 0.91: the three bands are one small mesh skinned to those three bones (the same rings, where they were), drawn once a
## figure with one material a side: three meshes on three bone attachments each, a material each figure, were most of
## a millisecond of every frame in a 12 v 12 match. A limb taken off takes its band with it, as before.
static var _band_mats := {}
func wear_band(colour: Color) -> void:
	if skeleton==null: return
	for old in fighter_marks:
		if is_instance_valid(old): old.queue_free()
	fighter_marks.clear()
	var m: StandardMaterial3D = _band_mats.get(colour.to_html())
	if m==null:
		m = StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = .85
		m.emission_enabled = true
		m.emission = colour
		m.emission_energy_multiplier = .12
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_band_mats[colour.to_html()] = m
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	# (On the body's own skin when it binds those bones; else on a skin of their own.)
	var skin := Skin.new()
	var own := true
	if _skin!=null:
		var found := 0
		for i in _skin.get_bind_count():
			if str(_skin.get_bind_name(i)) in ["upper_arm.L","upper_arm.R","head"]: found += 1
		if found==3:
			skin = _skin
			own = false
	var seg := 14
	# (The arms' are a little wider than the three rings were: on the arm itself, as the skin is, they sat inside the
	# sleeve; on the attachments they had stood off the arm, held up to the gun.)
	for spec in [["upper_arm.L",.08,.075,.13],["upper_arm.R",.08,.075,.13],["head",.117,.036,.118]]:
		var bi := skeleton.find_bone(str(spec[0]))
		if bi<0: continue
		var rest := skeleton.get_bone_global_rest(bi)
		var bind := -1
		if own:
			bind = skin.get_bind_count()
			skin.add_named_bind(str(spec[0]),rest.affine_inverse())
		else:
			for i in skin.get_bind_count():
				if str(skin.get_bind_name(i))==str(spec[0]): bind = i
			rest = skin.get_bind_pose(bind).affine_inverse()
		var r := float(spec[1])
		var h := float(spec[2])
		var y := float(spec[3])
		var base := verts.size()
		for k in seg+1:
			var a := TAU*k/seg
			var n := Vector3(sin(a),0,cos(a))
			for top in [false,true]:
				verts.append(rest*Vector3(n.x*r,y+(h*.5 if top else -h*.5),n.z*r))
				nrms.append((rest.basis*n).normalized())
				uvs.append(Vector2(float(k)/seg,0.0 if top else 1.0))
				bones.append_array([bind,0,0,0])
				weights.append_array([1.0,0.0,0.0,0.0])
		for k in seg:
			var q := base+k*2
			idx.append_array([q,q+2,q+1,q+1,q+2,q+3])
	if verts.is_empty(): return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var ring := MeshInstance3D.new()
	ring.name = "Bands"
	ring.mesh = mesh
	ring.skin = skin
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(ring)
	ring.skeleton = ring.get_path_to(skeleton)
	fighter_marks.append(ring)

## The local gun's round landed on `body` (scripts/gun.gd `_land`). Blood and the jerk now, on this peer; the host
## decides what the hit does.
func shot(body: Node, point: Vector3, dir: Vector3, damage: float, knock: float, _weapon: String, _sever := -1.0) -> void:
	if not infected and not fighter: return
	if not is_instance_valid(body) or not is_inside_tree(): return
	var bone := str(body.get_meta("bone","chest"))
	var way := dir.normalized()
	var dealt := damage*float((InteriorZombie.BODIES.get(bone,[0,0,0,0,0,1.0]) as Array)[5])
	var tear := (_sever if _sever>=0.0 else damage*.5)
	if dead:
		nudge(body as PhysicalBone3D,point,way,knock)
		bleed(body as Node3D,point,way,dealt*.5,false)
		# 0.41: the dead come apart too: the host keeps the count (the decor dead only here).
		if session!=null:
			if key<=-100 or fighter: session.mission.tear(self,bone,way,knock,tear)
			else: session.report_corpse_hit(key,bone,point,way,knock,tear)
		return
	if fighter:
		if session!=null and session.mission!=null and session.mission.has_method("fighter_shot"): session.mission.fighter_shot(self,body as Node3D,bone,point,way,dealt,knock,tear,_weapon)
		return
	# 0.93 (Survive): a round off an iron helmet: sparks and a ring, no blood; the host says it did nothing.
	if bone=="head" and has_meta("sv_iron"):
		var fx := InteriorGunFx.of(session.main) if session!=null else null
		if fx!=null: fx.impact(point,-way,"metal",1.3)
		flinch(way,knock*.35,"chest")
		if session!=null: session.report_hit(key,bone,point,way,dealt,knock,0.0)
		return
	bleed(body as Node3D,point,way,dealt,bone=="head")
	flinch(way,knock,bone)
	if session!=null: session.report_hit(key,bone,point,way,dealt,knock,tear)

## Blood out of the far side, a spot on the body, a drip from the wound.
func bleed(body: Node3D, point: Vector3, way: Vector3, dealt: float, head: bool) -> void:
	if session==null: return
	var blood = session.blood()
	if blood==null: return
	# 0.98: a wound hangs on its bones: drawn whole from now on, its hit boxes where it is drawn and kept posed (0.97 let
	# the simulator rest 1.5 s after the last look, and a wound on a resting arm stopped following it).
	if not dead:
		if crowd!=null: _crowd_leave("wound")
		if _hits_lazy:
			tell_hits()
			_hits_keep = true
	blood.wound(self,body,point,way,dealt,head)
	if body!=null and is_instance_valid(body): blood.mark_wound(self,body,point,way,InteriorZombie.RENDER_LAYER)
	if body!=null and is_instance_valid(body) and dealt>10:
		blood.bleed(body,body.global_transform.affine_inverse()*point,body.global_basis.inverse()*-way,clampf(dealt/14.0,1.2,4.0),randf_range(4.0,8.0),false)

## Jerked back by a hit, where everyone can see it: the clip for where it came from. The host's own push follows.
func flinch(way: Vector3, knock: float, bone := "chest") -> void:
	if dead: return
	if crowd!=null: _crowd_leave("flinch")
	var local := global_basis.inverse()*way
	var clip: String = REELS.front if local.z>0.0 else REELS.back
	if knock>140.0: clip = REELS.heavy
	elif knock<70.0 and bone!="head" and randf()<.4: clip = REELS.small
	if not clip_map.is_empty(): clip = clip_map.get(clip,clip)
	if not clips.has_animation(clip): clip = "hit_front"
	stun_clip = clip
	flinch_until = Time.get_ticks_msec()+int(InteriorZombie.CLIP_TIME.get(clip,.5)*700.0)
	anim_name = clip
	clips.play(clip,.06)
	clips.seek(0.0,not _manual)
	if replicated:
		# A step back at once; the host's own push arrives with the next update.
		position += Vector3(way.x,0,way.z).normalized()*clampf(knock/MASS*.05,.02,.16)
	if randf()<.5: sound(InteriorZombie._stream("hurt_%d"%(1+randi()%2)),-6.0)

## Host: what a hit does to how it moves. Rounds arriving in the same physics frame add up.
func knock_back(way: Vector3, knock: float) -> void:
	var frame := Engine.get_physics_frames()
	if frame!=hit_frame:
		hit_frame = frame
		hit_sum = 0.0
	hit_sum += knock
	shove = (shove+Vector3(way.x,0,way.z).normalized()*knock/MASS*.55).limit_length(4.2)
	if hit_sum>=420.0 and stun<1.0:
		# Buckshot close up: off its feet, then up again.
		stun = 2.1
		stun_clip = "knockdown"
		vault_time = -1.0
	elif hit_sum>=140.0 and stun<.6:
		stun = .75
		stun_clip = REELS.heavy
	elif stun<.3:
		stun = .38
		stun_clip = REELS.front if (global_basis.inverse()*way).z>0.0 else REELS.back
	asleep = false

## A round into one already lying there.
func nudge(body: PhysicalBone3D, point: Vector3, way: Vector3, knock: float) -> void:
	if body==null or not is_instance_valid(body): return
	body.apply_impulse(way*minf(knock*.1,body.mass*2.6),point-body.global_position)
	# 0.43: rounds landing in one instant add up; a heavy blow throws the corpse (InteriorZombie.blow).
	var frame := Engine.get_physics_frames()
	if frame!=_dead_frame:
		_dead_frame = frame
		_dead_push = Vector3.ZERO
		_dead_thrown = false
	_dead_push += way*knock
	if not _dead_thrown and _dead_push.length()>=InteriorZombie.BLOW_FROM:
		_dead_thrown = true
		InteriorZombie.blow(bodies.values(),_dead_push,_dead_push.length()*.8,body)

var _dead_frame := -1
var _dead_push := Vector3.ZERO
var _dead_thrown := false

## Dead: the bodies take it from the clips, pushed the way the last round went.
## 0.97 (swarms, Survive and PvP): this figure's hit boxes are STATIC in Jolt and moved only when something is about to
## look for them, not with every step and pose. Asleep they wait far under the world (no line can meet them where the
## figure used to be) and, if nothing hangs on them (`_hits_keep`), the bone simulator rests too: nothing sets them to
## every pose. `tell_hits` (from InteriorZombie.hits_near_line, and from anything about to read where a bone is) puts
## them where it is drawn now, from the skeleton's own pose, exactly as the simulator would (`hits_pose`), and has them
## follow every move and pose, as before, for HITS_AWAKE_MS after the last call. A big one (the Boss Flyer, the Titan)
## keeps them moved every step: its boxes reach further than NEAR_REACH. Off: as they were.
func set_lazy_hits(on: bool) -> void:
	if sim==null or on==_hits_lazy or (on and dead): return
	if not on: tell_hits()
	_hits_lazy = on
	_hits_awake = 0
	if on: collision_layer |= InteriorZombie.HIT_NEAR
	else: collision_layer &= ~InteriorZombie.HIT_NEAR
	for body: PhysicalBone3D in bodies.values():
		var rid := body.get_rid()
		if on:
			PhysicsServer3D.body_set_mode(rid,PhysicsServer3D.BODY_MODE_STATIC)
		else:
			# (In place while still STATIC, which moves it at once; then the bone simulator's KINEMATIC again.)
			PhysicsServer3D.body_set_state(rid,PhysicsServer3D.BODY_STATE_TRANSFORM,body.global_transform)
			PhysicsServer3D.body_set_mode(rid,PhysicsServer3D.BODY_MODE_KINEMATIC)
			body.set_notify_transform(true)
	if on: _hits_sleep()

## Where the bone simulator puts `body` for the pose the skeleton has now (PhysicalBone3D.reset_to_rest_position).
func hits_pose(body: PhysicalBone3D) -> Transform3D:
	if crowd!=null: return (skeleton.global_transform*crowd.bone(body.get_bone_id())*body.body_offset).orthonormalized()
	return (skeleton.global_transform*skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset).orthonormalized()

## 0.97: a line is about to be cast near this figure, or something is about to read where its bones are: its hit boxes
## where it is drawn now, and kept there (moved with it, set to every pose) for a while.
func tell_hits() -> void:
	if not _hits_lazy or dead: return
	# 0.98: drawn from the bake: its boxes put where the drawn body is at this moment, from the bake (never followed:
	# every line near it asks again; told once a step and a frame unless it has moved since, as the pose does not change
	# between).
	if crowd!=null:
		var key := Engine.get_physics_frames()*4096+(Engine.get_process_frames()&4095)
		var at := skeleton.global_transform
		if key!=_told_key or at!=_told_at:
			_told_key = key
			_told_at = at
			# (Asleep, the bone simulator rests, and a resting simulator leaves its bodies on no layer at all (Godot's
			# PhysicalBone3D): put back on their own here, STATIC and moved only by us, the simulator left resting.)
			var wake := _hits_awake==0 and not sim.active
			for body: PhysicalBone3D in bodies.values():
				var t := hits_pose(body)
				body.global_transform = t
				var rid := body.get_rid()
				if wake:
					PhysicsServer3D.body_set_collision_layer(rid,body.collision_layer)
					PhysicsServer3D.body_set_collision_mask(rid,body.collision_mask)
				PhysicsServer3D.body_set_state(rid,PhysicsServer3D.BODY_STATE_TRANSFORM,t)
		_hits_awake = Time.get_ticks_msec()+HITS_AWAKE_MS
		return
	if _hits_awake==0:
		var fresh := not sim.active
		# (The simulator back on: its hit boxes KINEMATIC again with their own layer; made STATIC once more below.)
		if fresh: sim.active = true
		for body: PhysicalBone3D in bodies.values():
			var rid := body.get_rid()
			if fresh:
				body.global_transform = hits_pose(body)
				PhysicsServer3D.body_set_mode(rid,PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_state(rid,PhysicsServer3D.BODY_STATE_TRANSFORM,body.global_transform)
			body.set_notify_transform(true)
	_hits_awake = Time.get_ticks_msec()+HITS_AWAKE_MS

func _hits_sleep() -> void:
	var park := Transform3D(Basis.IDENTITY,HITS_PARK)
	_told_key = -1
	for body: PhysicalBone3D in bodies.values():
		body.set_notify_transform(false)
		PhysicsServer3D.body_set_state(body.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,park)
	if not _hits_keep and sim.active: sim.active = false

func _hits_tick() -> void:
	if _hits_ask:
		_hits_ask = false
		var size := skeleton.global_basis.get_scale().y if skeleton!=null else 1.0
		if InteriorZombie.lazy_hits and size<1.3: set_lazy_hits(true)
		_crowd_try()
	elif Time.get_ticks_msec()>_hits_awake:
		_hits_awake = 0
		if _hits_lazy and not dead: _hits_sleep()

## 0.98: into the crowd, if nothing about it needs its skeleton: Survive the Night's infected (its hit boxes lazy), no
## other clips posed with it (the Flyer's wings), nothing fixed to its bones (a helmet, a club, a bag), every clip it
## plays baked. Kept whole otherwise, as before.
func _crowd_try() -> void:
	if crowd!=null or not crowd_ok or dead or not infected or fighter or not _hits_lazy or _hits_keep or skeleton==null or sim==null: return
	if not _rigs.is_empty() or squad_pose!=null or has_meta("no_ragdoll") or not CROWD_BODY.available(): return
	for c in skeleton.get_children():
		if c is BoneAttachment3D: return
	var skinned: Array = []
	for g in _meshes:
		if not is_instance_valid(g) or not g.is_visible_in_tree(): continue
		# (A second pass over the body, the burrower's mud, is not skinned by the bake: kept whole.)
		if g is MeshInstance3D and (g as MeshInstance3D).skin!=null and g.get_parent()==skeleton and (g as MeshInstance3D).material_overlay==null: skinned.append(g)
		else: return
	if skinned.is_empty(): return
	var anim = CROWD_ANIM.shared()
	for c in clip_map.values():
		if not anim.has(str(c)): return
	var clip := str(clips.current_animation) if str(clips.current_animation)!="" else anim_name
	if not anim.has(clip): return
	var body = CROWD_BODY.new()
	if body.enter(skeleton,skinned,clip,clips.current_animation_position if str(clips.current_animation)!="" else 0.0,clips.speed_scale): crowd = body

## 0.98: out of the crowd for good: its AnimationPlayer carries on from the clip and moment the crowd was at (the
## skeleton set to that pose at once), its hit boxes put where it is drawn by the skeleton again.
func _crowd_leave(why := "") -> void:
	if crowd==null: return
	var at: Array = crowd.leave(why)
	crowd = null
	var clip := str(at[0])
	if clips.has_animation(clip):
		var a := clips.get_animation(clip)
		var t := float(at[1])
		t = fposmod(t,a.length) if a.loop_mode!=Animation.LOOP_NONE else clampf(t,0.0,a.length)
		clips.play(clip,0.0)
		clips.seek(t,true)
	_anim_acc = 0.0
	_pose_due = 0.0
	if _hits_lazy and not dead:
		# (Asleep or told from the bake: told again from the skeleton, the simulator back on.)
		_hits_awake = 0
		_hits_sleep()

## As AnimationPlayer.is_playing() (false once a clip that does not loop has ended), drawn whole or from the bake.
func clip_playing() -> bool:
	return crowd.playing() if crowd!=null else clips.is_playing()

func go_limp(push: Vector3, bone := "chest") -> void:
	if dead: return
	# 0.98: whole again first: the skeleton in the pose it is drawn in, for the ragdoll to start from.
	if crowd!=null: _crowd_leave("death")
	# 0.97: the hit boxes back where it is drawn and moved with it, for the ragdoll to start from.
	if _hits_lazy: set_lazy_hits(false)
	dead = true
	_drive_by_hand(false)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	if caption!=null: caption.hide()
	# (0.86: Survive the Night's Titan is drawn four times a man's size, which its bodies cannot be: it goes down by its
	# own clip, slowly, where it stands. Its hit boxes stay on the drawn body.)
	if sim==null or has_meta("no_ragdoll"):
		clips.play("death_fwd")
		return
	clips.pause()
	sim.influence = 1.0
	sim.physical_bones_start_simulation()
	var carry_on := Vector3(_seen_velocity.x,0,_seen_velocity.z).limit_length(4.0)
	# 0.41: a head shot takes the legs out from under it where it stands; anything else goes the way the rounds went.
	var head := bone=="head"
	var share := (push*(.12 if head else .28)).limit_length(MASS*3.0)
	for body: PhysicalBone3D in bodies.values():
		body.linear_velocity = carry_on
		body.apply_central_impulse(share*body.mass/MASS)
		# The dead lie on tables and sandbags (layer 4), not through them.
		body.collision_mask = 2 | 4
	var struck := bodies.get(bone) as PhysicalBone3D
	if struck!=null: struck.apply_central_impulse(push.normalized()*minf(push.length()*.1,struck.mass*2.6))
	var chest := bodies.get("chest") as PhysicalBone3D
	if chest!=null: chest.apply_central_impulse(Vector3(randf_range(-1,1),-.6 if head else 0.0,randf_range(-1,1))*chest.mass*.35)
	# 0.43: buckshot up close, the sniper, a grenade: thrown (the host sends the hit sum x 1.9).
	InteriorZombie.blow(bodies.values(),push,push.length()/1.9,struck)
	if head:
		for leg in ["shin.L","shin.R"]:
			var shin := bodies.get(leg) as PhysicalBone3D
			if shin!=null: shin.apply_central_impulse(-global_basis.z*shin.mass*.9)
	get_tree().create_timer(randf_range(.42,.6),false).timeout.connect(_thud)
	# A hand or a foot may still jerk once or twice.
	if randf()<.55 and not severed.has("head"):
		for k in 1+randi()%3:
			get_tree().create_timer(randf_range(.9,3.4),false).timeout.connect(_twitch)

func _twitch() -> void:
	if not is_inside_tree(): return
	var names := ["forearm.L","forearm.R","shin.L","shin.R","hand.L","hand.R","head"]
	var body := bodies.get(names[randi()%names.size()]) as PhysicalBone3D
	if body!=null and is_instance_valid(body):
		body.apply_central_impulse(Vector3(randf_range(-1,1),randf_range(.2,1.0),randf_range(-1,1))*body.mass*randf_range(.5,1.1))

func _thud() -> void:
	if not is_inside_tree(): return
	var blood = session.blood() if session!=null else null
	var hips := bodies.get("hips") as PhysicalBone3D
	var at := hips.global_position if hips!=null else global_position
	if blood!=null:
		blood.thud(at)
		get_tree().create_timer(1.4,false).timeout.connect(func():
			if is_inside_tree() and blood!=null: blood.pool(hips.global_position if is_instance_valid(hips) else at))

## Where it lies.
func where() -> Vector3:
	var hips := bodies.get("hips") as PhysicalBone3D
	return hips.global_position if dead and hips!=null else global_position

# ---------------------------------------------------------------- the host moves it

## 0.41: what it does about everything between it and `target`. `underfoot` is where the dead lie (hips). Returns
## true when it lands a blow.
## 0.50: `strike` false when `target` is only a point on the way (a stair in the school): no stopping to attack it.
const SEARCH_US := 3000
## 0.97 (`--tick-profile`, tests): the time the infected's own slides took (`_slide`), summed (µs) with their count.
static var slide_prof := "--tick-profile" in OS.get_cmdline_user_args()
static var slide_us := 0
static var slide_n := 0
func _slide() -> void:
	if not slide_prof:
		move_and_slide()
		return
	var t := Time.get_ticks_usec()
	move_and_slide()
	slide_us += Time.get_ticks_usec() - t
	slide_n += 1
func chase(delta: float, target: Vector3, nav: InteriorZombieNav, can_search: bool, underfoot: Array, strike := true) -> bool:
	attack_wait = maxf(0,attack_wait-delta)
	nav_wait -= delta
	trip_wait -= delta
	bash_wait -= delta
	# Pushed by rounds: it goes where they drive it before it goes anywhere itself.
	shove = shove.lerp(Vector3.ZERO,1.0-exp(-5.5*delta))
	if stun>0.0:
		# (0.78: knocked off a blow: it is not finished.)
		swing = ""
		stun -= delta
		var down := stun_clip=="knockdown"
		pose("getup" if down and stun<.95 else stun_clip)
		velocity.x = shove.x
		velocity.z = shove.z
		velocity.y = minf(0,velocity.y)-16*delta
		_slide()
		stalled = 0.0
		return false
	if vault_time >= 0:
		# Over the top: hands down, a leg up, and the drop on the far side; it does not always land well.
		vault_time += delta
		var t := clampf(vault_time/vault_dur,0,1)
		var lift := maxf(vault_top-vault_from.y+.18,.3)
		position = vault_from.lerp(vault_to,smoothstep(0.0,1.0,t))+Vector3.UP*sin(t*PI)*lift
		pose("launch" if t<.6 else "stagger_small")
		stalled = 0.0
		if t>=1.0:
			vault_time = -1
			velocity = Vector3.ZERO
			var roll := randf()
			if roll<.3+(.15 if speed>2.6 else 0.0):
				stun = 2.1
				stun_clip = "knockdown"
			elif roll<.65:
				stun = .62
				stun_clip = "stagger_small"
		return false
	var forward := Vector3(target.x-global_position.x,0,target.z-global_position.z).normalized()
	# The dead underfoot: a foot catches and it goes down, or nearly.
	if trip_wait<=0.0 and Vector2(velocity.x,velocity.z).length()>.8:
		for at: Vector3 in underfoot:
			if Vector2(at.x-global_position.x,at.z-global_position.z).length()<.55 and absf(at.y-global_position.y)<.8:
				trip_wait = 3.0
				if randf()<.4 or speed>2.7:
					stun = 2.1
					stun_clip = "knockdown"
				else:
					stun = .62
					stun_clip = "stagger_small"
				return false
	var space := get_world_3d().direct_space_state
	# 0.78: a blow under way is seen through (a lunge steps in a little; what it hits is the host's to say).
	if swing!="":
		velocity = Vector3(forward.x,0,forward.z)*(.7 if swing_t<swing_hit and global_position.distance_to(target)>.9 else 0.0)+Vector3(shove.x,0,shove.z)
		velocity.y = minf(0,velocity.y)-16*delta
		_slide()
		rotation.y = lerp_angle(rotation.y,atan2(-forward.x,-forward.z),1.0-exp(-(8.0 if swing_t<swing_hit else 3.0)*delta))
		stalled = 0.0
		return _swing_on(delta)
	if strike and global_position.distance_to(target)<reach:
		var low_ray := PhysicsRayQueryParameters3D.create(position+Vector3.UP*.62,target+Vector3.UP*.62,2|4)
		var high := PhysicsRayQueryParameters3D.create(position+Vector3.UP*1.2,target+Vector3.UP*1.2,2)
		if space.intersect_ray(low_ray).is_empty() and space.intersect_ray(high).is_empty():
			velocity = Vector3.ZERO
			rotation.y = lerp_angle(rotation.y,atan2(-forward.x,-forward.z),1.0-exp(-10*delta))
			if attack_wait<=0:
				attack_wait = attack_gap   # 0.59: half the attack speed (was 1.65 s)
				_start_swing()
				return _swing_on(0.0)
			# Between blows: grabbing at them, never standing still in front of them.
			if menace.is_empty(): pose("dual_1")
			elif not anim_name in menace or not clip_playing(): pose(pick_clip(menace))
			return false
	if not path.is_empty() and position.distance_to(path[0])<.55: path.remove_at(0)
	var aim := target if path.is_empty() else path[0]
	var direction := Vector3(aim.x-position.x,0,aim.z-position.z).normalized()
	# Nobody walks a straight line in this state: a lurch from side to side, worse the faster it goes.
	var now := Time.get_ticks_msec()*.001
	var side := direction.cross(Vector3.UP)
	direction = (direction+side*sin(now*(1.6+speed*.5)+_sway_phase)*sway).normalized()
	rotation.y = lerp_angle(rotation.y,atan2(-direction.x,-direction.z),1.0-exp(-9*delta))
	var pace := speed*(.55 if push_body!=null else 1.0)
	velocity.x = direction.x*pace+shove.x
	velocity.z = direction.z*pace+shove.z
	velocity.y = minf(0,velocity.y)-16*delta
	var before := position
	_slide()
	if not _wading.is_empty(): _unwade()
	# Loose things in the way get leaned on: one alone moves a table slowly, a crowd moves it fast.
	var leaning: RigidBody3D = null
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var other := hit.get_collider() as RigidBody3D
		# 0.57: a school chair or a classroom door (school_props.gd) is walked through, not leaned on (one lying on
		# the floor is met from above, the round foot of the capsule on its edge: kicked along all the same).
		if other!=null and other.has_meta("light_prop"):
			if -hit.get_normal().dot(direction)>=.25 or hit.get_position().y-global_position.y<.5: _shove_light(other,hit,direction,pace,delta)
			continue
		if other==null or -hit.get_normal().dot(direction)<.25: continue
		leaning = other
		other.sleeping = false
		var at := hit.get_position()
		other.apply_impulse(direction*210.0*delta,Vector3(at.x,other.global_position.y+.55,at.z)-other.global_position)
	if leaning!=null:
		_lean_grace = .45
		if leaning!=push_body:
			push_body = leaning
			push_time = 0.0
			push_from = leaning.global_position
		push_time += delta
		stalled = 0.0
		if bash_wait<=0.0:
			# Throws itself at it now and then.
			bash_wait = randf_range(1.1,2.3)
			stun = .5
			stun_clip = "wall_impact"
			leaning.apply_impulse(direction*randf_range(26.0,48.0),Vector3(0,.6,0))
			return false
		var patience := lerpf(3.6,.7,nerve)
		if push_time>patience:
			# Braced (it has hardly moved): over the top if there is somewhere to land.
			if leaning.global_position.distance_to(push_from)<.6 and try_vault(direction): return false
			push_time = 0.0
			push_from = leaning.global_position
		pose("walk_hurt")
		return false
	# Contact with what it leans on comes and goes frame to frame: it only lets go after a moment without it.
	if push_body!=null and is_instance_valid(push_body) and global_position.distance_to(push_body.global_position)<1.9:
		_lean_grace -= delta
		if _lean_grace>0.0:
			push_time += delta
			stalled = 0.0
			pose("walk_hurt")
			return false
	push_body = null
	push_time = 0.0
	if position.distance_to(before)<speed*delta*.35:
		stalled += delta
		_vault_look -= delta
		if stalled>.45 and _vault_look<=0.0:
			_vault_look = .25
			if try_vault(direction): return false
	else:
		stalled = maxf(0,stalled-delta*.4)
	# 0.48: pressed against something too long (no way over it): back off to a waypoint a few links away from
	# where it is pushing, then look again from there (scripts/waypoints.gd).
	if stalled>2.0 and nav.waypoints!=null:
		var off := nav.waypoints.detour(position,position+direction*3.0)
		if off.is_finite():
			path = PackedVector3Array([off])
			nav_wait = 2.2
			stalled = 0.0
	if can_search and nav_wait<=0 and (stalled>.12 or not path.is_empty()):
		# 0.77: at most SEARCH_US of a tick, as the squad AI's and the doctors' searches (0.67/0.69): a runner's way
		# across the Rip Room's tall rooms (a search to the goal, then along the waypoints) was 15-34 ms in one tick.
		# Out of time it keeps the way it has and looks again shortly; what the search read of the ground stays read.
		nav.search_aborted = false
		nav.search_deadline = Time.get_ticks_usec()+SEARCH_US
		var found: PackedVector3Array = nav.path(position,target)
		nav.search_deadline = 0
		if nav.search_aborted:
			nav.search_aborted = false
			nav_wait = .25
		else:
			path = found
			nav_wait = 1.1
	pose("run_hurt" if speed>2.5 else "walk_hurt")
	return false

## Something low in front (a table, sandbags, a counter): is there a top to get a hand on and ground beyond to drop
## to? Starts the vault if so. Two tables deep leave nowhere to land, and it has to push instead.
## 0.78: a blow chosen from its kind's attacks and begun.
func _start_swing() -> void:
	swing = pick_clip(attacks if not attacks.is_empty() else ["dual_1"])
	_last_swing = swing
	var real: String = str(clip_map.get(swing,swing))
	var facts: Dictionary = attack_facts().get(swing,attack_facts().get(real,{}))
	swing_len = clips.get_animation(real).length if clips.has_animation(real) else .5
	swing_hit = clampf(float(facts.get("hit",swing_len*.5)),.05,swing_len)
	swing_t = 0.0
	_swing_done = false
	anim_name = ""
	pose(swing)

## The blow going on: true the moment it lands.
func _swing_on(delta: float) -> bool:
	swing_t += delta*anim_rate
	if anim_name!=str(clip_map.get(swing,swing)): pose(swing)
	var landed := false
	if not _swing_done and swing_t>=swing_hit:
		_swing_done = true
		landed = true
	if swing_t>=swing_len: swing = ""
	return landed

func try_vault(dir: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var base := global_position
	var knee := space.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*.42,base+Vector3.UP*.42+dir*.95,2|4))
	if knee.is_empty(): return false
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*1.4,base+Vector3.UP*1.4+dir*1.4,2|4)).is_empty(): return false
	var probe: Vector3 = knee.position+dir*.14
	var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe+Vector3.UP*1.5,probe+Vector3.DOWN*.1,2|4))
	var top: float = top_hit.position.y if not top_hit.is_empty() else base.y+.8
	if top-base.y>1.15: return false
	var fit := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .24
	capsule.height = 1.4
	fit.shape = capsule
	fit.collision_mask = 2|4
	for out_to in [1.2,1.55,1.9]:
		var land: Vector3 = base+dir*out_to
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(land+Vector3.UP*1.6,land+Vector3.DOWN*.6,2|4))
		if down.is_empty() or (down.normal as Vector3).y<.7 or down.collider is RigidBody3D: continue
		if absf((down.position as Vector3).y-base.y)>.45: continue
		fit.transform = Transform3D(Basis.IDENTITY,(down.position as Vector3)+Vector3.UP*.93)
		if not space.intersect_shape(fit,1).is_empty(): continue
		vault_from = position
		vault_to = (down.position as Vector3)+Vector3.UP*.02
		vault_top = top
		vault_dur = randf_range(.8,1.15)+(top-base.y)*.35
		vault_time = 0.0
		push_body = null
		return true
	return false

## Not hunting yet (host): asleep where it lay, eating, or wandering about one spot.
const STILL_CHECK := 8
## 0.81 (host, each tick before `idle`): no other figure within a step or two of it.
var alone := false
static var _no_still := "--no-still-skip" in OS.get_cmdline_user_args()
func idle(delta: float) -> void:
	shove = shove.lerp(Vector3.ZERO,1.0-exp(-5.5*delta))
	if stun>0.0:
		stun -= delta
		pose(stun_clip)
		return
	velocity.y = minf(0,velocity.y)-16*delta
	match idle_mode:
		"feed":
			velocity.x = shove.x
			velocity.z = shove.z
			pose("devour")
		"wander":
			wander_wait -= delta
			if wander_wait>0.0 or not wander_goal.is_finite():
				velocity.x = shove.x
				velocity.z = shove.z
				pose("idle_look" if int(wander_wait*.5)%2==0 else "idle_hurt")
				if wander_wait<=0.0:
					var angle := randf()*TAU
					wander_goal = home+Vector3(cos(angle),0,sin(angle))*randf_range(1.0,3.6)
			else:
				var d := Vector3(wander_goal.x-position.x,0,wander_goal.z-position.z)
				if d.length()<.3 or stalled>1.5:
					wander_goal = Vector3.INF
					wander_wait = randf_range(2.0,6.0)
					stalled = 0.0
				else:
					var dir := d.normalized()
					rotation.y = lerp_angle(rotation.y,atan2(-dir.x,-dir.z),1.0-exp(-4*delta))
					velocity.x = dir.x*.75+shove.x
					velocity.z = dir.z*.75+shove.z
					pose("walk_hurt")
		"march":
			# 0.52: one of a horde going through: point to point at a shuffle, not hunting anyone, then it stops
			# where the last point is and stands there (`march_then`) until something wakes it.
			if march_i>=march.size():
				idle_mode = march_then
				home = position
				wander_wait = randf_range(1.0,5.0)
				velocity.x = shove.x
				velocity.z = shove.z
				pose("idle_hurt")
			else:
				var d := Vector3(march[march_i].x-position.x,0,march[march_i].z-position.z)
				if d.length()<.45 or stalled>2.5:
					march_i += 1
					stalled = 0.0
				var dir := d.normalized()
				rotation.y = lerp_angle(rotation.y,atan2(-dir.x,-dir.z),1.0-exp(-4*delta))
				velocity.x = dir.x*march_pace+shove.x
				velocity.z = dir.z*march_pace+shove.z
				pose("walk_hurt")
		_:
			velocity.x = shove.x
			velocity.z = shove.z
			pose("idle_hurt")
	var before := position
	# (What it means to walk, before the slide takes off what is blocked.)
	var going := Vector3(velocity.x,0,velocity.z)
	# 0.81: asleep and standing still on the floor (not shoved, not walking), with nobody near it (`alone`, set by the
	# host each tick: a slide also eases a body out of one pressing into it, and a horde filing past a stopped one
	# needs that): the slide would move it nowhere and find the same floor. Thirty of them asleep on a school floor
	# were ~3 ms of every tick doing only that. One in STILL_CHECK ticks (each on its own tick) still slides for real.
	if alone and not _no_still and going.length_squared()<.0001 and is_on_floor() and _wading.is_empty() and (Engine.get_physics_frames()+key)%STILL_CHECK!=0:
		velocity.y = 0.0
		return
	move_and_slide()
	if not _wading.is_empty(): _unwade()
	# 0.57: a horde on the march (or one wandering) shoves the school's chairs and doors aside as well.
	if going.length()>.2:
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			var other := hit.get_collider() as RigidBody3D
			if other!=null and other.has_meta("light_prop") and (-hit.get_normal().dot(going.normalized())>.25 or hit.get_position().y-global_position.y<.5):
				_shove_light(other,hit,going.normalized(),going.length(),delta)
	if idle_mode=="wander" and wander_goal.is_finite() and position.distance_to(before)<delta*.2: stalled += delta
	if idle_mode=="march" and position.distance_to(before)<delta*march_pace*.3: stalled += delta

func _unwade() -> void:
	var now := Time.get_ticks_msec()
	for b in _wading.keys():
		if now<int(_wading[b]): continue
		_wading.erase(b)
		if is_instance_valid(b): remove_collision_exception_with(b)

## 0.57: shoved at the pace it walks, through the prop's middle, never thrown (the host simulates it; everyone else
## sees where it went). One that will not go (a heap of chairs crowds shoved against a wall) is waded through: after
## half a second stuck on it, it does not stop this one for a second and a half (`_wading`), as a crowd tramples it.
func _shove_light(other: RigidBody3D, hit: KinematicCollision3D, direction: Vector3, pace: float, delta: float) -> void:
	if other.freeze: return
	if stalled>.5 and not _wading.has(other):
		_wading[other] = Time.get_ticks_msec()+1500
		add_collision_exception_with(other)
	var touch := hit.get_position()
	touch.y = other.to_global(other.center_of_mass).y
	var arm := touch-other.global_position
	var closing := pace*.8-(other.linear_velocity+other.angular_velocity.cross(arm)).dot(direction)
	if closing>.05:
		other.sleeping = false
		other.apply_impulse(direction*minf(closing*other.mass*.5,260.0*delta),arm)

# ---------------------------------------------------------------- 0.41: parts come off

func _chain(id: int) -> PackedInt32Array:
	var out := PackedInt32Array([id])
	for other in range(id+1,skeleton.get_bone_count()):
		if skeleton.get_bone_parent(other) in out and not severed.has(skeleton.get_bone_name(other)):
			out.append(other)
	return out

func _names(chain: PackedInt32Array) -> Array:
	var out := []
	for bone_id in chain: out.append(skeleton.get_bone_name(bone_id))
	return out

## Every peer, on the host's word: `bone` comes off (`burst`: a head that comes apart), or with `chunk_only` a piece is
## torn out of it.
func cut(bone: String, way: Vector3, knock: float, burst: bool, chunk_only := false) -> void:
	if skeleton==null or not is_inside_tree() or session==null: return
	# 0.98: parts come off its skeleton: drawn whole from now on.
	if crowd!=null: _crowd_leave("cut")
	# 0.97: its hit boxes where it is drawn (a crater goes on one, a wound bleeds from one): kept posed from now on.
	tell_hits()
	_hits_keep = true
	var blood = session.blood()
	if blood==null: return
	if chunk_only:
		var part := bodies.get(bone) as PhysicalBone3D
		if part==null or not is_instance_valid(part): return
		var r := float((InteriorZombie.BODIES.get(bone,[0,.06]) as Array)[1])
		var out := part.global_basis.inverse()*(-way.normalized())
		blood.chunk(part,out*r*.8,out,r*(.62 if bone in InteriorZombie.TRUNK else .8),part.linear_velocity if dead else _seen_velocity,bone in InteriorZombie.TRUNK)
		return
	if bone=="chest":
		_burst_chest(blood,way,knock)
		return
	if bone in ["hips","spine"]:
		_burst_belly(blood,bone,way,knock)
		return
	_sever(blood,bone,way,knock,burst)

func _sever(blood, bone: String, way: Vector3, knock: float, burst: bool) -> void:
	if severed.has(bone) or not bodies.has(bone): return
	var id := skeleton.find_bone(bone)
	var body := bodies[bone] as PhysicalBone3D
	if id<0 or not is_instance_valid(body): return
	var chain := _chain(id)
	var spec: Array = InteriorZombie.BODIES[bone]
	var at := body.global_transform*body.joint_offset.origin
	var along := body.global_position-at
	along = along.normalized() if along.length()>.001 else Vector3.UP
	var speed: Vector3 = body.linear_velocity if dead else _seen_velocity
	var mass := 0.0
	for bone_id in chain:
		var part := bodies.get(skeleton.get_bone_name(bone_id)) as PhysicalBone3D
		mass += part.mass if part!=null else 0.0
	var radius := .085 if bone=="head" else float(spec[1])
	var thrown := clampf(knock/120.0,.5,3.2)
	if burst:
		for k in 9:
			var out := (way*randf_range(.6,1.6)+Vector3(randf_range(-1,1),randf_range(.1,1.3),randf_range(-1,1))).normalized()
			blood.keep_gib(InteriorZombieGore.gib(blood,body.global_position+out*.05,speed+out*randf_range(1.5,5.5)))
	else:
		var piece := InteriorZombieGore.piece(self,_scene,skeleton,bodies,id,chain,radius,maxf(mass,.5),blood)
		piece.collision_mask = 2|4
		piece.linear_velocity = speed+way*randf_range(.6,1.4)*thrown+along*randf_range(.3,1.0)+Vector3.UP*randf_range(.4,1.3)
		piece.angular_velocity = Vector3(randf_range(-5,5),randf_range(-3,3),randf_range(-5,5))
		blood.keep_piece(piece)
		blood.bleed(piece,piece.get_meta("cut"),Vector3.DOWN,6.0,randf_range(5.0,8.0),false)
	var parent_id := skeleton.get_bone_parent(id)
	var rest := skeleton.get_bone_rest(id)
	var attach := BoneAttachment3D.new()
	attach.name = "Stump "+bone
	attach.bone_name = skeleton.get_bone_name(parent_id)
	skeleton.add_child(attach)
	var cap := InteriorZombieGore.stump(.06 if bone=="head" else radius*1.12)
	attach.add_child(cap)
	cap.transform = Transform3D(InteriorZombieGore.facing(rest.basis.y),rest.origin)
	var above := ""
	var walk := parent_id
	var gone := _names(chain)
	while walk>=0 and above=="":
		var candidate := skeleton.get_bone_name(walk)
		if bodies.has(candidate) and not candidate in gone: above = candidate
		walk = skeleton.get_bone_parent(walk)
	for part_name: String in gone:
		if bodies.has(part_name):
			var part := bodies[part_name] as PhysicalBone3D
			bodies.erase(part_name)
			part.collision_layer = 0
			part.queue_free()
	severed[bone] = true
	_sever_mod.bones.append(id)
	var small := bone.begins_with("hand") or bone.begins_with("foot")
	blood.sever_burst(at,along,2.2 if bone=="head" or bone.begins_with("thigh") else (.8 if small else 1.4),burst)
	var host := bodies.get(above) as PhysicalBone3D
	if host!=null:
		blood.bleed(host,host.global_transform.affine_inverse()*at,host.global_basis.inverse()*along,
			9.0 if bone=="head" or bone.begins_with("thigh") else (4.0 if small else 6.5),randf_range(11.0,16.0),true)
	if bone.begins_with("upper_arm") or bone.begins_with("forearm"): arms_lost = mini(2,arms_lost+1)

func _burst_chest(blood, way: Vector3, knock: float) -> void:
	if severed.has("chest") or not bodies.has("chest"): return
	var chest := bodies["chest"] as PhysicalBone3D
	var at := chest.global_position
	var speed: Vector3 = chest.linear_velocity if dead else _seen_velocity
	var side := way.cross(Vector3.UP)
	side = side.normalized() if side.length()>.05 else Vector3.RIGHT
	for bone: String in ["upper_arm.L","upper_arm.R","head"]:
		if not severed.has(bone) and bodies.has(bone):
			var out := Vector3.UP if bone=="head" else side*(1.0 if bone.ends_with(".L") else -1.0)
			_sever(blood,bone,(way*.6+out).normalized(),knock*1.3,false)
	var id := skeleton.find_bone("chest")
	var rest := skeleton.get_bone_rest(id)
	var attach := BoneAttachment3D.new()
	attach.name = "Stump chest"
	attach.bone_name = skeleton.get_bone_name(skeleton.get_bone_parent(id))
	skeleton.add_child(attach)
	var cap := InteriorZombieGore.stump(.15)
	attach.add_child(cap)
	cap.transform = Transform3D(InteriorZombieGore.facing(rest.basis.y),rest.origin)
	bodies.erase("chest")
	chest.collision_layer = 0
	chest.queue_free()
	severed["chest"] = true
	_sever_mod.bones.append(id)
	blood.sever_burst(at,Vector3.UP,3.2,true)
	blood.shatter(at,speed,way,16,true)
	var host := bodies.get("spine",bodies.get("hips")) as PhysicalBone3D
	if host!=null: blood.bleed(host,host.global_transform.affine_inverse()*at,Vector3.UP,9.0,randf_range(8.0,12.0),true)

func _burst_belly(blood, bone: String, way: Vector3, knock: float) -> void:
	if severed.has("belly"): return
	severed["belly"] = true
	var body := bodies.get(bone,bodies.get("hips")) as PhysicalBone3D
	if body==null: return
	var at := body.global_position
	var speed: Vector3 = body.linear_velocity if dead else _seen_velocity
	var side := way.cross(Vector3.UP)
	side = side.normalized() if side.length()>.05 else Vector3.RIGHT
	for leg: String in ["thigh.L","thigh.R"]:
		if not severed.has(leg) and bodies.has(leg):
			_sever(blood,leg,(way*.5+side*(1.0 if leg.ends_with(".L") else -1.0)+Vector3.DOWN*.3).normalized(),knock,false)
	blood.sever_burst(at,Vector3.DOWN,2.6,true)
	blood.shatter(at,speed,way,11,false)
