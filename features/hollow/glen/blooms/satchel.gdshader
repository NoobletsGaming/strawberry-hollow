shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local_p;
varying vec3 world_p;
varying float kind;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = COLOR.a;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float sun = break_light(world_p * 5.0, TIME);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	vec3 dye = COLOR.rgb;
	float rough = 0.78;
	float metal = 0.0;
	float through = 0.12;
	if (kind < 0.20) {
		// Pressed leaf fibres cross in a quiet, uneven weave.
		vec2 q = vec2(local_p.x + 0.07 * local_p.y, local_p.y + 0.42 * local_p.z) * 195.0;
		float fine = 1.0 - smoothstep(0.16, 0.85, length(fwidth(q)));
		float warp = sin(6.28318 * q.x + 0.23 * sin(q.y * 0.6));
		float weft = sin(6.28318 * q.y + 0.20 * sin(q.x * 0.5));
		dye *= 0.91 + 0.15 * tuft(local_p.xy * 37.0) + 0.045 * warp * weft * fine;
		through = 0.20;
		rough = 0.71;
	} else if (kind < 0.40) {
		float fibre = sin((local_p.x + local_p.z * 0.5) * 840.0 + local_p.y * 145.0);
		float fine = 1.0 - smoothstep(0.01, 0.08, fwidth(local_p.x + local_p.y + local_p.z));
		dye *= 0.96 + 0.08 * fibre * fine;
		rough = 0.72;
		through = 0.18;
	} else if (kind < 0.65) {
		rough = 0.38;
		metal = 0.34;
	} else {
		rough = 0.78;
		through = 0.18;
	}
	ALBEDO = underwood(dye, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.92, 0.61) * through;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.24;
	EMISSION = dye * (0.024 + 0.026 * edge);
}
