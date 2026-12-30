shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;

// UV2.x marks the very faint swept fan. UV2.y marks the narrow veins.
// There is no time-based shimmer. Colour changes gently with the view.
instance uniform float flight = 0.0;

void fragment() {
	vec3 pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.0);
	float fan = step(0.5, UV2.x);
	float vein = step(0.5, UV2.y);
	ALBEDO = mix(pigment, pigment * vec3(0.88, 1.02, 1.06), 0.30 * rim * (1.0 - vein));
	ALPHA = COLOR.a * mix(1.0, clamp(flight, 0.0, 1.0), fan) * (1.0 + 0.12 * rim * (1.0 - vein));
	ROUGHNESS = 0.49;
	SPECULAR = 0.26;
}
