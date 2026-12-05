#pragma once
// 1.01: blood's drops in native code (scripts/blood.gd). A drop's arc to the first thing it meets (`_launch`: up to
// eight rays, each one made anew in GDScript, here one ray query used again) and every drop's flight frame by frame
// (`_process`: a dictionary a drop and a call a drop to the MultiMesh, here packed arrays and one buffer a frame).
// Line-for-line ports, the same answer from the same input: scalars in double as GDScript's float, vector parts in
// float as Godot's Vector3 (tests/gore_same.gd checks it both ways in one process).
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <vector>

namespace godot {

class GoreNative : public RefCounted {
	GDCLASS(GoreNative, RefCounted)

	Ref<PhysicsRayQueryParameters3D> ray;
	// The drops in the air, in blood.gd's order (`_flying`): where, how fast, how long up, how long it has, its size.
	std::vector<Vector3> fp, fv;
	std::vector<double> ft, flife, fsize;
	PackedFloat32Array buf;
	void _erase(size_t i);

protected:
	static void _bind_methods();

public:
	String version() const { return "1.01"; }

	// blood.gd `_launch`: [life (s until it lands, 1.5 when it meets nothing), the ray's hit, the way it was going].
	Array arc(Object *space, const Vector3 &from, const Vector3 &velocity, int64_t mask);
	// A drop into the air (after `arc`).
	void fly_add(const Vector3 &p, const Vector3 &v, double life, double size);
	// blood.gd `_process`'s flight: each drop on by `delta`; those whose time is up taken out (their indices returned,
	// highest first, as blood.gd removes them); the rest written to `multimesh` (TRANSFORM_3D, `instances` long).
	PackedInt32Array fly_step(double delta, const RID &multimesh, int64_t instances);
	int64_t fly_count() const { return (int64_t)fp.size(); }
	void fly_clear();
};

} // namespace godot
