shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying float tissue;
varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	tissue = COLOR.a;
	local_p = VERTEX;
	if (tissue > 0.4 && tissue < 0.85) {
		float lift = smoothstep(0.035, 0.62, VERTEX.y);
		float breeze = sin(TIME * 1.35 + dot(MODEL_MATRIX[3].xz, vec2(1.3, 1.9)));
		VERTEX.xz += vec2(0.0045, 0.002) * breeze * lift;
	}
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool under = !FRONT_FACING;
	if (under) { NORMAL = -NORMAL; }
	float sun = break_light(world_p * 5.0, TIME);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.1);
	vec3 c = COLOR.rgb * season_tint;
	float rough = 0.86;
	float through = 0.05;
	if (tissue > 0.90) {
		vec2 q = vec2((local_p.x + 0.7 * local_p.z) * 33.0, local_p.y * 11.0);
		c *= 0.90 + 0.20 * tuft(q + tuft(q * 0.6));
	} else if (tissue > 0.65) {
		float rib = 1.0 - smoothstep(0.015, 0.070, abs(UV.x));
		float vein = 1.0 - smoothstep(0.025, 0.075, abs(fract((UV.y - abs(UV.x) * 0.29) * 5.0) - 0.5));
		vein *= 1.0 - smoothstep(0.03, 0.12, fwidth(UV.y));
		c *= 1.0 + 0.18 * rib + 0.10 * vein;
		if (under) { c *= vec3(1.08, 1.04, 0.83); }
		rough = 0.58;
		through = 0.52;
	} else if (tissue > 0.40) {
		if (under) { c *= vec3(1.08, 0.98, 0.81); }
		rough = 0.64;
		through = 0.62;
	} else if (tissue > 0.15) {
		// A soft, dusty bloom over the bilberries.
		float dust = tuft(local_p.xz * 105.0 + local_p.y * vec2(37.0, 61.0));
		c *= 0.94 + 0.12 * dust;
		rough = 0.70;
		through = 0.18;
	} else {
		c *= 0.87 + 0.23 * tuft(local_p.xz * 54.0);
	}
	ALBEDO = underwood(c, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.92, 0.66) * through;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	EMISSION = c * (0.018 + rim * (0.018 + 0.042 * through));
}
