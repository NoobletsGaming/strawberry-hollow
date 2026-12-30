shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec4 paper_tint : source_color = vec4(0.87, 0.77, 0.58, 1.0);
uniform vec4 ink : source_color = vec4(0.48, 0.27, 0.13, 1.0);
uniform vec4 thread_dye : source_color = vec4(0.55, 0.32, 0.18, 1.0);
uniform int line_shape = 0;
uniform int line_marks = 0;
uniform int emblem = 0;
uniform float mend = 0.0;
varying vec3 world_p;
varying vec2 paper_uv;
varying vec2 panel_uv;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paper_uv = UV;
	panel_uv = UV2;
}

// Antialiased narrow lines stay soft at the player's normal distance.
float stroke(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

float little_emblem(vec2 q, int kind, float aa) {
	if (kind == 0) {
		float wave = q.y - 0.20 * sin(q.x * 5.7);
		return max(stroke(wave - 0.25, 0.075, aa), stroke(wave + 0.25, 0.075, aa))
			* (1.0 - smoothstep(0.68, 0.90, abs(q.x)));
	}
	if (kind == 1) {
		float body = length(vec2(q.x * (1.15 + 0.30 * q.y), (q.y + 0.12) * 0.92));
		float cap = stroke(q.y - 0.34 - 0.16 * (1.0 - q.x * q.x), 0.08, aa)
			* (1.0 - smoothstep(0.56, 0.75, abs(q.x)));
		return max(stroke(body - 0.62, 0.075, aa), cap);
	}
	float a = atan(q.y, q.x + 0.00001);
	float r = length(q);
	return max(stroke(r - (0.47 + 0.13 * cos(5.0 * a)), 0.07, aa),
		1.0 - smoothstep(0.13, 0.13 + aa, r));
}

void fragment() {
	bool back = !FRONT_FACING;
	if (back) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 dye = COLOR.rgb;
	float rough = 0.76;
	float metal = 0.0;
	if (kind < 0.12) {
		dye = paper_tint.rgb;
		// Long plant fibres, with fine flecks filtered before they shimmer.
		vec2 q = paper_uv * vec2(410.0, 780.0);
		float fine = 1.0 - smoothstep(0.035, 0.20, length(fwidth(q)));
		float pulp = grain_noise(q * 0.16 + vec2(0.8, 0.0));
		float fibre = grain_noise(q * vec2(0.26, 1.0) + pulp * 0.7);
		dye *= 0.86 + 0.19 * pulp + 0.10 * (fibre - 0.5) * fine;
		if (back) { dye *= vec3(0.93, 0.88, 0.78); }
		float panel = floor(panel_uv.x);
		float t = fract(panel_uv.x) * 2.0;
		float w = panel_uv.y;
		if (panel >= 0.0) {
			// A little baked contact at the creases and turned-over lip.
			float seam = 1.0 - smoothstep(0.0, 0.035, min(w, 1.0 - w));
			float diagonal = 1.0 - smoothstep(0.0, 0.018, abs(t - w));
			dye *= 1.0 - 0.065 * seam - 0.045 * diagonal;
			if (panel == 0.0 || panel == 5.0) {
				float along = panel == 0.0 ? t : 1.0 - t;
				vec2 mark = vec2((along - 0.48) * 3.4, (w - 0.59) * 2.9);
				float r = length(mark);
				float a = atan(mark.y, mark.x + 0.00001);
				float lobes = line_shape == 1 ? 5.0 : (line_shape == 4 ? 7.0 : 6.0);
				float radius = 0.35 + (0.055 + 0.008 * float(line_shape)) * cos(lobes * a);
				float aa = max(0.008, min(0.12, fwidth(r)));
				float flower = stroke(r - radius, 0.032, aa);
				float centre = 1.0 - smoothstep(0.075, 0.075 + aa, r);
				float detail = 0.0;
				if (line_marks == 1 || line_marks == 5) {
					detail = stroke(sin(a * lobes) * r, 0.020, aa) * (1.0 - smoothstep(0.22, 0.29, r));
				} else if (line_marks == 4) {
					detail = (1.0 - smoothstep(0.040, 0.040 + aa, abs(r - 0.23)))
						* smoothstep(0.5, 0.9, cos(a * lobes));
				}
				dye = mix(dye, ink.rgb, clamp(max(flower, max(centre, detail)) * 0.92, 0.0, 1.0));
				vec2 emblem_q = vec2((along - 0.48) * 6.5, (w - 0.22) * 11.0);
				float emblem_line = little_emblem(emblem_q, emblem, max(0.018, min(0.18, length(fwidth(emblem_q)))));
				dye = mix(dye, thread_dye.rgb, emblem_line * 0.86);
			}
		}
	} else if (kind < 0.36) {
		// Layered folded edges are a little warmer than the paper face.
		dye *= 0.91 + 0.13 * grain_noise(paper_uv * 340.0);
		rough = 0.66;
	} else if (kind < 0.64) {
		float twist = 0.5 + 0.5 * sin(paper_uv.x * 37.7 + paper_uv.y * 12.56);
		dye = mix(dye, thread_dye.rgb, 0.72) * (0.91 + 0.12 * twist);
		rough = 0.67;
	} else if (kind < 0.84) {
		metal = 0.48;
		rough = 0.38;
	} else {
		// Each golden repair stitch appears in turn, and can be removed again.
		if (paper_uv.x > mend) { discard; }
		dye *= 0.92 + 0.10 * sin(paper_uv.y * 12.56 + paper_uv.x * 46.0);
		metal = 0.12;
		rough = 0.54;
	}
	ALBEDO = in_canopy(dye, world_p);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.90, 0.70) * (kind < 0.12 ? 0.08 : 0.025);
	EMISSION = dye * (0.012 + 0.024 * edge);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.25;
}
