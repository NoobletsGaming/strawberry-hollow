// Pastel Rooftop sky: a three-stop gradient, drifting fBm cumulus with two-tone
// lighting, high wind-stretched wisps, sun, moon, and stars. RooftopSkyCycle
// writes the palette, sun, and cloud_time uniforms; everything else is tuning.

group_uniforms Gradient;
uniform vec4 zenith_color : source_color = vec4(0.416, 0.682, 0.714, 1.0);
uniform vec4 mid_color : source_color = vec4(0.624, 0.792, 0.769, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.980, 0.710, 0.588, 1.0);
uniform vec4 ground_haze_color : source_color = vec4(0.788, 0.651, 0.710, 1.0);
uniform float mid_height : hint_range(0.0, 1.0) = 0.16;
uniform float zenith_height : hint_range(0.0, 1.0) = 0.66;
group_uniforms;

group_uniforms Sun;
// Points toward the sun (the sun light's +Z axis).
uniform vec3 sun_direction = vec3(-0.754, 0.391, -0.528);
uniform float sun_visibility : hint_range(0.0, 1.0) = 1.0;
uniform vec4 sun_glow_color : source_color = vec4(1.0, 0.761, 0.361, 1.0);
uniform float horizon_glow : hint_range(0.0, 1.0) = 0.48;
uniform float sun_halo : hint_range(0.0, 1.0) = 0.3;
uniform float sun_disc_size : hint_range(0.0, 0.1) = 0.026;
group_uniforms;

group_uniforms Night;
uniform vec3 moon_direction = vec3(0.754, 0.391, 0.528);
uniform float moon_visibility : hint_range(0.0, 1.0) = 0.0;
uniform float moon_phase : hint_range(0.0, 1.0) = 0.5;
uniform float star_visibility : hint_range(0.0, 1.0) = 0.0;
// Night sky and cloud brightness from the moon phase (1 = full moon or daytime).
uniform float sky_brightness : hint_range(0.0, 1.5) = 1.0;
group_uniforms;

group_uniforms Clouds;
uniform vec4 cloud_lit_color : source_color = vec4(1.0, 0.933, 0.722, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.639, 0.541, 0.690, 1.0);
uniform vec4 cloud_rim_color : source_color = vec4(0.980, 0.702, 0.561, 1.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.045;
uniform float cloud_scale : hint_range(0.1, 4.0) = 1.35;
uniform float cloud_puffiness : hint_range(0.0, 1.5) = 0.7;
uniform float cloud_shading : hint_range(0.0, 3.0) = 1.2;
// How much sky light fills the shaded undersides.
uniform float cloud_ambient : hint_range(0.0, 1.0) = 0.3;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.97;
uniform float cloud_horizon_fade : hint_range(0.005, 0.5) = 0.07;
// Lower values flatten the cloud deck so it races toward the horizon.
uniform float cloud_layer_curve : hint_range(0.02, 1.0) = 0.2;
uniform int cloud_detail : hint_range(2, 6) = 4;
group_uniforms;

group_uniforms Wisps;
uniform vec4 wisp_color : source_color = vec4(1.0, 0.86, 0.74, 1.0);
uniform float wisp_amount : hint_range(0.0, 1.0) = 0.5;
uniform float wisp_scale : hint_range(0.1, 4.0) = 0.8;
uniform float wisp_stretch : hint_range(1.0, 12.0) = 5.0;
group_uniforms;

group_uniforms Wind;
// World XZ direction the clouds travel toward.
uniform vec2 wind_direction = vec2(1.0, 0.35);
uniform float wind_speed : hint_range(0.0, 0.2) = 0.02;
// High wisps travel faster than the cumulus for a little parallax.
uniform float wisp_speed_scale : hint_range(0.0, 4.0) = 1.8;
// How quickly cloud shapes billow and reform while they drift.
uniform float cloud_evolution : hint_range(0.0, 0.2) = 0.03;
// Seconds of drift. RooftopSkyCycle advances this; enable use_engine_time to
// animate the material on its own.
uniform float cloud_time = 0.0;
uniform bool use_engine_time = false;
group_uniforms;

const mat2 OCTAVE_TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float total = 0.0;
	float amplitude = 0.5;
	float weight = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) {
			break;
		}
		total += amplitude * value_noise(p);
		weight += amplitude;
		p = OCTAVE_TURN * p * 2.07 + vec2(13.7, 7.1);
		amplitude *= 0.5;
	}
	return total / weight;
}

