shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 local;
varying vec3 here;

void vertex() {
	local = VERTEX;
	here = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec2 p = local.xz + vec2(0.72, 1.18)*local.y;
	vec2 drift = vec2(tuft(p * 3.45),tuft(p * 5.31 + 23.6));
	float broad = tuft(p * 8.0 + drift);
	float fine = tuft(p * 68.0 + drift * 7.55);
	float closeup = 1.0 - smoothstep(0.002, 0.022, length(fwidth(p)));
	float edge = 1.0 - clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0);
	vec3 tint = COLOR.rgb;
	tint *= (0.84 + 0.27 * broad) * (1.0 + (fine-0.5) * 0.50 * closeup);
	tint += vec3(0.092,0.064,0.021) * edge * edge;
	ALBEDO = underwood(tint, break_light(here*5.0,TIME));
	ROUGHNESS = 0.92;
	SPECULAR = 0.14;
}
