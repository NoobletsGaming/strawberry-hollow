shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 world_p;
varying vec2 tissue_uv;

void vertex() {
	// The soil contacts stay still. Only the ends of the little stalks move.
	vec3 root = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 0.93 + root.x * 1.1 + root.z * 0.72);
	VERTEX.xz += vec2(0.0045, 0.0018) * sway * smoothstep(0.015, 0.23, VERTEX.y);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tissue_uv = UV;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 dye = COLOR.rgb;
	float rough = 0.62;
	float glow = 0.015;
	if (kind < 0.12) {
		// Paired veins curve out from the folded central rib.
		float x = abs(tissue_uv.x);
		float t = clamp(tissue_uv.y, 0.0, 1.0);
		float rib = 1.0 - smoothstep(0.018, 0.072, x);
		float arc = abs(fract(t * 5.0 - x * 0.72 + x * x * 0.27) - 0.5);
		float veins = (1.0 - smoothstep(0.018, 0.075, arc)) * smoothstep(0.04, 0.22, x);
		float fine = 1.0 - smoothstep(0.035, 0.20, length(fwidth(tissue_uv)));
		float crescent = 1.0 - smoothstep(0.018, 0.055, abs(t - 0.64 + 0.21 * x));
		dye *= 0.92 + 0.11 * grain_noise(world_p.xz * 51.0) + (0.18 * rib + 0.075 * veins + 0.10 * crescent) * fine;
		if (!FRONT_FACING) { dye *= vec3(1.06, 0.99, 0.77); }
		rough = 0.48;
		glow = 0.045 + 0.050 * edge;
	} else if (kind < 0.36) {
		dye *= 0.88 + 0.16 * grain_noise(world_p.xz * 95.0 + world_p.y * 11.0);
		rough = 0.68;
	} else if (kind < 0.64) {
		float rib = 1.0 - smoothstep(0.02, 0.18, abs(tissue_uv.x));
		dye *= 0.95 + 0.07 * rib;
		if (!FRONT_FACING) { dye *= vec3(1.05, 0.88, 0.75); }
		rough = 0.51;
		glow = 0.055 + 0.060 * edge;
	} else if (kind < 0.85) {
		rough = 0.59;
		glow = 0.025;
	} else {
		dye *= 0.90 + 0.18 * grain_noise(world_p.xz * 115.0);
		rough = 0.78;
	}
	vec3 tint = season == 0 ? vec3(1.02, 1.03, 0.96) :
		(season == 1 ? vec3(0.95, 1.01, 0.93) :
		(season == 2 ? vec3(1.10, 0.88, 0.71) : vec3(0.87, 0.96, 1.03)));
	dye *= tint;
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.92, 0.67) * (kind < 0.64 ? 0.15 : 0.04);
	EMISSION = dye * glow;
	ROUGHNESS = rough;
	SPECULAR = 0.29;
}