// Inverted cellular noise: round blobs that read as cumulus puffs.
float puffs(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float nearest = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 seed = vec2(hash12(cell + offset), hash12(cell + offset + 19.19));
			nearest = min(nearest, length(offset + seed - local));
		}
	}
	return 1.0 - clamp(nearest, 0.0, 1.0);
}

// Large clumps, rounded puffs, and fine fBm erosion combined into one cloud field.
float cumulus_field(vec2 p, vec2 q, int octaves) {
	float clumps = fbm(q * 0.3 + vec2(41.0, 17.0), 2);
	float billow = puffs(p * 1.1) * 0.62 + puffs(p * 2.3 + 4.7) * 0.38;
	float detail = fbm(p * 1.6, octaves);
	return clumps * 0.45 + billow * 0.45 + detail * 0.15;
}

float sky_time() {
	return use_engine_time ? TIME : cloud_time;
}

vec2 wind_heading() {
	float len = length(wind_direction);
	return len > 0.0001 ? wind_direction / len : vec2(1.0, 0.0);
}

vec2 toward_sun_flat() {
	float len = length(sun_direction.xz);
	return len > 0.0001 ? sun_direction.xz / len : vec2(0.0);
}

// Projects a view ray onto a flat cloud deck, so features shrink toward the horizon.
vec2 cloud_plane(vec3 ray, float curve) {
	return ray.xz / (max(ray.y, 0.0) + curve);
}

vec3 sky_gradient(vec3 ray) {
	float h = ray.y;
	vec3 air = mix(horizon_color.rgb, mid_color.rgb, smoothstep(-0.02, mid_height, h));
	air = mix(air, zenith_color.rgb, smoothstep(mid_height * 0.6, zenith_height, h));
	air = mix(air, ground_haze_color.rgb, smoothstep(0.01, 0.28, -h));

	// Broad warm band on the sunward side of the horizon, strongest when the sun is low.
	float flat_len = length(ray.xz);
	vec2 sun_flat = toward_sun_flat();
	float sunward = flat_len > 0.0001 ? pow(max(dot(ray.xz / flat_len, sun_flat), 0.0), 3.0) : 0.0;
	float low_sun = 1.0 - smoothstep(0.12, 0.6, sun_direction.y);
	float band = exp(-abs(h + 0.025) * 9.0) * sunward * low_sun;
	air = mix(air, sun_glow_color.rgb, band * horizon_glow * sun_visibility);

	float sun_align = max(dot(ray, normalize(sun_direction)), 0.0);
	air += sun_glow_color.rgb * pow(sun_align, 8.0) * sun_halo * sun_visibility;
	return air;
}

