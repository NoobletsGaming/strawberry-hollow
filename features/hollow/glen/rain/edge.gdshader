shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 world_p;
varying vec2 tissue_uv;
varying float local_height;

void vertex() {
	// The buried roots never move. The high tips respond together to a breeze.
	vec3 root = MODEL_MATRIX[3].xyz;
	float breeze = sin(TIME * 0.91 + root.x * 1.13 + root.z * 0.68);
	float ripple = 0.72 + 0.28 * sin(TIME * 1.67 + root.z * 2.6);
	VERTEX.xz += vec2(0.0040, 0.0016) * breeze * ripple * smoothstep(0.018, 0.23, VERTEX.y);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tissue_uv = UV;
	local_height = VERTEX.y;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float tissue = COLOR.a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	vec3 dye = COLOR.rgb;
	float rough = 0.65;
	float transmit = 0.04;
	if (tissue < 0.12) {
		// The central rib and curved side veins soften as they recede.
		float x = abs(tissue_uv.x);
		float t = clamp(tissue_uv.y, 0.0, 1.0);
		float rib = 1.0 - smoothstep(0.025, 0.080, x);
		float wave = abs(fract(t * 5.0 - 0.72 * x + 0.24 * x * x) - 0.5);
		float veins = (1.0 - smoothstep(0.025, 0.085, wave)) * smoothstep(0.06, 0.28, x);
		float fine = 1.0 - smoothstep(0.025, 0.15, length(fwidth(tissue_uv)));
		float crescent = 1.0 - smoothstep(0.025, 0.070, abs(t - 0.64 + 0.21 * x));
		dye *= 0.89 + 0.15 * grain_noise(world_p.xz * 65.0 + world_p.y * 13.0);
		dye *= 1.0 + (0.19 * rib + 0.07 * veins + 0.13 * crescent) * fine;
		if (!FRONT_FACING) { dye *= vec3(1.06, 0.98, 0.77); }
		rough = 0.48;
		transmit = 0.13 + 0.08 * rim;
	} else if (tissue < 0.36) {
		dye *= 0.88 + 0.17 * grain_noise(world_p.xz * 94.0 + world_p.y * 19.0);
		rough = 0.66;
	} else if (tissue < 0.64) {
		// Warm translucent petal edges and faint, lengthwise fibres.
		float x = abs(tissue_uv.x);
		float t = clamp(tissue_uv.y, 0.0, 1.0);
		float detail = 1.0 - smoothstep(0.03, 0.17, length(fwidth(tissue_uv)));
		float vein = pow(max(0.0, cos(x * 19.0 + t * 2.1)), 12.0);
		dye *= 0.96 + (0.055 * vein + 0.055 * (1.0 - x)) * detail;
		dye *= mix(vec3(1.05, 0.90, 0.79), vec3(1.0), smoothstep(0.10, 0.65, t));
		if (!FRONT_FACING) { dye *= vec3(1.05, 0.91, 0.80); }
		rough = 0.51;
		transmit = 0.18 + 0.11 * rim;
	} else if (tissue < 0.85) {
		rough = 0.56;
		transmit = 0.08;
	} else {
		float grit = grain_noise(world_p.xz * 130.0 + world_p.y * 37.0);
		dye *= 0.85 + 0.22 * grit;
		rough = 0.82;
	}
	vec3 tint = season == 0 ? vec3(1.02, 1.03, 0.97) :
		(season == 1 ? vec3(0.96, 1.01, 0.95) :
		(season == 2 ? vec3(1.09, 0.91, 0.75) : vec3(0.89, 0.97, 1.03)));
	dye *= tint * mix(0.77, 1.0, smoothstep(-0.012, 0.067, local_height));
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.90, 0.66) * transmit;
	ROUGHNESS = rough;
	SPECULAR = 0.29;
}
