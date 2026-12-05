extends Node3D
## Survive the Night (0.85): what the squad builds round the cabin. Every piece sits on one 3 m grid laid over the
## clearing (module W x H): walls and their kin on the grid's edges (each edge two halves), floors, supports and stairs
## in its cells, corners at its crossings, ladders against an edge. Levels are H apart (a wall at level 1 stands on a
## wall at level 0, or on a floor). The host decides (placement, cost, damage, collapse); every peer keeps the same
## list (`pieces`) from the host's word and draws it: batched by kind and damage state (one MultiMesh each), simple box
## colliders (layer 2: the squad, the infected and rounds all meet them), gate leaves on their own.
##
## Rules that matter to play:
## - one standard wall (H = 2.4 m) can be climbed over (a player's edge grab reaches 2.65 m; the infected climb a lone
##   one too: survive.gd); two stacked cannot.
## - a gate is a left and a right section across the same opening: one open/closed state for both; a section alone
##   shows its missing partner (a ghost) and does not open.
## - pieces above ground need support: a wall below them or a floor beside them (walls), a support, a wall on an edge
##   or a supported neighbour (floors). What loses its support falls.

const W := 3.0
const H := 2.4
## 0.87: fifteen walls high (levels 0-14; 0.85 stopped at four).
const MAX_LEVEL := 14
const BUILD_R := 44.0
const REACH := 7.5
const THICK := .16
## 0.87: stairs and ladders set against a wall reach its top by themselves up to this many walls high (one piece a
## level); higher, a flight or a ladder is extended a level at a time (aim at it), up to MAX_LEVEL + 1 levels.
const AUTO_LEVELS := 4
## 0.87: a floor on the ground stands FLOOR_LIFT over it (0.85-0.86 drew its boards in the ground: they fought it for
## the same depth, the Z flicker), a raised one FLOOR_LIFT_UP over the tops of the walls under it (the same, there).
const FLOOR_LIFT := .16
const FLOOR_LIFT_UP := .02

## The catalogue. slot: edge / half / corner / cell / ladder. hp: health. tall: full wall height (climb and support).
## low: stepped over (the infected's way in goes over it); noclimb: nobody climbs it; thick: its depth.
## 0.92: sturdier walls take longer to break (the health below against the infected's blows, survive.gd `wall_hit`);
## `immune`: the infected cannot break it at all (the iron wall: hard to make). Rounds and blasts still wear it down.
const PIECES := {
	"wall": {"name": "Standard wall", "slot": "edge", "hp": 450.0, "tall": true},
	"half": {"name": "Half-width wall", "slot": "half", "hp": 240.0, "tall": true},
	"corner": {"name": "Corner piece", "slot": "corner", "hp": 280.0, "tall": true},
	"low": {"name": "Low barricade", "slot": "edge", "hp": 280.0, "tall": false, "low": true},
	"reinforced": {"name": "Reinforced wall", "slot": "edge", "hp": 1200.0, "tall": true},
	"slotted": {"name": "Slotted wall", "slot": "edge", "hp": 340.0, "tall": true},
	# 0.87: walls of other stuff.
	"palisade": {"name": "Log palisade", "slot": "edge", "hp": 850.0, "tall": true, "noclimb": true, "thick": .3},
	"stone": {"name": "Stone wall", "slot": "edge", "hp": 1800.0, "tall": true, "thick": .34},
	"iron": {"name": "Iron wall", "slot": "edge", "hp": 2200.0, "tall": true, "thick": .2, "immune": true},
	"sandbag": {"name": "Sandbag wall", "slot": "edge", "hp": 1000.0, "tall": false, "low": true},
	"gate_l": {"name": "Gate, left section", "slot": "gate", "hp": 420.0, "tall": true},
	"gate_r": {"name": "Gate, right section", "slot": "gate", "hp": 420.0, "tall": true},
	"floor": {"name": "Floor", "slot": "cell", "hp": 350.0, "tall": false},
	"support": {"name": "Support", "slot": "cell", "hp": 450.0, "tall": false},
	"stairs": {"name": "Stairs", "slot": "cell", "hp": 300.0, "tall": false},
	"ladder": {"name": "Ladder", "slot": "ladder", "hp": 160.0, "tall": false},
	# 0.86: the defences that fight (defences.gd).
	"sentry": {"name": "Sentry gun", "slot": "cell", "hp": 320.0, "tall": false},
	"spikes": {"name": "Spike trap", "slot": "cell", "hp": 240.0, "tall": false},
	# 0.87: a lamp on a pole that lights the ground out past the walls at night (defences.gd).
	"floodlight": {"name": "Floodlight", "slot": "cell", "hp": 200.0, "tall": false},
}
## The build bar's three groups (the wheel runs through them in this order).
const GROUPS := [["Walls", ["wall", "half", "corner", "low", "sandbag", "slotted", "palisade", "reinforced", "stone", "iron", "gate_l", "gate_r"]],
	["Floors and climbing", ["floor", "support", "stairs", "ladder"]],
	["Defences", ["sentry", "spikes", "floodlight"]]]
const ORDER := ["wall", "half", "corner", "low", "sandbag", "slotted", "palisade", "reinforced", "stone", "iron", "gate_l", "gate_r", "floor", "support", "stairs", "ladder", "sentry", "spikes", "floodlight"]
## 0.87: whole-edge walls: one of these put on another (of a different kind) takes its place, the old one back to the builder.
const EDGE_WALLS := ["wall", "low", "reinforced", "slotted", "palisade", "stone", "iron", "sandbag"]
## Drawn parts that are not pieces of their own: a stair tower's lower levels and its top flight, a ladder's top.
const PARTS := ["stairs_u", "stairs_top", "ladder_top"]
## Which way a stair rises, by its turn: (di, dj).
const STAIR_DIR := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

var origin := Vector3.ZERO          # the grid's (0, 0) crossing, on the clearing's ground
var forest                          # forest.gd: the ground and what stands on it
var keepout: Array = []             # world AABBs nothing is built in (the cabin, its deck and stairs, their doorways)
var pieces := {}                    # id -> {t, i, j, l, r, hp, o, open}
var occ := {}                       # occupancy key -> id
var _bodies := {}                   # id -> StaticBody3D
var _leaves := {}                   # id -> Node3D (a gate section's swinging leaf)
var _ghosts := {}                   # id -> MeshInstance3D (a lone gate section's missing partner)
var _mm := {}                       # "type|state" -> MultiMeshInstance3D
var _dirty_draw := {}
var meshes := {}                    # "type|state" -> ArrayMesh (local: base centre at the origin, along +X)
var leaf_meshes := {}               # "gate_l|state" -> ArrayMesh of the leaf alone
var mats := {}
var ghost_ok: StandardMaterial3D
var ghost_bad: StandardMaterial3D
var ghost_partner: StandardMaterial3D
var ladders := {}                   # id -> InteriorPlayer.ladders entry
var changed_boxes: Array = []       # world AABBs whose solid things changed (the host's nav forgets them, sliced)
var revision := 0
var on_added: Callable              # 0.87: (id, piece) after a piece goes in / comes out (defences.gd's floodlights)
var on_removed: Callable

func setup(grid_origin: Vector3, forest_node) -> void:
	name = "Structures"
	origin = grid_origin
	forest = forest_node
	_materials()
	_make_meshes()
	fx = load("res://scripts/coop/survive/build_fx.gd").new()
	add_child(fx)
	fx.setup(self)

# ---------------------------------------------------------------- the grid

func vertex(i: int, j: int, l: int) -> Vector3:
	return origin + Vector3(i * W, l * H, j * W)

func cell_centre(i: int, j: int, l: int) -> Vector3:
	return origin + Vector3((i + .5) * W, l * H, (j + .5) * W)

## A slot's piece transform (base centre, its local +X along the edge, +Z its face out).
func transform_of(p: Dictionary) -> Transform3D:
	var t: String = p.t
	var i: int = p.i
	var j: int = p.j
	var l: int = p.l
	var r: int = p.r
	var slot: String = PIECES[t].slot
	if slot in ["edge", "half", "gate", "ladder"]:
		var axis := r % 2
		var flip := (r / 2) % 2
		var at := origin + (Vector3((i + .5) * W, l * H, j * W) if axis == 0 else Vector3(i * W, l * H, (j + .5) * W))
		if slot == "half":
			var h := (r / 4) % 2
			var along := (Vector3.RIGHT if axis == 0 else Vector3.BACK) * W * (-.25 if h == 0 else .25)
			at += along
		elif slot == "gate":
			var along2 := (Vector3.RIGHT if axis == 0 else Vector3.BACK) * W * (-.25 if t == "gate_l" else .25)
			at += along2
		var yaw := (0.0 if axis == 0 else -PI * .5) + (PI if flip == 1 else 0.0)
		return Transform3D(Basis(Vector3.UP, yaw), at)
	if slot == "corner":
		return Transform3D(Basis(Vector3.UP, -PI * .5 * r), vertex(i, j, l))
	# Cells: a stair turned to rise toward its direction; a floodlight to light that way.
	var yaw2 := 0.0
	if t == "stairs" or t == "floodlight":
		var d: Vector2i = STAIR_DIR[r % 4]
		yaw2 = atan2(float(d.x), float(d.y))
	var c := cell_centre(i, j, l)
	if t == "floor": c.y += FLOOR_LIFT if l == 0 else FLOOR_LIFT_UP
	return Transform3D(Basis(Vector3.UP, yaw2), c)

## 0.87: how many levels a piece spans (stairs and ladders: `h`, one or more; the rest one).
static func levels_of(p: Dictionary) -> int:
	return maxi(1, int(p.get("h", 1))) if str(p.get("t", "")) in ["stairs", "ladder"] else 1

## The occupancy keys a piece takes.
static func keys_of(p: Dictionary) -> Array:
	var t: String = p.t
	var i: int = p.i
	var j: int = p.j
	var l: int = p.l
	var r: int = p.r
	var slot: String = PIECES[t].slot
	var axis := r % 2
	match slot:
		"edge": return [_hk(axis, i, j, l, 0), _hk(axis, i, j, l, 1)]
		"half": return [_hk(axis, i, j, l, (r / 4) % 2)]
		"gate": return [_hk(axis, i, j, l, 0 if t == "gate_l" else 1)]
		"corner":
			match r % 4:
				0: return [_hk(0, i, j, l, 0), _hk(1, i, j, l, 0)]
				1: return [_hk(0, i - 1, j, l, 1), _hk(1, i, j, l, 0)]
				2: return [_hk(0, i - 1, j, l, 1), _hk(1, i, j - 1, l, 1)]
				_: return [_hk(0, i, j, l, 0), _hk(1, i, j - 1, l, 1)]
		"ladder":
			var out_l: Array = []
			for k in levels_of(p): out_l.append("l%d,%d,%d,%d,%d" % [axis, i, j, l + k, (r / 2) % 2])
			return out_l
	if t == "floor": return ["f%d,%d,%d" % [i, j, l]]
	var out: Array = []
	for k in levels_of(p): out.append("v%d,%d,%d" % [i, j, l + k])
	return out

static func _hk(axis: int, i: int, j: int, l: int, h: int) -> String:
	return "e%d,%d,%d,%d,%d" % [axis, i, j, l, h]

## The two cells an edge parts: [minus side, plus side] (axis 0: -z / +z; axis 1: -x / +x).
static func edge_cells(axis: int, i: int, j: int) -> Array:
	return [Vector2i(i, j - 1), Vector2i(i, j)] if axis == 0 else [Vector2i(i - 1, j), Vector2i(i, j)]

func piece_at(key: String) -> Dictionary:
	var id = occ.get(key)
	return pieces.get(id, {}) if id != null else {}

