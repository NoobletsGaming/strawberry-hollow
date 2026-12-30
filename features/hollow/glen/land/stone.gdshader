shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 point;
varying vec3 local_at;

void vertex() {
	local_at = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 coord = local_at.xz + local_at.y * vec2(0.61, -0.75);
	float broad = grain_noise(coord * 4.5);
	float grain = grain_noise(coord * 126.0);
	float moss = grain_noise(coord * 23.0 + broad);
	float fine = 1.0 - smoothstep(0.006, 0.033, length(fwidth(coord)));
	float seam = sin(local_at.y * 88.0 + 3.7 * broad + 0.9 * moss + local_at.x * 6.2);
	float layer = 1.0 - smoothstep(0.02, 0.23, abs(seam));
	float flecks = fine * (0.44 * (grain - 0.5) + 0.23 * layer);
	float damp = 1.0 - smoothstep(2.18, 2.49, local_at.y + 0.06 * broad);
	vec3 base = COLOR.rgb * (0.82 + 0.22 * moss + 0.23 * broad + flecks);
	float lichen = smoothstep(0.65, 0.79, 0.52 * broad + 0.39 * moss + 0.09 * grain);
	base = mix(base, vec3(0.14, 0.18, 0.044), 0.77 * lichen);
	ALBEDO = in_canopy(base, point) * (1.0 - 0.52 * damp);
	ROUGHNESS = 0.84 - 0.23 * damp;
	SPECULAR = 0.25;
}
