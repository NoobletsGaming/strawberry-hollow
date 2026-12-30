// The same shoreline is used by puddle.gd for footstep detection.
float puddle_distance(vec2 p) {
	vec2 e = p / vec2(0.95, 0.61);
	float a = length(e) > 0.0001 ? atan(e.y, e.x) : 0.0;
	float pool = (length(e) - 1.0 - 0.045 * sin(5.0 * a + 0.4) - 0.030 * cos(9.0 * a)) * 0.61;
	float z = clamp(p.y, -1.50, 0.72);
	float x = 0.20 * sin(z * 2.6) + 0.11 * sin(z * 4.7 + 0.5) + 0.34 * z;
	float width = (0.14 + 0.025 * cos(z * 3.0)) * mix(1.0, 0.36, smoothstep(0.56, 1.50, abs(z)));
	float channel = length(vec2(p.x - x, p.y - z)) - width;
	return min(pool, channel);
}

float puddle_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float puddle_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(puddle_hash(i), puddle_hash(i + vec2(1.0, 0.0)), f.x),
		mix(puddle_hash(i + vec2(0.0, 1.0)), puddle_hash(i + vec2(1.0)), f.x), f.y);
}
