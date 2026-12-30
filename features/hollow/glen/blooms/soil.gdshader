shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float focus = 0.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float sun = break_light(world * 5.0, TIME);
	float fine = 1.0 - smoothstep(0.008, 0.046, length(fwidth(world.xz)));
	float clods = tuft(world.xz * 10.0) * 0.63 + tuft(world.xz * 24.0) * 0.37;
	float grains = tuft(world.xz * 93.0) * 0.64 + tuft(world.xz * 37.0) * 0.36;
	float crumb = smoothstep(0.68, 0.89, grains) * fine;
	vec3 dye = COLOR.rgb * (0.78 + 0.42 * clods) * (0.88 + 0.24 * mix(0.5, grains, fine));
	dye = mix(dye, dye * vec3(1.23, 1.15, 0.91), crumb * 0.54);
	ALBEDO = underwood(dye, sun);
	EMISSION = dye * (0.023 + focus * 0.014);
	ROUGHNESS = 0.94;
	SPECULAR = 0.13;
}
