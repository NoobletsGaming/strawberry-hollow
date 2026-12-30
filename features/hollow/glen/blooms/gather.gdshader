shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying float material_kind;
varying vec3 local_point;
varying vec3 world_point;

void vertex() {
	material_kind = COLOR.a;
	local_point = VERTEX;
	if (material_kind > 0.65 && material_kind < 0.87) {
		// Leaves move a little at their tips. The stems and cut ends stay put.
		float wave = sin(TIME * 1.8 + dot(MODEL_MATRIX[3].xz, vec2(1.7, 2.3)));
		float flex = smoothstep(0.04, 0.42, VERTEX.y);
		VERTEX.x += wave * 0.006 * flex;
		VERTEX.z += sin(TIME * 2.3 + VERTEX.x * 7.0) * 0.004 * flex;
	}
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float sun = break_light(world_point * 5.0, TIME);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	vec3 dye = COLOR.rgb;
	float rough = 0.86;
	float through = 0.08;
	vec3 rim = vec3(0.0);
	if (material_kind > 0.65 && material_kind < 0.87) {
		// Warm transmitted light makes the thin blades legible from behind.
		rough = 0.55;
		through = 0.58;
		rim = vec3(0.038, 0.043, 0.009) * edge;
		if (!FRONT_FACING) { dye = mix(dye, dye * vec3(1.08, 1.04, 0.82), 0.55); }
	} else if (material_kind > 0.38 && material_kind < 0.65) {
		// Silvery moss keeps a soft, warm highlight on its tips.
		rough = 0.82;
		through = 0.24;
		rim = vec3(0.026, 0.031, 0.017) * edge;
	} else {
		vec2 q = vec2((local_point.x + local_point.z * 0.67) * 26.0, local_point.y * 13.0);
		float fine = 1.0 - smoothstep(0.04, 0.18, length(fwidth(q)));
		float fibres = sin(q.x * 10.0 + 3.0 * tuft(q * 0.6) + q.y);
		dye *= 0.88 + 0.21 * tuft(q * 0.53) + 0.045 * fibres * fine;
	}
	ALBEDO = underwood(dye, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.60) * through;
	ROUGHNESS = rough;
	SPECULAR = 0.24;
	EMISSION = rim * (0.55 + 0.45 * sun) + dye * 0.025;
}
