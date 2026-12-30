shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float half_width = 0.49;
uniform float span = 4.4;
uniform float rise = 0.0;
uniform float growth = 0.0;

vec2 strand_center(float t, float strand) {
	float a = t * 12.5663706 + strand * 2.0943951;
	return vec2((t - 0.5) * rise + 0.045 * (1.0 - sin(3.14159265 * t)) + sin(a) * 0.075,
		cos(a) * half_width * 0.63);
}

vec2 outward(vec2 edge) {
	return normalize(vec2(-edge.y, edge.x));
}

vec3 coil(float t) {
	float x = mix(-0.16, 0.16, t);
	float st = clamp(0.5 + x / span, 0.0, 1.0);
	float segment = fract(t * 2.5) * 6.0;
	float corner = min(2.0, floor(segment * 0.5));
	float u = segment - corner * 2.0;
	vec2 c = strand_center(st, corner);
	vec2 prev = strand_center(st, mod(corner + 2.0, 3.0));
	vec2 next = strand_center(st, mod(corner + 1.0, 3.0));
	vec2 n0 = outward(c - prev);
	vec2 n1 = outward(next - c);
	vec2 n = n1;
	if (u < 1.0) {
		float turn = atan(n0.x * n1.y - n0.y * n1.x, dot(n0, n1));
		float angle = atan(n0.y, n0.x) + turn * u;
		n = vec2(cos(angle), sin(angle));
	} else {
		c = mix(c, next, u - 1.0);
	}
	float radius = (0.058 + 0.019 * sin(3.14159265 * st)) * 0.97;
	vec2 radii = vec2(radius * 0.82 + 0.010, radius * 1.18 + 0.010);
	vec2 offset = radii * radii * n / length(radii * n);
	return vec3(x, c + offset);
}

void vertex() {
	float t = min(UV.y, growth);
	vec3 tangent = normalize(coil(min(1.0, t + 0.0005)) - coil(max(0.0, t - 0.0005)));
	vec3 side = normalize(cross(tangent, vec3(0.0, 1.0, 0.0)));
	vec3 up = normalize(cross(tangent, side));
	float angle = UV.x * 6.2831853;
	vec3 radial = side * cos(angle) + up * sin(angle);
	float tip = mix(0.4 + 0.6 * smoothstep(0.0, 0.025, abs(t - growth)),
		1.0, smoothstep(0.96, 1.0, growth));
	VERTEX = coil(t) + radial * 0.012 * tip;
	NORMAL = radial;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float ply = 0.5 + 0.5 * cos(18.84956 * UV.x + 130.0 * UV.y);
	ALBEDO = COLOR.rgb * (0.92 + 0.08 * ply);
	ROUGHNESS = 0.82;
	SPECULAR = 0.30;
}
