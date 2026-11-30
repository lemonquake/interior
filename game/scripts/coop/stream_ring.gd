extends RefCounted
## 0.77: the stream ring. Owner (2026-11-29): "Create a system where it will only stream a certain distance of the level
## for the players to totally reserve space and performance". A district (one zone of the world ring, scripts/
## stream_world.gd) is cut into cells of CELL metres; on every peer only the cells within reach of its own camera are
## drawn and worked out. A cell further than its reach + MARGIN is streamed out: everything drawn in it (models, small
## meshes, labels, glowing tubes and bulbs, smoke) is taken out of the renderer's lists (0.81: its instance hidden; in
## 0.77 it was taken off every render layer): it costs the renderer nothing, no culling, no draw, no shadow pass, no
## lamp's shadow redrawn for it; back inside its reach it comes back as it was. Lights are
## left to their own distance fade, but a lamp past it is not worked out either (`beyond`, outer_kit `_lamps_tick`).
##
## 0.81 (owner: "I wish to see that with every part of the game starting from the very beginning map ... polish the
## technique more"): every district is on it now, from the courtyard on (scripts/stream_world.gd), and
## - reach by size: a thing's cell is drawn out to a share of the radius by its longest side (CLASSES): a can or a
##   stain to 0.6 of it, a chair to the radius, a cart or a shack wall to 1.6, a 4-12 m piece to 3x. Out of doors the
##   far houses never blink away, and the clutter goes first;
## - indexing is sliced (`begin` / `step`, a millisecond or so a frame): the town of chapter one is 3000 things;
## - each frame looks at as many cells as fit in a small time budget (at least PER_FRAME), so a big district is gone
##   round as fast as a small one;
## - a jump (a teleport, a respawn, a chapter's start: the eye moved JUMP metres in one frame) brings the cells round
##   the new spot in at once, from a grid of the cells (no pop-in after a teleport);
## - smoke and sparks out of reach stop being worked out (CPU particles' processing off, GPU particles' speed 0), and
##   come back where they were;
## - the shadow budget: what is too small or too flat to throw a shadow anyone could see (a can, a slipper, a stain, a
##   sheet of paper) stops throwing one below Ultra. Those were most of what the street lamps redrew six times over
##   whenever anything moved under them (Store Road: ~300 things a lamp, 3000 draw calls a frame).
##
## What is never streamed: the walls, floors and ceilings themselves (any piece over BIG metres: a hole at the ring's
## edge would be a void across a big room), the bodies and figures (the infected, the squad, the dead: their AI,
## physics and gore are untouchable), anything under a physics body, and anything marked `never_stream` or
## `never_prune`. Colliders are not touched at all.
##
## Memory: what is behind the squad is let go of at each seal (mission._soft_unload, the NOW standard; the zone is
## dropped there too); the ring keeps what is in the area the squad is in, so walking back in is instant and never
## loads anything mid-play.

const CELL := 12.0
const BIG := 12.0
const PER_FRAME := 24
## Radius by quality (Low, Medium, High, Ultra) on PC; phones use PHONE_RADIUS.
const RADIUS := [32.0, 40.0, 52.0, 70.0]
const PHONE_RADIUS := 32.0
const MARGIN := 6.0
## 0.81: [longest side up to (m), share of the radius it is drawn out to].
const CLASSES := [[.5, .6], [1.5, 1.0], [4.0, 1.6], [BIG, 3.0]]
## 0.81: lying flat (thinner than this upright) or smaller than the first class: no shadow below Ultra.
const FLAT := .04
## 0.81: how far from the camera a lamp's shadow is drawn, by quality (Low, Medium, High, Ultra): the ladder
## performance.gd gives the town's own lamps (their fade x .55). A district's lamps kept theirs at 50-65 m: every lamp
## up the street redrew its shadow whenever the squad moved under it.
const SHADOW_FADE := [14.0, 19.0, 24.0, 38.0]
## 0.81: the eye moved this far in one frame: a jump.
const JUMP := 14.0
## 0.81: what a tick may spend (µs) beyond its first PER_FRAME cells.
const BUDGET_US := 140

