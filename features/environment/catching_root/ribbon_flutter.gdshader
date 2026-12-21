shader_type spatial;
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white;
uniform bool has_texture = false;
uniform bool use_vertex_color = false;
uniform float roughness = 0.9;
uniform float metallic = 0.0;

// UV.x runs from the sewn attachment to the free edge of each tail.
void vertex() {
	float free_edge = smoothstep(0.2, 1.0, UV.x);
	float ripple = sin(TIME * 2.0 + UV.x * 2.0);
	VERTEX += NORMAL * ripple * free_edge * 0.0015;
}

void fragment() {
	vec4 color = base_color;
	if (has_texture) {
		color *= texture(base_texture, UV);
	}
	if (use_vertex_color) {
		color *= COLOR;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
