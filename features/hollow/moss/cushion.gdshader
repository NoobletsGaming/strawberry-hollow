shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;
varying vec3 world;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float seed3(vec3 p) {
	vec3 k = fract(p * vec3(0.1031, 0.1030, 0.0973));
	k += dot(k, k.yxz + 33.33);
	return fract((k.x + k.y) * k.z);
}

float velvet(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float bottom = mix(mix(seed3(cell), seed3(cell + vec3(1,0,0)), f.x),
		mix(seed3(cell + vec3(0,1,0)), seed3(cell + vec3(1,1,0)), f.x), f.y);
	float top = mix(mix(seed3(cell + vec3(0,0,1)), seed3(cell + vec3(1,0,1)), f.x),
		mix(seed3(cell + vec3(0,1,1)), seed3(cell + vec3(1,1,1)), f.x), f.y);
	return mix(bottom, top, f.z);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Small overlapping shoots sit on a softer, uneven bed. The finest marks
	// fade out with distance so the moss stays soft during the walk.
	// A volume texture keeps the tiny shoots even on the sloping sides.
	vec3 p = local;
	float bed = velvet(p * 28.0 + vec3(1.4, 2.7, 0.9));
	float tips = velvet(p * 103.0 + vec3(5.3, 1.7, 2.8));
	float leaf = velvet(p * 237.0 + vec3(0.4, 6.1, 3.9));
	float resolved = 1.0 - smoothstep(0.002, 0.014, length(fwidth(p)));
	float glints = smoothstep(0.48, 0.84, tips) * (0.50 + 0.50 * leaf);
	vec3 pigment = COLOR.rgb * mix(vec3(0.80, 0.87, 0.73), vec3(1.12, 1.09, 0.89), bed);
	pigment *= 1.0 + (leaf - 0.5) * 0.24 * resolved;
	pigment += vec3(0.035, 0.046, 0.009) * glints * resolved;
	ALBEDO = underwood(pigment, break_light(world * 5.0, TIME));
	ROUGHNESS = 0.98;
	SPECULAR = 0.045;
}
