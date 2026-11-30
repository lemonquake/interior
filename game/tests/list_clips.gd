extends SceneTree
## Lists every clip (name, length) in the infected's animation files.
func _initialize() -> void:
	for f in ["zombie_anims", "zombie_extra_anims", "berserker_anims", "heavyarm_anims", "lucky_anims"]:
		var path := "res://assets/characters/zombies/%s.glb" % f
		if not ResourceLoader.exists(path): continue
		var n := (load(path) as PackedScene).instantiate()
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var out := []
		for a in ap.get_animation_list(): out.append("%s %.2f" % [a, ap.get_animation(a).length])
		print("CLIPS %s: %s" % [f, ", ".join(out)])
		n.free()
	quit(0)
