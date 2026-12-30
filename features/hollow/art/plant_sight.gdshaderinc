// Feather only foliage very close to the lens. Leaves stay intact from the
// other side, and the camera can pass a hedge without entering a solid wall.
bool in_plant_sight(vec3 p, vec3 eye, vec3 forward, vec2 pixel) {
	vec3 d = p - eye;
	if (dot(d, d) > 9.0) return false;
	float depth = dot(d, forward);
	if (depth < -0.35 || depth > 2.4) return false;
	float radius = 0.15 + max(depth, 0.0) * 0.45;
	float across = length(d - forward * depth);
	float cover = (1.0 - smoothstep(radius * 0.62, radius + 0.11, across))
		* (1.0 - smoothstep(1.25, 2.4, depth)) * smoothstep(-0.35, 0.04, depth);
	float grain = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	return cover > grain;
}
