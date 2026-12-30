shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://features/hollow/glen/land/field.gdshaderinc"

varying vec3 world_at;
varying vec3 at;
void vertex() {
	at = VERTEX;
	world_at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	if(!FRONT_FACING) {NORMAL = -NORMAL;}
	float u = abs(UV.x);
	float v = UV.y;
	float silks = grain_noise(UV * vec2(53.0,67.0)) - 0.5;
	float grain = grain_noise(UV*vec2(13.0,19.0)+silks*0.12);
	float rib = 1.0-smoothstep(0.006,0.041,u);
	float offset = v-u*(0.36+0.12*grain)-u*u*.11;
	float lateral = abs(fract(offset*5.8+.07*sin(u*20.0))-.5);
	float veins = (1.0-smoothstep(.008,.064,lateral))*(1.0-smoothstep(.08,.91,u));
	float micro = 1.0-smoothstep(.018,.1,length(fwidth(UV)));
	float border = 1.0 - clamp(abs(dot(NORMAL,VIEW)),0.0,1.0);
	float rim = border*border;
	float thin = COLOR.a;
	vec3 amber = vec3(.91,.75,.14);
	vec3 base = COLOR.rgb*vec3(.54,.69,.51)*(.78+.34*grain+.34*silks*micro+.24*rib+.28*veins*micro);
	base *= mix(vec3(.61,.66,.28),vec3(1.),thin);
	ALBEDO = mix(base, in_canopy(base,world_at), .30);
	SPECULAR = .19;
	ROUGHNESS = .54;
	RIM = .19;
	EMISSION = base*vec3(.78,.65,.26)*(.04+.18*thin) + amber*(.052*rim+.028*pow(thin,3.0));
}
