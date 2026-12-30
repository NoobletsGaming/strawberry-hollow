// The same four petals occur in the veins of the guide and below the oak.
// Each curved pair shares its base with the opposite leaf.
vec2 violet(vec2 p) {
	vec2 q = abs(p);
	float a = length(q - vec2(.42, -.43)) - .722011;
	float b = length(q.yx - vec2(.42, -.43)) - .722011;
	return vec2(min(a,b), min(abs(a), abs(b)));
}
