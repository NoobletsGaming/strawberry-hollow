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
	// Sun picks out the crossing threads in the loose cotton. Fade the
	// texture before it can flicker on the far side of the bank.
	vec2 weave = vec2(81.,34.)*UV;
	float close = 1.-smoothstep(.23,.83,length(fwidth(weave)));
	float warp = sin(TAU*weave.y+.13*cos(weave.x*TAU));
	float thread = sin(TAU*weave.x+.14*warp);
	float ridge = 1.-smoothstep(.008,.039,abs(abs(UV.y-.5)-.451));
	vec3 rose = mix(color.rgb,vec3(.934,.222,.227),.334);
	rose *= 1.+close*(.047*warp+.061*thread);
	ALBEDO = rose;
	BACKLIGHT = rose*.69;
	EMISSION = rose*.176+vec3(.132,.054,.025)*ridge;
	RIM = .268;
	RIM_TINT = .65;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
