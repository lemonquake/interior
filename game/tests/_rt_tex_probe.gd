extends SceneTree
## 1.00 (diagnostic): which texture work gives "_texture_2d_update: p_image is empty" under the separate render thread.
## Each step runs alone, then 15 frames pass; the engine's errors land between the step markers (stderr).
##   godot --path game --render-thread separate --script res://tests/_rt_tex_probe.gd
var ui: Control

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in n: await process_frame

func step(name: String) -> void:
	await frames(15)
	printerr("PROBE_STEP ", name)

func _run() -> void:
	await step("boot")
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	await step("label_theme_16")
	var l := Label.new(); l.text = "Abc 123 night"; ui.add_child(l)
	await step("label_theme_40")
	var l2 := Label.new(); l2.text = "Abc 123 night XYZ"; l2.add_theme_font_size_override("font_size", 40); ui.add_child(l2)
	await step("label_mono_22")
	var f := load("res://assets/fonts/XanhMono-Regular.ttf")
	var l3 := Label.new(); l3.text = "Mono glyphs 0123456789"; l3.add_theme_font_override("font", f)
	l3.add_theme_font_size_override("font_size", 22); ui.add_child(l3)
	await step("gradient2d")
	var g := GradientTexture2D.new(); g.gradient = Gradient.new(); g.fill = GradientTexture2D.FILL_RADIAL
	var tr := TextureRect.new(); tr.texture = g; ui.add_child(tr)
	await step("gradient2d_change")
	g.width = 128; g.gradient.set_color(0, Color.RED)
	await step("gradient1d")
	var g1 := GradientTexture1D.new(); g1.gradient = Gradient.new()
	var tr1 := TextureRect.new(); tr1.texture = g1; ui.add_child(tr1)
	await step("noise2d")
	var n := NoiseTexture2D.new(); n.noise = FastNoiseLite.new(); n.width = 64; n.height = 64
	var tr2 := TextureRect.new(); tr2.texture = n; ui.add_child(tr2)
	await step("imagetex_create")
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8); img.fill(Color.WHITE)
	var it := ImageTexture.create_from_image(img)
	var tr3 := TextureRect.new(); tr3.texture = it; ui.add_child(tr3)
	await step("imagetex_update")
	img.fill(Color.BLUE); it.update(img)
	await step("label3d")
	var cam := Camera3D.new(); root.add_child(cam)
	var l4 := Label3D.new(); l4.text = "Label three d"; l4.position = Vector3(0, 0, -3); root.add_child(l4)
	await step("richtext")
	var rt := RichTextLabel.new(); rt.bbcode_enabled = true; rt.text = "[b]bold[/b] [i]italic[/i] plain"
	rt.size = Vector2(400, 80); ui.add_child(rt)
	await step("end")
	quit()
