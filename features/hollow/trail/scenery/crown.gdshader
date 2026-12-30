shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Soft light passing through the thin blades and petals. The woody shoots
// retain their deeper colour, and the leaf veins are painted into the mesh.
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float leaf = smoothstep(-0.012, 0.052, COLOR.g - COLOR.r);
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float across = abs(UV.x - 0.5);
	float pixel = max(fwidth(UV.x), fwidth(UV.y));
	float detail = 1.0 - smoothstep(0.025, 0.16, pixel);
	float rib = (1.0 - smoothstep(0.012, 0.026 + pixel, across)) * detail;
	float phase = fract(UV.y * 5.1 - across * 2.3 + 0.07 * sin(across * 8.0));
	float vein = (1.0 - smoothstep(0.015, 0.037 + pixel * 2.0, abs(phase - 0.5)))
		* smoothstep(0.035, 0.12, across) * (1.0 - smoothstep(0.34, 0.5, across)) * detail;
	vec3 pigment = COLOR.rgb * (1.0 + leaf * (0.13 * rib + 0.065 * vein));
	ALBEDO = pigment;
	EMISSION = COLOR.rgb * mix(vec3(0.012, 0.013, 0.008), vec3(0.065, 0.080, 0.031), leaf)
		* (0.72 + 0.42 * edge);
	BACKLIGHT = pigment * vec3(0.30, 0.34, 0.095) * leaf;
	ROUGHNESS = 0.86;
	SPECULAR = 0.16;
}
