shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// 0.82: an optic's glass in the hands (scripts/gun.gd `_lens_material`). Clear glass with a faint coating that shows
// only toward the rim, and the reticle a reflex sight throws out to infinity: it is drawn where the eye's ray runs
// parallel to the sight's axis, so wherever the eye is behind the glass the dot sits on the line the rounds go down
// (the drawn sight line, scripts/gun.gd `_shot_basis`), and it moves with the weapon, never with the eye.
// Sizes are shares of half the picture's height, so the dot and the ring look the same at every resolution.

uniform int style = 0;                                     // 0 glass only, 1 dot, 2 ring and dot
uniform vec3 axis_local = vec3(0.0, 0.0, -1.0);            // the sight's line in the model's own frame
uniform vec3 coating : source_color = vec3(0.62, 0.78, 0.86);
uniform float coat = 0.035;                                // how much of the coating shows face on
uniform float rim = 0.22;                                  // and at a grazing angle
uniform vec4 colour : source_color = vec4(1.0, 0.09, 0.05, 1.0);
uniform float glow = 1.6;
uniform float dot_size = 0.0085;
uniform float ring_size = 0.075;
uniform float ring_width = 0.0065;
uniform float bright = 1.0;                                // the reticle's brightness (dimmed a little in the dark)
uniform float lens_k = 5.0;                                // 1 / tan(half the view's field), set by scripts/gun.gd

void fragment() {
	vec3 ray = normalize(VERTEX);
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(axis_local, 0.0)).xyz);
	float along = dot(ray, axis);
	// How far off the axis this ray looks, in shares of half the picture's height.
	float off = along > 0.0 ? length(ray - along * axis) / along * lens_k : 10.0;
	float aa = max(fwidth(off), 0.0008);
	float mark = 0.0;
	if (style >= 1) {
		mark = 1.0 - smoothstep(dot_size - aa, dot_size + aa, off);
	}
	if (style == 2) {
		float ring = 1.0 - smoothstep(ring_width * 0.5 - aa, ring_width * 0.5 + aa, abs(off - ring_size));
		mark = max(mark, ring);
	}
	mark *= bright;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float glass = coat + rim * pow(1.0 - facing, 3.0);
	ALBEDO = mix(coating, colour.rgb * glow, mark);
	ALPHA = clamp(max(glass, mark), 0.0, 1.0);
}
