shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"
uniform float show_amount = 1.0;
varying vec3 place;
varying vec3 carved;
void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	carved = VERTEX;
}
void fragment() {
	if (show_amount < 1.0) {
		// Coverage rather than a transparent layer. The hollow crockery still
		// sorts correctly as the third-person camera passes behind the wheel.
		float noise = fract(52.982 * fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
		if (noise >= show_amount) {discard;}
	}
	vec3 tint = pow(max(vec3(0.001), COLOR.rgb), vec3(2.2));
	float clay = smoothstep(0.03,0.18,COLOR.g-COLOR.r);
	float honey = smoothstep(0.16,0.34,COLOR.r-COLOR.g);
	vec2 coord = vec2(carved.x + carved.z, carved.y);
	float ring = grain_noise(coord * vec2(5.0, 27.0) + grain_noise(coord * 7.0) * 1.5);
	float dots = grain_noise(coord * 135.0);
	float high = min(1.0, fwidth(coord.x) * 68.0);
	tint *= 0.91 + 0.12 * (dots-.35) * (1.0-high) + honey * 0.30 * (ring-.45);
	ALBEDO = in_canopy(tint, place);
	ROUGHNESS = mix(0.67,0.31,clay) + 0.11 * (dots-.50);
	SPECULAR = 0.28 + 0.31*clay;
	RIM = 0.09 + 0.10*clay;
}
