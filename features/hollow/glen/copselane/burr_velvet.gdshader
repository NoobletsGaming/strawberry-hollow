shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 p;

void vertex() {
	p = VERTEX;
}

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(41.37, 117.91))) * 4375.31);
}

float nap(vec2 v) {
	vec2 cell = floor(v);
	vec2 f = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), f.x), f.y);
}

void fragment() {
	// Broad warm and cool patches under the short, brushed down. The fine
	// fibres disappear smoothly before becoming a screen-space shimmer.
	vec2 q = vec2(p.x + 0.53 * p.y, p.z - 0.27 * p.y);
	float cloud = nap(q * 29.0 + vec2(2.3, 5.1));
	float brush = nap(q * vec2(139.0, 54.0) + cloud * 1.1);
	vec2 fine_uv = q * vec2(640.0, 205.0) + brush * 0.65;
	float fine_weight = 1.0 - smoothstep(0.65, 1.85, length(fwidth(fine_uv)));
	float fibre = (nap(fine_uv) - 0.5) * fine_weight;
	vec3 coat = COLOR.rgb * (0.90 + 0.12 * cloud + 0.065 * brush + 0.13 * fibre);
	coat *= mix(vec3(0.98, 1.015, 1.025), vec3(1.025, 1.0, 0.97), cloud);

	// UV2 tags each laid quill. Its local UV follows the shaft, so the
	// fine marks travel with the coat instead of crossing adjacent quills.
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		vec2 shaft_uv = vec2(UV.y * 19.0 + cloud * 1.2, UV.x * 2.8 + brush * 0.2);
		float shaft_weight = 1.0 - smoothstep(0.65, 1.8, length(fwidth(shaft_uv)));
		float shaft = (nap(shaft_uv) - 0.5) * shaft_weight;
		float root = 1.0 - smoothstep(0.01, 0.29, UV.x);
		float edge = smoothstep(0.70, 1.0, abs(UV.y * 2.0 - 1.0));
		coat *= 1.0 + 0.13 * shaft - 0.06 * root - 0.025 * edge;
	}

	// A soft grazing response keeps the short coat velvety in the shade.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float velvet = rim * (0.70 + 0.20 * brush + 0.12 * fibre);
	ALBEDO = coat * (1.0 + 0.12 * velvet);
	BACKLIGHT = coat * vec3(0.44, 0.29, 0.16) * (0.22 + 0.78 * velvet);
	EMISSION = coat * vec3(0.015, 0.010, 0.006) * velvet;
	ROUGHNESS = 0.86 + 0.055 * fibre;
	SPECULAR = 0.16;
}
