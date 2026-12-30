shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform float unfold = 0.0;
uniform float wet = 0.0;
uniform int direction = 0;
uniform int season = 0;
uniform float phase = 0.0;
varying vec3 world_p;
varying vec2 strip_uv;
varying float tissue;

// These knots and the spiral match wick.gd. The deployed strip curves around
// the downstream side of the stone, with a shallow arch over the centre gap.
vec3 knot(int i) {
	if (i == 0) { return vec3(0.0, -0.015, 0.0); }
	if (i == 1) { return vec3(-0.005, 0.0, -0.14); }
	if (i == 2) { return vec3(0.055, 0.040, -0.28); }
	if (i == 3) { return vec3(0.22, 0.060, -0.46); }
	if (i == 4) { return vec3(0.43, 0.020, -0.52); }
	if (i == 5) { return vec3(0.72, 0.020, -0.52); }
	if (i == 6) { return vec3(0.98, -0.015, -0.44); }
	return vec3(1.19, -0.060, -0.39);
}

struct WickPath { vec3 p; vec3 t; };

WickPath laid(float s) {
	float q = clamp(s, 0.0, 1.0) * 7.0;
	int i = min(6, int(floor(q)));
	float t = q - float(i);
	vec3 a = knot(max(0, i - 1));
	vec3 b = knot(i);
	vec3 c = knot(i + 1);
	vec3 d = knot(min(7, i + 2));
	vec3 v = 2.0 * a - 5.0 * b + 4.0 * c - d;
	vec3 w = -a + 3.0 * b - 3.0 * c + d;
	WickPath path;
	path.p = 0.5 * (2.0 * b + (-a + c) * t + v * t * t + w * t * t * t);
	path.t = normalize((-a + c) + 2.0 * v * t + 3.0 * w * t * t);
	return path;
}

float strip_width(float s) {
	float e = smoothstep(0.0, 0.055, min(s, 1.0 - s));
	return 0.068 * (0.90 + 0.10 * sin(7.8539816 * s) + 0.05 * sin(23.0 * s)) * mix(0.78, 1.0, e);
}

void vertex() {
	float s = UV.x;
	float f = clamp(unfold, 0.0, 1.0);
	vec3 p;
	vec3 t;
	vec3 side;
	if (s <= f || f >= 0.99999) {
		WickPath path = laid(s);
		p = path.p;
		t = path.t;
		side = normalize(cross(vec3(0.0, 1.0, 0.0), t));
	} else {
		WickPath base = laid(f);
		vec3 forward = normalize(vec3(base.t.x, 0.0, base.t.z));
		side = normalize(cross(vec3(0.0, 1.0, 0.0), forward));
		float outer = sqrt(0.024 * 0.024 + 0.044 * 1.55766 * (1.0 - f) / 3.14159265);
		float q = (s - f) / (1.0 - f);
		float r = sqrt(max(0.024 * 0.024, outer * outer - q * (outer * outer - 0.024 * 0.024)));
		float b = 0.044 / 6.2831853;
		float a = (outer - r) / b;
		p = base.p + forward * (r * sin(a)) + vec3(0.0, outer - r * cos(a), 0.0);
		t = normalize(forward * (r * cos(a) - b * sin(a)) + vec3(0.0, r * sin(a) + b * cos(a), 0.0));
	}
	vec3 n = normalize(cross(t, side));
	float h = UV2.x;
	if (h > 0.0 && f < 0.999) {
		h *= mix(1.0, 0.30, smoothstep(f - 0.012, f + 0.012, s));
	}
	vec3 local_n = NORMAL;
	VERTEX = p + side * (UV.y * strip_width(s)) + n * h;
	NORMAL = normalize(t * local_n.x + side * local_n.y + n * local_n.z);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	strip_uv = UV;
	tissue = UV2.y;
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
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float s = strip_uv.x;
	float u = strip_uv.y;
	float travel = direction > 0 ? s : (direction < 0 ? 1.0 - s : abs(s - 0.5) * 2.0);
	float damp = smoothstep(0.0, 0.035, wet) * (1.0 - smoothstep(wet - 0.025, wet + 0.012, travel))
		* smoothstep(0.90, 1.0, unfold);
	float d = (travel - wet) * 26.0;
	float front = exp(-d * d) * smoothstep(0.0, 0.04, wet) * smoothstep(0.90, 1.0, unfold);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	vec3 dye = COLOR.rgb;
	float rough = 0.78;
	float spec = 0.23;
	float height = 0.0;
	if (tissue < 0.12) {
		vec2 q = vec2(s * 290.0, u * 11.0);
		float coarse = grain_noise(q * 0.24);
		float small = grain_noise(q);
		float fine = 1.0 - smoothstep(0.035, 0.18, length(fwidth(q)));
		dye *= 0.81 + 0.30 * coarse + 0.16 * (small - 0.5) * fine;
		height = 0.00065 * coarse + 0.00032 * small * fine;
		rough = mix(0.80, 0.28, damp);
		spec = mix(0.24, 0.65, damp);
	} else if (tissue < 0.36) {
		float fibre = 0.5 + 0.5 * sin(u * 74.0 + grain_noise(vec2(s * 21.0, u * 3.0)) * 6.0);
		dye *= 0.78 + 0.27 * fibre;
		height = 0.00035 * fibre;
		rough = 0.93;
	} else if (tissue < 0.64) {
		dye *= 0.94 + 0.08 * grain_noise(vec2(s * 120.0, u * 7.0));
		rough = mix(0.64, 0.28, damp);
		spec = mix(0.31, 0.68, damp);
	} else if (tissue < 0.86) {
		rough = 0.88;
	} else {
		if (damp < 0.22) { discard; }
		dye = mix(dye, vec3(0.36, 0.53, 0.30), 0.16);
		rough = 0.13;
		spec = 0.82;
	}
	if (tissue < 0.64) {
		dye *= mix(vec3(1.0), vec3(0.72, 0.84, 0.75), damp);
		float shimmer = 0.64 + 0.36 * sin(s * 160.0 - phase * 4.0 + u * 3.0);
		dye += vec3(0.18, 0.25, 0.12) * front * shimmer;
	}
	vec3 tint = season == 0 ? vec3(1.03, 1.03, 0.95) : (season == 1 ? vec3(0.94, 1.01, 0.94) :
		(season == 2 ? vec3(1.10, 0.87, 0.66) : vec3(0.86, 0.95, 1.04)));
	dye *= tint;
	if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.94, 0.67) * (tissue < 0.64 ? 0.16 : 0.035);
	EMISSION = dye * (0.015 + 0.025 * edge);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
