extends SceneTree
## 0.89: the Sleepy Store's pictures (assets/ui/store/<slot>_<key>.png) for what has no item icon: every outfit (whole
## survivor), every hair style (head and shoulders) and the five survivors, rendered on the Profile page's own stage.
##   godot --path game --resolution 800x1000 --script res://tests/store_thumbs.gd -- [--only=outfit.pyjamas,...] [--out=<dir>]
const Stage := preload("res://scripts/account/stage.gd")
var stage
var out := ""

func _initialize() -> void: run.call_deferred()

func shot(full: bool, path: String) -> void:
	stage._shooting = true
	stage.pivot.rotation.y = PI + (.38 if full else .3)
	stage._dust.visible = false
	if full: stage.cam.look_at_from_position(Vector3(0, 1.0, 3.55), Vector3(0, .9, 0))
	else: stage.cam.look_at_from_position(Vector3(.05, 1.62, 1.12), Vector3(0, 1.6, 0))
	if stage.we_attrs() != null: stage.we_attrs().dof_blur_far_distance = 7.5 if full else 2.6
	for i in 3: await RenderingServer.frame_post_draw
	var img: Image = stage.vp.get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var crop: Image
	if full:
		# 4:5, the whole survivor.
		var cw := mini(w, int(h * .8))
		crop = img.get_region(Rect2i((w - cw) / 2, 0, cw, mini(h, int(cw * 1.25))))
		crop.resize(240, 300, Image.INTERPOLATE_LANCZOS)
	else:
		var side := mini(w, h)
		crop = img.get_region(Rect2i((w - side) / 2, (h - side) / 2, side, side))
		crop.resize(240, 240, Image.INTERPOLATE_LANCZOS)
	crop.save_png(path)
	print("STORE_THUMB ", path)

func run() -> void:
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://assets/ui/store")
	DirAccess.make_dir_recursive_absolute(out)
	stage = Stage.new()
	stage.size = Vector2(800, 1000)
	root.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 10: await process_frame
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/store/catalog.json"))
	var jobs: Array = []
	for i in 5: jobs.append({"id": "character.%d" % i, "look": {"character": i, "outfit": "default"}, "full": true})
	for it: Dictionary in cat.items:
		var slot := str(it.slot)
		if slot == "outfit": jobs.append({"id": it.id, "look": {"character": 0, "outfit": it.key, "hair": "textured_crop", "hair_color": 1}, "full": true})
		elif slot == "hair": jobs.append({"id": it.id, "look": {"character": 0, "outfit": "tactical", "hair": it.key, "hair_color": 2}, "full": false})
	var made := 0
	for j: Dictionary in jobs:
		if not only.is_empty() and not (j.id in only): continue
		stage.set_figure("t", j.look)
		for i in 8: await process_frame
		await shot(bool(j.full), out.path_join(str(j.id).replace(".", "_") + ".png"))
		made += 1
	print("STORE_THUMBS ", made)
	quit(0)
