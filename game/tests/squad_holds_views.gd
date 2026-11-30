extends SceneTree
## 0.84: every kind of weapon as a squadmate holds it (scripts/coop/squad_pose.gd, gun_holds.gd), rendered close:
##   godot --path game --script res://tests/squad_holds_views.gd -- --shots=<dir> [--ids=ar15,glock17,...] [--all]
##       [--poses=ready,aim,...] [--check]
## One picture per weapon and pose (<id>_<pose>.jpg) and HOLD_CHECK lines: the gun hand on the grip, the support hand
## on the gun, the butt in the pocket and the right eye on the sights when aimed (--check: every weapon, no pictures,
## fails on any off).
var fig
var cam: Camera3D
var shots := ""
var ids: Array = []
var poses: Array = []
var check_only := false
var failed := []
## --atts=red_dot,suppressor,grip_vertical: fitted to every weapon shown (those its mounts take).
var atts := 0
const SquadPose := preload("res://scripts/coop/squad_pose.gd")
const Holds := preload("res://scripts/coop/gun_holds.gd")
## One of each family, and the odd ones (bullpup, top magazine, magazine in the grip, the .50).
const SHOWN := ["glock17", "sauer_p9", "eruption_ad15", "magnum_vex", "uzi", "stinger_mp7", "talon_p90", "ar15", "kestrel_k74",
	"auger_a3", "bulwark_g3", "pump12", "ranger_87", "gausser_db", "cyclone_aa12", "bolt338", "titan_b50", "drakon_svd"]
const ALL_POSES := ["ready", "aim", "aim_side", "point", "recoil", "walk", "run", "kneel", "kneel_side", "squat", "reload", "cycle", "hit", "slung"]

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func act(flags: int, r_t := 0.0, r_len := 0.0, cycle := -1.0, moving := 0.0) -> PackedFloat32Array:
	var a := PackedFloat32Array([flags, r_t, r_len, 0, 0, 0, 1, 0, 0, -1, 0, 0, Holds.index_of(fig.held_id), cycle, moving, atts])
	return a

func hold(a: PackedFloat32Array, pitch: float, secs: float, clip := "idle") -> void:
	fig.pose(clip)
	var t := 0.0
	while t < secs:
		fig.fit_attachments(int(a[15]))
		fig.squad_act(a, fig.held_kind == "rifle", pitch, false)
		await process_frame
		t += 1.0 / 60.0

func shot(name: String, eye: Vector3, look: Vector3) -> void:
	if check_only: return
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	await frames(2)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(ProjectSettings.globalize_path(shots).path_join(name + ".jpg"), .9)
	print("SQUAD_HOLD_VIEW ", name)

func measure(label: String, aimed: bool) -> void:
	var sp = fig.squad_pose
	var line := "HOLD_CHECK %s grip %.3f support %.3f" % [label, sp.grip_err, sp.support_err]
	if aimed and str(sp.spec.hold) == "shoulder":
		line += " butt %.3f eye %.3f" % [sp.butt_err, sp.eye_err]
		# (The butt slides a few centimetres in the pocket for the cheek weld, lower for a tall optic: a chin weld.)
		if sp.butt_err > .08: failed.append("%s: butt %.2f m off the shoulder" % [label, sp.butt_err])
		if sp.eye_err > .045: failed.append("%s: eye %.2f m off the sights" % [label, sp.eye_err])
	print(line)
	if sp.grip_err > .03: failed.append("%s: gun hand %.2f m off the grip" % [label, sp.grip_err])
	if sp.support_err > .05: failed.append("%s: support hand %.2f m off the gun" % [label, sp.support_err])

