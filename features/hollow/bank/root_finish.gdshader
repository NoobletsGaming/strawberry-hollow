shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform int kind = 0; // Bark, moss, or linen.
uniform vec4 base_color : source_color = vec4(1.0);
uniform bool vertex_pigment = false;
uniform bool free_tail = false;
uniform float tail_extent = 0.145;
varying vec3 local_point;
varying vec3 local_normal;
varying float instance_scale;

float hash2(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * 0.1031);
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	local_point = VERTEX;
	local_normal = NORMAL;
	instance_scale = length(MODEL_MATRIX[0].xyz);
	if (kind == 2 && free_tail) {
		// All three cloth layers and the fibres share one spatial deformation.
		// Offsetting each surface along its own normal hid the thin selvedge.
		float free_edge = smoothstep(0.016, tail_extent, length(VERTEX.xz));
		float ripple = sin(TIME * 1.7 + VERTEX.z * 13.0 + VERTEX.x * 9.0);
		float fold = sin(VERTEX.x * 42.0 - VERTEX.z * 23.0);
		VERTEX += vec3(0.39, 0.86, -0.30) * free_edge * (ripple * 0.00028 + fold * 0.00015);
	}
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 pigment = base_color.rgb;
	if (vertex_pigment) {
		pigment *= COLOR.rgb;
	}
	float relief = 0.0;
	if (kind == 0) {
		// Bark follows local Z. The source vertex pigment retains the large
		// ridges, while shorter irregular grain breaks up the shaded side.
		vec3 p = local_point;
		vec2 q = vec2((p.x + p.y * 0.38) * 75.0, p.z * 26.0);
		float warp = soft_noise(q * vec2(0.34, 0.43));
		q.x += (warp - 0.5) * 1.45 + 0.32 * sin(q.y * 1.31 + q.x * 0.17);
		q.y += 0.43 * soft_noise(q * vec2(0.51, 0.35) + 17.2);
		float footprint = max(fwidth(q.x), fwidth(q.y));
		float detail = 1.0 - smoothstep(0.34, 1.15, footprint);
		float fine = 1.0 - smoothstep(0.035, 0.22, footprint);
		float plate = soft_noise(q);
		float face = smoothstep(0.24, 0.68, plate);
		float fibre = soft_noise(q * vec2(4.7, 1.7) + vec2(warp, 0.0));
		float fleck = soft_noise(p.xz * 63.0 + p.y * vec2(24.0, 37.0));
		float tone = 1.13 + (face - 0.5) * 0.24 * detail + (fleck - 0.5) * 0.14 * detail;
		tone *= 1.0 + (fibre - 0.5) * 0.17 * fine;
		vec3 wood = pigment * tone;
		float patch = 0.68 * soft_noise(p.xz * 15.0 + p.y * 3.0)
			+ 0.32 * soft_noise(p.xz * 42.0 + p.y * 8.0);
		float moss = smoothstep(0.58, 0.80, patch)
			* smoothstep(0.18, 0.82, local_normal.y) * 0.69;
		vec3 green = mix(vec3(0.060, 0.091, 0.024), vec3(0.24, 0.30, 0.071), fibre);
		ALBEDO = mix(wood, green, moss);
		ROUGHNESS = mix(0.92, 0.98, moss);
		SPECULAR = 0.12;
		relief = (face * detail + fibre * fine * 0.20) * 0.00038 * instance_scale;
	} else if (kind == 1) {
		// The painted moss cushions keep their vertex palette. Broad colour
		// changes survive at walking distance while the tips fade gently.
		vec2 q = local_point.xz + local_point.y * vec2(0.53, 0.31);
		float clump = soft_noise(q * 31.0);
		float footprint = max(fwidth(q.x), fwidth(q.y));
		float fine = 1.0 - smoothstep(0.0015, 0.008, footprint);
		float tips = soft_noise(q * 174.0 + clump * 1.1);
		ALBEDO = pigment * (0.85 + clump * 0.26) * (1.0 + (tips - 0.5) * 0.22 * fine);
		ROUGHNESS = 0.98;
		SPECULAR = 0.10;
		relief = (clump * 0.00055 + tips * fine * 0.00018) * instance_scale;
	} else {
		// Dry, faded linen. Offset warp and weft, with a soft selvedge rather
		// than an emissive rim. Fade the weave before it becomes subpixel.
		vec2 thread_uv = UV * vec2(81.0, 34.0);
		float footprint = max(fwidth(thread_uv.x), fwidth(thread_uv.y));
		float close = 1.0 - smoothstep(0.20, 0.78, footprint);
		float warp = sin(6.283185 * thread_uv.y + 0.19 * cos(6.283185 * thread_uv.x));
		float weft = sin(6.283185 * thread_uv.x + 0.17 * warp);
		float edge = 1.0 - smoothstep(0.012, 0.062, abs(abs(UV.y - 0.5) - 0.46));
		vec3 coral = pigment * vec3(1.14, 1.08, 1.08) + vec3(0.015, 0.009, 0.008);
		ALBEDO = coral * (1.0 + close * (0.035 * warp + 0.045 * weft))
			+ vec3(0.026, 0.015, 0.012) * edge;
		ROUGHNESS = 0.96;
		SPECULAR = 0.12;
		BACKLIGHT = ALBEDO * 0.35;
		relief = (warp + weft) * close * 0.000025 * instance_scale;
	}
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float determinant = dot(dx, r1);
	if (abs(determinant) > 0.00000001) {
		vec3 gradient = dFdx(relief) * r1 + dFdy(relief) * r2;
		NORMAL = normalize(abs(determinant) * NORMAL - sign(determinant) * gradient);
	}
}
