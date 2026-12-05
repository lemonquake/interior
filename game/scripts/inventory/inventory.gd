class_name InteriorInventory
extends Node
## 0.78: the local player's inventory: a bag of 32 places, the five gear slots, and the attachments fitted to each
## weapon (by its InteriorArsenal id). Kept on this computer (user://inventory.json) from run to run, as an ARPG
## keeps a character's things; the squad sees what is worn (session.gd sends `gear` to the host's team table) and the
## host reads its armour when the infected land a blow.
##
## Everything goes through here (the screens never change the lists themselves), so every change is saved, the gun's
## figures are worked out again and the squad is told.

signal changed

const SAVE_PATH := "user://inventory.json"
const VERSION := 1
## The one the local game uses (the gun reads its attachments from here).
static var current: InteriorInventory

var bag: Array = []
var worn := {}
## weapon id -> {mount: item}
var attached := {}
var _next_u := 1
var _dirty := false
var _save_wait := 0.0

func _init() -> void:
	bag.resize(InteriorItems.BAG_SIZE)

func _enter_tree() -> void:
	current = self
	if not _load():
		_start()

func _exit_tree() -> void:
	if _dirty: save()
	if current == self: current = null

func _process(delta: float) -> void:
	if _dirty:
		_save_wait -= delta
		if _save_wait <= 0.0: save()

## A first run: a few plain things to start with (one piece for every slot and three attachments), nothing worn.
func _start() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec()
	for id: String in ["cap_baseball", "jacket_hooded", "pauldron_leather", "pants_cargo", "boots_work"]:
		var item := InteriorItems.roll(id, 0, rng.randi())
		add(item)
	for id: String in ["red_dot", "compensator", "mag_extended"]:
		add(InteriorItems.attachment(id))
	_touch()

func _stamp(item: Dictionary) -> Dictionary:
	if not item.has("u") or int(item.u) <= 0:
		item["u"] = _next_u
		_next_u += 1
	return item

func _touch() -> void:
	_dirty = true
	_save_wait = .5
	changed.emit()
	var gun = _gun()
	if gun != null: gun.refit()

func _gun():
	var tree := get_tree()
	if tree == null: return null
	var main := tree.current_scene
	if main == null or main.get("story") == null or main.story == null: return null
	return main.story.get("gun")

# ---------------------------------------------------------------- the bag

func count() -> int:
	var n := 0
	for it in bag:
		if it is Dictionary: n += 1
	return n

func free_places() -> int: return InteriorItems.BAG_SIZE - count()
func full() -> bool: return free_places() <= 0

func first_free() -> int:
	for i in bag.size():
		if not bag[i] is Dictionary: return i
	return -1

## Into the first free place (or `at` if it is free). Returns where, or -1 when the bag is full.
func add(item: Dictionary, at := -1) -> int:
	if item.is_empty(): return -1
	var i := at if at >= 0 and at < bag.size() and not bag[at] is Dictionary else first_free()
	if i < 0: return -1
	bag[i] = _stamp(item)
	_touch()
	return i

func take(i: int) -> Dictionary:
	if i < 0 or i >= bag.size() or not bag[i] is Dictionary: return {}
	var item: Dictionary = bag[i]
	bag[i] = null
	_touch()
	return item

