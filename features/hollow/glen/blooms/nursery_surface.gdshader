shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 relief_normal(vec3 n, vec3 p, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	vec3 grad = sign(det) * (dFdx(h) * a + dFdy(h) * b);
	return abs(det) > 0.000000001 ? normalize(abs(det) * n - grad) : n;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float wet = 1.0 - smoothstep(0.075, 0.19, local_p.y);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float sun = break_light(world_p * 5.0, TIME);
	vec3 dye = COLOR.rgb;
	float rough = 0.82;
	float spec = 0.28;
	float height = 0.0;
	if (kind < 0.12) {
		// The bark's fissures follow the curved dish, with broken bands along
		// the grain. Higher twigs use the same warmer, finer wood grain.
		float a = atan(local_p.z * 2.23, local_p.x * 0.93);
		vec2 ring = vec2(cos(a), sin(a));
		float warp = tuft(ring * 5.3 + local_p.y * vec2(4.0, 8.0));
		float bands = sin(local_p.y * 215.0 + warp * 8.0 + sin(a * 13.0));
		float fine = 1.0 - smoothstep(0.025, 0.17, fwidth(local_p.y * 34.0));
		float grain = tuft(local_p.xz * 21.0 + local_p.y * vec2(18.0, 27.0));
		dye *= 0.74 + 0.31 * grain + 0.095 * bands * fine;
		height = 0.0011 * grain + 0.00065 * bands * fine;
		rough = mix(0.82, 0.39, wet);
	} else if (kind < 0.37) {
		// Velvet moss: soft cushions at a distance, tiny fronds up close.
		vec2 q = local_p.xz * 125.0 + local_p.y * vec2(31.0, 47.0);
		float fine = 1.0 - smoothstep(0.035, 0.19, length(fwidth(q)));
		float mound = tuft(q * 0.095 + tuft(q * 0.044));
		float frond = tuft(q * 0.67);
		dye *= 0.72 + 0.36 * mound + 0.22 * (frond - 0.5) * fine;
		dye *= mix(vec3(0.91, 0.96, 0.83), vec3(1.06, 1.03, 0.92), mound);
		height = 0.0022 * mound + 0.0008 * frond * fine;
		rough = mix(0.85, 0.53, wet);
	} else if (kind < 0.63) {
		// Root fibres beneath the water hold a soft wet glint.
		vec2 q = local_p.xz * 95.0 + local_p.y * vec2(42.0, 21.0);
		float grain = tuft(q * 0.33);
		dye *= 0.79 + 0.30 * grain;
		height = 0.00035 * grain;
		rough = 0.42;
		spec = 0.45;
	} else {
		vec2 q = local_p.xz * 125.0 + local_p.y * vec2(37.0, 93.0);
		float fine = 1.0 - smoothstep(0.04, 0.19, length(fwidth(q)));
		float twist = sin((q.x + q.y) * 3.0);
		dye *= 0.82 + 0.24 * tuft(q * 0.30) + 0.08 * twist * fine;
		height = 0.0004 * twist * fine;
		rough = 0.76;
	}
	if (height != 0.0) { NORMAL = relief_normal(NORMAL, VERTEX, height); }
	dye *= mix(1.0, 0.84, wet * 0.62);
	ALBEDO = underwood(dye, sun);
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = ALBEDO * vec3(1.0, 0.92, 0.69) * (kind > 0.12 && kind < 0.37 ? 0.16 : 0.02);
	EMISSION = dye * (0.012 + 0.027 * edge);
}
