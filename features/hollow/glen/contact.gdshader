shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 resin : source_color = vec4(0.12,0.066,0.018,0.45);
uniform float density = 1.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = dot(uv, uv);
	float edge = max(0.0,1.0-r);
	ALBEDO = resin.rgb;
	ALPHA = resin.a * edge * edge * density;
}
