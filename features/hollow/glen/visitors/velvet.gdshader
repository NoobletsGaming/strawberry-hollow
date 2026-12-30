shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 dye : source_color = vec4(0.65, 0.29, 0.10, 1.0);
varying vec3 local;

void vertex() { local = VERTEX; }

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(47.71, 173.13))) * 4193.52);
}

float nap(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = vec2(local.x + 0.42 * local.z, local.y - 0.31 * local.z);
	float broad = nap(q * 5.0);
	float fine = 1.0 - smoothstep(0.3, 1.3, length(fwidth(q) * vec2(85.0, 130.0)));
	float fibre = nap(q * vec2(85.0, 130.0));
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = dye.rgb * (0.86 + 0.24 * broad) * (1.0 + 0.30 * (fibre - 0.5) * fine);
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
	RIM = 0.42;
	EMISSION = dye.rgb * (0.04 + 0.13 * edge);
}
