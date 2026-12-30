shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley;

uniform vec4 pigment : source_color = vec4(0.80, 0.32, 0.27, 0.48);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.15, 1.0, length(p));
	ALBEDO = pigment.rgb;
	ALPHA = pigment.a * edge * edge;
	ROUGHNESS = 0.9;
	SPECULAR = 0.10;
}
