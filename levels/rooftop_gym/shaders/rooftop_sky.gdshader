shader_type sky;
render_mode disable_fog;

uniform vec3 sun_direction = vec3(-0.754, 0.391, -0.528);
uniform vec4 mint_sky : source_color = vec4(0.51, 0.72, 0.74, 1.0);
uniform vec4 peach_horizon : source_color = vec4(0.98, 0.71, 0.59, 1.0);
uniform vec4 distant_haze : source_color = vec4(0.79, 0.65, 0.71, 1.0);

vec3 atmosphere(vec3 ray) {
	float above_horizon = smoothstep(-0.032, 0.245, ray.y);
	vec3 air = mix(peach_horizon.rgb, mint_sky.rgb, above_horizon);
	air = mix(air, distant_haze.rgb, smoothstep(0.012, 0.29, -ray.y));
	float sunward = pow(max(dot(ray.xz, normalize(sun_direction.xz)), 0.0), 3.0);
	float horizon_glow = exp(-abs(ray.y + 0.025) * 9.0) * sunward;
	return mix(air, vec3(1.0, 0.76, 0.36), horizon_glow * 0.48);
}

void sky() {
	COLOR = atmosphere(EYEDIR);
}
