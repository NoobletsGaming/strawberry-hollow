shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 dye : source_color = vec4(0.64, 0.29, 0.10, 1.0);
uniform vec4 tip : source_color = vec4(0.83, 0.48, 0.21, 1.0);
uniform vec4 cream : source_color = vec4(0.90, 0.73, 0.48, 1.0);
uniform float bib_strength = 0.0;
uniform bool fringe = false;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(47.71, 173.13))) * 4193.52);
}

float nap(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}

void fragment() {
	// Only the tips on the silhouette should break the outline. Close
	// focus makes each raised ribbon on the cheeks look like a spot.
	if (fringe && abs(dot(normalize(NORMAL),normalize(VIEW))) > .245) { discard; }
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 p = local_point;
	vec2 q = vec2(p.x + 0.37 * p.z, p.y - 0.30 * p.z);
	float broad = nap(q * 4.5);
	vec2 frequency = vec2(125.0, 37.0);
	float detail = 1.0 - smoothstep(0.3, 1.2, length(fwidth(q) * frequency));
	float fibre = nap(q * frequency);
	vec2 brushed = vec2((p.x + p.y * p.x * 0.39) * 119.0, p.y * 22.0 + p.z * 8.0);
	float strands = nap(brushed + 1.75 * nap(q * 11.0)) - 0.5;
	float whisker_detail = 1.0 - smoothstep(0.9, 2.2, length(fwidth(brushed)));
	float bib = smoothstep(0.29, 0.67, p.z) * (1.0 - smoothstep(0.46, 0.88, abs(p.x)));
	bib *= 1.0 - smoothstep(0.42, 0.90, p.y);
	vec3 base = mix(dye.rgb, tip.rgb, 0.24 + 0.24 * broad);
	base = mix(base, cream.rgb, bib * bib_strength);
	float shade = 0.53 + 0.47 * smoothstep(-0.92, 0.73, p.y);
	float silk = (fibre - 0.5) * 0.38 * detail + 0.47 * strands * whisker_detail;
	base *= vec3(0.52, 0.53, 0.50) * shade * (1.0 + silk);
	if (fringe) {
		base = pow(max(COLOR.rgb,vec3(0.0)),vec3(2.2)) * .48;
	}
	ALBEDO = base;
	ROUGHNESS = 0.94;
	SPECULAR = 0.13;
	RIM = 0.22;
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	EMISSION = base * (0.025 + 0.08 * edge);
}
