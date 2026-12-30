shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 start_point;
uniform vec3 end_point;
uniform float half_width = 0.49;
uniform vec2 growth = vec2(1.0);
uniform float elapsed = 0.0;
varying vec3 point;

vec3 centre(float t, float strand) {
	float a = t * 12.5663706 + strand * 2.0943951;
	vec3 p = mix(start_point, end_point, t);
	p.y += -0.045 * sin(3.14159265 * t) - 0.136 + sin(a) * 0.075;
	p.z += cos(a) * half_width * 0.63;
	return p;
}

void vertex() {
	// The permanent mesh uses this same cross-section at full growth.
	float code = floor(COLOR.a * 5.0 + 0.5);
	float strand = floor(code * 0.5);
	float bank = mod(code, 2.0);
	float progress = bank < 0.5 ? growth.x : growth.y;
	float front = bank < 0.5 ? 0.5 * progress : 1.0 - 0.5 * progress;
	float t = bank < 0.5 ? min(UV.y, front) : max(UV.y, front);
	vec3 p = centre(t, strand);
	vec3 tangent = normalize(centre(min(1.0, t + 0.001), strand) -
		centre(max(0.0, t - 0.001), strand));
	vec3 side = normalize(cross(tangent, vec3(0.0, 1.0, 0.0)));
	vec3 up = normalize(cross(tangent, side));
	float a = UV.x * 6.2831853;
	float ridge = 0.95 + 0.045 * cos(3.0 * a + 5.0 * t) + 0.020 * cos(5.0 * a - 3.0 * t);
	float radius = (0.058 + 0.019 * sin(3.14159265 * t)) * ridge;
	float taper = mix(0.26 + 0.74 * smoothstep(0.0, 0.065, abs(t - front)),
		1.0, smoothstep(0.96, 1.0, progress));
	float breeze = sin(3.14159265 * progress) * sin(3.14159265 * t);
	p.y += 0.025 * breeze * sin(elapsed * 1.7 + t * 4.0);
	p.z += 0.045 * breeze * sin(elapsed * 1.7 + t * 4.0);
	VERTEX = p + (side * cos(a) + up * sin(a) * 0.82) * radius * taper;
	NORMAL = normalize(side * cos(a) + up * sin(a) / 0.82);
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float fibre = 0.5 + 0.5 * cos(18.84956 * UV.x + 5.0 * UV.y);
	float thread = 0.5 + 0.5 * cos(94.24778 * UV.x + sin(6.28318 * UV.y) * 1.5 + 14.0 * UV.y);
	float line = (thread * thread - 0.375) * (1.0 - smoothstep(0.007, 0.035, fwidth(UV.x)));
	float edge = 1.0 - max(0.0, dot(NORMAL, VIEW));
	vec3 pigment = COLOR.rgb * (0.95 + 0.07 * fibre + 0.045 * line);
	EMISSION = pigment * (0.014 + 0.046 * edge * edge);
	RIM = 0.14;
	ALBEDO = in_canopy(pigment, point);
	ROUGHNESS = 0.72;
	SPECULAR = 0.28;
}
