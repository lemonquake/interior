extends SceneTree
## 0.77 (tests only): what the stream ring's per-frame work and the lamps' tick cost a frame, at a place, against the
## same with the ring off. Times N calls of each straight (the frame's own cost is ~1/N of it).
##   godot --path game --script res://tests/ring_cost.gd -- [--jump=ripstack] [--mobile-test --quality=0]
## Prints INTERIOR_RING_COST {json}.
var main
var s
var m

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	var jump := "ripstack"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jump="): jump = a.trim_prefix("--jump=")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40: await process_frame
	s = main.coop
	s.host()
	s.start_game()
	for i in 20: await process_frame
	m = s.mission
	m.harmless = true
	s.harmless = true
	print("RING > jump ", jump, " -> ", m.debug_command(1, "jump " + jump))
	await frames(10)
	for i in 3000:
		var cs = s.get("_chapter_screen")
		if s.board_open:
			for id: int in s.team: s.team[id].next_ready = true
			s._board_ready()
		if s.get("_catching") != true and (cs == null or not cs.visible) and not s.board_open: break
		await process_frame
	await frames(120)
	var place = m.riproom if jump.begins_with("rip") else m.hospital
	var eye: Vector3 = main.player.global_position + Vector3.UP * 1.6
	const N := 1000
	var t := Time.get_ticks_usec()
	for i in N: place.stream_tick(eye)
	var ring_us := float(Time.get_ticks_usec() - t) / N
	t = Time.get_ticks_usec()
	for i in N: place._lamps_tick(m.flags)
	var lamps_us := float(Time.get_ticks_usec() - t) / N
	var keep = place.streamer
	place.streamer = null
	t = Time.get_ticks_usec()
	for i in N: place._lamps_tick(m.flags)
	var lamps_off_us := float(Time.get_ticks_usec() - t) / N
	place.streamer = keep
	print("INTERIOR_RING_COST ", JSON.stringify({"jump": jump, "cells": keep.cells.size() if keep != null else 0, "lamps": place.lamps.size(),
		"ring_tick_us": snappedf(ring_us, .1), "lamps_tick_us": snappedf(lamps_us, .1), "lamps_tick_without_ring_us": snappedf(lamps_off_us, .1)}))
	s.end_session()
	quit()
