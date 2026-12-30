shader_type spatial;
render_mode diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform bool bark_surface = false;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = VERTEX;
	n = NORMAL;
}

void fragment() {
	float broad = tuft(vec2(p.x * 2.1, p.z * 4.7));
	float fine = tuft(vec2(p.x * 7.0, p.z * 83.0 + sin(p.x * 4.0)));
	vec3 colour;
	if (bark_surface) {
		float fibre = tuft(vec2(p.x * 14.0 + p.z * 8.0, p.y * 1.8));
		colour = mix(pow(vec3(0.30, 0.18, 0.12), vec3(2.2)),
			pow(vec3(0.55, 0.31, 0.18), vec3(2.2)), fibre);
	} else {
		// The growth rings run off the edge of the split branch.
		vec2 q = vec2(p.x * 0.43 + 0.29, p.z * 1.10 - 1.52);
		float ring = length(q) + 0.018 * broad + 0.007 * sin(p.x * 7.0);
		float stripe = 0.5 + 0.5 * sin(ring * 106.0);
		float groove = smoothstep(0.76, 0.98, stripe);
		float antialias = 1.0 - smoothstep(0.012, 0.048, fwidth(ring));
		colour = mix(pow(vec3(0.52, 0.30, 0.16), vec3(2.2)),
			pow(vec3(0.78, 0.53, 0.29), vec3(2.2)), 0.45 + 0.43 * broad);
		colour *= 1.0 - 0.18 * groove * antialias - 0.07 * fine;
		colour *= mix(0.80, 1.0, smoothstep(0.4, 0.9, abs(n.y)));
	}
	ALBEDO = colour;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;
}
