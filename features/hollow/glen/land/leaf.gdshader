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
	float midrib = 1.0 - smoothstep(0.008, 0.045, abs(UV.x));
	float side = abs(fract((UV.y - abs(UV.x) * 0.38) * 5.4) - 0.5);
	float veins = (1.0 - smoothstep(0.015, 0.055, side)) * (1.0 - abs(UV.x));
	veins *= 1.0 - smoothstep(0.035, 0.12, fwidth(UV.y));
	vec3 leaf = COLOR.rgb * season_tint * (1.0 + 0.24 * midrib + 0.15 * veins);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (underside) { leaf *= vec3(1.18, 1.12, 0.76); }
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(leaf, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	EMISSION = leaf * (edge * 0.025 + (underside ? 0.055 : 0.0));
	ROUGHNESS = 0.66;
	SPECULAR = 0.28;
	RIM = 0.19;
}
