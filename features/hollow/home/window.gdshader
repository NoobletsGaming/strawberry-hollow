shader_type spatial;
render_mode unshaded;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float daylight = 0.0;
uniform float hour = 19.0;
varying vec2 glass;
varying vec2 parallax;

void vertex() {
	glass = VERTEX.xy * 2.0;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	parallax = vec2(dot(eye, normalize(MODEL_MATRIX[0].xyz)),
		dot(eye, normalize(MODEL_MATRIX[1].xyz))) * 0.09;
}

// Pigments are mixed in linear light, as on the rest of the room's wood.
vec3 pigment(vec3 rgb) {
	return pow(rgb, vec3(2.2));
}

float ridge(float x, float phase) {
	return 0.13 * sin(x * 2.4 + phase) + 0.06 * sin(x * 5.1 - phase)
		+ 0.042 * tuft(vec2(x * 12.0, phase));
}

vec3 leaf(vec3 below, vec2 p, vec2 at, float angle, vec2 extent, vec3 ink) {
	float c = cos(angle);
	float s = sin(angle);
	vec2 q = p - at;
	q = vec2(c * q.x + s * q.y, -s * q.x + c * q.y) / extent;
	q.x /= max(0.65, 1.0 - 0.26 * q.y);
	float d = dot(q, q);
	float cover = 1.0 - smoothstep(0.87, 1.02, d);
	float dome = sqrt(max(0.0, 1.0 - min(d, 1.0)));
	float midrib = 1.0 - smoothstep(0.015, 0.048, abs(q.x));
	float veins = 1.0 - smoothstep(0.025, 0.080, abs(fract(q.y * 2.8 - abs(q.x) * 0.75) - 0.5));
	vec3 lit = ink * (0.63 + 0.37 * dome + 0.08 * q.x);
	lit = mix(lit, lit * 1.25, 0.30 * midrib + 0.12 * veins);
	return mix(below, lit, cover);
}

float twig(vec2 p, vec2 a, vec2 b, float width) {
	vec2 d = b - a;
	float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	return 1.0 - smoothstep(width * (1.0 - 0.55 * t),
		width * (1.38 - 0.55 * t), length(p - a - t * d));
}

vec3 blossom(vec3 below, vec2 p, vec2 at, float radius, float turn, float warmth, float night, float ivory) {
	vec2 q = (p - at) / radius;
	float d = length(q);
	// Five gently scalloped petals, with a warm centre and a darker underside.
	float x = dot(q, vec2(cos(turn), sin(turn))) / max(d, 0.001);
	float x2 = x * x;
	float petal = 0.76 + 0.18 * x * (16.0 * x2 * x2 - 20.0 * x2 + 5.0);
	float mask = 1.0 - smoothstep(petal - 0.08, petal + 0.08, d);
	vec3 rose = mix(pigment(vec3(0.66, 0.35, 0.42)), pigment(vec3(0.98, 0.76, 0.65)),
		clamp(0.48 + q.y * 0.22 + warmth * 0.20, 0.0, 1.0));
	rose = mix(rose, pigment(vec3(0.46, 0.34, 0.44)), night * 0.46);
	rose = mix(rose, pigment(vec3(0.95, 0.87, 0.69)) * (1.0 - 0.24 * night), ivory);
	float centre = 1.0 - smoothstep(0.14, 0.27, d);
	rose = mix(rose, pigment(vec3(0.94, 0.66, 0.29)), centre);
	return mix(below, rose, mask);
}

