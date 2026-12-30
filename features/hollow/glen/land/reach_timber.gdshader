shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 p = UV;
	float knot = grain_noise(p * vec2(2.4, 1.0));
	float grain = grain_noise(vec2(p.x * 17.0 + 2.2 * knot, p.y * 2.2));
	float fine = grain_noise(vec2(p.x * 57.0 + 4.0 * knot, p.y * 7.0));
	float line = 1.0 - smoothstep(0.015, 0.09, abs(grain - 0.43));
	float detail = 1.0 - smoothstep(0.03, 0.12, length(fwidth(p)));
	vec3 wood = mix(vec3(0.13, 0.061, 0.025), vec3(0.48, 0.29, 0.12),
		0.40 * knot + 0.46 * grain + 0.14 * fine);
	wood *= 1.0 - 0.23 * line * detail;
	// A warm edge beside the grain and pigment left by the old lashings.
	float curl = grain_noise(vec2(5.7*p.x + knot, p.y*2.1 + grain));
	float gold = smoothstep(0.42,0.84,curl) * (0.52 + 0.48*grain);
	wood = mix(wood,vec3(0.58,0.305,0.105),gold*0.26);
	wood *= 1.0 + (fine - 0.5)*0.16*detail;
	ALBEDO = in_canopy(wood, point);
	ROUGHNESS = 0.79;
	SPECULAR = 0.24;
}
