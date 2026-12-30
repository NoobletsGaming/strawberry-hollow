shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Circumferential fibres travel along each bent length of hazel.
void fragment() {
	if (UV.y < -0.5) {
		vec2 q = vec2(UV.x, -UV.y - 1.0) - vec2(0.43, 0.57);
		float a = atan(q.y, q.x);
		float ring = length(q * vec2(0.91, 1.0)) * 12.0 + 0.19 * sin(a * 3.0) + 0.10 * sin(a * 5.0);
		float line = 0.5 + 0.5 * cos(6.28318 * ring);
		float fine = 1.0 - smoothstep(0.15, 0.65, fwidth(ring));
		ALBEDO = COLOR.rgb * (1.0 - 0.19 * line * fine);
		ROUGHNESS = 0.90;
		SPECULAR = 0.10;
	} else {
		float line = UV.x * 13.0 + 0.33 * sin(UV.y * 9.0 + UV.x * 6.28);
		float grain = 0.5 + 0.5 * cos(6.28318 * line);
		float fine = 1.0 - smoothstep(0.08, 0.40, fwidth(line));
		float broad = 0.5 + 0.5 * sin(UV.x * 25.13 + sin(UV.y * 4.1));
		ALBEDO = COLOR.rgb * (0.92 + 0.12 * broad - 0.13 * grain * fine);
		ROUGHNESS = 0.87;
		SPECULAR = 0.12;
	}
}
