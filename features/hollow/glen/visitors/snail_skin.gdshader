shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform bool foot = false;
varying vec3 p;
void vertex() { p = VERTEX; }

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// The face is a unit sphere; the foot is modelled in the snail's space.
	float height = foot ? clamp(p.y / 0.32, 0.0, 1.0) : clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 base = mix(vec3(0.42, 0.19, 0.075), vec3(0.78, 0.44, 0.19), smoothstep(0.0, 0.64, height));
	base = mix(base, vec3(0.88, 0.60, 0.32), smoothstep(0.54, 1.0, height) * 0.65);
	if (!foot) {
		float cheek = 1.0 - smoothstep(0.10, 0.43, length(vec2(abs(p.x) - 0.66, p.y + 0.17)));
		cheek *= smoothstep(0.18, 0.68, p.z);
		base = mix(base, vec3(0.72, 0.29, 0.15), cheek * 0.52);
	}
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = base;
	ROUGHNESS = 0.48;
	SPECULAR = 0.28;
	RIM = 0.13;
	RIM_TINT = 0.35;
	EMISSION = vec3(0.035, 0.017, 0.005) * edge;
}
