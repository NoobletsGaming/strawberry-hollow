shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// The roof is made of living leaves, with a soft, fine surface rather
	// than the long fibres of the hazel frame underneath it.
	float leaf = smoothstep(-0.025, 0.045, COLOR.g - COLOR.r);
	vec2 p = local.xz + vec2(0.41, 0.28) * local.y;
	float broad = tuft(p * 5.0);
	float fine = tuft(p * 61.0);
	float detail = 1.0 - smoothstep(0.002, 0.018, length(fwidth(p)));
	float value = 0.965 + 0.065 * broad + (fine - 0.5) * 0.105 * detail;
	float fibres = tuft(vec2(local.y * 18.0 + local.z * 3.0,
		local.x * 5.0 + local.z * 4.0));
	vec3 tint = COLOR.rgb * value * (1.0 + (fibres - 0.5) * 0.09 * (1.0 - leaf));
	tint *= mix(vec3(1.0), vec3(0.98, 1.055, 0.88), leaf);
	ALBEDO = tint;
	ROUGHNESS = mix(0.90, 0.67 + 0.08 * broad, leaf);
	SPECULAR = mix(0.12, 0.19, leaf);
	BACKLIGHT = tint * vec3(0.46, 0.53, 0.14) * leaf;
	EMISSION = tint * 0.035 * leaf;
}
