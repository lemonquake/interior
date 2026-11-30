extends SceneTree
## 0.84: every weapon's model sockets and size (for the squad's third-person holds): prints GUN_SOCKETS <json>.
##   godot --headless --path game --script res://tests/gun_sockets_probe.gd -- --out=<file.json>

func _initialize() -> void: run.call_deferred()

func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		if c is Node3D: t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

func run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var res := {}
	var stock := {"glock17": "res://assets/models/story/glock17.glb", "ar15": "res://assets/models/story/ar15.glb", "pump12": "res://assets/models/story/shotgun.glb", "bolt338": "res://assets/models/story/sniper.glb"}
	for id: String in InteriorArsenal.WEAPONS:
		var packed: PackedScene = load(stock[id]) if stock.has(id) else InteriorArsenal.scene(id)
		if packed == null:
			res[id] = {"missing": true}
			continue
		var node := packed.instantiate() as Node3D
		root.add_child(node)
		var at := {}
		for key: String in ["grip_r", "grip_l", "muzzle", "eject", "rear_sight", "front_sight", "butt", "bolt_handle", "mag"]:
			var s := node.find_child(key, true, false) as Node3D
			if s != null:
				var o := _rel(s, node).origin
				at[key] = [snappedf(o.x, .001), snappedf(o.y, .001), snappedf(o.z, .001)]
		var box := AABB()
		var first := true
		var names := []
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var bb := _rel(m, node) * m.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		for n: Node in node.find_children("*", "Node3D", true, false):
			var nm := String(n.name).to_lower()
			for w in ["mag", "bolt", "forend", "fore", "pump", "slide", "cylinder", "drum", "handle", "barrel", "stock", "charg", "cover", "hammer", "lever"]:
				if w in nm:
					names.append(String(n.name))
					break
		res[id] = {"class": InteriorArsenal.class_of(id), "at": at, "aabb": [snappedf(box.position.x, .001), snappedf(box.position.y, .001), snappedf(box.position.z, .001), snappedf(box.size.x, .001), snappedf(box.size.y, .001), snappedf(box.size.z, .001)], "parts": names, "stats": InteriorArsenal.stats(id).keys()}
		node.queue_free()
	var text := JSON.stringify(res, "  ")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(text)
	print("GUN_SOCKETS done ", res.size())
	quit()
