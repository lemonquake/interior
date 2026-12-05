#include "horde.h"

#include <godot_cpp/classes/time.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3i.hpp>

#include <cmath>
#include <cstdio>
#include <cstdlib>

using namespace godot;

namespace {

// The member and method names read on the scripts' objects (made once, after the engine is up).
struct Names {
	StringName space, cells, nudge, closed, search_deadline, search_aborted, last_expanded, floor_, is_shut;
	StringName origin, f_edges, f_running, field_ready, edge_cost;
	StringName occ, pieces, PIECES, t, slot, gate, low, immune, hp, gate_shut;
	StringName blackout, lamp_k, lamps, sv, structures, off, h, pool, at;
	Names() :
			space("space"), cells("_cells"), nudge("_nudge"), closed("_closed"), search_deadline("search_deadline"),
			search_aborted("search_aborted"), last_expanded("last_expanded"), floor_("_floor"), is_shut("is_shut"),
			origin("origin"), f_edges("_f_edges"), f_running("_f_running"), field_ready("field_ready"),
			edge_cost("edge_cost"), occ("occ"), pieces("pieces"), PIECES("PIECES"), t("t"), slot("slot"), gate("gate"),
			low("low"), immune("immune"), hp("hp"), gate_shut("gate_shut"), blackout("blackout"), lamp_k("_lamp_k"),
			lamps("lamps"), sv("sv"), structures("structures"), off("off"), h("h"), pool("pool"), at("at") {}
};
Names *names() {
	static Names *n = memnew(Names);
	return n;
}

inline int64_t gd_floori(double x) { return (int64_t)std::floor(x); }
inline int64_t gd_absi(int64_t x) { return x < 0 ? -x : x; }
inline int64_t gd_maxi(int64_t a, int64_t b) { return a > b ? a : b; }
inline int64_t gd_mini(int64_t a, int64_t b) { return a < b ? a : b; }
inline uint64_t ticks_usec() { return Time::get_singleton()->get_ticks_usec(); }

// ---- zombie_nav.gd constants
constexpr double CELL = .6;
constexpr double STEP = .32;
constexpr int64_t REACH = 44;
constexpr int64_t SIDE = REACH * 2 + 1;
constexpr int64_t HALF_SIDE = REACH * 4 + 3;
constexpr int WX[8] = { 1, -1, 0, 0, 1, 1, -1, -1 };
constexpr int WZ[8] = { 0, 0, 1, -1, 1, -1, 1, -1 };
// WAYS (the start's neighbours when it stands on none): the same order as zombie_nav.gd's.
constexpr int WAYS[8][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } };

// zombie_nav.gd `_guess`
inline double guess(int64_t ax, int64_t az, int64_t bx, int64_t bz) {
	int64_t dx = gd_absi(ax - bx);
	int64_t dz = gd_absi(az - bz);
	return double(gd_maxi(dx, dz)) + .4142 * double(gd_mini(dx, dz));
}

// zombie_nav.gd `_floor(hx, hz, near_y)` as the search reads it: what `_cells` remembers, else the script's own
// `_floor` (its rays and body checks, its count of probes, what it remembers), so the ground is read exactly as before.
struct Ground {
	Object *nav;
	Dictionary cells;
	int64_t probes = 0; // `_floor` calls that read new ground (the script's `probes` went up by one for each)
	double at(int64_t hx, int64_t hz, double near_y) {
		Vector3i key((int32_t)hx, (int32_t)hz, (int32_t)gd_floori(near_y / 1.1));
		Variant v = cells.get(key, Variant());
		if (v.get_type() != Variant::NIL) {
			return (double)v;
		}
		probes++;
		return (double)nav->call(names()->floor_, hx, hz, near_y);
	}
};

// ---- build.gd constants
constexpr double W = 3.0;
constexpr int64_t GRID_N = 16;
constexpr int64_t GRID_SIDE = GRID_N * 2 + 1;
constexpr int STAIR_DIR[4][2] = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } };
inline bool in_grid(int64_t x, int64_t y) { return gd_absi(x) <= GRID_N && gd_absi(y) <= GRID_N; }
inline int64_t cell_index(int64_t x, int64_t y) { return (x + GRID_N) * GRID_SIDE + (y + GRID_N); }

} // namespace

void HordeNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("version"), &HordeNative::version);
	ClassDB::bind_method(D_METHOD("nav_search", "nav", "from", "to", "limit"), &HordeNative::nav_search);
	ClassDB::bind_method(D_METHOD("field_start", "structures", "targets"), &HordeNative::field_start);
	ClassDB::bind_method(D_METHOD("field_step", "structures", "budget_us"), &HordeNative::field_step);
	ClassDB::bind_method(D_METHOD("edge_cost", "structures", "a", "b"), &HordeNative::edge_cost);
	ClassDB::bind_method(D_METHOD("lamp_on", "defences", "id"), &HordeNative::lamp_on);
	ClassDB::bind_method(D_METHOD("lure_near", "defences", "at", "r"), &HordeNative::lure_near);
}

// ---------------------------------------------------------------- zombie_nav.gd `_search`

void HordeNative::_window() {
	if (w_cost.size() == (size_t)(SIDE * SIDE)) {
		return;
	}
	w_cost.assign(SIDE * SIDE, 0.0);
	w_height.assign(SIDE * SIDE, 0.0);
	w_parent.assign(SIDE * SIDE, 0);
	w_state.assign(SIDE * SIDE, 0);
	w_gen.assign(SIDE * SIDE, 0);
	m_gen.assign(SIDE * SIDE, 0);
	h_gen.assign(HALF_SIDE * HALF_SIDE, 0);
	m_floor.assign(SIDE * SIDE, 0.0);
	m_level.assign(SIDE * SIDE, 0);
	h_floor.assign(HALF_SIDE * HALF_SIDE, 0.0);
	h_level.assign(HALF_SIDE * HALF_SIDE, 0);
}

void HordeNative::_heap_push(double f, int32_t o, int32_t idx) {
	if ((size_t)heap_n >= heap_f.size()) {
		size_t grow = heap_f.size() * 2 > 256 ? heap_f.size() * 2 : 256;
		heap_f.resize(grow);
		heap_o.resize(grow);
		heap_i.resize(grow);
	}
	int32_t i = heap_n;
	heap_n += 1;
	while (i > 0) {
		int32_t up = (i - 1) >> 1;
		double uf = heap_f[up];
		if (f < uf || (f == uf && o > heap_o[up])) {
			heap_f[i] = uf;
			heap_o[i] = heap_o[up];
			heap_i[i] = heap_i[up];
			i = up;
		} else {
			break;
		}
	}
	heap_f[i] = f;
	heap_o[i] = o;
	heap_i[i] = idx;
}

int32_t HordeNative::_heap_pop() {
	int32_t top = heap_i[0];
	heap_n -= 1;
	if (heap_n > 0) {
		double f = heap_f[heap_n];
		int32_t o = heap_o[heap_n];
		int32_t idx = heap_i[heap_n];
		int32_t i = 0;
		int32_t count = heap_n;
		while (true) {
			int32_t l = i * 2 + 1;
			if (l >= count) {
				break;
			}
			int32_t r = l + 1;
			int32_t c = l;
			double cf = heap_f[l];
			if (r < count) {
				double rf = heap_f[r];
				if (rf < cf || (rf == cf && heap_o[r] > heap_o[l])) {
					c = r;
					cf = rf;
				}
			}
			if (cf < f || (cf == f && heap_o[c] > o)) {
				heap_f[i] = cf;
				heap_o[i] = heap_o[c];
				heap_i[i] = heap_i[c];
				i = c;
			} else {
				break;
			}
		}
		heap_f[i] = f;
		heap_o[i] = o;
		heap_i[i] = idx;
	}
	return top;
}

