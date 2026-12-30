shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float ripeness : hint_range(0.0, 1.0) = 0.0;
uniform vec4 cream : source_color = vec4(0.79, 0.84, 0.42, 1.0);
uniform vec4 blush : source_color = vec4(0.98, 0.36, 0.17, 1.0);
uniform vec4 ruby : source_color = vec4(0.69, 0.12, 0.10, 1.0);
varying vec3 wood;

void vertex() {
	wood = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}

void fragment() {
	// The tip colours first. Periodic angular noise keeps the seam continuous.
	float a = UV.x * 6.2831853;
	float t = UV.y;
	float mottle = 0.039 * sin(a * 5.0 + t * 13.0)
		+ 0.024 * sin(a * 11.0 - t * 19.0)
		+ 0.013 * cos(a * 17.0 + t * 31.0);
	float edge = 1.14 - 1.32 * ripeness;
	float red = smoothstep(edge - 0.12, edge + 0.12, t + mottle);
	vec3 ripe_colour = mix(ruby.rgb, blush.rgb,
		clamp(0.30 + 0.24 * sin(a * 3.0 + 0.7) + 0.20 * (1.0 - t) + mottle, 0.0, 1.0));
	// A warmer shoulder and soft skin keep the fruit from reading as glazed
	// ceramic. Vertex colour darkens the shallow pockets around each achene.
	vec3 skin = mix(cream.rgb, ripe_colour, red);
	skin = mix(skin, mix(skin, vec3(1.0, 0.51, 0.23), 0.12),
		red * (1.0 - smoothstep(0.03, 0.24, t)));
	float sun = break_light(wood, TIME);
	ALBEDO = underwood(skin * COLOR.rgb * (0.98 + mottle * 0.38), sun);
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.68, 0.41) * (0.15 + 0.09 * red);
	EMISSION = vec3(1.0, 0.39, 0.16) * grazing * red * 0.018;
	ROUGHNESS = mix(0.64, 0.48, red) + mottle * 0.23;
	SPECULAR = mix(0.23, 0.28, red);
}