## Something tall standing on (any half of) an edge at a level.
func tall_on_edge(axis: int, i: int, j: int, l: int) -> bool:
	for h in 2:
		var p := piece_at(_hk(axis, i, j, l, h))
		if not p.is_empty() and bool(PIECES[p.t].tall): return true
	return false

func edge_blocked(axis: int, i: int, j: int, l: int) -> bool:
	for h in 2:
		if occ.has(_hk(axis, i, j, l, h)): return true
	return false

func floor_at(i: int, j: int, l: int) -> bool:
	return occ.has("f%d,%d,%d" % [i, j, l])

func volume_at(i: int, j: int, l: int) -> String:
	var p := piece_at("v%d,%d,%d" % [i, j, l])
	return "" if p.is_empty() else str(p.t)

# ---------------------------------------------------------------- choosing a slot (the builder's preview)

## The slot for `t` turned `r` that the aim point `hit` (world) picks; `stick` is the slot shown last (kept while the
## aim stays near it, so the preview holds still instead of flicking between edges).
func slot_for(t: String, r: int, hit: Vector3, hit_piece: Dictionary, stick: Dictionary, eye := Vector3.INF, auto := true) -> Dictionary:
	# 0.87: stairs and ladders snap to the wall they are aimed at (or stand by) and reach its top; aimed at one of
	# their own kind, they make it a level taller.
	if t == "stairs" or t == "ladder":
		var climb := _climb_slot(t, r, hit, hit_piece, eye, auto)
		if not climb.is_empty(): return climb
	var local := hit - origin
	var l := clampi(int(floor((local.y + .35) / H)), 0, MAX_LEVEL)
	# Aimed at the top of a tall piece: the level above it.
	if not hit_piece.is_empty() and bool(PIECES[hit_piece.t].tall) and hit.y > origin.y + (int(hit_piece.l) + 1) * H - .45:
		l = mini(int(hit_piece.l) + 1, MAX_LEVEL)
	elif not hit_piece.is_empty() and str(hit_piece.t) == "floor" and hit.y > origin.y + int(hit_piece.l) * H - .2:
		l = int(hit_piece.l)
	var slot: String = PIECES[t].slot
	var out := {"t": t, "r": r, "l": l, "i": 0, "j": 0}
	if slot in ["edge", "half", "gate", "ladder"]:
		var axis := r % 2
		if axis == 0:
			out.i = int(floor(local.x / W))
			out.j = int(round(local.z / W))
		else:
			out.i = int(round(local.x / W))
			out.j = int(floor(local.z / W))
		if slot == "half":
			var along: float = (local.x / W - out.i) if axis == 0 else (local.z / W - out.j)
			out.r = (r % 4) + (4 if along > .5 else 0)
	elif slot == "corner":
		out.i = int(round(local.x / W))
		out.j = int(round(local.z / W))
	else:
		out.i = int(floor(local.x / W))
		out.j = int(floor(local.z / W))
	# Hold the last one while the aim is still near it.
	if not stick.is_empty() and str(stick.t) == t and int(stick.r) % 4 == r % 4 and int(stick.l) == l and not stick.has("ext"):
		var c := transform_of(stick).origin
		if Vector2(c.x - hit.x, c.z - hit.z).length() < W * .62: return stick
	if t in ["stairs", "ladder"]: out.h = auto_levels(out)
	if t == "floodlight" and auto: out.r = lamp_facing(out)
	return out

## 0.93: a floodlight is never left shining into a wall (the owner: built "in front of walls"): the facing asked for
## while its beam has a clear throw (over a single wall is clear: the lamp is above it), else whichever of the four
## throws farthest. Every placer (survive.gd `try_place`) and the builder's preview.
const LAMP_CLEAR := 12.0
func lamp_facing(p: Dictionary) -> int:
	var want := int(p.get("r", 0)) % 4
	var best := want
	var best_d := -1.0
	# (The way asked, then straight back from it, then the two sides.)
	for k in [0, 2, 1, 3]:
		var q := p.duplicate()
		q.r = (want + k) % 4
		var d := _lamp_throw(q)
		if k == 0 and d >= LAMP_CLEAR: return want
		if d > best_d + 1.0:
			best_d = d
			best = int(q.r)
	return best

## How far floodlight `p`'s beam gets (its middle and its lower part, averaged) before something upright stops it:
## the ground or a floor where its pool falls is no stop (the full reach).
const LAMP_REACH := 16.0
func _lamp_throw(p: Dictionary) -> float:
	if not is_inside_tree(): return LAMP_REACH
	var xf := transform_of(p)
	var head: Basis = xf.basis * Basis(Vector3.RIGHT, LAMP_TILT)
	var at: Vector3 = xf * LAMP_AT
	var space := get_world_3d().direct_space_state
	var sum := 0.0
	for dip: float in [0.0, .16]:
		var dir: Vector3 = (head * Basis(Vector3.RIGHT, dip)) * Vector3(0, 0, 1)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + dir * LAMP_REACH, 2))
		if hit.is_empty() or (hit.normal as Vector3).y > .6: sum += LAMP_REACH
		else: sum += at.distance_to(hit.position)
	return sum * .5

## 0.87: a stair or ladder slot from what the aim is on: an extension of one of the same kind, or snapped to a wall
## (the builder's side of it, from the lowest level there is ground or a floor to stand on). Empty: neither.
func _climb_slot(t: String, r: int, hit: Vector3, hit_piece: Dictionary, eye: Vector3, auto: bool) -> Dictionary:
	if not hit_piece.is_empty() and str(hit_piece.t) == t:
		var id := id_of(hit_piece)
		var q := hit_piece.duplicate()
		q.erase("hp")
		q.erase("o")
		q.erase("open")
		q.h = levels_of(hit_piece) + 1
		q.ext = id
		return q
	var wall := hit_piece
	if wall.is_empty() or not PIECES[wall.t].slot in ["edge", "half", "gate"] or not bool(PIECES[wall.t].tall):
		if t == "ladder" or not auto: return {}
		# Stairs aimed at the ground: they turn to the tallest wall round their cell (if there is one).
		var local := hit - origin
		var l := clampi(int(floor((local.y + .35) / H)), 0, MAX_LEVEL)
		if not hit_piece.is_empty() and str(hit_piece.t) == "floor": l = int(hit_piece.l)
		var c := Vector2i(int(floor(local.x / W)), int(floor(local.z / W)))
		var best := -1
		var most := 0
		for k in 4:
			var rr := (r + k) % 4
			var d: Vector2i = STAIR_DIR[rr]
			var n := _stack(c, c + d, l)
			if n > most:
				most = n
				best = rr
		if best < 0: return {}
		var s := {"t": t, "i": c.x, "j": c.y, "l": l, "r": best}
		s.h = auto_levels(s)
		return s
	var axis := int(wall.r) % 2
	var wi: int = wall.i
	var wj: int = wall.j
	var cells: Array = edge_cells(axis, wi, wj)
	# The builder's side of it.
	var from := eye if eye.is_finite() else hit
	var mid := transform_of(wall).origin
	var normal := Vector3(0, 0, 1) if axis == 0 else Vector3(1, 0, 0)
	var plus := (from - mid).dot(normal) >= 0.0
	var mine: Vector2i = cells[1] if plus else cells[0]
	var other: Vector2i = cells[0] if plus else cells[1]
	# From the lowest level under the aimed one with ground or a floor under the builder's side.
	var base := int(wall.l)
	while base > 0 and not floor_at(mine.x, mine.y, base) and _stack(mine, other, base - 1) > 0: base -= 1
	if t == "stairs":
		var d2 := other - mine
		var s2 := {"t": t, "i": mine.x, "j": mine.y, "l": base, "r": STAIR_DIR.find(d2)}
		s2.h = auto_levels(s2)
		return s2
	# A ladder on the wall's edge, its face (the climber) toward the builder: r's flip picks the side.
	var s3 := {"t": t, "i": wi, "j": wj, "l": base, "r": axis}
	for rr2 in [axis, axis + 2]:
		s3.r = rr2
		if ladder_cells(s3)[0] == mine: break
	s3.h = auto_levels(s3)
	return s3

## 0.87: how many tall pieces stand stacked on the edge between two neighbouring cells, from level l up.
func _stack(a: Vector2i, b: Vector2i, l: int) -> int:
	var n := 0
	while l + n <= MAX_LEVEL and _edge_between_tall(a, b, l + n): n += 1
	return n

## 0.87: the levels a new stair or ladder reaches by itself: the wall it rises to or leans on, up to AUTO_LEVELS
## (one when there is no wall there).
func auto_levels(p: Dictionary) -> int:
	var l: int = p.l
	var n := 0
	if str(p.t) == "stairs":
		var d: Vector2i = STAIR_DIR[int(p.r) % 4]
		var c := Vector2i(int(p.i), int(p.j))
		n = _stack(c, c + d, l)
	else:
		var axis := int(p.r) % 2
		while l + n <= MAX_LEVEL and tall_on_edge(axis, int(p.i), int(p.j), l + n): n += 1
	return clampi(n, 1, mini(AUTO_LEVELS, MAX_LEVEL + 1 - l))

## 0.87: what placing `p` takes from the builder's pieces (a stair or ladder a level each; an extension the new levels).
func cost_of(p: Dictionary) -> int:
	if p.has("ext"):
		var q: Dictionary = pieces.get(int(p.ext), {})
		return maxi(1, levels_of(p) - (levels_of(q) if not q.is_empty() else 0))
	return levels_of(p)

## 0.87: the piece `p` takes the place of (-1: none): the stair or ladder it extends, or a whole-edge wall of another
## kind on the same edge (that wall goes back to the builder).
func replace_target(p: Dictionary) -> int:
	var t := str(p.get("t", ""))
	if p.has("ext"):
		var q: Dictionary = pieces.get(int(p.ext), {})
		if q.is_empty() or str(q.t) != t: return -1
		if int(q.i) != int(p.i) or int(q.j) != int(p.j) or int(q.l) != int(p.l) or int(q.r) != int(p.r): return -1
		return int(p.ext)
	if not t in EDGE_WALLS: return -1
	var ks := keys_of(p)
	var id = occ.get(ks[0])
	if id == null: return -1
	for k in ks:
		if occ.get(k) != id: return -1
	var old: Dictionary = pieces[id]
	if str(old.t) == t or not str(old.t) in EDGE_WALLS: return -1
	return int(id)

## 0.88: the middles built round (the cabin's; the arena has two), each with BUILD_R of ground.
var centres: Array = []
var side_of: Callable
func in_area(at: Vector3) -> bool:
	if centres.is_empty(): return Vector2(at.x - origin.x, at.z - origin.z).length() <= BUILD_R
	for c: Vector3 in centres:
		if Vector2(at.x - c.x, at.z - c.z).length() <= BUILD_R: return true
	return false

# ---------------------------------------------------------------- the rules

