shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
uniform bool shaping = false;
uniform vec3 anchor = vec3(0.0);
uniform float growth = 1.0;
varying vec3 local_p;
varying vec3 world_p;
varying vec4 tint;
varying vec2 texcoord;
varying float kind;

void vertex() {
	if (shaping) { VERTEX = mix(anchor, VERTEX, growth); }
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR;
	texcoord = UV;
	kind = UV2.x;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 color = tint.rgb;
	float rough = 0.88;
	if (kind < 0.5) {
		// Split fibres on the bark slats and pegs.
		float warp = grain_noise(texcoord * vec2(9.0, 4.0));
		float fibre = grain_noise(vec2(texcoord.x * 72.0 + 0.8 * warp, texcoord.y * 7.0));
		float fine = grain_noise(vec2(texcoord.x * 137.0, texcoord.y * 17.0) + warp);
		color *= 0.72 + 0.32 * fibre + 0.15 * fine;
	} else if (kind < 1.5) {
		// Rings on the cut ends and the little stump.
		float r = length(texcoord * vec2(1.0, 1.16));
		float grain = grain_noise(texcoord * 65.0);
		float ring = sin(r * 225.0 + grain * 1.8);
		color *= 0.91 + 0.12 * ring + 0.08 * grain;
	} else if (kind < 2.5) {
		float broad = grain_noise(local_p.xz * 23.0);
		float tips = grain_noise(local_p.xz * 112.0 + broad);
		color *= 0.79 + 0.26 * broad + 0.19 * tips;
	} else if (kind < 3.5) {
		// The thread twists along each tie, including the stretched ties.
		float twist = sin(texcoord.x * 25.1327 + texcoord.y * 178.0);
		color *= 0.92 + 0.09 * twist;
		rough = 0.78;
	} else if (kind < 4.5) {
		float grains = grain_noise((local_p.xz + local_p.y * vec2(0.43, 0.72)) * 86.0);
		float flecks = grain_noise(local_p.xz * 32.0 + grains);
		color *= 0.81 + 0.20 * grains + 0.18 * flecks;
	} else {
		// A wet line on the moss wick catches a little moving light.
		float wave = 0.5 + 0.5 * sin(local_p.z * 39.0 + TIME * 1.2 + local_p.x * 8.0);
		color *= 0.91 + 0.14 * wave;
		rough = 0.25;
	}
	vec3 season_tint = vec3(1.0);
	if (season == 1) { season_tint = vec3(1.05, 0.99, 0.86); }
	if (season == 2) { season_tint = vec3(1.15, 0.87, 0.68); }
	if (season == 3) { season_tint = vec3(0.81, 0.90, 0.92); }
	ALBEDO = in_canopy(color * season_tint, world_p);
	ROUGHNESS = rough;
	SPECULAR = kind > 4.5 ? 0.55 : 0.18;
}
