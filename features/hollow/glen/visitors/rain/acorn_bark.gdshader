shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 shell_p;
varying vec3 shell_dye;

void vertex() {
	shell_p = VERTEX;
	shell_dye = COLOR.rgb;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float angle = atan(shell_p.z, shell_p.x + 0.000001);
	vec2 q = vec2(shell_p.x * 34.0 + shell_p.z * 21.0, shell_p.y * 27.0 + shell_p.z * 12.0);
	float cloud = grain_noise(q + vec2(1.7, 4.1));
	float grain = grain_noise(q * vec2(8.0, 3.5) + cloud);
	float fine = 1.0 - smoothstep(0.025, 0.12, length(fwidth(q * vec2(8.0, 3.5))));
	float fibre = sin(angle * 76.0 + shell_p.y * 75.0 + cloud * 3.0);
	vec3 dye = pow(max(shell_dye, vec3(0.001)), vec3(2.2));
	dye *= 0.88 + 0.19 * cloud + 0.085 * (grain - 0.5) * fine + 0.025 * fibre * fine;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = dye;
	ROUGHNESS = mix(0.55, 0.71, cloud);
	SPECULAR = 0.27;
	BACKLIGHT = dye * vec3(1.0, 0.79, 0.48) * (0.035 + 0.05 * rim);
}
