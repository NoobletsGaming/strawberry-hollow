shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// A soft falloff behind the performers and late sunlight beneath the clover.
// Reading the opaque pass keeps the transparent silk and droplets crisp.
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_z : hint_depth_texture, repeat_disable, filter_nearest;
uniform float sharp_to = 2.8;
uniform float amount : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float raw = textureLod(scene_z, SCREEN_UV, 0.0).r;
	vec4 pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float dist = -pos.z / max(pos.w, 0.00001);
	float behind = smoothstep(sharp_to + 0.24, sharp_to + 3.55, dist);
	float far_blur = smoothstep(sharp_to + 0.32, sharp_to + 5.6, dist);
	vec3 clean = textureLod(scene_tex, SCREEN_UV, 0.0).rgb;
	// A cold mobile viewport can have only one level. Six pairs around the
	// centre make a small defocus disc without borrowing a missing mip.
	vec3 soft = clean;
	if (behind > 0.001) {
		vec2 radius = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * mix(0.0024, 0.0063, far_blur);
		vec2 dir = vec2(1.0, 0.0);
		mat2 step_angle = mat2(vec2(-0.737369, 0.675490), vec2(-0.675490, -0.737369));
		for (int i = 0; i < 6; i++) {
			vec2 delta = radius * dir * sqrt((float(i) + 0.5) / 6.0);
			soft += textureLod(scene_tex, SCREEN_UV + delta, 0.0).rgb;
			soft += textureLod(scene_tex, SCREEN_UV - delta, 0.0).rgb;
			dir = step_angle * dir;
		}
		soft *= (1.0 / 13.0);
	}
	vec3 garden = mix(clean, soft, 0.86 * behind);
	float centre = 1.0 - smoothstep(0.1, 0.85, distance(SCREEN_UV, vec2(0.47, 0.44)));
	float skylight = smoothstep(0.35, 1.0, 1.0 - SCREEN_UV.y);
	float shaft = 1.0 - smoothstep(0.0, 0.32, abs(SCREEN_UV.x + SCREEN_UV.y * 0.45 - 0.61));
	vec3 leaf_shadow = garden * vec3(0.62, 0.69, 0.68) + vec3(0.009, 0.016, 0.018);
	leaf_shadow += vec3(0.085, 0.057, 0.014) * skylight * shaft;
	vec3 near_light = max(vec3(0.0), clean - vec3(0.009, 0.009, 0.005)) * vec3(1.12, 1.065, 1.04);
	vec3 result = mix(near_light, leaf_shadow, behind);
	result *= mix(vec3(0.70, 0.69, 0.78), vec3(1.0), centre);
	ALBEDO = mix(clean, result, amount);
	ALPHA = 1.0;
}