func want(p: String) -> bool:
	return poses.is_empty() or p in poses

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
		if a.begins_with("--ids="): ids = Array(a.trim_prefix("--ids=").split(","))
		if a.begins_with("--poses="): poses = Array(a.trim_prefix("--poses=").split(","))
		if a == "--all": ids = InteriorArsenal.WEAPONS.keys()
		if a == "--check": check_only = true
		if a.begins_with("--atts="):
			for att in a.trim_prefix("--atts=").split(","): atts |= Holds.att_bit(att)
	if ids.is_empty(): ids = SHOWN.duplicate()
	if check_only and ids == SHOWN: ids = InteriorArsenal.WEAPONS.keys()
	if shots == "": shots = "user://squad_holds"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.62, .63, .65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.62, .62, .64)
	env.environment.ambient_light_energy = 1.0
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = .5
	world.add_child(fill)
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var gs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(30, .2, 30)
	gs.shape = gb
	gs.position.y = -.1
	ground.add_child(gs)
	var gm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	gm.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.72, .72, .72)
	gm.material_override = mat
	ground.add_child(gm)
	world.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 38.0
	world.add_child(cam)
	cam.current = true
	fig = load("res://scripts/coop/figure.gd").new()
	world.add_child(fig)
	fig.setup("res://assets/characters/survivors/alex.glb", Vector3.ZERO, "Alex")
	fig.caption.visible = false
	await frames(5)
	# The figure faces -Z (world); its right is +X.
	var front := Vector3(1.75, 1.4, -2.75)
	var side := Vector3(3.0, 1.25, -.3)
	var c := Vector3(0, .98, -.25)
	var D := SquadPose.F_DRAWN
	var UP := SquadPose.F_AIM | SquadPose.F_ADS
	for id: String in ids:
		fig.carry_weapon(id)
		var sp = fig.squad_pose
		sp.reload_t = -1.0
		sp.cycle_t = -1.0
		await hold(act(D), 0.0, .9)
		measure(id + " ready", false)
		if want("ready"): await shot(id + "_ready", front, c)
		await hold(act(D | UP), 0.0, .9)
		measure(id + " aimed", true)
		if want("aim"): await shot(id + "_aim", front, c)
		if want("aim_side"): await shot(id + "_aim_side", side, c + Vector3(0, .15, 0))
		if want("point"):
			await hold(act(D | SquadPose.F_AIM), 0.0, .8)
			measure(id + " pointed", false)
			await shot(id + "_point", front, c)
		if want("recoil"):
			await hold(act(D | UP), 0.0, .4)
			fig.fire_flash(fig.held_kind == "rifle")
			for i in 3:
				fig.squad_act(act(D | UP), fig.held_kind == "rifle", 0.0, false)
				await process_frame
			await shot(id + "_recoil", side, c + Vector3(0, .15, 0))
			await hold(act(D | UP), 0.0, .6)
		if want("walk"):
			await hold(act(D | UP, 0, 0, -1, 1.4), 0.0, .7, "walk")
			measure(id + " walking", true)
			await shot(id + "_walk", front, c)
		if want("run"):
			await hold(act(D, 0, 0, -1, 4.0), 0.0, .8, "run")
			measure(id + " running", false)
			await shot(id + "_run", front, c)
		if want("kneel"):
			await hold(act(D | UP, 0, 0, -1, 0.0), 0.0, 1.0, "crouch_walk")
			measure(id + " kneeling", true)
			await shot(id + "_kneel", front + Vector3(0, -.4, 0), c + Vector3(0, -.4, 0))
			if want("kneel_side"): await shot(id + "_kneel_side", side + Vector3(0, -.35, 0), c + Vector3(0, -.3, 0))
		if want("squat"):
			await hold(act(D, 0, 0, -1, 0.0), 0.0, 1.0, "crouch_walk")
			await shot(id + "_squat", front + Vector3(0, -.4, 0), c + Vector3(0, -.4, 0))
		if want("reload"):
			var style := str(sp.spec.reload)
			var length := 1.6 if bool(sp.spec.handgun) and style != "revolver" else 2.4
			var flags := D | SquadPose.F_RELOAD
			var u := .42
			if style == "shells" or style == "break":
				flags |= SquadPose.F_SHELLS
				length = SquadPose.SHELL_TIME
				u = .45
			if style == "revolver":
				u = .3
			await hold(act(D), 0.0, .4)
			sp.reload_t = -1.0
			fig.squad_act(act(flags, u * length * (1.0 if style != "shells" and style != "break" else 1.0), length), fig.held_kind == "rifle", 0.0, false)
			sp.reload_t = u * length
			sp._reload_age = 1.0
			for i in 20:
				sp.reload_t = u * length if style != "shells" and style != "break" else u * length
				fig.squad_act(act(flags, u * length, length), fig.held_kind == "rifle", 0.0, false)
				await process_frame
			await shot(id + "_reload", front, c)
			sp.reload_t = -1.0
			await hold(act(D), 0.0, .4)
		if want("cycle") and str(sp.spec.action) != "":
			await hold(act(D | UP), 0.0, .6)
			var t := .45 if str(sp.spec.action) == "bolt" else .3
			for i in 12:
				sp.cycle_t = t
				fig.squad_act(act(D | UP | SquadPose.F_CYCLE, 0, 0, t), fig.held_kind == "rifle", 0.0, false)
				await process_frame
			await shot(id + "_cycle", side, c + Vector3(0, .15, 0))
			sp.cycle_t = -1.0
			await hold(act(D | UP), 0.0, .4)
		if want("hit"):
			await hold(act(D | UP), 0.0, .5)
			fig.squad_hit(.8, 1.0, 9.0)
			for i in 5:
				fig.squad_act(act(D | UP), fig.held_kind == "rifle", 0.0, false)
				await process_frame
			await shot(id + "_hit", front, c)
			await hold(act(D | UP), 0.0, .6)
		if want("slung"):
			await hold(act(0), 0.0, .8, "walk")
			await shot(id + "_slung", Vector3(-1.9, 1.5, 1.9), c)
		await hold(act(D), 0.0, .2)
	print("SQUAD_HOLDS ", "ok" if failed.is_empty() else "FAILED")
	for f in failed:
		print("SQUAD_HOLDS_FAIL ", f)
	quit(0 if failed.is_empty() else 1)
