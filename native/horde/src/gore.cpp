#include "gore.h"

#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <algorithm>

using namespace godot;

void GoreNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("version"), &GoreNative::version);
	ClassDB::bind_method(D_METHOD("arc", "space", "from", "velocity", "mask"), &GoreNative::arc);
	ClassDB::bind_method(D_METHOD("fly_add", "p", "v", "life", "size"), &GoreNative::fly_add);
	ClassDB::bind_method(D_METHOD("fly_step", "delta", "multimesh", "instances"), &GoreNative::fly_step);
	ClassDB::bind_method(D_METHOD("fly_count"), &GoreNative::fly_count);
	ClassDB::bind_method(D_METHOD("fly_clear"), &GoreNative::fly_clear);
}

// blood.gd `_launch`:
//	for i in 8:
//		var h := .05 + .04 * i
//		var q := p + v * h + Vector3.DOWN * (4.9 * h * h)
//		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, MASK))
//		if not hit.is_empty():
//			t += h * p.distance_to(hit.position) / maxf(p.distance_to(q), .0001)
//			v.y -= 9.8 * h
//			break
//		t += h
//		v.y -= 9.8 * h
//		p = q
Array GoreNative::arc(Object *space_obj, const Vector3 &from, const Vector3 &velocity, int64_t mask) {
	Array out;
	PhysicsDirectSpaceState3D *space = Object::cast_to<PhysicsDirectSpaceState3D>(space_obj);
	if (space == nullptr) {
		return out;
	}
	if (ray.is_null()) {
		ray.instantiate();
	}
	ray->set_collision_mask((uint32_t)mask);
	Vector3 p = from;
	Vector3 v = velocity;
	double t = 0.0;
	Dictionary hit;
	for (int i = 0; i < 8; i++) {
		double h = .05 + .04 * (double)i;
		Vector3 q = p + v * (real_t)h + Vector3(0, -1, 0) * (real_t)(4.9 * h * h);
		ray->set_from(p);
		ray->set_to(q);
		hit = space->intersect_ray(ray);
		if (!hit.is_empty()) {
			Vector3 at = hit["position"];
			t += h * (double)p.distance_to(at) / std::max((double)p.distance_to(q), .0001);
			v.y = (real_t)((double)v.y - 9.8 * h);
			break;
		}
		t += h;
		v.y = (real_t)((double)v.y - 9.8 * h);
		p = q;
	}
	// "life": t if not hit.is_empty() else 1.5; "way": v.normalized() if v.length() > .01 else Vector3.DOWN
	out.push_back(hit.is_empty() ? 1.5 : t);
	out.push_back(hit);
	out.push_back((double)v.length() > .01 ? v.normalized() : Vector3(0, -1, 0));
	return out;
}

void GoreNative::fly_add(const Vector3 &p, const Vector3 &v, double life, double size) {
	fp.push_back(p);
	fv.push_back(v);
	ft.push_back(0.0);
	flife.push_back(life);
	fsize.push_back(size);
}

void GoreNative::_erase(size_t i) {
	fp.erase(fp.begin() + i);
	fv.erase(fv.begin() + i);
	ft.erase(ft.begin() + i);
	flife.erase(flife.begin() + i);
	fsize.erase(fsize.begin() + i);
}

// blood.gd `_process`:
//	for i in range(_flying.size() - 1, -1, -1):
//		d.t = float(d.t) + delta
//		if float(d.t) >= float(d.life): remove, land, continue
//		var v: Vector3 = d.v
//		d.p = (d.p as Vector3) + v * delta
//		v.y -= 9.8 * delta
//		d.v = v
//	then each one shown: Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(float(d.size) * .8, .012)), d.p)
PackedInt32Array GoreNative::fly_step(double delta, const RID &multimesh, int64_t instances) {
	PackedInt32Array landed;
	for (int64_t i = (int64_t)fp.size() - 1; i >= 0; i--) {
		ft[i] = ft[i] + delta;
		if (ft[i] >= flife[i]) {
			landed.push_back((int32_t)i);
			_erase((size_t)i);
			continue;
		}
		Vector3 v = fv[i];
		fp[i] = fp[i] + v * (real_t)delta;
		v.y = (real_t)((double)v.y - 9.8 * delta);
		fv[i] = v;
	}
	if (instances <= 0 || !multimesh.is_valid()) {
		return landed;
	}
	if (buf.size() != instances * 12) {
		buf.resize(instances * 12);
		buf.fill(0.0f);
	}
	float *w = buf.ptrw();
	int64_t shown = std::min((int64_t)fp.size(), instances);
	for (int64_t k = 0; k < shown; k++) {
		real_t s = (real_t)std::max(fsize[k] * .8, .012);
		const Vector3 &at = fp[k];
		float *d = w + k * 12;
		// (MultiMesh's own layout: the basis by rows, each row's last the origin's part.)
		d[0] = s;
		d[1] = 0.0f;
		d[2] = 0.0f;
		d[3] = at.x;
		d[4] = 0.0f;
		d[5] = s;
		d[6] = 0.0f;
		d[7] = at.y;
		d[8] = 0.0f;
		d[9] = 0.0f;
		d[10] = s;
		d[11] = at.z;
	}
	RenderingServer::get_singleton()->multimesh_set_buffer(multimesh, buf);
	return landed;
}

void GoreNative::fly_clear() {
	fp.clear();
	fv.clear();
	ft.clear();
	flife.clear();
	fsize.clear();
}
