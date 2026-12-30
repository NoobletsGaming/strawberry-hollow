// Longitudinal grain and growth rings on the cut ends of the same rod.
void hazel_finish(vec2 coords, vec3 pigment, out vec3 surface, out float roughness, out float specular) {
	if (coords.y < -0.5) {
		vec2 q = vec2(coords.x, -coords.y - 1.0) - vec2(0.43, 0.57);
		float a = atan(q.y, q.x);
		float ring = length(q * vec2(0.91, 1.0)) * 12.0 + 0.19 * sin(a * 3.0) + 0.10 * sin(a * 5.0);
		float line = 0.5 + 0.5 * cos(6.28318 * ring);
		float fine = 1.0 - smoothstep(0.15, 0.65, fwidth(ring));
		surface = pigment * (1.0 - 0.19 * line * fine);
		roughness = 0.90;
		specular = 0.10;
	} else {
		float line = coords.x * 13.0 + 0.33 * sin(coords.y * 9.0 + coords.x * 6.28);
		float grain = 0.5 + 0.5 * cos(6.28318 * line);
		float fine = 1.0 - smoothstep(0.08, 0.40, fwidth(line));
		float broad = 0.5 + 0.5 * sin(coords.x * 25.13 + sin(coords.y * 4.1));
		surface = pigment * (0.92 + 0.12 * broad - 0.13 * grain * fine);
		roughness = 0.87;
		specular = 0.12;
	}
}
