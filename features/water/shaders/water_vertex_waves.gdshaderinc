uniform float vertex_wave_amplitude : hint_range(0.0, 0.08) = 0.0;

// The render mesh stores shoreline and join attenuation in vertex color.
float water_wave_mask(vec2 world_xz, float shoreline_mask) {
	float mask = shoreline_mask;
	for (int i = 0; i < 6; i++) {
		if (i >= obstacle_foam_marker_count) {
			break;
		}
		vec4 marker = obstacle_foam_markers[i];
		float from_rock = distance(world_xz, marker.xy);
		mask = min(mask, smoothstep(marker.z + 0.02, marker.z + 0.68, from_rock));
	}
	return mask;
}

// X is world Y displacement. YZ are its derivatives along world X and Z.
vec3 water_vertex_wave(vec2 world_xz, float time, float amplitude) {
	const vec2 primary = vec2(1.88, 0.63);
	const vec2 secondary = vec2(-0.83, 2.26);
	float a = dot(world_xz, primary) - time * 2.10;
	float b = dot(world_xz, secondary) - time * 1.65;
	float height = sin(a) * 0.65 + sin(b) * 0.35;
	vec2 slope = cos(a) * 0.65 * primary + cos(b) * 0.35 * secondary;
	return vec3(height, slope) * amplitude;
}