PackedVector3Array HordeNative::nav_search(Object *nav, const Vector3 &from, const Vector3 &to, int64_t limit) {
	Names *N = names();
	int64_t last_expanded = 0;
	nav->set(N->last_expanded, 0);
	PackedVector3Array result;
	if (nav == nullptr) {
		return result;
	}
	Object *space = nav->get(N->space);
	if (space == nullptr) {
		return result;
	}
	Ground ground{ nav, nav->get(N->cells) };
	// cell_of(from); floor_at(start, from.y + .2)
	int64_t start_x = gd_floori((double)from.x / CELL);
	int64_t start_z = gd_floori((double)from.z / CELL);
	double start_y = ground.at(start_x * 2 + 1, start_z * 2 + 1, (double)from.y + .2);
	if (std::isnan(start_y)) {
		// Pressed against something: any neighbour it could step to.
		for (int w = 0; w < 8; w++) {
			start_y = ground.at((start_x + WAYS[w][0]) * 2 + 1, (start_z + WAYS[w][1]) * 2 + 1, (double)from.y + .2);
			if (!std::isnan(start_y)) {
				start_x += WAYS[w][0];
				start_z += WAYS[w][1];
				break;
			}
		}
		if (std::isnan(start_y)) {
			return result;
		}
	}
	_window();
	gen += 1;
	const int32_t g_now = gen;
	heap_n = 0;
	const int64_t sx = start_x - REACH;
	const int64_t sz = start_z - REACH;
	const int64_t hsx = start_x * 2 + 1 - REACH * 2 - 1;
	const int64_t hsz = start_z * 2 + 1 - REACH * 2 - 1;
	Dictionary closed = nav->get(N->closed);
	const bool shut = !closed.is_empty();
	const int64_t gx = gd_floori((double)to.x / CELL);
	const int64_t gz = gd_floori((double)to.z / CELL);
	const int64_t deadline = (int64_t)nav->get(N->search_deadline);
	const int64_t si = REACH * SIDE + REACH;
	w_cost[si] = 0.0;
	w_height[si] = start_y;
	w_state[si] = 1;
	w_gen[si] = g_now;
	int32_t order = 0;
	_heap_push(guess(start_x, start_z, gx, gz), order, (int32_t)si);
	int64_t best = si;
	double best_left = guess(start_x, start_z, gx, gz);
	auto abort = [&]() {
		nav->set(N->last_expanded, last_expanded);
		nav->set(N->search_aborted, true);
		return PackedVector3Array();
	};
	while (heap_n > 0 && last_expanded < limit) {
		const int64_t hi = _heap_pop();
		if (w_state[hi] == 2) {
			continue;
		}
		w_state[hi] = 2;
		last_expanded += 1;
		if (deadline > 0 && last_expanded % 2 == 0 && (int64_t)ticks_usec() > deadline) {
			return abort();
		}
		const int64_t hx = hi / SIDE + sx;
		const int64_t hz = hi % SIDE + sz;
		const int64_t ddx = gd_absi(hx - gx);
		const int64_t ddz = gd_absi(hz - gz);
		const double left = double(gd_maxi(ddx, ddz)) + .4142 * double(gd_mini(ddx, ddz));
		if (left < best_left) {
			best_left = left;
			best = hi;
		}
		if (hx == gx && hz == gz) {
			break;
		}
		const double y = w_height[hi];
		const double g = w_cost[hi];
		const int32_t level = (int32_t)gd_floori(y / 1.1);
		int64_t read = ground.probes;
		for (int i = 0; i < 8; i++) {
			if (read != ground.probes && deadline > 0) {
				read = ground.probes;
				if ((int64_t)ticks_usec() > deadline) {
					return abort();
				}
			}
			const int64_t wx = WX[i];
			const int64_t wz = WZ[i];
			const int64_t nx = hx + wx;
			const int64_t nz = hz + wz;
			if (gd_absi(nx - start_x) > REACH || gd_absi(nz - start_z) > REACH) {
				continue;
			}
			const int64_t ni = (nx - sx) * SIDE + (nz - sz);
			const bool seen = w_gen[ni] == g_now;
			if (seen && w_state[ni] == 2) {
				continue;
			}
			if (shut && !(nx == gx && nz == gz) && (bool)nav->call(N->is_shut, Vector2i((int32_t)nx, (int32_t)nz))) {
				continue;
			}
			double ny;
			if (m_gen[ni] == g_now && m_level[ni] == level) {
				ny = m_floor[ni];
			} else {
				ny = ground.at(nx * 2 + 1, nz * 2 + 1, y);
				m_gen[ni] = g_now;
				m_level[ni] = level;
				m_floor[ni] = ny;
			}
			if (std::isnan(ny)) {
				continue;
			}
			const int64_t mhx = hx * 2 + 1 + wx;
			const int64_t mhz = hz * 2 + 1 + wz;
			const int64_t mi = (mhx - hsx) * HALF_SIDE + (mhz - hsz);
			double mid;
			if (h_gen[mi] == g_now && h_level[mi] == level) {
				mid = h_floor[mi];
			} else {
				mid = ground.at(mhx, mhz, y);
				h_gen[mi] = g_now;
				h_level[mi] = level;
				h_floor[mi] = mid;
			}
			if (std::isnan(mid) || std::fabs(mid - y) > STEP || std::fabs(ny - mid) > STEP) {
				continue;
			}
			if (i >= 4) {
				const int64_t ai = (nx - sx) * SIDE + (hz - sz);
				double a;
				if (m_gen[ai] == g_now && m_level[ai] == level) {
					a = m_floor[ai];
				} else {
					a = ground.at(nx * 2 + 1, hz * 2 + 1, y);
					m_gen[ai] = g_now;
					m_level[ai] = level;
					m_floor[ai] = a;
				}
				if (std::isnan(a) || std::fabs(a - y) > STEP * 2.0) {
					continue;
				}
				const int64_t bi = (hx - sx) * SIDE + (nz - sz);
				double b;
				if (m_gen[bi] == g_now && m_level[bi] == level) {
					b = m_floor[bi];
				} else {
					b = ground.at(hx * 2 + 1, nz * 2 + 1, y);
					m_gen[bi] = g_now;
					m_level[bi] = level;
					m_floor[bi] = b;
				}
				if (std::isnan(b) || std::fabs(b - y) > STEP * 2.0) {
					continue;
				}
			}
			const double ng = g + (i < 4 ? 1.0 : 1.4142);
			if (seen && w_state[ni] == 1 && w_cost[ni] <= ng) {
				continue;
			}
			w_gen[ni] = g_now;
			w_cost[ni] = ng;
			w_height[ni] = ny;
			w_parent[ni] = (int32_t)hi;
			w_state[ni] = 1;
			order += 1;
			const int64_t ex = gd_absi(nx - gx);
			const int64_t ez = gd_absi(nz - gz);
			_heap_push(ng + (double(gd_maxi(ex, ez)) + .4142 * double(gd_mini(ex, ez))), order, (int32_t)ni);
		}
	}
	nav->set(N->last_expanded, last_expanded);
	// The way back, as `spot` gives each cell: its middle, or to one side where only that fits (`_nudge`).
	Dictionary nudge = nav->get(N->nudge);
	std::vector<Vector3> back;
	int64_t at = best;
	while (at != si) {
		const int64_t cx = at / SIDE + sx;
		const int64_t cz = at % SIDE + sz;
		const double y = w_height[at];
		Vector3 p((real_t)(((double)cx + .5) * CELL), (real_t)y, (real_t)(((double)cz + .5) * CELL));
		if (!nudge.is_empty()) {
			Variant v = nudge.get(Vector3i((int32_t)(cx * 2 + 1), (int32_t)(cz * 2 + 1), (int32_t)UtilityFunctions::roundi(y * 10.0)), Variant());
			if (v.get_type() != Variant::NIL) {
				Vector2 nv = v;
				p += Vector3(nv.x, 0.0, nv.y);
			}
		}
		back.push_back(p);
		at = w_parent[at];
	}
	result.resize((int64_t)back.size());
	for (size_t i = 0; i < back.size(); i++) {
		result.set((int64_t)i, back[back.size() - 1 - i]);
	}
	return result;
}

