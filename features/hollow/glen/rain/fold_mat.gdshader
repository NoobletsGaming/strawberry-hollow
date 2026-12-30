shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 world_p;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Vertex alpha identifies wood, raised veins and leaf tissue in the
	// shared mesh. Nothing writes ALPHA, so the desk remains opaque.
	float tissue = COLOR.a;
	vec3 dye = COLOR.rgb;
	float rough = 0.82;
	float transmit = 0.035;
	if (tissue < 0.33) {
		// The grain follows the bent hazel and the wrapped bindings.
		vec2 q = vec2(UV.x * 22.0, UV.y * 3.0);
		float grain = grain_noise(q);
		float fine = 1.0 - smoothstep(0.04, 0.20, length(fwidth(q)));
		float fibre = sin(q.x * 5.0 + grain * 3.0) * fine;
		dye *= 0.87 + 0.20 * grain + 0.035 * fibre;
	} else if (tissue < 0.60) {
		// Quiet, raised midrib and branching veins.
		dye *= 0.96 + 0.07 * grain_noise(UV * vec2(12.0, 7.0));
		rough = 0.64;
		transmit = 0.12;
	} else {
		// UV.x runs from the leaf base to its tip, UV.y across its width.
		// Veins sweep towards the base as they approach the rounded lip.
		float t = clamp(UV.x, 0.0, 1.0);
		float x = abs(UV.y);
		float vein_t = t + 0.030 * x + 0.108 * x * x;
		float cycle = (vein_t - 0.18) / 0.08;
		float vein_d = abs(fract(cycle + 0.5) - 0.5) * 0.08;
		float aa = min(0.012, fwidth(vein_t));
		float vein = 1.0 - smoothstep(0.001, 0.004 + aa, vein_d);
		vein *= smoothstep(0.15, 0.18, vein_t)
			* (1.0 - smoothstep(0.82, 0.85, vein_t));
		// Finer branches lead away from each primary vein and fade at
		// the margin. Filter them before they become smaller than a pixel.
		float within = fract(cycle);
		float branch_x = x - 0.16 * within;
		float branch_d = abs(fract(branch_x / 0.235 + 0.5) - 0.5) * 0.235;
		float branch = 1.0 - smoothstep(0.004, 0.013 + min(0.03, fwidth(branch_x)), branch_d);
		float detail = 1.0 - smoothstep(0.025, 0.13, length(fwidth(UV * vec2(4.0, 1.5))));
		branch *= smoothstep(0.08, 0.24, x) * (1.0 - smoothstep(0.79, 0.98, x))
			* sin(3.14159265 * within) * detail;
		float midrib = 1.0 - smoothstep(0.018, 0.052 + min(0.06, fwidth(x)), x);
		float lip = max(smoothstep(0.82, 1.0, x),
			smoothstep(0.91, 1.0, abs(2.0 * t - 1.0)));
		float underside = 1.0 - smoothstep(0.72, 0.98, tissue);
		float broad = grain_noise(UV * vec2(9.0, 3.5) + vec2(2.3, 8.1));
		float grain = grain_noise(UV * vec2(73.0, 24.0) + broad);
		float grain_filter = 1.0 - smoothstep(0.18, 0.65, length(fwidth(UV * vec2(73.0, 24.0))));
		dye *= 0.93 + 0.12 * broad + 0.045 * (grain - 0.5) * grain_filter;
		dye *= mix(vec3(1.0), vec3(1.08, 1.055, 0.89), lip * 0.65);
		dye *= 1.0 + 0.045 * vein + 0.030 * branch + 0.035 * midrib;
		dye *= mix(vec3(1.0), vec3(0.96, 0.91, 0.78), underside);
		rough = mix(0.56, 0.72, underside);
		transmit = mix(0.17 + 0.07 * lip, 0.11, underside);
	}
	vec3 season_tint = season == 0 ? vec3(1.03, 1.03, 0.97) :
		(season == 1 ? vec3(0.97, 1.02, 0.96) :
		(season == 2 ? vec3(1.10, 0.94, 0.78) : vec3(0.91, 0.98, 1.03)));
	dye *= season_tint;
	ALBEDO = mix(in_canopy(dye, world_p), dye, 0.40);
	BACKLIGHT = dye * vec3(1.0, 0.91, 0.65) * transmit;
	ROUGHNESS = rough;
	SPECULAR = 0.22;
}
