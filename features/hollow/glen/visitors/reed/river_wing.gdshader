shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 pearl : source_color = vec4(0.55, 0.82, 0.78, 1.0);
uniform vec4 amber : source_color = vec4(0.96, 0.75, 0.41, 1.0);

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float along = UV.x;
	float across = UV.y;
	float grazing = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float rim = 1.0 - smoothstep(0.0, 0.13, min(across, 1.0 - across));
	float wash = 0.20 + 0.25 * along + 0.18 * sin(along * 7.0 + across * 2.0);
	vec3 silk = mix(pearl.rgb, amber.rgb, clamp(wash + 0.24 * rim, 0.0, 1.0));
	float glint = pow(max(0.0, 1.0 - abs(across - 0.56 - 0.10 * sin(along * 6.0)) * 8.0), 2.0);
	ALBEDO = silk + vec3(0.08, 0.10, 0.08) * glint;
	ALPHA = clamp(0.23 + 0.16 * rim + 0.13 * grazing + 0.07 * glint, 0.0, 0.62);
	ROUGHNESS = 0.30;
	SPECULAR = 0.48;
}
