shader_type spatial;
render_mode unshaded;

// A broad warm key and a soft chestnut shade keep the little limbs distinct
// from backlit leaves, even in the half-resolution landscape view.
uniform vec4 shade : source_color;
uniform vec4 honey : source_color;
void fragment() {
	vec3 n = normalize(NORMAL);
	float glow = smoothstep(-0.42, 0.95, dot(n, vec3(-0.45, 0.75, 0.49)));
	float edge = smoothstep(0.0, 0.44, dot(n, VIEW));
	ALBEDO = mix(shade.rgb, honey.rgb, glow * (0.3 + 0.70 * edge));
}
