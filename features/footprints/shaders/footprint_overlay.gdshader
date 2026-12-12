shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform int receiver_stamp_count = 0;
uniform vec4 receiver_stamp_pose[16]; // Mesh-local contact position and lateral foot side.
uniform vec4 receiver_stamp_forward[16]; // Mesh-local tangent direction of travel.
uniform vec4 receiver_stamp_normal[16]; // Mesh-local contact surface normal.
uniform vec4 receiver_stamp_style[16]; // Opacity in x.

varying vec3 receiver_local_position;
varying vec3 receiver_local_normal;

#include "res://features/footprints/shaders/footprint_stamps.gdshaderinc"

void vertex() {
	receiver_local_position = VERTEX;
	receiver_local_normal = normalize(NORMAL);
}

void fragment() {
	float footprint_strength = 0.0;
	for (int i = 0; i < receiver_stamp_count; i++) {
		vec3 contact_normal = normalize(receiver_stamp_normal[i].xyz);
		vec3 delta = receiver_local_position - receiver_stamp_pose[i].xyz;
		float plane_distance = dot(delta, contact_normal);
		vec3 surface_delta = delta - contact_normal * plane_distance;
		vec3 forward = normalize(receiver_stamp_forward[i].xyz - contact_normal * dot(receiver_stamp_forward[i].xyz, contact_normal));
		vec3 right = normalize(cross(forward, contact_normal));
		vec2 sole = vec2(dot(surface_delta, right), dot(surface_delta, forward));
		float sole_mask = footprint_sole_mask(sole, receiver_stamp_pose[i].w);
		float facing = smoothstep(0.72, 0.94, dot(normalize(receiver_local_normal), contact_normal));
		float plane = 1.0 - smoothstep(0.012, 0.034, abs(plane_distance));
		float mark = sole_mask * facing * plane * receiver_stamp_style[i].x;
		footprint_strength = max(footprint_strength, mark);
	}
	ALBEDO = vec3(0.18, 0.105, 0.068);
	ALPHA = footprint_strength * 0.48;
}
