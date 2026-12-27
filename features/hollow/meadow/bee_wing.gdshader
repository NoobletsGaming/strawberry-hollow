shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

void fragment() {
	// Warm veins run from the shoulder to a cool, translucent scallop.
	float span = UV.x;
	float v = UV.y;
	float rim = max(abs(v), max(1.0 - 14.0 * span, 1.0 - 11.0 * (1.0 - span)));
	float edge = smoothstep(0.86, 1.0, rim);
	float shaft = abs(v - 0.27 * sin(span * 3.14));
	float branch = span * 3.7 - 1.04 * abs(v - 0.16) + 0.16 * v * v;
	float width = max(0.027, fwidth(branch));
	float vein = 1.0 - smoothstep(0.017, 0.017 + width, abs(fract(branch) - 0.5));
	vein *= smoothstep(0.18, 0.36, shaft) * (1.0 - smoothstep(0.75, 1.0, rim));
	vein = max(vein, 1.0 - smoothstep(0.025, 0.053 + fwidth(shaft), shaft));
	float glint = max(edge, 0.75 * vein);
	vec3 glass = mix(vec3(0.48,0.89,0.96),vec3(0.88,0.51,0.79),0.5+0.5*sin(4.5*span+v));
	ALBEDO = mix(glass, vec3(1.0,0.87,0.49),glint);
	ALPHA = 0.39 + 0.46 * glint;
}
