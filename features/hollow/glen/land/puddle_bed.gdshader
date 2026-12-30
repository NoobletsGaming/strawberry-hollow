shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/puddle_field.gdshaderinc"

varying vec2 p;
void vertex() {
	p = VERTEX.xz;
}

void fragment() {
	float d = puddle_distance(p);
	float grain = puddle_noise(p * 32.0);
	float fleck = puddle_noise(p * 12.0 + vec2(4.0, 1.0));
	d += (fleck - 0.5) * 0.055 + (grain - 0.5) * 0.018;
	if (d > 0.19) { discard; }
	float shore = smoothstep(-0.075, 0.095, d);
	vec3 mud = mix(vec3(0.035, 0.047, 0.020), vec3(0.11, 0.12, 0.048), grain * 0.55 + fleck * 0.45);
	vec3 moss = mix(vec3(0.090, 0.14, 0.025), vec3(0.23, 0.26, 0.055), fleck);
	ALBEDO = mix(mud, moss, shore);
	ROUGHNESS = mix(0.57, 0.91, shore);
	SPECULAR = mix(0.45, 0.20, shore);
	ALPHA = 1.0 - smoothstep(0.015, 0.19, d);
}
