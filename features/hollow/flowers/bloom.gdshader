shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

// Local lean in radians, the glint after a drink and the extent of opening.
uniform vec4 gesture = vec4(0.0);
uniform int petal = 0;
uniform float dew = 0.0;
varying vec3 woodland;
varying float part;

vec3 turn(vec3 p, vec3 axis, float a) {
	float c = cos(a);
	return p * c + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - c);
}

void vertex() {
	part = UV2.x;
	float angle = length(gesture.xy);
	vec3 axis = vec3(gesture.y, 0.0, -gesture.x) / max(0.00001, angle);
	VERTEX = turn(VERTEX, axis, angle * UV2.y);
	NORMAL = turn(NORMAL, axis, angle * UV2.y);
	woodland = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}

float dot_mark(vec2 q, vec2 centre, float radius) {
	float d = length(q - centre);
	float aa = max(0.001, fwidth(d));
	return 1.0 - smoothstep(radius - aa, radius + aa, d);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 dye = COLOR.rgb;
	float t = UV.y;
	float s = abs(UV.x);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float sun = break_light(woodland, TIME);
	float fine = 1.0 - smoothstep(0.032, 0.18, length(fwidth(UV)));
	float depth = 0.24;
	float sheen = 0.0;
	vec3 rim = vec3(0.014, 0.026, 0.003) * edge;
	if (part < 0.5) {
		float lift = smoothstep(0.0, 0.32, t);
		dye *= 0.47 + 0.53 * lift;
		rim += vec3(0.082, 0.079, 0.012) * edge * lift;
		depth = 0.34;
	} else if (part < 2.5) {
		// Veins turn out from the centre fold as the blades unroll.
		float spine = 1.0 - smoothstep(0.025, 0.122, s);
		float lines = t * 6.0 - 1.34 * s - 0.085 * sin(5.0 * s + t * 3.0);
		float vein = 1.0 - smoothstep(0.014, 0.071 + fwidth(lines), abs(fract(lines) - 0.5));
		dye *= 0.91 + 0.15 * t + fine * (0.33 * spine + 0.13 * vein);
		// Keep the packet's signature on the true leaves all the way to
		// flowering. The enclosing green bracts belong to the bud.
		if (part < 1.5 && petal == 0) {
			vec2 q = vec2(UV.x, 2.1 * t);
			float twins = dot_mark(q, vec2(-0.37, 1.10), 0.19)
				+ dot_mark(q, vec2(0.19, 1.40), 0.15);
			float blush = smoothstep(0.33, 0.78, t) * (1.0 - smoothstep(0.75, 1.0, t));
			dye = mix(dye, vec3(0.98, 0.394, 0.267), 0.59 * blush);
			dye = mix(dye, vec3(0.40, 0.031, 0.040), 0.97 * twins);
		} else if (part < 1.5 && petal == 1) {
			float band = 1.0 - smoothstep(0.115, 0.21, abs(t - 0.68 + 0.30 * s));
			float amber = 1.0 - smoothstep(0.03, 0.084, abs(t - 0.67 + 0.30 * s));
			dye = mix(dye, vec3(1.0, 0.76, 0.052), 0.91 * band);
			dye = mix(dye, vec3(0.97, 0.294, 0.012), 0.83 * amber);
		} else if (part < 1.5 && petal == 2) {
			dye *= vec3(0.78, 0.90, 1.91);
			float pearl = dot_mark(vec2(s, 2.0*t), vec2(0.42, 1.07), 0.16)
				+ dot_mark(vec2(s, 2.0*t), vec2(0.40, 1.56), 0.094);
			dye = mix(dye, vec3(0.77, 0.94, 0.56), 0.84 * pearl);
		}
		depth = 0.56;
		rim += vec3(0.109, 0.111, 0.011) * smoothstep(0.74, 1.0, s) * (0.51 + 0.49 * edge);
	} else {
		// The folded backs stay green until the first petal comes free.
		float blush = smoothstep(0.0, 0.30, gesture.w);
		if (part < 4.5) {
			float streak = cos(22.0 * UV.x - 0.41 * sin(9.0 * t)) * (1.0 - t);
			dye *= 1.0 + (0.072 * streak + 0.032 * cos(t * 31.0)) * fine;
			depth = 0.54;
			rim = vec3(0.113, 0.029, 0.024) * (edge + 0.37 * smoothstep(0.80, 1.0, s));
			if (petal == 1) {
				vec3 honey = mix(vec3(0.93, 0.274, 0.024), vec3(1.0, 0.83, 0.182), smoothstep(0.24, 0.94, t));
				float ray = 1.0 - smoothstep(0.016, 0.082, s - 0.31 * (1.0 - t));
				dye = mix(honey, vec3(0.636, 0.133, 0.008), (1.0 - smoothstep(0.52, 0.78, t)) * ray);
				dye = mix(dye, vec3(1.0, 0.94, 0.51), smoothstep(0.83, 1.0, s) * 0.80);
				rim *= vec3(1.0, 2.0, 0.5);
			} else if (petal == 2) {
				vec3 violet = mix(vec3(0.237, 0.071, 0.55), vec3(0.74, 0.49, 0.996), 0.80*t + 0.20*s);
				vec2 d = abs(vec2(UV.x, (t-0.63)*2.28));
				float star = d.x + d.y + 9.0*d.x*d.y;
				float aa = max(0.02, fwidth(star));
				dye = mix(violet, vec3(1.0, 0.964, 0.734), 1.0 - smoothstep(0.33-aa, 0.33+aa, star));
				rim *= vec3(0.68, 1.25, 3.9);
			} else if (part > 3.5) {
				vec2 q = vec2(UV.x, t * 2.28);
				float freckles = dot_mark(q, vec2(-0.38, 1.56), 0.092)
					+ dot_mark(q, vec2(-0.15, 1.73), 0.062);
				dye = mix(dye, vec3(0.43, 0.046, 0.058), min(1.0, freckles) * fine);
			}
		} else {
			rim = vec3(0.167, 0.056, 0.009) * edge;
			depth = 0.1;
		}
		dye = mix(vec3(0.18, 0.36, 0.042) * (0.80 + 0.39 * t), dye, blush);
		rim = mix(vec3(0.076, 0.082, 0.012) * edge, rim, blush);
	}
	// The running drop comes to rest in the leaf fold. The petal dries as before.
	bool blade = abs(part - 1.0) < 0.1;
	float bead = blade ? max(gesture.z, dew) : gesture.z;
	if (bead > 0.001 && (blade || abs(part - 4.0) < 0.1)) {
		float rest = blade ? 1.0 - gesture.z : 0.0;
		vec2 q = vec2(UV.x * (1.0 - 0.46 * rest), UV.y * 2.1);
		vec2 at = vec2(0.26 - 0.24 * rest, 1.74 - 0.82 * gesture.z);
		float wet = dot_mark(q, at, 0.132);
		float glint = dot_mark(q, at + vec2(-0.034, 0.026), 0.057);
		sheen = bead * (0.15 * wet + 0.93 * glint) * fine;
		dye = mix(dye, vec3(0.37, 0.65, 0.54), wet * bead * 0.58);
	}
	ALBEDO = underwood(dye, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.54) * depth;
	EMISSION = rim * (0.54 + 0.46 * sun) + dye * 0.044 + vec3(0.96, 1.0, 0.88) * sheen;
	ROUGHNESS = 0.76 - 0.41 * sheen;
	SPECULAR = 0.19 + 0.39 * sheen;
}
