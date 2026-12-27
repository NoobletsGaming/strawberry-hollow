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

void vertex() {
	p = VERTEX;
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

void fragment() {
	vec3 n = normalize(NORMAL);
	float glow = smoothstep(-0.78, 0.95, dot(n, vec3(-0.44, 0.75, 0.49)));
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.2);
	float bib = 0.0;
	vec2 grain = UV * vec2(176.0, 18.0);
	if (panel == 1) {
		float line = -0.034 + 0.028 * exp(-p.x * p.x * 197.0) + 0.010 * sin(abs(p.x) * 13.0);
		bib = (1.0 - smoothstep(line - 0.019, line + 0.014, p.y)) * smoothstep(-0.055, 0.108, p.z);
		grain = vec2(p.y + 0.28 * abs(p.x) + 0.32 * p.z, p.x) * vec2(432.0, 76.0);
	} else if (panel == 2) {
		float d = length(vec2(p.x * 6.8, (p.y - 0.131) * 6.3));
		bib = (1.0 - smoothstep(0.75, 1.09, d)) * smoothstep(-0.04, 0.1, p.z);
	} else if (panel == 3) {
		bib = COLOR.r;
	} else if (panel == 4) {
		bib = smoothstep(0.41, 0.96, UV.y);
	}
	vec2 cell = floor(grain);
	vec2 u = smoothstep(vec2(0.0), vec2(1.0), fract(grain));
	float hair = mix(mix(fibre(cell), fibre(cell + vec2(1,0)), u.x),
		mix(fibre(cell + vec2(0,1)), fibre(cell + vec2(1,1)), u.x), u.y);
	float detail = 1.0 - smoothstep(0.82, 2.74, length(fwidth(grain)));
	vec3 velvet = mix(coat.rgb, lining.rgb, bib);
	vec3 shadow = vec3(0.52, 0.37, 0.35);
	velvet *= mix(shadow, vec3(1.17, 1.09, 1.04), glow);
	velvet *= 1.0 + (hair - 0.5) * 0.24 * detail;
	float fuzz = rim * (0.17 + 0.54 * smoothstep(-0.38, 0.87, n.y + 0.39 * n.x));
	ALBEDO = velvet + vec3(0.78, 0.43, 0.14) * fuzz;
}
