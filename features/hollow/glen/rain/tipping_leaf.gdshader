shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform float bend = 0.0;
uniform float seat = 0.0;
uniform vec3 hinge = vec3(0.0, 1.04, 0.28);
uniform float fill = 0.0;
uniform float water_phase = 0.0;
uniform int season = 0;
varying vec3 rest_p;
varying vec3 world_p;

vec3 rotate_x(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z);
}

vec3 rotate_dip(vec3 v, float a) {
	vec3 axis = vec3(-0.5267827, 0.0, -0.85);
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

// A root-fixed petiole bends toward the east. The blade translates from its
// joint, keeping its basin upright as the bowl approaches.
vec3 dip_point(vec3 p) {
	if (abs(seat) < 0.00001) { return p; }
	vec3 root = vec3(0.0, 0.0, 0.55);
	float a = seat * 0.78;
	float w = smoothstep(0.0, 1.04, p.y);
	float blade = (1.0 - smoothstep(hinge.z, hinge.z + 0.16, p.z))
		* smoothstep(hinge.y - 0.32, hinge.y - 0.08, p.y);
	vec3 stem = root + rotate_dip(p - root, a * w);
	vec3 joint = root + rotate_dip(hinge - root, a);
	return mix(stem, joint + p - hinge, blade);
}

// Returns the cup depth and its derivatives along local X and Z.
vec3 basin(vec3 p) {
	float t = (0.28 - p.z) / 1.20;
	if (t <= 0.0 || t >= 1.0) { return vec3(0.0); }
	float s1 = max(0.00001, sin(3.14159265 * t));
	float c1 = cos(3.14159265 * t);
	float arch = pow(s1, 0.72);
	float arch_d = 0.72 * pow(s1, -0.28) * 3.14159265 * c1;
	float wav = 0.94 + 0.10 * sin(6.2831853 * t - 0.5);
	float wav_d = 0.62831853 * cos(6.2831853 * t - 0.5);
	float width = max(0.001, 0.54 * arch * wav);
	float width_d = 0.54 * (arch_d * wav + arch * wav_d);
	float c2 = sin(6.2831853 * t + 0.5);
	float centre = 0.025 * s1 * c2;
	float centre_d = 0.025 * (3.14159265 * c1 * c2 + s1 * 6.2831853 * cos(6.2831853 * t + 0.5));
	float u = (p.x - centre) / width;
	float s = (t - 0.43) / 0.17;
	float v = u / 0.40;
	float b = 0.040 * exp(-s * s - v * v * v * v);
	float db_du = b * (-4.0 * v * v * v) / 0.40;
	float du_dt = -(centre_d + u * width_d) / width;
	float db_dt = b * (-2.0 * s / 0.17) + db_du * du_dt;
	return vec3(b, db_du / width, -db_dt / 1.20);
}

vec3 legacy_point(vec3 p) {
	if (abs(bend) > 0.00001) { p.y += basin(p).x * bend; }
	float h = clamp(p.y / 0.92, 0.0, 1.0);
	float v = clamp((p.y - 0.86) / 0.17, 0.0, 1.0);
	float t = clamp((0.28 - p.z) / 1.20, 0.0, 1.0);
	float a = -bend * (0.19 * h * h * (3.0 - 2.0 * h)
		+ 0.022 * sin(3.14159265 * t) * v * v * (3.0 - 2.0 * v));
	vec3 root = vec3(0.0, 0.0, 0.55);
	return root + rotate_x(p - root, a);
}

// The same root-fixed deformation is used by grip_pose() and tip(). The
// rank-one Jacobian also bends the normals, keeping the rim light continuous.
void vertex() {
	rest_p = VERTEX;
	if (COLOR.a > 0.94) {
		// Liquid remains horizontal as the stem and the blade move. The leaf
		// itself clips the disk at the curved shore of the basin.
		vec3 centre = vec3(-0.0015, 1.083 - (1.0 - clamp(fill, 0.0, 1.0)) * 0.018, -0.236);
		vec3 p = VERTEX;
		p.y -= (1.0 - clamp(fill, 0.0, 1.0)) * 0.018;
		VERTEX = dip_point(legacy_point(centre)) + p - centre;
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
	vec3 p = VERTEX;
	// The rounded cup relaxes into the midrib as the stem bends.
	vec3 cup = abs(bend) > 0.00001 ? basin(p) * bend : vec3(0.0);
	vec3 n = NORMAL - vec3(cup.y, 0.0, cup.z) * NORMAL.y;
	p.y += cup.x;
	vec3 q = p - vec3(0.0, 0.0, 0.55);
	float h = clamp(p.y / 0.92, 0.0, 1.0);
	float v = clamp((p.y - 0.86) / 0.17, 0.0, 1.0);
	float t = clamp((0.28 - p.z) / 1.20, 0.0, 1.0);
	float hs = h * h * (3.0 - 2.0 * h);
	float vs = v * v * (3.0 - 2.0 * v);
	float a = -bend * (0.19 * hs + 0.022 * sin(3.14159265 * t) * vs);
	float dh = 6.0 * h * (1.0 - h) / 0.92;
	float dv = 6.0 * v * (1.0 - v) / 0.17;
	float dy = -bend * (0.19 * dh + 0.022 * sin(3.14159265 * t) * dv);
	float dz = 0.0;
	if (t > 0.0 && t < 1.0) {
		dz = bend * 0.022 * 3.14159265 / 1.20 * cos(3.14159265 * t) * vs;
	}
	vec3 grad = vec3(0.0, dy, dz);
	vec3 axis_cross_q = vec3(0.0, -q.z, q.y);
	float det = max(0.15, 1.0 + dot(grad, axis_cross_q));
	n = normalize(rotate_x(n - grad * dot(axis_cross_q, n) / det, a));
	p = vec3(0.0, 0.0, 0.55) + rotate_x(q, a);
	if (abs(seat) > 0.00001) {
		// The cofactor matrix transforms the normal through the articulated
		// joint, including the smooth bend along the petiole.
		vec3 moved = dip_point(p);
		float e = 0.001;
		vec3 dx = (dip_point(p + vec3(e, 0.0, 0.0)) - moved) / e;
		vec3 dy2 = (dip_point(p + vec3(0.0, e, 0.0)) - moved) / e;
		vec3 dz2 = (dip_point(p + vec3(0.0, 0.0, e)) - moved) / e;
		n = normalize(cross(dy2, dz2) * n.x + cross(dz2, dx) * n.y + cross(dx, dy2) * n.z);
		p = moved;
	}
	NORMAL = n;
	VERTEX = p;
	}
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 relief_normal(vec3 n, vec3 p, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	vec3 grad = sign(det) * (dFdx(h) * a + dFdy(h) * b);
	return abs(det) > 0.000000001 ? normalize(abs(det) * n - grad) : n;
}

void fragment() {
	float kind = COLOR.a;
	vec3 dye = COLOR.rgb;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	float rough = 0.64;
	float spec = 0.22;
	float height = 0.0;
	if (kind < 0.12) {
		// Soft cells and fine reticulation sit between the modeled veins.
		vec2 q = rest_p.xz * vec2(86.0, 110.0);
		float fine = 1.0 - smoothstep(0.04, 0.21, length(fwidth(q)));
		float broad = grain_noise(q * 0.115);
		float cell = grain_noise(q * 0.55 + broad * 2.0);
		float net = 1.0 - smoothstep(0.015, 0.065, abs(cell - 0.50));
		float t = clamp((0.28 - rest_p.z) / 1.20, 0.0, 1.0);
		float width = 0.54 * pow(max(0.0001, sin(3.14159265 * t)), 0.72)
			* (0.94 + 0.10 * sin(6.2831853 * t - 0.5));
		float centre = 0.025 * sin(3.14159265 * t) * sin(6.2831853 * t + 0.5);
		float edge = smoothstep(0.77, 1.0, abs(rest_p.x - centre) / max(0.001, width));
		dye *= 0.79 + 0.29 * broad + 0.13 * (cell - 0.5) * fine;
		dye = mix(dye, dye * vec3(1.12, 1.08, 0.89), net * fine * 0.27);
		dye *= mix(vec3(1.0), vec3(1.10, 1.035, 0.84), edge * 0.7);
		height = 0.00045 * broad + 0.00020 * net * fine;
		rough = 0.63;
		spec = 0.22;
	} else if (kind < 0.37) {
		float grain = grain_noise(rest_p.xz * 120.0 + rest_p.y * 29.0);
		dye *= 0.86 + 0.21 * grain;
		rough = 0.53;
	} else if (kind < 0.57) {
		vec2 q = vec2((rest_p.x + rest_p.z * 0.63) * 78.0, rest_p.y * 5.0);
		float grain = grain_noise(q * vec2(0.48, 1.0));
		float fine = 1.0 - smoothstep(0.04, 0.20, length(fwidth(q)));
		float fibre = sin(q.x * 4.0 + grain * 4.0) * fine;
		dye *= 0.79 + 0.27 * grain + 0.055 * fibre;
		height = 0.00065 * grain + 0.00025 * fibre;
		rough = 0.62;
	} else if (kind < 0.68) {
		dye *= 0.91 + 0.13 * grain_noise(rest_p.xz * 92.0);
		rough = 0.53;
	} else if (kind < 0.82) {
		// The underside stays warm and softly lit along the raised margin.
		float grain = grain_noise(rest_p.xz * 63.0);
		dye *= 0.82 + 0.24 * grain;
		height = 0.00045 * grain;
		rough = 0.66;
	} else if (kind < 0.94) {
		// The modeled dew glints are quiet on mobile and in direct sunlight.
		rough = 0.85;
		spec = 0.0;
	} else {
		float t = clamp((0.28 - rest_p.z) / 1.20, 0.0, 1.0);
		float arch = pow(max(0.00001, sin(3.14159265 * t)), 0.72);
		float width = 0.54 * arch * (0.94 + 0.10 * sin(6.2831853 * t - 0.5));
		float centre = 0.025 * sin(3.14159265 * t) * sin(6.2831853 * t + 0.5);
		float u = (rest_p.x - centre) / max(width, 0.001);
		float radius = length(vec2(u / 0.33, (t - 0.43) / 0.18));
		// A cool, deep body and a softly reflected canopy around the wet edge.
		// Painted ripples remain visible without a moving white specular lobe.
		float lip = smoothstep(0.56, 0.98, radius);
		float canopy = grain_noise(rest_p.xz * 13.0 + vec2(2.1, 0.7));
		dye = mix(vec3(0.054, 0.137, 0.105), vec3(0.12, 0.235, 0.165), lip * 0.70 + 0.12 * rim);
		dye *= 0.94 + 0.11 * canopy;
		vec2 ripple_p = vec2(u / 0.33, (t - 0.43) / 0.18) - vec2(-0.30, 0.15);
		float ripple_r = length(ripple_p);
		float ring = 1.0 - smoothstep(0.025, 0.075, abs(ripple_r - mix(0.12, 0.85, water_phase)));
		float filtered = 1.0 - smoothstep(0.04, 0.18, fwidth(ripple_r));
		dye += vec3(0.026, 0.041, 0.032) * ring * filtered * sin(3.14159 * water_phase);
		rough = 0.88;
		spec = 0.0;
	}
	if (kind < 0.82) {
		vec3 tint = season == 0 ? vec3(1.05, 1.04, 0.94) :
			(season == 1 ? vec3(0.91, 1.00, 0.93) :
			(season == 2 ? vec3(1.13, 0.84, 0.64) : vec3(0.83, 0.94, 1.04)));
		dye *= tint;
	}
	if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.94, 0.63) * (kind < 0.12 ? 0.23 : (kind > 0.82 ? 0.0 : 0.055));
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = dye * (kind > 0.82 ? 0.0 : 0.012 + 0.028 * rim);
}
