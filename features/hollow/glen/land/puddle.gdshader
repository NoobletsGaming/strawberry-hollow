shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://features/hollow/glen/land/puddle_field.gdshaderinc"

uniform vec4 wave0 = vec4(0.0);
uniform vec4 wave1 = vec4(0.0);
uniform vec4 wave2 = vec4(0.0);
uniform vec4 wave3 = vec4(0.0);
uniform float wetness = 1.0;
uniform float morning = 1.0;
varying vec2 p;

// Each wave stores its centre, normalized age and strength.
vec2 wave_slope(vec2 at, vec4 wave) {
	vec2 delta = at - wave.xy;
	float r = length(delta);
	float h = r - wave.z * (0.48 + 0.28 * wave.w);
	float band = exp(-h * h * 1050.0);
	float tail = exp(-(h + 0.072) * (h + 0.072) * 1200.0);
	return delta / max(r, 0.001) * (band - 0.55 * tail) * (1.0 - wave.z) * wave.w;
}

// Reflect the four nearby clovers from their actual positions above the pool.
// The two components hold the leaf silhouette and its veins.
vec2 clover_reflection(vec2 q, vec2 tip, float size, float turn) {
	vec2 result = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		float angle = turn + 2.0943951 * float(i);
		vec2 dir = vec2(cos(angle), sin(angle));
		vec2 side = vec2(-dir.y, dir.x);
		vec2 d = q - tip;
		float t = dot(d, dir) / (size * 0.88);
		float w = dot(d, side) / (size * 0.53);
		float along = (t - 0.53) / 0.48;
		float shape = along * along + w * w;
		float notch = (1.0 - smoothstep(0.0, 0.18, abs(w))) * smoothstep(0.83, 1.0, t);
		float leaf = (1.0 - smoothstep(0.86, 1.07, shape + notch * 0.48)) * smoothstep(0.01, 0.08, t);
		float rib = 1.0 - smoothstep(0.012, 0.045, abs(w));
		float veins = 1.0 - smoothstep(0.018, 0.060, abs(fract((t - abs(w) * 0.22) * 5.0) - 0.5));
		result = max(result, vec2(leaf, leaf * (rib + veins * 0.55)));
	}
	return result;
}

void vertex() {
	p = VERTEX.xz;
}

void fragment() {
	float d = puddle_distance(p);
	if (d > 0.018) { discard; }
	vec2 waves = wave_slope(p, wave0) + wave_slope(p, wave1) + wave_slope(p, wave2) + wave_slope(p, wave3);
	float drift = sin(p.x * 25.0 + p.y * 13.0 + TIME * 1.3) * 0.010;
	drift += cos(p.y * 31.0 - p.x * 9.0 + TIME * 0.9) * 0.009;
	vec3 normal_world = vec3(waves.x * 0.44 + drift, 0.0, waves.y * 0.44 - drift);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * normal_world);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	vec2 canopy_uv = reflected.xz / max(reflected.y + 0.60, 0.20);
	float leaves = puddle_noise(canopy_uv * 1.65 + vec2(1.7, 5.1));
	leaves = 0.74 * leaves + 0.26 * puddle_noise(canopy_uv * 4.8);
	float canopy = smoothstep(0.36, 0.61, leaves);
	vec3 sky = mix(vec3(0.10, 0.30, 0.36), vec3(0.36, 0.56, 0.35), morning * 0.45);
	vec3 reflection = mix(sky, vec3(0.026, 0.105, 0.035), canopy * 0.94);
	if (reflected.y > 0.06) {
		vec2 hit = p + reflected.xz * (3.88 / reflected.y);
		vec2 leaves_near = clover_reflection(hit, vec2(-2.10, 2.58), 2.25, -1.5708);
		leaves_near = max(leaves_near, clover_reflection(hit, vec2(-1.90, -2.464), 2.30, 1.5708));
		leaves_near = max(leaves_near, clover_reflection(hit, vec2(3.45, 4.064), 2.30, -1.5708));
		leaves_near = max(leaves_near, clover_reflection(hit, vec2(7.20, -5.998), 2.35, 1.5708));
		vec3 clover = vec3(0.072, 0.20, 0.035) + vec3(0.09, 0.12, 0.018) * leaves_near.y;
		reflection = mix(reflection, clover, leaves_near.x * 0.93);
	}
	vec3 water = mix(vec3(0.015, 0.10, 0.075), vec3(0.06, 0.17, 0.10), smoothstep(-0.45, 0.0, d));
	float crest = clamp(length(waves), 0.0, 1.0);
	float edge_grain = smoothstep(0.77, 0.94, puddle_noise(p * 56.0));
	edge_grain *= 1.0 - smoothstep(0.010, 0.055, abs(d + 0.025));
	ALBEDO = mix(water, reflection, 0.66 + fresnel * 0.30);
	ALBEDO += vec3(0.42, 0.53, 0.36) * crest + vec3(0.30, 0.31, 0.14) * edge_grain * 0.45;
	ROUGHNESS = 0.15;
	SPECULAR = 0.80;
	ALPHA = (1.0 - smoothstep(-0.045, 0.018, d)) * (0.39 + fresnel * 0.35) * wetness;
}
