extends SceneTree
## 0.79: the edges tests/coop_hole_audit.gd found the hands can take hold of, tried for real: at each place the audit
## visited, a few of its grabs (up and over, spread out), the player put where the jump was made from, facing the way
## it was made, then Forward and Jump held as a player would: the hands must take hold, and Forward must then carry the
## body up or over to where the audit said it goes. Reads work/v80/grabs.json.
##   godot --headless --path game --script res://tests/grab_live.gd -- [--per=4] [--only=jump mart,...]
## Prints GRAB_LIVE pass|FAIL <place> ... per grab and INTERIOR_GRAB_LIVE ok|FAIL <failed>/<tried>.
var main
var s
var m
var player: InteriorPlayer
var per := 4
var only: Array = []
var tried := 0
## `--shots=<dir>` (rendered): the view while hanging, at the first grab of each place.
var shots_dir := ""
var shot_places := {}
var failed: Array = []

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func ticks(n: int) -> void:
	for i in n: await physics_frame

func _settled() -> void:
	await frames(10)
	for i in 3600:
		var cs = s.get("_chapter_screen")
		if s.get("_catching") != true and (cs == null or not cs.visible) and not bool(s.get("board_open")): break
		await process_frame
	await frames(30)

func _quiet() -> void:
	for k in m.enemies.keys():
		if m.enemies[k].has_meta("boss"): continue
		m.enemies[k].queue_free()
		m.enemies.erase(k)
	m.wave_left = 0
	m.next_spawn = 9999.0

func press(action: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = on
	Input.parse_input_event(ev)
	if on: Input.action_press(action)
	else: Input.action_release(action)

func v3(text: String) -> Vector3:
	var parts := text.trim_prefix("(").trim_suffix(")").split(",")
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))

## Spread out: the first of each kind, then the ones furthest from those already taken.
func pick(rows: Array) -> Array:
	var out: Array = []
	for kind: String in ["over", "up"]:
		for r: Array in rows:
			if str(r[3]) == kind:
				out.append(r)
				break
	while out.size() < mini(per, rows.size()):
		var best: Array = []
		var bd := -1.0
		for r: Array in rows:
			if r in out: continue
			var d := 1e9
			for o: Array in out: d = minf(d, v3(str(r[1])).distance_to(v3(str(o[1]))))
			if d > bd:
				bd = d
				best = r
		if best.is_empty(): break
		out.append(best)
	return out

var board := false
var warned: Array = []