// ---------------------------------------------------------------- build.gd the way in

void HordeNative::Field::push(double c, int64_t k) {
	if ((size_t)n >= heap_c.size()) {
		heap_c.resize(n * 2);
		heap_i.resize(n * 2);
	}
	int64_t at = n;
	n += 1;
	while (at > 0) {
		int64_t parent = (at - 1) / 2;
		if ((double)heap_c[parent] <= c) {
			break;
		}
		heap_c[at] = heap_c[parent];
		heap_i[at] = heap_i[parent];
		at = parent;
	}
	heap_c[at] = (float)c;
	heap_i[at] = (int32_t)k;
}

void HordeNative::Field::pop() {
	n -= 1;
	if (n <= 0) {
		return;
	}
	double c = heap_c[n];
	int32_t k = heap_i[n];
	int64_t at = 0;
	while (true) {
		int64_t l = at * 2 + 1;
		if (l >= n) {
			break;
		}
		int64_t r = l + 1;
		int64_t m = (r < n && heap_c[r] < heap_c[l]) ? r : l;
		if ((double)heap_c[m] >= c) {
			break;
		}
		heap_c[at] = heap_c[m];
		heap_i[at] = heap_i[m];
		at = m;
	}
	heap_c[at] = (float)c;
	heap_i[at] = k;
}

