class_name InteriorGunMounts
extends RefCounted
## 0.78: where each attachment sits on a weapon, in the weapon model's own frame. Every model has the sockets
## tools/blender/story/process_guns.py gives it (muzzle, rear_sight, front_sight, grip_r, grip_l, mag, butt); the
## mounts are found from those and from the model's own shape (the top of the receiver where an optic sits, the
## underside of the handguard under the support hand, the bottom of the magazine), so each one sits on the metal.
##
## A mount is a Transform3D: its origin the point the attachment's own origin goes to, its -Z along the bore toward
## the muzzle, +Y up. Attachment models are made the same way (tools/blender/story/build_attachments.py): an optic's
## origin under its base, a muzzle device's at its rear face, a grip's and a magazine extension's at their top.
##
## Read once per weapon and kept; `res://assets/models/attachments/mounts.json` (tests/gun_mounts_dump.gd) holds
## them for every weapon so none is worked out in play.

const JSON_PATH := "res://assets/models/attachments/mounts.json"
static var _cache := {}
static var _file := {}

static func for_weapon(id: String, model: Node3D = null) -> Dictionary:
	var key := InteriorArsenal.resolve(id)
	if _cache.has(key): return _cache[key]
	if _file.is_empty():
		_file["_"] = true
		if FileAccess.file_exists(JSON_PATH):
			var data = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
			if data is Dictionary:
				for k: String in data: _file[k] = data[k]
	if _file.has(key):
		var out := {}
		for mount: String in (_file[key] as Dictionary):
			var v: Array = _file[key][mount]
			out[mount] = Transform3D(Basis(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3(v[6], v[7], v[8])), Vector3(v[9], v[10], v[11]))
		# 0.79: each attachment seated on this gun (tests/gun_mounts_dump.gd): how far, in its mount's frame, it was slid
		# in or out along its own way on to touch the metal.
		var seats: Dictionary = (_file.get("_seats", {}) as Dictionary).get(key, {})
		if not seats.is_empty():
			var seat := {}
			for att: String in seats:
				var o: Array = seats[att]
				seat[att] = Vector3(float(o[0]), float(o[1]), float(o[2]))
			out["_seat"] = seat
		_optic_by_hand(key, out)
		_cache[key] = out
		return out
	if model == null: return {}
	var out := measure(model, key)
	_cache[key] = out
	return out

## 0.82: where a weapon's optic goes, set by hand (assets/models/guns/sights_hand.json "optic_at"): on a carry handle's
## top, or where a built-in sight was cut away; the measured place (and its seats) were under the handle or in the sight.
static func _optic_by_hand(key: String, out: Dictionary) -> void:
	var at = InteriorGun.sight_spec(key).get("optic_at")
	if not at is Array: return
	out["optic"] = Transform3D(Basis.IDENTITY, Vector3(float(at[0]), float(at[1]), float(at[2])))
	var seat: Dictionary = out.get("_seat", {})
	for att: String in ["red_dot", "holo", "scope_4x"]: seat.erase(att)

static func to_json(mounts: Dictionary) -> Dictionary:
	var out := {}
	for mount: String in mounts:
		if mount.begins_with("_"): continue
		var t: Transform3D = mounts[mount]
		out[mount] = [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]
	return out

## The model's model scene for a weapon id (the stock ones are the story's own models).
static func model_scene(id: String) -> PackedScene:
	var cls := InteriorArsenal.class_of(id)
	var own := InteriorArsenal.scene(id) if not InteriorArsenal.is_stock(id) else null
	if own != null: return own
	return {"pistol": InteriorGun.GLOCK, "rifle": InteriorGun.RIFLE, "shotgun": InteriorGun.SHOTGUN, "sniper": InteriorGun.SNIPER}.get(cls, InteriorGun.GLOCK)

