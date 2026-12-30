shader_type spatial;
// The little bath is deliberately opaque. Its coloured bed and contact marks
// stay visible against the shell under both sun and shade.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 deep_tint : source_color = vec4(0.16, 0.43, 0.40, 1.0);
uniform vec4 light_tint : source_color = vec4(0.42, 0.67, 0.56, 1.0);
uniform float motion_time = 0.0;
uniform float ripple_age = -1.0;
uniform vec2 frog_center = vec2(0.0);
uniform vec2 frog_forward = vec2(0.0, 1.0);
uniform float frog_contact = 0.0;
varying vec2 water_xz;

void vertex() {
	water_xz = VERTEX.xz;
	float a = VERTEX.x * 24.0 + VERTEX.z * 13.0 + motion_time * 0.67;
	float b = VERTEX.z * 31.0 - VERTEX.x * 11.0 - motion_time * 0.48;
	float h = 0.00035 * sin(a) + 0.00022 * sin(b);
	float dx = 0.00035 * 24.0 * cos(a) - 0.00022 * 11.0 * cos(b);
	float dz = 0.00035 * 13.0 * cos(a) + 0.00022 * 31.0 * cos(b);
	if (ripple_age >= 0.0 && ripple_age < 1.0) {
		vec2 q = VERTEX.xz - vec2(0.080, 0.025);
		float d = max(length(q), 0.0001);
		float phase = d * 165.0 - ripple_age * 12.0;
		float amp = (1.0 - ripple_age) * smoothstep(0.0, 0.02, d) * 0.0008;
		h += amp * sin(phase);
		vec2 slope = q / d * amp * 165.0 * cos(phase);
		dx += slope.x;
		dz += slope.y;
	}
	VERTEX.y += h;
	NORMAL = normalize(vec3(-dx, 1.0, -dz));
}

float crescent(vec2 p, vec2 centre, vec2 squash, float radius, float start, float end) {
	vec2 q = (p - centre) / squash;
	float r = length(q);
	float angle = atan(q.y, q.x + 0.000001);
	float aa = max(fwidth(r), 0.0004);
	float line = 1.0 - smoothstep(0.0007, 0.0007 + aa, abs(r - radius));
	float arc = smoothstep(start, start + 0.26, angle) * (1.0 - smoothstep(end - 0.26, end, angle));
	return line * arc;
}

float soft_spot(vec2 p, vec2 radii) {
	float r = length(p / radii);
	return 1.0 - smoothstep(0.56, 1.17, r);
}

void fragment() {
	float radial = length(water_xz) / 0.2295;
	float edge = smoothstep(0.68, 1.0, radial);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float wash = 0.5 + 0.5 * sin(water_xz.x * 22.0 + water_xz.y * 13.0 + motion_time * 0.28);
	float wash2 = 0.5 + 0.5 * sin(water_xz.y * 35.0 - water_xz.x * 12.0 - motion_time * 0.21);
	vec3 dye = mix(deep_tint.rgb, light_tint.rgb, 0.09 + 0.13 * wash + 0.055 * wash2 + 0.10 * fresnel);
	// A warm green shallows against the rolled woody rim.
	dye = mix(dye, dye * vec3(1.22, 1.07, 0.76), edge * 0.72);
	vec2 forward = frog_forward / max(length(frog_forward), 0.0001);
	vec2 right = vec2(forward.y, -forward.x);
	vec2 offset = water_xz - frog_center;
	vec2 local = vec2(dot(offset, right), dot(offset, forward));
	float body = soft_spot(local + vec2(0.0, 0.008), vec2(0.080, 0.105));
	float feet = soft_spot(local - vec2(-0.080, 0.091), vec2(0.030, 0.048));
	feet += soft_spot(local - vec2(0.080, 0.091), vec2(0.030, 0.048));
	feet += soft_spot(local - vec2(-0.106, -0.093), vec2(0.040, 0.055));
	feet += soft_spot(local - vec2(0.106, -0.093), vec2(0.040, 0.055));
	dye *= 1.0 - frog_contact * (0.20 * body + 0.12 * min(feet, 1.0));
	float gleam = crescent(water_xz, vec2(-0.031, 0.025), vec2(1.0, 0.72), 0.121, 1.80, 2.78);
	gleam += 0.62 * crescent(water_xz, vec2(0.036, -0.022), vec2(1.0, 0.76), 0.135, -1.12, -0.28);
	gleam += 0.36 * crescent(water_xz, vec2(0.080, 0.025), vec2(1.0, 0.82), 0.065, 0.25, 1.23);
	float detail = 1.0 - smoothstep(0.002, 0.009, length(fwidth(water_xz)));
	ALBEDO = mix(dye, vec3(0.49, 0.63, 0.50), clamp(gleam * detail * 0.22, 0.0, 0.22));
	ROUGHNESS = 0.59;
}