## Why `p` cannot go where it is ("" when it can). `stock`: pieces of its kind the builder has (-1: no limit);
## `builder`: where they stand (INF: no reach check); `bodies`: who stands where ([Vector3]).
func why_not(p: Dictionary, stock: int, builder: Vector3, bodies: Array) -> String:
	var t: String = p.t
	if not PIECES.has(t): return "Unknown piece"
	var cost := cost_of(p)
	if stock == 0: return "No pieces left"
	if stock > 0 and stock < cost: return "Needs %d (you have %d)" % [cost, stock]
	if int(p.l) < 0 or int(p.l) + levels_of(p) - 1 > MAX_LEVEL: return "As high as it goes"
	var xf := transform_of(p)
	var box := _box_of(p, xf)
	var centre := box.get_center()
	if not in_area(centre): return "Outside the build area"
	var swap := replace_target(p)
	for k in keys_of(p):
		if occ.has(k) and int(occ[k]) != swap: return "Socket taken"
	if p.has("ext") and swap < 0: return "Socket taken"
	if builder.is_finite() and Vector2(centre.x - builder.x, centre.z - builder.z).length() > REACH: return "Too far"
	for b: AABB in keepout:
		if b.intersects(box.grow(-.05)): return "Too close to the cabin"
	# A wall that holds something up is only swapped for one that can.
	if swap >= 0 and not p.has("ext"):
		var old: Dictionary = pieces[swap]
		if bool(PIECES[old.t].tall) and not bool(PIECES[t].tall) and _holds_above(old): return "Holds up what is above"
		return ""
	# (An extension: only its new top level has to be clear of people.)
	if p.has("ext"):
		var top := p.duplicate()
		top.erase("ext")
		top.l = int(p.l) + levels_of(p) - 1
		top.h = 1
		box = _box_of(top, transform_of(top))
	var l: int = p.l
	if l == 0 and not p.has("ext"):
		var foot := box.grow(-.05)
		for c in [foot.position, foot.position + Vector3(foot.size.x, 0, 0), foot.position + Vector3(0, 0, foot.size.z), foot.end, centre]:
			var lx: float = (c as Vector3).x - forest.ORIGIN.x
			var lz: float = (c as Vector3).z - forest.ORIGIN.z
			if absf(forest.height(lx, lz) - (origin.y - forest.ORIGIN.y)) > .3: return "Blocked terrain"
		if forest.obstacle(Vector2(centre.x - forest.ORIGIN.x, centre.z - forest.ORIGIN.z), maxf(box.size.x, box.size.z) * .5): return "Blocked terrain"
	# (0.88: nobody builds round the enemy's cabin.)
	if side_of.is_valid() and not side_of.call(p, centre): return "Not your ground"
	for at: Vector3 in bodies:
		if box.grow(.28).has_point(at + Vector3.UP * .9): return "Someone is in the way"
	var sup := _support_reason(p)
	if sup != "": return sup
	return _access_reason(p)

func _box_of(p: Dictionary, xf: Transform3D) -> AABB:
	var t: String = p.t
	var n := levels_of(p)
	var size := Vector3(W, H, float(PIECES[t].get("thick", THICK)) + .1)
	var off := Vector3(0, H * .5, 0)
	match PIECES[t].slot:
		"half", "gate": size = Vector3(W * .5, H, THICK + .1)
		"corner":
			size = Vector3(W * .5, H, W * .5)
			off = Vector3(W * .25, H * .5, W * .25)
		"cell":
			size = Vector3(W, H * n if t != "floor" else .3, W)
			off = Vector3(0, H * n * .5 if t != "floor" else -.1, 0)
			if t == "sentry":
				size = Vector3(1.3, 1.6, 1.3)
				off = Vector3(0, .8, 0)
			elif t == "spikes":
				size = Vector3(W - .2, .5, W - .2)
				off = Vector3(0, .25, 0)
			elif t == "floodlight":
				size = Vector3(1.1, 3.4, 1.1)
				off = Vector3(0, 1.7, 0)
		"ladder":
			size = Vector3(.8, H * n + .4, .8)
			off = Vector3(0, H * n * .5, .45)
	if bool(PIECES[t].get("low", false)):
		size.y = 1.05
		off.y = .52
		size.z = maxf(size.z, .6)
	var b := AABB(off - size * .5, size)
	return xf * b

## 0.87: something at the level above leans on this tall piece (a wall stacked on it, a floor beside its top).
func _holds_above(p: Dictionary) -> bool:
	var axis := int(p.r) % 2
	var l := int(p.l) + 1
	if l > MAX_LEVEL: return false
	if tall_on_edge(axis, int(p.i), int(p.j), l) or edge_blocked(axis, int(p.i), int(p.j), l): return true
	for c: Vector2i in edge_cells(axis, int(p.i), int(p.j)):
		if floor_at(c.x, c.y, l): return true
	return false

## Support: a piece above the ground needs something to stand on.
func _support_reason(p: Dictionary) -> String:
	var t: String = p.t
	var l: int = p.l
	var i: int = p.i
	var j: int = p.j
	if l == 0:
		if t == "ladder": return _ladder_holds(p)
		return ""
	var slot: String = PIECES[t].slot
	if slot in ["edge", "half", "gate"]:
		var axis := int(p.r) % 2
		if tall_on_edge(axis, i, j, l - 1): return ""
		for c: Vector2i in edge_cells(axis, i, j):
			if floor_at(c.x, c.y, l): return ""
		return "Needs support"
	if slot == "corner":
		for k in keys_of(p):
			var q := piece_at(_relevel(k, l - 1))
			if not q.is_empty() and bool(PIECES[q.t].tall): return ""
		return "Needs support"
	if t == "floor":
		return "" if _floor_held(i, j, l, true) else "Needs support"
	if t in ["support", "stairs", "sentry", "spikes", "floodlight"]:
		if floor_at(i, j, l) or volume_at(i, j, l - 1) in ["support", "stairs"]: return ""
		return "Needs support"
	if t == "ladder":
		var stand: Vector2i = ladder_cells(p)[0]
		if not floor_at(stand.x, stand.y, l): return "Needs support"
		return _ladder_holds(p)
	return ""

static func _relevel(k: String, l: int) -> String:
	var parts := k.substr(1).split(",")
	parts[3] = str(l)
	return k.substr(0, 1) + ",".join(parts)

## 0.87: a ladder is fixed to a wall on its edge (at its foot's level), or reaches a floor at its top (either side).
## (0.85 needed the floor above, always.)
func _ladder_holds(p: Dictionary) -> String:
	var axis := int(p.r) % 2
	if tall_on_edge(axis, int(p.i), int(p.j), int(p.l)): return ""
	var top_l := int(p.l) + levels_of(p)
	for c: Vector2i in ladder_cells(p):
		if floor_at(c.x, c.y, top_l): return ""
	return "Ladder needs a wall or a floor above"

## 0.87: where a ladder's climber steps off at its top: a floor beyond the edge, else one on their own side, else
## nowhere (Vector3.INF: they stop at the top, eyes over the wall).
func ladder_off(p: Dictionary) -> Vector3:
	var cells := ladder_cells(p)
	var top_l := int(p.l) + levels_of(p)
	var out := transform_of(p).basis.z
	var beyond: Vector2i = cells[1]
	if floor_at(beyond.x, beyond.y, top_l): return cell_centre(beyond.x, beyond.y, top_l) - out * .6 + Vector3.UP * FLOOR_LIFT_UP
	var mine: Vector2i = cells[0]
	if floor_at(mine.x, mine.y, top_l): return cell_centre(mine.x, mine.y, top_l) + out * .2 + Vector3.UP * FLOOR_LIFT_UP
	return Vector3.INF

## A ladder's two cells: [where the climber stands (its face side), where the top steps off to].
func ladder_cells(p: Dictionary) -> Array:
	var xf := transform_of(p)
	var face := xf.basis.z
	return [cell_of(xf.origin + face * W * .5), cell_of(xf.origin - face * W * .5)]

## A floor at level l is held by a support under it, a tall piece on one of its edges below, or a held neighbour
## (one cell out at most).
func _floor_held(i: int, j: int, l: int, neighbours: bool) -> bool:
	if l == 0: return true
	if volume_at(i, j, l - 1) == "support": return true
	if tall_on_edge(0, i, j, l - 1) or tall_on_edge(0, i, j + 1, l - 1) or tall_on_edge(1, i, j, l - 1) or tall_on_edge(1, i + 1, j, l - 1): return true
	if neighbours:
		for d: Vector2i in STAIR_DIR:
			if floor_at(i + d.x, j + d.y, l) and _floor_held(i + d.x, j + d.y, l, false): return true
	return false

## Access: stairs need headroom over their flights, a ladder clear ground, a gate room to swing. (0.87: stairs no
## longer need a floor to reach or a clear way on and off: a flight up to the top of a wall is a lookout.)
func _access_reason(p: Dictionary) -> String:
	var t: String = p.t
	var i: int = p.i
	var j: int = p.j
	var l: int = p.l
	var n := levels_of(p)
	if t == "stairs":
		for k in range(1, n + 1):
			if floor_at(i, j, l + k): return "No headroom"
	elif t == "floor":
		if volume_at(i, j, l - 1) == "stairs": return "No headroom"
	elif t in ["support"]:
		for axis in 2:
			for k in 2:
				var ii := i + (k if axis == 1 else 0)
				var jj := j + (k if axis == 0 else 0)
				if _gate_on(axis, ii, jj, l): return "Gate needs clearance"
	elif PIECES[t].slot == "gate":
		var axis := int(p.r) % 2
		for c: Vector2i in edge_cells(axis, i, j):
			if volume_at(c.x, c.y, l) != "": return "Gate needs clearance"
		if occ.has("l%d,%d,%d,%d,0" % [axis, i, j, l]) or occ.has("l%d,%d,%d,%d,1" % [axis, i, j, l]): return "Gate needs clearance"
	elif t == "ladder":
		var stand: Vector2i = ladder_cells(p)[0]
		for k in n:
			if volume_at(stand.x, stand.y, l + k) != "": return "Ladder needs clear ground"
			if k > 0 and floor_at(stand.x, stand.y, l + k): return "No headroom"
	return ""

func _gate_on(axis: int, i: int, j: int, l: int) -> bool:
	for h in 2:
		var q := piece_at(_hk(axis, i, j, l, h))
		if not q.is_empty() and PIECES[q.t].slot == "gate": return true
	return false

## Is there a tall piece on the edge between two neighbouring cells at a level?
func _edge_between_tall(a: Vector2i, b: Vector2i, l: int) -> bool:
	if a.y == b.y: return tall_on_edge(1, maxi(a.x, b.x), a.y, l)
	return tall_on_edge(0, a.x, maxi(a.y, b.y), l)

## The ids of the pieces left without support (the host drops them after something breaks).
func unsupported() -> Array:
	var out: Array = []
	var levels: Array = pieces.keys()
	levels.sort_custom(func(a, b): return int(pieces[a].l) < int(pieces[b].l))
	for id in levels:
		var p: Dictionary = pieces[id]
		if int(p.l) == 0 and str(p.t) != "ladder": continue
		if _support_reason(p) != "": out.append(id)
	return out

## Gate pairs: the other section of the same opening (an empty dictionary when it is alone).
func partner_of(id: int) -> Dictionary:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty() or PIECES[p.t].slot != "gate": return {}
	var other_t := "gate_r" if str(p.t) == "gate_l" else "gate_l"
	var q := piece_at(_hk(int(p.r) % 2, int(p.i), int(p.j), int(p.l), 1 if str(p.t) == "gate_l" else 0))
	if q.is_empty() or str(q.t) != other_t: return {}
	return q

func id_of(p: Dictionary) -> int:
	return int(occ.get(keys_of(p)[0], -1))

# ---------------------------------------------------------------- pieces in and out (every peer)

func add_piece(id: int, p: Dictionary) -> void:
	if pieces.has(id): remove_piece(id)
	pieces[id] = p
	for k in keys_of(p): occ[k] = id
	_make_body(id)
	_mark(p.t, _state(p))
	_refresh_gate(id)
	var q := partner_of(id)
	if not q.is_empty(): _refresh_gate(id_of(q))
	if str(p.t) == "floor": refresh_ladders()
	changed_boxes.append(_box_of(p, transform_of(p)).grow(.6))
	revision += 1
	if on_added.is_valid(): on_added.call(id, p)

