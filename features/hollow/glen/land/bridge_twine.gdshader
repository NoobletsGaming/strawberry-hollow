shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// The cord winds around the joined stems from one end to the other.
uniform float half_width = 0.49;
uniform float growth = 0.0;

vec3 coil(float t) {
	float a = t * 15.7079633;
	return vec3(mix(-0.16, 0.16, t), sin(a) * 0.14, cos(a) * half_width * 0.71);
}

void vertex() {
	float t = min(UV.y, growth);
	vec3 tangent = normalize(coil(min(1.0, t + 0.001)) - coil(max(0.0, t - 0.001)));
	vec3 side = normalize(cross(tangent, vec3(0.0, 1.0, 0.0)));
	vec3 up = normalize(cross(tangent, side));
	float angle = UV.x * 6.2831853;
	vec3 radial = side * cos(angle) + up * sin(angle);
	float tip = mix(0.4 + 0.6 * smoothstep(0.0, 0.025, abs(t - growth)),
		1.0, smoothstep(0.96, 1.0, growth));
	VERTEX = coil(t) + radial * 0.012 * tip;
	NORMAL = radial;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.30;
}