var label := ""
var radius := 46.0
## [{box: AABB, nodes: Array[VisualInstance3D], masks: PackedInt32Array, inside: bool, k: class}]
var cells: Array = []
var _i := 0
var enabled := true
var streamed_out := 0        # cells out right now (for tests)
var items := 0
## 0.81: the shadow budget's pieces: [GeometryInstance3D, its own cast_shadow].
var shades: Array = []
## 0.81: the district's lamps with a shadow and a distance fade of their own: [Light3D, its own shadow fade].
var lamps: Array = []
var shadow_tier := 2
var jumps := 0
## (cells by (x, z) of their key, for a jump's refill)
var _grid := {}
var _max_share := 3.0
## 0.81: the cells as flat arrays for the tick (a box's corners, its share of the radius, in or out).
var _lo := PackedVector3Array()
var _hi := PackedVector3Array()
var _share := PackedFloat32Array()
var _in := PackedByteArray()

## The share of the radius cell `cell` is drawn out to.
func reach_of(cell: Dictionary) -> float:
	return radius * float(CLASSES[int(cell.get("k", 1))][1])

static func class_of(longest: float) -> int:
	for k in CLASSES.size():
		if longest <= float(CLASSES[k][0]): return k
	return -1

## Every drawn thing under `roots` (each a Node3D already holding the district's built nodes), grouped into cells by
## the centre of its box and its size. `skip`: nodes (and all under them) left alone. In one go (behind a board).
func index(roots: Array, skip: Array = []) -> void:
	begin(roots, skip)
	while not step(1 << 30): pass

# ---------------------------------------------------------------- sliced indexing
var _stack: Array = []
var _skip: Array = []
var _by_key := {}
var indexing := false

func begin(roots: Array, skip: Array = []) -> void:
	_stack.clear()
	_by_key.clear()
	_skip = skip
	for r in roots:
		if r != null and is_instance_valid(r): _stack.append(r)
	indexing = true

## Walks on for `budget_us`; true once everything is indexed (the cells are live from then on).
func step(budget_us: int) -> bool:
	if not indexing: return true
	var t0 := Time.get_ticks_usec()
	var n := 0
	while not _stack.is_empty():
		n += 1
		if (n & 31) == 0 and Time.get_ticks_usec() - t0 > budget_us: return false
		var node = _stack.pop_back()
		# (Freed or taken out of the tree since it was queued: a slice can be frames after the walk began.)
		if not is_instance_valid(node) or not (node as Node).is_inside_tree(): continue
		if node in _skip: continue
		if node.has_meta("never_stream") or node.has_meta("never_prune"): continue
		if node is PhysicsBody3D and not (node is StaticBody3D): continue
		if node.get_script() != null and node.has_method("pose"): continue
		if node is Light3D:
			var l := node as Light3D
			if not (l is DirectionalLight3D) and l.shadow_enabled and l.distance_fade_enabled and not l.has_meta("perf_seen"):
				lamps.append([l, l.distance_fade_shadow])
				_lamp_fade(l, l.distance_fade_shadow)
		elif node is VisualInstance3D and not (node is Camera3D) and not (node is WorldEnvironment):
			_add(node as VisualInstance3D)
		for k in node.get_children(): _stack.append(k)
	_finish()
	return true

