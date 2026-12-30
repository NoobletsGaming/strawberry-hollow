shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

// Roots carry an unbroken, lengthwise UV. The trunk and the older imported
// arch use a blended projection, so their UV seams do not break the bark.
uniform float root_uv = 0.0;
varying vec3 local_metres;
varying vec3 surface_axis;

void vertex() {
	local_metres = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
	surface_axis = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// Overlapping, tapered lobes make the rounded bark scales. Their irregular
// spacing and gently bending rows follow the grain through the trunk.
vec3 bark_cell(vec2 q) {
	q += vec2(0.81 * (tuft(q * 0.18) - 0.5) + 0.24 * sin(q.y * 0.66 + q.x * 0.13),
		0.48 * (tuft(q * 0.21 + vec2(18.2, 4.7)) - 0.5));
	float height = 0.05;
	float colour = 0.48;
	for (int y = -1; y <= 1; y++) {
		float row = floor(q.y) + float(y);
		float offset = mod(row, 2.0) * 0.5;
		float column = floor(q.x - offset);
		for (int x = -1; x <= 1; x++) {
			vec2 id = vec2(column + float(x), row);
			vec2 seed = vec2(hash2(id), hash2(id + vec2(37.2, 19.8)));
			vec2 centre = id + vec2(offset + 0.5, 0.5) + (seed - 0.5) * vec2(0.36, 0.30);
			vec2 d = q - centre;
			d.x += d.y * (seed.x - 0.5) * 0.42;
			float v = d.y / (0.82 + 0.19 * seed.y);
			float width = (0.64 + 0.12 * seed.x) * (1.0 - 0.26 * clamp(v, -1.0, 1.0));
			vec2 oval = vec2(d.x / width, v);
			float cap = pow(max(0.0, 1.0 - dot(oval, oval)), 0.63) * (0.85 - 0.13 * v);
			// Blend the very tops of adjacent scales where they overlap.
			float join = clamp(0.5 + 0.5 * (cap - height) / 0.14, 0.0, 1.0);
			height = mix(height, cap, join) + 0.14 * join * (1.0 - join);
			colour = mix(colour, 0.36 + 0.23 * seed.y, join);
		}
	}
	float grain = tuft(vec2(q.x * 4.1, q.y * 1.7));
	height += 0.045 * grain;
	colour += 0.12 * grain + 0.08 * height;
	float detail = 1.0 - smoothstep(0.30, 0.92, max(fwidth(q.x), fwidth(q.y)));
	return mix(vec3(0.54, 0.52, 0.50), vec3(height, colour, grain), detail);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 p = local_metres;
	vec2 q;
	if (root_uv > 0.5) {
		q = UV * vec2(8.0, 5.2);
	} else {
		// An oblique projection has no seams around the bole and remains
		// continuous across the older arch's UV islands.
		vec2 plane = vec2(p.x + 0.48 * p.z, p.y + 0.38 * p.z);
		q = plane * vec2(5.7, 4.0);
	}
	vec3 pattern = bark_cell(q);
	float h = pattern.x;
	float face = smoothstep(0.08, 0.44, h);
	vec3 dark_wood = vec3(0.054, 0.030, 0.016);
	vec3 warm_wood = mix(vec3(0.14, 0.065, 0.030), vec3(0.39, 0.215, 0.083), pattern.y);
	vec3 wood = mix(dark_wood, warm_wood, 0.48 + 0.52 * face);
	float fine = 1.0 - smoothstep(0.055, 0.24, max(fwidth(q.x), fwidth(q.y)));
	float thread = tuft(vec2(q.x * 13.1 + 1.1 * tuft(q * 2.0), q.y * 2.6));
	wood *= (0.83 + 0.27 * h) * (1.0 - 0.32 * (1.0 - smoothstep(0.10, 0.28, h)));
	wood *= 1.0 + (thread - 0.5) * 0.25 * fine;
	// Lichen gathers on the upper, sheltered surfaces in irregular patches.
	float patch = tuft(p.xz * 1.37 + p.y * 0.44) * 0.65 + tuft(p.xy * 4.2) * 0.35;
	float upward = smoothstep(0.23, 0.86, surface_axis.y);
	float moss = smoothstep(0.61, 0.79, patch) * (0.18 + 0.64 * upward);
	vec3 lichen = mix(vec3(0.067, 0.091, 0.020), vec3(0.20, 0.25, 0.050), pattern.z);
	ALBEDO = mix(wood, lichen, moss);
	// Screen-space derivatives give the cut lips a little relief without
	// requiring the source mesh to carry an extra normal texture.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float determinant = dot(dx, r1);
	vec3 gradient = sign(determinant) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(determinant) * NORMAL - 0.0095 * gradient);
	ROUGHNESS = mix(0.84, 0.97, moss);
	SPECULAR = 0.14;
}
