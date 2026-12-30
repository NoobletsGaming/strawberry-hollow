shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec4 season_tint : source_color = vec4(1.0);
varying vec3 wood;

void vertex() {
	wood = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Petals carry half alpha in the vertex colour. The mesh stays opaque.
	float petal = 1.0 - step(0.75, COLOR.a);
	float u = abs(UV.x);
	float t = UV.y;
	float fine = 1.0 - smoothstep(0.035, 0.22, length(fwidth(UV)));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float rib = 1.0 - smoothstep(0.025, 0.085 + fwidth(u), u);
	float vein_line = t * 6.0 - 1.25 * u + 0.08 * sin(5.0 * u + 3.0 * t);
	float veins = 1.0 - smoothstep(0.012, 0.058 + fwidth(vein_line), abs(fract(vein_line) - 0.5));
	vec3 dye = mix(COLOR.rgb * season_tint.rgb, COLOR.rgb, petal);
	dye *= 1.0 + fine * mix(0.075 * rib + 0.025 * veins, 0.028 * rib + 0.012 * veins, petal);
	if (!FRONT_FACING) {
		dye *= mix(vec3(1.00, 0.95, 0.79), vec3(0.98, 0.91, 0.82), petal);
	}
	float sun = break_light(wood, TIME);
	ALBEDO = underwood(dye, sun);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.91, 0.60) * mix(0.40, 0.55, petal);
	EMISSION = dye * 0.026 + mix(vec3(0.055, 0.065, 0.008), vec3(0.075, 0.056, 0.024), petal) * edge;
	ROUGHNESS = mix(0.64, 0.54, petal);
	SPECULAR = mix(0.20, 0.24, petal);
}