vec3 celestial(vec3 ray) {
	vec3 emission = vec3(0.0);
	vec3 sun = normalize(sun_direction);
	float sun_align = dot(ray, sun);
	if (sun_visibility > 0.0) {
		float disc_edge = cos(sun_disc_size);
		float core = smoothstep(disc_edge - 0.00012, disc_edge + 0.00006, sun_align);
		emission += vec3(1.65, 1.1, 0.62) * core * 1.6 * sun_visibility;
	}

	vec3 moon = normalize(moon_direction);
	float moon_align = dot(ray, moon);
	if (moon_visibility > 0.0 && moon_align > 0.992) {
		const float RADIUS = 0.038;
		float angle = TAU * moon_phase;
		float phase_z = -cos(angle);
		float lit_fraction = 0.5 + 0.5 * phase_z;
		float halo = smoothstep(0.992, 1.0, moon_align);
		float radius_squared = (1.0 - moon_align) * (2.0 / (RADIUS * RADIUS));
		float disc = 0.0;
		if (radius_squared < 1.12) {
			vec3 right = normalize(vec3(-moon.z, 0.0, moon.x));
			float face_x = dot(ray, right) / RADIUS;
			float face_z = sqrt(max(1.0 - radius_squared, 0.0));
			float lit = smoothstep(-0.035, 0.065, sin(angle) * face_x + phase_z * face_z);
			float body = 1.0 - smoothstep(0.76, 1.12, radius_squared);
			disc = body * mix(0.08, 1.0, lit);
		}
		emission += vec3(0.78, 0.86, 1.0) * (disc * 1.05 + halo * halo * 0.2 * lit_fraction) * moon_visibility;
	}

	if (star_visibility > 0.0 && ray.y > 0.0) {
		vec2 grid = vec2(atan(ray.x, -ray.z) / TAU, ray.y) * vec2(1900.0, 300.0);
		vec2 cell = floor(grid);
		float pick = hash12(cell);
		if (pick > 0.992) {
			vec2 jitter = vec2(hash12(cell + 3.1), hash12(cell + 7.7)) - 0.5;
			float point = smoothstep(0.34, 0.0, length(fract(grid) - 0.5 - jitter * 0.4));
			float twinkle = 0.65 + 0.35 * sin(sky_time() * 1.7 + pick * 400.0);
			float brightness = mix(0.35, 1.0, hash12(cell + 1.3));
			emission += vec3(0.86, 0.9, 1.0) * point * twinkle * brightness * star_visibility * smoothstep(0.02, 0.22, ray.y);
		}
	}
	return emission;
}

// The costly part of the clouds: how solid the cumulus is, how lit it is (times
// that solidity, so it can be stretched cleanly), and the high wisps.
// All in 0..1 and in rgb: the Mobile renderer keeps no usable alpha in the
// small sky passes.
vec3 cloud_shapes(vec3 ray) {
	if (ray.y <= 0.0) {
		return vec3(0.0);
	}
	float t = sky_time();
	vec2 wind = wind_heading();

	// --- High wisps: ridged noise stretched along the wind. ---
	vec2 w = cloud_plane(ray, cloud_layer_curve * 0.7) * wisp_scale;
	float along = dot(w, wind) - t * wind_speed * wisp_speed_scale * wisp_scale;
	float across = dot(w, vec2(-wind.y, wind.x));
	vec2 streak_p = vec2(along / wisp_stretch, across) * 2.6;
	float ridge = 1.0 - abs(fbm(streak_p, 4) * 2.0 - 1.0);
	float patches = smoothstep(0.42, 0.7, fbm(vec2(along, across) * 0.35 + vec2(5.2, 1.7), 2));
	float wisps = pow(ridge, 7.0) * patches;

	// --- Cumulus: warped fBm, thresholded by coverage for soft puffy edges. ---
	vec2 q = cloud_plane(ray, cloud_layer_curve) * cloud_scale - wind * t * wind_speed * cloud_scale;
	float evo = t * cloud_evolution;
	vec2 warp = vec2(
		fbm(q * 0.55 + vec2(evo, 3.1), 3),
		fbm(q * 0.55 + vec2(8.3, -evo), 3)
	);
	vec2 p = q + (warp - 0.5) * cloud_puffiness * 1.2;
	float shape = cumulus_field(p, q, max(cloud_detail - 2, 1));
	float threshold = mix(0.64, 0.4, cloud_coverage);
	float density = smoothstep(threshold, threshold + cloud_softness, shape);
	float lit = 0.0;
	if (density > 0.001) {
		// Two-tone lighting. On the deck, "outward" is up on screen, so a point
		// with less cloud above it and toward the sun is a lit top; the rest is
		// a shaded underside.
		float flat_len = max(length(ray.xz), 0.0001);
		vec2 outward = ray.xz / flat_len;
		vec2 light_step = normalize(outward * 0.75 + toward_sun_flat() * 0.6 + vec2(0.0001)) * 0.22;
		float shape_lit = cumulus_field(p + light_step, q + light_step, 1);
		lit = clamp(0.6 + (shape - shape_lit) * cloud_shading * 4.5, 0.0, 1.0);
		float core = smoothstep(threshold + cloud_softness * 0.6, threshold + cloud_softness + 0.18, shape);
		lit *= 1.0 - core * 0.4;
		lit = mix(lit, 1.0, (1.0 - density) * 0.25);
	}
	return vec3(density, lit * density, wisps);
}

