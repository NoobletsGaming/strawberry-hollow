shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;
varying float tissue;
varying float height;

void vertex() {
	tissue = COLOR.a;
	height = VERTEX.y;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool back = !FRONT_FACING;
	if (back) { NORMAL = -NORMAL; }
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	vec3 dye = COLOR.rgb;
	float rough = 0.59;
	float spec = 0.31;
	float through = 0.26;
	if (tissue > 0.65 && tissue < 0.85) {
		float x = abs(UV.x);
		float t = clamp(UV.y, 0.0, 1.0);
		float rib = 1.0 - smoothstep(0.018, 0.070 + fwidth(x), x);
		float d = abs(fract((t - 0.22 * x) * 4.0 + 0.5) - 0.5);
		float veins = 1.0 - smoothstep(0.020, 0.070 + fwidth(t) * 4.0, d);
		float fine = 1.0 - smoothstep(0.04, 0.18, max(fwidth(x), fwidth(t)));
		dye *= 1.0 + fine * (0.21 * rib + 0.12 * veins * smoothstep(0.06, 0.24, x));
		if (back) { dye *= vec3(1.06, 1.03, 0.84); }
		rough = 0.49;
		through = 0.55;
	} else if (tissue > 0.20 && tissue < 0.34) {
		// A specular bead is opaque to keep tiny overlapping leaves stable.
		dye = mix(dye * vec3(0.77, 0.92, 0.75), vec3(0.88, 0.94, 0.76), 0.48 * rim);
		rough = 0.10;
		spec = 0.78;
		through = 0.06;
	} else {
		float fibre = pow(0.5 + 0.5 * cos(UV.x * 31.4159 + UV.y * 5.0), 4.0);
		dye *= 0.93 + 0.10 * fibre;
	}
	if (tissue > 0.65) {
		dye *= mix(0.66, 1.0, smoothstep(-0.012, 0.075, height));
	}
	ALBEDO = in_canopy(dye, point);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.62) * through;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = dye * (0.015 + rim * (0.035 + through * 0.035));
}
