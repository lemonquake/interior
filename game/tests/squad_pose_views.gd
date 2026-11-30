extends SceneTree
## 0.75: the squad's gun handling, reloads, flinch, vault and climb as another player sees them (scripts/coop/
## squad_pose.gd), rendered on a lit floor beside a 1 m box:
##   godot --path game --script res://tests/squad_pose_views.gd -- --shots=<dir> [--only=<name,...>]
## Prints SQUAD_POSE_VIEW <name> per picture and checks the hands: the gun hand at the gun, the support hand on it.
var fig
var cam: Camera3D
var shots := ""
var only: Array = []
var failed := []
const SquadPose := preload("res://scripts/coop/squad_pose.gd")

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await process_frame

func shot(name: String, eye: Vector3, look: Vector3) -> void:
	if not only.is_empty() and not name in only: return
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	await frames(6)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(ProjectSettings.globalize_path(shots).path_join(name + ".jpg"), .9)
	print("SQUAD_POSE_VIEW ", name)

func act(flags: int, r_t := 0.0, r_len := 0.0) -> PackedFloat32Array:
	return PackedFloat32Array([flags, r_t, r_len, 0, 0, 0, 1, 0, 0])

func hold(a: PackedFloat32Array, rifle: bool, pitch: float, secs: float, clip := "idle") -> void:
	fig.pose(clip)
	var t := 0.0
	while t < secs:
		fig.squad_act(a, rifle, pitch, false)
		await process_frame
		t += 1.0 / 60.0

