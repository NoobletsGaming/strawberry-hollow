shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/workshop/hazel_finish.gdshaderinc"

#include "res://features/hollow/workshop/loom_gap.gdshaderinc"

void fragment() {
	if (sight_enabled && loom_gap(loom_point, INV_VIEW_MATRIX[3].xyz, FRAGCOORD.xy)) discard;
	hazel_finish(UV, COLOR.rgb, ALBEDO, ROUGHNESS, SPECULAR);
}
