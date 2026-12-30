shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Each limb is a continuous curved volume. The joint marks are in the
// frog's local frame and are sampled by the caller's reversible pose.
instance uniform float limb_kind = 0.0;
instance uniform float surface_kind = 0.0;
instance uniform vec3 hip = vec3(0.0);
instance uniform vec3 knee = vec3(0.0);
instance uniform vec3 ankle = vec3(0.0);
varying vec3 skin_p;
varying vec3 skin_dye;

float limb_radius(float t, float kind) {
	float wave = sin(3.14159265 * t);
	if (kind < 1.5) {
		float calf = (t - 0.73) / 0.14;
		return 0.031 * (0.78 + 0.31 * wave) * mix(1.0, 0.42, smoothstep(0.37, 1.0, t))
			+ 0.0038 * exp(-calf * calf);
	}
	return 0.0165 * (0.82 + 0.18 * wave) * mix(1.0, 0.39, smoothstep(0.25, 1.0, t));
}

void vertex() {
	if (limb_kind > 0.5) {
		float t = UV.x;
		float a = UV.y * 6.28318530718;
		vec3 control = 2.0 * knee - 0.5 * (hip + ankle);
		vec3 centre = mix(mix(hip, control, t), mix(control, ankle, t), t);
		vec3 tangent = normalize(mix(control - hip, ankle - control, t));
		vec3 across = normalize(cross(tangent, vec3(0.0, 1.0, 0.0)));
		vec3 up = normalize(cross(tangent, across));
		float radius = limb_radius(t, limb_kind);
		float lo = max(0.0, t - 0.001);
		float hi = min(1.0, t + 0.001);
		float dr = (limb_radius(hi, limb_kind) - limb_radius(lo, limb_kind)) / max(hi - lo, 0.0001);
		float speed = max(2.0 * length(mix(control - hip, ankle - control, t)), 0.015);
		vec3 radial = across * cos(a) + up * sin(a) * 0.85;
		VERTEX = centre + radial * radius;
		NORMAL = normalize(across * cos(a) + up * sin(a) / 0.85 - tangent * dr / speed);
		float top = clamp(radial.y * 0.5 + 0.5, 0.0, 1.0);
		skin_dye = mix(vec3(0.58, 0.55, 0.32), vec3(0.36, 0.48, 0.24), top);
	} else {
		// These sculpted vertices carry sRGB colour, as in the acorn shell.
		skin_dye = COLOR.rgb;
	}
	skin_p = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = skin_p.xz + vec2(skin_p.y * 0.61, skin_p.y * 0.83);
	float broad = grain_noise(q * 37.0 + vec2(4.2, 1.8));
	float fleck = grain_noise(q * 145.0 + vec2(1.6, 8.3));
	float fine = 1.0 - smoothstep(0.0009, 0.0045, length(fwidth(skin_p)));
	vec3 dye = pow(max(skin_dye, vec3(0.001)), vec3(2.2));
	dye *= 0.90 + 0.16 * broad + 0.07 * (fleck - 0.5) * fine;
	dye *= mix(vec3(0.94, 0.98, 0.92), vec3(1.09, 1.025, 0.90), broad);
	// Soft, flush pigment marks replace separate raised speckle meshes.
	// Fade them out at distance so the skin does not shimmer in play.
	if (limb_kind < 0.5 && surface_kind < 1.5) {
		vec2 spot_uv = q * 62.0;
		vec2 cell = floor(spot_uv);
		float seed = grain_hash(cell + vec2(13.4, 8.1));
		vec2 jitter = vec2(grain_hash(cell + vec2(3.1, 7.7)), grain_hash(cell + vec2(9.2, 2.4)));
		vec2 pos = (fract(spot_uv) - mix(vec2(0.29), vec2(0.71), jitter)) * vec2(1.0, 1.15);
		float dist = length(pos);
		float radius = mix(0.085, 0.205, seed);
		float aa = max(fwidth(dist), 0.015);
		float visible = 1.0 - smoothstep(0.48, 1.38, length(fwidth(spot_uv)));
		float spot = (1.0 - smoothstep(radius, radius + aa, dist)) * step(0.59, seed) * visible;
		vec3 spot_tint = mix(vec3(0.63, 0.73, 0.65), vec3(1.30, 1.15, 0.83), step(0.85, seed));
		dye *= mix(vec3(1.0), spot_tint, spot * 0.76);
	}
	if (surface_kind > 0.5 && surface_kind < 1.5) {
		vec3 cheek = (vec3(abs(skin_p.x), skin_p.y, skin_p.z) - vec3(0.050, -0.006, 0.039))
			/ vec3(0.026, 0.022, 0.032);
		float warmth = exp(-dot(cheek, cheek));
		dye *= mix(vec3(1.0), vec3(1.21, 1.015, 0.82), warmth * 0.60);
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = dye;
	ROUGHNESS = mix(0.37, 0.53, broad) + 0.018 * (fleck - 0.5) * fine;
	SPECULAR = 0.32;
	BACKLIGHT = dye * vec3(1.0, 0.87, 0.66) * (0.065 + 0.065 * rim);
}
