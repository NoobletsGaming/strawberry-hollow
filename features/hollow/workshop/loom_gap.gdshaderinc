// The posts, crossbars, roof and hanging samples form one silhouette. Let
// the walking camera look through a small area around Chibi, leaving the
// rest of the building, its shadow and its bounds intact.
uniform bool sight_enabled = false;
uniform vec3 eye_world;
uniform vec3 feet_world;
varying vec3 loom_point;

void vertex() {
	loom_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

bool loom_gap(vec3 point, vec3 pass_eye, vec2 pixel) {
	// In the shadow pass this is the position of the light, not the walker.
	vec3 between = pass_eye - eye_world;
	if (dot(between, between) > 0.16) return false;
	vec2 ray = feet_world.xz - eye_world.xz;
	vec2 delta = point.xz - eye_world.xz;
	float len2 = dot(ray, ray);
	if (len2 < 0.001) return false;
	float t = dot(delta, ray) / len2;
	if (t <= 0.0 || t >= 1.0) return false;
	float offset = point.y - mix(eye_world.y, feet_world.y, t);
	float dy = max(0.0, offset - 1.08 * t);
	float edge = length(vec3(delta - ray * t, dy)) / (0.36 * t + 0.015);
	float cut = 1.0 - smoothstep(0.82, 1.19, edge);
	float grain = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	return cut > grain;
}
