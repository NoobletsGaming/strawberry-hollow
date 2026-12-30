shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
uniform vec3 sky_light = vec3(0.65, 0.5, 0.5);
varying vec3 local_p;
varying vec3 world_p;
varying vec4 tint;
varying vec2 texcoord;
varying float kind;

// Convert a small procedural height in metres into a view-space normal.
// The geometric normal remains the fallback at a grazing or degenerate pixel.
vec3 bark_normal(vec3 normal, vec3 position, float height) {
	vec3 dx = dFdx(position);
	vec3 dy = dFdy(position);
	vec3 r1 = cross(dy, normal);
	vec3 r2 = cross(normal, dx);
	float det = dot(dx, r1);
	if (abs(det) < 0.0000000001) { return normal; }
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(det) * normal - grad);
}

void vertex() {
	float material_kind = UV2.x;
	kind = material_kind;
	texcoord = UV;
	if (material_kind > 4.5 && material_kind < 5.5) {
		// Only the loose ends move. The wraps stay seated on the bark.
		float loose = UV.y * UV.y;
		float breath = TIME * 1.65 + VERTEX.x * 3.0 + UV.y * 3.8;
		VERTEX.z += loose * (0.011 * sin(breath) + 0.004 * UV.x * cos(breath * 1.46));
		VERTEX.y += loose * (0.005 * cos(breath) + 0.002 * UV.x * sin(breath + 0.8));
	}
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 color = tint.rgb;
	float rough = 0.90;
	float ridges = 0.0;
	float sun = clamp(sky_light.x + sky_light.y * 0.56, 0.0, 1.0);
	if (kind < 0.5) {
		// Periodic coordinates keep the grain continuous around the root seam.
		float a = texcoord.x * 6.2831853;
		vec2 circle = vec2(cos(a), sin(a));
		float d = texcoord.y;
		float broad = grain_noise(circle * 2.6 + vec2(d * 1.35, d * 1.70));
		float phase = a + 0.23 * sin(d * 4.0 + 2.0 * a) + 0.12 * sin(d * 8.0 - 3.0 * a);
		float worn = grain_noise(circle * 4.7 + vec2(d * 5.5, -d * 3.7));
		float plates = grain_noise(circle * 8.0 + vec2(d * 9.0, d * 5.0));
		float footprint = length(fwidth(local_p));
		float furrow = pow(0.5 + 0.5 * cos(8.0 * phase + 1.6 * sin(3.0 * a - d * 2.1)
			+ 1.6 * broad), 6.0) * smoothstep(0.22, 0.69, worn)
			* (1.0 - smoothstep(0.012, 0.07, footprint));
		float detail = 1.0 - smoothstep(0.004, 0.025, footprint);
		float fibre = pow(0.5 + 0.5 * cos(24.0 * phase + 1.3 * sin(6.0 * a + d * 4.0)), 5.0)
			* smoothstep(0.26, 0.68, plates) * detail;
		float breaks = pow(0.5 + 0.5 * cos(d * 39.0 + 2.5 * sin(3.0 * a) + 3.0 * broad), 16.0)
			* smoothstep(0.40, 0.72, worn) * detail;
		float grit = grain_noise(local_p.xz * 86.0 + local_p.y * vec2(13.0, 21.0)) * detail;
		color *= 0.83 + 0.27 * broad + 0.13 * plates - 0.23 * furrow - 0.10 * fibre - 0.08 * breaks + 0.08 * grit;
		color *= mix(vec3(0.94, 0.92, 0.85), vec3(1.16, 1.06, 0.95), broad);
		// A few worn crowns keep a trace of honey under the higher grain.
		// Tilt the patches along the fibre. Keep crevices cool and dry.
		ridges = smoothstep(0.31, 0.76, 0.61 * worn + 0.39 * broad)
			* max(0.0, 1.0 - furrow * 1.1 - (fibre + breaks) * 0.42);
		color *= mix(vec3(1.0), vec3(1.26, 1.20, 1.055), ridges * (0.5 + sun * 0.5));
		rough = mix(0.89, 0.79, 0.25 + ridges * 0.75);
		// Lichen follows the airward side of dry plates, collecting in
		// loose families. Fade the smallest islands before they shimmer.
		vec2 grain = local_p.xz + local_p.y * vec2(0.71,0.86);
		float patch_scale = grain_noise(grain * 24.0 + vec2(0.33,0.1) * broad);
		float spores = grain_noise(grain * 71.0 + vec2(patch_scale,0.0));
		float crust = smoothstep(0.70,0.79,patch_scale * 0.44 + spores * 0.56)
			* smoothstep(0.25,0.68,plates) * (1.0 - 0.48 * furrow) * detail;
		color = mix(color,vec3(0.61,0.56,0.35),crust * 0.69);
		float height = 0.0011 * crust -0.0048 * furrow - 0.0015 * fibre - 0.0012 * breaks + 0.0005 * grit;
		NORMAL = bark_normal(NORMAL, VERTEX, height);
	} else if (kind < 1.5) {
		color *= 0.93 + 0.10 * grain_noise(local_p.xz * 50.0);
	} else if (kind < 2.5) {
		// Green cushions carry a warm, soft nap at their exposed tips.
		float broad = grain_noise(local_p.xz * 19.0 + local_p.y * vec2(17.0, 23.0));
		float nubs = grain_noise(local_p.xy * 47.0 + local_p.z * vec2(11.0, 19.0));
		float tips = grain_noise(local_p.xz * 108.0 + broad + local_p.y * 19.0);
		float detail = 1.0 - smoothstep(0.004, 0.025, length(fwidth(local_p)));
		color *= 0.76 + 0.28 * broad + 0.18 * nubs + 0.14 * tips * detail;
		// A soft dark edge follows the uneven tips and shoulders of each cushion.
		float cushion = smoothstep(2.08, 2.13, kind);
		float margin = smoothstep(0.72, 1.0, max(abs(texcoord.x), abs(texcoord.y)));
		color *= 1.0 - 0.028 * cushion * margin;
		float crest = smoothstep(0.44, 0.84, broad * 0.42 + nubs * 0.58);
		color *= mix(vec3(0.99, 1.01, 0.99), vec3(1.23, 1.14, 0.89), crest * (0.35 + sun * 0.65));
		color *= mix(vec3(0.96, 1.0, 0.95), vec3(1.10, 1.06, 0.85), tips * detail);
		NORMAL = bark_normal(NORMAL, VERTEX, 0.0014 * tips * detail + 0.0025 * nubs + 0.0020 * broad);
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
		float thread = grain_noise(vec2(texcoord.x * 8.0, texcoord.y * 16.0));
		color *= (1.02 + 0.12 * weave + 0.095 * thread) * vec3(1.04, 1.12, 1.06);
		color *= mix(vec3(1.0), vec3(1.14, 1.07, 1.04), edge * 0.75);
		if (kind < 5.5) {
			float weather = grain_noise(vec2(texcoord.x * 4.0, texcoord.y * 15.0));
			float worn_tip = smoothstep(0.62, 1.0, texcoord.y) * weather;
			color = mix(color, color * vec3(1.15, 1.13, 1.04), worn_tip * 0.65);
		}
		rough = 0.83;
	} else if (kind < 6.5) {
		float vein = pow(max(0.0, 1.0 - abs(texcoord.x)), 12.0);
		color *= 0.94 + 0.11 * vein;
	} else if (kind < 7.5) {
		// The shelf underside fans into fine gills beneath its pale rolled lip.
		float gill = smoothstep(7.22, 7.38, kind);
		float aa = 1.0 - smoothstep(0.008, 0.06, fwidth(texcoord.x));
		float ribs = pow(0.5 + 0.5 * cos(texcoord.x * 92.0 + 0.9 * sin(texcoord.y * 9.0)), 4.0);
		float rings = 0.5 + 0.5 * sin(texcoord.y * 29.0 + 0.6 * sin(texcoord.x * 11.0));
		color *= mix(0.96 + 0.08 * rings, 1.0 - 0.22 * ribs * aa, gill);
		rough = mix(0.78, 0.94, gill);
	}
	vec3 tint_season = vec3(1.0);
	if (season == 1) { tint_season = vec3(1.05, 0.99, 0.86); }
	if (season == 2) { tint_season = vec3(1.15, 0.87, 0.68); }
	if (season == 3) { tint_season = vec3(0.81, 0.90, 0.92); }
	ALBEDO = in_canopy(color * tint_season, world_p);
	ROUGHNESS = rough;
	SPECULAR = 0.18;
	if (kind < 0.5) {
		// A soft bounce on the high points, never a lamp over the water.
		EMISSION = ALBEDO * vec3(1.0, 0.91, 0.74) * (0.011 + 0.07 * ridges) * sun;
	} else if (kind > 1.5 && kind < 2.5) {
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		EMISSION = color * (0.019 + 0.066 * rim) * (0.28 + 0.72 * sun);
	} else if ((kind < 5.5 && kind > 4.5) || kind > 7.5) {
		float light_edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION = color * (0.046 + 0.068 * light_edge * light_edge) * (0.5 + 0.5 * sun);
	}
}
