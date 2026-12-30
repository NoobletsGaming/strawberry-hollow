shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Each scale has its own lengthwise coordinates. The thin veins follow
	// the leaf from the tucked end to its exposed, weathered lip.
	float across = abs(UV.x - 0.5);
	float pixel = max(fwidth(UV.x), fwidth(UV.y));
	float midrib = 1.0 - smoothstep(0.009, 0.020 + pixel, across);
	float branch_phase = fract(UV.y * 4.4 - across * 1.8
		+ 0.055 * sin(across * 9.0));
	float branch = (1.0 - smoothstep(0.012, 0.027 + pixel * 3.0,
		abs(branch_phase - 0.5))) * smoothstep(0.018, 0.09, across)
		* (1.0 - smoothstep(0.31, 0.49, across));
	float lip = (1.0 - smoothstep(0.00, 0.10, UV.y))
		+ 0.32 * smoothstep(0.43, 0.50, across);
	vec2 p = local.xz + local.y * vec2(0.71, 0.23);
	float closeup = 1.0 - smoothstep(0.002, 0.016, length(fwidth(p)));
	float fleck = (tuft(p * 81.0) - 0.5) * closeup;
	vec3 colour = COLOR.rgb * (0.96 + 0.065 * tuft(p * 8.0) + 0.09 * fleck);
	colour *= 1.0 - 0.17 * lip;
	colour = mix(colour, colour * vec3(1.21, 1.15, 0.97),
		0.70 * midrib + 0.30 * branch);
	ALBEDO = colour;
	BACKLIGHT = colour * vec3(0.20, 0.24, 0.075);
	ROUGHNESS = 0.78;
	SPECULAR = 0.16;
}