func remove_piece(id: int) -> void:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty(): return
	var partner := partner_of(id)
	for k in keys_of(p):
		if occ.get(k) == id: occ.erase(k)
	pieces.erase(id)
	for d in [_bodies, _leaves, _ghosts]:
		if d.has(id):
			if is_instance_valid(d[id]): d[id].queue_free()
			d.erase(id)
	if ladders.has(id):
		InteriorPlayer.ladders.erase(ladders[id])
		ladders.erase(id)
	_mark(p.t, _state(p))
	if not partner.is_empty(): _refresh_gate(id_of(partner))
	if str(p.t) == "floor": refresh_ladders()
	changed_boxes.append(_box_of(p, transform_of(p)).grow(.6))
	revision += 1
	if on_removed.is_valid(): on_removed.call(id, p)

func set_hp(id: int, hp: float) -> void:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty(): return
	var was := _state(p)
	p.hp = hp
	var now := _state(p)
	if now != was:
		_mark(p.t, was)
		_mark(p.t, now)
		if _leaves.has(id): _refresh_gate(id)

func set_open(id: int, open: bool) -> void:
	for pid in [id, id_of(partner_of(id))]:
		var p: Dictionary = pieces.get(pid, {})
		if p.is_empty(): continue
		p.open = open
		_refresh_gate(pid)
		changed_boxes.append(_box_of(p, transform_of(p)).grow(1.2))

## 0, 1 or 2: whole, damaged, nearly through.
func _state(p: Dictionary) -> int:
	var f := float(p.hp) / max_hp_of(p)
	return 0 if f > .66 else (1 if f > .33 else 2)

func max_hp(t: String) -> float: return float(PIECES[t].hp)

## 0.87: a stair tower or a long ladder has the health of one piece a level.
func max_hp_of(p: Dictionary) -> float: return float(PIECES[p.t].hp) * levels_of(p)

## 0.87: what a piece is drawn as, [mesh kind, transform] each: a stair tower a part a level (the turning flights,
## the straight one on top), a ladder a length a level and its top.
const DRAW_KINDS := {"stairs": ["stairs", "stairs_u", "stairs_top"], "ladder": ["ladder", "ladder_top"]}
func draws(p: Dictionary) -> Array:
	var t: String = p.t
	var xf := transform_of(p)
	var n := levels_of(p)
	if t == "stairs" and n > 1:
		var out: Array = []
		for k in n - 1: out.append(["stairs_u", xf.translated(Vector3.UP * H * k)])
		out.append(["stairs_top", xf.translated(Vector3.UP * H * (n - 1))])
		return out
	if t == "ladder":
		var out2: Array = []
		for k in n: out2.append(["ladder", xf.translated(Vector3.UP * H * k)])
		out2.append(["ladder_top", xf.translated(Vector3.UP * H * n)])
		return out2
	return [[t, xf]]

func _mark(t: String, state: int) -> void:
	for k in DRAW_KINDS.get(t, [t]): _dirty_draw["%s|%d" % [k, state]] = true

## 0.92: where each piece is drawn: "kind|state" -> {id: [[instance, transform], ...]} (build_fx.gd moves a piece's
## instances while it shakes, settles in or falls).
var _where := {}
var fx                              # build_fx.gd (every game)

## Each frame: the batches that changed drawn again (and 0.92: the pieces in motion moved).
func redraw() -> void:
	if not _dirty_draw.is_empty(): _redraw_batches()
	if fx != null: fx.frame(get_process_delta_time())

func _redraw_batches() -> void:
	var by := {}
	var who := {}
	for id in pieces:
		var p: Dictionary = pieces[id]
		var s := _state(p)
		for d: Array in draws(p):
			var k := "%s|%d" % [d[0], s]
			if not _dirty_draw.has(k): continue
			if not by.has(k):
				by[k] = []
				who[k] = []
			by[k].append(d[1])
			who[k].append(id)
	for k: String in _dirty_draw:
		var list: Array = by.get(k, [])
		var ids: Array = who.get(k, [])
		var w := {}
		for n in ids.size(): (w.get_or_add(ids[n], []) as Array).append([n, list[n]])
		_where[k] = w
		var mmi: MultiMeshInstance3D = _mm.get(k)
		if mmi == null:
			if list.is_empty() or not meshes.has(k): continue
			mmi = MultiMeshInstance3D.new()
			mmi.name = "Built " + k
			mmi.set_meta("no_range", true)
			# (0.92: build_fx.gd moves its instances in drawn frames while a piece shakes or settles in.)
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[k]
			mmi.multimesh = mm
			add_child(mmi)
			_mm[k] = mmi
		var m: MultiMesh = mmi.multimesh
		if list.is_empty():
			# 0.92: an emptied batch keeps its buffer, hidden (Godot 4.7: a MultiMesh taken to no instances right after
			# its instances were moved logs "Buffer argument is not a valid buffer" from the renderer).
			m.visible_instance_count = 0
			mmi.visible = false
			continue
		m.visible_instance_count = -1
		m.instance_count = list.size()
		for n in list.size(): m.set_instance_transform(n, list[n])
		mmi.visible = true
	_dirty_draw.clear()
	if fx != null: fx.redrawn()

## 0.92 (build_fx.gd): piece `id`'s drawn instances: [[MultiMesh, instance, transform], ...] (empty while not drawn).
func instances_of(id: int) -> Array:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty(): return []
	var s := _state(p)
	var out: Array = []
	for kind: String in DRAW_KINDS.get(str(p.t), [str(p.t)]):
		var k := "%s|%d" % [kind, s]
		var mmi: MultiMeshInstance3D = _mm.get(k)
		if mmi == null: continue
		for e: Array in (_where.get(k, {}) as Dictionary).get(id, []):
			if int(e[0]) < mmi.multimesh.instance_count: out.append([mmi.multimesh, e[0], e[1]])
	return out

# ---------------------------------------------------------------- colliders, gates, ladders

func _make_body(id: int) -> void:
	var p: Dictionary = pieces[id]
	var t: String = p.t
	var xf := transform_of(p)
	var body := StaticBody3D.new()
	body.name = "Piece %d" % id
	body.collision_layer = 2
	body.collision_mask = 0
	body.transform = xf
	body.set_meta("piece", id)
	body.set_meta("surface", {"stone": "stone", "iron": "metal", "reinforced": "metal", "sandbag": "fabric", "sentry": "metal", "floodlight": "metal", "ladder": "wood"}.get(t, "wood"))
	add_child(body)
	_bodies[id] = body
	match t:
		"wall", "reinforced": _shape(body, Vector3(0, H * .5, 0), Vector3(W, H, THICK + (.1 if t == "reinforced" else 0.0)))
		"palisade", "stone", "iron": _shape(body, Vector3(0, H * .5, 0), Vector3(W, H + (.25 if t == "palisade" else 0.0), float(PIECES[t].thick)))
		"half": _shape(body, Vector3(0, H * .5, 0), Vector3(W * .5, H, THICK))
		"low": _shape(body, Vector3(0, .5, 0), Vector3(W, 1.0, .5))
		"sandbag": _shape(body, Vector3(0, .5, 0), Vector3(W, 1.0, .62))
		"floodlight":
			_shape(body, Vector3(0, .25, 0), Vector3(.9, .5, .9))
			_shape(body, Vector3(0, 1.7, 0), Vector3(.16, 3.0, .16))
		"slotted":
			_shape(body, Vector3(0, .62, 0), Vector3(W, 1.24, THICK))
			_shape(body, Vector3(0, 1.98, 0), Vector3(W, .84, THICK))
			# (The slot: 1.24 to 1.56 m, open: rounds and eyes go through, nobody else.)
			_shape(body, Vector3(-W * .5 + .1, 1.4, 0), Vector3(.2, .32, THICK))
			_shape(body, Vector3(W * .5 - .1, 1.4, 0), Vector3(.2, .32, THICK))
		"corner":
			_shape(body, Vector3(W * .25, H * .5, 0), Vector3(W * .5, H, THICK))
			_shape(body, Vector3(0, H * .5, W * .25), Vector3(THICK, H, W * .5))
		"floor":
			# (Its top is the transform's: lifted off the ground, or a hair over the walls under it.)
			_shape(body, Vector3(0, -.1, 0), Vector3(W, .2, W))
		"support":
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				_shape(body, Vector3(c.x * (W * .5 - .14), H * .5, c.y * (W * .5 - .14)), Vector3(.2, H, .2))
		"stairs":
			var n := levels_of(p)
			if n == 1:
				# One smooth ramp under the treads (H over W: 38.7 degrees), the whole width.
				_ramp(body, 0.0, W - .2, -W * .5, 0.0, W * .5, H)
			else:
				# 0.87, a tower: each level below the top turns on itself in the cell (up the left lane toward the
				# wall to a landing half a level up, back up the right lane to a landing at the far end a level up:
				# 33.7 degrees), the top level one flight up the left lane to the wall (41.6 degrees).
				for k in n - 1:
					var y0 := H * k
					_ramp(body, -LANE_X, LANE_W, -STAIR_LAND, y0, STAIR_LAND, y0 + H * .5)
					_shape(body, Vector3(0, y0 + H * .5 - .07, (STAIR_LAND + W * .5 - .04) * .5), Vector3(W - .1, .14, W * .5 - .04 - STAIR_LAND))
					_ramp(body, LANE_X, LANE_W, STAIR_LAND, y0 + H * .5, -STAIR_LAND, y0 + H)
					_shape(body, Vector3(0, y0 + H - .07, -(STAIR_LAND + W * .5 - .04) * .5), Vector3(W - .1, .14, W * .5 - .04 - STAIR_LAND))
				_ramp(body, -LANE_X, LANE_W, -TOP_FROM, H * (n - 1), W * .5, H * n)
		"gate_l", "gate_r":
			# The post at the outer end and the beam over; the leaf has its own body.
			var outer := -W * .25 + .06 if t == "gate_l" else W * .25 - .06
			_shape(body, Vector3(outer, H * .5, 0), Vector3(.14, H, THICK + .04))
		"ladder":
			body.collision_layer = 0
			_register_ladder(id)
		"sentry":
			_shape(body, Vector3(0, .36, 0), Vector3(.95, .72, .95))
			_shape(body, Vector3(0, 1.0, 0), Vector3(.22, .6, .22))
		"spikes":
			# (Walked on to: nothing solid.)
			body.collision_layer = 0

