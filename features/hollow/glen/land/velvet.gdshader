shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Alpha in the vertex colour identifies the tissue. All geometry is opaque.
varying vec3 point;
varying vec3 local_at;

void vertex() {
	local_at = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float leaf = smoothstep(0.30, 0.56, COLOR.a);
	float capsule = smoothstep(0.70, 0.82, COLOR.a);
	float rib = 1.0 - smoothstep(0.025, 0.24, abs(UV.x));
	vec2 q = (local_at.xz + local_at.y * vec2(0.64, -0.87)) * 220.0;
	float aa = 1.0 - smoothstep(0.10, 0.70, length(fwidth(q)));
	float grain = grain_noise(q);
	float fibres = (grain - 0.5) * aa;
	float side = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 colour = COLOR.rgb * (0.97 + 0.24 * fibres + 0.13 * leaf * rib);
	if (!FRONT_FACING) {
		colour *= mix(vec3(1.0), vec3(1.12, 1.07, 0.81), leaf);
	}
	// A small change in the cushion normal catches light on its velvet grain.
	float gx = grain_noise(q + vec2(0.20, 0.0)) - grain;
	float gz = grain_noise(q + vec2(0.0, 0.20)) - grain;
	vec3 ripple = vec3(-gx, 0.0, -gz) * (1.0 - leaf) * aa * 0.32;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * ripple);
	ALBEDO = in_canopy(colour, point);
	BACKLIGHT = ALBEDO * vec3(1.0, 0.92, 0.61) * mix(0.035, 0.32, leaf);
	ROUGHNESS = mix(mix(0.88, 0.72, leaf), 0.58, capsule);
	SPECULAR = mix(0.15, 0.27, leaf);
	RIM = 0.12;
	RIM_TINT = 0.40;
	EMISSION = colour * leaf * (0.010 + 0.018 * side);
}
