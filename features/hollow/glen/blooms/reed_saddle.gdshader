shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Filtered microrelief keeps the woven fibres quiet in the tracking view.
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
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	float sun = break_light(world_p * 5.0, TIME);
	vec3 dye = COLOR.rgb;
	float height = 0.0;
	float rough = 0.74;
	float spec = 0.25;

	if (kind < 0.17) {
		// Willow bark and the exposed pith of each rounded structural rod.
		vec2 q = vec2((local_p.x + 0.46 * local_p.z + 0.72 * local_p.y) * 135.0,
			(local_p.z - 0.42 * local_p.x) * 11.0);
		float fine = 1.0 - smoothstep(0.045, 0.26, length(fwidth(q)));
		float warp = tuft(q * vec2(0.17, 0.68));
		float broad = tuft(q * vec2(0.28, 0.41) + warp);
		float fiber = sin(q.x * 5.8 + warp * 4.0 + q.y);
		dye *= 0.77 + 0.30 * broad + 0.075 * fiber * fine;
		height = 0.00040 * (broad + 0.20 * fiber * fine);
		rough = 0.66;
	} else if (kind < 0.36) {
		// Split willow strands have warm irregular streaks, not uniform stripes.
		vec2 q = local_p.xz * 105.0 + local_p.y * vec2(37.0, 59.0);
		float fine = 1.0 - smoothstep(0.045, 0.24, length(fwidth(q)));
		float grain = tuft(q * 0.34 + 0.6 * tuft(q * 0.12));
		dye *= 0.83 + 0.24 * grain;
		height = 0.00030 * grain * fine;
		rough = 0.76;
	} else if (kind < 0.53) {
		// Honey cord is already modeled in two strands. This adds its finer nap.
		vec2 q = local_p.xz * 195.0 + local_p.y * vec2(82.0, 141.0);
		float fine = 1.0 - smoothstep(0.045, 0.24, length(fwidth(q)));
		float nap = tuft(q * 0.51);
		dye *= 0.85 + 0.23 * nap;
		height = 0.00023 * nap * fine;
		rough = 0.83;
		spec = 0.20;
	} else if (kind < 0.70) {
		// The quilted cushion shows a small crossing of warp and weft.
		vec2 q = vec2((local_p.x + 0.21 * local_p.y) * 170.0,
			(local_p.z + 0.55 * local_p.y) * 165.0);
		float fine = 1.0 - smoothstep(0.045, 0.25, length(fwidth(q)));
		float weave = sin(q.x * 6.28318) * sin(q.y * 6.28318);
		float dye_wash = tuft(q * 0.10);
		dye *= 0.88 + 0.19 * dye_wash + 0.09 * weave * fine;
		height = 0.00028 * weave * fine;
		rough = 0.89;
		spec = 0.17;
	} else if (kind < 0.87) {
		// The raised midrib and side veins follow the two cupped foot leaves.
		float t = clamp((local_p.z - 0.291) / 0.087, 0.0, 1.0);
		float width = max(0.003, 0.040 * pow(max(0.0001, sin(3.14159 * t)), 0.58));
		float u = (abs(local_p.x) - 0.071) / width;
		float branch = (t - 0.115 * abs(u)) * 5.3;
		float aa = clamp(fwidth(branch), 0.035, 0.24);
		float vein = 1.0 - smoothstep(0.02, 0.02 + aa, abs(fract(branch) - 0.5));
		float mask = (1.0 - smoothstep(0.82, 1.03, abs(u))) * smoothstep(0.08, 0.22, t)
			* (1.0 - smoothstep(0.80, 0.97, t));
		dye *= 0.88 + 0.18 * tuft(local_p.xz * 105.0);
		dye = mix(dye, dye * vec3(1.15, 1.10, 0.87), vein * mask * 0.40);
		if (!FRONT_FACING) { dye *= vec3(0.88, 0.95, 0.84); }
		height = 0.00030 * vein * mask;
		rough = 0.52;
		spec = 0.28;
	} else {
		// Pith pegs and cream stitches stay matte in the warm light.
		dye *= 0.88 + 0.16 * tuft(local_p.xz * 146.0 + local_p.y * vec2(43.0, 72.0));
		rough = 0.81;
	}
	if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
	ALBEDO = underwood(dye, sun);
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.69) * (kind > 0.70 && kind < 0.87 ? 0.11 : 0.025);
	EMISSION = dye * (0.009 + 0.020 * edge);
}
