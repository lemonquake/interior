// 0.98 (the horde): a figure skinned on the GPU from the baked clips (scripts/crowd/crowd_bake.gd, crowd_anim.gd).
// No skeleton is posed for it on the CPU: each vertex is moved here by its four bones, read from the bake at the
// frames its two clip slots are at (crowd_time, the clock the CPU reads too), cross-faded as AnimationPlayer does.
// The mesh is the figure's own (its bone indices and weights kept); only its material is this one.

global uniform float crowd_time;
uniform sampler2D crowd_bones : filter_nearest, repeat_disable;
uniform int crowd_binds = 24;
uniform int crowd_rows = 2048;
uniform float crowd_fps = 30.0;
// Each slot: (first frame, frames, length s, loops 1/0) and (start time, start phase, rate, the clip's baked frames a
// second: 60, more for a fast swing).
instance uniform vec4 crowd_a = vec4(0.0, 1.0, 1.0, 1.0);
instance uniform vec4 crowd_at = vec4(0.0, 0.0, 1.0, 0.0);
instance uniform vec4 crowd_b = vec4(0.0, 1.0, 1.0, 1.0);
instance uniform vec4 crowd_bt = vec4(0.0, 0.0, 1.0, 0.0);
// The cross-fade from slot b to slot a: (start time, length s).
instance uniform vec2 crowd_blend = vec2(-1000.0, 0.0);

// Frames either side of a slot's phase and the mix between them (as CrowdAnim.frames_at).
vec3 crowd_frames(vec4 c, vec4 ct) {
	float phase = ct.y + (crowd_time - ct.x) * ct.z;
	float fps = ct.w > 0.0 ? ct.w : crowd_fps;
	float n = c.y;
	float len = c.z;
	bool loop = c.w > .5;
	float u = loop ? (phase - len * floor(phase / len)) * fps : clamp(phase, 0.0, len) * fps;
	float f0 = min(floor(u), n - 1.0);
	float f1 = f0 + 1.0;
	float t1;
	if (loop) {
		t1 = min(f1, len * fps);
		if (f1 >= n) f1 = 0.0;
	} else {
		if (f1 >= n) f1 = n - 1.0;
		t1 = min(f1, len * fps);
	}
	float span = t1 - f0;
	float k = span > .0001 ? clamp((u - f0) / span, 0.0, 1.0) : 0.0;
	return vec3(c.x + f0, c.x + f1, k);
}

ivec2 crowd_texel(float frame, int bind) {
	int f = int(frame + .5);
	int col = f / crowd_rows;
	return ivec2(col * crowd_binds * 3 + bind * 3, f - col * crowd_rows);
}

// One bind's 3x4 matrix rows at a slot's frames (mixed between the two frames).
void crowd_rows3(vec3 fr, int bind, out vec4 r0, out vec4 r1, out vec4 r2) {
	ivec2 p0 = crowd_texel(fr.x, bind);
	ivec2 p1 = crowd_texel(fr.y, bind);
	r0 = mix(texelFetch(crowd_bones, p0, 0), texelFetch(crowd_bones, p1, 0), fr.z);
	r1 = mix(texelFetch(crowd_bones, p0 + ivec2(1, 0), 0), texelFetch(crowd_bones, p1 + ivec2(1, 0), 0), fr.z);
	r2 = mix(texelFetch(crowd_bones, p0 + ivec2(2, 0), 0), texelFetch(crowd_bones, p1 + ivec2(2, 0), 0), fr.z);
}

void crowd_skin(inout vec3 vertex, inout vec3 normal, inout vec3 tangent, inout vec3 binormal, uvec4 bi, vec4 bw) {
	vec3 fa = crowd_frames(crowd_a, crowd_at);
	float w = crowd_blend.y > 0.0 ? clamp((crowd_time - crowd_blend.x) / crowd_blend.y, 0.0, 1.0) : 1.0;
	vec3 fb = w < .9999 ? crowd_frames(crowd_b, crowd_bt) : fa;
	vec4 m0 = vec4(0.0);
	vec4 m1 = vec4(0.0);
	vec4 m2 = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		float wt = bw[i];
		if (wt <= 0.0) continue;
		int bind = int(bi[i]);
		vec4 a0; vec4 a1; vec4 a2;
		crowd_rows3(fa, bind, a0, a1, a2);
		if (w < .9999) {
			vec4 b0; vec4 b1; vec4 b2;
			crowd_rows3(fb, bind, b0, b1, b2);
			a0 = mix(b0, a0, w);
			a1 = mix(b1, a1, w);
			a2 = mix(b2, a2, w);
		}
		m0 += a0 * wt;
		m1 += a1 * wt;
		m2 += a2 * wt;
	}
	vec4 v = vec4(vertex, 1.0);
	vertex = vec3(dot(m0, v), dot(m1, v), dot(m2, v));
	normal = normalize(vec3(dot(m0.xyz, normal), dot(m1.xyz, normal), dot(m2.xyz, normal)));
	tangent = normalize(vec3(dot(m0.xyz, tangent), dot(m1.xyz, tangent), dot(m2.xyz, tangent)));
	binormal = normalize(vec3(dot(m0.xyz, binormal), dot(m1.xyz, binormal), dot(m2.xyz, binormal)));
}
