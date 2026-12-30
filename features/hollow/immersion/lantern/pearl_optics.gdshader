shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// The sky belongs to the batch. Each bead carries only a local direction and
// strength for the nearby visitor in its MultiMesh custom data.
instance uniform float daylight = 0.0;
varying vec3 lamp_direction;
varying float lamp_strength;

void vertex() {
	vec3 local_direction = INSTANCE_CUSTOM.rgb*2.0 - 1.0;
	lamp_direction = normalize((MODELVIEW_MATRIX*vec4(local_direction, 0.0)).xyz);
	lamp_strength = INSTANCE_CUSTOM.a;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 eye = normalize(VIEW);
	float facing = clamp(dot(n, eye), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796*pow(1.0 - facing, 5.0);
	float rim = pow(1.0 - facing, 2.6);
	vec3 reflected = reflect(-eye, n);
	vec3 world_ray = normalize((INV_VIEW_MATRIX*vec4(reflected, 0.0)).xyz);
	vec3 world_normal = normalize((INV_VIEW_MATRIX*vec4(n, 0.0)).xyz);

	// A soft canopy and open sky reflected in the water. The lower arc is a
	// faint transmitted green, so the clear middle still reveals the leaf.
	float open_sky = smoothstep(-0.20, 0.72, world_ray.y);
	float canopy = 0.5 + 0.5*sin(world_ray.x*8.0 + world_ray.z*3.0)
		* cos(world_ray.z*7.0 - world_ray.y*2.0);
	vec3 environment = mix(vec3(0.12, 0.22, 0.075), vec3(0.56, 0.72, 0.67), open_sky);
	environment *= mix(0.79, 1.06, canopy);
	vec3 sun_dir = normalize(vec3(-0.386, 0.771, 0.507));
	float sun_dot = max(dot(world_ray, sun_dir), 0.0);
	float sun_soft = pow(sun_dot, 32.0)*daylight;
	float sun_glint = pow(sun_dot, 155.0)*daylight;
	float lower_arc = (1.0 - smoothstep(0.0, 0.25, abs(facing - 0.42)))
		* smoothstep(0.10, 0.78, -world_normal.y);

	// The visitor is only a small warm reflection. It never becomes a halo or
	// adds a light to the scene. All glints vary continuously with view angle.
	vec3 half_lamp = normalize(eye + normalize(lamp_direction) + vec3(0.00001));
	float lamp_dot = max(dot(n, half_lamp), 0.0);
	float lamp_soft = pow(lamp_dot, 42.0)*lamp_strength;
	float lamp_tip = pow(lamp_dot, 135.0)*lamp_strength;
	ALBEDO = mix(vec3(0.45, 0.65, 0.48), vec3(0.62, 0.72, 0.32), lower_arc*0.55);
	ROUGHNESS = 0.13;
	SPECULAR = 0.74;
	EMISSION = environment*daylight*(0.13 + 0.38*fresnel)
		+ vec3(1.0, 0.78, 0.42)*(0.22*sun_soft + 0.85*sun_glint)
		+ vec3(1.0, 0.54, 0.15)*(0.23*lamp_soft + 0.62*lamp_tip);
	ALPHA = clamp(0.10 + 0.53*rim + 0.16*sun_glint + 0.13*lamp_soft + 0.06*lower_arc,
		0.10, 0.83);
}
