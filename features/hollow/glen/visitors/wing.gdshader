shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 light_panel : source_color = vec4(1.0, 0.63, 0.12, 1.0);
uniform vec4 deep_panel : source_color = vec4(0.78, 0.26, 0.035, 1.0);
uniform vec4 binding : source_color = vec4(0.25, 0.105, 0.063, 1.0);

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float side_edge = abs(v * 2.0 - 1.0);
	float edge = max(smoothstep(0.85, 0.885, u),
		smoothstep(0.965, 1.0, side_edge) * smoothstep(0.1, 0.35, u));
	float grain_visibility = 1.0 - smoothstep(0.25, 1.1, max(fwidth(u) * 520.0, fwidth(v) * 450.0));
	float weave = sin(u * 1640.0) * sin(v * 1410.0) * grain_visibility;
	// The silk swells between the four veins and dips gently at each join.
	float spread = smoothstep(0.05, 0.86, u);
	float d = min(min(abs(v - mix(0.5, 0.13, spread)), abs(v - mix(0.5, 0.37, spread))),
		min(abs(v - mix(0.5, 0.63, spread)), abs(v - mix(0.5, 0.87, spread))));
	float panel_curve = smoothstep(0.0, 0.075, d) * smoothstep(0.13, 0.45, u);
	float warmth = clamp(0.78 - 0.48 * u + 0.16 * sin(v * 16.0 + u * 5.0), 0.0, 1.0);
	vec3 panel = mix(deep_panel.rgb, light_panel.rgb, warmth) *
		(0.87 + 0.17 * panel_curve) * (1.0 + 0.12 * weave);
	ALBEDO = mix(panel, binding.rgb * (0.93 + 0.07 * weave), edge);
	ROUGHNESS = mix(0.65, 0.76, edge);
	SPECULAR = 0.27;
	EMISSION = panel * (1.0 - edge) * 0.035;
}
