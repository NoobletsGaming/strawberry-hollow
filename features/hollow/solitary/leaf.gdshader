shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Quiet pigment and pores stay attached to the folded blade. They fall
	// away at distance rather than flickering across the small grass tips.
	vec2 q = vec2(local_point.x + 0.37 * local_point.y,
		local_point.z + 0.21 * local_point.y) * 100.0;
	float pigment = tuft(q * 2.1 + vec2(1.8, 5.3));
	float pores = tuft(q * 18.4);
	float fine = 1.0 - smoothstep(0.016, 0.11, length(fwidth(q)));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = COLOR.rgb * (0.95 + 0.10 * pigment + (pores - 0.5) * 0.13 * fine)
		* mix(vec3(1.0), vec3(1.06, 1.03, 0.88), rim);
	ROUGHNESS = 0.67 + 0.10 * pigment;
	SPECULAR = 0.21;
}
