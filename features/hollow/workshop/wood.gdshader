shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/workshop/hazel_finish.gdshaderinc"

// Circumferential fibres travel along each bent length of hazel.
void fragment() {
	hazel_finish(UV, COLOR.rgb, ALBEDO, ROUGHNESS, SPECULAR);
}