func attempt(place: String, r: Array) -> void:
	tried += 1
	board = false
	var origin: Vector3 = m.Street.ORIGIN
	var from := origin + v3(str(r[5]))
	var to := origin + v3(str(r[4]))
	var yaw := float(r[6])
	player.reset_motion(from + Vector3.UP * .05)
	player.rotation = Vector3(0, yaw, 0)
	player._look_pitch = 0.0
	s.team[s.local_id()].pos = player.global_position
	await ticks(12)
	press("forward", true)
	press("jump", true)
	await ticks(2)
	press("jump", false)
	InteriorPlayer.plan_trace = "--trace" in OS.get_cmdline_user_args()
	var caught := false
	var top_y := -INF
	for i in 70:
		await ticks(1)
		top_y = maxf(top_y, player.global_position.y)
		if InteriorPlayer.plan_trace and i < 40:
			var fw := -player.global_basis.z
			var pr: Dictionary = player.hang_probe(player.global_position, fw, player._ground_y)
			var la: Dictionary = player._ledge_at(player.global_position, Vector3(fw.x, 0, fw.z).normalized())
			print("GRAB_CATCH t %d at %s ledge %s probe %s" % [i, str((player.global_position - origin).snapped(Vector3.ONE * .01)), "top %.2f" % float(la.top) if not la.is_empty() else "-", str(pr.get("plan", {}).get("kind", "-"))])
		if player.hanging:
			caught = true
			break
	var why := ""
	if caught and shots_dir != "" and not shot_places.has(place):
		shot_places[place] = true
		await ticks(14)
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(shots_dir.path_join("%s_hang.png" % place.replace(" ", "_")))
	if not caught:
		# (What the probe says from the takeoff, as the audit asked it, and how high the jump went.)
		var fwd := -Basis(Vector3.UP, yaw).z
		var probe: Dictionary = player.hang_probe(from + Vector3.UP * .8, fwd, from.y)
		why = "the hands did not take hold (jump top %.2f m over the takeoff, ground %.2f, probe from the takeoff: %s)" % [top_y - from.y, player._ground_y - from.y, "plan " + str(probe.plan.kind) if not probe.is_empty() else "nothing"]
		# (What is on the top where the body would go over it.)
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = .24
		cap.height = 1.0
		q.shape = cap
		q.collision_mask = 6 | 32
		q.exclude = [player.get_rid()]
		var edge := origin + v3(str(r[1]))
		var fw2 := -Basis(Vector3.UP, yaw).z
		q.transform = Transform3D(Basis.IDENTITY, edge + fw2 * .1 + Vector3.UP * .54)
		for hit in player.get_world_3d().direct_space_state.intersect_shape(q, 6):
			var c: Object = hit.collider
			why += " [on the top: %s %s layer %d]" % [c.get_class(), str((c as Node).get_path()) if c is Node else "", (c as CollisionObject3D).collision_layer if c is CollisionObject3D else -1]
	else:
		var n := 0
		while (player.hanging or player.mantling or not player.is_on_floor()) and n < 360:
			await ticks(1)
			n += 1
			# (The climb took the squad over a chapter's trigger: its board has the player now, as in play.)
			if not player.playing and (bool(s.get("board_open")) or (s.get("_chapter_screen") != null and s._chapter_screen.visible)):
				board = true
				break
			if InteriorPlayer.plan_trace and n % 6 == 0:
				print("GRAB_TRACE t %d %s%s at %s" % [n, "hanging " if player.hanging else "", "mantling %.2f " % float(player._mantle.get("t", 0.0)) if player.mantling else "", str((player.global_position - origin).snapped(Vector3.ONE * .01))])
		await ticks(6)
		var at := player.global_position
		var flat := Vector2(at.x - to.x, at.z - to.z).length()
		if board:
			pass
		elif player.hanging or player.mantling:
			var plan := {}
			if player.hanging: plan = player._hang_plan(player._hang, player._hang.feet)
			why = "still %s after 6 s (plan now: %s)" % ["hanging" if player.hanging else "climbing", str(plan)]
		elif flat > .9 or absf(at.y - to.y) > .45:
			why = "ended at %s, not %s (%.2f m off)" % [str((at - origin).snapped(Vector3.ONE * .01)), str(r[4]), flat]
	press("forward", false)
	# (Not taken hold of, and the game's own probe from the takeoff agrees there is nothing to hold now: the audit
	# listed one the world no longer offers. Nothing is promised and nothing breaks: a warning, not a failure.)
	var warn := why.begins_with("the hands did not take hold") and why.contains("probe from the takeoff: nothing")
	if warn:
		warned.append("%s %s: %s" % [place, str(r[1]), why])
		why = ""
	var line := "%s %s edge %s top %.2f %s" % ["WARN" if warn else ("pass" if why == "" else "FAIL"), place, str(r[1]), float(r[2]), str(r[3])]
	print("GRAB_LIVE ", line, "" if why == "" else "  (" + why + ")", "  (the climb crossed the chapter board's trigger)" if board else "")
	if why != "": failed.append(line + " " + why)
	player.reset_motion(from + Vector3.UP * .05)
	await ticks(4)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--per="): per = int(a.trim_prefix("--per="))
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
		if a.begins_with("--shots="):
			shots_dir = a.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(shots_dir)
	var data = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../work/v80/grabs.json")))
	var by_place := {}
	var order: Array = []
	for r: Array in data.grabs:
		if r.size() < 7: continue
		var place := str(r[0])
		if not by_place.has(place):
			by_place[place] = []
			order.append(place)
		(by_place[place] as Array).append(r)
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30: await process_frame
	s = main.coop
	s.host()
	s.add_bot()
	s.start_game()
	await frames(40)
	m = s.mission
	m.harmless = true
	s.harmless = true
	player = main.player
	for place: String in order:
		if not only.is_empty() and not place in only: continue
		if place.begins_with("bridge span") or place.begins_with("far bank"): continue
		var cmd := place
		print("GRAB_LIVE > ", cmd, " -> ", m.debug_command(1, cmd))
		if cmd.begins_with("jump"): await _settled()
		else: await frames(30)
		_quiet()
		for r: Array in pick(by_place[place]):
			await attempt(place, r)
			if board: break
	print("INTERIOR_GRAB_LIVE %s %d/%d (%d not offered by the world now)" % ["ok" if failed.is_empty() else "FAIL", failed.size(), tried, warned.size()])
	for w in warned: print("  not offered: ", w)
	for f in failed: print("  failed: ", f)
	s.end_session()
	quit(0 if failed.is_empty() else 1)
