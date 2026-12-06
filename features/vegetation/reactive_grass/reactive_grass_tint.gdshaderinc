varying flat vec3 reactive_grass_tint;

float reactive_grass_hash(vec2 position) {
	vec3 folded = fract(vec3(position.xyx) * vec3(0.1031, 0.0973, 0.1099));
	folded += dot(folded, folded.yzx + 31.32);
	return fract((folded.x + folded.z) * folded.y);
}

vec3 reactive_grass_tint_at(vec2 root_xz) {
	vec2 sample_position = root_xz * 0.6;
	vec2 cell = floor(sample_position);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(sample_position));
	float south = mix(reactive_grass_hash(cell), reactive_grass_hash(cell + vec2(1.0, 0.0)), weight.x);
	float north = mix(reactive_grass_hash(cell + vec2(0.0, 1.0)),
		reactive_grass_hash(cell + vec2(1.0, 1.0)), weight.x);
	float bank_tone = smoothstep(0.2, 0.8, mix(south, north, weight.y));
	float clump_tone = mix(0.96, 1.04, reactive_grass_hash(root_xz * 37.9));
	vec3 green = vec3(0.91, 1.0, 1.06);
	vec3 olive = vec3(1.14, 0.91, 0.77);
	return mix(green, olive, bank_tone) * clump_tone;
}
