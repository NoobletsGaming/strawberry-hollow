shader_type spatial;
render_mode cull_disabled;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 local;

void vertex() { local = VERTEX; }

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Follow the arch, using one continuous projection across the UV cuts.
	float rise = local.y + 0.13 * local.x * local.x;
	vec2 p = vec2(local.x, rise + local.z * 0.65);
	float knot = tuft(p * vec2(1.3, 1.84));
	float stripe = tuft(vec2(p.x * 0.53, p.y * 11.0 + knot * 1.9));
	float grain = tuft(vec2(p.x * 4.0, p.y * 48.0 + knot * 4.0));
	float bark = smoothstep(0.11, 0.87, stripe * 0.63 + knot * 0.27 + grain * 0.10);
	vec3 bark_color = mix(vec3(0.068, 0.031, 0.024), vec3(0.292, 0.138, 0.059), bark);
	float growth = smoothstep(3.36, 4.24, rise + 0.60 * knot + 0.41 * grain - 0.43);
	float shade = 0.54 + 0.46 * smoothstep(2.67, 3.75, rise + knot * 0.38);
	ALBEDO = mix(bark_color, vec3(0.10, 0.16, 0.036) * (0.68 + grain), growth) * shade;
	ROUGHNESS = 0.91;
	SPECULAR = 0.13;
}
