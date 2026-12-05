extends Node3D
## Survive the Night (0.85): the two stations in the cabin, built so they are told apart by more than colour, from the
## cabin's entrance by day and by night:
## - the Ammo Chest: a long, low steel ammunition crate on skids, lid propped open on its stay, a soft blue light along
##   the lid's edge, three rounds as its icon and its name floating over it;
## - the Materializer: a tall workshop machine (a hopper on top, a round amber porthole, a delivery tray, pipes down its
##   side), a warm amber glow from the porthole, a gear as its icon and its name over it.
## Also the pickups' models (wood, scrap metal, cloth, gunpowder), made once and handed out by survive.gd's pool.

var survive
var chest: Node3D
var maker: Node3D
var _chest_light: OmniLight3D
var _maker_light: OmniLight3D
var _chest_glow: StandardMaterial3D
var _maker_glow: StandardMaterial3D
var _labels: Array = []
var _icons: Array = []
var _t := 0.0
var _made_t := -10.0
var _night := 0.0
var _mats := {}

const BLUE := Color(.42, .7, 1.0)
const AMBER := Color(1.0, .66, .26)

func setup(owner, chest_xf: Transform3D, maker_xf: Transform3D) -> void:
	survive = owner
	name = "Stations"
	_chest_glow = _glow(BLUE)
	_maker_glow = _glow(AMBER)
	# (The cabin's spots look into the room along their -Z; the stations are built facing +Z: turned round.)
	var round := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	chest = _build_chest()
	chest.transform = chest_xf * round
	add_child(chest)
	maker = _build_maker()
	maker.transform = maker_xf * round
	add_child(maker)
	# (Phones draw two positional lights at most: the cabin's. The stations glow from their materials there.)
	if owner.session.main.mobile:
		_chest_light.queue_free()
		_chest_light = null
		_maker_light.queue_free()
		_maker_light = null

func chest_at() -> Vector3: return chest.global_position
func maker_at() -> Vector3: return maker.global_position

func _mat(tex: String, tint := Color.WHITE, scale := 1.4) -> StandardMaterial3D:
	var key := tex + str(tint)
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	if tex.begins_with("#"): m.albedo_color = Color(tex)
	else:
		m.albedo_texture = load("res://assets/outdoor/textures/%s/albedo.jpg" % tex)
		m.albedo_color = tint
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * scale
	m.roughness = .6
	m.metallic = .4 if tex.contains("metal") else 0.0
	_mats[key] = m
	return m

func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 2.2
	return m

func _part(parent: Node3D, kit_specs: Array, mat: Material) -> void:
	var kit := InteriorBoxKit.new()
	for s: Array in kit_specs:
		if s.size() > 3: kit.cylinder(float(s[3]), (s[1] as Vector3).y, 16, s[0])
		else: kit.box(s[1], s[0])
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = mat
	parent.add_child(mi)

func _solid(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	parent.add_child(body)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = at
	body.add_child(c)

func _sign(parent: Node3D, words: String, icon: Texture2D, colour: Color, height: float) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, height, 0)
	parent.add_child(holder)
	var label := Label3D.new()
	label.text = words
	label.font = SleepType.street(3)
	label.font_size = 64
	label.pixel_size = .0042
	label.outline_size = 14
	label.outline_modulate = Color(0, 0, 0, .85)
	label.modulate = Color(SleepType.BONE, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, .02, 0)
	label.render_priority = 3
	holder.add_child(label)
	_labels.append(label)
	var sprite := Sprite3D.new()
	sprite.texture = icon
	sprite.pixel_size = .0034
	sprite.modulate = colour
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.position = Vector3(0, .34, 0)
	sprite.render_priority = 3
	holder.add_child(sprite)
	_icons.append(sprite)

