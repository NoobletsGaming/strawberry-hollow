shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float woven = 1.0;
uniform float wear = 0.0;
uniform float tug = 0.0;
uniform float moment = 0.0;
uniform vec4 fibre : source_color = vec4(0.33, 0.57, 0.45, 1.0);
uniform vec4 gold : source_color = vec4(0.93, 0.64, 0.25, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(47.17, 113.53))) * 4375.13);
}

void vertex() {
	float tails = max(1.0 - smoothstep(0.0, 0.23, UV.x), smoothstep(0.77, 1.0, UV.x));
	VERTEX.z += wear * tails * (0.003 * sin(moment * 2.2 + UV.x * 6.0) + 0.018 * tug);
}

void fragment() {
	if (UV.x > woven) { discard; }
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 threads = vec2(UV.x * 330.0, UV.y * 24.0);
	float visible = 1.0 - smoothstep(0.3, 1.15, max(fwidth(threads.x), fwidth(threads.y)));
	float over = mod(floor(threads.x) + floor(threads.y), 2.0);
	float warp = cos(6.28318 * threads.x);
	float weft = cos(6.28318 * threads.y);
	float weave = mix(warp, weft, over) * visible;
	float edge = smoothstep(0.90, 0.995, abs(UV.y * 2.0 - 1.0));
	float hem = (1.0 - smoothstep(0.003, 0.007, abs(UV.x - 0.038))) +
		(1.0 - smoothstep(0.003, 0.007, abs(UV.x - 0.962)));
	vec3 cloth = mix(fibre.rgb, gold.rgb, 0.20 * edge + 0.14 * hem);
	vec2 dust = vec2(UV.x * 178.0, UV.y * 15.0);
	float fleck = step(0.92, hash(floor(dust))) *
		(1.0 - smoothstep(0.055, 0.17, length(fract(dust) - 0.5)));
	fleck *= 1.0 - smoothstep(0.35, 1.4, max(fwidth(dust.x), fwidth(dust.y)));
	ALBEDO = mix(cloth * (0.94 + 0.105 * weave), gold.rgb, 0.78 * fleck);
	ROUGHNESS = mix(0.94, 0.62, fleck);
	SPECULAR = 0.16;
	RIM = 0.32;
	float edge_light = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = cloth * (0.025 + 0.07 * edge_light) + gold.rgb * fleck * 0.13;
}
