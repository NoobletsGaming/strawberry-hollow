shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D fabric : source_color, filter_linear, repeat_disable;
uniform float ribbon_aspect;
uniform float curve_height;
uniform float progress : hint_range(0.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0);

const vec3 PALE_EDGE = vec3(206.0, 170.0, 147.0) / 255.0;
const vec3 PALE_CLOTH = vec3(249.0, 231.0, 222.0) / 255.0;
const vec3 RED_EDGE = vec3(139.0, 35.0, 64.0) / 255.0;
const vec3 RED_CLOTH = vec3(198.0, 60.0, 98.0) / 255.0;

float ribbon_distance(vec2 point, float end) {
	float center_x = clamp(point.x, 0.0, end * ribbon_aspect);
	float center_y = -sin(center_x / ribbon_aspect * TAU) * curve_height;
	return length(point - vec2(center_x, center_y));
}

float coverage(float distance_to_center, float radius, float pixel_width) {
	return 1.0 - smoothstep(radius - pixel_width * 0.5, radius + pixel_width * 0.5, distance_to_center);
}

vec3 ribbon_color(vec3 edge, vec3 cloth, vec4 grain, float body_coverage, float edge_coverage) {
	float body = min(body_coverage / max(edge_coverage, 0.0001), 1.0);
	return mix(edge, cloth * grain.rgb, grain.a * body);
}

void fragment() {
	// The drawing surface extends one ribbon height beyond the centerline bounds.
	vec2 point = UV * vec2(ribbon_aspect + 2.0, 3.0) - vec2(1.0);
	vec4 grain = texture(fabric, vec2(0.22 + point.x / ribbon_aspect * 0.56, 0.52 + point.y * 0.115));
	float track_distance = ribbon_distance(point, 1.0);
	float fill_distance = ribbon_distance(point, progress);
	float track_pixel = max(fwidth(track_distance), 0.0001);
	float fill_pixel = max(fwidth(fill_distance), 0.0001);
	float track = coverage(track_distance, 0.5, track_pixel);
	float fill = progress > 0.0 ? coverage(fill_distance, 0.5, fill_pixel) : 0.0;
	vec3 pale = ribbon_color(PALE_EDGE, PALE_CLOTH, grain, coverage(track_distance, 0.44, track_pixel), track);
	vec3 red = ribbon_color(RED_EDGE, RED_CLOTH, grain, coverage(fill_distance, 0.44, fill_pixel), fill);
	// Composite overlapping sections before applying the card fade.
	float fill_mix = min(fill / max(track, 0.0001), 1.0);
	COLOR = vec4(mix(pale, red, fill_mix), track * opacity);
}
