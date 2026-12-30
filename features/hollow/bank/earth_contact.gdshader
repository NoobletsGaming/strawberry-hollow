shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
#include "res://features/hollow/bank/soil.gdshaderinc"

uniform float elapsed = 0.0;
uniform mat4 bank_inverse;
varying vec4 seed_data;
varying vec2 bank_point;
varying vec3 soil_up;
varying vec3 across;

void vertex() {
	seed_data = INSTANCE_CUSTOM;
	bank_point = (bank_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	soil_up = normalize(MODELVIEW_MATRIX[1].xyz);
	across = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float impact = seed_data.a;
	float coarse = bank_noise(p * vec2(3.1, 2.3) + seed_data.r * 37.0);
	float chip = bank_noise(p * vec2(9.8, 6.1) + seed_data.b * 29.0);
	float footprint = max(length(dFdx(p)),length(dFdy(p)));
	float detail = 1.0 - smoothstep(.026,.112,footprint);
	// Break up the scuff along the grain. Only a few places expose fresh clay.
	float grit = mix(.5,bank_noise(p * vec2(17.,26.) + 1.7*chip),detail);
	float edge = length(p * vec2(.95,1.08)) + (coarse-.5)*.51 + (chip-.5)*.19;
	float mask = 1.0 - smoothstep(.20,.88,edge);
	float furrow = smoothstep(.20,.61,.47*grit+.33*chip+.2*coarse);
	float rim = smoothstep(.23,.46,edge)*(1.-smoothstep(.46,.72,edge));
	float age = max(0.0, elapsed - seed_data.g * 12.0);
	float settle = smoothstep(0.,.052,age)*(1.-smoothstep(.94,3.9,age));
	vec3 ground = bank_soil(bank_point);
	vec3 earth = mix(vec3(.136,.063,.029),vec3(.39,.221,.114),.36*coarse+.38*chip+.26*grit);
	ALBEDO = mix(ground,earth,.74-.43*impact) * (.79+.36*grit+.23*rim);
	NORMAL = normalize(soil_up + across * ((chip-.5)*.27 + p.y*rim*.36));
	ROUGHNESS = .96;
	SPECULAR = .07;
	ALPHA = (.59-.16*impact) * mask * settle * (.28+.72*furrow);
}
