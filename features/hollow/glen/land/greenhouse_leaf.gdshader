shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying vec3 point;
void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool underside = !FRONT_FACING;
	if (underside) { NORMAL = -NORMAL; }
	float u = abs(UV.x);
	float t = UV.y;
	float detail = 1.0 - smoothstep(0.018, 0.095, length(fwidth(UV)));
	float rib = 1.0 - smoothstep(0.009, 0.048, u);
	// Veins leave the midrib at an angle and curve towards the leaf tip.
	float vein_phase = (t - u * 0.32 - u * u * 0.10) * 5.7;
	float vein = 1.0 - smoothstep(0.012, 0.061, abs(fract(vein_phase) - 0.5));
	vein *= 1.0 - smoothstep(0.25, 0.98, u);
	float vein_height = 0.0012 * rib + 0.00045 * vein;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	if (abs(det) > 0.00000001) {
		vec3 grad = sign(det) * (dFdx(vein_height) * r1 + dFdy(vein_height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad * detail);
	}
	vein *= detail;
	float grain = (grain_noise(UV * vec2(43.0, 58.0)) - 0.5) * detail;
	// The rolled lower skin has lower vertex alpha. The material stays opaque.
	float lower_skin = 1.0 - smoothstep(0.44, 0.77, COLOR.a);
	float thin_edge = (1.0 - smoothstep(0.79, 0.90, COLOR.a)) * (1.0 - lower_skin);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 leaf = COLOR.rgb * vec3(0.91, 1.0, 0.91) * season_tint;
	leaf *= 0.91 + 0.13 * grain + 0.20 * rib + 0.19 * vein;
	leaf *= mix(vec3(1.0), vec3(0.88, 0.96, 0.77), lower_skin);
	if (underside) { leaf *= vec3(1.03, 1.04, 0.83); }
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(leaf, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	// A restrained warm transmission helps the curved edge read in shade.
	EMISSION = leaf * vec3(1.13, 1.04, 0.72) *
		(0.025 * rim + 0.065 * thin_edge + 0.030 * lower_skin);
	ROUGHNESS = clamp(0.59 + 0.08 * lower_skin - 0.05 * rib, 0.0, 1.0);
	SPECULAR = 0.27;
	RIM = 0.16;
}
