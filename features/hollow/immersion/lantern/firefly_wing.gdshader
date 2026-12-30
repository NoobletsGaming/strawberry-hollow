shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;

// X is the amount of unfolding, Y is the wingbeat angle.
instance uniform vec2 flutter = vec2(0.0);
varying float glimmer;

void vertex() {
	float tip = clamp(VERTEX.z / 0.158, 0.0, 1.0);
	float flex = flutter.x * tip * tip;
	VERTEX.y += 0.0018 * flex * sin(flutter.y - 2.1 * tip);
	glimmer = 0.5 + 0.5 * sin(flutter.y - 1.8 * tip);
}

void fragment() {
	vec3 pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	ALBEDO = pigment * (0.985 + 0.03 * glimmer);
	EMISSION = pigment*vec3(0.15,0.21,0.27);
	ALPHA = COLOR.a * smoothstep(0.0, 0.12, flutter.x);
	ROUGHNESS = 0.40;
	SPECULAR = 0.34;
}
