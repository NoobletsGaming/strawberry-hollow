// Sparse, wind-driven sun glints for the water surface.
// `world_view` points from the shaded point toward the camera; both input
// directions and `world_normal` are in world space.
uniform vec3 water_sun_direction = vec3(0.0);
uniform float sun_sparkle_strength : hint_range(0.0, 1.0) = 0.0;

const vec2 WATER_SUN_SPARKLE_WIND = vec2(0.78, 0.625);

float water_sun_sparkles(
	vec2 world_xz,
	vec3 world_normal,
	vec3 world_view,
	float view_distance,
	float time_seconds
) {
	float strength = clamp(sun_sparkle_strength, 0.0, 1.0);
	float sun_length_squared = dot(water_sun_direction, water_sun_direction);
	float view_length_squared = dot(world_view, world_view);
	float normal_length_squared = dot(world_normal, world_normal);
	if (strength <= 0.001 || sun_length_squared <= 0.000001 ||
		view_length_squared <= 0.000001 || normal_length_squared <= 0.000001) {
		return 0.0;
	}

	vec3 sun_direction = water_sun_direction * inversesqrt(sun_length_squared);
	vec3 view_direction = world_view * inversesqrt(view_length_squared);
	vec3 half_sum = sun_direction + view_direction;
	float half_length_squared = dot(half_sum, half_sum);
	if (half_length_squared <= 0.000001) {
		return 0.0;
	}
	vec3 half_direction = half_sum * inversesqrt(half_length_squared);
	vec3 base_normal = world_normal * inversesqrt(normal_length_squared);

	// Advect two small ripples with a steady wind vector. Their animated slopes
	// perturb the supplied water normal so glints respond to both wave sources.
	vec2 advected_xz = world_xz - WATER_SUN_SPARKLE_WIND * (time_seconds * 0.16);
	float ripple_a = dot(advected_xz, vec2(4.3, 1.9));
	float ripple_b = dot(advected_xz, vec2(-2.4, 4.7)) + 1.17;
	vec2 ripple_slope = vec2(
		cos(ripple_a) * 0.035 + cos(ripple_b) * -0.021,
		sin(ripple_a) * 0.019 + cos(ripple_b) * 0.031
	);
	vec3 rippled_normal = normalize(base_normal + vec3(ripple_slope.x, 0.0, ripple_slope.y));
	float reflection_alignment = max(dot(rippled_normal, half_direction), 0.0);
	float directional_glint = smoothstep(0.945, 0.993, reflection_alignment);

	// A sparse world-space lattice gives each glint a rounded, feathered edge.
	// The same wind advection moves the lattice, preventing stationary sparkle.
	vec2 lattice = advected_xz * 2.7;
	vec2 cell = floor(lattice);
	vec2 local_position = fract(lattice) - 0.5;
	float cell_seed = water_hash21(cell + vec2(17.17, 31.73));
	float glint_seed = water_hash21(cell + vec2(43.1, 8.7));
	float glint_density = step(0.965, cell_seed);
	vec2 glint_center = vec2(
		water_hash21(cell + vec2(5.2, 19.3)),
		water_hash21(cell + vec2(29.8, 3.4))
	) * 0.52 - 0.26;
	float glint_radius = mix(0.065, 0.135, glint_seed);
	float edge_distance = length(local_position - glint_center);
	float softened_glint = 1.0 - smoothstep(glint_radius * 0.42, glint_radius * 1.42, edge_distance);

	float twinkle_phase = time_seconds * (1.35 + glint_seed * 1.2) + cell_seed * 6.2831853;
	float twinkle = 0.24 + 0.76 * pow(0.5 + 0.5 * sin(twinkle_phase), 5.0);
	float distance_fade = 1.0 - smoothstep(16.0, 52.0, max(view_distance, 0.0));
	return clamp(
		strength * glint_density * softened_glint * directional_glint * twinkle * distance_fade,
		0.0,
		1.0
	);
}