func _build_chest() -> Node3D:
	var n := Node3D.new()
	n.name = "Ammo Chest"
	var steel := _mat("painted_metal_shutter", Color(.36, .42, .34))
	var dark := _mat("rusty_metal_02", Color(.5, .5, .5))
	# The crate on its skids, its lid propped up on a stay.
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .42, 0)), Vector3(1.5, .6, .72)]], steel)
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(-.55, .06, 0)), Vector3(.12, .12, .8)], [Transform3D(Basis.IDENTITY, Vector3(.55, .06, 0)), Vector3(.12, .12, .8)],
		[Transform3D(Basis.IDENTITY, Vector3(-.78, .5, 0)), Vector3(.06, .1, .3)], [Transform3D(Basis.IDENTITY, Vector3(.78, .5, 0)), Vector3(.06, .1, .3)],
		[Transform3D(Basis.IDENTITY, Vector3(-.4, .62, .37)), Vector3(.12, .14, .04)], [Transform3D(Basis.IDENTITY, Vector3(.4, .62, .37)), Vector3(.12, .14, .04)]], dark)
	var lid := Node3D.new()
	lid.position = Vector3(0, .72, -.36)
	lid.rotation.x = -.55
	n.add_child(lid)
	_part(lid, [[Transform3D(Basis.IDENTITY, Vector3(0, .03, .36)), Vector3(1.54, .07, .76)]], steel)
	_part(lid, [[Transform3D(Basis.IDENTITY, Vector3(0, -.005, .73)), Vector3(1.46, .03, .03)]], _chest_glow)
	# A blue band round the crate's body under the lid (seen by day too).
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .66, .365)), Vector3(1.5, .035, .02)], [Transform3D(Basis.IDENTITY, Vector3(0, .66, -.365)), Vector3(1.5, .035, .02)],
		[Transform3D(Basis.IDENTITY, Vector3(.755, .66, 0)), Vector3(.02, .035, .72)], [Transform3D(Basis.IDENTITY, Vector3(-.755, .66, 0)), Vector3(.02, .035, .72)]], _chest_glow)
	_part(n, [[Transform3D(Basis(Vector3.RIGHT, -.3), Vector3(.62, .86, -.2)), Vector3(.02, .32, .02)]], dark)
	# What is in it: boxes of rounds, the brass catching the light.
	var brass := _mat("#b8913a")
	var boxes: Array = []
	for i in 4:
		boxes.append([Transform3D(Basis.IDENTITY, Vector3(-.5 + i * .33, .68, .05)), Vector3(.28, .12, .5)])
	_part(n, boxes, _mat("#3c4436"))
	var rounds: Array = []
	for i in 12:
		rounds.append([Transform3D(Basis.IDENTITY, Vector3(-.58 + i * .1, .77, .16)), Vector3(.03, .07, .03), 0, .016])
	_part(n, rounds, brass)
	_solid(n, Vector3(0, .42, 0), Vector3(1.5, .84, .72))
	_chest_light = OmniLight3D.new()
	_chest_light.light_color = BLUE
	_chest_light.omni_range = 2.8
	_chest_light.light_energy = .8
	_chest_light.shadow_enabled = false
	_chest_light.position = Vector3(0, 1.0, .5)
	n.add_child(_chest_light)
	_sign(n, "Ammo Chest", _icon_rounds(), BLUE, 1.85)
	return n

func _build_maker() -> Node3D:
	var n := Node3D.new()
	n.name = "Materializer"
	var body := _mat("rusty_metal_04", Color(.72, .66, .58))
	var dark := _mat("rusty_metal_02", Color(.45, .45, .45))
	# The cabinet, the hopper on top, the delivery tray at its foot.
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .82, 0)), Vector3(1.0, 1.44, .8)]], body)
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, 1.68, 0)), Vector3(.8, .3, .62)], [Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0)), Vector3(1.04, .14, .82)]], dark)
	_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .32, .5)), Vector3(.78, .08, .3)], [Transform3D(Basis.IDENTITY, Vector3(0, .4, .64)), Vector3(.78, .16, .04)],
		[Transform3D(Basis.IDENTITY, Vector3(-.62, .85, -.1)), Vector3(.12, 1.5, .12), 0, .06], [Transform3D(Basis.IDENTITY, Vector3(-.62, .85, .18)), Vector3(.1, 1.3, .1), 0, .045],
		[Transform3D(Basis.IDENTITY, Vector3(.52, 1.4, .41)), Vector3(.1, .1, .05)], [Transform3D(Basis.IDENTITY, Vector3(.52, 1.22, .41)), Vector3(.1, .1, .05)]], dark)
	# The porthole: a round window lit from inside.
	_part(n, [[Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, 1.0, .405)), Vector3(.5, .03, .5), 0, .25]], _maker_glow)
	_part(n, [[Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, 1.0, .4)), Vector3(.62, .02, .62), 0, .31]], dark)
	_solid(n, Vector3(0, 1.0, 0), Vector3(1.04, 2.0, .82))
	_maker_light = OmniLight3D.new()
	_maker_light.light_color = AMBER
	_maker_light.omni_range = 3.2
	_maker_light.light_energy = .9
	_maker_light.shadow_enabled = false
	_maker_light.position = Vector3(0, 1.05, .8)
	n.add_child(_maker_light)
	_sign(n, "Materializer", _icon_gear(), AMBER, 2.08)
	return n

## Three rounds side by side (the chest's icon).
func _icon_rounds() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for k in 3:
		var x0 := 22 + k * 32
		for y in range(30, 112):
			for x in range(x0, x0 + 22):
				var cx := x - (x0 + 11)
				var inside := false
				if y >= 58: inside = true
				else:
					# The bullet's nose: a curve to a point.
					var half := 11.0 * sqrt(clampf(float(y - 30) / 28.0, 0.0, 1.0))
					inside = absf(cx) <= half
				if y >= 54 and y < 58: inside = false
				if inside: img.set_pixel(x, y, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)

## A gear (the Materializer's icon).
func _icon_gear() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 128:
		for x in 128:
			var v := Vector2(x - 64, y - 64)
			var r := v.length()
			var a := atan2(v.y, v.x)
			var tooth := 1.0 if fposmod(a * 8.0 / TAU, 1.0) < .5 else 0.0
			var outer := 40.0 + tooth * 12.0
			if r <= outer and r >= 16.0: img.set_pixel(x, y, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)

