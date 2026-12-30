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
	// Clay on woven panels and the hazel framing share a gentle, uneven
	// finish. Fine marks disappear as the dwelling recedes into the canopy.
	vec2 p = vec2(local.x + 0.73 * local.z, local.y + 0.24 * local.z);
	float broad = tuft(p * 4.2);
	float closeup = 1.0 - smoothstep(0.003, 0.025, length(fwidth(p)));
	float grain = tuft(p * vec2(21.0, 87.0) + broad * 1.2) - 0.5;
	float clay = smoothstep(0.18, 0.40, COLOR.r);
	float wash = tuft(p * vec2(10.0, 17.0));
	float value = 0.91 + 0.14 * broad + 0.055 * clay * wash
		+ closeup * grain * mix(0.11, 0.065, clay);
	ALBEDO = COLOR.rgb * value;
	ROUGHNESS = mix(0.79, 0.93, clay);
	SPECULAR = 0.14;
}
