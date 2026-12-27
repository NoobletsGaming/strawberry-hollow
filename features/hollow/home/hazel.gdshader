shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float cut = 0.0;
uniform float morning = 0.0;
uniform float grain = 1.0;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Peel the near structure away from the doorway out. Neither glass
	// blending nor a moving body can interfere with the player's movement.
	float seam = abs(p.x) * 0.13 + abs(p.z) * 0.086 + p.y * 0.041;
	if (cut > 0.0 && seam < cut * 1.21) { discard; }
	vec2 q = vec2(p.x + 0.68 * p.z, p.y + 0.34 * p.z);
	float knot = tuft(q * 2.3);
	float stripe = tuft(q * vec2(2.1, 25.0) + vec2(0.1, 2.3 * knot));
	float tooth = tuft(q * vec2(7.6, 94.0) + vec2(0.0, 4.4 * knot));
	float fine = 1.0 - smoothstep(0.004, 0.027, length(fwidth(q)));
	float wood = 0.83 + 0.32 * stripe + (tooth - 0.5) * 0.17 * fine;
	vec3 colour = COLOR.rgb * mix(0.92 + 0.14 * knot, wood, grain);
	float light = smoothstep(-2.7, 0.7, p.z);
	colour *= mix(vec3(0.78, 0.68, 0.65), vec3(1.0), min(1.0, light + 0.42 * morning));
	ALBEDO = colour;
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;
}
