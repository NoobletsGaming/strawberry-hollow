shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Paper, leather and real pressed petals share one sewn binding. Use local
// fibres so the leaves and freckles stay fixed to the page as it turns.
varying vec3 page;
varying vec3 world;
varying vec2 grain;
varying float kind;
varying vec3 tint;

void vertex() {
	page = VERTEX;
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	grain = UV;
	tint = COLOR.rgb;
	kind = UV2.x;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = page.xz * 75.;
	float silk = grain_noise(q * vec2(1.4,3.1));
	float detail = 1. - smoothstep(.064,.18,length(fwidth(q)));
	vec3 ink = tint*(.97+.11*(silk-.4)) * (1.+.112*(grain_noise(q*11.)-.5)*detail);
	if (kind < .5) {
		float fold = smoothstep(.002,.026,abs(page.x));
		float edge = smoothstep(.88,1.,max(abs(grain.y),grain.x));
		ink *= mix(.63,1.0,fold) * (1.-.072*edge);
	} else if (kind < 1.5) {
		float line = .5+.5*sin(1600.*page.y+4.1*silk);
		ink *= .83+.17*line;
	} else if (kind > 2.5 && kind < 3.5) {
		float vein = 1.-smoothstep(.02,.14,abs(grain.x));
		float lip = smoothstep(.64,.94,abs(grain.x));
		ink *= .91 + .2*grain.y + .12*vein + .05*lip;
	}
	ALBEDO = in_canopy(ink,world);
	EMISSION = ink * (kind < .5 ? .031 : .012);
	ROUGHNESS = .85;
	SPECULAR = .09;
}