void fragment() {
	// The glass stays in its frame while the distant view shifts a little as
	// the viewer moves. Near leaves shift farther than the far hills.
	vec2 p = glass + parallax * 0.23;
	float dawn = clamp(daylight, 0.0, 1.0);
	float h = mod(hour + 24.0, 24.0);
	float night = max(1.0 - smoothstep(4.4, 6.1, h), smoothstep(20.2, 22.4, h));
	float dawn_glow = (h - 6.2) / 1.6;
	float dusk_glow = (h - 18.5) / 1.7;
	float gold = max(exp(-dawn_glow * dawn_glow), exp(-dusk_glow * dusk_glow));
	vec3 sky_top = mix(pigment(vec3(0.37, 0.61, 0.73)), pigment(vec3(0.12, 0.19, 0.32)), night);
	sky_top = mix(sky_top, pigment(vec3(0.68, 0.51, 0.54)), 0.58 * gold);
	vec3 horizon = mix(pigment(vec3(0.83, 0.83, 0.68)), pigment(vec3(0.32, 0.36, 0.48)), night);
	horizon = mix(horizon, pigment(vec3(0.96, 0.67, 0.42)), 0.77 * gold);
	vec3 scene = mix(horizon, sky_top, smoothstep(-0.05, 0.87, p.y));
	// Broad wisps move very slowly above the far canopy.
	float cloud = 0.68 * tuft(vec2(p.x * 2.1 + TIME * 0.003, p.y * 8.0))
		+ 0.32 * tuft(vec2(p.x * 5.9, p.y * 15.0));
	vec3 cloud_ink = mix(pigment(vec3(0.85, 0.84, 0.74)), pigment(vec3(0.32, 0.36, 0.47)), night);
	cloud_ink = mix(cloud_ink, pigment(vec3(0.95, 0.70, 0.49)), gold * 0.69);
	scene = mix(scene, cloud_ink, 0.42 * smoothstep(0.55, 0.79, cloud) * smoothstep(0.08, 0.36, p.y));
	// A few stars and a soft moon sit behind the hills after dark.
	vec2 star_grid = p * vec2(31.0, 39.0);
	vec2 star_cell = floor(star_grid);
	vec2 star_at = vec2(hash2(star_cell + 3.1), hash2(star_cell + 17.3)) * 0.68 + 0.16;
	float star = (1.0 - smoothstep(0.025, 0.12, length(fract(star_grid) - star_at)))
		* step(0.83, hash2(star_cell + 9.7)) * night * smoothstep(0.08, 0.26, p.y);
	float moon_d = length(p - vec2(-0.37, 0.58));
	float moon = (1.0 - smoothstep(0.063, 0.074, moon_d)) * night;
	scene += pigment(vec3(0.79, 0.84, 0.81)) * (star + moon * 0.85 + night * 0.13 * exp(-moon_d * 9.0));
	// Successive slopes get deeper in colour as they approach the window.
	for (int layer = 0; layer < 3; layer++) {
		float n = float(layer);
		float line = 0.16 - 0.25 * n + ridge(p.x * (1.0 + n * 0.24), 1.1 + n * 2.6) * (0.80 + 0.18 * n);
		float canopy = tuft(vec2(p.x * (15.0 + 5.0 * n), p.y * (25.0 + 4.0 * n)) + n * 15.0);
		float mask = 1.0 - smoothstep(line - 0.018, line + 0.012, p.y - 0.025 * canopy);
		vec3 shade = mix(pigment(vec3(0.20, 0.29, 0.25)), pigment(vec3(0.36, 0.48, 0.30)), dawn);
		vec3 light = mix(pigment(vec3(0.39, 0.46, 0.32)), pigment(vec3(0.63, 0.70, 0.39)), dawn);
		shade = mix(shade, pigment(vec3(0.13, 0.22, 0.27)), night * 0.61);
		light = mix(light, pigment(vec3(0.32, 0.40, 0.37)), night * 0.54);
		float brush = tuft(p * vec2(64.0 + n * 9.0, 91.0 + n * 8.0));
		vec3 slope = mix(shade, light, clamp(0.13 + 0.13 * n + 0.48 * canopy + 0.08 * brush, 0.0, 1.0));
		scene = mix(scene, slope, mask);
	}
	// Short strokes follow the slope of the meadow. Larger patches break up
	// the fine grass marks before they reach the foreground of the pane.
	float meadow = 1.0 - smoothstep(-0.24, -0.13, p.y);
	float patches = tuft(vec2(p.x * 4.3 + p.y * 1.7, p.y * 8.1));
	float furrows = tuft(vec2(p.x * 8.0 + p.y * 4.0, p.y * 20.0));
	float grass = 0.60 * tuft(vec2(p.x * 39.0 + p.y * 12.0, p.y * 114.0))
		+ 0.40 * tuft(vec2(p.x * 83.0 - p.y * 19.0, p.y * 157.0));
	vec3 grass_ink = mix(pigment(vec3(0.27, 0.40, 0.26)), pigment(vec3(0.65, 0.66, 0.35)),
		clamp(0.02 + 0.42 * patches + 0.20 * furrows + 0.34 * grass, 0.0, 1.0));
	grass_ink = mix(grass_ink, pigment(vec3(0.16, 0.25, 0.27)), night * 0.55);
	scene = mix(scene, grass_ink, meadow * 0.73);
	// Small wildflowers grow in patches, with their positions jittered within
	// each cell. They stay behind the nearer tree and the worn path.
	vec2 field = p * vec2(32.0, 47.0);
	vec2 cell = floor(field);
	vec2 jitter = vec2(hash2(cell + 2.7), hash2(cell + 11.8)) * 0.64 + 0.18;
	float speck = (1.0 - smoothstep(0.055, 0.17, length(fract(field) - jitter)))
		* step(0.92, hash2(cell + 27.4)) * smoothstep(0.36, 0.65, patches) * meadow;
	vec3 field_flower = mix(pigment(vec3(0.84, 0.66, 0.35)), pigment(vec3(0.82, 0.62, 0.65)), hash2(cell + 5.2));
	scene = mix(scene, field_flower * (1.0 - 0.35 * night), speck);
	// The worn footpath curves up to the flowering tree. Its brush marks get
	// finer toward the hill, and the grass remains visible at either edge.
	float depth = smoothstep(-1.02, -0.48, p.y);
	float trail_x = mix(-0.23, 0.34, depth) + 0.095 * sin(depth * 5.3);
	float trail_width = mix(0.25, 0.038, depth);
	float trail_grain = tuft(p * vec2(42.0, 91.0));
	float edge_grass = tuft(p * vec2(29.0, 64.0));
	float path = (1.0 - smoothstep(trail_width * 0.62, trail_width * 1.32,
		abs(p.x - trail_x) + 0.028 * (trail_grain - 0.5)))
		* (1.0 - smoothstep(-0.53, -0.43, p.y + 0.022 * edge_grass));
	vec3 earth = mix(pigment(vec3(0.48, 0.36, 0.26)), pigment(vec3(0.76, 0.59, 0.38)), dawn);
	scene = mix(scene, earth * (0.74 + 0.35 * trail_grain), 0.73 * path);
	// The roots meet the path, and the trunk's bent forks support the sprays.
	vec2 root_shadow = (p - vec2(0.34,-0.555)) / vec2(0.17,0.035);
	scene *= 1.0 - 0.20 * (1.0 - smoothstep(0.55,1.1,length(root_shadow))) * meadow;
	float trunk = twig(p, vec2(0.29,-0.53), vec2(0.255,-0.45), 0.043);
	trunk = max(trunk, twig(p, vec2(0.255,-0.45), vec2(0.248,-0.37), 0.034));
	trunk = max(trunk, twig(p, vec2(0.248,-0.37), vec2(0.27,-0.29), 0.028));
	trunk = max(trunk, twig(p, vec2(0.27,-0.29), vec2(0.29,-0.13), 0.023));
	trunk = max(trunk, twig(p, vec2(0.29,-0.13), vec2(0.28,0.05), 0.017));
	trunk = max(trunk, twig(p, vec2(0.25,-0.34), vec2(0.16,-0.23), 0.023));
	trunk = max(trunk, twig(p, vec2(0.16,-0.23), vec2(0.10,-0.08), 0.017));
	trunk = max(trunk, twig(p, vec2(0.10,-0.08), vec2(-0.05,0.10), 0.012));
	trunk = max(trunk, twig(p, vec2(0.27,-0.29), vec2(0.40,-0.19), 0.022));
	trunk = max(trunk, twig(p, vec2(0.40,-0.19), vec2(0.48,-0.08), 0.016));
	trunk = max(trunk, twig(p, vec2(0.48,-0.08), vec2(0.65,0.12), 0.012));
	trunk = max(trunk, twig(p, vec2(0.27,-0.23), vec2(0.38,0.21), 0.014));
	trunk = max(trunk, twig(p, vec2(0.29,-0.50), vec2(0.17,-0.55), 0.021));
	trunk = max(trunk, twig(p, vec2(0.28,-0.50), vec2(0.39,-0.55), 0.020));
	float bark_line = tuft(vec2(p.x * 97.0 + sin(p.y * 13.0) * 1.7, p.y * 22.0));
	vec3 bark = mix(pigment(vec3(0.27, 0.19, 0.16)), pigment(vec3(0.56, 0.39, 0.27)), 0.23 + 0.61 * bark_line);
	scene = mix(scene, bark * (1.0 - 0.42 * night), trunk * 0.98);
	// Several unequal sprays grow from the forks. A shaded layer of leaves
	// gives them volume, while the individual flowers break up the silhouette.
	vec3 green = mix(pigment(vec3(0.27, 0.39, 0.22)), pigment(vec3(0.61, 0.65, 0.32)), dawn * 0.54 + 0.26);
	green = mix(green, pigment(vec3(0.21, 0.30, 0.28)), night * 0.57);
	float crown_a = length((p - vec2(0.025, 0.105)) / vec2(0.23, 0.15));
	float crown_b = length((p - vec2(0.48, 0.105)) / vec2(0.26, 0.17));
	float crown_c = length((p - vec2(0.25, 0.25)) / vec2(0.25, 0.16));
	float crown_d = length((p - vec2(0.63, 0.19)) / vec2(0.13, 0.10));
	crown_d = min(crown_d, min(crown_a, min(crown_b, crown_c)));
	if (crown_d < 1.24) {
		float leaves = tuft(p * vec2(42.0, 53.0));
		float shade = tuft(p * vec2(15.0, 24.0) + 4.1);
		float crown = 1.0 - smoothstep(0.91, 1.06, crown_d + 0.20 * (leaves - 0.5));
		float lift = clamp(0.22 + 0.40 * shade + 0.30 * leaves + p.y * 0.26, 0.0, 1.0);
		scene = mix(scene, green * mix(0.49, 1.18, lift), crown);
	}
	for (int i = 0; i < 70; i++) {
		float f = float(i);
		float a = f * 2.39996;
		float seed = hash2(vec2(f, 5.7));
		vec2 centre;
		if (i < 22) {
			centre = vec2(0.025, 0.105) + vec2(cos(a) * 0.21, sin(a) * 0.13) * sqrt((f + 0.6) / 22.0);
		} else if (i < 46) {
			centre = vec2(0.48, 0.105) + vec2(cos(a) * 0.25, sin(a) * 0.15) * sqrt((f - 21.4) / 24.0);
		} else {
			centre = vec2(0.25, 0.25) + vec2(cos(a) * 0.23, sin(a) * 0.14) * sqrt((f - 45.4) / 24.0);
		}
		if (abs(p.x - centre.x) < 0.09 && abs(p.y - centre.y) < 0.09) {
			vec2 direction = normalize(vec2(cos(a) * 0.66, 0.56 + sin(a) * 0.28));
			vec2 crosswise = vec2(-direction.y, direction.x);
			float stem = twig(p, centre - direction * 0.051, centre + direction * 0.034, 0.0045);
			scene = mix(scene, bark, stem * 0.9);
			float angle = atan(-direction.x, direction.y);
			scene = leaf(scene, p, centre - direction * 0.012 + crosswise * 0.016,
				angle - 0.85, vec2(0.013, 0.031), green * (0.83 + 0.25 * seed));
			scene = leaf(scene, p, centre - direction * 0.004 - crosswise * 0.013,
				angle + 0.87, vec2(0.014, 0.027), green * (0.90 + 0.17 * seed));
			scene = blossom(scene, p, centre + direction * 0.027, 0.020 + 0.011 * seed,
				seed * 6.2831, gold, night, 0.23 * seed);
		}
	}
	// Lamplight and fireflies are visible around the branches after dusk.
	for (int i = 0; i < 9; i++) {
		float a = float(i) * 2.39996 + 0.7;
		vec2 lamp_at = vec2(0.26, -0.12) + vec2(cos(a) * 0.28, sin(a) * 0.15);
		float d = length(p - lamp_at);
		float lamp = (1.0 - smoothstep(0.006, 0.014, d)) + 0.16 * exp(-d * 32.0);
		scene += pigment(vec3(1.0, 0.69, 0.31)) * lamp * max(0.12 * gold, night * 0.93);
	}
	// A hazel spray sits close to the glass. It shifts more than the hills
	// when the viewer moves and has a curved stem and differently sized leaves.
	vec2 front = glass + parallax * 1.65;
	float sprig = twig(front, vec2(-1.14, 0.87), vec2(-0.78, 0.49), 0.014);
	sprig = max(sprig, twig(front, vec2(-0.78, 0.49), vec2(-0.40, 0.30), 0.010));
	sprig = max(sprig, twig(front, vec2(-0.78, 0.49), vec2(-0.66, 0.14), 0.008));
	scene = mix(scene, bark, sprig);
	scene = leaf(scene, front, vec2(-0.98,0.76), -0.90, vec2(0.056,0.125), green);
	scene = leaf(scene, front, vec2(-0.91,0.53), 0.63, vec2(0.069,0.129), green * 0.87);
	scene = leaf(scene, front, vec2(-0.76,0.65), -0.25, vec2(0.060,0.119), green * 1.08);
	scene = leaf(scene, front, vec2(-0.69,0.44), 1.05, vec2(0.063,0.121), green);
	scene = leaf(scene, front, vec2(-0.56,0.36), -0.62, vec2(0.049,0.102), green * 1.09);
	scene = leaf(scene, front, vec2(-0.69,0.27), 0.56, vec2(0.046,0.091), green * 0.90);
	scene = leaf(scene, front, vec2(-0.42,0.30), -1.13, vec2(0.039,0.081), green);
	// The nearer branch arches over the opening. Its blossom and folded
	// leaves move more than the distant tree when Chibi shifts her view.
	float bough = twig(front, vec2(-0.86,0.55), vec2(-0.52,0.68), 0.014);
	bough = max(bough, twig(front, vec2(-0.52,0.68), vec2(-0.17,0.75), 0.010));
	bough = max(bough, twig(front, vec2(-0.17,0.75), vec2(0.18,0.72), 0.007));
	scene = mix(scene, bark, bough);
	for (int i = 0; i < 11; i++) {
		float t = float(i) / 10.0;
		float seed = hash2(vec2(float(i), 18.1));
		vec2 at = vec2(-0.80 + 0.95 * t, 0.58 + 0.18 * sin(t * 1.83));
		float sign_leaf = mod(float(i), 2.0) * 2.0 - 1.0;
		vec2 dir = normalize(vec2(0.34 + 0.38 * seed, sign_leaf));
		float angle = atan(-dir.x, dir.y);
		scene = leaf(scene, front, at + dir * 0.058, angle,
			vec2(0.030 + 0.015 * seed, 0.066 + 0.028 * seed), green * (0.73 + 0.35 * seed));
		if (i == 2 || i == 5 || i == 8) {
			scene = blossom(scene, front, at + vec2(0.012,-0.035), 0.043 + 0.009 * seed,
				seed * 6.2831, gold, night, 0.87);
		}
	}
	float edge = smoothstep(0.62, 1.15, length(p));
	scene *= 1.0 - 0.17 * edge;
	float glint = (1.0 - smoothstep(0.006, 0.020, abs(p.x + 0.48 * p.y + 0.52)))
		* smoothstep(0.13, 0.72, p.y);
	ALBEDO = scene + glint * 0.025;
}
