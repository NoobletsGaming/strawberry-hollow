shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;
varying vec2 detail;

void vertex() {
	// The rooted bases stay still. The lightest tips share a slow breeze.
	float lift = smoothstep(0.0, 0.36, VERTEX.y);
	vec3 root = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.15 + root.x * 0.72 + root.z * 0.44);
	VERTEX.xz += vec2(0.008, 0.003) * sway * lift;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	detail = UV;
}

void fragment() {
	bool lower = !FRONT_FACING;
	if (lower) { NORMAL = -NORMAL; }
	float tissue = COLOR.a;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float vein = (1.0 - smoothstep(0.02, 0.20, abs(detail.x))) * tissue;
	vein *= sin(clamp(detail.y, 0.0, 1.0) * 3.14159);
	vec3 pigment = COLOR.rgb * (1.0 + 0.075 * vein);
	if (lower) { pigment *= mix(vec3(1.0), vec3(1.12, 0.99, 0.79), tissue); }
	ALBEDO = in_canopy(pigment, point);
	EMISSION = pigment * tissue * (0.014 + 0.052 * edge + (lower ? 0.030 : 0.0));
	ROUGHNESS = mix(0.73, 0.57, tissue);
	SPECULAR = 0.28;
	RIM = 0.18;
}
