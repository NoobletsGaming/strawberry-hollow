shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform bool cushions = false;
uniform vec3 season_tint = vec3(1.0);
uniform float recovered = 0.0;
varying vec3 point;
varying vec3 route_point;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - (a + d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)));
}

void vertex() {
	route_point = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = (point.xz + vec2(0.64, -0.87) * point.y) * 5.0;
	mat2 turn = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float warp = grain_noise(turn * q * 0.34);
	float broad = grain_noise(q * 0.18 + 0.72 * warp);
	float middle = grain_noise(turn * q * 0.72 + 0.57 * broad);
	float fleck = grain_noise(turn * q * 4.6 + 1.4 * middle);
	float fibre = (grain_noise(q * 18.6 + 2.1 * fleck) - 0.5) *
		(1.0 - smoothstep(0.025, 0.12, length(fwidth(q))));
	float green = 0.41 * broad + 0.29 * middle + 0.22 * fleck + 0.08 * warp;
	// The darker damp beds and the warm, dry tips overlap at several scales.
	float velvet = smoothstep(0.15, 0.85, green);
	vec3 moss = mix(vec3(0.032, 0.060, 0.017), vec3(0.166, 0.252, 0.049), velvet);
	moss *= mix(vec3(0.92, 1.01, 0.95), vec3(1.07, 1.02, 0.87), middle);
	float lane_z = -35.4 + 0.20 * sin((route_point.x - 31.5) * 0.75);
	float lane = abs(route_point.z - lane_z + 0.27 * (broad - 0.5));
	float wear = (1.0 - smoothstep(0.33, 1.00, lane)) *
		(1.0 - smoothstep(45.4, 47.4, route_point.x));
	// Small branches off the main walk lead to the two ends of the glen.
	float bend = abs(route_point.x - 44.9 - 0.27 * sin(route_point.z * 0.9));
	float branch = (1.0 - smoothstep(0.12, 0.61, bend)) *
		(1.0 - smoothstep(4.3, 6.0, abs(route_point.z + 35.4)));
	wear = max(wear, branch * 0.55);
	// The north-bank trail becomes visible as the root seal opens.
	vec2 p = route_point.xz;
	float field = segment_distance(p, vec2(47.8, -41.5), vec2(51.5, -41.9));
	field = min(field, segment_distance(p, vec2(51.5, -41.9), vec2(53.5, -41.8)));
	field = min(field, segment_distance(p, vec2(53.5, -41.8), vec2(55.15, -40.8)));
	field = min(field, segment_distance(p, vec2(55.15, -40.8), vec2(55.9, -39.2)));
	field = min(field, segment_distance(p, vec2(55.9, -39.2), vec2(56.1, -37.2)));
	field = min(field, segment_distance(p, vec2(56.1, -37.2), vec2(56.1, -35.4)));
	float path = 1.0 - smoothstep(0.35, 1.06, field + 0.20 * (broad - 0.5));
	wear = max(wear, path * smoothstep(0.35, 0.65, recovered));
	if (route_point.x > 64.0 && route_point.x < 71.0) {
		float dyer = segment_distance(p, vec2(65.50, -36.40), vec2(67.50, -35.40));
		dyer = min(dyer, segment_distance(p, vec2(67.50, -35.40), vec2(70.0, -35.30)));
		wear = max(wear, 1.0 - smoothstep(0.24, 0.98, dyer + 0.08 * sin(p.x * 3.1 + p.y * 2.7)));
	}
	if (cushions) { wear = 0.0; }
	vec3 loam = mix(vec3(0.15, 0.083, 0.032), vec3(0.39, 0.25, 0.098),
		0.55 * middle + 0.45 * fleck);
	moss = mix(moss, loam, wear * (0.58 + 0.22 * green));
	moss *= 0.86 + 0.20 * middle + 0.18 * fleck + 0.47 * fibre;
	moss *= season_tint;
	moss *= mix(vec3(1.0), vec3(1.09, 1.08, 0.94), recovered * 0.18);
	// A small surface gradient catches the light across the moss nap.
	float height = (0.028 * middle + 0.012 * fleck + 0.004 * fibre) * (1.0 - wear * 0.65);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	if (abs(det) > 0.00000001) {
		vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad);
	}
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(moss, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	ROUGHNESS = 0.95;
	SPECULAR = 0.09;
}