## (every peer) 0 day .. 1 night: the glows and lights show more in the dark, never gone by day.
func set_night(k: float) -> void:
	_night = k
	if _chest_light != null: _chest_light.light_energy = lerpf(.45, 1.1, k)
	if _maker_light != null: _maker_light.light_energy = lerpf(.5, 1.25, k)

func made() -> void: _made_t = _t

func frame(delta: float) -> void:
	_t += delta
	var pulse := .5 + .5 * sin(_t * 2.2)
	_chest_glow.emission_energy_multiplier = lerpf(2.6, 4.0, pulse) * lerpf(1.0, 1.2, _night)
	var busy := clampf(1.0 - (_t - _made_t) / 1.4, 0.0, 1.0)
	_maker_glow.emission_energy_multiplier = lerpf(1.8, 2.8, .5 + .5 * sin(_t * 1.3)) + busy * 4.0
	if _maker_light != null: _maker_light.light_energy = lerpf(.5, 1.25, _night) + busy * 1.5

# ---------------------------------------------------------------- the pickups

func pickup_model(kind: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Pickup " + kind
	n.set_meta("kind", kind)
	match kind:
		"wood":
			var specs: Array = []
			for i in 5:
				specs.append([Transform3D(Basis(Vector3.UP, .08 * (i - 2)), Vector3(-.2 + i * .1, .06 + (i % 2) * .1, 0)), Vector3(.09, .09, 1.1)])
			_part(n, specs, _mat("weathered_planks", Color(1, .9, .8), 2.0))
			_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .12, .3)), Vector3(.56, .03, .04)], [Transform3D(Basis.IDENTITY, Vector3(0, .12, -.3)), Vector3(.56, .03, .04)]], _mat("#3a2a1c"))
		"scrap":
			_part(n, [[Transform3D(Basis(Vector3.FORWARD, .2), Vector3(0, .08, 0)), Vector3(.7, .03, .5)], [Transform3D(Basis(Vector3.RIGHT, .4), Vector3(.1, .14, .05)), Vector3(.5, .03, .35)],
				[Transform3D(Basis.IDENTITY, Vector3(-.2, .1, -.1)), Vector3(.06, .18, .06), 0, .05]], _mat("rusty_metal_sheet", Color.WHITE, 2.0))
		"cloth":
			_part(n, [[Transform3D(Basis(Vector3.UP, .4), Vector3(0, .09, 0)), Vector3(.5, .17, .36)], [Transform3D(Basis(Vector3.UP, -.3), Vector3(.1, .2, .05)), Vector3(.36, .08, .3)]], _mat("fabric_pattern_07", Color(.8, .78, .7), 2.0))
		"powder":
			_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .14, 0)), Vector3(.24, .28, .24), 0, .12], [Transform3D(Basis.IDENTITY, Vector3(.24, .1, .1)), Vector3(.2, .2, .2), 0, .1]], _mat("#4a4f45"))
		"stone":
			# 0.87: a heap of field stones.
			var specs2: Array = []
			var r := RandomNumberGenerator.new()
			r.seed = 17
			for i in 7:
				var a := i * 2.4
				var at := Vector3(cos(a) * (.08 + i * .035), .07 + (.1 if i == 0 else 0.0), sin(a) * (.08 + i * .035))
				specs2.append([Transform3D(Basis.from_euler(Vector3(r.randf_range(-.4, .4), r.randf(), r.randf_range(-.4, .4))), at), Vector3(r.randf_range(.16, .26), r.randf_range(.11, .17), r.randf_range(.14, .22))])
			_part(n, specs2, _mat("rustic_stone_wall_02", Color(1.05, 1.0, .94), 2.6))
			_part(n, [[Transform3D(Basis.IDENTITY, Vector3(0, .29, 0)), Vector3(.25, .02, .25), 0, .125]], _mat("#a8892e"))
		"sentry_ammo":
			# 0.92: Sentry Gun Ammo: two olive ammunition cans (their handles on top), a short belt of rounds over them.
			var tilt := Basis(Vector3.UP, .25)
			_part(n, [[Transform3D(Basis.IDENTITY, Vector3(-.13, .12, 0)), Vector3(.14, .24, .3)], [Transform3D(tilt, Vector3(.12, .1, .03)), Vector3(.14, .2, .3)]], _mat("#4b5233"))
			_part(n, [[Transform3D(Basis.IDENTITY, Vector3(-.13, .255, 0)), Vector3(.035, .03, .17)], [Transform3D(tilt, Vector3(.12, .215, .03)), Vector3(.035, .03, .17)],
				[Transform3D(Basis.IDENTITY, Vector3(-.13, .12, .152)), Vector3(.1, .14, .006)]], _mat("#2b2d22"))
			var belt: Array = []
			for i in 8: belt.append([Transform3D(Basis(Vector3.FORWARD, PI * .5), Vector3(-.2 + i * .042, .29 - absf(i - 3.5) * .014, -.06)), Vector3(.02, .1, .02), 0, .011])
			_part(n, belt, _mat("#b08d3c"))
	# The same small shine the missions' pickups have (it is there to be taken).
	preload("res://scripts/pickup_shine.gd").apply(n)
	return n
