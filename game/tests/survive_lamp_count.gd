extends SceneTree
## Survive the Night (0.95): every floodlight that is switched on reads as lit at night, from wherever the squad stands
## (the owner: "I have 10 floodlights, and I could only see 3 opening their lights"). Host alone, rendered.
##   godot --path game --resolution 1600x900 --script res://tests/survive_lamp_count.gd -- --out=<dir> [--lamps=12]
##       [--no-check] [--calibrate] [--no-shots] [--defences=<a defences.gd to measure instead, e.g. the one before>]
##       [--seed=<the run's seed: the same forest, cabin and lamps for a before and an after>]
## The squad's perimeter one wall high and `--lamps` floodlights round the cabin inside it (by the walls, by turns aimed
## out over them and along them, as a builder sets them). By night each view is drawn twice, every lamp switched off and
## every lamp on, and each lamp in the view is measured by what it adds to the picture: round its head and along its
## beam where the picture behind is dark (the night, the far trees: not what any lamp's light falls on), and on the
## ground along its beam where its light falls (when nothing stands between the eye and it). A lamp is seen lit when any
## of the three shows. Views: from above the whole yard (the pools), and turned round from four places in the yard at
## eye height (round the cabin: from one place it hides some). The checks: every lamp seen lit from the yard, and every lamp's pool lit seen from above.
## `--calibrate`: from above, every lamp with a real light and then every one with its pool laid down (defences.gd
## `lamp_budget`): what each gives the ground, side by side (defences.gd POOL_GAIN).
var game
var session
var sv
var st
var out := "user://survive_lamp_count"
var n_lamps := 12
var do_check := true
var calibrate := false
var failed: Array = []
var checks := 0
var shots := true
var defences_path := ""
var run_seed := 226328

## What a lamp adds (luminance, 0..1) for it to read as lit: round its head against the dark (the halo), along its beam
## against the dark, on the ground where its light falls.
const HALO_MIN := .02
const BEAM_MIN := .012
const POOL_MIN := .03

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed.append(label)
	print("SURVIVE LAMP COUNT CHECK %s %s" % [label, ok])

