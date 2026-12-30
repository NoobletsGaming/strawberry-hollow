shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec3 teal : source_color = vec3(.197,.393,.378);
uniform float written = 1.;

void fragment() {
	// Page space is shared by the kitchen table, the door and the recovery.
	if (UV.y>=written+.00002) {discard;}
	ALBEDO = teal*(.84+.143*COLOR.r+.078*abs(UV.x));
}
