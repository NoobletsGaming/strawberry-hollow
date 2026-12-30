shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// 0 is cut wood, 1 is moss, 2 is the dark polished eye inlay.
uniform int finish_kind = 0;
varying vec3 local_point;
varying vec3 world_point;

void vertex() {
	local_point = VERTEX;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 colour = COLOR.rgb;
	float height = 0.0;
	if (finish_kind == 0) {
		// Long fibres follow the cut of each part. Fade the smallest grain
		// before it can shimmer on the garden path.
		float bend = grain_noise(UV * vec2(3.4, 5.0) + vec2(2.1, 0.7));
		float fibre = grain_noise(vec2(UV.x * 6.0, UV.y * 32.0 + bend * 2.2));
		float fine = grain_noise(vec2(UV.x * 22.0, UV.y * 98.0 + bend * 3.8));
		float detail = 1.0 - smoothstep(0.006, 0.035, length(fwidth(UV)));
		float cut = (1.0 - smoothstep(0.018, 0.080, abs(fibre - 0.43))) * detail;
		colour *= 0.80 + 0.24 * bend + 0.31 * fibre + 0.12 * (fine - 0.5) * detail;
		colour *= 1.0 - 0.25 * cut;
		height = 0.00024 * fibre - 0.00011 * cut;
		ROUGHNESS = 0.77 + 0.10 * fibre;
		SPECULAR = 0.22;
	} else if (finish_kind == 1) {
		// Damp clumps, warm tips and short velvet fibres at touching distance.
		vec2 q = (local_point.xz + local_point.y * vec2(0.64, -0.87)) * 110.0;
		float clump = grain_noise(q * 0.49 + vec2(0.8, 2.3));
		float nap = grain_noise(q * 1.8 + clump * 1.5);
		float fine = grain_noise(q * 5.8);
		float detail = 1.0 - smoothstep(0.08, 0.42, length(fwidth(q)));
		colour *= 0.79 + 0.23 * clump + 0.22 * nap + 0.22 * (fine - 0.5) * detail;
		height = 0.00026 * nap + 0.00011 * fine * detail;
		ROUGHNESS = 0.96;
		SPECULAR = 0.10;
	} else {
		ROUGHNESS = 0.40;
		SPECULAR = 0.32;
	}
	if (finish_kind != 2) {
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		if (abs(det) > 0.00000001) {
			vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
			NORMAL = normalize(abs(det) * NORMAL - grad);
		}
	}
	ALBEDO = in_canopy(colour, world_point);
}