func frames(n: int) -> void:
	for i in n: await process_frame

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--lamps="): n_lamps = int(a.trim_prefix("--lamps="))
		elif a == "--no-check": do_check = false
		elif a == "--no-shots": shots = false
		elif a == "--calibrate": calibrate = true
		elif a.begins_with("--defences="): defences_path = a.trim_prefix("--defences=")
		elif a.begins_with("--seed="): run_seed = int(a.trim_prefix("--seed="))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	root.set_disable_input(true)
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	session = game.coop
	session.host()
	session.set_kind("survive")
	# (The run's seed comes from randi(): set, so a before and an after stand the same.)
	seed(run_seed)
	session.start_game()
	while not (session.active and session.mission != null and session.mission.get("jobs") != null): await process_frame
	for i in 60: await physics_frame
	sv = session.mission
	st = sv.structures
	if defences_path != "":
		# (Another defences.gd, as it was before: swapped in before anything is built, so the shared file stays as it is.)
		var other: Script = load(defences_path)
		check(other != null, "the defences.gd to measure loads (%s)" % defences_path)
		if other != null:
			sv.defences.set_script(other)
			sv.defences.setup(sv)
			print("SURVIVE LAMP COUNT measuring %s" % defences_path)
	session.harmless = true
	sv.night_len = 99999.0
	sv._batch_every = 99999.0
	sv._next_batch = 99999.0
	sv.survive_debug(1, "infinite")
	while sv.jobs.plan.is_empty(): await physics_frame
	var wait := Time.get_ticks_msec() + 15000
	while session._chapter_screen != null and session._chapter_screen.visible and Time.get_ticks_msec() < wait: await process_frame
	_perimeter()
	await physics_frame
	var placed := _place_lamps()
	print("SURVIVE LAMP COUNT placed %d floodlights" % placed.size())
	check(placed.size() >= mini(n_lamps, 10), "%d floodlights placed round the cabin" % placed.size())
	# Night.
	sv.survive_debug(1, "dusk")
	var until := Time.get_ticks_msec() + 60000
	while sv.phase != "night" and Time.get_ticks_msec() < until: await physics_frame
	if sv.hud != null: sv.hud.visible = false
	# (No omen: the Blackout's would put every lamp out.)
	if sv.get("extras") != null and sv.extras != null: sv.extras.omen = ""
	await create_timer(4.0).timeout
	await frames(30)
	var seen := {}       # id -> best {kind: what it adds}
	var in_front := {}   # id -> views it was in front of the eye in
	for id in placed: seen[id] = {"halo": 0.0, "beam": 0.0, "pool": 0.0, "pool_top": 0.0}
	# From above: every pool.
	var cam := Camera3D.new()
	cam.far = 400.0
	cam.fov = 70.0
	game.add_child(cam)
	var span := 0.0
	for id in placed: span = maxf(span, Vector2((sv.defences.lamps[id].pool as Vector3).x - sv.origin.x, (sv.defences.lamps[id].pool as Vector3).z - sv.origin.z).length())
	cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN + Vector3.FORWARD * .02, Vector3.FORWARD), sv.origin + Vector3.UP * (span * 1.5 + 8.0))
	cam.current = true
	_stand_player(sv.origin + Vector3(0, 0, 8))
	if calibrate:
		if not "lamp_budget" in sv.defences: print("SURVIVE LAMP CALIBRATE: no lamp_budget here")
		else:
			sv.defences.lamp_budget = 99
			var real := await _measure(cam, placed, "above_real", true)
			sv.defences.lamp_budget = 0
			var laid := await _measure(cam, placed, "above_laid", true)
			sv.defences.lamp_budget = -1
			var sr := 0.0
			var sl := 0.0
			for id in placed:
				if not real.has(id) or not laid.has(id): continue
				print("SURVIVE LAMP CALIBRATE %d: real %.4f %s  laid %.4f %s" % [id, float(real[id].pool), str(real[id].get("points", [])), float(laid[id].pool), str(laid[id].get("points", []))])
				sr += float(real[id].pool)
				sl += float(laid[id].pool)
			print("SURVIVE LAMP CALIBRATE mean real %.4f laid %.4f, real / laid %.3f" % [sr / maxf(1, placed.size()), sl / maxf(1, placed.size()), sr / maxf(sl, .0001)])
	var top := await _measure(cam, placed, "above", true)
	for id in top: seen[id].pool_top = float(top[id].pool)
	cam.current = false
	game.player.camera.current = true
	# From the yard: four places, turned round.
	var vi := 0
	var pairs := 0
	var lit_pairs := 0
	var dark_in := {}
	for at: Vector3 in _yard_places():
		for k in 8:
			var yaw := TAU * k / 8.0
			var look_to := at + Vector3(sin(yaw), -.12, cos(yaw)) * 10.0 + Vector3.UP * InteriorPlayer.STANDING_EYE
			game._gun_look(at + Vector3.UP * InteriorPlayer.STANDING_EYE, look_to)
			await frames(4)
			var m := await _measure(game.player.camera, placed, "yard%d_%d" % [vi, k], false)
			var lit_here := 0
			for id in m:
				in_front[id] = int(in_front.get(id, 0)) + 1
				for kind in ["halo", "beam", "pool"]: seen[id][kind] = maxf(float(seen[id][kind]), float(m[id][kind]))
				# (In this view: lit or not, as the eye sees it from here.)
				pairs += 1
				if _lit(m[id]):
					lit_here += 1
					lit_pairs += 1
				else: dark_in[id] = int(dark_in.get(id, 0)) + 1
			print("SURVIVE LAMP VIEW yard%d_%d: %d of %d lamps in view look lit" % [vi, k, lit_here, m.size()])
		vi += 1
	# The tally.
	var lit_yard := 0
	var never := 0
	var lit_top := 0
	for id in placed:
		var s: Dictionary = seen[id]
		var lp: Dictionary = st.pieces[id]
		var yard := _lit(s)
		var from_top := float(s.pool_top) >= POOL_MIN
		if yard: lit_yard += 1
		if int(in_front.get(id, 0)) == 0: never += 1
		if from_top: lit_top += 1
		print("SURVIVE LAMP %d at %d,%d r%d: halo %.3f beam %.3f pool %.3f (above %.3f) in %d views, dark in %d -> %s%s" % [id, int(lp.i), int(lp.j), int(lp.r), float(s.halo), float(s.beam), float(s.pool), float(s.pool_top), int(in_front.get(id, 0)), int(dark_in.get(id, 0)), "LIT" if yard else "dark", "" if from_top else " (its pool dark from above)"])
	var pools = sv.defences.get("pools_now")
	print("SURVIVE LAMP COUNT %d of %d lit seen from the yard, %d of %d pools lit seen from above (real lights %d, laid pools %d)" % [lit_yard, placed.size(), lit_top, placed.size(), sv.defences.lit_now, int(pools) if pools != null else 0])
	print("SURVIVE LAMP COUNT views: %d of %d lamps in view looked lit (%d views)" % [lit_pairs, pairs, vi * 8])
	if do_check:
		check(lit_pairs == pairs, "every lamp in view looks lit in every view (%d of %d)" % [lit_pairs, pairs])
		check(never == 0, "every lamp in view from somewhere in the yard (%d never)" % never)
		check(lit_yard == placed.size(), "every lamp seen lit from the yard (%d of %d)" % [lit_yard, placed.size()])
		check(lit_top == placed.size(), "every lamp's pool lit seen from above (%d of %d)" % [lit_top, placed.size()])
	print("SURVIVE LAMP COUNT RESULT %d checks, %d failed: %s" % [checks, failed.size(), str(failed)])
	quit(0 if failed.is_empty() else 1)

