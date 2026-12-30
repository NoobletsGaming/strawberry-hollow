shader_type spatial;
render_mode unshaded, cull_back;

// A little inverted window of the clearing. Paint the light in view space
// so the mobile renderer needs neither screen reads nor a reflection probe.
uniform bool pinched = true;

void vertex() {
	float neck = pinched ? smoothstep(0.12, 0.5, VERTEX.y) : 0.0;
	VERTEX.xz *= 1.0 - 0.26 * neck;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - max(0.0, dot(n, VIEW));
	float sky = smoothstep(-0.45, 0.95, n.y);
	vec3 water = mix(vec3(0.035, 0.21, 0.26), vec3(0.36, 0.76, 0.87), sky);
	float pool = 1.0 - smoothstep(0.05, 0.39, length((n.xy - vec2(0.18, -0.58)) * vec2(0.55, 1.45)));
	water = mix(water, vec3(0.67, 0.98, 0.78), pool);
	water = mix(water, vec3(0.73, 0.94, 1.0), smoothstep(0.28, 0.84, edge));
	float spot = 1.0 - smoothstep(0.08, 0.2, length(n.xy - vec2(-0.33, 0.52)));
	float fleck = 1.0 - smoothstep(0.02, 0.08, length(n.xy - vec2(-0.53, 0.25)));
	ALBEDO = mix(water, vec3(1.0, 1.0, 0.94), spot + fleck);
	ALPHA = min(1.0, 0.68 + edge * 0.7 + (spot + fleck + pool) * 0.3);
}