## The support hand's distance from where it holds the gun, the gun hand's from the gun's grip.
func hands_on(label: String) -> void:
	var sp = fig.squad_pose
	print("SQUAD_POSE HANDS %s support hand %.3f m off, gun hand %.3f m off" % [label, sp.support_err, sp.grip_err])
	if sp.support_err > .05: failed.append("%s: support hand %.2f m off the gun" % [label, sp.support_err])
	if sp.grip_err > .03: failed.append("%s: gun hand %.2f m off the grip" % [label, sp.grip_err])

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	if shots == "": shots = "user://squad_pose"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.16, .17, .19)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.55, .55, .58)
	env.environment.ambient_light_energy = .9
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.4
	world.add_child(sun)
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
	mat.albedo_color = Color(.42, .41, .38)
	gm.material_override = mat
	ground.add_child(gm)
	world.add_child(ground)
	# The thing to vault and climb: 1.0 m high, 0.5 m deep, its near face 0.6 m ahead (-Z) of the start.
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 1.0, .5)
	box.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(.55, .36, .26)
	box.material_override = bmat
	box.position = Vector3(6.0, .5, -.85)
	world.add_child(box)
	cam = Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	cam.current = true
	fig = load("res://scripts/coop/figure.gd").new()
	world.add_child(fig)
	fig.setup("res://assets/characters/survivors/alex.glb", Vector3.ZERO, "Alex")
	fig.caption.visible = false
	fig.carry(true)
	await frames(10)
	var side := Vector3(3.2, 1.3, -.2)
	var front := Vector3(1.4, 1.5, -2.6)
	var c := Vector3(0, 1.1, 0)
	var D := SquadPose.F_DRAWN
	# --- The rifle.
	await hold(act(D), true, 0.0, .8)
	hands_on("rifle at the ready")
	await shot("rifle_ready_side", side, c)
	await shot("rifle_ready_front", front, c)
	await hold(act(D | SquadPose.F_AIM), true, 0.0, .8)
	hands_on("rifle aimed")
	await shot("rifle_aim_side", side, c)
	await shot("rifle_aim_front", front, c)
	await shot("rifle_aim_back", Vector3(-1.2, 1.7, 2.6), c)
	await hold(act(D | SquadPose.F_AIM), true, .45, .6)
	await shot("rifle_aim_up", side, c)
	await hold(act(D | SquadPose.F_AIM), true, -.45, .6)
	await shot("rifle_aim_down", side, c)
	await hold(act(D | SquadPose.F_AIM), true, 0.0, .6, "walk")
	hands_on("rifle aimed walking")
	await shot("rifle_aim_walk", side, c)
	await hold(act(D | SquadPose.F_AIM), true, 0.0, .3)
	fig.fire_flash(true)
	await frames(2)
	await shot("rifle_recoil", side, c)
	for u in [.08, .3, .45, .62, .78, .9]:
		fig.squad_pose.reload_t = -1.0
		await hold(act(D | SquadPose.F_RELOAD, u * 2.4, 2.4), true, 0.0, .05)
		fig.squad_pose.reload_t = u * 2.4
		fig.squad_pose.reload_len = 2.4
		await frames(3)
		await shot("rifle_reload_%02d" % int(u * 100), front, c)
	fig.squad_pose.reload_t = -1.0
	await hold(act(D | SquadPose.F_AIM), true, 0.0, .5)
	fig.squad_hit(.6, 1.0)
	await frames(5)
	await shot("rifle_flinch", side, c)
	await frames(40)
	# --- The pistol.
	fig.carry(false)
	await hold(act(D), false, 0.0, .8)
	await shot("pistol_ready_side", side, c)
	await hold(act(D | SquadPose.F_AIM), false, 0.0, .8)
	hands_on("pistol aimed")
	await shot("pistol_aim_side", side, c)
	await shot("pistol_aim_front", front, c)
	for u in [.25, .55, .8]:
		fig.squad_pose.reload_t = u * 1.6
		fig.squad_pose.reload_len = 1.6
		fig.squad_act(act(D | SquadPose.F_RELOAD, u * 1.6, 1.6), false, 0.0, false)
		await frames(3)
		await shot("pistol_reload_%02d" % int(u * 100), front, c)
	fig.squad_pose.reload_t = -1.0
	# --- The vault and the climb over the box (the figure moved along the owner's own path: player.gd `_mantle_tick`).
	fig.carry(true)
	await hold(act(D), true, 0.0, .5)
	for kind: String in ["vault", "climb"]:
		var over: bool = kind == "vault"
		var from := Vector3(6.0, 0, 0)
		var to := Vector3(6.0, 0, -1.7) if over else Vector3(6.0, 1.0, -.95)
		var sp = fig.squad_pose
		sp.mantle = {"over": over, "height": 1.0, "time": 1000.0, "side": 1.0, "across": Vector2(to.x - from.x, to.z - from.z).length(), "drop": from.y - to.y}
		for t in [0.05, .25, .45, .65, .85]:
			var up := smoothstep(0.0, .62, t)
			var flat := from.lerp(to, smoothstep(.42, 1.0, t))
			var y := lerpf(from.y, to.y, up)
			if over:
				y = lerpf(from.y, 1.1, up) if t < .62 else lerpf(1.1, to.y, smoothstep(.62, 1.0, t))
			fig.global_position = Vector3(flat.x, y, flat.z)
			sp.mantle_t = t
			for i in 8:
				sp.mantle_t = t
				await process_frame
			await shot("%s_%02d" % [kind, int(t * 100)], Vector3(10.2, 1.7, -.85), Vector3(6.0, 1.05, -.85))
	# --- 0.79: the roll (forward and backward), the hang, and up / over from a hang, as the others see them.
	var sp2 = fig.squad_pose
	sp2.mantle_t = -1.0
	sp2._w_mantle = 0.0
	await hold(act(D), true, 0.0, .4)
	for back: bool in [false, true]:
		var name := "roll_back" if back else "roll"
		sp2.roll_back = back
		sp2.roll_time = 1000.0
		for t: float in [.08, .22, .38, .5, .62, .78, .95]:
			# (Along the owner's way: about 2.6 m over the roll, slowing at the end.)
			var along: float = 2.6 * (t - .5 * pow(maxf(0.0, t - .62) / .38, 2.0) * .38)
			fig.global_position = Vector3(18.0, 0, -along * (-1.0 if back else 1.0))
			fig.rotation.y = 0.0
			for i in 6:
				sp2.roll_t = t
				sp2._w_roll = 1.0
				await process_frame
			await shot("%s_%02d" % [name, int(t * 100)], Vector3(22.0, 1.2, fig.global_position.z), Vector3(18.0, .6, fig.global_position.z))
		sp2.roll_t = -1.0
		sp2._w_roll = 0.0
	# The hang and the climb up: a 2.3 m block, its face 0.3 m ahead of the hanging feet.
	var block := MeshInstance3D.new()
	var blm := BoxMesh.new()
	blm.size = Vector3(2.0, 2.3, 1.0)
	block.mesh = blm
	block.material_override = bmat
	block.position = Vector3(24.0, 1.15, -.8)
	world.add_child(block)
	var thin := MeshInstance3D.new()
	var thm := BoxMesh.new()
	thm.size = Vector3(2.0, 2.2, .2)
	thin.mesh = thm
	thin.material_override = bmat
	thin.position = Vector3(30.0, 1.1, -.4)
	world.add_child(thin)
	for slide: float in [0.0, 1.0]:
		fig.global_position = Vector3(24.0, 2.3 - 1.72, 0)
		for i in 30:
			sp2.hang_on = true
			sp2.hang_height = 1.72
			sp2.hang_slide = slide
			await process_frame
		await shot("hang" if slide == 0.0 else "hang_moving", Vector3(26.8, 1.9, 1.6), Vector3(24.0, 1.5, -.3))
	await shot("hang_side", Vector3(28.2, 1.6, -.3), Vector3(24.0, 1.4, -.3))
	for over: bool in [false, true]:
		var x := 30.0 if over else 24.0
		var top := 2.2 if over else 2.3
		var from := Vector3(x, top - 1.72, 0)
		var to := Vector3(x, 0, -.8) if over else Vector3(x, top, -.64)
		var low := maxf(0.0, top - 1.72 + .2)
		var across := .8 if over else .64
		sp2.hang_on = false
		sp2.mantle = {"over": over, "height": 1.72, "time": 1000.0, "side": 1.0, "across": across, "drop": (top - low) if over else from.y - to.y, "hang": true}
		sp2._w_mantle = 1.0
		for t: float in [.05, .2, .35, .5, .65, .8, .95]:
			var y: float
			var flat: Vector3
			if over:
				flat = from.lerp(Vector3(x, 0, -.8), smoothstep(.3, .8, t))
				y = lerpf(from.y, top + .12, smoothstep(0.0, .5, t)) if t < .5 else lerpf(top + .12, low, smoothstep(.55, 1.0, t))
			else:
				flat = from.lerp(to, smoothstep(.42, 1.0, t))
				y = lerpf(from.y, to.y, smoothstep(0.0, .62, t))
			fig.global_position = Vector3(flat.x, y, flat.z)
			for i in 6:
				sp2.mantle_t = t
				sp2._w_mantle = 1.0
				await process_frame
			await shot("%s_%02d" % ["over_from_hang" if over else "up_from_hang", int(t * 100)], Vector3(x + 4.2, 1.9, -.4), Vector3(x, 1.4, -.4))
		sp2.mantle_t = -1.0
	print("SQUAD_POSE %s%s" % ["ok" if failed.is_empty() else "FAIL ", "" if failed.is_empty() else str(failed)])
	quit(0 if failed.is_empty() else 1)
