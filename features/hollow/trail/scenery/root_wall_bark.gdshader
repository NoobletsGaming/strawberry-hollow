shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;
varying vec3 axis;

void vertex() {
	local = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Project through the raised roots and wall together. The large, wandering
	// bands follow the grain; short cuts appear only where the grain breaks.
	vec2 plane = vec2(local.z + 0.47 * local.x, local.y + 0.20 * local.x);
	float sweep = tuft(plane * vec2(1.15, 0.67) + vec2(4.3, 8.6));
	float bend = tuft(plane * vec2(3.2, 1.25) + vec2(17.1, 2.8));
	vec2 grain = plane + vec2((sweep - 0.5) * 0.25 + (bend - 0.5) * 0.057,
		(bend - 0.5) * 0.085);
	float ridge = tuft(grain * vec2(4.1, 0.91) + vec2(3.8, 1.7));
	float ledge = tuft(grain * vec2(9.4, 2.3) + vec2(9.2, 3.6));
	float breaks = tuft(grain * vec2(2.7, 2.8) + vec2(1.6, 12.7));
	float fibre = tuft(grain * vec2(25.0, 5.1) + vec2(6.4, 15.8));
	float footprint = max(fwidth(grain.x), fwidth(grain.y));
	float broad = 1.0 - smoothstep(0.075, 0.24, footprint);
	float middle = 1.0 - smoothstep(0.028, 0.115, footprint);
	float fine = 1.0 - smoothstep(0.011, 0.042, footprint);
	float furrow = (1.0 - smoothstep(0.018, 0.100, abs(ridge - 0.43)))
		* smoothstep(0.36, 0.67, breaks) * middle;
	float split = (1.0 - smoothstep(0.014, 0.065, abs(ledge - 0.59)))
		* smoothstep(0.62, 0.82, breaks) * middle;
	float face = mix(0.5, smoothstep(0.17, 0.82, ridge), broad);
	float height = 0.58 * face + 0.20 * (ledge - 0.5) * middle
		+ 0.085 * (fibre - 0.5) * fine - 0.20 * furrow - 0.09 * split;

	vec3 umber = vec3(0.078, 0.037, 0.017);
	vec3 amber = vec3(0.385, 0.205, 0.086);
	float warmth = 0.25 + 0.40 * face + 0.20 * sweep + 0.09 * (ledge - 0.5) * middle;
	vec3 bark = mix(umber, amber, warmth);
	bark *= 1.0 - 0.38 * furrow - 0.20 * split + 0.15 * (fibre - 0.5) * fine;

	// Moisture gathers at the foot and on upward-facing shelves. Broad
	// patches leave the warm ridges visible between the green cushions.
	float patch = 0.69 * tuft(plane * vec2(1.45, 1.18) + vec2(8.4, 3.1))
		+ 0.31 * tuft(plane * vec2(5.6, 5.0) + vec2(1.2, 9.7));
	float basal = 1.0 - smoothstep(0.12, 0.76 + patch * 0.65, local.y);
	float shelf = smoothstep(0.18, 0.88, axis.y);
	float moss = clamp(smoothstep(0.42, 0.76, patch) * (0.09 + 0.76 * basal + 0.37 * shelf), 0.0, 0.89);
	vec3 green = mix(vec3(0.060, 0.086, 0.020), vec3(0.23, 0.28, 0.059),
		0.34 * ledge + 0.32 * fibre * fine + 0.34 * patch);
	ALBEDO = mix(bark, green, moss);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - 0.023 * grad);
	ROUGHNESS = mix(0.86, 0.98, moss);
	SPECULAR = 0.12;
}
