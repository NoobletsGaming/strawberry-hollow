shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool underside = !FRONT_FACING;
	if (underside) { NORMAL = -NORMAL; }
	float rib = 1.0 - smoothstep(0.008, 0.048, abs(UV.x));
	float side = abs(fract((UV.y - abs(UV.x) * 0.34) * 5.6) - 0.5);
	float veins = (1.0 - smoothstep(0.016, 0.060, side)) * (1.0 - abs(UV.x));
	veins *= 1.0 - smoothstep(0.03, 0.12, fwidth(UV.y));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 leaf = COLOR.rgb * season_tint * (1.0 + 0.26 * rib + 0.18 * veins);
	if (underside) { leaf *= vec3(1.13, 1.07, 0.77); }
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(leaf, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	EMISSION = leaf * (0.055 * rim + (underside ? 0.045 : 0.012));
	ROUGHNESS = 0.61;
	SPECULAR = 0.30;
	RIM = 0.22;
}
