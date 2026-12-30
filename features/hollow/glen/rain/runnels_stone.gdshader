shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 stone_p;
varying vec3 world_p;

void vertex() {
	stone_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// The long quartz seam turns with the stone, making its direction legible.
	vec2 p = stone_p.xz + vec2(0.36, 0.68)*stone_p.y;
	float cloud = grain_noise(p*vec2(6.0, 8.5));
	float plate = grain_noise(p*vec2(18.0, 13.0) + 1.3*cloud);
	float grain = grain_noise(p*vec2(53.0, 47.0) + plate);
	float fine = grain_noise(p*113.0 + grain);
	float filter_fine = 1.0-smoothstep(0.006, 0.035, length(fwidth(p)));
	fine = mix(0.5, fine, filter_fine);
	float z = stone_p.z;
	float spine_x = 0.014*sin(8.0*z+0.6) + 0.012*sin(3.0*z);
	float seam_d = abs(stone_p.x-spine_x + 0.003*(grain-0.5));
	float seam = (1.0-smoothstep(0.004, 0.016, seam_d)) * smoothstep(-0.15, 0.03, stone_p.y);
	float fork_x = spine_x + 0.075*smoothstep(-0.27, 0.22, z);
	float fork = (1.0-smoothstep(0.003, 0.010, abs(stone_p.x-fork_x))) *
		smoothstep(-0.30, -0.15, z)*(1.0-smoothstep(0.10, 0.25, z));
	float val = smoothstep(0.10, 0.91, 0.40*cloud+0.27*plate+0.24*grain+0.09*fine);
	vec3 rock = mix(vec3(0.069, 0.045, 0.031), vec3(0.34, 0.218, 0.113), val);
	float slate = smoothstep(0.50, 0.80, cloud*0.64+plate*0.36);
	rock = mix(rock, vec3(0.16, 0.175, 0.145), slate*0.40);
	rock = mix(rock, vec3(0.56, 0.425, 0.245), clamp(seam*0.67+fork*0.43, 0.0, 1.0));
	// Moss takes the sheltered flank. The lower skirt stays damp and dark.
	float moss = smoothstep(0.62, 0.83, cloud*0.47+plate*0.30+grain*0.23 + stone_p.x*0.38);
	vec3 lichen = mix(vec3(0.045, 0.088, 0.019), vec3(0.24, 0.31, 0.052), grain*0.6+fine*0.4);
	rock = mix(rock, lichen, moss*0.74);
	// The fork's water meets the stone about 8 cm above its pivot.
	float wet = 1.0-smoothstep(0.055, 0.115, stone_p.y);
	rock *= mix(vec3(1.0), vec3(0.68, 0.74, 0.72), wet);
	float warm = season == 2 ? 1.04 : 1.0;
	ALBEDO = in_canopy(rock*vec3(warm, 1.0, 1.0), world_p);
	float relief = 0.0025*plate + 0.0011*grain + 0.0004*fine + 0.0015*seam;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	if (abs(det) > 0.00000001) {
		vec3 grad = sign(det)*(dFdx(relief)*r1+dFdy(relief)*r2);
		NORMAL = normalize(abs(det)*NORMAL-grad);
	}
	ROUGHNESS = mix(mix(0.78, 0.43, wet), 0.94, moss);
	SPECULAR = mix(0.29, 0.13, moss);
}
