shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

void fragment() {
	if (UV.y < -0.5) {
		// On the cut face the rings circle the opening, while small cracks
		// begin at the bark and stop before reaching the glass.
		float angle = UV.x * 6.2831853;
		float radial = -UV.y - 1.0;
		float rings = radial * 6.0 + 0.17 * sin(angle * 3.0)
			+ 0.09 * sin(angle * 7.0 + radial * 2.0);
		float line = smoothstep(0.73, 0.97, 0.5 + 0.5 * cos(rings * 6.2831853));
		float fine = 1.0 - smoothstep(0.12, 0.55, fwidth(rings));
		float crack = 0.0;
		for (int i = 0; i < 3; i++) {
			float origin = i == 0 ? 0.21 : (i == 1 ? 0.62 : 0.86);
			float d = abs(fract(UV.x - origin + 0.5 + 0.003 * sin(radial * 8.0)) - 0.5);
			crack = max(crack, (1.0 - smoothstep(0.001, 0.006, d)) * smoothstep(0.38 + 0.13 * float(i), 0.94, radial));
		}
		vec3 cut = mix(pow(vec3(0.52, 0.29, 0.16), vec3(2.2)),
			pow(vec3(0.75, 0.49, 0.26), vec3(2.2)), 0.54 + 0.12 * sin(angle * 5.0));
		cut *= (1.0 - 0.29 * line * fine - 0.42 * crack);
		ALBEDO = mix(cut, pow(vec3(0.33, 0.19, 0.12), vec3(2.2)), smoothstep(0.85, 1.0, radial));
	} else {
	// A circular projection keeps the bark continuous around the branch.
	float angle = UV.x * 6.2831853;
	float t = UV.y;
	vec2 circle = vec2(cos(angle), sin(angle));
	float broad = tuft(vec2(circle.x * 4.1 + circle.y * 1.7 + t * 0.8,
		circle.y * 4.1 - circle.x * 1.5 + t * 1.4));
	float drift = 0.048 * sin(t * 8.0 + angle * 4.0) + 0.031 * sin(t * 15.0 - angle * 7.0);
	float flow = angle + drift;
	float ridges = 0.5 + 0.5 * sin(flow * 31.0 + broad * 1.7);
	float grooves = smoothstep(0.79, 0.98, ridges);
	float grain = tuft(vec2(cos(flow) * 33.0 + sin(flow) * 13.0 + t * 2.0,
		sin(flow) * 33.0 - cos(flow) * 11.0 + t * 5.3));
	float fine = 1.0 - smoothstep(0.003, 0.024, length(fwidth(UV)));
	vec3 shade = pow(vec3(0.29, 0.19, 0.15), vec3(2.2));
	vec3 light = pow(vec3(0.59, 0.36, 0.23), vec3(2.2));
	vec3 bark = mix(shade, light, clamp(0.16 + broad * 0.57 + ridges * 0.12 + grain * 0.14, 0.0, 1.0));
	bark *= 1.0 - 0.20 * grooves - 0.13 * fine * smoothstep(0.62, 0.84, grain);
	ALBEDO = bark;
	}
	ROUGHNESS = 0.91;
	SPECULAR = 0.10;
}
