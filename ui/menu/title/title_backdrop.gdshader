shader_type canvas_item;

uniform vec4 fitted_art_rect = vec4(0.0, 0.16, 1.0, 0.68);
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform float gingham_cell_size = 36.0;

const vec3 CREAM = vec3(0.98, 0.91, 0.77);
const vec3 STRAWBERRY = vec3(0.91, 0.64, 0.68);
const vec3 THREAD_LIGHT = vec3(1.0, 0.96, 0.86);
const vec3 THREAD_SHADE = vec3(0.83, 0.53, 0.59);

void fragment() {
	float art_right = fitted_art_rect.x + fitted_art_rect.z;
	float art_bottom = fitted_art_rect.y + fitted_art_rect.w;
	bool inside_art = UV.x >= fitted_art_rect.x
			&& UV.x <= art_right
			&& UV.y >= fitted_art_rect.y
			&& UV.y <= art_bottom;
	if (inside_art) {
		COLOR = vec4(0.0);
	} else {
		vec2 pixel = UV * viewport_size;
		vec2 cell = floor(pixel / gingham_cell_size);
		float check = mod(cell.x + cell.y, 2.0);
		vec3 cloth = mix(CREAM, STRAWBERRY, check * 0.42);

		// Fine cross threads keep the pattern fabric-like without a texture fetch.
		vec2 thread_phase = fract(pixel / 9.0);
		float thread_x = step(0.965, thread_phase.x);
		float thread_y = step(0.965, thread_phase.y);
		cloth = mix(cloth, THREAD_LIGHT, max(thread_x, thread_y) * 0.045);
		cloth = mix(cloth, THREAD_SHADE, min(thread_x, thread_y) * 0.025);

		// A restrained dashed hem makes the edge of the illustration intentional.
		bool beside_art = UV.x >= fitted_art_rect.x && UV.x <= art_right;
		float top_distance = abs(UV.y - fitted_art_rect.y) * viewport_size.y;
		float bottom_distance = abs(UV.y - art_bottom) * viewport_size.y;
		float edge_distance = min(top_distance, bottom_distance);
		float dash = step(0.48, fract(pixel.x / 12.0));
		if (beside_art && edge_distance < 2.0 && dash > 0.5) {
			cloth = mix(cloth, vec3(0.73, 0.37, 0.46), 0.38);
		}
		COLOR = vec4(cloth, 1.0);
	}
}
