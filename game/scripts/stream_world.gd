extends Node
## 0.81: the world ring (owner, 2026-11-29: "we have like a streaming technique that we use in the Hospital and Rip Room
## level where we only load parts of the map where the players are near ... I wish to see that with every part of the
## game starting from the very beginning map"). One on every peer (main's `stream`), from the courtyard to the Rip
## Room's top: each district joins it as a zone (scripts/coop/stream_ring.gd) once it stands, and is dropped from it at
## the seal that puts it away. Every frame each zone's cells are looked at against this peer's own camera (whoever it
## follows: the survivor's eyes, the spectator's view when down, a cutscene's), within one small shared time budget.
##
##   chapter one's town ("town": the courtyard, the canal, the bridge, the far bank, the warren, the Nichols property)
##   Store Road and Olivar Mart ("street"), the backstreets ("backstreets"), PILCST and its yard ("school"), Outer
##   Street ("outer"), the hospital ("hospital"), the Rip Room ("riproom").
##
## `-- --no-stream` switches every zone off (everything drawn, for comparisons); the debug menu's Stats page shows it.

const RING := preload("res://scripts/coop/stream_ring.gd")
## Indexing a zone: at most this a frame (µs).
const INDEX_US := 1500
## Every zone's ticks together: at most this a frame beyond each zone's first LEAST cells (µs), shared by their size.
const TICK_US := 50
const LEAST := 8

var main: Node
var zones: Array = []          # [{label, ring}]
var quality := 2
var phone := false
var enabled := true
var tick_us := 0.0             # the last frame's cost (µs), for the Stats page and tests

func setup(owner_scene: Node) -> void:
	main = owner_scene
	name = "StreamWorld"
	enabled = not "--no-stream" in OS.get_cmdline_user_args()
	phone = main.get("mobile") == true
	quality = clampi(int(main.get("quality") if main.get("quality") != null else 2), 0, RING.RADIUS.size() - 1)

func radius() -> float:
	return RING.PHONE_RADIUS if phone else float(RING.RADIUS[quality])

## A district joins: everything drawn under `roots` (not under `skip`), indexed a little each frame from now on (or in
## one go: `now`, behind a board). Gives the zone's ring (outer_kit keeps it as `streamer`).
func add(label: String, roots: Array, skip: Array = [], now := false):
	drop(label)
	var ring = RING.new()
	ring.label = label
	ring.radius = radius()
	ring.enabled = enabled
	ring.shadow_tier = quality if not phone else 0
	if now: ring.index(roots, skip)
	else: ring.begin(roots, skip)
	zones.append({"label": label, "ring": ring, "roots": roots.duplicate()})
	if now: _report(ring, 0)
	return ring

func ring_of(label: String):
	for z: Dictionary in zones:
		if z.label == label: return z.ring
	return null

func has_zone(label: String) -> bool: return ring_of(label) != null

## A district put away behind its seal: its zone goes (what is out stays out: `bring_in` false), or everything back in
## first (`bring_in`: a district that stays, a test).
## (Dropped rings are kept: the nodes they indexed still call them when shown, and find them `dead`.)
var _dropped: Array = []
func drop(label: String, bring_in := false) -> void:
	for i in range(zones.size() - 1, -1, -1):
		if zones[i].label == label:
			zones[i].ring.forget(bring_in)
			_dropped.append(zones[i].ring)
			zones.remove_at(i)

## Options' graphics level: each zone's radius and the shadow budget follow it.
func set_quality(q: int) -> void:
	quality = clampi(q, 0, RING.RADIUS.size() - 1)
	for z: Dictionary in zones:
		z.ring.radius = radius()
		z.ring.set_shadow_tier(quality if not phone else 0)

func set_enabled(on: bool) -> void:
	enabled = on
	for z: Dictionary in zones:
		z.ring.enabled = on
		if not on: z.ring.all_in()

var _index_frames := {}
var _prune_wait := 0
func _process(_delta: float) -> void:
	if zones.is_empty(): return
	var t0 := Time.get_ticks_usec()
	# (A district freed whole (a squad game ended): its zone goes. Looked at about once a second.)
	_prune_wait -= 1
	if _prune_wait <= 0:
		_prune_wait = 90
		for i in range(zones.size() - 1, -1, -1):
			if not (zones[i].roots as Array).any(func(r): return is_instance_valid(r)):
				zones[i].ring.forget(false)
				_dropped.append(zones[i].ring)
				zones.remove_at(i)
	# One zone indexed at a time, a slice a frame.
	for z: Dictionary in zones:
		var ring = z.ring
		if ring.indexing:
			_index_frames[z.label] = int(_index_frames.get(z.label, 0)) + 1
			if ring.step(INDEX_US): _report(ring, int(_index_frames.get(z.label, 0)))
			break
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var eye := cam.global_position
	var total := 0
	for z: Dictionary in zones: total += z.ring.cells.size()
	for z: Dictionary in zones:
		if z.ring.indexing: continue
		var share := int(float(TICK_US) * float(z.ring.cells.size()) / float(maxi(1, total)))
		z.ring.tick(eye, share, LEAST)
	tick_us = float(Time.get_ticks_usec() - t0)

func _report(ring, frames: int) -> void:
	print("INTERIOR_STREAM %s: %d things in %d cells, %d without a shadow below Ultra, %d lamps' shadows to %.0f m, radius %.0f m%s" % [ring.label, ring.items, ring.cells.size(), ring.shades.size(), ring.lamps.size(), float(RING.SHADOW_FADE[clampi(ring.shadow_tier, 0, 3)]), ring.radius, (" (indexed over %d frames)" % frames) if frames > 0 else ""])

## For the debug menu and tests: zones, cells out of all, things.
func stats() -> Dictionary:
	var out := {"zones": [], "cells": 0, "out": 0, "items": 0, "tick_us": tick_us, "radius": radius(), "enabled": enabled}
	for z: Dictionary in zones:
		var r = z.ring
		out.zones.append("%s %d/%d%s" % [z.label, r.streamed_out, r.cells.size(), " (indexing)" if r.indexing else ""])
		out.cells += r.cells.size()
		out.out += r.streamed_out
		out.items += r.items
	return out
