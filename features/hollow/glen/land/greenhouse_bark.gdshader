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
	// Short, gently wandering bark plates rather than continuous stripes.
	float knot = grain_noise(p * vec2(1.6, 1.7));
	float plate = grain_noise(vec2(p.x * 5.1 + 1.45 * knot, p.y * 2.9 + 0.6 * knot));
	float ridge = grain_noise(vec2(p.x * 13.2 + 2.2 * plate, p.y * 6.3 + knot));
	float grain = grain_noise(p * vec2(37.0, 29.0));
	float footprint = length(fwidth(p));
	ridge = mix(0.5, ridge, 1.0 - smoothstep(0.045, 0.16, footprint));
	grain = mix(0.5, grain, 1.0 - smoothstep(0.018, 0.075, footprint));
	float fissure = 1.0 - smoothstep(0.014, 0.065, abs(plate - 0.42));
	float value = smoothstep(0.08, 0.93, 0.41 * plate + 0.26 * ridge + 0.19 * knot + 0.14 * grain);
	vec3 bark = mix(vec3(0.061, 0.028, 0.016), vec3(0.27, 0.13, 0.060), value);
	bark *= 1.0 - 0.23 * fissure;
	float growth = smoothstep(0.24, 0.88, upness + 0.34 * knot - 0.11);
	vec3 moss = mix(vec3(0.037, 0.070, 0.018), vec3(0.16, 0.245, 0.047), 0.6 * ridge + 0.4 * grain);
	vec3 surface = mix(bark, moss, growth * 0.78);
	float height = 0.010 * plate + 0.004 * ridge - 0.002 * fissure;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	if (abs(det) > 0.00000001) {
		vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad);
	}
	float haze = smoothstep(10.0, 32.0, length(VERTEX));
	ALBEDO = mix(in_canopy(surface, point), vec3(0.14, 0.19, 0.10), haze * 0.30);
	ROUGHNESS = 0.91;
	SPECULAR = 0.12;
}
