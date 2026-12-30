shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float occupied = 0.0;
uniform float cue = 0.0;
uniform int season = 0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	// UV is the rest-space XZ coordinate about the centre of this leaf.
	// Match tent_weight() in turn.gd, including the pinned rear edge.
	if (occupied > 0.0 && UV2.y < 3.5) {
		float b = max(0.0, 1.0 - dot(UV, UV));
		float t = clamp((UV.y * 0.37 - 0.165) / 0.145, 0.0, 1.0);
		float fade = 1.0 - t * t * (3.0 - 2.0 * t);
		float d_fade = -6.0 * t * (1.0 - t) / 0.145;
		float radial = pow(b, 0.75);
		vec2 grad = vec2(0.0);
		if (b > 0.0) {
			grad = -1.5 * UV / vec2(0.235, 0.37) * pow(max(b, 0.025), -0.25) * fade;
			grad.y += radial * d_fade;
		}
		float height = 0.24 * occupied;
		VERTEX.y += height * UV2.x;
		NORMAL = normalize(vec3(NORMAL.x - height * grad.x * NORMAL.y,
			NORMAL.y, NORMAL.z - height * grad.y * NORMAL.y));
	}
}

void fragment() {
	float kind = UV2.y;
	vec3 dye = COLOR.rgb;
	float rough = 0.67;
	float transmit = 0.08;
	if (kind < 1.5) {
		// Amber paper-thin blades, with remaining olive pigment in the
		// interior. The underside is paler and transmits the low evening sun.
		float cloud = soft_noise(UV * 5.4 + vec2(3.1, 1.7));
		float olive = smoothstep(0.43, 0.79, soft_noise(UV * 3.3 + vec2(7.6, 11.2)));
		float edge = smoothstep(0.74, 1.12, length(UV * vec2(1.01, 1.03)));
		olive *= 1.0 - 0.55 * edge;
		vec2 cell_uv = UV * vec2(61.0, 83.0) + cloud * 1.7;
		float detail = 1.0 - smoothstep(0.55, 1.7, length(fwidth(cell_uv)));
		float cell = soft_noise(cell_uv);
		float veinlets = (1.0 - smoothstep(0.015, 0.075, abs(cell - 0.49))) * detail;
		dye *= mix(vec3(1.09, 1.06, 0.94), vec3(0.92, 1.17, 0.79), olive * 0.72);
		dye *= 0.94 + 0.16 * cloud + 0.047 * veinlets - 0.055 * edge;
		if (kind > 0.5) { dye *= vec3(1.13, 1.11, 0.94); }
		rough = kind > 0.5 ? 0.73 : 0.57 + 0.06 * cloud;
		transmit = kind > 0.5 ? 0.30 : 0.28;
	} else if (kind < 2.5) {
		// Raised midribs catch a softer light than the waxy blade.
		dye *= vec3(1.03, 1.04, 0.94);
		rough = 0.68;
		transmit = 0.19;
	} else if (kind < 3.5) {
		rough = 0.70;
		transmit = 0.10;
	} else {
		float moss = soft_noise(UV * 18.0 + vec2(4.0, 8.0));
		float fine = 1.0 - smoothstep(0.001, 0.012, length(fwidth(UV)));
		float fibre = soft_noise(UV * vec2(260.0, 170.0) + moss);
		dye *= 0.89 + 0.18 * moss + (fibre - 0.5) * 0.15 * fine;
		rough = 0.91;
		transmit = 0.035;
	}
	vec3 season_tint = season == 0 ? vec3(1.0, 1.02, 0.97) :
		(season == 1 ? vec3(1.01, 1.01, 0.94) :
		(season == 2 ? vec3(1.06, 0.94, 0.82) : vec3(0.95, 0.98, 1.02)));
	dye *= season_tint;
	ALBEDO = dye;
	BACKLIGHT = dye * vec3(1.0, 0.87, 0.61) * transmit;
	if (kind > 2.5 && kind < 3.5) {
		EMISSION = vec3(1.0, 0.56, 0.20) * cue * 0.045;
	}
	ROUGHNESS = rough;
	SPECULAR = 0.22;
}
