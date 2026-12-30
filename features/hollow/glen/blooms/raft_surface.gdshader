shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Screen-space relief is filtered before differentiation. It stays subtle at
// gameplay distance and does not depend on a tangent frame or a texture.
vec3 relief_normal(vec3 n, vec3 p, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	vec3 grad = sign(det) * (dFdx(h) * a + dFdy(h) * b);
	return abs(det) > 0.000000001 ? normalize(abs(det) * n - grad) : n;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float wet = 1.0 - smoothstep(0.014, 0.115, local_p.y);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float sun = break_light(world_p * 5.0, TIME);
	vec3 dye = COLOR.rgb;
	float rough = 0.70;
	float spec = 0.29;
	float height = 0.0;
	if (kind < 0.16) {
		// Soft cells in the cupped leaf, with fine branching veins along its rib.
		float t = clamp((local_p.z + 0.92) / 1.84, 0.0, 1.0);
		float width = max(0.025, 0.51 * pow(max(0.0001, sin(3.14159 * t)), 0.68));
		float u = (local_p.x - 0.018 * sin(3.14159 * t)) / width;
		float branch = (t - 0.10 * abs(u)) * 11.24;
		float aa = min(0.24, max(0.035, fwidth(branch)));
		float vein = 1.0 - smoothstep(0.025, 0.025 + aa, abs(fract(branch - 0.09) - 0.5));
		float leaf_mask = (1.0 - smoothstep(0.87, 1.04, abs(u))) * smoothstep(0.07, 0.18, t)
			* (1.0 - smoothstep(0.83, 0.98, t));
		vec2 cell = local_p.xz * 115.0;
		float fine = 1.0 - smoothstep(0.045, 0.23, length(fwidth(cell)));
		float fleck = tuft(cell * 0.43);
		dye *= 0.84 + 0.22 * tuft(cell * 0.055) + 0.10 * (fleck - 0.5) * fine;
		dye = mix(dye, dye * vec3(1.17, 1.10, 0.88), vein * leaf_mask * 0.48);
		if (!FRONT_FACING) { dye *= vec3(0.90, 0.96, 0.85); }
		height = (0.00055 * vein * leaf_mask + 0.00024 * fleck * fine);
		rough = mix(0.52, 0.29, wet);
		spec = 0.38;
	} else if (kind < 0.37) {
		vec2 q = local_p.xz * 58.0 + local_p.y * vec2(19.0, 31.0);
		dye *= 0.86 + 0.20 * tuft(q * 0.38);
		rough = mix(0.55, 0.31, wet);
	} else if (kind < 0.63) {
		// A cut crescent exposes the softer pith beneath the willow skin.
		bool crosspiece = kind > 0.575;
		bool inner = kind < 0.47;
		bool cut_face = kind > 0.525 && kind < 0.552;
		if (cut_face) {
			vec2 q = local_p.xy * 126.0;
			float grain = tuft(q + tuft(q * 0.41));
			float fine = 1.0 - smoothstep(0.07, 0.36, length(fwidth(q)));
			dye *= 0.86 + 0.24 * grain;
			height = 0.00035 * grain * fine;
		} else {
			// Long, uneven fibres remain readable after the fine pores fade.
			vec2 q = crosspiece ? vec2((local_p.z + 0.72 * local_p.y) * 88.0, local_p.x * 4.1)
				: vec2((local_p.x + 0.55 * local_p.y) * 86.0, local_p.z * 4.1);
			float fine = 1.0 - smoothstep(0.05, 0.24, length(fwidth(q)));
			float warp = tuft(q * vec2(0.16, 0.65));
			float fiber = sin(q.x * 5.1 + warp * 3.0 + q.y * 0.6);
			float broad = tuft(q * vec2(0.31, 0.52));
			float stripe = tuft(q * vec2(0.71, 0.25) + warp * 0.65);
			dye *= 0.71 + 0.30 * broad + 0.16 * stripe + 0.075 * fiber * fine;
			if (inner) { dye *= vec3(0.85, 0.83, 0.75); }
			height = 0.00065 * (broad + 0.18 * fiber * fine);
		}
		rough = mix(0.69, 0.32, wet);
		spec = 0.34;
	} else if (kind < 0.704) {
		// Subdued, twisted flax bindings.
		vec2 q = local_p.xz * 115.0 + local_p.y * vec2(31.0, 83.0);
		float fine = 1.0 - smoothstep(0.04, 0.22, length(fwidth(q)));
		float twist = sin((q.x + q.y) * 3.0);
		dye *= 0.84 + 0.23 * tuft(q * 0.31) + 0.085 * twist * fine;
		height = twist * fine * 0.00038;
		rough = mix(0.77, 0.41, wet);
	} else if (kind < 0.735) {
		// Woven cotton on the folded ties. Filter the warp and weft as the
		// camera recedes, retaining the larger variation in the dyed yarn.
		vec2 q = vec2((local_p.x + 0.23 * local_p.z) * 88.0,
			(local_p.z + 0.92 * local_p.y) * 96.0);
		float fine = 1.0 - smoothstep(0.045, 0.26, length(fwidth(q)));
		float warp = sin(q.x * 6.28318 + 0.45 * sin(q.y * 1.5708));
		float weft = sin(q.y * 6.28318);
		float woven = warp * weft;
		dye *= 0.91 + 0.16 * tuft(q * 0.27) + 0.11 * woven * fine;
		height = 0.00034 * woven * fine;
		rough = mix(0.82, 0.58, wet);
		spec = 0.25;
	} else if (kind < 0.81) {
		// Thrown clay and a fine coir weave on the lower body.
		float a = atan(local_p.z, local_p.x);
		float weave = sin(a * 38.0 + local_p.y * 165.0) * sin(a * 38.0 - local_p.y * 165.0);
		float fine = 1.0 - smoothstep(0.045, 0.21, length(fwidth(vec2(a * 38.0, local_p.y * 165.0))));
		float body = 1.0 - smoothstep(0.132, 0.153, local_p.y);
		float grain = tuft(local_p.xz * 57.0 + local_p.y * vec2(41.0, 73.0));
		float wheel = sin(local_p.y * 210.0 + 0.8 * grain);
		dye *= 0.83 + 0.22 * grain + 0.045 * wheel + 0.10 * weave * body * fine;
		height = 0.00045 * grain + 0.00032 * weave * body * fine;
		rough = mix(0.60, 0.35, smoothstep(0.14, 0.18, local_p.y));
		spec = 0.38;
	} else if (kind < 0.94) {
		// Damp loam is irregular at both clod and grain scales.
		vec2 q = local_p.xz * 125.0 + local_p.y * vec2(31.0, 19.0);
		float fine = 1.0 - smoothstep(0.045, 0.22, length(fwidth(q)));
		float clod = tuft(q * 0.19 + tuft(q * 0.071));
		float grain = tuft(q);
		dye *= 0.67 + 0.46 * clod + 0.20 * (grain - 0.5) * fine;
		height = 0.0018 * clod + 0.00045 * grain * fine;
		rough = 0.82;
	} else {
		// Tiny opaque dew beads catch a crisp highlight without alpha sorting.
		rough = 0.12;
		spec = 0.78;
	}
	if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
	dye *= mix(1.0, 0.86, wet * 0.55);
	ALBEDO = underwood(dye, sun);
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.66) * (kind < 0.37 ? 0.13 : 0.025);
	EMISSION = dye * (0.012 + 0.028 * edge);
}
