shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// The fibres run from the trunk along the root, bending around its knot.
	float along = (local.z + 37.18) / 3.20;
	float centre = -3.78 + 0.62 * smoothstep(0.0, 0.72, along);
	float across = local.x - centre + 0.16 * (local.y - 2.45);
	vec2 knot_q = vec2((along - 0.755) / 0.068, (across - 0.37) / 0.14);
	float knot = exp(-dot(knot_q, knot_q));
	float drift = tuft(vec2(along * 5.1, across * 4.1));
	float flow = across + 0.030 * sin(along * 8.3 + across * 3.0)
		+ 0.045 * drift + 0.095 * knot * sin(knot_q.y * 2.2);
	float band = tuft(vec2(flow * 20.0, along * 3.3));
	float strand = tuft(vec2(flow * 95.0, along * 8.0));
	float fine = 1.0 - smoothstep(0.002, 0.013, length(fwidth(vec2(flow, along * 0.6))));
	float lip = smoothstep(0.68, 0.86, strand) * fine;
	vec3 colour = pow(max(COLOR.rgb, vec3(0.001)), vec3(2.2));
	colour *= (0.86 + 0.24 * band - 0.13 * knot) * (1.0 - 0.16 * lip);
	ALBEDO = colour;
	ROUGHNESS = 0.88;
	SPECULAR = 0.11;
}
