shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float cut = 0.0;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// The ceiling lifts away from the doorway as the room comes into view.
	float depth = clamp(-p.z / 3.9, 0.0, 1.0);
	if (cut > 0.001 && depth < cut * 1.025) { discard; }
	float fabric = 1.0 - smoothstep(0.48, 0.86, COLOR.a);
	vec2 q = vec2(p.x + p.y * 0.17, p.z + p.y * 0.73);
	float irregular = tuft(q * vec2(18.0, 25.0));
	float weave = (sin(q.x * 690.0 + irregular * 1.2) + sin(q.y * 610.0)) * 0.5;
	float fine = 1.0 - smoothstep(0.001, 0.012, length(fwidth(q)));
	float grain = tuft(vec2(q.x * 3.2, q.y * 63.0 + irregular * 2.0));
	float cloth_value = 0.91 + 0.12 * irregular + 0.06 * weave * fine;
	float wood_value = 0.89 + 0.19 * grain;
	vec3 colour = COLOR.rgb * mix(wood_value, cloth_value * 0.69, fabric);
	ALBEDO = colour;
	EMISSION = colour * vec3(0.040, 0.027, 0.015);
	ROUGHNESS = mix(0.83, 0.97, fabric);
	SPECULAR = 0.13;
}
