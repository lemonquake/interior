extends Node3D
## Test only: a plain box house with the cabin's interface (scripts/coop/survive/cabin.gd), used while that is missing.
var keepout: Array[AABB] = []
var chest_spot: Transform3D
var materializer_spot: Transform3D
var entrance := Vector3(0, .5, -9.5)
var spawn_spots: Array[Vector3] = []
var lookout := Vector3(4, 3.4, 2)
var lights: Array[Light3D] = []

func build() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.55, .38, .22)
	# Floor, back and side walls, a roof; the front open (the glass doors' opening).
	for spec in [[Vector3(0, .1, 0), Vector3(14, .2, 12)], [Vector3(0, 1.8, 6), Vector3(14, 3.6, .2)], [Vector3(-7, 1.8, 0), Vector3(.2, 3.6, 12)],
			[Vector3(7, 1.8, 0), Vector3(.2, 3.6, 12)], [Vector3(0, 3.7, 0), Vector3(14, .2, 12)], [Vector3(-4.5, 1.8, -6), Vector3(5, 3.6, .2)], [Vector3(4.5, 1.8, -6), Vector3(5, 3.6, .2)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		mi.mesh = bm
		mi.material_override = mat
		mi.position = spec[0]
		add_child(mi)
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = spec[1]
		c.shape = b
		c.position = spec[0]
		body.add_child(c)
	keepout.append(AABB(Vector3(-8, -1, -10.5), Vector3(16, 8, 18)))
	chest_spot = Transform3D(Basis(Vector3.UP, PI), Vector3(-4, .2, -3))
	materializer_spot = Transform3D(Basis(Vector3.UP, PI), Vector3(3, .2, 4.5))
	for i in 5: spawn_spots.append(Vector3(-3 + i * 1.5, .2, 0))
	var l := OmniLight3D.new()
	l.position = Vector3(0, 3, 0)
	l.omni_range = 9
	add_child(l)
	lights.append(l)

func set_lit(amount: float) -> void:
	for l in lights: l.light_energy = amount * 1.2
