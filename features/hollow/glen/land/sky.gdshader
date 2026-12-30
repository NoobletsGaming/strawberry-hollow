shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

void fragment() {
	// Sample the view ray so the sky stays still while the player walks.
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * -VIEW);
	float altitude = smoothstep(-0.08, 0.85, ray.y);
	vec3 sky = mix(vec3(0.64, 0.71, 0.56), vec3(0.23, 0.48, 0.65), altitude);
	vec2 p = ray.xz / max(0.24, ray.y + 0.27) * 2.7;
	float cloud = 0.55 * grain_noise(p * 0.62) +
		0.29 * grain_noise(p * 1.47 + 0.7) + 0.16 * grain_noise(p * 3.2);
	cloud = smoothstep(0.48, 0.77, cloud) * smoothstep(0.02, 0.30, ray.y);
	ALBEDO = mix(sky, vec3(0.83, 0.80, 0.65), cloud * 0.69);
}
