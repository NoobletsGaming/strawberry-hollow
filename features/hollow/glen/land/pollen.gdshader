shader_type spatial;
render_mode unshaded;

// Let motes drift into the distance instead of filling a close-up with gold.
void vertex() {
	float eye_depth = -MODELVIEW_MATRIX[3].z;
	VERTEX *= smoothstep(1.60, 3.40, eye_depth);
}

void fragment() {
	float side = max(dot(normalize(NORMAL), normalize(VIEW)), 0.);
	ALBEDO = mix(vec3(.80,.48,.16),vec3(1.,.82,.43),side);
}
