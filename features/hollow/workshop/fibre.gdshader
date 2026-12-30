shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/workshop/loom_gap.gdshaderinc"

// Warp threads have a negative value. The weft is exposed as the shuttle
// travels across each pair of rows, including on the backs of the ribbons.
uniform float completion : hint_range(0.0, 1.01) = 1.01;

void fragment() {
	if (UV2.x > completion) { discard; }
	if (sight_enabled && loom_gap(loom_point, INV_VIEW_MATRIX[3].xyz, FRAGCOORD.xy)) discard;
	float twist = UV.y * 31.0 + 0.65 * sin(UV.x * 14.0 + UV.y * 4.0);
	float fine = 1.0 - smoothstep(0.07, 0.27, fwidth(twist));
	float hairs = 0.5 + 0.5 * sin(twist * 6.28318);
	float grain = 0.5 + 0.5 * sin(UV.x * 57.0 + sin(UV.y * 17.0));
	ALBEDO = COLOR.rgb * (0.94 + 0.08 * grain + 0.10 * (hairs - 0.5) * fine);
	ROUGHNESS = 0.86;
	SPECULAR = 0.13;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
