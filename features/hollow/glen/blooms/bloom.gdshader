shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec4 bend = vec4(0.0);
uniform vec2 flutter = vec2(0.0);
uniform int touch_site = 0;
uniform vec3 lift = vec3(0.0);
uniform vec3 nod = vec3(0.0);
uniform float petal_open = 1.0;
uniform float bud_colour = 1.0;
uniform vec4 pigment_dark : source_color = vec4(0.58, 0.17, 0.24, 1.0);
uniform vec4 pigment_light : source_color = vec4(1.0, 0.65, 0.48, 1.0);
uniform int pattern = 0;
uniform int petal_species = 0;
uniform float variation = 0.0;
uniform float season = 0.0;
uniform float wind_strength = 0.0;
varying vec3 wood;
varying float part;

vec3 turn(vec3 p, vec3 axis, float a) {
	float c = cos(a);
	return p * c + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - c);
}

float spot(vec2 p, vec2 at, float radius) {
	float d = length(p - at);
	float aa = max(0.002, fwidth(d));
	return 1.0 - smoothstep(radius - aa, radius + aa, d);
}

void vertex() {
	part = UV2.x;
	float wave = sin(TIME * 1.54 + dot(MODEL_MATRIX[3].xz, vec2(2.1, 1.3)));
	vec2 lean = bend.xy + wind_strength * vec2(0.052, 0.027) * wave;
	float angle = length(lean);
	vec3 axis = vec3(lean.y, 0.0, -lean.x) / max(angle, 0.00001);
	VERTEX += lift * UV2.y;
	// The first movement lifts the leaf at its joint. Petal tips give a
	// smaller, delayed curl while the stem stays rooted.
	float tip = sin(3.14159265 * UV.y);
	if (part > 0.5 && part < 1.5) {
		float leaf_id = floor((UV.x + 2.0) * 0.25);
		float leaf_u = UV.x - 4.0 * leaf_id;
		float gain = touch_site == 0 ? 0.20 : mix(0.16, 1.0, 1.0 - step(0.5, abs(leaf_id - 1.0)));
		float roll = touch_site == 2 ? -1.0 : 1.0;
		VERTEX.y += flutter.x * tip * (0.022 + 0.016 * leaf_u * roll) * gain;
		VERTEX.x += flutter.y * tip * 0.009 * gain;
	} else if (part > 2.5 && part < 4.5) {
		float gain = touch_site == 0 ? 1.0 : 0.22;
		VERTEX.y += flutter.y * tip * 0.013 * sin(VERTEX.x * 8.0 + 0.8) * gain;
	}
	VERTEX = turn(VERTEX, axis, angle * UV2.y);
	VERTEX += nod * smoothstep(0.08, 1.0, UV2.y);
	NORMAL = turn(NORMAL, axis, angle * UV2.y);
	wood = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float t = UV.y;
	float u = UV.x;
	if (part > 0.5 && part < 1.5) { u -= 4.0 * floor((u + 2.0) * 0.25); }
	float s = abs(u);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float fine = 1.0 - smoothstep(0.035, 0.22, length(fwidth(UV)));
	float sun = break_light(wood, TIME);
	float underside = smoothstep(0.015, 0.14, fract(part));
	vec3 dye;
	vec3 rim;
	float translucence;
	if (part < 0.5) {
		dye = mix(vec3(0.095, 0.15, 0.024), vec3(0.36, 0.52, 0.055), smoothstep(0.0, 0.83, t));
		float flute = 0.5 + 0.5 * cos(31.4159 * UV.x + 1.3 * t);
		dye *= 0.93 + 0.10 * flute * fine;
		rim = vec3(0.040, 0.045, 0.004) * edge;
		translucence = 0.29;
	} else if (part < 2.5) {
		float spine = 1.0 - smoothstep(0.025, 0.12, s);
		float line = t * 6.0 - 1.32 * s + 0.08 * sin(s * 5.0 + t * 3.0);
		float vein = 1.0 - smoothstep(0.015, 0.065 + fwidth(line), abs(fract(line) - 0.5));
		dye = mix(vec3(0.12, 0.22, 0.025), vec3(0.40, 0.57, 0.070), 0.35 + 0.55 * t);
		dye *= 0.92 + fine * (0.31 * spine + 0.17 * vein);
		dye = mix(dye, dye * vec3(1.16, 0.91, 0.65), season * 0.34);
		// The underside is softer and warmer than the satiny upper blade.
		dye = mix(dye, dye * vec3(0.88, 0.91, 0.75) + vec3(0.020, 0.023, 0.008), underside);
		rim = vec3(0.085, 0.090, 0.009) * edge;
		translucence = 0.53;
	} else if (part < 4.5) {
		dye = mix(pigment_dark.rgb, pigment_light.rgb, smoothstep(0.06, 0.93, t));
		if (petal_species == 5) { dye = mix(dye, vec3(0.88, 0.91, 0.84), 0.53); }
		if (petal_species == 4) { dye = mix(dye, vec3(0.86, 0.89, 0.87), 0.30); }
		// A little warm light passes through the rolled margin. The broader
		// gradient remains visible on either side of the petal.
		float lip = max(smoothstep(0.76, 0.99, s) * smoothstep(0.20, 0.68, t),
			smoothstep(0.87, 0.995, t));
		vec3 warm = mix(pigment_light.rgb, vec3(1.0, 0.79, 0.49), 0.24);
		dye = mix(dye, warm, lip * 0.24);
		// Fine, branching veins run out from the midrib toward the margin.
		float midrib = 1.0 - smoothstep(0.009, 0.025 + fwidth(s), s);
		float branch_t = t - 0.32 * pow(max(s, 0.001), 0.78);
		float branch_d = min(abs(branch_t - 0.15), min(abs(branch_t - 0.32), abs(branch_t - 0.49)));
		float branches = (1.0 - smoothstep(0.006, 0.014 + fwidth(branch_t), branch_d))
			* (1.0 - smoothstep(0.67, 0.94, s));
		float grain = sin(31.0 * u + 0.7 * sin(8.0 * t)) * (1.0 - t);
		float wash = sin(5.7 * u + 2.3 * t) * sin(7.1 * t - 1.4 * u);
		dye *= 1.0 + 0.017 * wash + fine * (0.012 * grain + 0.055 * midrib + 0.035 * branches);
		dye *= 0.88 + 0.12 * smoothstep(0.02, 0.36, t);
		vec2 q = vec2(UV.x + 0.065 * sin(variation * 31.0), t * 2.22);
		if (pattern == 1) {
			float dots = spot(q, vec2(-0.37, 1.27), 0.105)
				+ spot(q, vec2(0.20, 1.50), 0.085)
				+ spot(q, vec2(0.50, 1.05), 0.066)
				+ spot(q, vec2(-0.08, 1.05), 0.052);
			float halo = spot(q, vec2(-0.37, 1.27), 0.14) + spot(q, vec2(0.20, 1.50), 0.12);
			dye = mix(dye, pigment_light.rgb, min(1.0, halo) * fine * 0.38);
			dye = mix(dye, pigment_dark.rgb * 0.68, min(1.0, dots) * fine * 0.91);
		} else if (pattern == 2) {
			float lines = 1.0 - smoothstep(0.020, 0.072 + fwidth(s), abs(s - 0.39 * (1.0 - t)));
			float ray = 1.0 - smoothstep(0.014, 0.052 + fwidth(s), abs(s - 0.67 * (1.0 - t)));
			dye = mix(dye, pigment_dark.rgb * 0.88, max(lines, 0.62 * ray) * fine * 0.33
				* (1.0 - smoothstep(0.60, 0.93, t)));
		} else if (pattern == 3) {
			float tip = smoothstep(0.68 + 0.08 * s, 0.85 + 0.08 * s, t);
			dye = mix(dye, pigment_dark.rgb * 0.79, tip * 0.83);
		}
		rim = warm * (0.034 * edge + 0.030 * lip);
		if (petal_species == 0) {
			// The bell's cream lining turns out along the five scallops.
			float lip = smoothstep(0.84, 0.96, t);
			dye = mix(dye, mix(pigment_light.rgb, vec3(1.0, 0.88, 0.67), 0.52), lip * 0.82);
		}
		dye = mix(dye, mix(dye * vec3(0.94, 0.87, 0.80), warm, 0.16), underside);
		translucence = 0.53 + 0.27 * lip;
		float peek = bud_colour * smoothstep(0.25, 0.84, t) * (0.68 + 0.25 * underside);
		float colour_showing = max(smoothstep(0.0, 0.43, petal_open), peek);
		dye = mix(vec3(0.17, 0.34, 0.047) * (0.84 + 0.24 * t), dye, colour_showing);
		rim = mix(vec3(0.059, 0.065, 0.006) * edge, rim, colour_showing);
	} else {
		dye = mix(vec3(0.55, 0.23, 0.012), vec3(1.0, 0.66, 0.10), t);
		dye = mix(vec3(0.17, 0.34, 0.047), dye, smoothstep(0.0, 0.43, petal_open));
		rim = vec3(0.061, 0.031, 0.002) * edge;
		translucence = 0.12;
	}
	float glint = bend.z * (1.0 - smoothstep(0.05, 0.16, length(vec2(u - 0.18, (t - 0.64) * 2.0))));
	ALBEDO = underwood(dye, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.54) * translucence;
	EMISSION = rim * (0.54 + 0.46 * sun) + dye * (0.038 + bend.w * 0.012)
		+ vec3(0.65, 0.85, 0.69) * glint * fine * 0.32;
	ROUGHNESS = (part > 2.5 && part < 4.5 ? 0.55 : 0.75) - 0.23 * glint;
	SPECULAR = 0.26 + 0.24 * glint;
}