## Work the mounts out from the model (its sockets and its vertices).
static func measure(model: Node3D, id: String) -> Dictionary:
	var cls := InteriorArsenal.class_of(id)
	var verts := _verts(model)
	var box := AABB()
	if verts.size() > 0:
		box = AABB(verts[0], Vector3.ZERO)
		for v in verts: box = box.expand(v)
	var s := {}
	for k: String in ["muzzle", "rear_sight", "front_sight", "grip_r", "grip_l", "mag", "butt"]:
		var n := model.find_child(k, true, false) as Node3D
		if n != null: s[k] = _rel(n, model).origin
	var pistol := cls == "pistol"
	# Which way the bore runs: long guns toward -Z, pistols toward +Z (process_guns.py).
	var fwd := Vector3(0, 0, 1) if pistol else Vector3(0, 0, -1)
	if not s.has("muzzle"):
		var end_z := box.end.z if pistol else box.position.z
		# The bore's end: the vertices out at that end, their middle.
		var at := Vector3.ZERO
		var n := 0
		for v in verts:
			if absf(v.z - end_z) < .012:
				at += v
				n += 1
		s.muzzle = at / maxf(n, 1) if n > 0 else Vector3(0, box.get_center().y, end_z)
	var muzzle: Vector3 = s.muzzle
	var basis := Basis.looking_at(fwd, Vector3.UP)
	var out := {}
	out.muzzle = Transform3D(basis, Vector3(0, muzzle.y, muzzle.z if not pistol else maxf(muzzle.z, box.end.z - .002)))
	if not pistol:
		out.muzzle.origin.z = minf(muzzle.z, box.position.z + .002)
	var length := box.size.z
	var grip_r: Vector3 = s.get("grip_r", box.get_center())
	# The optic: on the top of the receiver a quarter of the way from the rear sight to the front.
	var rear: Vector3 = s.get("rear_sight", grip_r + fwd * .08)
	var front: Vector3 = s.get("front_sight", muzzle - fwd * .05)
	var oz := lerpf(rear.z, front.z, .28)
	var top := _top(verts, oz, .03, .012, -INF)
	if top > -INF: out.optic = Transform3D(basis, Vector3(0, top, oz))
	# Under the handguard where the support hand holds.
	var gl: Vector3 = s.get("grip_l", grip_r + fwd * length * .3)
	var uz := gl.z + fwd.z * .03
	var under := _bottom(verts, uz, .02, .014, gl.y + .05)
	if under < INF: out.under = Transform3D(basis, Vector3(0, under, uz))
	# The bottom of the magazine (a pistol's is the bottom of its grip). No socket: the deepest point under the gun
	# between the pistol grip and the support hand (a tube-fed gun has none deeper than its forend: no magazine).
	var mg: Vector3 = s.get("mag", grip_r if pistol else Vector3.INF)
	if not mg.is_finite():
		var best_y := INF
		var best_z := 0.0
		var z := grip_r.z + fwd.z * .035
		while (z - gl.z) * fwd.z < 0.0:
			var b := _bottom(verts, z, .008, .025, grip_r.y)
			if b < best_y:
				best_y = b
				best_z = z
			z += fwd.z * .01
		var guard_y := _bottom(verts, gl.z, .02, .025, gl.y + .05)
		if best_y < INF and best_y < guard_y - .06: mg = Vector3(0, grip_r.y - .02, best_z)
	var mb := _bottom(verts, mg.z, .022, .025, mg.y + .02) if mg.is_finite() else INF
	if mb < INF: out.mag = Transform3D(basis, Vector3(0, mb, mg.z))
	if not mg.is_finite(): mg = grip_r + fwd * .1
	# Beside the magazine (a coupler) and on the receiver's left side (a shotgun's shell carrier).
	var half := _half_width(verts, mg.z, .02, mg.y)
	out.mag_side = Transform3D(basis, Vector3(half + .004, mg.y, mg.z))
	var rz := grip_r.z + fwd.z * .09
	var rh := _half_width(verts, rz, .025, grip_r.y + .04)
	out.side = Transform3D(basis, Vector3(-rh - .002, grip_r.y + .045, rz))
	# The butt's end.
	if s.has("butt"):
		var b: Vector3 = s.butt
		out.stock = Transform3D(basis, Vector3(0, b.y, maxf(b.z, box.end.z - .002) if not pistol else b.z))
	elif not pistol:
		out.stock = Transform3D(basis, Vector3(0, grip_r.y + .02, box.end.z - .002))
	return out