func _add(vi: VisualInstance3D) -> void:
	var box := _box_of(vi)
	if box.size.length() <= 0.0: return
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var k := class_of(longest)
	if k < 0: return
	# (A thing that glows (a bulb, a tube, a lit window, sparks) reads from far off in the dark, whatever its size: it
	# keeps the longest reach. A sign is read from further than its size says.)
	if _glows(vi): k = CLASSES.size() - 1
	elif vi is Label3D: k = maxi(k, 2)
	var c := box.get_center()
	var key := Vector4i(floori(c.x / CELL), floori(c.y / CELL), floori(c.z / CELL), k)
	if not _by_key.has(key): _by_key[key] = {"box": box, "nodes": [], "masks": PackedInt32Array(), "inside": true, "k": k}
	var cell: Dictionary = _by_key[key]
	cell.box = (cell.box as AABB).merge(box)
	cell.nodes.append(vi)
	cell.masks.append(vi.layers)
	items += 1
	# 0.81: a district that shows a whole part again (a floor by the viewpoint, `_view`; the backstreets woken) shows
	# every node in it to the renderer: a thing whose cell is out goes straight back out.
	vi.visibility_changed.connect(_shown.bind(vi, cell))
	# The shadow budget (performance.gd owns the solo town's small things: `perf_cast`).
	if vi is GeometryInstance3D and not vi.has_meta("perf_cast"):
		var g := vi as GeometryInstance3D
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			if k == 0 or (box.size.y < FLAT and longest <= float(CLASSES[2][0])):
				shades.append([g, g.cast_shadow])
				if shadow_tier < 3: g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _glows(vi: VisualInstance3D) -> bool:
	if not vi is GeometryInstance3D: return false
	var g := vi as GeometryInstance3D
	var mats: Array = [g.material_override, g.material_overlay]
	if vi is MeshInstance3D and (vi as MeshInstance3D).mesh != null:
		var mi := vi as MeshInstance3D
		for i in mini(mi.mesh.get_surface_count(), 6): mats.append(mi.get_active_material(i))
	elif vi is CPUParticles3D and (vi as CPUParticles3D).mesh != null and (vi as CPUParticles3D).mesh.get_surface_count() > 0:
		mats.append((vi as CPUParticles3D).mesh.surface_get_material(0))
	for m in mats:
		if m is BaseMaterial3D:
			var b := m as BaseMaterial3D
			if b.emission_enabled or b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED: return true
		elif m is ShaderMaterial:
			# (The project's own glow and flame shaders.)
			var sh := (m as ShaderMaterial).shader
			if sh != null and (sh.code.contains("EMISSION") or sh.code.contains("unshaded")): return true
	return false

func _finish() -> void:
	cells = _by_key.values()
	_by_key.clear()
	_skip = []
	indexing = false
	_grid.clear()
	for i in cells.size():
		var b: AABB = cells[i].box
		var g := Vector2i(floori(b.get_center().x / CELL), floori(b.get_center().z / CELL))
		if not _grid.has(g): _grid[g] = []
		_grid[g].append(i)
	_max_share = 0.0
	for c: Array in CLASSES: _max_share = maxf(_max_share, float(c[1]))
	_lo.resize(cells.size())
	_hi.resize(cells.size())
	_share.resize(cells.size())
	_in.resize(cells.size())
	for i in cells.size():
		var b: AABB = cells[i].box
		_lo[i] = b.position
		_hi[i] = b.end
		_share[i] = float(CLASSES[int(cells[i].k)][1])
		_in[i] = 1 if bool(cells[i].inside) else 0
		cells[i]["i"] = i

static func _box_of(vi: VisualInstance3D) -> AABB:
	var local := vi.get_aabb()
	if not local.has_volume() and local.size.length() == 0.0: return AABB(vi.global_position, Vector3.ZERO)
	return vi.global_transform * local

## 0.81: the shadow budget by quality (Ultra: everything throws its own shadow again; the lamps' shadows reach out
## to SHADOW_FADE by quality, never further than their own).
func set_shadow_tier(tier: int) -> void:
	shadow_tier = tier
	for e: Array in shades:
		if not is_instance_valid(e[0]): continue
		(e[0] as GeometryInstance3D).cast_shadow = int(e[1]) if tier >= 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for e: Array in lamps:
		if is_instance_valid(e[0]): _lamp_fade(e[0] as Light3D, float(e[1]))

func _lamp_fade(l: Light3D, own: float) -> void:
	l.distance_fade_shadow = minf(own, float(SHADOW_FADE[clampi(shadow_tier, 0, SHADOW_FADE.size() - 1)]))

## (every peer, every frame) Cells looked at against the camera: out past their reach + MARGIN, in again inside it.
## At least PER_FRAME of them, then on while the tick is under `budget_us`.
var eye := Vector3.INF

## `least`: cells looked at whatever the time (0.81: the world ring shares one budget among its zones).
func tick(at: Vector3, budget_us := BUDGET_US, least := PER_FRAME) -> void:
	if not at.is_finite(): return
	var jumped := eye.is_finite() and eye.distance_squared_to(at) > JUMP * JUMP
	eye = at
	if cells.is_empty() or _in.size() != cells.size(): return
	if jumped and enabled: _refill()
	var t0 := Time.get_ticks_usec()
	var n := cells.size()
	var k := 0
	var e := eye
	var r := radius
	var on := enabled
	while k < n:
		k += 1
		_i += 1
		if _i >= n: _i = 0
		var d := (e.clamp(_lo[_i], _hi[_i]) - e).length()
		var reach := r * _share[_i]
		if _in[_i] == 1:
			if on and d > reach + MARGIN: _switch(cells[_i], false)
		elif d < reach or not on: _switch(cells[_i], true)
		if k >= least and (k & 7) == 0 and Time.get_ticks_usec() - t0 > budget_us: break

