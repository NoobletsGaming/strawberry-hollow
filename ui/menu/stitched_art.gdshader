shader_type canvas_item;
render_mode unshaded;

uniform vec4 thread : source_color;
uniform vec4 region_uv;
uniform vec2 source_size;
// Matches the texture-backed profiles in stitched_border.gd.
uniform int profile;

float rounded_edge(vec2 point, vec2 center, vec2 half_size, float radius) {
	vec2 q = abs(point - center) - half_size + radius;
	return abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius);
}

void fragment() {
	vec2 point = (UV - region_uv.xy) / region_uv.zw;
	vec3 art = texture(TEXTURE, UV).rgb;
	float red_thread = smoothstep(0.22, 0.44, art.r - art.g) * smoothstep(0.45, 0.68, art.r);
	float pale_thread = smoothstep(0.76, 0.93, art.g) * smoothstep(0.59, 0.77, art.b);
	float mask;
	if (profile == 2 || profile == 3) {
		// The inner embroidery follows the scallops and the folded ribbon tails.
		// The darker red dashes can be re-inked without affecting the checked binding.
		vec2 p = point * source_size;
		float edge;
		if (profile == 2) {
			float wave = 3.5 * cos((point.x - 0.5) * 29.0);
			p.y = (p.y - source_size.y * 0.5) * (59.0 / (49.0 + wave)) + source_size.y * 0.5;
			edge = rounded_edge(p, source_size * 0.5, source_size * vec2(0.444, 0.429), 42.0);
		} else {
			float wave = 4.0 * sin(point.x * 6.283 - 0.4);
			float seam_y = point.y < 0.5 ? 13.0 + wave : source_size.y - 12.0 - wave;
			edge = abs(p.y - seam_y);
			float tail_x = 8.0 + 11.0 * (1.0 - abs(point.y - 0.5) * 2.0);
			edge = min(edge, abs(min(p.x, source_size.x - p.x) - tail_x));
		}
		mask = (1.0 - smoothstep(4.0, 9.0, edge)) * red_thread;
	} else if (profile == 6) {
		vec2 p = point * source_size;
		float edge = min(abs(p.y - 11.0), abs(p.y - (source_size.y - 16.0)));
		float tail_x = source_size.x - 21.0 + 15.0 * abs(point.y - 0.5) * 2.0;
		edge = min(edge, abs(p.x - tail_x));
		mask = (1.0 - smoothstep(4.0, 12.0, edge)) * pale_thread;
	} else {
		// Keep the colored and ivory threads inside the illustrated patch edge.
		vec2 proportions = vec2(source_size.x / source_size.y, 1.0);
		vec2 center = profile == 7 ? vec2(0.455, 0.43) : vec2(0.5, 0.47);
		vec2 half_size = profile == 7 ? vec2(0.426, 0.38) : vec2(0.474, 0.415);
		float edge = rounded_edge(point * proportions, center * proportions,
			half_size * proportions, 0.22);
		mask = (1.0 - smoothstep(0.045, 0.081, edge))
			* (profile == 5 ? pale_thread : red_thread);
	}
	COLOR = vec4(thread.rgb, COLOR.a * thread.a * mask);
}
