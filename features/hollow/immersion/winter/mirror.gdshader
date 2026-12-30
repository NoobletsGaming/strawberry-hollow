shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Local XZ, seconds since contact (-1 means none), and the edge chill.
instance uniform vec4 water_touch = vec4(0.0, 0.0, -1.0, 0.0);
varying vec3 local_point;
varying vec3 right_view;
varying vec3 back_view;

void vertex() {
	local_point = VERTEX;
	right_view = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	back_view = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec2 p = local_point.xz;
	float radius = length(p);
	float age = water_touch.z;
	float chill = clamp(water_touch.w, 0.0, 1.0);
	float crest = 0.0;
	vec2 slope = vec2(0.0);
	if (age >= 0.0 && age < 1.28) {
		vec2 delta = p - water_touch.xy;
		float d = length(delta);
		float front = 0.001 + 0.099 * age;
		float distance_from_front = d - front;
		float sigma = 0.008 + 0.003 * age;
		float q = distance_from_front / sigma;
		float envelope = exp(-0.5 * q * q);
		float fade = smoothstep(0.0, 0.055, age) * (1.0 - smoothstep(0.22, 1.28, age));
		// Suppress the wave at the wall and below a pixel in the distance.
		float pixel = max(length(dFdx(p)), length(dFdy(p)));
		fade *= (1.0 - smoothstep(0.118, 0.130, radius)) * (1.0 - smoothstep(0.008, 0.028, pixel));
		float phase = 196.34954 * distance_from_front;
		crest = envelope * cos(phase) * fade;
		float derivative = 0.00042 * envelope * fade
			* (-196.34954 * sin(phase) - distance_from_front / (sigma * sigma) * cos(phase));
		slope = derivative * delta / max(d, 0.0001) * smoothstep(0.0003, 0.004, d);
	}
	vec3 n = normalize(NORMAL - right_view * slope.x - back_view * slope.y);
	NORMAL = n;
	float facing = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - facing, 5.0);
	vec3 reflected = normalize((INV_VIEW_MATRIX * vec4(reflect(-normalize(VIEW), n), 0.0)).xyz);
	float sky = smoothstep(-0.24, 0.79, reflected.y);
	float canopy = 0.5 + 0.5 * sin(5.0 * reflected.x + 2.0 * reflected.z)
		* cos(4.0 * reflected.z - reflected.y);
	vec3 reflected_colour = mix(vec3(0.075, 0.175, 0.147), vec3(0.28, 0.42, 0.44), sky);
	reflected_colour *= mix(0.89, 1.04, canopy);
	float peach = pow(max(dot(reflected, normalize(vec3(-0.386, 0.771, 0.507))), 0.0), 6.0);
	reflected_colour = mix(reflected_colour, vec3(0.51, 0.32, 0.23), 0.24 * peach);
	vec3 water = mix(vec3(0.050, 0.151, 0.123), vec3(0.087, 0.209, 0.168), sky * 0.65);
	float rim = smoothstep(0.111, 0.131, radius);
	float fleck = 0.5 + 0.5 * sin(76.0 * p.x + 23.0 * p.y + 0.8) * cos(83.0 * p.y - 19.0 * p.x);
	float frost = chill * smoothstep(0.119, 0.131, radius) * smoothstep(0.26, 0.74, fleck);
	vec3 colour = mix(water, reflected_colour, 0.20 + 0.48 * fresnel);
	colour += vec3(0.015, 0.027, 0.021) * crest;
	ALBEDO = mix(colour, vec3(0.42, 0.54, 0.50), 0.34 * frost);
	ALPHA = clamp(0.57 + 0.18 * fresnel + 0.09 * rim + 0.08 * frost, 0.0, 0.94);
	ROUGHNESS = 0.19 + 0.19 * frost;
	SPECULAR = 0.48;
}