## Two places of the bag swapped (an item dragged onto another, or onto a free place).
func move(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= bag.size() or to >= bag.size(): return
	var a = bag[from]
	bag[from] = bag[to]
	bag[to] = a
	_touch()

## Gear first (by slot), then attachments (by mount), each by rarity, best first.
func sort() -> void:
	var items: Array = []
	for it in bag:
		if it is Dictionary: items.append(it)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
	for i in bag.size(): bag[i] = items[i] if i < items.size() else null
	_touch()

func _rank(it: Dictionary) -> String:
	var gear := InteriorItems.is_gear(it)
	var order := InteriorItems.SLOTS.find(InteriorItems.slot_of(it)) if gear else 10 + InteriorItems.MOUNTS.find(InteriorItems.slot_of(it))
	return "%02d%d%s%06d" % [order, 9 - int(it.get("r", 0)), str(it.id), int(it.get("u", 0))]

# ---------------------------------------------------------------- gear

## The piece at bag place `i` put on; what was worn in its slot goes to that place.
func equip(i: int) -> bool:
	if i < 0 or i >= bag.size() or not bag[i] is Dictionary: return false
	var item: Dictionary = bag[i]
	if not InteriorItems.is_gear(item): return false
	var slot := InteriorItems.slot_of(item)
	var old = worn.get(slot)
	worn[slot] = item
	bag[i] = old if old is Dictionary else null
	_touch()
	return true

## A worn piece taken off into the bag (`at`: a place of the bag, else the first free). False when it is full.
func unequip(slot: String, at := -1) -> bool:
	var item = worn.get(slot)
	if not item is Dictionary: return false
	if at >= 0 and at < bag.size() and bag[at] is Dictionary:
		# Onto another piece of the same slot: the two change places.
		var other: Dictionary = bag[at]
		if InteriorItems.slot_of(other) != slot: return false
		worn[slot] = other
		bag[at] = item
		_touch()
		return true
	var i := at if at >= 0 and at < bag.size() else first_free()
	if i < 0: return false
	worn.erase(slot)
	bag[i] = item
	_touch()
	return true

func worn_ids() -> Array:
	var out: Array = []
	for slot: String in InteriorItems.SLOTS:
		var it = worn.get(slot)
		out.append(str(it.id) if it is Dictionary else "")
	return out

func totals() -> Dictionary: return InteriorItems.totals(worn)

# ---------------------------------------------------------------- attachments

func attached_to(weapon_id: String) -> Dictionary:
	return attached.get(InteriorArsenal.resolve(weapon_id), {})

## The attachment at bag place `i` fitted to `weapon_id`; one already on that mount goes back to that place.
func attach(i: int, weapon_id: String) -> bool:
	if i < 0 or i >= bag.size() or not bag[i] is Dictionary: return false
	var item: Dictionary = bag[i]
	var key := InteriorArsenal.resolve(weapon_id)
	if not InteriorItems.fits(str(item.id), key): return false
	var mount := InteriorItems.slot_of(item)
	var on: Dictionary = attached.get(key, {})
	var old = on.get(mount)
	on[mount] = item
	attached[key] = on
	bag[i] = old if old is Dictionary else null
	_touch()
	return true

func detach(weapon_id: String, mount: String, at := -1) -> bool:
	var key := InteriorArsenal.resolve(weapon_id)
	var on: Dictionary = attached.get(key, {})
	var item = on.get(mount)
	if not item is Dictionary: return false
	var i := at if at >= 0 and at < bag.size() and not bag[at] is Dictionary else first_free()
	if i < 0: return false
	on.erase(mount)
	if on.is_empty(): attached.erase(key)
	bag[i] = item
	_touch()
	return true

# ---------------------------------------------------------------- 0.88: a match's own bag (Survive the Night PvP)

## Nothing brought in, nothing taken out: the bag, what is worn and what is fitted start empty and are not saved; the
## ones on this computer come back when the match is left (the file is never touched meanwhile).
var in_match := false
func begin_match() -> void:
	if _dirty and not in_match: save()
	in_match = true
	_dirty = false
	for i in bag.size(): bag[i] = null
	worn.clear()
	attached.clear()
	var g = _gun()
	if g != null and g.has_method("refit"): g.refit()
	changed.emit()

func end_match() -> void:
	if not in_match: return
	in_match = false
	_dirty = false
	_load()

# ---------------------------------------------------------------- saved on this computer

func save() -> void:
	_dirty = false
	if in_match: return
	var data := {"v": VERSION, "next": _next_u, "bag": bag, "worn": worn, "attached": attached}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(data))

