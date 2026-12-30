shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://features/hollow/glen/land/field.gdshaderinc"
varying vec3 world_p;

// The three values follow the caller's sunlight, warm glow and air clarity.
uniform vec3 sky_light = vec3(0.65, 0.5, 0.5);
uniform int season = 0;
varying vec3 pigment;
varying vec2 leaf_uv;
varying float leaflet;

void vertex() {
	float flex = UV2.x;
	float phase = TIME * 1.42 + VERTEX.x * 2.8 + VERTEX.z * 1.7;
	float breath = sin(phase) + 0.32 * sin(phase * 1.73 + VERTEX.z * 4.1);
	float wind = mix(0.3, 1.45, sky_light.z);
	VERTEX.x += flex * 0.00115 * breath * wind;
	VERTEX.z += flex * 0.00065 * cos(phase * 1.13) * wind;
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	pigment = COLOR.rgb;
	leaf_uv = UV;
	leaflet = UV2.y;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float rib = (1.0 - smoothstep(0.0, 0.38, abs(leaf_uv.x))) * leaflet;
	vec3 tone = vec3(1.0);
	if (season == 1) { tone = vec3(1.04, 1.00, 0.89); }
	if (season == 2) { tone = vec3(1.13, 0.91, 0.71); }
	if (season == 3) { tone = vec3(0.85, 0.92, 0.90); }
	vec3 light_tint = mix(vec3(0.94, 0.98, 0.94), vec3(1.10, 1.04, 0.92),
		clamp(0.55 * sky_light.x + 0.45 * sky_light.y, 0.0, 1.0));
	ALBEDO = in_canopy(pigment * tone * light_tint * (1.0 + 0.07 * rib), world_p);
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = pigment * rim * rim * (0.013 + 0.049 * sky_light.x);
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