// Colours the shapes. Returns cloud colour in rgb and coverage in a.
vec4 color_clouds(vec3 ray, vec3 shapes) {
	float fade = smoothstep(0.0, cloud_horizon_fade, ray.y);
	float density = shapes.r;
	float cloud_a = density * cloud_opacity * fade;
	float wisp_a = shapes.b * wisp_amount * fade * 0.85;
	float alpha = cloud_a + wisp_a * (1.0 - cloud_a);
	if (alpha <= 0.0001) {
		return vec4(0.0);
	}
	vec3 sun = normalize(sun_direction);
	float sun_align = max(dot(ray, sun), 0.0);
	float horizon_air = 1.0 - smoothstep(0.0, 0.45, ray.y);
	vec3 far_tint = mix(horizon_color.rgb, mid_color.rgb, 0.35);

	float wisp_sun = pow(sun_align, 3.0) * sun_visibility;
	vec3 wisp_col = mix(wisp_color.rgb, sun_glow_color.rgb, wisp_sun * 0.45);
	wisp_col = mix(wisp_col, far_tint, horizon_air * 0.4);

	vec3 cloud_col = vec3(0.0);
	if (cloud_a > 0.001) {
		float lit = clamp(shapes.g / density, 0.0, 1.0);
		// Sky light fills the shaded side so undersides stay soft lilac, never muddy.
		vec3 shade = mix(cloud_shadow_color.rgb, mix(mid_color.rgb, horizon_color.rgb, 0.5), cloud_ambient);
		cloud_col = mix(shade, cloud_lit_color.rgb, smoothstep(0.05, 0.95, lit));

		// Thin edges pick up a warm rim, strongest when looking toward the sun.
		float sun_view = pow(sun_align, 4.0) * sun_visibility;
		float rim = (1.0 - density) * (0.3 + 0.7 * sun_view);
		cloud_col = mix(cloud_col, cloud_rim_color.rgb, clamp(rim * 0.65, 0.0, 1.0));
		cloud_col += sun_glow_color.rgb * pow(sun_align, 12.0) * (1.0 - density * 0.6) * 0.45 * sun_visibility;

		// Aerial perspective: distant clouds melt into the horizon colour.
		cloud_col = mix(cloud_col, far_tint, horizon_air * 0.45);
	}
	vec3 color = (cloud_col * cloud_a + wisp_col * wisp_a * (1.0 - cloud_a)) / alpha;
	return vec4(color, alpha);
}

void sky() {
	vec3 ray = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		// Reflections and radiance only need the mood, not the cloud detail.
		vec3 average_cloud = mix(cloud_shadow_color.rgb, cloud_lit_color.rgb, 0.55);
		float cover = cloud_coverage * 0.35 * smoothstep(0.0, 0.3, ray.y);
		COLOR = mix(sky_gradient(ray), average_cloud, cover) * sky_brightness;
#ifdef SMALL_CLOUD_PASS
	} else if (SMALL_CLOUD_PASS) {
		COLOR = cloud_shapes(ray);
#endif
	} else {
#ifdef SMALL_CLOUD_PASS
		vec4 clouds = color_clouds(ray, SMALL_CLOUD_COLOR.rgb);
#else
		vec4 clouds = color_clouds(ray, cloud_shapes(ray));
#endif
		vec3 color = sky_gradient(ray) * sky_brightness;
		color = mix(color, clouds.rgb * sky_brightness, clouds.a);
		COLOR = color + celestial(ray) * (1.0 - clouds.a);
	}
}
