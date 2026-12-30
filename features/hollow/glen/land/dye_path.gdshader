shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Vertex alpha identifies the tissue. The material stays opaque.
varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float grass = smoothstep(0.77, 0.94, COLOR.a);
	float petal = 1.0 - smoothstep(0.10, 0.24, abs(COLOR.a - 0.55));
	float rib = 1.0 - smoothstep(0.025, 0.22, abs(UV.x));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 colour = COLOR.rgb * (1.0 + grass * 0.13 * rib + petal * 0.06 * edge);
	ALBEDO = in_canopy(colour, point);
	ROUGHNESS = mix(0.53, 0.86, grass);
	SPECULAR = mix(0.31, 0.14, grass);
}