func _shape(body: Node, at: Vector3, size: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = at
	body.add_child(c)

## 0.87: a stair tower's lanes (half the cell each), the depth of its landings at each end, where its top flight starts.
## 0.92: the turning flights end at STAIR_LAND from the middle (0.87: .9), steeper (39.8 degrees, 33.7 before) for
## landings a third deeper (.74 m, .56 before): room to turn on them with walls built round the tower (a wall's
## thickness takes up to .17 of a landing).
const LANE_X := W * .25 - .02
const LANE_W := W * .5 - .14
const STAIR_LAND := .72
## 0.92: a floodlight's lamp (its housing's middle, local) and how far it is tipped down (defences.gd aims its light so).
const LAMP_AT := Vector3(0, 3.12, .05)
const LAMP_TILT := .22
const TOP_FROM := 1.2

## A ramp in the piece's own space across x = xc (wide `width`), its top face from (z0, y0) to (z1, y1).
func _ramp(body: Node, xc: float, width: float, z0: float, y0: float, z1: float, y1: float) -> void:
	var dir := Vector3(0, y1 - y0, z1 - z0)
	var len := dir.length()
	var zb := dir / len
	var xb := Vector3.RIGHT if z1 > z0 else Vector3.LEFT
	var yb := zb.cross(xb)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(width, .2, len)
	c.shape = b
	c.transform = Transform3D(Basis(xb, yb, zb), Vector3(xc, (y0 + y1) * .5, (z0 + z1) * .5) - yb * .1)
	body.add_child(c)

func _register_ladder(id: int) -> void:
	var p: Dictionary = pieces[id]
	var n := levels_of(p)
	var edge_mid := transform_of(p).origin
	var out := transform_of(p).basis.z
	var foot := edge_mid + out * .42
	# (Climbed until the feet are at its top; then over onto a floor if there is one, else held there.)
	var box := AABB(foot + Vector3(-.45, -.2, -.45) - out * .1, Vector3(.9, H * n + 1.5, .9))
	var entry := [box, out, ladder_off(p), foot]
	ladders[id] = entry
	InteriorPlayer.ladders.append(entry)

## 0.87: a ladder's step-off changes when a floor goes in or comes out at its top.
func refresh_ladders() -> void:
	for id in ladders:
		if pieces.has(id): (ladders[id] as Array)[2] = ladder_off(pieces[id])

func _refresh_gate(id: int) -> void:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty() or PIECES[p.t].slot != "gate": return
	var body: Node3D = _bodies.get(id)
	if body == null: return
	var t: String = p.t
	var leaf: Node3D = _leaves.get(id)
	if leaf == null:
		leaf = StaticBody3D.new()
		leaf.name = "Leaf"
		(leaf as StaticBody3D).collision_layer = 2
		leaf.set_meta("piece", id)
		body.add_child(leaf)
		_leaves[id] = leaf
		var mi := MeshInstance3D.new()
		mi.name = "Leaf mesh"
		leaf.add_child(mi)
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(W * .5 - .16, H - .12, .1)
		c.shape = b
		leaf.add_child(c)
	# The leaf hangs on the outer post and swings out (toward its face) when open.
	var hinge := -W * .25 + .12 if t == "gate_l" else W * .25 - .12
	var sign := 1.0 if t == "gate_l" else -1.0
	leaf.position = Vector3(hinge, 0, 0)
	var partner := partner_of(id)
	var open := bool(p.get("open", false)) and not partner.is_empty()
	leaf.rotation.y = (-1.55 * sign) if open else 0.0
	var mi2: MeshInstance3D = leaf.get_node("Leaf mesh")
	mi2.mesh = leaf_meshes.get("%s|%d" % [t, _state(p)])
	(leaf.get_child(1) as CollisionShape3D).position = Vector3(sign * (W * .25 - .1), H * .5, 0)
	# A section alone: its missing partner drawn as a ghost in the opening.
	var ghost: MeshInstance3D = _ghosts.get(id)
	if partner.is_empty():
		if ghost == null:
			ghost = MeshInstance3D.new()
			ghost.name = "Missing partner"
			var other := "gate_r" if t == "gate_l" else "gate_l"
			ghost.mesh = meshes.get("%s|0" % other)
			ghost.material_override = ghost_partner
			ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(ghost)
			_ghosts[id] = ghost
			var lm := MeshInstance3D.new()
			lm.mesh = leaf_meshes.get("%s|0" % other)
			lm.material_override = ghost_partner
			lm.position = Vector3(W * .25 - .12 if t == "gate_l" else -W * .25 + .12, 0, 0)
			ghost.add_child(lm)
		ghost.position = Vector3(W * .5 if t == "gate_l" else -W * .5, 0, 0)
	elif ghost != null:
		ghost.queue_free()
		_ghosts.erase(id)

## Is the gate section `id` paired and shut (it blocks the way)?
func gate_shut(id: int) -> bool:
	var p: Dictionary = pieces.get(id, {})
	return not bool(p.get("open", false)) or partner_of(id).is_empty()

# ---------------------------------------------------------------- the infected's way in (host)

## Each ground cell of the build area, a cost to get from it to the squad: through open ground, over a low barricade, or
## by breaking a wall. `targets`: world points (where the squad is). Returns {cell: cost}; a figure in the area goes to
## the neighbour with the lowest cost (`next_step`), and where the way is a wall it breaks it.
const GRID_N := 16
const GRID_SIDE := GRID_N * 2 + 1
## The search runs as a job, FIELD_BUDGET_US a tick (a binary heap over the grid's cells; each edge's cost read once
## a run); `field_ready` holds the last finished one, swapped in whole when the next is done.
const FIELD_BUDGET_US := 900
var field_ready := PackedFloat32Array()
var _f_cost := PackedFloat32Array()
var _f_heap_c := PackedFloat32Array()
var _f_heap_i := PackedInt32Array()
var _f_n := 0
var _f_running := false
var _f_edges := {}

static func cell_index(c: Vector2i) -> int: return (c.x + GRID_N) * GRID_SIDE + (c.y + GRID_N)
static func index_cell(k: int) -> Vector2i: return Vector2i(k / GRID_SIDE - GRID_N, k % GRID_SIDE - GRID_N)

## 1.00: the same search in native code where it is built (scripts/horde_native.gd): the same costs, cells and order,
## the edges' costs read as `edge_cost` reads them. A run stays with the side that started it (`_f_native`).
const HordeN := preload("res://scripts/horde_native.gd")
var _f_native := false
func field_start(targets: Array) -> void:
	_f_native = HordeN.native != null
	if _f_native:
		HordeN.native.field_start(self, targets)
		return
	_f_cost.resize(GRID_SIDE * GRID_SIDE)
	_f_cost.fill(INF)
	_f_heap_c.resize(GRID_SIDE * GRID_SIDE * 4)
	_f_heap_i.resize(GRID_SIDE * GRID_SIDE * 4)
	_f_n = 0
	_f_edges.clear()
	for t: Vector3 in targets:
		var c := cell_of(t)
		if not in_grid(c): continue
		var k := cell_index(c)
		_f_cost[k] = 0.0
		_f_push(0.0, k)
	_f_running = true

func field_running() -> bool: return _f_running

## A slice of the search; true when it is done (and `field_ready` is the new one).
func field_step(budget_us: int = FIELD_BUDGET_US) -> bool:
	if not _f_running: return true
	if _f_native: return HordeN.made.field_step(self, budget_us)
	var t0 := Time.get_ticks_usec()
	while _f_n > 0:
		if Time.get_ticks_usec() - t0 > budget_us: return false
		var cost := _f_heap_c[0]
		var k := _f_heap_i[0]
		_f_pop()
		if cost > _f_cost[k]: continue
		var c := index_cell(k)
		for d: Vector2i in STAIR_DIR:
			var nb := c + d
			if not in_grid(nb): continue
			var nk := cell_index(nb)
			var ek := mini(k, nk) * 4096 + maxi(k, nk)
			var e: float = _f_edges.get(ek, -1.0)
			if e < 0.0:
				e = edge_cost(c, nb)
				_f_edges[ek] = e
			var v := cost + 1.0 + e
			if v < _f_cost[nk]:
				_f_cost[nk] = v
				_f_push(v, nk)
	_f_running = false
	field_ready = _f_cost.duplicate()
	return true

## The cost at a cell from the last finished search (INF: none, or out of the grid).
func field_at(c: Vector2i) -> float:
	if field_ready.is_empty() or not in_grid(c): return INF
	return field_ready[cell_index(c)]

func _f_push(c: float, k: int) -> void:
	if _f_n >= _f_heap_c.size():
		_f_heap_c.resize(_f_n * 2)
		_f_heap_i.resize(_f_n * 2)
	var n := _f_n
	_f_n += 1
	while n > 0:
		var parent := (n - 1) / 2
		if _f_heap_c[parent] <= c: break
		_f_heap_c[n] = _f_heap_c[parent]
		_f_heap_i[n] = _f_heap_i[parent]
		n = parent
	_f_heap_c[n] = c
	_f_heap_i[n] = k

func _f_pop() -> void:
	_f_n -= 1
	if _f_n <= 0: return
	var c := _f_heap_c[_f_n]
	var k := _f_heap_i[_f_n]
	var n := 0
	while true:
		var l := n * 2 + 1
		if l >= _f_n: break
		var r := l + 1
		var m := r if r < _f_n and _f_heap_c[r] < _f_heap_c[l] else l
		if _f_heap_c[m] >= c: break
		_f_heap_c[n] = _f_heap_c[m]
		_f_heap_i[n] = _f_heap_i[m]
		n = m
	_f_heap_c[n] = c
	_f_heap_i[n] = k

## `edge_cost` remembered until the next search starts (the figures ask it every tick).
func edge_cost_cached(a: Vector2i, b: Vector2i) -> float:
	if not in_grid(a) or not in_grid(b): return edge_cost(a, b)
	var ka := cell_index(a)
	var kb := cell_index(b)
	var ek := mini(ka, kb) * 4096 + maxi(ka, kb)
	var e: float = _f_edges.get(ek, -1.0)
	if e < 0.0:
		e = edge_cost(a, b)
		_f_edges[ek] = e
	return e

## What crossing the edge between neighbouring ground cells costs a figure (0: open).
func edge_cost(a: Vector2i, b: Vector2i) -> float:
	if HordeN.native != null: return HordeN.native.edge_cost(self, a, b)
	var axis := 1 if a.y == b.y else 0
	var i := maxi(a.x, b.x) if axis == 1 else a.x
	var j := a.y if axis == 1 else maxi(a.y, b.y)
	var worst := 0.0
	var halves_shut := 0
	for h in 2:
		var p := piece_at(_hk(axis, i, j, 0, h))
		if p.is_empty(): continue
		var t: String = p.t
		if PIECES[t].slot == "gate" and not gate_shut(occ[_hk(axis, i, j, 0, h)]): continue
		if bool(PIECES[t].get("low", false)):
			worst = maxf(worst, 2.5)
			continue
		halves_shut += 1
		# (0.92: a wall is the way in for them: dearer than a short walk round to a gap, cheaper than a long one, and
		# the more worn it is the more of them pick it. One they cannot break (iron) only when there is no other way.)
		worst = maxf(worst, IMMUNE_COST if bool(PIECES[t].get("immune", false)) else WALL_COST + float(p.hp) / WALL_HP_COST)
	# One half open: a way through (narrow).
	if halves_shut == 1 and worst > 2.5: return 1.5
	return worst

## 0.92: what a wall costs the infected's way in (cells of walk): WALL_COST + its health / WALL_HP_COST (a fresh
## standard wall 23, stone 50); one they cannot break IMMUNE_COST.
const WALL_COST := 14.0
const WALL_HP_COST := 50.0
const IMMUNE_COST := 420.0

## 0.92: the infected cannot break this piece (an iron wall).
func immune(id: int) -> bool:
	var p: Dictionary = pieces.get(id, {})
	return not p.is_empty() and bool(PIECES[p.t].get("immune", false))

## The piece (id) a figure going from cell a to cell b has to break, or -1.
func blocker(a: Vector2i, b: Vector2i) -> int:
	var axis := 1 if a.y == b.y else 0
	var i := maxi(a.x, b.x) if axis == 1 else a.x
	var j := a.y if axis == 1 else maxi(a.y, b.y)
	var best := -1
	var low := INF
	for h in 2:
		var id = occ.get(_hk(axis, i, j, 0, h))
		if id == null: continue
		var p: Dictionary = pieces[id]
		if PIECES[p.t].slot == "gate" and not gate_shut(id): continue
		if bool(PIECES[p.t].get("low", false)): continue
		# (0.92: the half they can break before the iron one.)
		var v := float(p.hp) + (1e6 if bool(PIECES[p.t].get("immune", false)) else 0.0)
		if v < low:
			low = v
			best = id
	return best

## Can the piece be climbed over (a lone tall piece on the ground with nothing stacked on it)?
func climbable(id: int) -> bool:
	var p: Dictionary = pieces.get(id, {})
	if p.is_empty() or int(p.l) != 0 or not bool(PIECES[p.t].tall) or bool(PIECES[p.t].get("noclimb", false)): return false
	return not tall_on_edge(int(p.r) % 2, int(p.i), int(p.j), 1)

func cell_of(at: Vector3) -> Vector2i:
	return Vector2i(int(floor((at.x - origin.x) / W)), int(floor((at.z - origin.z) / W)))

func in_grid(c: Vector2i) -> bool:
	return absi(c.x) <= GRID_N and absi(c.y) <= GRID_N

## Where a figure stands to hit piece `id` from the side it comes from (`from`: where it is).
func strike_spot(id: int, from: Vector3) -> Vector3:
	var p: Dictionary = pieces[id]
	var xf := transform_of(p)
	var face := xf.basis.z
	var mid := xf.origin + Vector3.UP * 0.0
	var side := 1.0 if (from - mid).dot(face) >= 0.0 else -1.0
	return mid + face * side * .75

# ---------------------------------------------------------------- the look

func _tex_mat(tex: String, scale := .55, tint := Color.WHITE, world := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/outdoor/textures/%s/albedo.jpg" % tex)
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = .88
	return m

## 0.87: the same with its normal map (the stone, the steel, the sandbags: their relief is most of their look).
func _tex_mat_n(tex: String, scale: float, tint := Color.WHITE, rough := .88, metal := 0.0) -> StandardMaterial3D:
	var m := _tex_mat(tex, scale, tint)
	var n := "res://assets/outdoor/textures/%s/normal.jpg" % tex
	if ResourceLoader.exists(n):
		m.normal_enabled = true
		m.normal_texture = load(n)
		m.normal_scale = 1.2
	m.roughness = rough
	m.metallic = metal
	return m

const KITS := ["plank", "post", "metal", "dark", "stone", "mortar", "iron", "steel", "bag", "log", "lens"]

func _materials() -> void:
	mats.plank = _tex_mat("weathered_planks", .5, Color(1.32, 1.08, .86))
	mats.post = _tex_mat("dark_wooden_planks", .8)
	mats.metal = _tex_mat("rusty_metal_sheet", .45)
	mats.plank_gate = _tex_mat("weathered_planks", .5, Color(1.25, 1.02, .82), false)
	mats.dark = _tex_mat("weathered_planks", .5, Color(.8, .66, .52))
	# 0.87: the new walls' stuff.
	mats.stone = _tex_mat_n("rustic_stone_wall_02", .55, Color(1.05, 1.02, .96))
	mats.mortar = _tex_mat_n("rough_concrete", .7, Color(.82, .8, .76))
	mats.iron = _tex_mat_n("rusty_metal_02", .42, Color.WHITE, .62, .55)
	mats.steel = _tex_mat_n("painted_metal_shutter", .6, Color(.42, .44, .42), .55, .6)
	mats.bag = _tex_mat_n("fabric_pattern_07", 1.6, Color(.78, .68, .48), .95)
	mats.log = _tex_mat_n("dark_wooden_planks", 1.3, Color(.86, .7, .55), .92)
	mats.lens = StandardMaterial3D.new()
	mats.lens.albedo_color = Color(.5, .53, .52)
	mats.lens.emission_enabled = true
	mats.lens.emission = Color(1.0, .93, .78)
	mats.lens.emission_energy_multiplier = 0.0
	mats.lens.roughness = .2
	ghost_ok = StandardMaterial3D.new()
	ghost_ok.albedo_color = Color(.55, .85, 1.0, .32)
	ghost_ok.emission_enabled = true
	ghost_ok.emission = Color(.3, .6, .9)
	ghost_ok.emission_energy_multiplier = .35
	ghost_ok.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_ok.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_ok.no_depth_test = false
	ghost_ok.cull_mode = BaseMaterial3D.CULL_DISABLED
	ghost_bad = ghost_ok.duplicate()
	ghost_bad.albedo_color = Color(1.0, .42, .3, .34)
	ghost_bad.emission = Color(.9, .3, .2)
	ghost_partner = ghost_ok.duplicate()
	ghost_partner.albedo_color = Color(1.0, .78, .4, .18)
	ghost_partner.emission = Color(.9, .6, .25)

func _make_meshes() -> void:
	for t: String in PIECES.keys() + PARTS:
		for s in 3:
			var kits := {}
			for k: String in KITS: kits[k] = InteriorBoxKit.new()
			_draw_piece(t, s, kits)
			meshes["%s|%d" % [t, s]] = _join(kits)
			if PIECES.has(t) and PIECES[t].slot == "gate":
				var lk := {"plank_gate": InteriorBoxKit.new(), "post": InteriorBoxKit.new(), "dark": InteriorBoxKit.new()}
				_draw_leaf(t, s, lk)
				leaf_meshes["%s|%d" % [t, s]] = _join(lk)

func _join(kits: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for k: String in kits:
		var kit: InteriorBoxKit = kits[k]
		if kit.is_empty(): continue
		var part := kit.commit()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[k])
	return mesh

## Boards across between two posts, from y0 to y1; `missing`: board numbers left out (the damage), `short`: split ones.
func _boards(kits: Dictionary, width: float, y0: float, y1: float, s: int, seed_i: int, x0 := 0.0, depth := 0.0) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_i * 13 + s
	var n := int(round((y1 - y0) / .27))
	var hgt := (y1 - y0) / n
	var gone: Array = []
	if s >= 1: gone.append(r.randi_range(1, n - 2))
	if s >= 2:
		gone.append(r.randi_range(0, n - 1))
		gone.append(r.randi_range(n / 2, n - 1))
	for b in n:
		var y := y0 + (b + .5) * hgt
		var tilt := r.randf_range(-.015, .015) + (r.randf_range(-.08, .08) if s >= 1 and b % 3 == 1 else 0.0)
		var kind := "plank" if s < 2 or b % 2 == 0 else "dark"
		if b in gone:
			# A split board: a stub at each end.
			for e in [-1.0, 1.0]:
				kits[kind].box(Vector3(width * .22, hgt - .03, .055), Transform3D(Basis(Vector3.FORWARD, tilt * 3.0), Vector3(x0 + e * width * .39, y, depth + .03)))
			continue
		kits[kind].box(Vector3(width - .02, hgt - .03, .06), Transform3D(Basis(Vector3.FORWARD, tilt), Vector3(x0, y, depth + .03)))
	# The boards behind (always whole: damage shows, the wall still stands).
	kits.dark.box(Vector3(width - .05, y1 - y0 - .02, .03), Transform3D(Basis.IDENTITY, Vector3(x0, (y0 + y1) * .5, depth - .05)))

func _draw_piece(t: String, s: int, kits: Dictionary) -> void:
	match t:
		"sentry":
			# A crate of planks strapped with steel, a post through it, three legs splayed under the swivel.
			_boards(kits, .9, 0.0, .72, s, 9, 0.0, .42)
			_boards(kits, .9, 0.0, .72, s, 10, 0.0, -.42)
			for e in [-1.0, 1.0]:
				kits.plank.box(Vector3(.06, .72, .86), Transform3D(Basis.IDENTITY, Vector3(e * .45, .36, 0)))
				kits.metal.box(Vector3(.96, .05, .02), Transform3D(Basis.IDENTITY, Vector3(0, .16 if e < 0 else .56, .475)))
				kits.metal.box(Vector3(.96, .05, .02), Transform3D(Basis.IDENTITY, Vector3(0, .16 if e < 0 else .56, -.475)))
			kits.dark.box(Vector3(.92, .05, .92), Transform3D(Basis.IDENTITY, Vector3(0, .745, 0)))
			kits.metal.box(Vector3(.09, .62, .09), Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)))
			for k in 3:
				var a := TAU * k / 3.0
				var out := Vector3(sin(a), 0, cos(a))
				var leg := Basis(out.cross(Vector3.UP).normalized(), -.5)
				kits.metal.box(Vector3(.04, .5, .04), Transform3D(leg, Vector3(0, .98, 0) + out * .13))
			if s >= 1: kits.dark.box(Vector3(.3, .04, .5), Transform3D(Basis(Vector3.FORWARD, .4), Vector3(.3, .5, .3)))
			return
		"spikes":
			# A frame flat on the ground, stakes sharpened and driven through it at a slant.
			for e in [-1.0, 1.0]:
				kits.post.box(Vector3(W - .3, .1, .12), Transform3D(Basis.IDENTITY, Vector3(0, .05, e * (W * .5 - .2))))
				kits.post.box(Vector3(.12, .1, W - .3), Transform3D(Basis.IDENTITY, Vector3(e * (W * .5 - .2), .05, 0)))
			kits.post.box(Vector3(W - .3, .08, .1), Transform3D(Basis.IDENTITY, Vector3(0, .04, 0)))
			kits.post.box(Vector3(.1, .08, W - .3), Transform3D(Basis.IDENTITY, Vector3(0, .04, 0)))
			var r := RandomNumberGenerator.new()
			r.seed = 71 + s
			var n := 0
			for gx in 5:
				for gz in 5:
					n += 1
					if s >= 1 and n % 4 == 0: continue
					if s >= 2 and n % 3 == 0: continue
					var at := Vector3((gx - 2) * .55 + r.randf_range(-.08, .08), 0, (gz - 2) * .55 + r.randf_range(-.08, .08))
					var lean := Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized().cross(Vector3.UP).normalized(), r.randf_range(.2, .45))
					var hgt := r.randf_range(.38, .52)
					kits.plank.box(Vector3(.05, hgt, .05), Transform3D(lean, at + lean * Vector3(0, hgt * .5, 0)))
					kits.metal.box(Vector3(.028, .08, .028), Transform3D(lean, at + lean * Vector3(0, hgt + .03, 0)))
			return
		"wall", "reinforced", "slotted":
			for e in [-1.0, 1.0]:
				kits.post.box(Vector3(.14, H, .16), Transform3D(Basis.IDENTITY, Vector3(e * (W * .5 - .07), H * .5, 0)))
			if t == "slotted":
				_boards(kits, W - .28, 0.0, 1.24, s, 3)
				_boards(kits, W - .28, 1.56, H, s, 4)
				kits.post.box(Vector3(W - .2, .08, .26), Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0)))
			else:
				_boards(kits, W - .28, 0.0, H, s, 1 if t == "wall" else 2)
			# A brace across the back.
			kits.post.box(Vector3(.09, sqrt(W * W + H * H) - .5, .07), Transform3D(Basis(Vector3.FORWARD, atan2(W, H)), Vector3(0, H * .5, -.1)))
			kits.post.box(Vector3(W - .1, .1, .1), Transform3D(Basis.IDENTITY, Vector3(0, H - .05, -.03)))
			if t == "reinforced":
				# Corrugated sheet over the face and steel straps.
				var holes := 0 if s == 0 else (1 if s == 1 else 3)
				for k in 3:
					if k < holes: continue
					kits.metal.box(Vector3(W * .34, H - .1, .03), Transform3D(Basis(Vector3.UP, .01 * k), Vector3(-W * .33 + k * W * .33, H * .5, .11)))
				for y in [.35, 1.2, 2.05]:
					kits.post.box(Vector3(W - .05, .07, .05), Transform3D(Basis.IDENTITY, Vector3(0, y, .14)))
		"half":
			for e in [-1.0, 1.0]:
				kits.post.box(Vector3(.12, H, .15), Transform3D(Basis.IDENTITY, Vector3(e * (W * .25 - .06), H * .5, 0)))
			_boards(kits, W * .5 - .24, 0.0, H, s, 5)
		"corner":
			# Two half walls meeting at the post on the crossing (the grid's corner at the origin).
			kits.post.box(Vector3(.2, H, .2), Transform3D(Basis.IDENTITY, Vector3(0, H * .5, 0)))
			kits.post.box(Vector3(.12, H, .15), Transform3D(Basis.IDENTITY, Vector3(W * .5 - .06, H * .5, 0)))
			kits.post.box(Vector3(.15, H, .12), Transform3D(Basis.IDENTITY, Vector3(0, H * .5, W * .5 - .06)))
			_boards(kits, W * .5 - .2, 0.0, H, s, 6, W * .25)
			var sub := {"plank": InteriorBoxKit.new(), "dark": InteriorBoxKit.new()}
			_boards(sub, W * .5 - .2, 0.0, H, s, 7)
			for k: String in sub:
				var kit: InteriorBoxKit = sub[k]
				if kit.is_empty(): continue
				var turn := Transform3D(Basis(Vector3.UP, -PI * .5), Vector3(0, 0, W * .25))
				for v in kit.vertices.size(): kit.vertices[v] = turn * kit.vertices[v]
				for v in kit.normals.size(): kit.normals[v] = turn.basis * kit.normals[v]
				kits[k].take(kit, Color.WHITE)
		"low":
			for e in [-1.0, 1.0]:
				kits.post.box(Vector3(.16, 1.05, .2), Transform3D(Basis.IDENTITY, Vector3(e * (W * .5 - .1), .52, 0)))
			_boards(kits, W - .3, 0.0, 1.0, s, 8)
			# Stakes leaning out in front, the way a barricade braces itself.
			for k in 3:
				kits.post.box(Vector3(.07, 1.1, .07), Transform3D(Basis(Vector3.RIGHT, -.6), Vector3(-W * .33 + k * W * .33, .45, .32)))
		"floor":
			var top := 0.0
			for k in 10:
				if s >= 2 and k in [3, 7]: continue
				var kind := "plank" if s == 0 or k % 4 != 1 else "dark"
				kits[kind].box(Vector3(W - .02, .05, W / 10.0 - .02), Transform3D(Basis.IDENTITY, Vector3(0, top - .025, -W * .5 + (k + .5) * W / 10.0)))
			for e in [-1.0, 0.0, 1.0]:
				kits.post.box(Vector3(.12, .16, W), Transform3D(Basis.IDENTITY, Vector3(e * (W * .5 - .06), top - .13, 0)))
		"support":
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				kits.post.box(Vector3(.18, H, .18), Transform3D(Basis.IDENTITY, Vector3(c.x * (W * .5 - .14), H * .5, c.y * (W * .5 - .14))))
			for side in 4:
				var yaw := side * PI * .5
				var b := Basis(Vector3.UP, yaw)
				if s >= 2 and side == 1: continue
				kits.post.box(Vector3(.07, sqrt(W * W + H * H) - .6, .06), Transform3D(b * Basis(Vector3.FORWARD, atan2(W, H)), b * Vector3(0, H * .5, W * .5 - .14)))
			kits.post.box(Vector3(W - .1, .12, .12), Transform3D(Basis.IDENTITY, Vector3(0, H - .06, W * .5 - .14)))
			kits.post.box(Vector3(W - .1, .12, .12), Transform3D(Basis.IDENTITY, Vector3(0, H - .06, -W * .5 + .14)))
		"stairs":
			# Rising toward local +Z from the cell's near edge to the far edge.
			for e in [-1.0, 1.0]:
				kits.post.box(Vector3(.08, .3, sqrt(W * W + H * H)), Transform3D(Basis(Vector3.RIGHT, -atan2(H, W)), Vector3(e * (W * .5 - .14), H * .5 - .05, 0)))
			var steps := 9
			for k in steps:
				if s >= 2 and k == 4: continue
				var y := (k + 1) * H / steps
				var z := -W * .5 + (k + .5) * W / steps
				kits.plank.box(Vector3(W - .34, .05, W / steps + .04), Transform3D(Basis.IDENTITY, Vector3(0, y - .03, z)))
		"stairs_u":
			# 0.87: a level of a stair tower that turns on itself: up the left lane to the landing at the wall end,
			# back up the right lane to the far end's landing a level up.
			_flight(kits, -LANE_X, -STAIR_LAND, 0.0, STAIR_LAND, H * .5, 5, s, 1)
			_flight(kits, LANE_X, STAIR_LAND, H * .5, -STAIR_LAND, H, 5, s, 2)
			for e in [1.0, -1.0]:
				var y := H * .5 if e > 0 else H
				var zc: float = e * (STAIR_LAND + W * .5 - .04) * .5
				var depth := W * .5 - .04 - STAIR_LAND
				for k in 4:
					if s >= 2 and e < 0 and k == 1: continue
					kits.plank.box(Vector3(W - .12, .05, depth / 4.0 - .015), Transform3D(Basis.IDENTITY, Vector3(0, y - .03, zc - depth * .5 + (k + .5) * depth / 4.0)))
				kits.post.box(Vector3(W - .1, .12, .1), Transform3D(Basis.IDENTITY, Vector3(0, y - .12, zc + e * (depth * .5 - .05))))
				kits.post.box(Vector3(W - .1, .12, .1), Transform3D(Basis.IDENTITY, Vector3(0, y - .12, zc - e * (depth * .5 - .05))))
			# The rail between the lanes, along the first flight.
			kits.post.box(Vector3(.06, .06, sqrt(4.0 * STAIR_LAND * STAIR_LAND + H * H * .25)), Transform3D(Basis(Vector3.RIGHT, -atan2(H * .5, 2.0 * STAIR_LAND)), Vector3(0, H * .25 + .95, 0)))
			for zz in [-STAIR_LAND, 0.0, STAIR_LAND]:
				kits.post.box(Vector3(.06, .95, .06), Transform3D(Basis.IDENTITY, Vector3(0, H * .25 * (1.0 + zz / STAIR_LAND) + .48, zz)))
			_tower_posts(kits)
		"stairs_top":
			# 0.87: a stair tower's top: one flight up the left lane from the far landing to the wall end.
			_flight(kits, -LANE_X, -TOP_FROM, 0.0, W * .5, H, 9, s, 3)
			_tower_posts(kits)
		"ladder":
			# 0.87: a length of ladder a level tall, upright and bracketed to the wall behind it (its face +Z).
			var bent := .05 if s >= 2 else 0.0
			for e in [-1.0, 1.0]:
				kits.metal.box(Vector3(.06, H, .06), Transform3D(Basis(Vector3.FORWARD, bent * e), Vector3(e * .25, H * .5, .2)))
				for y in [.45, H - .45]:
					kits.metal.box(Vector3(.04, .04, .16), Transform3D(Basis.IDENTITY, Vector3(e * .25, y, .11)))
			for k in 7:
				if (s >= 1 and k == 3) or (s >= 2 and k == 5): continue
				kits.post.box(Vector3(.5, .045, .055), Transform3D(Basis.IDENTITY, Vector3(0, .17 + k * H / 7.0, .2)))
		"ladder_top":
			# Its rails run on a metre over the top and bend back to the wall: something to hold on to there.
			for e in [-1.0, 1.0]:
				kits.metal.box(Vector3(.06, .95, .06), Transform3D(Basis.IDENTITY, Vector3(e * .25, .47, .2)))
				kits.metal.box(Vector3(.06, .06, .22), Transform3D(Basis.IDENTITY, Vector3(e * .25, .95, .11)))
			kits.post.box(Vector3(.5, .045, .055), Transform3D(Basis.IDENTITY, Vector3(0, .17, .2)))
		"palisade":
			# 0.87: sharpened logs side by side, two poles lashed across the back.
			var rl := RandomNumberGenerator.new()
			rl.seed = 311
			var n_logs := 10
			for k in n_logs:
				var x := -W * .5 + (k + .5) * W / n_logs
				var rad := rl.randf_range(.135, .158)
				var hgt := H + rl.randf_range(.05, .3)
				var cut := H * rl.randf_range(.55, .8)
				var tilt := rl.randf_range(-.025, .025)
				var snapped := (s >= 1 and k in [2, 7]) or (s >= 2 and k in [4, 5, 8])
				if snapped: hgt = cut
				var lean := Basis(Vector3.FORWARD, tilt + (.12 if s >= 2 and k == 6 else 0.0))
				kits.log.cylinder(rad, hgt, 7, Transform3D(lean, lean * Vector3(0, hgt * .5, 0) + Vector3(x, 0, 0)))
				if not snapped:
					var tip := lean * Basis.from_euler(Vector3(PI * .25, PI * .25, 0))
					kits.log.box(Vector3(.19, .19, .19), Transform3D(tip, lean * Vector3(0, hgt, 0) + Vector3(x, 0, 0)))
			for y in [.55, 1.85]:
				kits.post.cylinder(.07, W - .05, 6, Transform3D(Basis(Vector3.FORWARD, PI * .5), Vector3(0, y, -.2)))
		"stone":
			# 0.87: dressed stones in courses on a mortar core, a capping course on top.
			var rs := RandomNumberGenerator.new()
			rs.seed = 523
			var rows := 6
			var row_h := (H - .1) / rows
			var th := float(PIECES.stone.thick)
			kits.mortar.box(Vector3(W - .04, H - .06, th - .08), Transform3D(Basis.IDENTITY, Vector3(0, (H - .06) * .5, 0)))
			var gone := {}
			if s >= 1:
				for k in [[1, 1], [3, 3], [4, 0]]: gone["%d,%d" % k] = true
			if s >= 2:
				for k in [[5, 1], [5, 2], [4, 1], [4, 2], [3, 2], [2, 0], [0, 3]]: gone["%d,%d" % k] = true
			for row in rows:
				var x := -W * .5
				var col := 0
				var len := rs.randf_range(.25, .5) if row % 2 == 1 else rs.randf_range(.45, .7)
				while x < W * .5 - .02:
					len = minf(len, W * .5 - x)
					# (The same draws whether the stone is there or not: every damage state lays the same courses.)
					for face in [1.0, -1.0]:
						var depth := rs.randf_range(.05, .09)
						var c := Vector3(x + len * .5, row * row_h + row_h * .5, face * (th * .5 - depth * .5 + rs.randf_range(0.0, .015)))
						var turn := rs.randf_range(-.03, .03)
						if face < 0.0 or not gone.has("%d,%d" % [row, col]):
							kits.stone.box(Vector3(len - .035, row_h - .035, depth), Transform3D(Basis(Vector3.UP, turn), c))
					x += len
					col += 1
					len = rs.randf_range(.42, .78)
			for k in 5:
				if s >= 2 and k == 2: continue
				kits.stone.box(Vector3(W / 5.0 - .03, .1, th + .06), Transform3D(Basis(Vector3.UP, rs.randf_range(-.02, .02)), Vector3(-W * .5 + (k + .5) * W / 5.0, H - .05, 0)))
			if s >= 2:
				for k in 4:
					kits.stone.box(Vector3(.3, .16, .22), Transform3D(Basis(Vector3.UP, k * .9), Vector3(-.6 + k * .45, .08, .34 + (k % 2) * .1)))
		"iron":
			# 0.87: steel plates riveted between two I-beams, ribs across the back, a cap channel.
			var th2 := float(PIECES.iron.thick)
			for e in [-1.0, 1.0]:
				var x: float = e * (W * .5 - .08)
				kits.steel.box(Vector3(.05, H, th2 - .02), Transform3D(Basis.IDENTITY, Vector3(x, H * .5, 0)))
				for f in [-1.0, 1.0]:
					kits.steel.box(Vector3(.16, H, .03), Transform3D(Basis.IDENTITY, Vector3(x, H * .5, f * (th2 * .5 - .015))))
			var pw := (W - .3) / 3.0
			for k in 3:
				var px := -W * .5 + .15 + (k + .5) * pw
				var hgt := H - .12
				var tilt := Basis.IDENTITY
				var at := Vector3(px, hgt * .5 + .04, th2 * .5 - .05)
				if s >= 1 and k == 0:
					tilt = Basis(Vector3.RIGHT, .045)
					at.z += .03
				if s >= 2 and k == 1:
					# Torn: the lower part stands, the upper peeled out.
					kits.iron.box(Vector3(pw - .02, hgt * .52, .03), Transform3D(Basis.IDENTITY, Vector3(px, hgt * .26 + .04, at.z)))
					var peel := Basis(Vector3.RIGHT, -.55)
					kits.iron.box(Vector3(pw - .06, hgt * .3, .03), Transform3D(peel, Vector3(px, hgt * .6, at.z + .1) + peel * Vector3(0, hgt * .15, 0)))
					continue
				kits.iron.box(Vector3(pw - .02, hgt, .03), Transform3D(tilt, at))
				for f in [-1.0, 1.0]:
					for r in 6:
						kits.steel.box(Vector3(.035, .035, .02), Transform3D(Basis.IDENTITY, Vector3(px + f * (pw * .5 - .07), .25 + r * (hgt - .3) / 5.0, at.z + .025)))
			for y in [.3, 1.2, 2.1]:
				kits.steel.box(Vector3(W - .26, .1, .06), Transform3D(Basis.IDENTITY, Vector3(0, y, -th2 * .5 + .02)))
			kits.steel.box(Vector3(W, .08, th2 + .04), Transform3D(Basis.IDENTITY, Vector3(0, H - .04, 0)))
		"sandbag":
			# 0.87: four courses of sandbags, two deep at the bottom, staggered, a little slumped.
			var rb := RandomNumberGenerator.new()
			rb.seed = 733
			var bag_h := .25
			var n_bag := 0
			for row in 4:
				var deep: Array = [-.15, .15] if row < 2 else [0.0]
				var off := 0.0 if row % 2 == 0 else .3
				for z in deep:
					var x := -W * .5 + off
					if row % 2 == 1:
						kits.bag.box(Vector3(.26, bag_h - .03, .34), Transform3D(Basis.IDENTITY, Vector3(-W * .5 + .14, row * bag_h + bag_h * .5, float(z))))
					while x < W * .5 - .1:
						var len := minf(.58, W * .5 - x)
						n_bag += 1
						var gone_b := (s >= 1 and row == 3 and n_bag % 3 == 0) or (s >= 2 and row >= 2 and n_bag % 2 == 0)
						var sag := Basis(Vector3.UP, rb.randf_range(-.06, .06)) * Basis(Vector3.FORWARD, rb.randf_range(-.03, .03))
						var c := Vector3(x + len * .5, row * bag_h + bag_h * .45, float(z) + rb.randf_range(-.02, .02))
						if not gone_b:
							kits.bag.box(Vector3(len - .04, bag_h - .05, .34), Transform3D(sag, c))
							kits.bag.box(Vector3(len - .14, .05, .26), Transform3D(sag, c + Vector3(0, bag_h * .45, 0)))
						x += len
		"floodlight":
			# 0.92: a work-light mast: a tripod and a steel pole, a generator on a skid at its foot (its cable up the
			# pole), and on top a yoke holding a deep lamp housing (fins at its back, a hood, a guard over the glass)
			# tilted down at the ground ahead (local +Z), as defences.gd's light is aimed (LAMP_AT, LAMP_TILT).
			kits.metal.box(Vector3(.72, .05, .46), Transform3D(Basis.IDENTITY, Vector3(-.3, .025, -.25)))
			kits.steel.box(Vector3(.62, .4, .4), Transform3D(Basis.IDENTITY, Vector3(-.3, .25, -.25)))
			kits.metal.box(Vector3(.52, .06, .34), Transform3D(Basis.IDENTITY, Vector3(-.3, .48, -.25)))
			kits.steel.cylinder(.035, .07, 8, Transform3D(Basis.IDENTITY, Vector3(-.17, .54, -.19)))
			kits.metal.cylinder(.045, .32, 8, Transform3D(Basis(Vector3.FORWARD, PI * .5), Vector3(-.3, .33, -.48)))
			for gx in [-.52, -.08]: kits.metal.box(Vector3(.03, .3, .03), Transform3D(Basis.IDENTITY, Vector3(gx, .2, -.04)))
			kits.steel.cylinder(.055, 3.0, 10, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)))
			for y in [.48, 1.6, 2.7]: kits.metal.cylinder(.075, .1, 10, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
			for k in 3:
				var a := TAU * k / 3.0 + .5
				var out := Vector3(sin(a), 0, cos(a))
				var leg := Basis(out.cross(Vector3.UP).normalized(), -.42)
				var mid := Vector3(0, .55, 0) + out * .25
				kits.steel.box(Vector3(.045, 1.2, .045), Transform3D(leg, mid))
				var foot := mid + leg * Vector3(0, -.6, 0)
				kits.metal.box(Vector3(.15, .03, .15), Transform3D(Basis.IDENTITY, Vector3(foot.x, .015, foot.z)))
			# The cable: out of the generator, along the ground, up the pole to the lamp.
			kits.steel.box(Vector3(.022, .022, .3), Transform3D(Basis.IDENTITY, Vector3(-.06, .03, -.15)))
			kits.steel.box(Vector3(.022, 2.85, .022), Transform3D(Basis.IDENTITY, Vector3(.07, 1.45, -.02)))
			# The yoke.
			kits.metal.box(Vector3(.8, .06, .07), Transform3D(Basis.IDENTITY, Vector3(0, LAMP_AT.y - .2, 0)))
			for sx in [-1.0, 1.0]:
				kits.metal.box(Vector3(.05, .3, .07), Transform3D(Basis.IDENTITY, Vector3(sx * .37, LAMP_AT.y - .06, LAMP_AT.z * .5)))
				kits.steel.cylinder(.045, .06, 8, Transform3D(Basis(Vector3.FORWARD, PI * .5), Vector3(sx * .34, LAMP_AT.y, LAMP_AT.z)))
			# The housing (knocked further down once it has taken a beating).
			var head := Basis(Vector3.RIGHT, LAMP_TILT + (.08 if s >= 1 else 0.0) + (.1 if s >= 2 else 0.0))
			var c := LAMP_AT
			kits.steel.box(Vector3(.6, .42, .3), Transform3D(head, c))
			kits.steel.box(Vector3(.5, .34, .12), Transform3D(head, c + head * Vector3(0, 0, -.2)))
			for f in 6: kits.metal.box(Vector3(.54, .018, .11), Transform3D(head, c + head * Vector3(0, -.15 + f * .06, -.3)))
			for sy in [-1.0, 1.0]: kits.metal.box(Vector3(.64, .045, .05), Transform3D(head, c + head * Vector3(0, sy * .2, .16)))
			for sx in [-1.0, 1.0]: kits.metal.box(Vector3(.045, .42, .05), Transform3D(head, c + head * Vector3(sx * .3, 0, .16)))
			var hood := head * Basis(Vector3.RIGHT, -.18 - (.3 if s >= 2 else 0.0))
			kits.steel.box(Vector3(.66, .02, .17), Transform3D(hood, c + head * Vector3(0, .225, .2)))
			if s < 2: kits.lens.box(Vector3(.54, .36, .02), Transform3D(head, c + head * Vector3(0, 0, .17)))
			else:
				# Its glass knocked out: the reflector behind, a shard left in a corner.
				kits.metal.box(Vector3(.52, .34, .02), Transform3D(head, c + head * Vector3(0, 0, .1)))
				kits.lens.box(Vector3(.16, .12, .02), Transform3D(head * Basis(Vector3.BACK, .4), c + head * Vector3(-.17, -.1, .17)))
			for n in 3:
				if s >= 1 and n == 2: continue
				kits.metal.box(Vector3(.012, .38, .012), Transform3D(head, c + head * Vector3(-.16 + n * .16, 0, .2)))
			for gy in [-.09, .09]: kits.metal.box(Vector3(.56, .012, .012), Transform3D(head, c + head * Vector3(0, gy, .2)))
		"gate_l", "gate_r":
			var outer := -W * .25 + .06 if t == "gate_l" else W * .25 - .06
			kits.post.box(Vector3(.15, H + .2, .2), Transform3D(Basis.IDENTITY, Vector3(outer, (H + .2) * .5, 0)))
			kits.post.box(Vector3(W * .5, .12, .14), Transform3D(Basis.IDENTITY, Vector3(outer * .5 + (.03 if t == "gate_l" else -.03), H + .08, 0)))

## 0.87: a flight of treads in a lane at x = xc, from (z0, y0) up to (z1, y1), with its two stringers.
func _flight(kits: Dictionary, xc: float, z0: float, y0: float, z1: float, y1: float, steps: int, s: int, seed_i: int) -> void:
	var run := z1 - z0
	var rise := y1 - y0
	var len := sqrt(run * run + rise * rise)
	var slope := atan2(rise, absf(run))
	var b := Basis(Vector3.RIGHT, -slope if run > 0.0 else slope)
	for e in [-1.0, 1.0]:
		kits.post.box(Vector3(.07, .26, len), Transform3D(b, Vector3(xc + e * (LANE_W * .5 - .02), (y0 + y1) * .5 - .07, (z0 + z1) * .5)))
	for k in steps:
		if (s >= 1 and k == seed_i % steps) or (s >= 2 and k == (seed_i + 2) % steps): continue
		var y := y0 + (k + 1) * rise / steps
		var z := z0 + (k + .5) * run / steps
		kits.plank.box(Vector3(LANE_W - .1, .05, absf(run) / steps + .04), Transform3D(Basis.IDENTITY, Vector3(xc, y - .03, z)))

## A stair tower level's four corner posts (a level tall).
func _tower_posts(kits: Dictionary) -> void:
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kits.post.box(Vector3(.09, H, .09), Transform3D(Basis.IDENTITY, Vector3(c.x * (W * .5 - .045), H * .5, c.y * (W * .5 - .045))))

func _draw_leaf(t: String, s: int, kits: Dictionary) -> void:
	# In the leaf's own space: the hinge at x = 0, the leaf out toward the opening's middle.
	var sign := 1.0 if t == "gate_l" else -1.0
	var w := W * .5 - .18
	var r := RandomNumberGenerator.new()
	r.seed = 99 + s
	var n := 6
	for b in n:
		if s >= 2 and b == 2: continue
		var kind := "plank_gate" if s < 2 or b % 2 == 0 else "dark"
		var x := sign * (b + .5) * w / n
		kits[kind].box(Vector3(w / n - .02, H - .2, .06), Transform3D(Basis(Vector3.FORWARD, r.randf_range(-.01, .01)), Vector3(x, H * .5, 0)))
	for y in [.35, H - .35]:
		kits.post.box(Vector3(w, .12, .05), Transform3D(Basis.IDENTITY, Vector3(sign * w * .5, y, .05)))
	kits.post.box(Vector3(.06, sqrt(w * w + (H - .7) * (H - .7)), .045), Transform3D(Basis(Vector3.FORWARD, sign * atan2(w, H - .7)), Vector3(sign * w * .5, H * .5, .06)))

# ---------------------------------------------------------------- counts (the debug page)

func count() -> int: return pieces.size()
