shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec4 line_dark : source_color = vec4(0.50, 0.12, 0.08, 1.0);
uniform vec4 line_light : source_color = vec4(0.94, 0.39, 0.24, 1.0);
uniform int line_shape = 0;
uniform int line_pattern = 3;
varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ink_edge(float d) {
	float aa = max(fwidth(d), 0.012);
	return 1.0 - smoothstep(-aa, aa, d);
}

float marks(vec2 q) {
	if (line_pattern == 1) {
		vec2 cell = q * vec2(3.4, 4.1);
		cell.x += 0.43 * floor(cell.y);
		return ink_edge(length(fract(cell) - vec2(0.5)) - 0.21);
	}
	if (line_pattern == 2) {
		float stripe = abs(sin(q.x * 13.5 + 2.3 * q.y));
		return 1.0 - smoothstep(0.30, 0.50 + fwidth(stripe), stripe);
	}
	if (line_pattern == 3) {
		return smoothstep(0.45, 0.62, length(q) + 0.07 * sin(q.x * 12.0));
	}
	return 0.0;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	vec3 dye = COLOR.rgb;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	float rough = 0.71;
	float spec = 0.24;
	if (kind < 0.12) {
		float grain = grain_noise(local_p.xz * 260.0);
		dye *= 0.94 + 0.10 * grain;
		dye += vec3(0.027, 0.024, 0.006) * rim;
	} else if (kind < 0.38) {
		rough = 0.64;
	} else if (kind < 0.63) {
		// The line's markings run through the glossy coat and its inner lining.
		vec2 q = vec2(local_p.x * 58.0 + local_p.y * 24.0, local_p.z * 47.0);
		float pattern = marks(q * 0.88);
		dye = mix(dye, line_dark.rgb, 0.32 + 0.47 * pattern);
		dye = mix(dye, line_light.rgb, 0.08 + 0.14 * rim);
		rough = 0.23;
		spec = 0.72;
	} else if (kind < 0.79) {
		// A warm paper border frames the separate, sculpted flower seal.
		vec2 q = abs(local_p.xz / vec2(0.0135, 0.0195));
		float d = abs(max(q.x, q.y) - 0.87);
		float border = 1.0 - smoothstep(0.012, 0.025 + fwidth(d), d);
		float grain = grain_noise(local_p.xz * 390.0);
		dye *= 0.92 + 0.11 * grain;
		dye = mix(dye, vec3(0.39, 0.20, 0.08), border * 0.70);
		rough = 0.84;
	} else if (kind < 0.87) {
		float grain = grain_noise(local_p.xz * 390.0);
		dye *= 0.92 + 0.11 * grain;
		rough = 0.84;
	} else if (kind < 0.94) {
		// Actual rounded petals rise above the paper. The print follows the
		// inherited markings rather than using a tiny flat image on the card.
		vec2 q = vec2(local_p.x / 0.011, -local_p.z / 0.016) + vec2(float(line_shape) * 0.017, 0.0);
		float ink = marks(q * 1.1);
		dye = mix(line_dark.rgb, line_light.rgb, 0.22 + 0.48 * ink);
		dye *= 0.92 + 0.08 * grain_noise(local_p.xz * 550.0);
		rough = 0.54;
		spec = 0.38;
	} else {
		dye = vec3(0.76, 0.45, 0.12);
		rough = 0.32;
		spec = 0.58;
	}
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.90, 0.60) * (kind < 0.38 ? 0.18 : 0.035);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = dye * (0.018 + 0.023 * rim);
}
