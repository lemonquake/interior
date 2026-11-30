class_name InteriorBoxKit
extends RefCounted
## 0.34: boxes and cylinders by the hundred, into one mesh.
##
## `SurfaceTool.append_from(BoxMesh.new(), ...)` makes each box on the graphics card and reads it back: most of a
## millisecond a box, and the fences that shut the map are four hundred of them. Here the unit box (and a unit
## cylinder for each number of sides) is read once; every box after that is its twenty-four corners turned and
## moved in script. `pour` puts the lot into a SurfaceTool in one go (the same vertices and indices `append_from`
## would have added, box by box), `commit` makes a mesh of them by themselves.

static var _unit_box: Array = []

## 0.71: one square of welded mesh (64 px: the wire 5 px, opaque; the rest clear), made once; and a see-through
## material of it laid on in world space (10 cm squares of 8 mm wire), for what stops a body where a wall would be
## too much: an anti-climb screen, a cage, a fence across a ditch.
static var _grid: ImageTexture
static func mesh_grid() -> ImageTexture:
	if _grid != null: return _grid
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			img.set_pixel(x, y, Color(1, 1, 1, 1) if x < 5 or y < 5 else Color(1, 1, 1, 0))
	img.generate_mipmaps()
	_grid = ImageTexture.create_from_image(img)
	return _grid

static func mesh_material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "Welded mesh"
	m.albedo_texture = mesh_grid()
	m.albedo_color = colour
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 10.0
	m.metallic = .45
	m.roughness = .5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m
static var _unit_cylinders := {}

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var uvs := PackedVector2Array()
var indices := PackedInt32Array()
## 0.65: per-vertex colours, only once another kit has been taken in (`take`, InteriorColourBatch).
var colors := PackedColorArray()
## 0.65: where each shape starts (its first vertex, its first index), so a kit can be split by place.
var shape_v := PackedInt32Array()
var shape_i := PackedInt32Array()

## 0.71 (tests/fake_audit.gd): with `trace` on, every box and cylinder laid down is kept, in the kit's own space (the
## space of the mesh it ends up in), with the lines that laid it, so a drawn thing found walked through names its code.
static var trace := false
static var traced: Array = []
## 0.74 (tests/surface_audit.gd): with `trace` on, the material id each kit was made for (kit instance id -> id).
static var trace_ids := {}
## (Traced: the kits whose shapes this one took, so a mesh names only its own kits' pieces.)
var _from := {}

func _trace(size: Vector3, xf: Transform3D, round := false) -> void:
	var who: Array = []
	for f: Dictionary in get_stack():
		var fn := str(f.get("function", ""))
		if fn in ["_trace", "box", "cylinder"] and str(f.get("source", "")).ends_with("box_kit.gd"): continue
		who.append("%s:%s:%d" % [str(f.get("source", "")).get_file().get_basename(), fn, int(f.get("line", 0))])
		if who.size() >= 4: break
	traced.append([xf, size, " < ".join(who), get_instance_id(), round])

func box(size: Vector3, xf: Transform3D) -> void:
	if trace: _trace(size, xf)
	if _unit_box.is_empty():
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		_unit_box = mesh.get_mesh_arrays()
	_add(_unit_box, size, xf)

func cylinder(radius: float, height: float, sides: int, xf: Transform3D) -> void:
	if trace: _trace(Vector3(radius * 2.0, height, radius * 2.0), xf, true)
	if not _unit_cylinders.has(sides):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = sides
		mesh.rings = 1
		_unit_cylinders[sides] = mesh.get_mesh_arrays()
	_add(_unit_cylinders[sides], Vector3(radius, height, radius), xf)

func _add(unit: Array, scale: Vector3, xf: Transform3D) -> void:
	var v: PackedVector3Array = unit[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = unit[Mesh.ARRAY_NORMAL]
	var t: PackedFloat32Array = unit[Mesh.ARRAY_TANGENT]
	var uv: PackedVector2Array = unit[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = unit[Mesh.ARRAY_INDEX]
	var base := vertices.size()
	shape_v.append(base)
	shape_i.append(indices.size())
	var basis := xf.basis
	for i in v.size():
		vertices.append(xf * (v[i] * scale))
		normals.append(basis * n[i])
		var along := basis * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
		tangents.append(along.x)
		tangents.append(along.y)
		tangents.append(along.z)
		tangents.append(t[i * 4 + 3])
	uvs.append_array(uv)
	for i in index:
		indices.append(base + i)

## 0.65: another kit's shapes added to these, all in one colour (InteriorColourBatch). Shapes added without a colour
## are white.
func take(other: InteriorBoxKit, colour: Color) -> void:
	if trace:
		_from[other.get_instance_id()] = true
		_from.merge(other._from)
	var base := vertices.size()
	if colors.size() < base:
		var pad := PackedColorArray()
		pad.resize(base - colors.size())
		pad.fill(Color.WHITE)
		colors.append_array(pad)
	vertices.append_array(other.vertices)
	normals.append_array(other.normals)
	tangents.append_array(other.tangents)
	uvs.append_array(other.uvs)
	var tint := PackedColorArray()
	tint.resize(other.vertices.size())
	tint.fill(colour)
	colors.append_array(tint)
	var start := indices.size()
	indices.append_array(other.indices)
	if base != 0:
		for i in range(start, indices.size()):
			indices[i] += base

## 0.65: shape `k` of another kit added to these in one colour (InteriorColourBatch, by place).
func take_shape(other: InteriorBoxKit, k: int, colour: Color) -> void:
	if trace:
		_from[other.get_instance_id()] = true
		_from.merge(other._from)
	var v0 := other.shape_v[k]
	var v1 := other.shape_v[k + 1] if k + 1 < other.shape_v.size() else other.vertices.size()
	var i0 := other.shape_i[k]
	var i1 := other.shape_i[k + 1] if k + 1 < other.shape_i.size() else other.indices.size()
	var base := vertices.size()
	if colors.size() < base:
		var pad := PackedColorArray()
		pad.resize(base - colors.size())
		pad.fill(Color.WHITE)
		colors.append_array(pad)
	shape_v.append(base)
	shape_i.append(indices.size())
	vertices.append_array(other.vertices.slice(v0, v1))
	normals.append_array(other.normals.slice(v0, v1))
	tangents.append_array(other.tangents.slice(v0 * 4, v1 * 4))
	uvs.append_array(other.uvs.slice(v0, v1))
	var tint := PackedColorArray()
	tint.resize(v1 - v0)
	tint.fill(colour)
	colors.append_array(tint)
	var shift := base - v0
	for i in range(i0, i1):
		indices.append(other.indices[i] + shift)

func is_empty() -> bool:
	return vertices.is_empty()

func clear() -> void:
	vertices = PackedVector3Array()
	normals = PackedVector3Array()
	tangents = PackedFloat32Array()
	uvs = PackedVector2Array()
	indices = PackedInt32Array()
	colors = PackedColorArray()
	shape_v = PackedInt32Array()
	shape_i = PackedInt32Array()

## A mesh of what was added; null when nothing was.
func commit() -> ArrayMesh:
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	if not colors.is_empty():
		if colors.size() < vertices.size():
			var pad := PackedColorArray()
			pad.resize(vertices.size() - colors.size())
			pad.fill(Color.WHITE)
			colors.append_array(pad)
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if trace: mesh.set_meta("kits", [get_instance_id()] + _from.keys())
	return mesh

## Everything added so far into `tool`, and start again.
func pour(tool: SurfaceTool) -> void:
	var mesh := commit()
	if mesh != null:
		tool.append_from(mesh, 0, Transform3D.IDENTITY)
	clear()