func _lit(s: Dictionary) -> bool:
	return float(s.halo) >= HALO_MIN or float(s.beam) >= BEAM_MIN or float(s.pool) >= POOL_MIN

func _stand_player(at: Vector3) -> void:
	game.player.reset_motion(at)

## Two places in the yard between the cabin and the walls (not in the cabin's keep-out), on opposite sides.
func _yard_places() -> Array:
	var outp: Array = []
	for a: float in [.6, .6 + PI * .5, .6 + PI, .6 + PI * 1.5]:
		for r in [9.0, 7.5, 11.0, 6.0, 12.5]:
			var at: Vector3 = sv.origin + Vector3(cos(a), 0, sin(a)) * r
			var ok := true
			for b: AABB in st.keepout:
				if b.grow(.6).has_point(at + Vector3.UP * .5): ok = false
			if not ok: continue
			at.y = sv.ground(at + Vector3.UP * 2.0).y
			outp.append(at)
			break
	return outp

## The view drawn with every lamp switched off and with every lamp on: what each lamp in front of `cam` adds round its
## head and along its beam (only where the picture behind is dark), and on the ground along its beam where its light
## falls (unhidden from the eye). {id: {halo, beam, pool, points}} for the lamps in the view.
func _measure(cam: Camera3D, ids: Array, label: String, pools_only: bool) -> Dictionary:
	# (Every lamp switched off, as E at it does: extras.gd sets the Blackout omen's own every frame.)
	for id in ids: st.pieces[id].off = true
	await frames(24)
	await RenderingServer.frame_post_draw
	var off := root.get_texture().get_image()
	for id in ids: st.pieces[id].off = false
	await frames(30)
	await RenderingServer.frame_post_draw
	var on := root.get_texture().get_image()
	if shots:
		on.save_jpg(out.path_join("count_%s.jpg" % label), .88)
		if label.begins_with("above") or label.ends_with("_0"): off.save_jpg(out.path_join("count_%s_off.jpg" % label), .88)
	var size := Vector2(on.get_size())
	var vp := cam.get_viewport().get_visible_rect().size
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var eye := cam.global_position
	var res := {}
	for id in ids:
		var l: Dictionary = sv.defences.lamps.get(id, {})
		if l.is_empty(): continue
		var at: Vector3 = l.at
		var dir: Vector3 = l.dir
		var body = st._bodies.get(id)
		var ex: Array = [body.get_rid()] if body != null else []
		var r := {"halo": 0.0, "beam": 0.0, "pool": 0.0}
		var any := false
		if not pools_only and _on_screen(cam, at, vp) and eye.distance_to(at) < 70.0 and _clear(space, eye, at, ex):
			any = true
			# Round the head: out to ~.6 m, where the picture behind is dark.
			var rpx := int(clampf(.6 / maxf(eye.distance_to(at), .5) * size.y / (2.0 * tan(deg_to_rad(cam.fov * .5))), 4.0, 60.0))
			# (The brighter quarter of it: a roof's edge or a post across part of it does not put it out.)
			r.halo = maxf(0.0, _dark_diff(on, off, _px(cam, at, vp, size), rpx, .75))
			var sum := 0.0
			var n := 0
			for d in [1.0, 2.0, 3.0, 4.5, 6.0]:
				var q: Vector3 = at + dir * d
				if not _on_screen(cam, q, vp) or not _clear(space, eye, q, ex): continue
				var dd := _dark_diff(on, off, _px(cam, q, vp, size), 6)
				if dd < -1.0: continue
				sum += dd
				n += 1
			if n > 0: r.beam = sum / n
		# Along the ground where its light falls.
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		var foot := Vector3(at.x, 0, at.z)
		var psum := 0.0
		var pn := 0
		var pts: Array = []
		for a in [5.0, 8.0, 11.0, 14.0, 18.0]:
			var g: Vector3 = foot + flat * a
			g.y = sv.ground(g + Vector3.UP * 3.0).y
			if not _on_screen(cam, g, vp) or eye.distance_to(g) > 80.0: continue
			if not _clear(space, eye, g + Vector3.UP * .15, ex): continue
			var v := _diff(on, off, _px(cam, g, vp, size), 6)
			pts.append(snappedf(v, .001))
			psum += v
			pn += 1
		if pn >= 2:
			any = true
			r.pool = psum / pn
			r.points = pts
		if any: res[id] = r
	return res

