shader_type spatial;
render_mode unshaded, cull_disabled;

// Per-view time, so pausing the caller also pauses the soft pulse.
uniform float clock = 0.0;
uniform vec4 line_tint : source_color = vec4(1.0);

void vertex() {
	float pulse = sin(clock * 2.5 + INSTANCE_CUSTOM.x * 6.2831853);
	COLOR.rgb *= 0.94 + 0.06 * pulse;
	// Only the down flexes. The point of the husk remains on its contact mark.
	VERTEX.x += max(0.0, VERTEX.y - 0.060) * 0.035 * pulse;
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(1.0), line_tint.rgb * 1.32, 0.23);
}
