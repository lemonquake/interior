extends SceneTree
## Survive the Night (0.85): which way up each downloaded model stands. One model per row, turned so each of its six
## axes points up in turn (+X -X +Y -Y +Z -Z), side by side.
##   godot --path game --script res://tests/forest_orient_views.gd -- --out=<dir> --models=a,b,c
const DIR := "res://assets/models/forest/"
const UPS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const UP_NAMES := ["+X", "-X", "+Y", "-Y", "+Z", "-Z"]

func _initialize() -> void: run.call_deferred()

## The turn that takes `axis` (model space) to +Y.
static func turn_for(axis: Vector3) -> Basis:
	if axis.is_equal_approx(Vector3.UP): return Basis.IDENTITY
	if axis.is_equal_approx(Vector3.DOWN): return Basis(Vector3.RIGHT, PI)
	var q := Quaternion(axis, Vector3.UP)
	return Basis(q)

func run() -> void:
	var out := "user://"
	var models: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--models="): models = Array(a.trim_prefix("--models=").split(","))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1800, 300 * models.size())
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.62, .7, .78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.75, .75, .75)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.current = true
	var biggest := 1.0
	for r in models.size():
		var proto: Node3D = (load(DIR + str(models[r]) + ".gltf") as PackedScene).instantiate()
		var size := 0.0
		for mi in proto.find_children("*", "MeshInstance3D", true, false):
			size = maxf(size, (mi as MeshInstance3D).get_aabb().get_longest_axis_size())
		proto.free()
		for c in 6:
			var n: Node3D = (load(DIR + str(models[r]) + ".gltf") as PackedScene).instantiate()
			var holder := Node3D.new()
			root.add_child(holder)
			holder.add_child(n)
			n.basis = turn_for(UPS[c]) * Basis.from_scale(Vector3.ONE / size * 3.0)
			holder.position = Vector3(c * 4.0, -r * 4.0, 0)
			var tag := Label3D.new()
			tag.text = "%s  up %s" % [models[r], UP_NAMES[c]]
			tag.font_size = 32
			tag.pixel_size = .006
			tag.position = holder.position + Vector3(0, -.4, 2)
			tag.modulate = Color.BLACK
			root.add_child(tag)
	cam.size = maxf(4.0 * models.size(), 24.0 / 6.0 * models.size() * 0 + 4.0 * models.size())
	cam.size = 4.0 * models.size()
	cam.position = Vector3(10, -models.size() * 2.0 + 3.0, 30)
	cam.look_at(cam.position + Vector3(0, -.12, -1), Vector3.UP)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg(out.path_join("orient.jpg"), .9)
	print("ORIENT_VIEW done")
	quit()