func _on_screen(cam: Camera3D, p: Vector3, vp: Vector2) -> bool:
	if cam.is_position_behind(p): return false
	var s := cam.unproject_position(p)
	return s.x > 8 and s.y > 8 and s.x < vp.x - 8 and s.y < vp.y - 8

func _px(cam: Camera3D, p: Vector3, vp: Vector2, size: Vector2) -> Vector2i:
	var s := cam.unproject_position(p) / vp * size
	return Vector2i(int(s.x), int(s.y))

## Nothing solid between the eye and `p` (the lamp's own mast left out), and not through the cabin (its glass doors and
## windows have no solid, but are drawn dark at night: what is behind them is not seen).
func _clear(space: PhysicsDirectSpaceState3D, eye: Vector3, p: Vector3, ex: Array) -> bool:
	if sv.cabin != null and not sv.cabin.keepout.is_empty():
		var box: AABB = sv.cabin.transform * (sv.cabin.keepout[0] as AABB)
		if box.intersects_segment(eye, p): return false
	var q := PhysicsRayQueryParameters3D.create(eye, p, 2)
	q.exclude = ex
	var hit := space.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(p) < .4

## What the lamps add round pixel `c` (half-width `w`): the mean of the luminance gained.
func _diff(on: Image, off: Image, c: Vector2i, w: int) -> float:
	var sum := 0.0
	var n := 0
	for y in range(c.y - w, c.y + w + 1):
		for x in range(c.x - w, c.x + w + 1):
			if x < 0 or y < 0 or x >= on.get_width() or y >= on.get_height(): continue
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			sum += (a.r - b.r) * .2126 + (a.g - b.g) * .7152 + (a.b - b.b) * .0722
			n += 1
	return sum / n if n > 0 else 0.0