struct HordeNative::Pieces {
	Dictionary occ, pieces, defs;
	explicit Pieces(Object *st) :
			occ(st->get(names()->occ)), pieces(st->get(names()->pieces)), defs(st->get(names()->PIECES)) {}
};

// build.gd `_hk(axis, i, j, l, h)`: "e%d,%d,%d,%d,%d"
static String hk(int64_t axis, int64_t i, int64_t j, int64_t l, int64_t h) {
	char buf[96];
	snprintf(buf, sizeof(buf), "e%lld,%lld,%lld,%lld,%lld", (long long)axis, (long long)i, (long long)j, (long long)l, (long long)h);
	return String(buf);
}

double HordeNative::_edge_cost(Object *st, Pieces &pc, int64_t ax, int64_t ay, int64_t bx, int64_t by) {
	Names *N = names();
	const int64_t axis = ay == by ? 1 : 0;
	const int64_t i = axis == 1 ? gd_maxi(ax, bx) : ax;
	const int64_t j = axis == 1 ? ay : gd_maxi(ay, by);
	double worst = 0.0;
	int64_t halves_shut = 0;
	for (int64_t h = 0; h < 2; h++) {
		// piece_at(_hk(axis, i, j, 0, h))
		const String key = hk(axis, i, j, 0, h);
		const Variant id = pc.occ.get(key, Variant());
		if (id.get_type() == Variant::NIL) {
			continue;
		}
		const Dictionary p = pc.pieces.get(id, Dictionary());
		if (p.is_empty()) {
			continue;
		}
		const String t = p[N->t];
		const Dictionary def = pc.defs[t];
		if (String(def[N->slot]) == String("gate") && !(bool)st->call(N->gate_shut, id)) {
			continue;
		}
		if ((bool)def.get(N->low, false)) {
			worst = worst > 2.5 ? worst : 2.5;
			continue;
		}
		halves_shut += 1;
		// (0.92: a wall is the way in: WALL_COST + its health / WALL_HP_COST; one they cannot break IMMUNE_COST.)
		const double v = (bool)def.get(N->immune, false) ? 420.0 : 14.0 + (double)p[N->hp] / 50.0;
		worst = worst > v ? worst : v;
	}
	if (halves_shut == 1 && worst > 2.5) {
		return 1.5;
	}
	return worst;
}

double HordeNative::edge_cost(Object *st, const Vector2i &a, const Vector2i &b) {
	Pieces pc(st);
	return _edge_cost(st, pc, a.x, a.y, b.x, b.y);
}

void HordeNative::field_start(Object *st, const Array &targets) {
	Names *N = names();
	Field &f = fields[st->get_instance_id()];
	f.cost.assign(GRID_SIDE * GRID_SIDE, (float)INFINITY);
	f.heap_c.assign(GRID_SIDE * GRID_SIDE * 4, 0.0f);
	f.heap_i.assign(GRID_SIDE * GRID_SIDE * 4, 0);
	f.n = 0;
	Dictionary edges = st->get(N->f_edges);
	edges.clear();
	const Vector3 origin = st->get(N->origin);
	for (int64_t i = 0; i < targets.size(); i++) {
		const Vector3 t = targets[i];
		// cell_of: Vector2i(int(floor((at.x - origin.x) / W)), int(floor((at.z - origin.z) / W)))
		const int64_t cx = (int32_t)std::floor(((double)t.x - (double)origin.x) / W);
		const int64_t cy = (int32_t)std::floor(((double)t.z - (double)origin.z) / W);
		if (!in_grid(cx, cy)) {
			continue;
		}
		const int64_t k = cell_index(cx, cy);
		f.cost[k] = 0.0f;
		f.push(0.0, k);
	}
	st->set(N->f_running, true);
}

