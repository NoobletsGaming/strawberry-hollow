shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool underside = !FRONT_FACING;
	if (underside) { NORMAL = -NORMAL; }
	float rib = 1.0 - smoothstep(0.010, 0.050, abs(UV.x));
	float vein_pos = abs(fract((UV.y - abs(UV.x) * 0.30) * 5.8) - 0.5);
	float veins = (1.0 - smoothstep(0.016, 0.052, vein_pos)) * (1.0 - clamp(abs(UV.x), 0.0, 1.0));
	veins *= 1.0 - smoothstep(0.028, 0.10, fwidth(UV.y));
	float grain = grain_noise(UV * vec2(76.0, 93.0));
	grain = (grain - 0.5) * (1.0 - smoothstep(0.008, 0.035, length(fwidth(UV))));
	vec3 leaf = COLOR.rgb * (1.0 + 0.22 * rib + 0.19 * veins + 0.14 * grain);
	if (underside) { leaf *= vec3(1.13, 1.07, 0.77); }
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = in_canopy(leaf, point);
	EMISSION = leaf * vec3(1.12, 1.02, 0.65) * (0.035 * rim + (underside ? 0.045 : 0.0));
	ROUGHNESS = 0.60;
	SPECULAR = 0.30;
	RIM = 0.20;
}