## What the lamps add round pixel `c` within `w`, only over what is dark with them off (luminance under .06); -2 when too
## little of it is.
func _dark_diff(on: Image, off: Image, c: Vector2i, w: int, rank := -1.0) -> float:
	var sum := 0.0
	var n := 0
	var all := PackedFloat32Array()
	var step := maxi(1, w / 8)
	for y in range(c.y - w, c.y + w + 1, step):
		for x in range(c.x - w, c.x + w + 1, step):
			if x < 0 or y < 0 or x >= on.get_width() or y >= on.get_height(): continue
			if Vector2(x - c.x, y - c.y).length() > w: continue
			var b := off.get_pixel(x, y)
			var lb := b.r * .2126 + b.g * .7152 + b.b * .0722
			if lb > .06: continue
			var a := on.get_pixel(x, y)
			sum += a.r * .2126 + a.g * .7152 + a.b * .0722 - lb
			all.append(a.r * .2126 + a.g * .7152 + a.b * .0722 - lb)
			n += 1
	if n < 6: return -2.0
	if rank >= 0.0:
		all.sort()
		return all[mini(int(rank * n), n - 1)]
	return sum / n

func _perimeter() -> void:
	sv._break(st.pieces.keys(), false)
	for e: Dictionary in sv.jobs.plan:
		var p: Dictionary = (e.p as Dictionary).duplicate()
		p.l = 0
		_put(p)
	for t in ["gate_l", "gate_r"]:
		var g: Dictionary = sv.jobs.gate_slot.duplicate()
		g.t = t
		_put(g)

func _put(p: Dictionary) -> bool:
	session.team[1].pos = st.transform_of(p).origin + (sv.origin - st.transform_of(p).origin).normalized() * 2.5
	var why: String = sv.try_place(1, p)
	session.team[1].pos = sv.origin + Vector3(0, .7, 0)
	return why == ""

## `n_lamps` floodlights round the cabin, spread by bearing, each in the free cell nearest the walls at its bearing:
## by turns aimed out (over the wall) and along the wall (as a builder sets them; build.gd turns any from a blocked throw).
func _place_lamps() -> Array:
	var rect: Rect2i = sv.jobs._rect
	var free: Array = []
	for i in range(rect.position.x, rect.end.x):
		for j in range(rect.position.y, rect.end.y):
			var p := {"t": "floodlight", "i": i, "j": j, "l": 0, "r": 0}
			if st.why_not(p, -1, Vector3.INF, []) != "": continue
			var c: Vector3 = st.cell_centre(i, j, 0)
			var v := Vector2(c.x - sv.origin.x, c.z - sv.origin.z)
			# (Inside the walls: a wall between it and the forest.)
			if not _inside(i, j): continue
			free.append([i, j, v.angle(), v.length()])
	var ids: Array = []
	for k in n_lamps:
		var a := wrapf(TAU * k / n_lamps + .2, -PI, PI)
		var best: Array = []
		var best_s := INF
		for f: Array in free:
			var da := absf(wrapf(float(f[2]) - a, -PI, PI))
			var s := da * 20.0 - float(f[3])
			if s < best_s:
				best_s = s
				best = f
		if best.is_empty(): break
		free.erase(best)
		var outward := Vector2(cos(float(best[2])), sin(float(best[2])))
		var want := 0
		var want_d := -INF
		for r in 4:
			var d: Vector2i = st.STAIR_DIR[r]
			var dd := Vector2(d.x, d.y).dot(outward)
			if k % 2 == 1: dd = -absf(dd)
			if dd > want_d:
				want_d = dd
				want = r
		var p := {"t": "floodlight", "i": int(best[0]), "j": int(best[1]), "l": 0, "r": want}
		if not _put(p): continue
		for id in st.pieces:
			var q: Dictionary = st.pieces[id]
			if str(q.t) == "floodlight" and int(q.i) == int(best[0]) and int(q.j) == int(best[1]): ids.append(int(id))
	return ids

## Cell (i, j) has a wall somewhere out from it along each of the four ways (inside the perimeter).
func _inside(i: int, j: int) -> bool:
	for d: Vector2i in st.STAIR_DIR:
		var hit := false
		var c := Vector2i(i, j)
		for s in 14:
			if st.blocker(c, c + d) >= 0:
				hit = true
				break
			c += d
		if not hit: return false
	return true
