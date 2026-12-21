shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float cover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float drift_time = 0.0;
uniform vec3 lilac_shadow = vec3(0.72, 0.63, 0.77);
uniform vec3 blush_shadow = vec3(0.91, 0.69, 0.74);
uniform vec3 warm_cream = vec3(1.0, 0.965, 0.86);
uniform vec3 halo_shadow = vec3(0.83, 0.72, 0.84);
uniform vec3 halo_light = vec3(1.0, 0.84, 0.77);



float hash21(vec2 point) {
	ivec2 cell = ivec2(floor(point));
	uint seed = (uint(cell.x) * 2246822519u) ^ (uint(cell.y) * 3266489917u) ^ 374761393u;
	seed = seed ^ (seed >> 16u);
	seed = seed * 2246822519u;
	seed = seed ^ (seed >> 13u);
	seed = seed * 3266489917u;
	seed = seed ^ (seed >> 16u);
	return float(seed >> 8u) * (1.0 / 16777215.0);
}


float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	float lower = mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x);
	float upper = mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x);
	return mix(lower, upper, local.y);
}


float cloud_noise(vec2 point) {
	float value = 0.0;
	float amplitude = 0.5;
	mat2 turn = mat2(vec2(1.6, -1.2), vec2(1.2, 1.6));
	for (int octave = 0; octave < 3; octave++) {
		value += value_noise(point) * amplitude;
		point = turn * point;
		amplitude *= 0.5;
	}
	return value;
}


float cloud_front(vec2 uv, float progress, float side, float seed, float reach, float drift) {
	float front = mix(-0.25, reach, clamp(progress, 0.0, 1.0));
	if (side > 0.0) {
		front = 1.0 - front;
	}
	vec2 flow = vec2(uv.y * (3.0 + seed * 0.12) + seed, uv.x * 0.9 + drift * 0.045 + seed * 0.19);
	float broad_billow = value_noise(flow) - 0.5;
	float scallop = sin((uv.y * 1.25 + seed * 0.11) * 6.28318 + drift * 0.075 + broad_billow * 4.3) * 0.041;
	float lobe = sin((uv.y * 3.15 + seed * 0.07) * 6.28318 - drift * 0.035 + broad_billow * 5.1) * 0.017;
	float asymmetric_shift = broad_billow * 0.14 + scallop + lobe;
	float distance_to_front = side < 0.0 ? front + asymmetric_shift - uv.x : uv.x - front + asymmetric_shift;
	return smoothstep(-0.027, 0.027, distance_to_front);
}


float bilateral_front(vec2 uv, float progress, float seed, float reach, float drift) {
	float left = cloud_front(uv, progress, -1.0, seed, reach, drift);
	float right = cloud_front(uv, clamp(progress * 1.035 + 0.012, 0.0, 1.0), 1.0, seed + 3.7, reach + 0.015, drift * 1.12);
	return max(left, right);
}


void fragment() {
	vec2 uv = UV;
	float drift = drift_time;
	float back_layer = bilateral_front(uv, cover_amount * 0.76, 1.3, 0.61, drift * 0.68);
	float middle_layer = bilateral_front(uv, cover_amount * 0.89 + 0.015, 4.8, 0.65, drift * 0.86);
	float foreground_layer = bilateral_front(uv, cover_amount, 9.1, 0.665, drift);
	float density = max(foreground_layer, max(middle_layer * 0.88, back_layer * 0.67));
	float airy_edge = bilateral_front(uv, cover_amount, 12.7, 0.72, drift * 1.18);
	float alpha = max(density, airy_edge * 0.15);

	vec2 color_flow = uv * vec2(3.1, 4.4) + vec2(-drift * 0.012, drift * 0.009);
	float broad_color = cloud_noise(color_flow);
	float mid_color = cloud_noise(color_flow * 1.85 + vec2(8.6, -3.2));
	float highlight_noise = cloud_noise(color_flow * 3.15 + vec2(-5.7, 11.4));
	float shade = clamp(broad_color * 0.68 + mid_color * 0.32, 0.0, 1.0);
	vec3 cloud_tint = mix(lilac_shadow, blush_shadow, smoothstep(0.24, 0.71, shade));
	float sunlight = smoothstep(0.39, 0.79, mid_color * 0.58 + highlight_noise * 0.42);
	cloud_tint = mix(cloud_tint, warm_cream, sunlight * 0.84);
	float edge_light = smoothstep(0.17, 0.92, highlight_noise) * 0.07;
	cloud_tint += vec3(1.0, 0.73, 0.58) * edge_light;
	vec3 halo_tint = mix(halo_shadow, halo_light, sunlight * 0.62);
	vec3 final_color = mix(halo_tint, cloud_tint, density);
	COLOR = vec4(final_color, alpha);
}
