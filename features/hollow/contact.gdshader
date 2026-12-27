shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform float strength = 0.5;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float q = max(1.0 - dot(p,p), 0.0);
	ALBEDO = vec3(0.036, 0.012, 0.026);
	ALPHA = strength * q * q;
}
