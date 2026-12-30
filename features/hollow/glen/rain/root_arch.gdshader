shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 local_p;
varying vec3 world_p;
varying vec4 tint;
varying vec2 texcoord;
varying float kind;

void vertex() {
	float material_kind = UV2.x;
	kind = material_kind;
	texcoord = UV;
	if (material_kind > 4.5 && material_kind < 5.5) {
		// Only the loose ends move. The wraps stay seated on the bark.
		float loose = UV.y * UV.y;
		VERTEX.z += 0.009 * loose * sin(TIME * 1.65 + VERTEX.x * 6.0 + UV.y * 2.0);
	}
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 color = tint.rgb;
	float rough = 0.90;
	if (kind < 0.5) {
		// Periodic grain around each root keeps the bark seam continuous.
		float a = texcoord.x * 6.2831853;
		vec2 circle = vec2(cos(a), sin(a));
		float broad = grain_noise(circle * 2.8 + vec2(texcoord.y * 0.7, texcoord.y * 1.1));
		float furrow = grain_noise(vec2(dot(circle, vec2(18.0, 9.0)) + broad * 1.6, texcoord.y * 3.7));
		float fibres = grain_noise(vec2(dot(circle, vec2(39.0, 17.0)) - broad * 2.1, texcoord.y * 9.0));
		float grit = grain_noise(local_p.xz * 86.0 + local_p.y * vec2(13.0, 21.0));
		color *= 0.65 + 0.22 * broad + 0.28 * furrow + 0.13 * fibres + 0.10 * grit;
		color *= 0.86 + 0.14 * smoothstep(0.16, 0.40, furrow);
		color *= mix(vec3(0.89, 0.94, 0.90), vec3(1.10, 1.035, 0.95), broad);
	} else if (kind < 1.5) {
		color *= 0.93 + 0.10 * grain_noise(local_p.xz * 50.0);
	} else if (kind < 2.5) {
		// Green cushions carry a warm, soft nap at their exposed tips.
		float broad = grain_noise(local_p.xz * 23.0 + local_p.y * 7.0);
		float tips = grain_noise(local_p.xz * 108.0 + broad + local_p.y * 11.0);
		float detail = 1.0 - smoothstep(0.004, 0.025, length(fwidth(local_p)));
		color *= 0.83 + 0.24 * broad + 0.18 * tips * detail;
		color *= mix(vec3(0.96, 1.0, 0.95), vec3(1.10, 1.06, 0.85), tips * detail);
	} else if (kind < 3.5) {
		// Thin petal veins gather toward the warm centre.
		float vein = pow(max(0.0, 1.0 - abs(texcoord.x)), 10.0);
		color *= 0.93 + 0.10 * vein * (1.0 - texcoord.y);
		rough = 0.78;
	} else if (kind < 4.5) {
		rough = 0.72;
	} else if (kind < 5.5 || kind > 7.5) {
		// Two directions of yarn and a softly rolled, lighter selvedge. The
		// high frequencies fade before they can shimmer at phone distance.
		float aa = 1.0 - smoothstep(0.012, 0.085,
			max(fwidth(texcoord.x), fwidth(texcoord.y) * 3.0));
		float warp = 0.5 + 0.5 * cos(texcoord.x * 105.0 + 0.5 * sin(texcoord.y * 19.0));
		float weft = 0.5 + 0.5 * cos(texcoord.y * 360.0);
		float weave = (0.56 * warp + 0.44 * weft) * aa;
		float edge = kind < 8.2 ? smoothstep(0.76, 0.98, abs(texcoord.x)) : 0.0;
		color *= 0.96 + 0.10 * weave;
		color *= mix(vec3(1.0), vec3(1.14, 1.07, 1.04), edge * 0.75);
		rough = 0.83;
	} else if (kind < 6.5) {
		float vein = pow(max(0.0, 1.0 - abs(texcoord.x)), 12.0);
		color *= 0.94 + 0.11 * vein;
	} else {
		float band = 0.5 + 0.5 * sin(local_p.y * 230.0 + grain_noise(local_p.xz * 45.0) * 2.0);
		color *= 0.86 + 0.17 * band;
	}
	vec3 tint_season = vec3(1.0);
	if (season == 1) { tint_season = vec3(1.05, 0.99, 0.86); }
	if (season == 2) { tint_season = vec3(1.15, 0.87, 0.68); }
	if (season == 3) { tint_season = vec3(0.81, 0.90, 0.92); }
	ALBEDO = in_canopy(color * tint_season, world_p);
	ROUGHNESS = rough;
	SPECULAR = 0.18;
	if (kind > 1.5 && kind < 2.5) {
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		EMISSION = color * (0.018 + 0.055 * rim);
	} else if ((kind < 5.5 && kind > 4.5) || kind > 7.5) {
		EMISSION = color * 0.012;
	}
}
