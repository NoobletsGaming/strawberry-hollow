shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"
varying vec3 point;
varying vec3 route_point;
float ripple(vec2 q, vec2 center, float offset) {
	float age = fract(TIME * 0.20 + offset);
	float r = length(q - center);
	float line = 1.0 - smoothstep(0.012, 0.043, abs(r - age * 0.72));
	return line * (1.0 - age);
}
void vertex() {
	route_point = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = point.xz;
	float a = grain_noise(q * 3.2 + vec2(TIME * 0.11, -TIME * 0.08));
	float b = grain_noise(q * 8.1 + vec2(-TIME * 0.07, TIME * 0.13));
	float lace = 1.0 - smoothstep(0.016, 0.069, abs(a + 0.27 * b - 0.65));
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 water = mix(vec3(0.028, 0.16, 0.14), vec3(0.12, 0.40, 0.32), 0.55 * a + 0.45 * b);
	water += vec3(0.14, 0.20, 0.10) * lace * 0.38;
	float rings = ripple(route_point.xz, vec2(51.2, -34.4), 0.14) +
		ripple(route_point.xz, vec2(52.5, -37.1), 0.47) + ripple(route_point.xz, vec2(53.4, -35.5), 0.78);
	water += vec3(0.19, 0.25, 0.16) * rings * 0.5;
	ALBEDO = in_canopy(mix(water, vec3(0.24, 0.48, 0.42), fresnel * 0.46), point);
	ROUGHNESS = 0.21;
	SPECULAR = 0.78;
}
