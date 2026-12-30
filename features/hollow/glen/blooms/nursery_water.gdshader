shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec2 ripple_center = vec2(0.0);
uniform float ripple_age = 2.0;
varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wave = sin(local_p.z * 44.0 + sin(local_p.x * 21.0) - TIME * 1.4);
	float distance_to_touch = length(local_p.xz - ripple_center);
	float ring_radius = 0.035 + ripple_age * 0.26;
	float d = (distance_to_touch - ring_radius) / 0.014;
	float ring = exp(-d * d);
	ring *= 1.0 - smoothstep(0.12, 1.25, ripple_age);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float sun = break_light(world_p * 5.0, TIME);
	vec3 dye = mix(vec3(0.075, 0.18, 0.115), vec3(0.25, 0.40, 0.24), 0.35 + 0.25 * edge);
	ALBEDO = underwood(dye + vec3(0.10, 0.12, 0.06) * ring + 0.009 * wave, sun);
	ROUGHNESS = 0.17;
	SPECULAR = 0.55;
	ALPHA = 0.58 + 0.16 * edge + 0.12 * ring;
}
