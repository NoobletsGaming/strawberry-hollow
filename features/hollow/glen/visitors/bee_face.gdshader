shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 p;
void vertex() { p = VERTEX; }

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// The loom supplies separate colours for skin, cheeks, nose and smile.
	float crown = smoothstep(-0.045, 0.045, p.y);
	vec3 warm = COLOR.rgb * mix(vec3(0.76, 0.62, 0.46), vec3(0.89, 0.77, 0.56), crown);
	ALBEDO = warm;
	ROUGHNESS = 0.83;
	SPECULAR = 0.18;
	RIM = 0.10;
	RIM_TINT = 0.30;
}
