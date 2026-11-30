extends SceneTree
## Scratch (0.82): the optic lens shader on a pane in front of a camera, in a transparent SubViewport like the gun's.
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(400, 400)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 22.0
	vp.add_child(cam)
	var pane := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(.04, .04)
	pane.mesh = quad
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/optic_lens.gdshader")
	m.set_shader_parameter("style", 2)
	m.set_shader_parameter("lens_k", 1.0 / tan(deg_to_rad(11.0)))
	pane.material_override = m
	vp.add_child(pane)
	pane.position = Vector3(0, 0, -.2)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("res://../work/v83/lens_probe.png")
	for p: Vector2i in [Vector2i(200, 200), Vector2i(200, 215), Vector2i(200, 240), Vector2i(260, 200), Vector2i(300, 300), Vector2i(5, 5)]:
		print("LENS ", p, " ", img.get_pixelv(p))
	quit()
