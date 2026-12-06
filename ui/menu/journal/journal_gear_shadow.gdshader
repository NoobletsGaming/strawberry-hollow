shader_type spatial;
render_mode shadow_to_opacity, specular_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(0.23, 0.16, 0.13);
	ALPHA = 0.22;
}
