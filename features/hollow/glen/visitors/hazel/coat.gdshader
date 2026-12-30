shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 dye : source_color = vec4(0.58, 0.20, 0.065, 1.0);
uniform vec4 tip : source_color = vec4(0.87, 0.46, 0.18, 1.0);
uniform vec4 cream : source_color = vec4(0.94, 0.77, 0.51, 1.0);
uniform float bib = 0.0;
uniform bool swept = false;
uniform bool face = false;
uniform float eye_open = 1.0;
uniform vec2 eye_look = vec2(0.0);
uniform vec4 socket_tint : source_color = vec4(0.45, 0.20, 0.09, 1.0);
uniform vec4 lid_tint : source_color = vec4(0.47, 0.24, 0.12, 1.0);
uniform vec4 iris_dark : source_color = vec4(0.43, 0.23, 0.11, 1.0);
uniform vec4 iris_light : source_color = vec4(0.80, 0.48, 0.22, 1.0);
uniform vec4 pupil_tint : source_color = vec4(0.15, 0.09, 0.06, 1.0);
varying vec3 p;
varying vec3 normal_x;
varying vec3 normal_y;
varying vec3 normal_z;

void vertex() {
	p = VERTEX;
	normal_x = normalize(MODELVIEW_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0));
	normal_y = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0.0, 1.0, 0.0));
	normal_z = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0));
}

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(47.71, 173.13))) * 4193.52);
}

float nap(vec2 v) {
	vec2 i = floor(v);
	vec2 f = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = swept ? UV * vec2(3.0, 1.0) : vec2(p.x + 0.35 * p.z, p.y - 0.32 * p.z);
	float broad = nap(q * 5.0);
	vec2 hair = q * vec2(172.0, 45.0) + 1.8 * broad;
	float detail = 1.0 - smoothstep(0.7, 2.1, length(fwidth(hair)));
	float strands = (nap(hair) - 0.5) * detail;
	float light = swept ? 0.40 + 0.19 * sin(3.14159 * UV.y) : 0.27 + 0.23 * broad;
	vec3 base = mix(dye.rgb, tip.rgb, light);
	if (!swept) {
		float throat = smoothstep(0.24, 0.68, p.z) * (1.0 - smoothstep(0.45, 0.88, abs(p.x)));
		throat *= 1.0 - smoothstep(0.30, 0.87, p.y);
		base = mix(base, cream.rgb, bib * throat);
		base *= 0.70 + 0.30 * smoothstep(-0.9, 0.75, p.y);
	}
	// The muzzle has a shorter, finer nap than the plume.
	base *= face ? 0.96 + 0.08 * broad + 0.065 * strands : 0.92 + 0.14 * broad + 0.11 * strands;
	float eye_mask = 0.0;
	float glint = 0.0;
	if (face) {
		// Cream grows softly across the muzzle instead of a pair of pale discs.
		vec2 muzzle_q = vec2(p.x / 0.79, (p.y + 0.37) / 0.45);
		float muzzle = (1.0 - smoothstep(0.58, 1.23, length(muzzle_q)))
			* smoothstep(0.22, 0.70, p.z);
		base = mix(base, cream.rgb * (0.83 + 0.08 * broad), 0.76 * muzzle);
		// The eye lives on the curved skull. Its warm lid shades into the coat
		// and disappears around the silhouette without an extruded button rim.
		vec3 d = normalize(p);
		for (int i = 0; i < 2; i++) {
			float side = i == 0 ? -1.0 : 1.0;
			vec3 centre = normalize(vec3(side * 0.680, 0.245, 0.691));
			vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), centre));
			vec3 up = normalize(cross(centre, across));
			float facing = smoothstep(0.32, 0.55, dot(d, centre));
			vec2 raw = vec2(dot(d, across) / 0.225, dot(d, up) / 0.322);
			raw.y += side * 0.10 * raw.x;
			float socket = (1.0 - smoothstep(0.90, 1.55, length(raw))) * facing;
			float upper = 0.72 + 0.28 * clamp(raw.y, 0.0, 1.0);
			base = mix(base, socket_tint.rgb, 0.49 * socket * upper);
			vec2 q = vec2(raw.x, raw.y / max(eye_open, 0.045));
			q.y *= 1.0 + 0.20 * pow(min(abs(q.x), 2.0), 3.0);
			float r = length(q);
			float aa = clamp(fwidth(r), 0.012, 0.16);
			float lid = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, r)) * facing;
			base = mix(base, lid_tint.rgb, 0.57 * lid);
			float inside = (1.0 - smoothstep(0.88 - aa, 0.88 + aa, r)) * facing;
			vec2 iris_q = (q - eye_look) / vec2(0.95, 0.97);
			float ir = length(iris_q);
			float iris_a = (1.0 - smoothstep(0.94 - aa, 0.94 + aa, ir)) * inside;
			vec3 amber = mix(iris_dark.rgb, iris_light.rgb, clamp(0.12 - 0.42 * q.y, 0.0, 0.58));
			base = mix(base, iris_dark.rgb * 0.72, inside);
			base = mix(base, amber, iris_a);
			float pupil_r = length((q - eye_look) / vec2(0.68, 0.82));
			float pupil = (1.0 - smoothstep(0.93 - aa, 0.93 + aa, pupil_r)) * inside;
			base = mix(base, pupil_tint.rgb, pupil);
			float spark = (1.0 - smoothstep(0.12, 0.23, length(q - eye_look - vec2(-0.27, 0.33)))) * inside;
			base = mix(base, vec3(0.92, 0.79, 0.57), spark * 0.87);
			float crease = (1.0 - smoothstep(0.025, 0.075, abs(raw.y + 0.12 * (1.0 - raw.x * raw.x))))
				* (1.0 - smoothstep(0.82, 1.03, abs(raw.x))) * facing * (1.0 - eye_open);
			base = mix(base, lid_tint.rgb, 0.65 * crease);
			vec3 slope = across * clamp(raw.x, -1.0, 1.0) + up * clamp(raw.y, -1.0, 1.0);
			vec3 slope_view = normal_x * slope.x + normal_y * slope.y + normal_z * slope.z;
			NORMAL = normalize(NORMAL + slope_view * inside * eye_open * 0.20);
			eye_mask = max(eye_mask, inside);
			glint = max(glint, spark);
		}
	}
	ALBEDO = base;
	ROUGHNESS = mix(0.92, 0.26, eye_mask);
	SPECULAR = mix(0.14, 0.52, eye_mask);
	RIM = mix(0.13, 0.05, eye_mask);
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.6);
	EMISSION = base * (0.008 + 0.045 * edge) + vec3(0.028, 0.020, 0.010) * glint;
}
