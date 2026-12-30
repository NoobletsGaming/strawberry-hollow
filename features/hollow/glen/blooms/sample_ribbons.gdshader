shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform int source_kind = 0;
uniform bool dyed = false;
uniform vec4 pigment : source_color = vec4(0.282, 0.353, 0.620, 1.0);
uniform float phase = 0.0;
varying vec3 world_p;

void vertex() {
	// The loop over the spool is fixed. Only the hanging hem catches the air.
	float loose = smoothstep(0.35, 1.0, UV.y);
	float wave = sin(TIME * 1.05 + phase + UV.y * 3.8);
	VERTEX.x += 0.010 * loose * loose * wave;
	VERTEX.z += 0.007 * loose * sin(TIME * 1.35 + phase + UV.y * 4.0);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float disk(vec2 p, vec2 at, float r) {
	return length(p - at) - r;
}

float rosette(vec2 p, float petals) {
	float a = atan(p.y, p.x + 0.000001);
	return length(p) - (0.68 + 0.15 * cos(petals * a) + 0.05 * cos(2.0 * petals * a));
}

float small_flower(vec2 p, vec2 at, float r) {
	vec2 q = (p - at) / r;
	return rosette(q, 4.0) * r;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 flax = vec3(0.72, 0.55, 0.32);
	vec3 base = dyed ? mix(pigment.rgb, flax, 0.075) : flax;
	float edge = smoothstep(0.83, 1.0, abs(UV.x * 2.0 - 1.0));
	float weave = sin(UV.x * 155.0) * sin(UV.y * 400.0);
	float fine = 1.0 - smoothstep(0.008, 0.04, length(fwidth(UV)));
	base *= 0.96 + 0.055 * weave * fine + 0.08 * edge;
	// Small raised-thread pictures are woven just above the folded hem.
	vec2 q = (UV - vec2(0.5, 0.82)) * vec2(3.2, 52.0);
	float d = 4.0;
	float detail = 4.0;
	if (source_kind == 0) {
		d = min(disk(q, vec2(-0.34, 0.10), 0.32),
			min(disk(q, vec2(0.33, 0.13), 0.31), disk(q, vec2(0.0, -0.36), 0.30)));
		detail = min(disk(q, vec2(-0.34, 0.31), 0.10),
			min(disk(q, vec2(0.33, 0.33), 0.10), disk(q, vec2(0.0, -0.15), 0.10)));
	} else if (source_kind == 1) {
		d = rosette(q, 10.0);
		detail = disk(q, vec2(0.0), 0.22);
	} else {
		d = min(small_flower(q, vec2(-0.43, 0.48), 0.36), small_flower(q, vec2(0.40, 0.45), 0.35));
		d = min(d, min(small_flower(q, vec2(-0.27, 0.0), 0.33), small_flower(q, vec2(0.26, -0.04), 0.32)));
		d = min(d, small_flower(q, vec2(0.0, -0.49), 0.32));
		detail = disk(q, vec2(0.0, -0.49), 0.08);
	}
	float aa = clamp(fwidth(d), 0.015, 0.22);
	float stitch = 1.0 - smoothstep(-aa, aa, d);
	float dot_ink = 1.0 - smoothstep(-aa, aa, detail);
	vec3 thread = dyed ? vec3(0.82, 0.64, 0.36) : vec3(0.52, 0.37, 0.19);
	float strand = 0.91 + 0.09 * sin((q.x + q.y) * 38.0);
	base = mix(base, thread * strand, stitch * 0.94);
	base = mix(base, vec3(0.38, 0.24, 0.12), dot_ink * stitch * 0.72);
	float hem = 1.0 - smoothstep(0.001, 0.004, abs(UV.y - 0.939));
	base = mix(base, thread, hem * 0.58);
	float sun = break_light(world_p * 5.0, TIME);
	ALBEDO = underwood(base, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.89, 0.63) * 0.35;
	ROUGHNESS = 0.78;
	SPECULAR = 0.22;
	EMISSION = base * 0.022;
}
