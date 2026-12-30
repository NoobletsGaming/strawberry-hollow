shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Match ReachGround outside the softly disturbed earth. UV.x is trail wear,
// UV.y is the strength of the soil or footprint. UV2 carries the ground normal.
uniform vec3 season_tint = vec3(1.0);
varying vec3 point;
varying vec2 patch_coord;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	patch_coord = (VERTEX.xz - vec2(71.55, -42.85)) / vec2(1.38, 1.04);
	NORMAL = normalize(vec3(UV2.x, sqrt(max(0.0, 1.0 - dot(UV2, UV2))), UV2.y));
}

void fragment() {
	vec2 q = (point.xz + vec2(0.64, -0.87) * point.y) * 5.0;
	mat2 turn = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float warp = grain_noise(turn * q * 0.34);
	float broad = grain_noise(q * 0.18 + 0.72 * warp);
	float middle = grain_noise(turn * q * 0.72 + 0.57 * broad);
	float fleck = grain_noise(turn * q * 4.6 + 1.4 * middle);
	float fibre = (grain_noise(q * 18.6 + 2.1 * fleck) - 0.5) *
		(1.0 - smoothstep(0.025, 0.12, length(fwidth(q))));
	float green = 0.41 * broad + 0.29 * middle + 0.22 * fleck + 0.08 * warp;
	vec3 moss = mix(vec3(0.028, 0.055, 0.012), vec3(0.205, 0.292, 0.046), green);
	vec3 loam = mix(vec3(0.15, 0.083, 0.032), vec3(0.39, 0.25, 0.098),
		0.55 * middle + 0.45 * fleck);
	moss = mix(moss, loam, clamp(UV.x, 0.0, 1.0) * (0.58 + 0.22 * green));
	float hollow = 1.0 - smoothstep(0.55, 1.08, length(patch_coord)
		+ 0.35 * (middle - 0.5) + 0.24 * (fleck - 0.5));
	moss = mix(moss, loam * vec3(0.62, 0.56, 0.60), hollow);
	float damp = clamp(UV.y, 0.0, 1.0) * (0.78 + 0.22 * middle);
	moss = mix(moss, loam * vec3(0.65, 0.58, 0.52), damp);
	moss *= (0.95 + 0.50 * fibre + 0.20 * (fleck - 0.5)) * season_tint;
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(moss, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	ROUGHNESS = mix(0.95, 0.74, damp);
	SPECULAR = mix(0.09, 0.18, damp);
}
