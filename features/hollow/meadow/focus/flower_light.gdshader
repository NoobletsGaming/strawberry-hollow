shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Match the living flower's vertex bend, including its contact with Chibi.
uniform vec4 gesture = vec4(0.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.86, 0.49, 1.0);

vec3 turn(vec3 p, vec3 axis, float a) {
	float c = cos(a);
	return p * c + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - c);
}

void vertex() {
	float angle = length(gesture.xy);
	vec3 axis = vec3(gesture.y, 0.0, -gesture.x) / max(0.00001, angle);
	VERTEX = turn(VERTEX, axis, angle * UV2.y);
	NORMAL = turn(NORMAL, axis, angle * UV2.y);
	VERTEX += NORMAL * 0.0008;
}

void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	ALBEDO = tint.rgb;
	ALPHA = strength * (0.11 + 0.52 * edge);
}
