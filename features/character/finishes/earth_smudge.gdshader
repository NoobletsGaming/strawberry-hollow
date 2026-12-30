shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// CUSTOM0 stores the original position in the character's skeleton space.
// Skinning moves the actual surface while these coordinates stay on it.
uniform int surface_kind = 1;
uniform float enabled = 1.0;
uniform vec4 damp_earth : source_color = vec4(0.34, 0.22, 0.12, 1.0);
uniform vec4 dry_clay : source_color = vec4(0.60, 0.43, 0.26, 1.0);
varying vec3 rest_point;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float spot(vec3 p, vec3 center, vec3 radius) {
	return 1.0 - smoothstep(0.18, 1.0, length((p - center) / radius));
}

void vertex() {
	rest_point = CUSTOM0.xyz;
}

void fragment() {
	vec3 p = rest_point;
	// An oblique projection supplies continuous variation across the surface.
	vec2 q = vec2(p.x + 0.73 * p.z, p.y + 0.41 * p.z);
	float cloud = noise21(q * 43.0 + vec2(7.3, 2.1));
	float drift = noise21(q * 37.0 + vec2(19.2, 41.6));
	float grit = noise21(q * 190.0 + vec2(3.4, 8.1));
	float fleck = noise21(q * 410.0 + vec2(28.1, 12.9));
	// Warp the edges by several millimetres so each contact has an uneven lip.
	vec3 s = p + vec3(cloud - 0.5, drift - 0.5, cloud + drift - 1.0) * 0.014;
	float m = 0.0;
	if (surface_kind == 1) {
		m = max(0.79 * spot(s, vec3(0.110, 0.275, 0.048), vec3(0.075, 0.065, 0.060)),
			0.43 * spot(s, vec3(-0.110, 0.292, -0.065), vec3(0.064, 0.060, 0.050)));
		m = max(m, 0.38 * spot(s, vec3(0.073, 0.259, 0.079), vec3(0.045, 0.038, 0.037)));
	} else if (surface_kind == 2) {
		m = max(0.62 * spot(s, vec3(0.092, 0.225, 0.042), vec3(0.072, 0.065, 0.060)),
			0.33 * spot(s, vec3(-0.092, 0.230, 0.036), vec3(0.065, 0.056, 0.053)));
		m = max(m, 0.25 * spot(s, vec3(0.105, 0.182, 0.052), vec3(0.042, 0.046, 0.044)));
	} else if (surface_kind == 3) {
		float side = p.x >= 0.0 ? 0.092 : -0.092;
		float rim = 1.0 - smoothstep(0.025, 0.090, s.y);
		float side_mark = spot(s, vec3(side + 0.055, 0.048, 0.064), vec3(0.090, 0.067, 0.125));
		float toe = spot(s, vec3(side - 0.025, 0.040, 0.139), vec3(0.110, 0.070, 0.080));
		m = 0.66 * rim * max(0.29, max(side_mark, toe));
	} else {
		// The bank brushes the outside of her left forearm. The small
		// trailing patch follows the sleeve rather than the arm's world pose.
		m = max(0.43 * spot(s, vec3(0.205, 0.435, 0.038), vec3(0.069, 0.070, 0.072)),
			0.23 * spot(s, vec3(0.218, 0.391, 0.055), vec3(0.051, 0.052, 0.057)));
	}
	// A thin dusty fringe surrounds the darker, damp core. Fine grain is
	// attenuated as it becomes subpixel so it stays quiet in motion.
	float footprint = max(length(dFdx(q)), length(dFdy(q)));
	float fine = 1.0 - smoothstep(0.0010, 0.0040, footprint);
	float medium = 1.0 - smoothstep(0.0030, 0.0120, footprint);
	float broken = mix(0.5, grit, medium);
	float grains = mix(0.5, fleck, fine);
	float alpha = enabled * m * mix(0.50, 1.06, cloud) * mix(0.72, 1.16, broken);
	alpha *= mix(0.91, 1.06, grains);
	if (alpha < 0.008) discard;
	ALBEDO = mix(damp_earth.rgb, dry_clay.rgb, clamp(0.22 + 0.62 * cloud + 0.16 * broken, 0.0, 1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
	ALPHA = clamp(alpha, 0.0, 0.78);
}
