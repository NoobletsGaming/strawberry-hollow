shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

varying float tissue;
varying vec3 point;
varying float height;

void vertex() {
	tissue = COLOR.a;
	height = VERTEX.y;
	// All parts share this displacement, so beads stay on their leaves.
	float flex = smoothstep(0.006, 0.080, VERTEX.y);
	float phase = dot(MODEL_MATRIX[3].xz, vec2(1.7, 2.3));
	VERTEX.x += 0.00065 * flex * sin(TIME * 1.65 + phase);
	VERTEX.z += 0.00035 * flex * sin(TIME * 2.07 + phase * 0.73);
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool back = !FRONT_FACING;
	if (back) { NORMAL = -NORMAL; }
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	vec3 dye = COLOR.rgb;
	float rough = 0.66;
	float spec = 0.26;
	float through = 0.20;
	vec3 glow = vec3(0.0);

	if (tissue > 0.68 && tissue < 0.87) {
		// A fine central rib and a few shallow branching veins on each heart.
		float x = abs(UV.x);
		float t = clamp(UV.y, 0.0, 1.0);
		float aa = max(fwidth(UV.x), 0.002);
		float rib = 1.0 - smoothstep(0.018, 0.045 + aa, x);
		float line = abs(fract((t - 0.21 * x) * 4.0 + 0.5) - 0.5);
		float veins = (1.0 - smoothstep(0.02, 0.065 + fwidth(t) * 4.0, line));
		veins *= smoothstep(0.08, 0.25, x) * (1.0 - smoothstep(0.78, 1.0, t));
		float detail = 1.0 - smoothstep(0.04, 0.18, max(aa, fwidth(t)));
		dye *= 1.0 + detail * (0.21 * rib + 0.12 * veins);
		if (back) { dye *= vec3(1.08, 1.04, 0.82); }
		rough = 0.51;
		through = 0.57;
		glow = vec3(0.035, 0.043, 0.009) * edge;
	} else if (tissue > 0.40 && tissue < 0.65) {
		// Petal veins fall away at the tips and at a distance.
		float t = clamp(UV.y, 0.0, 1.0);
		float x = UV.x;
		float bend = 0.07 * sin(t * 3.4);
		float mid = 1.0 - smoothstep(0.025, 0.065 + fwidth(x), abs(x - bend));
		float side = min(abs(x - bend - 0.46 * t), abs(x - bend + 0.46 * t));
		float fine = 1.0 - smoothstep(0.018, 0.060 + fwidth(x), side);
		float detail = (1.0 - smoothstep(0.035, 0.16, fwidth(x))) * sin(PI * t);
		dye *= 1.0 - detail * (0.13 * mid + 0.075 * fine);
		if (back) { dye *= vec3(1.06, 0.97, 0.90); }
		rough = 0.48;
		through = 0.63;
		glow = dye * (0.045 + 0.095 * edge);
	} else if (tissue > 0.20 && tissue < 0.34) {
		// A solid, specular bead avoids transparent sorting on tiny plants.
		dye = mix(dye * vec3(0.76, 0.91, 0.73), vec3(0.86, 0.94, 0.72), 0.48 * edge);
		rough = 0.10;
		spec = 0.78;
		through = 0.06;
		glow = vec3(0.08, 0.10, 0.055) * edge;
	} else if (tissue > 0.08 && tissue < 0.18) {
		// A small warm catchlight, placed on the bead rather than in space.
		rough = 0.23;
		through = 0.0;
		glow = dye * 0.52;
	}
	// Roots sit in the shaded moss, rather than stopping on its surface.
	if (tissue > 0.34 && tissue < 0.97) {
		dye *= mix(0.67, 1.0, smoothstep(-0.005, 0.023, height));
	}
	ALBEDO = in_canopy(dye, point);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.62) * through;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = glow + dye * 0.018;
}
