shader_type sky;
render_mode disable_fog;

global uniform vec4 rooftop_sky_sun;
global uniform vec4 rooftop_sky_moon;
global uniform float rooftop_sky_moon_visibility;
global uniform vec4 rooftop_sky_zenith;
global uniform vec4 rooftop_sky_horizon;

vec3 preview_atmosphere(vec3 ray) {
	float zenith_weight = smoothstep(-0.025, 0.52, ray.y);
	vec3 air = mix(rooftop_sky_horizon.rgb, rooftop_sky_zenith.rgb, zenith_weight);
	float sunward = max(dot(ray, rooftop_sky_sun.xyz), 0.0);
	return air + vec3(0.27, 0.105, 0.033) * pow(sunward, 10.0) * rooftop_sky_sun.w;
}

vec3 celestial_discs(vec3 ray) {
	vec3 emission = vec3(0.0);
	float sun_alignment = dot(ray, rooftop_sky_sun.xyz);
	if (rooftop_sky_sun.w > 0.0 && sun_alignment > 0.972) {
		float core = smoothstep(0.99948, 0.99970, sun_alignment);
		float halo = smoothstep(0.972, 1.0, sun_alignment);
		emission += vec3(1.65, 0.98, 0.46) * (core * 2.1 + halo * halo * 0.37) * rooftop_sky_sun.w;
	}
	float moon_alignment = dot(ray, rooftop_sky_moon.xyz);
	if (rooftop_sky_moon_visibility > 0.0 && moon_alignment > 0.992) {
		float angle = TAU * rooftop_sky_moon.w;
		float phase_z = -cos(angle);
		float lit_fraction = 0.5 + 0.5 * phase_z;
		float halo = smoothstep(0.992, 1.0, moon_alignment);
		float disc = 0.0;
		const float RADIUS = 0.041;
		float radius_squared = (1.0 - moon_alignment) * (2.0 / (RADIUS * RADIUS));
		if (radius_squared < 1.12 && lit_fraction > 0.0001) {
			vec3 right = normalize(vec3(-rooftop_sky_moon.z, 0.0, rooftop_sky_moon.x));
			float face_x = dot(ray, right) / RADIUS;
			float face_z = sqrt(max(1.0 - radius_squared, 0.0));
			float illumination = sin(angle) * face_x + phase_z * face_z;
			float terminator = smoothstep(-0.035, 0.065, illumination);
			disc = (1.0 - smoothstep(0.76, 1.12, radius_squared)) * terminator;
		}
		emission += vec3(0.73, 0.84, 1.0) * (disc * 1.06 + halo * halo * 0.18 * lit_fraction) * rooftop_sky_moon_visibility;
	}
	return emission;
}

void sky() {
	COLOR = preview_atmosphere(EYEDIR);
	if (!AT_CUBEMAP_PASS && EYEDIR.y >= -0.035) {
		COLOR += celestial_discs(EYEDIR);
	}
}
