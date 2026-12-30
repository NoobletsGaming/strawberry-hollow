shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec4 fabric : source_color = vec4(0.70, 0.34, 0.37, 1.0);
uniform vec4 trim : source_color = vec4(0.25, 0.10, 0.12, 1.0);
uniform vec4 thread_dye : source_color = vec4(0.20, 0.09, 0.11, 1.0);
uniform int emblem = 0;
uniform float weave_shift = 0.0;
uniform float phase = 0.0;
uniform float wind = 0.0;
varying vec3 point;

void vertex() {
	float u = clamp(UV.x, 0.0, 1.0);
	float flap = pow(u, 1.55) * sin(phase - u * 5.1 + UV.y * 1.4);
	VERTEX.z += (0.006 + 0.012 * wind) * flap;
	VERTEX.y -= (0.0015 + 0.002 * wind) * u * u * sin(phase + u * 3.0);
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float oval_d(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float wave_d(vec2 q) {
	float d = 1.0;
	for (int i = 0; i < 3; i++) {
		float y = (float(i) - 1.0) * 0.137 + 0.067 * sin(q.x * 10.0 + 0.4);
		vec2 p = vec2(max(abs(q.x) - 0.248, 0.0), q.y - y);
		d = min(d, length(p) - 0.025);
	}
	return d;
}

float acorn_d(vec2 q) {
	float body = oval_d(q - vec2(0.0, -0.065), vec2(0.146, 0.186));
	float cap = oval_d(q - vec2(0.0, 0.080), vec2(0.207, 0.082));
	float stalk = oval_d(q - vec2(0.0, 0.177), vec2(0.030, 0.060));
	return min(body, min(cap, stalk));
}

float flower_d(vec2 q) {
	float d = length(q) - 0.071;
	for (int i = 0; i < 5; i++) {
		float a = 1.5707963 + 6.2831853 * float(i) / 5.0;
		vec2 axis = vec2(cos(a), sin(a));
		vec2 p = vec2(dot(q, axis) - 0.139, dot(q, vec2(-axis.y, axis.x)));
		d = min(d, oval_d(p, vec2(0.108, 0.061)));
	}
	return d;
}

float emblem_d(vec2 q) {
	return emblem == 0 ? wave_d(q) : (emblem == 1 ? acorn_d(q) : flower_d(q));
}

float mask(float d) {
	float aa = max(fwidth(d), 0.0025);
	return 1.0 - smoothstep(-aa, aa, d);
}

vec3 relief_normal(vec3 n, vec3 p, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	vec3 grad = sign(det) * (dFdx(h) * a + dFdy(h) * b);
	return abs(det) > 0.000000001 ? normalize(abs(det) * n - grad) : n;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 uv = UV;
	float side = min(uv.x, 1.0 - uv.x) * 1.54;
	float end = min(uv.y, 1.0 - uv.y);
	float edge_dist = min(side, end);
	float aa = max(fwidth(edge_dist), 0.001);
	float hem = 1.0 - smoothstep(0.018, 0.027 + aa, edge_dist);
	float along = side < end ? uv.y : uv.x * 1.54;
	// Slanted, rounded stitches sit inside the rolled edge, with a soft shadow.
	float stitch_x = fract(along * 36.0 + edge_dist * 3.0) - 0.5;
	float stitch_y = edge_dist - 0.052;
	float stitch_d = length(vec2(stitch_x / 0.34, (stitch_y - stitch_x * 0.009) / 0.008)) - 1.0;
	float stitch = mask(stitch_d);
	float seam_shadow = 1.0 - smoothstep(0.009, 0.021 + aa, abs(edge_dist - 0.058));
	vec2 q = (uv - vec2(0.49, 0.52)) * vec2(1.54, 1.0);
	float mark = mask(emblem_d(q));
	float shadow = mask(emblem_d(q + vec2(0.005, 0.014))) * (1.0 - mark);
	// Filter each yarn frequency independently to avoid moiré at a distance.
	float warp_fine = 1.0 - smoothstep(0.18, 0.70, fwidth(uv.x) * 100.0);
	float weft_fine = 1.0 - smoothstep(0.18, 0.70, fwidth(uv.y) * 68.0);
	float warp = cos(uv.x * 628.3185 + weave_shift) * warp_fine;
	float weft = cos(uv.y * 427.2566) * weft_fine;
	float yarn = 0.5 * warp + 0.5 * weft + 0.28 * warp * weft;
	float mottling = grain_noise(uv * vec2(19.0, 14.0) + weave_shift);
	vec3 dye = fabric.rgb * (0.91 + 0.13 * mottling + 0.048 * yarn);
	dye = mix(dye, trim.rgb, hem * 0.76 + seam_shadow * 0.12);
	dye = mix(dye, mix(trim.rgb, vec3(0.76, 0.52, 0.34), 0.61), stitch * 0.91);
	dye = mix(dye, trim.rgb * 0.65, shadow * 0.53);
	float thread_ribs = cos((q.x * 0.65 + q.y) * 260.0 + weave_shift);
	float thread_fine = 1.0 - smoothstep(0.002, 0.015, max(fwidth(q.x), fwidth(q.y)));
	vec3 ink = thread_dye.rgb * (0.92 + 0.11 * thread_ribs * thread_fine);
	ink += vec3(0.035, 0.018, 0.010) * (1.0 - abs(thread_ribs)) * thread_fine;
	dye = mix(dye, ink, mark);
	float height = 0.00015 * yarn + 0.00030 * stitch + 0.00065 * mark;
	NORMAL = relief_normal(NORMAL, VERTEX, height);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = in_canopy(dye, point);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.68) * 0.18;
	ROUGHNESS = 0.82 - 0.19 * mark - 0.10 * stitch;
	SPECULAR = 0.28 + 0.10 * mark;
	EMISSION = dye * (0.012 + 0.028 * rim);
}
