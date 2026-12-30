shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying vec3 world_p;
varying vec2 blade_uv;

void vertex() {
	// Every part of a plant shares the same displacement at a given height.
	// The root remains buried as the upper fronds lean in the woodland air.
	vec3 root = MODEL_MATRIX[3].xyz;
	float wind = sin(TIME * 0.83 + root.x * 0.74 + root.z * 0.51);
	float bend = smoothstep(0.03, 0.78, VERTEX.y);
	VERTEX.xz += vec2(0.010, 0.004) * wind * bend;
	// Sink each distant plant into its root before its sector is culled.
	float distance_to_eye = length(root - CAMERA_POSITION_WORLD);
	float retreat = smoothstep(17.0, 19.0, distance_to_eye);
	VERTEX = mix(VERTEX, vec3(0.0, -0.040, 0.0), retreat * 0.9999);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	blade_uv = UV;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float tissue = COLOR.a;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	vec3 dye = COLOR.rgb * season_tint;
	float rough = 0.78;
	float transmission = 0.04;
	if (tissue < 0.12) {
		float across = abs(blade_uv.x);
		float rib = 1.0 - smoothstep(0.018, 0.085, across);
		float phase = abs(fract((blade_uv.y - 0.20 * across - 0.05 * across * across) * 5.0 + 0.5) - 0.5);
		float vein = (1.0 - smoothstep(0.018, 0.08, phase)) * smoothstep(0.07, 0.27, across);
		float detail = 1.0 - smoothstep(0.03, 0.20, length(fwidth(blade_uv)));
		dye *= 1.0 + detail * (0.19 * rib + 0.10 * vein);
		if (!FRONT_FACING) { dye *= vec3(0.88, 1.04, 0.87); }
		rough = 0.55;
		transmission = 0.15 + 0.07 * edge;
	} else if (tissue > 0.39 && tissue < 0.64) {
		float fold = 1.0 - smoothstep(0.02, 0.22, abs(blade_uv.x));
		float detail = 1.0 - smoothstep(0.05, 0.24, length(fwidth(blade_uv)));
		dye *= 0.96 + 0.08 * fold * detail;
		if (!FRONT_FACING) { dye *= vec3(1.01, 0.94, 0.87); }
		rough = 0.53;
		transmission = 0.18 + 0.05 * edge;
	} else if (tissue > 0.70) {
		rough = 0.62;
		transmission = 0.06;
	}
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.94, 0.74) * transmission;
	ROUGHNESS = rough;
	SPECULAR = 0.27;
}
