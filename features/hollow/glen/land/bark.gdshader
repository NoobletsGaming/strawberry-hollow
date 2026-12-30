shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;
varying float upness;
void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	upness = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 p = vec2(UV.x * 2.4, UV.y);
	float knot = grain_noise(p * vec2(1.2, 0.78));
	float split = grain_noise(vec2(p.x * 5.4 + 1.8 * knot, p.y * 0.81));
	float ridge = grain_noise(vec2(p.x * 14.0 + 2.2 * knot, p.y * 2.9));
	float grain = grain_noise(vec2(p.x * 41.0 + 4.0 * knot, p.y * 12.0));
	float fissure = 1.0 - smoothstep(0.015, 0.074, abs(split - 0.42));
	float value = smoothstep(0.10, 0.91, 0.45 * split + 0.23 * ridge + 0.19 * knot + 0.13 * grain);
	vec3 bark = mix(vec3(0.047, 0.021, 0.014), vec3(0.29, 0.14, 0.065), value);
	bark *= 1.0 - 0.40 * fissure;
	float growth = smoothstep(0.38, 0.87, upness + 0.36 * knot - 0.15);
	vec3 moss = mix(vec3(0.045, 0.084, 0.016), vec3(0.20, 0.29, 0.037), grain);
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(mix(bark, moss, growth * 0.75), point),
		vec3(0.14, 0.19, 0.10), haze * 0.30);
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
}