func _look(cell: Dictionary) -> void:
	var box: AABB = cell.box
	var d := (eye.clamp(box.position, box.end) - eye).length()
	var reach := reach_of(cell)
	var inside: bool = cell.inside
	if inside and enabled and d > reach + MARGIN: _switch(cell, false)
	elif not inside and (d < reach or not enabled): _switch(cell, true)

## 0.81: after a jump, every cell round the new spot that should be drawn comes in now (the grid, not the whole list).
func _refill() -> void:
	jumps += 1
	var far := radius * _max_share + MARGIN
	var r := ceili(far / CELL) + 1
	var g0 := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var list = _grid.get(g0 + Vector2i(dx, dz))
			if list == null: continue
			for i: int in list:
				var cell: Dictionary = cells[i]
				if not bool(cell.inside): _look(cell)

func _switch(cell: Dictionary, on: bool) -> void:
	cell.inside = on
	var ci: int = cell.get("i", -1)
	if ci >= 0 and ci < _in.size(): _in[ci] = 1 if on else 0
	streamed_out += -1 if on else 1
	var nodes: Array = cell.nodes
	for j in nodes.size():
		var vi = nodes[j]
		if not is_instance_valid(vi): continue
		# 0.81: out of the renderer's own lists (RenderingServer.instance_set_visible: taken out of the culling tree and
		# unpaired from every light), not off the render layers as in 0.77: a light freed later while a thing it had
		# lit sat on no layer was never unpaired from it ("BUG, indexing did not unpair geometries from light"), and
		# the game could crash at the next update. The node's own `visible` is never touched: back in, it is drawn
		# as the node says (hidden by a script meanwhile, it stays hidden).
		var rid: RID = (vi as VisualInstance3D).get_instance()
		if on:
			RenderingServer.instance_set_visible(rid, (vi as Node3D).is_visible_in_tree())
			if vi is CPUParticles3D and vi.has_meta("ring_pm"):
				vi.process_mode = int(vi.get_meta("ring_pm"))
				vi.remove_meta("ring_pm")
			elif vi is GPUParticles3D and vi.has_meta("ring_speed"):
				(vi as GPUParticles3D).speed_scale = float(vi.get_meta("ring_speed"))
				vi.remove_meta("ring_speed")
		else:
			RenderingServer.instance_set_visible(rid, false)
			if vi is CPUParticles3D and not vi.has_meta("ring_pm"):
				vi.set_meta("ring_pm", vi.process_mode)
				vi.process_mode = Node.PROCESS_MODE_DISABLED
			elif vi is GPUParticles3D and not vi.has_meta("ring_speed"):
				vi.set_meta("ring_speed", (vi as GPUParticles3D).speed_scale)
				(vi as GPUParticles3D).speed_scale = 0.0

var dead := false
func _shown(vi: VisualInstance3D, cell: Dictionary) -> void:
	if dead or bool(cell.inside) or not is_instance_valid(vi): return
	if vi.is_visible_in_tree(): RenderingServer.instance_set_visible(vi.get_instance(), false)

## Is a light at `at` past its own fade (`reach`, the fade's end) from this peer's camera? Then it is not drawn, and
## its lamp need not be worked out (outer_kit `_lamps_tick`).
func beyond(at: Vector3, reach: float) -> bool:
	return enabled and eye.is_finite() and reach > 0.0 and eye.distance_squared_to(at) > (reach + MARGIN) * (reach + MARGIN)

## Everything back in (a debug jump, a test, the ring switched off).
func all_in() -> void:
	for cell: Dictionary in cells:
		if not bool(cell.inside): _switch(cell, true)

## `bring_in` false: the district is being put away (hidden behind a seal): what is out stays out.
func forget(bring_in := true) -> void:
	if bring_in: all_in()
	dead = true
	cells.clear()
	_grid.clear()
	_stack.clear()
	_lo.clear()
	_hi.clear()
	_share.clear()
	_in.clear()
	indexing = false
