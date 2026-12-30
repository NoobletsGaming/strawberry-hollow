shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The caller supplies a continuous warmth. The lantern itself never flashes.
instance uniform float warmth = 0.7;
varying float tip_light;

void vertex() {
	tip_light = smoothstep(0.070, 0.130, VERTEX.z);
}

void fragment() {
	vec3 pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	float core = mix(0.72, 1.0, tip_light);
	ALBEDO = pigment * 0.35;
	EMISSION = pigment * mix(0.68, 2.30, clamp(warmth, 0.0, 1.0)) * core * smoothstep(0.0, 0.16, warmth);
	ROUGHNESS = 0.62;
	SPECULAR = 0.20;
}
