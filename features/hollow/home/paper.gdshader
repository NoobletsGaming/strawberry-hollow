shader_type spatial;
render_mode diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.78, 0.64, 0.39, 1.0);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	// Warm rag paper, with a quiet uneven edge and very fine crossed fibres.
	vec2 p = local.xy;
	float wash = tuft(p * 31.0 + vec2(2.6, 7.9));
	float fibre = tuft(vec2(p.x * 1240.0 + p.y * 340.0, p.y * 420.0));
	float detail = 1.0 - smoothstep(0.0005, 0.0024, length(fwidth(p)));
	float edge = min(0.116 - abs(p.x), 0.1565 - abs(p.y));
	float age = 1.0 - smoothstep(0.0, 0.009, edge);
	ALBEDO = tint.rgb * (0.94 + 0.08 * wash + 0.095 * (fibre - 0.5) * detail)
		* mix(vec3(1.0), vec3(0.88, 0.83, 0.76), age);
	ROUGHNESS = 0.97;
	SPECULAR = 0.06;
}
