shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
uniform bool home_path = false;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

// Little curved leaves on the turf. Each group stays inside its cell so the
// pattern has no hard joins, even when the lens is close to the ground.
float blade(vec2 p, float lean, float curve, float width) {
	float t = clamp((p.y + 0.35) / 0.70, 0.0, 1.0);
	float centre = lean * (t - 0.5) + curve * t * t;
	float w = width * sin(3.14159 * t);
	float edge = 1.0 - smoothstep(w * 0.38, w + 0.022, abs(p.x - centre));
	return edge * smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.83, 1.0, t));
}

vec2 turf_leaves(vec2 p) {
	vec2 cell = floor(p);
	float seed = hash2(cell);
	float angle = (seed - 0.5) * 0.87;
	float c = cos(angle);
	float s = sin(angle);
	vec2 q = mat2(vec2(c, -s), vec2(s, c)) * (fract(p) - 0.5);
	float mid = blade(q, 0.04, 0.025, 0.069);
	float left = blade(q + vec2(0.055, 0.051), -0.42, -0.020, 0.052);
	float right = blade(q - vec2(0.052, 0.023), 0.37, 0.035, 0.047);
	return vec2(max(mid, max(left, right)), seed);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Carry the miniature clearing's dappling and moss into the new ground.
	vec3 p = (point + vec3(44.0, 0.0, -11.0)) * 5.0;
	float sun = break_light(p, TIME);
	vec2 q = p.xz + vec2(0.64, -0.87) * p.y;
	float broad = tuft(q * 0.225);
	float patina = tuft(q * 0.8);
	float footprint = length(fwidth(q));
	float middle = 1.0 - smoothstep(0.20, 0.78, footprint);
	float fleck = mix(0.5, tuft(q * 2.7), middle);
	float detail = 1.0 - smoothstep(0.07, 0.23, footprint);
	float fibre = (tuft(q * 9.6) - 0.5) * detail;
	float green = 0.47 * broad + 0.29 * patina + 0.24 * fleck;
	vec3 moss = mix(vec3(0.029, 0.061, 0.010), vec3(0.245, 0.345, 0.048), green);
	// The small, warm tips read as leaves in close views. Fade them before
	// they become subpixel at a shallow viewing angle.
	vec2 tips = turf_leaves(q * 6.0);
	float leaf_detail = 1.0 - smoothstep(0.055, 0.34, footprint * 6.0);
	float tips_light = tips.x * leaf_detail * (0.65 + 0.35 * tips.y);
	moss *= 1.0 + vec3(0.23, 0.20, 0.10) * tips_light;
	moss += vec3(0.018, 0.024, 0.003) * tips_light;
	float line = mix(0.16 * sin(point.z * 2.1), 3.19, UV.y);
	float track = abs(point.x - line + 0.40 * (broad - 0.5));
	float wear = 1.0 - smoothstep(0.16, 0.72, track + 0.14 * (patina - 0.5));
	wear *= 1.0 - smoothstep(30.9, 33.4, -point.z);
	float east = abs(point.z + 32.51 + 0.44 * sin(point.x * 0.93) + (broad - 0.5) * 0.58);
	wear = max(wear, (1.0 - smoothstep(0.09, 0.70, east)) *
		smoothstep(2.0, 4.86, point.x) * (1.0 - smoothstep(12.65, 15.9, point.x)));
	// A pair of worn curves. The last few metres turn into a doormat.
	vec2 way = vec2(point.x, -point.z);
	float corner = abs(length(way - vec2(24.0, 34.0)) - 3.0);
	float lane = way.x < 24.0 ? abs(way.y - 31.0 - 0.21 * sin(way.x * 1.18 - 0.5)) :
		(way.y < 34.0 ? corner : abs(way.x - 27.0 + 0.21 * sin(way.y * 1.87 - 0.82)));
	float arch = smoothstep(15.92, 18.98, way.x) * (1.0 - smoothstep(39.1, 40.42, way.y));
	wear = max(wear, (1.0 - smoothstep(0.0, 0.65, lane + 0.45 * (broad - 0.48))) * arch);
	moss = mix(moss, vec3(0.33, 0.206, 0.061), wear * (0.27 + 0.29 * green));
	// From the workshop to the guest room the winding, polished centres
	// join the gaps in the living turf. Leave the verge and raw banks alone.
	if (home_path && way.x > 10.0 && way.y < 40.0) {
		float sweep = mix(32.49 + 0.41 * sin(way.x * 0.93),
			31.0 + 0.21 * sin(way.x * 1.18 - 0.5), smoothstep(13.0, 18.0, way.x));
		float turn = way.x < 24.0 ? abs(way.y - sweep) : lane;
		if (way.x > 27.0) {
			turn = min(turn, abs(way.y - 35.4 - 0.127 * sin(way.x * 2.1)));
		}
		float route = smoothstep(10.0, 12.0, way.x) * (1.0 - smoothstep(38.65, 40.0, way.y));
		float tread = 1.0 - smoothstep(0.073, 0.67, turn + (patina - 0.5) * 0.16 + (broad - 0.5) * 0.20);
		vec3 short_moss = mix(vec3(0.089,0.134,0.021),vec3(0.295,0.375,0.058),green);
		vec3 humus = mix(vec3(0.175,0.101,0.035),vec3(0.423,0.303,0.086),green);
		short_moss = mix(short_moss, humus, tread * (0.91 - 0.16 * fleck));
		short_moss += vec3(0.065,0.060,0.012) * tips_light * (1.0 - tread);
		moss = mix(moss, short_moss, 0.89 * route);
		sun = mix(sun, 0.65, route * 0.14);
	}
	// Exposed earth is fibrous under the turf, shaded deep by an overhang.
	vec2 face = vec2(p.x + p.z, p.y);
	float loam = tuft(face * vec2(0.55, 1.32) + 0.73 * broad);
	float lichen = tuft(face * vec2(1.31, 0.68) + 1.12 * patina);
	float little = tuft(face * vec2(2.15, 4.35) + loam);
	vec3 earth = mix(vec3(0.039, 0.016, 0.015), vec3(0.23, 0.104, 0.038), loam * 0.50 + lichen * 0.26 + little * 0.24);
	earth *= 0.62 + 0.39 * smoothstep(0.28, 0.54, little + patina * 0.16);
	float bank = smoothstep(0.13, 0.25, UV.x + (lichen - 0.54) * 0.58 + 0.10 * (little - 0.5));
	bank *= 1.0 - 0.72 * smoothstep(0.55, 0.79, (green + lichen) * 0.5);
	earth *= 0.60 + 0.40 * smoothstep(0.19, 0.69, UV.x);
	float fringe = 1.0 - smoothstep(0.00, 0.16, abs(UV.x - 0.097));
	vec3 base = mix(moss * (1.0 + 0.20 * fringe), earth, bank);
	base *= 0.94 + 0.30 * fibre + 0.24 * (fleck - 0.5);
	float shadow = 1.0 - smoothstep(0.09, 0.42, length((point.xz - foot.xz) * vec2(0.86, 1.06)));
	shadow *= 1.0 - smoothstep(0.12, 0.87, abs(foot.y - point.y));
	ALBEDO = underwood(base, sun) * (1.0 - shadow * 0.56);
	ROUGHNESS = 0.95;
	SPECULAR = 0.09;
}
