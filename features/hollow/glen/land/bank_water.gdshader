shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://features/hollow/glen/land/puddle_field.gdshaderinc"

uniform vec2 centre = vec2(63.8, -40.5);
uniform vec2 radii = vec2(0.8, 1.15);
uniform float water_y = 5.95;
uniform float shade_amount = 0.0;
uniform float growth = 0.0;
uniform float morning = 1.0;
uniform vec4 wave0 = vec4(0.0);
uniform vec4 wave1 = vec4(0.0);
uniform vec4 wave2 = vec4(0.0);
uniform vec4 wave3 = vec4(0.0);
varying vec3 p;

vec2 ripple(vec2 at, vec4 wave) {
	vec2 d = at - wave.xy;
	float r = length(d);
	float h = r - wave.z * (0.49 + 0.30 * wave.w);
	float crest = exp(-h * h * 1050.0);
	float trough = exp(-(h + 0.060) * (h + 0.060) * 1150.0);
	return d / max(r, 0.0001) * (crest - 0.56 * trough) * wave.w * (1.0 - wave.z);
}

// Analytic reflections of the neighbouring tree and clovers follow the eye
// ray. Their silhouettes bend with the water normal as the ripples pass.
float trunk_hit(vec3 origin, vec3 ray, vec2 centre_xz, float radius, float bottom, float top) {
	vec2 d = ray.xz;
	vec2 q = origin.xz - centre_xz;
	float a = dot(d, d);
	float b = dot(q, d);
	float c = dot(q, q) - radius * radius;
	float discriminant = b * b - a * c;
	if (a < 0.0001 || discriminant < 0.0) { return -1.0; }
	float t = (-b - sqrt(max(discriminant, 0.0))) / a;
	float y = origin.y + ray.y * t;
	return t > 0.0 && y > bottom && y < top ? t : -1.0;
}

vec2 leaf_shape(vec2 q, vec2 tip, float size, float turn) {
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
		float leaf = (1.0 - smoothstep(0.86, 1.05, shape + notch * 0.48)) * smoothstep(0.01, 0.08, t);
		float rib = 1.0 - smoothstep(0.012, 0.045, abs(w));
		result = max(result, vec2(leaf, leaf * rib));
	}
	return result;
}

vec2 leaf_hit(vec3 origin, vec3 ray, vec3 tip, float size, float turn) {
	if (ray.y < 0.025 || tip.y <= origin.y) { return vec2(0.0); }
	float t = (tip.y - origin.y) / ray.y;
	return leaf_shape(origin.xz + ray.xz * t, tip.xz, size, turn);
}

void vertex() {
	p = VERTEX;
}

void fragment() {
	vec2 q = (p.xz - centre) / radii;
	float angle = length(q) > 0.0001 ? atan(q.y, q.x) : 0.0;
	float edge = length(q) - 1.0 - 0.04 * sin(3.0 * angle + 0.4) - 0.025 * cos(5.0 * angle - 0.4);
	if (edge > 0.025) { discard; }
	vec2 waves = ripple(p.xz, wave0) + ripple(p.xz, wave1) + ripple(p.xz, wave2) + ripple(p.xz, wave3);
	float drift = 0.010 * sin(p.x * 21.0 + p.z * 13.0 + TIME * 1.2);
	drift += 0.008 * cos(p.z * 29.0 - p.x * 8.0 + TIME * 0.8);
	vec3 perturb = vec3(waves.x * 0.43 + drift, 0.0, waves.y * 0.43 - drift);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * perturb);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL));
	vec2 sky_uv = ray.xz / max(ray.y + 0.60, 0.20);
	float leaves = 0.72 * puddle_noise(sky_uv * 1.8 + vec2(2.1, 4.7));
	leaves += 0.28 * puddle_noise(sky_uv * 5.0);
	vec3 sky = mix(vec3(0.11, 0.28, 0.32), vec3(0.35, 0.52, 0.40), morning * 0.68);
	vec3 reflection = mix(sky, vec3(0.035, 0.11, 0.035), smoothstep(0.37, 0.64, leaves) * 0.92);
	float trunk = trunk_hit(p, ray, vec2(61.8, -42.3), 1.30, 3.5, 16.0);
	float trunk_b = trunk_hit(p, ray, vec2(68.6, -32.3), 1.18, 7.0, 22.0);
	if (trunk < 0.0 || (trunk_b > 0.0 && trunk_b < trunk)) { trunk = trunk_b; }
	if (trunk > 0.0) {
		vec3 hit = p + ray * trunk;
		float bark = puddle_noise(hit.xz * 8.0 + vec2(hit.y * 0.25, hit.y * 0.13));
		reflection = mix(vec3(0.050, 0.025, 0.014), vec3(0.19, 0.085, 0.032), bark);
	}
	vec2 leaf = leaf_hit(p, ray, vec3(62.248, 7.812, -33.016), 2.10, 52.799);
	leaf = max(leaf, leaf_hit(p, ray, vec3(66.654, 10.665, -45.887), 2.20, 55.199));
	leaf = max(leaf, leaf_hit(p, ray, vec3(62.037, 7.234, -44.211), 2.12, 57.599));
	leaf = max(leaf, leaf_hit(p, ray, vec3(57.028, 5.620, -45.855), 1.75, 35.999));
	vec3 leaf_colour = vec3(0.055, 0.15, 0.026) + vec3(0.07, 0.09, 0.025) * leaf.y;
	reflection = mix(reflection, leaf_colour, leaf.x * 0.96);
	// The lamp is reflected from its position above the pool. Ripples bend its glint.
	vec3 to_lamp = vec3(63.0, 7.35, -40.35) - p;
	float along = max(dot(to_lamp, ray), 0.0);
	float lamp_d2 = dot(to_lamp - ray * along, to_lamp - ray * along);
	float lamp_glint = exp(-lamp_d2 * 95.0) + 0.18 * exp(-lamp_d2 * 4.0);
	reflection += vec3(1.0, 0.56, 0.13) * lamp_glint * mix(1.0, 0.24, shade_amount);
	// A pale frond at the lip becomes visible in the water when it grows.
	vec3 to_frond = vec3(63.45, 5.75, -38.5) - p;
	float frond_t = max(dot(to_frond, ray), 0.0);
	float frond_d2 = dot(to_frond - ray * frond_t, to_frond - ray * frond_t);
	reflection = mix(reflection, vec3(0.48, 0.62, 0.30), exp(-frond_d2 * 42.0) * growth * 0.65);
	vec3 depth = mix(vec3(0.012, 0.075, 0.062), vec3(0.07, 0.17, 0.092), smoothstep(-0.48, 0.0, edge));
	float crest = clamp(length(waves), 0.0, 1.0);
	float fleck = smoothstep(0.79, 0.96, puddle_noise(p.xz * 65.0));
	fleck *= 1.0 - smoothstep(0.02, 0.08, abs(edge + 0.045));
	ALBEDO = mix(depth, reflection, 0.67 + 0.29 * fresnel);
	ALBEDO += vec3(0.38, 0.49, 0.34) * crest + vec3(0.22, 0.24, 0.11) * fleck;
	ALPHA = (1.0 - smoothstep(-0.045, 0.025, edge)) * (0.67 + 0.24 * fresnel);
}
