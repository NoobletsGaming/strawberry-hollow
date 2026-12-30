shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 honey : source_color = vec4(0.75, 0.43, 0.10, 1.0);
uniform vec4 cocoa : source_color = vec4(0.27, 0.13, 0.06, 1.0);
varying vec3 p;

void vertex() { p = VERTEX; }

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(41.31, 289.17))) * 4375.31);
}

float nap(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	float band_at = p.z + 0.43 * p.y - 1.36 * p.x * p.x;
	float feather = 0.0040 + 0.5 * fwidth(band_at);
	float band = smoothstep(-0.053 - feather, -0.053 + feather, band_at);
	band *= 1.0 - smoothstep(0.005 - feather, 0.005 + feather, band_at);
	band += 1.0 - smoothstep(-0.094 - feather, -0.094 + feather, band_at);
	vec3 coat = mix(cocoa.rgb, honey.rgb, clamp(band, 0.0, 1.0));
	vec2 q = vec2(p.z + 0.24 * p.y, p.x - 0.37 * p.y);
	float broad = nap(q * vec2(85.0, 130.0));
	float detail = 1.0 - smoothstep(0.25, 1.25, length(fwidth(q) * vec2(1250.0, 750.0)));
	float strand = nap(q * vec2(1250.0, 750.0));
	ALBEDO = coat * (0.82 + 0.25 * broad) * (1.0 + 0.23 * (strand - 0.5) * detail);
	ROUGHNESS = 0.87;
	SPECULAR = 0.18;
	RIM = 0.12;
	RIM_TINT = 0.30;
}