bool HordeNative::field_step(Object *st, int64_t budget_us) {
	Names *N = names();
	if (!(bool)st->get(N->f_running)) {
		return true;
	}
	Field &f = fields[st->get_instance_id()];
	Dictionary edges = st->get(N->f_edges);
	Pieces pc(st);
	const uint64_t t0 = ticks_usec();
	while (f.n > 0) {
		if ((int64_t)(ticks_usec() - t0) > budget_us) {
			return false;
		}
		const double cost = f.heap_c[0];
		const int64_t k = f.heap_i[0];
		f.pop();
		if (cost > (double)f.cost[k]) {
			continue;
		}
		const int64_t cx = k / GRID_SIDE - GRID_N;
		const int64_t cy = k % GRID_SIDE - GRID_N;
		for (int d = 0; d < 4; d++) {
			const int64_t bx = cx + STAIR_DIR[d][0];
			const int64_t by = cy + STAIR_DIR[d][1];
			if (!in_grid(bx, by)) {
				continue;
			}
			const int64_t nk = cell_index(bx, by);
			const int64_t ek = gd_mini(k, nk) * 4096 + gd_maxi(k, nk);
			double e = (double)edges.get(ek, -1.0);
			if (e < 0.0) {
				e = _edge_cost(st, pc, cx, cy, bx, by);
				edges[ek] = e;
			}
			const double v = cost + 1.0 + e;
			if (v < (double)f.cost[nk]) {
				f.cost[nk] = (float)v;
				f.push(v, nk);
			}
		}
	}
	st->set(N->f_running, false);
	PackedFloat32Array ready;
	ready.resize((int64_t)f.cost.size());
	float *w = ready.ptrw();
	for (size_t i = 0; i < f.cost.size(); i++) {
		w[i] = f.cost[i];
	}
	st->set(N->field_ready, ready);
	return true;
}

// ---------------------------------------------------------------- defences.gd the lamps' lure

struct HordeNative::Lamps {
	bool blackout;
	double k;
	Dictionary lamps, pieces, defs;
	explicit Lamps(Object *df) {
		Names *N = names();
		blackout = df->get(N->blackout);
		k = df->get(N->lamp_k);
		lamps = df->get(N->lamps);
		Object *sv = df->get(N->sv);
		Object *st = sv != nullptr ? (Object *)sv->get(N->structures) : nullptr;
		if (st != nullptr) {
			pieces = st->get(N->pieces);
			defs = st->get(N->PIECES);
		}
	}
	// defences.gd `lamp_on(id)`
	bool on(const Variant &id) const {
		Names *N = names();
		if (blackout || k < .3 || !lamps.has(id)) {
			return false;
		}
		const Dictionary p = pieces.get(id, Dictionary());
		if (p.is_empty() || (bool)p.get(N->off, false)) {
			return false;
		}
		// build.gd `_state(p) < 2`: float(p.hp) / max_hp_of(p) > .33; max_hp_of = float(PIECES[p.t].hp) * levels_of(p)
		const String t = p[N->t];
		int64_t levels = 1;
		const String tt = p.get(N->t, String());
		if (tt == String("stairs") || tt == String("ladder")) {
			const int64_t h = (int64_t)p.get(N->h, 1);
			levels = h > 1 ? h : 1;
		}
		const double max_hp = (double)((Dictionary)defs[t])[N->hp] * (double)levels;
		const double f = (double)p[N->hp] / max_hp;
		return f > .33;
	}
};

bool HordeNative::lamp_on(Object *df, const Variant &id) {
	return Lamps(df).on(id);
}

Array HordeNative::lure_near(Object *df, const Vector3 &at, double r) {
	Names *N = names();
	Lamps L(df);
	Array best;
	double best_d = r;
	const Array ids = L.lamps.keys();
	for (int64_t i = 0; i < ids.size(); i++) {
		const Variant id = ids[i];
		if (!L.on(id)) {
			continue;
		}
		const Dictionary lamp = L.lamps[id];
		const Vector3 pool = lamp[N->pool];
		const double d = (double)Vector2((real_t)((double)pool.x - (double)at.x), (real_t)((double)pool.z - (double)at.z)).length();
		if (d < best_d) {
			best_d = d;
			best = Array();
			best.push_back(id);
			best.push_back(pool);
			best.push_back(lamp[N->at]);
		}
	}
	return best;
}