func _load() -> bool:
	if not FileAccess.file_exists(SAVE_PATH): return false
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var data = JSON.parse_string(text)
	if not data is Dictionary: return false
	_next_u = int(data.get("next", 1))
	var raw_bag: Array = data.get("bag", [])
	for i in InteriorItems.BAG_SIZE:
		bag[i] = _clean(raw_bag[i]) if i < raw_bag.size() else null
	worn.clear()
	var raw_worn: Dictionary = data.get("worn", {})
	for slot: String in InteriorItems.SLOTS:
		var it = _clean(raw_worn.get(slot))
		if it is Dictionary and InteriorItems.slot_of(it) == slot: worn[slot] = it
	attached.clear()
	var raw_att: Dictionary = data.get("attached", {})
	for key: String in raw_att:
		var on := {}
		for mount: String in (raw_att[key] as Dictionary):
			var it = _clean(raw_att[key][mount])
			if it is Dictionary and InteriorItems.fits(str(it.id), key): on[mount] = it
			elif it is Dictionary and first_free() >= 0:
				# 0.82: no longer fits that weapon (a built-in sight took its optic mount): back in the bag, not lost.
				bag[first_free()] = it
		if not on.is_empty(): attached[key] = on
	return true

## A saved item made whole again (JSON reads every number as a float; anything unknown is dropped).
func _clean(v) -> Variant:
	if not v is Dictionary: return null
	var id := str(v.get("id", ""))
	if not InteriorItems.GEAR.has(id) and not InteriorItems.ATTACHMENTS.has(id): return null
	var m := {}
	for k: String in (v.get("m", {}) as Dictionary): m[k] = int(v.m[k])
	var out := {"u": int(v.get("u", 0)), "id": id, "r": clampi(int(v.get("r", 0)), 0, 3), "m": m}
	if v.has("s"): out["s"] = int(v.s)
	if int(out.u) <= 0: _stamp(out)
	_next_u = maxi(_next_u, int(out.u) + 1)
	return out

## Debug: one of every gear piece (rarity `r`) and every attachment, as far as the bag holds.
func debug_fill(r := 2) -> void:
	var items: Array = []
	for id: String in InteriorItems.ATTACHMENTS: items.append(InteriorItems.make(id))
	for id: String in InteriorItems.GEAR: items.append(InteriorItems.make(id, r))
	add_many(items)

func debug_clear() -> void:
	for i in bag.size(): bag[i] = null
	worn.clear()
	attached.clear()
	_touch()

## 0.80 (the debug menu's Equipment page): several items into the bag at once, told once (one save, one refit, one
## `changed`) instead of once each. Returns the ones the bag had no room for.
func add_many(items: Array) -> Array:
	var left: Array = []
	var added := 0
	for item in items:
		if not item is Dictionary or (item as Dictionary).is_empty(): continue
		var i := first_free()
		if i < 0:
			left.append(item)
			continue
		bag[i] = _stamp(item)
		added += 1
	if added > 0: _touch()
	return left

## 0.80 (debug): a new piece put on at once, straight from nowhere. What was worn in its slot is handed back ({} for
## nothing) for the caller to put in the bag or on the ground.
func wear(item: Dictionary) -> Dictionary:
	if not InteriorItems.is_gear(item): return {}
	var slot := InteriorItems.slot_of(item)
	var old = worn.get(slot)
	worn[slot] = _stamp(item)
	_touch()
	return old if old is Dictionary else {}

## 0.80 (debug): a new attachment fitted to `weapon_id` at once (the caller has checked it fits). The one that was on
## that mount is handed back ({} for none).
func fit(item: Dictionary, weapon_id: String) -> Dictionary:
	var key := InteriorArsenal.resolve(weapon_id)
	if not InteriorItems.fits(str(item.get("id", "")), key): return {}
	var mount := InteriorItems.slot_of(item)
	var on: Dictionary = attached.get(key, {})
	var old = on.get(mount)
	on[mount] = _stamp(item)
	attached[key] = on
	_touch()
	return old if old is Dictionary else {}

## 0.80 (debug): the bag emptied (what is worn and fitted stays).
func empty_bag() -> void:
	for i in bag.size(): bag[i] = null
	_touch()

## 0.80 (debug): how many of `id` are in the bag; whether it is worn; on how many weapons it is fitted.
func held_of(id: String) -> Array:
	var n := 0
	for it in bag:
		if it is Dictionary and str(it.id) == id: n += 1
	var on := false
	for slot: String in worn:
		if worn[slot] is Dictionary and str(worn[slot].id) == id: on = true
	var fitted := 0
	for key: String in attached:
		for mount: String in (attached[key] as Dictionary):
			if str(attached[key][mount].id) == id: fitted += 1
	return [n, on, fitted]
