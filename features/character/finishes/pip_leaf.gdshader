shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 base_color : source_color = vec4(1.0);
varying vec3 leaf_position;

void vertex() {
	leaf_position = VERTEX;
}

void fragment() {
	vec4 leaf = texture(leaf_texture, UV) * base_color;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// The original atlas is a colour ramp. Fine lateral veins follow the
	// direction of the four leaf blades, alongside the native raised midribs.
	float x = abs(leaf_position.x);
	float upper = leaf_position.y - (30.7 + 0.57 * x);
	float lower = leaf_position.y - (30.2 - 0.49 * x);
	float offset = abs(upper) < abs(lower) ? upper : lower;
	float branch_phase = x - abs(offset) * 0.78 - 0.026 * offset * offset;
	float branch_distance = abs(fract(branch_phase * 0.38 + 0.5) - 0.5);
	float branch = 1.0 - smoothstep(0.018, 0.060, branch_distance);
	branch *= smoothstep(0.6, 2.0, abs(offset));
	ALBEDO = mix(leaf.rgb, leaf.rgb * vec3(1.18, 1.13, 0.92), branch * 0.32) * vec3(0.90, 1.0, 0.88);
	ROUGHNESS = 0.55;
	SPECULAR = 0.40;
	BACKLIGHT = ALBEDO * vec3(1.0, 0.97, 0.60) * 0.44;
	EMISSION = leaf.rgb * vec3(1.0, 0.96, 0.54) * edge * 0.018;
	ALPHA = clamp(leaf.a * mix(0.76, 0.93, edge), 0.0, 1.0);
}
