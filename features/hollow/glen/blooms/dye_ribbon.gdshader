shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform vec4 pigment : source_color = vec4(0.282, 0.353, 0.620, 1.0);
uniform float soak = 0.0;
uniform bool channel = false;
uniform float flow_progress = 0.0;
varying vec3 world_p;

void vertex() {
	// Keep the middle of the silk submerged. Only the free ends lift.
	if (!channel) {
		VERTEX.y += 0.004 * soak * sin(3.14159265 * UV.y)
			* smoothstep(0.12, 0.34, abs(UV.y - 0.48));
	}
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	if (channel) {
		// A rounded advancing meniscus, following the carved channel.
		float across = abs(UV.y * 2.0 - 1.0);
		if (UV.x > flow_progress - 0.022 * across * across) { discard; }
		float streak = (1.0 - smoothstep(0.07, 0.23, abs(UV.y - 0.32
			- 0.025 * sin(UV.x * 17.0)))) * 0.16;
		vec3 wet_ink = mix(pigment.rgb, vec3(0.91, 0.70, 0.37), streak);
		ALBEDO = underwood(wet_ink, break_light(world_p * 5.0, TIME));
		ROUGHNESS = 0.19;
		SPECULAR = 0.52;
		EMISSION = wet_ink * 0.018;
	} else {
	float wet = (1.0 - smoothstep(max(0.0, soak * 0.54 - 0.025),
		soak * 0.54 + 0.025, abs(UV.y - 0.48))) * smoothstep(0.0, 0.04, soak);
	float weave = sin(UV.x * 120.0) * sin(UV.y * 370.0);
	float fine = 1.0 - smoothstep(0.005, 0.035, length(fwidth(UV)));
	float edge = smoothstep(0.80, 1.0, abs(UV.x * 2.0 - 1.0));
	vec3 cloth = mix(vec3(0.69, 0.53, 0.33), pigment.rgb, wet * (0.88 + 0.12 * edge));
	float sheen = pow(0.5 + 0.5 * cos(UV.x * 8.0 - UV.y * 3.0), 3.0);
	cloth *= 0.95 + 0.045 * weave * fine + 0.06 * edge + 0.075 * sheen;
	ALBEDO = underwood(cloth, break_light(world_p * 5.0, TIME));
	ROUGHNESS = mix(0.68, 0.31, wet);
	SPECULAR = 0.36;
	EMISSION = cloth * 0.018;
	}
}
