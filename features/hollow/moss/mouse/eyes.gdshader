shader_type spatial;
render_mode unshaded;
uniform float sky_light = 1.0;

// A curved amber iris low in each eye and two reflections of the same sky.
void fragment() {
	vec3 n = normalize(NORMAL);
	float iris = smoothstep(0.43, 0.75, length(n.xy + vec2(0.0, 0.08)));
	float edge = 1.0 - smoothstep(0.83, 0.98, length(n.xy));
	vec3 tea = mix(vec3(0.047, 0.018, 0.008), vec3(0.28, 0.115, 0.029), smoothstep(0.0, 0.79, -n.y));
	vec3 eye = mix(vec3(0.017, 0.006, 0.005), tea, iris * edge);
	float gleam = 1.0 - smoothstep(0.105, 0.24, length(n.xy - vec2(-0.25, 0.36)));
	float pin = 1.0 - smoothstep(0.036, 0.109, length(n.xy - vec2(0.29, 0.09)));
	vec3 reflected = vec3(0.12, 0.105, 0.09) * smoothstep(0.12, 0.84, n.y)
		+ vec3(1.0, 0.94, 0.81) * (gleam + 0.67 * pin);
	ALBEDO = eye + sky_light * reflected;
}
