shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float flex = 0.0;
varying vec3 here;

void vertex() {
	// A fixed stalk and flexible outer blade, with the veins bent too.
	float u = VERTEX.x / 0.376;
	VERTEX.y += flex * u * u;
	NORMAL.x -= NORMAL.y * 2.0 * flex * u / 0.376;
	NORMAL = normalize(NORMAL);
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float fleck = tuft(here.xz * 4.5 + here.y * 1.2);
	vec3 dye = COLOR.rgb * (0.93 + 0.13 * fleck);
	ALBEDO = underwood(dye, break_light(here * 5.0, TIME));
	BACKLIGHT = 0.36 * dye * vec3(1.0, 0.77, 0.43);
	ROUGHNESS = 0.82;
	SPECULAR = 0.18;
}
