shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float wet = 0.0;
uniform float sunshine = 1.0;
uniform vec3 visitor = vec3(0.0);
uniform float glow = 0.0;
varying vec3 leaf_point;

float leaf_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float leaf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(leaf_hash(i), leaf_hash(i + vec2(1.0, 0.0)), f.x),
		mix(leaf_hash(i + vec2(0.0, 1.0)), leaf_hash(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	leaf_point = VERTEX;
}

void fragment() {
	// Vertex pigment is authored in sRGB, with a quiet, warm green underside.
	vec3 pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	vec2 p = vec2(leaf_point.x + 0.38*leaf_point.y, leaf_point.z + 0.71*leaf_point.y);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float broad = 1.0 - smoothstep(0.012, 0.040, footprint);
	float fine = 1.0 - smoothstep(0.0015, 0.0050, footprint);
	float mottle = 0.0;
	if (broad > 0.001) { mottle += (leaf_noise(p*24.0) - 0.5)*0.10*broad; }
	if (fine > 0.001) { mottle += (leaf_noise(p*135.0) - 0.5)*0.09*fine; }
	// Follow the midrib out to the thinner, curled lip. Use the same
	// material on the folded edge and the back to keep the rim continuous.
	float sheet = step(0.0, UV.x);
	float near_edge = min(1.0-UV.x, (1.0-abs(UV.y))*0.58);
	float bevel = (1.0-smoothstep(0.0, 0.17, near_edge))*smoothstep(0.01, 0.24, UV.x);
	float heart = sheet * (1.0-smoothstep(0.0, 0.31, abs(UV.y))) * (1.0-UV.x);
	float velvet = 0.0;
	if (sheet > 0.5 && fine > 0.001) {
		vec2 comb = vec2(UV.x * 32.0, (abs(UV.y) - 1.56*UV.x + 0.17*UV.y*UV.y) * 78.0);
		velvet = (leaf_noise(comb+vec2(mottle*2.0))-0.5) * fine;
	}
	pigment *= vec3(1.0, 1.0, 1.0) - vec3(0.24, 0.14, 0.09)*heart;
	pigment *= mix(vec3(1.0), vec3(1.20, 1.07, 0.82), bevel);
	vec3 delta = leaf_point - visitor;
	float spill = glow*exp(-50.0*dot(delta, delta));
	float grazing = 1.0-clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float through = bevel * sunshine * (0.58 + 0.42*grazing*grazing);
	ALBEDO = pigment*(1.0 + 1.33*mottle + 0.115*velvet) + vec3(0.14, 0.075, 0.018)*spill;
	ROUGHNESS = mix(0.74, 0.47, wet) + 0.08*velvet;
	SPECULAR = mix(0.15, 0.29, wet);
	BACKLIGHT = pigment * (vec3(0.38, 0.43, 0.16) + bevel*vec3(0.62, 0.41, 0.04));
	EMISSION = vec3(1.0, 0.56, 0.12)*spill*0.41 + 0.04*pigment
		+ vec3(0.22, 0.135, 0.006)*through*(1.0-0.37*wet);
	RIM = 0.09;
	RIM_TINT = 0.92;
}
