shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://features/hollow/glen/land/puddle_field.gdshaderinc"

uniform float flow = 1.0;
varying vec2 uv;

void vertex() {
	uv = UV;
}

void fragment() {
	float side = abs(uv.x * 2.0 - 1.0);
	float rim = 1.0 - smoothstep(0.60, 1.0, side);
	float n = puddle_noise(vec2(uv.x * 5.0, uv.y * 31.0 - TIME * 2.5));
	float line = pow(clamp(0.5 + 0.5 * sin(uv.x * 28.0 + 2.1 * n), 0.0, 1.0), 12.0);
	float glint = smoothstep(0.68, 0.93, n) * line;
	ALBEDO = mix(vec3(0.025, 0.12, 0.085), vec3(0.15, 0.30, 0.20), n * 0.68);
	ALBEDO += vec3(0.46, 0.55, 0.30) * glint;
	ALPHA = rim * flow * (0.58 + 0.20 * glint);
}