## Where an attachment goes: its mount (a magazine coupler beside the magazine, a shell carrier on the side).
static func mount_for(att_id: String, mounts: Dictionary):
	var t = null
	match att_id:
		# (0.79: a second magazine clamped beside the gun's own: only where the gun's magazine was found.)
		"mag_coupler": t = mounts.get("mag_side") if mounts.has("mag") else null
		"shell_carrier": t = mounts.get("side")
		_: t = mounts.get(str(InteriorItems.ATTACHMENTS.get(att_id, {}).get("mount", "")))
	if t == null: return null
	# 0.79: seated where it touches the gun (mounts.json "_seats").
	var seat: Dictionary = mounts.get("_seat", {})
	if seat.has(att_id): return (t as Transform3D) * Transform3D(Basis.IDENTITY, seat[att_id])
	return t

static func _verts(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible: continue
		var t := _rel(mi, root)
		for si in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var step := maxi(1, vs.size() / 40000)
			for i in range(0, vs.size(), step): out.append(t * vs[i])
	return out

static func _top(verts: PackedVector3Array, z: float, dz: float, dx: float, floor_y: float) -> float:
	var best := -INF
	for v in verts:
		if absf(v.z - z) < dz and absf(v.x) < dx and v.y > best and v.y > floor_y: best = v.y
	return best

static func _bottom(verts: PackedVector3Array, z: float, dz: float, dx: float, ceil_y: float) -> float:
	var best := INF
	for v in verts:
		if absf(v.z - z) < dz and absf(v.x) < dx and v.y < best and v.y < ceil_y: best = v.y
	return best

static func _half_width(verts: PackedVector3Array, z: float, dz: float, y: float) -> float:
	var best := .0
	for v in verts:
		if absf(v.z - z) < dz and absf(v.y - y) < .03: best = maxf(best, absf(v.x))
	return best if best > 0.0 else .015

static func _rel(n: Node3D, root: Node) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D: t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

## The attachment's own model, or a stand-in built from shapes when it has none yet.
static func attachment_model(att_id: String) -> Node3D:
	var path := InteriorItems.model_path(att_id)
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null: return packed.instantiate() as Node3D
	return _stand_in(att_id)

static func _mat(c: Color, metal := .6, rough := .45) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

static func _part(root: Node3D, mesh: Mesh, at: Vector3, rot := Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	if mat != null: mi.material_override = mat
	root.add_child(mi)
	return mi

static func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 24
	return c

static func _boxm(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

static func _stand_in(att_id: String) -> Node3D:
	var root := Node3D.new()
	var black := _mat(Color(.06, .06, .065), .55, .5)
	var dark := _mat(Color(.11, .11, .12), .7, .38)
	var rubber := _mat(Color(.04, .04, .04), 0.0, .85)
	var along := Vector3(PI * .5, 0, 0)
	match att_id:
		"suppressor":
			_part(root, _cyl(.017, .16), Vector3(0, 0, -.08), along, black)
			for z in [-.004, -.156]: _part(root, _cyl(.0185, .008), Vector3(0, 0, z), along, dark)
		"compensator":
			_part(root, _cyl(.012, .055), Vector3(0, 0, -.0275), along, dark)
			for z in [-.02, -.035]: _part(root, _boxm(Vector3(.026, .004, .006)), Vector3(0, .006, z), Vector3.ZERO, black)
		"muzzle_brake":
			_part(root, _cyl(.013, .06), Vector3(0, 0, -.03), along, dark)
			for z in [-.018, -.03, -.042]: _part(root, _boxm(Vector3(.034, .016, .004)), Vector3(0, 0, z), Vector3.ZERO, black)
		"choke":
			_part(root, _cyl(.0125, .05), Vector3(0, 0, -.025), along, _mat(Color(.35, .33, .3), .9, .3))
		"red_dot":
			_part(root, _boxm(Vector3(.028, .012, .05)), Vector3(0, .006, 0), Vector3.ZERO, black)
			_part(root, _cyl(.016, .03), Vector3(0, .03, 0), along, dark)
			var lens := StandardMaterial3D.new()
			lens.albedo_color = Color(.3, .5, .45, .35)
			lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lens.metallic = .2
			lens.roughness = .05
			_part(root, _cyl(.0135, .002), Vector3(0, .03, -.012), along, lens)
		"holo":
			_part(root, _boxm(Vector3(.034, .012, .07)), Vector3(0, .006, 0), Vector3.ZERO, black)
			_part(root, _boxm(Vector3(.036, .042, .006)), Vector3(0, .033, -.03), Vector3.ZERO, dark)
			_part(root, _boxm(Vector3(.036, .036, .006)), Vector3(0, .03, .022), Vector3.ZERO, dark)
			_part(root, _boxm(Vector3(.004, .04, .05)), Vector3(.016, .032, -.004), Vector3.ZERO, dark)
			_part(root, _boxm(Vector3(.004, .04, .05)), Vector3(-.016, .032, -.004), Vector3.ZERO, dark)
		"scope_4x":
			for z in [-.035, .035]: _part(root, _boxm(Vector3(.03, .022, .014)), Vector3(0, .011, z), Vector3.ZERO, black)
			_part(root, _cyl(.0127, .2), Vector3(0, .036, 0), along, dark)
			_part(root, _cyl(.02, .05), Vector3(0, .036, -.11), along, dark)
			_part(root, _cyl(.018, .04), Vector3(0, .036, .105), along, dark)
			_part(root, _cyl(.007, .018), Vector3(0, .055, 0), Vector3.ZERO, black)
		"grip_vertical":
			_part(root, _boxm(Vector3(.024, .012, .05)), Vector3(0, -.006, 0), Vector3.ZERO, black)
			_part(root, _cyl(.014, .09), Vector3(0, -.057, 0), Vector3.ZERO, rubber)
		"grip_angled":
			_part(root, _boxm(Vector3(.024, .012, .07)), Vector3(0, -.006, 0), Vector3.ZERO, black)
			_part(root, _boxm(Vector3(.022, .045, .03)), Vector3(0, -.026, .022), Vector3(-.55, 0, 0), rubber)
		"mag_extended":
			_part(root, _boxm(Vector3(.024, .06, .06)), Vector3(0, -.03, 0), Vector3(.12, 0, 0), black)
		"mag_coupler":
			_part(root, _boxm(Vector3(.024, .16, .06)), Vector3(.016, -.06, 0), Vector3(.12, 0, 0), black)
			_part(root, _boxm(Vector3(.05, .02, .066)), Vector3(0, -.01, 0), Vector3.ZERO, dark)
		"shell_carrier":
			_part(root, _boxm(Vector3(.006, .036, .09)), Vector3(-.003, 0, 0), Vector3.ZERO, black)
			var red := _mat(Color(.55, .08, .06), 0.0, .5)
			for i in 5: _part(root, _cyl(.0105, .03), Vector3(-.016, 0, -.036 + i * .018), Vector3(0, 0, 0), red)
		"recoil_pad":
			_part(root, _boxm(Vector3(.045, .13, .022)), Vector3(0, -.03, .011), Vector3.ZERO, rubber)
		_:
			_part(root, _boxm(Vector3(.03, .03, .03)), Vector3.ZERO, Vector3.ZERO, black)
	return root
