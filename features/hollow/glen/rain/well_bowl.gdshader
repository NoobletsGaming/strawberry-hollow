shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform bool water_mode = false;
uniform float tilt = 0.0;
uniform float water_level = 0.1;
uniform float phase = 0.0;
uniform int season = 0;
varying vec3 local_p;
varying vec3 world_p;
varying vec2 tex;
varying float profile;

void vertex() {
	if (water_mode) {
		float c = max(0.15, cos(tilt));
		VERTEX.y = (water_level + sin(tilt) * VERTEX.z) / c;
		NORMAL = vec3(0.0, c, -sin(tilt));
	}
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tex = UV;
	profile = UV2.x;
}

float stroke(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

// One flower and the two little raindrops between it and its neighbour.
float carving(vec2 q, float aa) {
	float r = length(q);
	float a = atan(q.y, q.x + 0.00001);
	float petal = stroke(r - (0.235 + 0.062 * cos(5.0 * a)), 0.018, aa);
	float middle = 1.0 - smoothstep(0.041, 0.041 + aa, r);
	float veins = stroke(sin(5.0 * a) * r, 0.009, aa)
		* smoothstep(0.07, 0.12, r) * (1.0 - smoothstep(0.17, 0.22, r));
	vec2 drop = vec2(abs(q.x) - 0.43, q.y - 0.43);
	float teardrop = length(vec2(drop.x * (1.0 + 3.0 * max(drop.y, 0.0)), drop.y * 0.74));
	float rain = stroke(teardrop - 0.083, 0.018, aa);
	float dotlet = 1.0 - smoothstep(0.025, 0.025 + aa, length(vec2(drop.x, q.y - 0.18)));
	return max(max(petal, middle), max(veins * 0.65, max(rain, dotlet)));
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

// Inner wall radius at an unpinched profile height. The spout expansion is
// applied below, matching the clay mesh. The small inset avoids a wet seam.
float inner_radius(float y) {
	if (y < 0.044) { return 0.0; }
	if (y < 0.046) { return mix(0.0001, 0.050, (y - 0.044) / 0.002); }
	if (y < 0.054) { return mix(0.050, 0.080, (y - 0.046) / 0.008); }
	if (y < 0.072) { return mix(0.080, 0.106, (y - 0.054) / 0.018); }
	if (y < 0.092) { return mix(0.106, 0.127, (y - 0.072) / 0.020); }
	if (y < 0.119) { return mix(0.127, 0.145, (y - 0.092) / 0.027); }
	if (y < 0.149) { return mix(0.145, 0.157, (y - 0.119) / 0.030); }
	if (y < 0.177) { return mix(0.157, 0.165, (y - 0.149) / 0.028); }
	if (y < 0.197) { return mix(0.165, 0.169, (y - 0.177) / 0.020); }
	if (y < 0.207) { return mix(0.169, 0.170, (y - 0.197) / 0.010); }
	if (y < 0.212) { return mix(0.170, 0.174, (y - 0.207) / 0.005); }
	return mix(0.174, 0.180, clamp((y - 0.212) / 0.002, 0.0, 1.0));
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	if (water_mode) {
		float r = length(local_p.xz);
		float spout = pow(max(0.0, -local_p.z / max(r, 0.00001)), 24.0);
		float y = local_p.y;
		for (int i = 0; i < 3; i++) { y = local_p.y + 0.012 * spout * smoothstep(0.160, 0.212, y); }
		float inside = inner_radius(y) + 0.043 * spout * smoothstep(0.120, 0.205, y);
		if (y < 0.044 || y > 0.214 || r > inside - 0.0004) { discard; }
		float shore = 1.0 - smoothstep(0.001, 0.007, inside - r);
		float ripple = sin(local_p.x * 78.0 + local_p.z * 31.0 + phase * 2.0)
			* sin(local_p.z * 63.0 - local_p.x * 22.0 - phase * 1.3);
		float fleck = grain_noise(local_p.xz * 32.0 + vec2(phase * 0.035, 0.0));
		vec3 water = mix(vec3(0.007, 0.086, 0.12), vec3(0.12, 0.32, 0.28), .17+.71*smoothstep(0.05,1.0,fleck+0.077*ripple));
		water += vec3(0.27,0.36,0.31) * smoothstep(0.92,1.15,ripple+0.24*fleck) * smoothstep(0.50,0.94,r / max(inside,0.001));
		water += vec3(0.12, 0.16, 0.09) * shore * 0.34 + vec3(0.11, 0.16, 0.12) * rim * 0.25;
		NORMAL = relief_normal(NORMAL, VERTEX, 0.00013 * ripple);
		ALBEDO = in_canopy(water, world_p);
		ROUGHNESS = 0.71;
		SPECULAR = 0.0;
		EMISSION = water * 0.018;
	} else {
		vec3 dye = COLOR.rgb;
		float rough = 0.30;
		float metal = 0.05;
		float height = 0.0;
		if (profile >= 7.0 && profile < 16.0) {
			// The repeated flowers are cut into the outer glaze, with a narrow
			// light-catching edge on the lower side of each cut.
			vec2 q = vec2(fract(tex.x * 8.0 + 0.5) - 0.5, (tex.y - 0.118) / 0.100);
			float aa = max(0.004, min(0.13, length(fwidth(q)) * 0.55));
			float cut = carving(q, aa);
			float light = max(0.0, carving(q + vec2(0.0, 0.038), aa) - cut);
			float gate = smoothstep(0.050, 0.063, tex.y) * (1.0 - smoothstep(0.171, 0.185, tex.y));
			cut *= gate;
			light *= gate;
			dye *= 1.0 - 0.34 * cut;
			dye += vec3(0.11, 0.095, 0.052) * light * 0.60;
			height = -0.00095 * cut + 0.00015 * light;
			rough = 0.29 + 0.14 * cut;
		} else if (profile >= 0.0 && profile < 7.0) {
			// Unglazed foot, with the fine rings left by the potter's wheel.
			float wheel = sin(tex.y * 1280.0 + grain_noise(local_p.xz * 70.0) * 0.7);
			dye *= 0.91 + 0.07 * wheel;
			height = wheel * 0.00008;
			rough = 0.79;
		} else if (profile >= 16.0 && profile <= 23.0) {
			rough = 0.19;
			metal = 0.09;
		} else if (profile > 23.0) {
			// The inner glaze is polished where water has stood.
			dye *= 0.94 + 0.09 * grain_noise(local_p.xz * 24.0);
			rough = 0.21;
		} else if (profile < -1.5 && profile > -2.5) {
			rough = 0.36;
			metal = 0.36;
		} else if (profile < -2.5) {
			rough = 0.12;
			metal = 0.10;
		}
		float grain = grain_noise(local_p.xz * 83.0 + local_p.y * 18.0);
		float fine = 1.0 - smoothstep(0.025, 0.15, length(fwidth(local_p.xz * 180.0)));
		dye *= 0.93 + 0.12 * grain + 0.035 * (grain_noise(local_p.xz * 240.0) - 0.5) * fine;
		vec3 tint = season == 0 ? vec3(1.02, 1.02, 0.96) : (season == 1 ? vec3(0.96, 1.02, 0.98) :
			(season == 2 ? vec3(1.07, 0.94, 0.82) : vec3(0.89, 0.96, 1.04)));
		dye *= tint;
		if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
		ALBEDO = in_canopy(dye, world_p);
		ROUGHNESS = rough;
		METALLIC = metal;
		SPECULAR = 0.57;
		EMISSION = dye * (0.009 + rim * 0.019);
	}
}
