extends SceneTree
## Survive the Night (0.85): the squad AI and the lookout. The squad plan's lookout (support, floor, ladder) built; at
## night the first squadmate goes up the ladder onto it; at dawn it comes back down to work.
##   godot --path game --script res://tests/survive_bot_ladder.gd
var game
var session
var sv
var failed: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failed.append(label)
	print("SURVIVE LADDER CHECK %s %s" % [label, ok])

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30: await process_frame
	session = game.coop
	session.host()
	session.set_kind("survive")
	session.add_bot()
	session.start_game()
	for i in 60: await physics_frame
	sv = session.mission
	session.harmless = true
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	var st = sv.structures
	var built := 0
	for s: Dictionary in sv.jobs.second:
		if not str(s.t) in ["support", "floor", "ladder"]: continue
		session.team[1].pos = st.transform_of(s).origin + (sv.origin - st.transform_of(s).origin).normalized() * 2.5
		var why: String = sv.try_place(1, s)
		if why == "": built += 1
		else: print("SURVIVE LADDER could not place %s: %s" % [str(s), why])
	session.team[1].pos = sv.origin + Vector3.UP * .7
	check(built == 3, "the lookout stands (support, floor, ladder)")
	var bot_id := -1
	for id: int in session.team:
		if session.is_bot(id): bot_id = id
	var b = session.bots.bots[bot_id]
	sv.survive_debug(1, "dusk")
	Engine.time_scale = 2.0
	var top := 0.0
	var until := Time.get_ticks_msec() + 40000
	var next_log := 0
	while Time.get_ticks_msec() < until:
		top = maxf(top, b.body.global_position.y - sv.origin.y)
		if top > 2.0: break
		if Time.get_ticks_msec() > next_log:
			next_log = Time.get_ticks_msec() + 2000
			var way: Vector3 = sv.jobs.way(b, b.dest)
			print("SURVIVE LADDER trace phase %s mode %s at %s dest %s way %s climbing %s ladders %d" % [sv.phase, b.mode, (b.body.global_position - sv.origin).snapped(Vector3.ONE * .1), (b.dest - sv.origin).snapped(Vector3.ONE * .1), (way - sv.origin).snapped(Vector3.ONE * .1), sv.jobs.climbing.has(bot_id), st.ladders.size()])
		await process_frame
	check(top > 2.0, "at night it climbs onto the lookout (%.1f m up)" % top)
	sv.survive_debug(1, "dawn")
	await create_timer(float(sv.TUNE.dawn_secs) / 2.0 + 1.0).timeout
	var low := 99.0
	until = Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < until:
		low = minf(low, b.body.global_position.y - sv.origin.y)
		if low < .6: break
		await process_frame
	check(low < .6, "by day it comes back down (%.1f m)" % low)
	print("SURVIVE LADDER RESULT %d failed: %s" % [failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)
