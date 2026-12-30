shader_type spatial;
render_mode unshaded;

uniform float lit = 1.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	// A thin amber wall surrounds the pale centre of the seed lantern.
	// Slightly uneven bands follow the blown glass as the viewer moves.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float centre = pow(facing, 0.67);
	float ripple = sin(29.0 * local.y + 2.1 * sin(local.x * 11.0 + local.z * 8.0));
	float seam = 0.98 + 0.018 * ripple;
	vec3 glass = mix(vec3(0.60, 0.32, 0.15), vec3(0.91, 0.66, 0.35), centre);
	vec3 fire = mix(vec3(0.75, 0.35, 0.14), vec3(0.99, 0.79, 0.46), centre);
	vec3 ink = mix(glass, fire, lit) * seam;
	ALBEDO = pow(ink, vec3(2.2));
}
