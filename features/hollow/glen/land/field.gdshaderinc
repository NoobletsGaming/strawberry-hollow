// Shared, world-scale grain for the glen's soil, bark and foliage.
float grain_hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float grain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain_hash(i), grain_hash(i + vec2(1, 0)), f.x),
		mix(grain_hash(i + vec2(0, 1)), grain_hash(i + vec2(1, 1)), f.x), f.y);
}

float canopy_light(vec3 p) {
	vec2 q = (p.xz + vec2(0.49, -0.65) * p.y) * 5.0;
	float broad = grain_noise(q * 0.047 + vec2(0.027, 0.018) * TIME);
	float small = grain_noise(q * 0.148 + 0.052 * sin(TIME * 0.86 + q * 0.15));
	float flecks = grain_noise(q * 0.48 + vec2(0.039, -0.022) * TIME);
	return smoothstep(0.32, 0.61, 0.54 * broad + 0.30 * small + 0.16 * flecks);
}

vec3 in_canopy(vec3 c, vec3 p) {
	return c * mix(vec3(0.39, 0.56, 0.78), vec3(1.16, 1.04, 0.89), canopy_light(p));
}
