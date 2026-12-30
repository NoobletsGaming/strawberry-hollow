shader_type spatial;
render_mode unshaded, cull_disabled;

void vertex() {
	// The banked fire moves at its tips while its base remains among the embers.
	float lift = clamp((VERTEX.y - 0.24) / 0.60, 0.0, 1.0);
	VERTEX.x += lift * lift * (0.018 * sin(TIME * 3.1 + VERTEX.y * 11.0)
		+ 0.009 * sin(TIME * 5.3 + VERTEX.x * 17.0));
}

void fragment() {
	ALBEDO = COLOR.rgb * (0.96 + 0.035 * sin(TIME * 4.3));
}
