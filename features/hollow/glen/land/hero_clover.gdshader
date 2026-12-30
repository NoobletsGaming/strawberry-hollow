shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform bool stem_mode = false;
uniform bool fine_detail = true;
uniform bool dew_mode = false;
uniform float edge_motion = 0.012;
uniform float near_hide = 0.42;
uniform float near_full = 0.95;
uniform vec3 season_tint = vec3(1.0);
varying vec3 point;

void vertex() {
	if (!stem_mode && !dew_mode) {
		float edge = max(smoothstep(0.64, 1.0, abs(UV.x)), smoothstep(0.84, 1.0, UV.y));
		float wave = sin(TIME * 1.12 + VERTEX.x * 0.79 + VERTEX.z * 0.60);
		VERTEX += vec3(0.45, 0.20, -0.22) * edge_motion * edge * wave;
	}
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Opaque screen-door fade keeps the nearest leaves out of the camera.
	float eye = length(VERTEX);
	if (eye < near_full) {
		float coverage = smoothstep(near_hide, near_full, eye);
		float threshold = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (threshold > coverage) { discard; }
	}
	bool backface = !FRONT_FACING;
	if (backface) { NORMAL = -NORMAL; }
	if (dew_mode) {
		vec3 dew = vec3(0.48, 0.63, 0.28);
		ALBEDO = in_canopy(dew, point);
		ROUGHNESS = 0.16;
		SPECULAR = 0.60;
		METALLIC = 0.08;
	} else if (stem_mode) {
		float fibre = pow(0.5 + 0.5 * cos(UV.x * 37.699 + 0.28 * sin(UV.y * 5.0)), 4.0);
		vec3 stem = COLOR.rgb * season_tint * (0.94 + 0.10 * fibre);
		ALBEDO = in_canopy(stem, point);
		ROUGHNESS = 0.54;
		SPECULAR = 0.33;
		EMISSION = stem * 0.012;
	} else {
		float x = abs(UV.x);
		float t = clamp(UV.y, 0.0, 1.0);
		float back = max(1.0 - COLOR.a, backface ? 1.0 : 0.0);
		float aa = max(fwidth(UV.x), 0.001);
		float rib_width = mix(0.040, 0.008, t);
		float rib = 1.0 - smoothstep(rib_width * 0.45, rib_width + aa, x);
		rib *= smoothstep(0.02, 0.13, t) * (1.0 - smoothstep(0.85, 1.0, t));
		float phase = t - 0.19 * pow(x, 0.83) - 0.045 * x * x;
		phase += 0.008 * sin(t * 15.0 + UV.x * 2.5);
		float stripe = abs(fract(phase * 5.4 + 0.5) - 0.5);
		float width = min(0.10, max(fwidth(phase) * 5.4, 0.012));
		float vein = 1.0 - smoothstep(0.020, 0.055 + width, stripe);
		vein *= smoothstep(0.10, 0.23, t) * (1.0 - smoothstep(0.78, 0.98, t));
		vein *= (1.0 - smoothstep(0.025, 0.10, fwidth(t)));
		float fine = 0.5;
		float fine_aa = 0.0;
		if (fine_detail) {
			fine = grain_noise(vec2(UV.x * 67.0, t * 89.0));
			fine_aa = 1.0 - smoothstep(0.006, 0.025, max(fwidth(UV.x), fwidth(t)));
		}
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
		float edge = smoothstep(0.68, 1.0, x);
		vec3 leaf = COLOR.rgb * season_tint * (1.0 + 0.23 * rib + 0.16 * vein + (fine - 0.5) * 0.11 * fine_aa);
		leaf *= mix(vec3(1.0), vec3(1.10, 1.04, 0.80), back * 0.65);
		leaf *= 1.0 + edge * 0.045;
		ALBEDO = in_canopy(leaf, point);
		ROUGHNESS = clamp(0.50 + 0.07 * fine * fine_aa - edge * 0.07 + back * 0.12, 0.38, 0.72);
		SPECULAR = 0.34;
		EMISSION = leaf * (0.015 + 0.060 * rim + 0.025 * back);
		RIM = 0.18;
	}
}
