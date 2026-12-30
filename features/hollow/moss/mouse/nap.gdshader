shader_type spatial;
render_mode unshaded;

// Hand-shaped cream markings stay with the skin as it turns. Short strokes
// die away before they can sparkle at the scale of the player's walk.
uniform vec4 coat : source_color;
uniform vec4 lining : source_color;
uniform int panel = 0;
uniform float tuck = 0.0;
uniform float swish = 0.0;
varying vec3 p;
varying vec3 local_normal;

void vertex() {
	p = VERTEX;
	local_normal = NORMAL;
	if (panel == 4) {
		// The tail curls in from the hip. Leave the buried root fixed.
		float weight = smoothstep(0.16, 1.0, UV.y);
		VERTEX.xz += weight * vec2(-0.024 * tuck + swish, 0.018 * tuck);
		VERTEX.y += weight * (0.011 * tuck + 0.32 * swish);
	}
}

float fibre(vec2 v) {
	vec3 k = fract(v.xyx * vec3(0.1031, 0.1030, 0.0973));
	k += dot(k, k.yzx + 33.33);
	return fract((k.x + k.y) * k.z);
}

float soft_noise(vec2 q) {
	vec2 cell = floor(q);
	vec2 u = smoothstep(vec2(0.0), vec2(1.0), fract(q));
	return mix(mix(fibre(cell), fibre(cell + vec2(1,0)), u.x),
		mix(fibre(cell + vec2(0,1)), fibre(cell + vec2(1,1)), u.x), u.y);
}

void fragment() {
	vec3 n = normalize(local_normal);
	float glow = smoothstep(-0.78, 0.95, dot(n, vec3(-0.44, 0.75, 0.49)));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.2);
	float bib = 0.0;
	// Fine fibres follow the coat. Keep their contrast low enough that the
	// broad shape of the animal remains visible from across the clearing.
	vec2 grain = vec2(p.x + 0.16 * p.z, p.y + 0.31 * p.z) * vec2(710.0, 920.0);
	if (panel == 1) {
		float line = -0.054 + 0.030 * exp(-p.x * p.x * 197.0) + 0.008 * sin(abs(p.x) * 13.0);
		bib = (1.0 - smoothstep(line - 0.019, line + 0.014, p.y)) * smoothstep(-0.055, 0.108, p.z);
		float sweep = p.y + 1.22 * p.x * p.x + 0.23 * p.z;
		grain = vec2(sweep * 1740.0, (p.x + 0.14 * p.z) * 280.0);
	} else if (panel == 2) {
		float d = length(vec2(p.x * 6.8, (p.y - 0.131) * 6.3));
		bib = (1.0 - smoothstep(0.75, 1.09, d)) * smoothstep(-0.04, 0.1, p.z);
	} else if (panel == 3) {
		bib = COLOR.r;
		grain = UV * vec2(630.0, 170.0);
	} else if (panel == 4) {
		bib = smoothstep(0.41, 0.96, UV.y);
		grain = UV * vec2(790.0, 115.0);
	}
	float hair = soft_noise(grain);
	float detail = 1.0 - smoothstep(0.82, 2.74, length(fwidth(grain)));
	vec3 velvet = mix(coat.rgb, lining.rgb, bib);
	// The cinnamon guards are deeper along the crown and back. Broad patches
	// break up the fine strokes, like the soft B material study.
	float patches = soft_noise(vec2(p.x * 28.0 + p.z * 17.0, p.y * 31.0 - p.z * 11.0));
	float dorsal = 0.0;
	if (panel == 1) {
		dorsal = smoothstep(-0.004, 0.108, p.y) * (0.62 + 0.38 * patches);
	} else if (panel == 2) {
		dorsal = smoothstep(0.07, 0.32, p.y) * (1.0 - bib) * (0.64 + 0.36 * patches);
	}
	velvet *= mix(vec3(1.0), vec3(0.50, 0.42, 0.38), dorsal * 0.87);
	velvet *= 0.91 + 0.16 * patches;
	vec3 shadow = vec3(0.52, 0.37, 0.35);
	velvet *= mix(shadow, vec3(1.06, 1.02, 0.98), glow);
	velvet *= 1.0 + (hair - 0.5) * 0.19 * detail;
	float fuzz = rim * (0.055 + 0.13 * smoothstep(-0.38, 0.87, n.y + 0.39 * n.x));
	ALBEDO = velvet + vec3(0.78, 0.43, 0.14) * fuzz;
}
