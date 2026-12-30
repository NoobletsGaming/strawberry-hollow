shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 position_in_stone;

void vertex() {
	position_in_stone = VERTEX;
}

void fragment() {
	vec2 p = vec2(position_in_stone.x + 0.34 * position_in_stone.z, position_in_stone.y);
	float wash = tuft(p * 13.0);
	float grit = tuft(p * 63.0 + vec2(wash * 2.0, 0.0));
	float seam = 1.0 - smoothstep(0.015, 0.068, abs(tuft(p * 23.0) - 0.51));
	float fine = 1.0 - smoothstep(0.006, 0.028, length(fwidth(p)));
	ALBEDO = COLOR.rgb * (0.79 + 0.30 * wash + (grit - 0.5) * 0.18 * fine - 0.07 * seam);
	ROUGHNESS = 0.94;
	SPECULAR = 0.10;
}
