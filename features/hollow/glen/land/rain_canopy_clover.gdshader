shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 season_tint = vec3(1.0);
varying vec3 world_point;

void vertex() {
	// Only the free margin moves. The leaf bases remain on the petioles.
	float flex = smoothstep(0.34, 1.0, UV.y) * (0.35 + 0.65 * abs(UV.x));
	vec3 origin = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 0.93 + origin.x * 0.57 + origin.z * 0.43);
	VERTEX += vec3(0.008, 0.004, -0.003) * flex * sway;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool underside = !FRONT_FACING;
	if (underside) { NORMAL = -NORMAL; }
	float x = abs(UV.x);
	float t = clamp(UV.y, 0.0, 1.0);
	float aa = max(fwidth(UV.x), 0.001);
	float rib = 1.0 - smoothstep(0.012, 0.046 + min(aa, 0.08), x);
	rib *= smoothstep(0.015, 0.16, t) * (1.0 - smoothstep(0.80, 0.98, t));
	float curve = t - 0.22 * pow(x, 0.82) - 0.045 * x * x;
	curve += 0.008 * sin(12.0 * t + UV.x * 3.0);
	float vein_distance = abs(fract(curve * 5.4 + 0.5) - 0.5);
	float vein_aa = min(0.13, max(0.012, fwidth(curve) * 5.4));
	float veins = 1.0 - smoothstep(0.012, 0.042 + vein_aa, vein_distance);
	veins *= smoothstep(0.12, 0.26, t) * (1.0 - smoothstep(0.75, 0.99, t));
	veins *= 1.0 - smoothstep(0.025, 0.11, fwidth(t));
	float back = max(1.0 - COLOR.a, underside ? 1.0 : 0.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	float edge = max(smoothstep(0.77, 1.0, x), smoothstep(0.87, 1.0, t));
	vec3 leaf = COLOR.rgb * season_tint;
	// Thin green tissue remains green on its lower face. A narrow warm rim
	// catches the light, without transparent sorting or a second draw pass.
	leaf *= mix(vec3(1.0), vec3(0.79, 1.06, 0.87), back * 0.78);
	leaf *= 1.0 + 0.23 * rib + 0.14 * veins;
	leaf = mix(leaf, leaf * vec3(1.18, 1.06, 0.76), edge * (0.22 + 0.24 * rim));
	ALBEDO = in_canopy(leaf, world_point);
	EMISSION = leaf * (0.012 + 0.045 * rim + 0.025 * back);
	ROUGHNESS = 0.57 - 0.07 * edge + 0.08 * back;
	SPECULAR = 0.28;
}
