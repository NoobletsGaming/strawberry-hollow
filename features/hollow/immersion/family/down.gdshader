shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Lateral displacement, deflection, dampness and inverse shaft length.
// The moss holds the part below the first soft barbs, even in a gust.
instance uniform vec4 curl = vec4(0.0);
varying vec2 barbs;

void vertex() {
	float y = clamp(VERTEX.y*curl.w,0.,1.);
	float t = max(0., (y-.18)/.82);
	vec2 offset = curl.xy * (t*t);
	vec2 slope = curl.xy * (2.*t*curl.w/.82);
	barbs = VERTEX.xy;
	VERTEX.xz += offset;
	NORMAL = normalize(vec3(NORMAL.x, NORMAL.y-dot(NORMAL.xz,slope), NORMAL.z));
}

void fragment() {
	// Tight, low-contrast oblique lines in the vane disappear before
	// the projected spacing of the fibres drops below two pixels.
	float y = barbs.y*curl.w;
	float s = barbs.y - abs(barbs.x)*(.43+.39*y);
	float g = s*125.;
	float fade = 1.-smoothstep(.19,.45,fwidth(g));
	float fibre = sin(g*6.283185 + .39*sin(g*3.8)) * fade;
	vec3 c = mix(COLOR.rgb/12.92, pow((COLOR.rgb+.055)/1.055,vec3(2.4)), step(vec3(.04045),COLOR.rgb));
	ALBEDO = c * (1.+.048*fibre) * mix(vec3(1.),vec3(.83,.81,.80),curl.z);
	ROUGHNESS = mix(.84,.65,curl.z);
	SPECULAR = mix(.19,.34,curl.z);
	BACKLIGHT = c*vec3(.23,.16,.09);
}
