shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform float phase = 0.0;
uniform float opacity = 1.0;
uniform vec4 tint : source_color = vec4(0.65, 0.85, 0.72, 1.0);

void fragment() {
	float edge = sin(3.14159265 * clamp(UV.y, 0.0, 1.0));
	float glint = 0.73 + 0.27 * sin(UV.x * 21.0 - phase * 1.8);
	ALBEDO = tint.rgb * (0.87 + 0.13 * glint);
	ALPHA = COLOR.a * edge * glint * opacity;
}
