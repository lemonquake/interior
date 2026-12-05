#pragma once
// 1.00: the infected's per-step work in native code. Each function here is a line-for-line port of a GDScript one
// (named beside it) and gives the same answer from the same input: scalars in double as GDScript's float, vector
// parts in float as Godot's Vector3, the engine's own sin/atan2/exp/floor through UtilityFunctions. What reads the
// world or the game's own state (a ray, a shape, a dictionary the scripts keep) is read through the same calls.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <unordered_map>
#include <vector>

namespace godot {

class HordeNative : public RefCounted {
	GDCLASS(HordeNative, RefCounted)

	// ---- zombie_nav.gd `_search`: the window it can reach, on flat arrays, numbered per search.
	std::vector<double> w_cost, w_height, m_floor, h_floor;
	std::vector<int32_t> w_parent, w_gen, m_gen, h_gen, m_level, h_level;
	std::vector<uint8_t> w_state;
	std::vector<double> heap_f;
	std::vector<int32_t> heap_o, heap_i;
	int32_t heap_n = 0;
	int32_t gen = 0;
	void _window();
	void _heap_push(double f, int32_t o, int32_t idx);
	int32_t _heap_pop();

	// ---- build.gd field (the way in): its search as a job, one per base (`structures` object).
	struct Field {
		std::vector<float> cost, heap_c;
		std::vector<int32_t> heap_i;
		int64_t n = 0;
		void push(double c, int64_t k);
		void pop();
	};
	std::unordered_map<uint64_t, Field> fields;
	struct Pieces; // what edge_cost reads of a base, read once per call
	double _edge_cost(Object *st, Pieces &pc, int64_t ax, int64_t ay, int64_t bx, int64_t by);

protected:
	static void _bind_methods();

public:
	String version() const { return "1.00"; }

	// zombie_nav.gd `_search(from, to, limit)`.
	PackedVector3Array nav_search(Object *nav, const Vector3 &from, const Vector3 &to, int64_t limit);

	// build.gd `field_start(targets)` and `field_step(budget_us)` (true when done).
	void field_start(Object *st, const Array &targets);
	bool field_step(Object *st, int64_t budget_us);
	// build.gd `edge_cost(a, b)`.
	double edge_cost(Object *st, const Vector2i &a, const Vector2i &b);

	// defences.gd `lamp_on(id)` and `lure_near(at, r)`.
	struct Lamps;
	bool lamp_on(Object *defences, const Variant &id);
	Array lure_near(Object *defences, const Vector3 &at, double r);
};

} // namespace godot
