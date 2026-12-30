shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying vec3 world_p;
varying vec2 tissue_uv;

void vertex() {
	// Keep the stems rooted while the tips answer the same woodland breeze.
	vec3 root = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 0.87 + root.x * 0.97 + root.z * 0.67);
	VERTEX.xz += vec2(0.009, 0.003) * sway * smoothstep(0.03, 0.70, VERTEX.y);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tissue_uv = UV;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 dye = COLOR.rgb * season_tint;
	float rough = 0.63;
	float glow = 0.012;
	if (kind < 0.12) {
		float x = abs(tissue_uv.x);
		float t = clamp(tissue_uv.y, 0.0, 1.0);
		float rib = 1.0 - smoothstep(0.018, 0.075, x);
		float curve = abs(fract((t - 0.19 * x - 0.04 * x * x) * 4.5 + 0.5) - 0.5);
		float veins = (1.0 - smoothstep(0.018, 0.075, curve)) * smoothstep(0.06, 0.24, x);
		float fine = 1.0 - smoothstep(0.03, 0.18, length(fwidth(tissue_uv)));
		dye *= 1.0 + fine * (0.17 * rib + 0.10 * veins);
		if (!FRONT_FACING) { dye *= vec3(0.87, 1.04, 0.89); }
		glow = 0.024 + 0.032 * edge;
		rough = 0.54;
	} else if (kind < 0.36) {
		rough = 0.69;
	} else if (kind < 0.64) {
		float rib = 1.0 - smoothstep(0.02, 0.19, abs(tissue_uv.x));
		dye *= 0.96 + 0.07 * rib;
		if (!FRONT_FACING) { dye *= vec3(1.03, 0.94, 0.83); }
		glow = 0.040 + 0.052 * edge;
		rough = 0.52;
	}
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.93, 0.72) * (kind < 0.64 ? 0.14 : 0.04);
	EMISSION = dye * glow;
	ROUGHNESS = rough;
	SPECULAR = 0.28;
}
