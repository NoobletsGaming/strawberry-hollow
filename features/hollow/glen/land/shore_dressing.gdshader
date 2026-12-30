shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// 0 earth, 1 stone, 2 moss, 3 broken wet glints, 4 roots.
uniform int surface_kind = 0;
uniform vec3 season_tint = vec3(1.0);
varying vec3 local_at;
varying vec3 point;
varying float upness;

void vertex() {
	local_at = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Root ridges are buried underneath. Either winding gives the same
	// upward-facing moss mask on their exposed side.
	upness = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
	if (surface_kind == 0) {
		// Match the underlying ground normal where the bank enters the turf.
		vec3 ground_normal = vec3(UV2.x, sqrt(max(0.0, 1.0 - dot(UV2, UV2))), UV2.y);
		NORMAL = normalize(mix(ground_normal, NORMAL, smoothstep(0.0, 0.16, UV.y)));
	}
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	if (surface_kind == 4) {
		// The circumference is periodic so the grain continues across its seam.
		float angle = UV.x * 6.2831853;
		float around = sin(angle) * 2.7 + cos(angle) * 1.4;
		float knot = grain_noise(vec2(around * 0.82, UV.y * 1.8));
		float grain = grain_noise(vec2(around * 4.6 + knot, UV.y * 3.3));
		float fibre = grain_noise(vec2(around * 12.0 + knot * 1.3, UV.y * 8.0));
		float wood_value = 0.48 * grain + 0.34 * knot + 0.18 * fibre;
		vec3 wood = mix(vec3(0.055, 0.026, 0.012), vec3(0.245, 0.117, 0.045), wood_value);
		float moss_cover = smoothstep(0.18, 0.77, upness + (knot - 0.5) * 0.62);
		vec3 moss = mix(vec3(0.040, 0.076, 0.014), vec3(0.155, 0.211, 0.034),
			0.61 * grain + 0.39 * fibre) * season_tint;
		float water_y = 7.65 - 0.012 * (local_at.z + 48.0);
		float damp = 1.0 - smoothstep(-0.01, 0.18, local_at.y - water_y);
		vec3 colour = mix(wood, moss, moss_cover * 0.82) * (1.0 - damp * 0.20);
		ALBEDO = in_canopy(colour, point);
		ROUGHNESS = mix(0.91, 0.47, damp);
		SPECULAR = mix(0.10, 0.30, damp);
	} else if (surface_kind == 0 || surface_kind == 2) {
		// Match ReachGround at the edge of each patch. This is the same
		// world-space colour field and trail wear as reach_turf.gdshader.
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
		float wear = clamp(COLOR.a, 0.0, 1.0);
		moss = mix(moss, loam, wear * (0.58 + 0.22 * green));
		moss *= (0.95 + 0.50 * fibre + 0.20 * (fleck - 0.5)) * season_tint;
		if (surface_kind == 0) {
			// Only exposed substrate changes colour. The buried edge is turf.
			float exposed = smoothstep(0.0, 0.13, UV.y);
			float wet = (1.0 - smoothstep(-0.05, 0.27, UV.x + (middle - 0.5) * 0.20)) * exposed;
			vec3 silt = mix(vec3(0.046, 0.034, 0.014), vec3(0.135, 0.098, 0.034),
				0.45 * broad + 0.55 * fleck);
			moss = mix(moss, silt, wet * (0.48 + 0.20 * middle));
			// Project the small moss cushions down the face of the bank. A
			// horizontal turf projection alone stretches into long stripes here.
			float scarp = (1.0 - smoothstep(0.50, 0.84, upness)) * exposed;
			vec2 face = vec2(local_at.z * 4.2, local_at.y * 5.1 + local_at.x * 1.3);
			float cushions = grain_noise(face + vec2(middle * 0.6, broad * 0.5));
			float pores = grain_noise(face * 3.2 + cushions * 0.7);
			float growth = smoothstep(0.24, 0.74, 0.67 * cushions + 0.33 * pores);
			float higher = smoothstep(0.015, 0.22, UV.x);
			vec3 green_face = mix(vec3(0.039, 0.069, 0.012), vec3(0.169, 0.234, 0.038), pores);
			vec3 earth_face = mix(vec3(0.044, 0.031, 0.012), vec3(0.135, 0.093, 0.034), cushions);
			vec3 face_colour = mix(earth_face, green_face, growth * (0.38 + 0.62 * higher)) * season_tint;
			moss = mix(moss, face_colour, scarp * 0.74);
			ROUGHNESS = mix(0.95, 0.53, wet);
			SPECULAR = mix(0.09, 0.27, wet);
		} else {
			// UV.y is the distance to the centre of a small moss cushion.
			float cap = (1.0 - smoothstep(0.32, 0.97, UV.y)) * 0.54;
			moss = mix(moss, COLOR.rgb, cap);
			ROUGHNESS = 0.95;
			SPECULAR = 0.09;
		}
		float haze = smoothstep(10.0, 32.0, length(VERTEX));
		ALBEDO = mix(in_canopy(moss, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	} else {
		// Height participates in the projection, keeping grain legible on the slope.
	vec2 q = local_at.xz + local_at.y * vec2(0.69, -0.58);
	float broad = grain_noise(q * 3.8);
	float middle = grain_noise(q * 16.0 + vec2(broad * 0.7));
	float aa = 1.0 - smoothstep(0.012, 0.055, length(fwidth(q)));
	float fine = (grain_noise(q * 82.0) - 0.5) * aa;
	float wet = 1.0 - smoothstep(0.015, 0.26, UV.x + 0.022 * (broad - 0.5));
	vec3 colour = COLOR.rgb * (0.86 + 0.18 * broad + 0.15 * middle + 0.24 * fine);
	if (surface_kind == 1) {
		float seam = abs(sin(local_at.y * 42.0 + 3.4 * broad + 0.7 * middle));
		colour *= 1.0 - 0.06 * aa * (1.0 - smoothstep(0.02, 0.22, seam));
		// The outer rings enter the bank and carry the shadow at the stone's foot.
		colour *= 1.0 - 0.22 * smoothstep(0.56, 0.94, UV.y);
		colour *= 1.0 - 0.18 * wet;
		ROUGHNESS = mix(0.86, 0.43, wet);
		SPECULAR = mix(0.17, 0.32, wet);
	} else if (surface_kind == 3) {
		colour *= 0.72 + 0.28 * sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
		ROUGHNESS = 0.43;
		SPECULAR = 0.30;
	} else {
		colour *= 1.0 - 0.12 * wet;
		ROUGHNESS = mix(0.94, 0.39, wet);
		SPECULAR = mix(0.12, 0.39, wet);
	}
	ALBEDO = in_canopy(colour, point);
	}
}
