shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 world_p;
varying vec2 brush_uv;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float breeze = sin(TIME * 0.82 + p.x * 1.23 + p.z * 0.71);
	float flutter = 0.75 + 0.25 * sin(TIME * 1.39 + p.z * 2.7);
	// Pads and buried roots have zero weight.
	VERTEX.xz += vec2(0.0023, 0.0009) * breeze * flutter * UV2.x;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	brush_uv = UV;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float tissue = COLOR.a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	vec3 dye = COLOR.rgb;
	float rough = 0.90;
	float transmit = 0.035;
	if (tissue < 0.20) {
		// A soft bed of short, interlaced fibres on the moss cushions.
		vec2 p = world_p.xz + vec2(0.67, -0.48) * world_p.y;
		float cloud = grain_noise(p * 13.0 + vec2(3.7, 9.1));
		float fleck = grain_noise(p * 71.0 + 2.0 * cloud);
		float fine = 1.0 - smoothstep(0.001, 0.006, length(fwidth(p)));
		float fibre = grain_noise(vec2(p.x * 185.0 + p.y * 73.0, p.y * 52.0) + fleck);
		dye *= 0.88 + 0.17 * cloud + 0.10 * (fleck - 0.5) + 0.12 * (fibre - 0.5) * fine;
		transmit = 0.045 + 0.025 * rim;
	} else if (tissue < 0.46) {
		dye *= 0.94 + 0.10 * grain_noise(world_p.xz * 104.0 + world_p.y * 31.0);
		rough = 0.78;
		transmit = 0.09 + 0.045 * rim;
	} else if (tissue < 0.68) {
		float x = abs(brush_uv.x);
		float rib = 1.0 - smoothstep(0.035, 0.12, x);
		float detail = 1.0 - smoothstep(0.03, 0.16, length(fwidth(brush_uv)));
		dye *= 0.95 + 0.12 * rib * detail;
		rough = 0.57;
		transmit = 0.13 + 0.07 * rim;
	} else if (tissue < 0.90) {
		float x = abs(brush_uv.x);
		float t = clamp(brush_uv.y, 0.0, 1.0);
		float detail = 1.0 - smoothstep(0.025, 0.16, length(fwidth(brush_uv)));
		float vein = pow(max(0.0, cos(19.0 * x + 2.0 * t)), 12.0);
		dye *= 0.96 + (0.055 * vein + 0.04 * (1.0 - x)) * detail;
		dye *= mix(vec3(1.04, 0.90, 0.78), vec3(1.0), smoothstep(0.05, 0.70, t));
		if (!FRONT_FACING) { dye *= vec3(1.04, 0.93, 0.83); }
		rough = 0.52;
		transmit = 0.20 + 0.10 * rim;
	} else {
		rough = 0.66;
		transmit = 0.09;
	}
	vec3 season_tint = season == 0 ? vec3(1.03, 1.03, 0.97) :
		(season == 1 ? vec3(0.97, 1.02, 0.96) :
		(season == 2 ? vec3(1.10, 0.94, 0.78) : vec3(0.91, 0.98, 1.03)));
	dye *= season_tint;
	ALBEDO = mix(in_canopy(dye, world_p), dye, 0.24);
	BACKLIGHT = dye * vec3(1.0, 0.89, 0.64) * transmit;
	ROUGHNESS = rough;
	SPECULAR = 0.22;
}
