shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The crown and cheeks turn with the head. The neck blends into the body.
instance uniform vec3 head_turn = vec3(0.0);
// Unset on the fledgling, which has different proportions.
instance uniform float eye_open = 0.;
varying vec3 rest_point;

mat3 turn_head(vec3 a) {
	vec3 c = cos(a);
	vec3 s = sin(a);
	mat3 rx = mat3(vec3(1, 0, 0), vec3(0, c.x, s.x), vec3(0, -s.x, c.x));
	mat3 ry = mat3(vec3(c.y, 0, -s.y), vec3(0, 1, 0), vec3(s.y, 0, c.y));
	mat3 rz = mat3(vec3(c.z, s.z, 0), vec3(-s.z, c.z, 0), vec3(0, 0, 1));
	return ry * rx * rz;
}

float grain_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float soft_grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(grain_hash(i), grain_hash(i + vec3(1, 0, 0)), f.x);
	float b = mix(grain_hash(i + vec3(0, 1, 0)), grain_hash(i + vec3(1, 1, 0)), f.x);
	float c = mix(grain_hash(i + vec3(0, 0, 1)), grain_hash(i + vec3(1, 0, 1)), f.x);
	float d = mix(grain_hash(i + vec3(0, 1, 1)), grain_hash(i + vec3(1, 1, 1)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

void vertex() {
	rest_point = VERTEX;
	float neck = smoothstep(-0.22, 0.30, VERTEX.y) * (1.0 - smoothstep(-0.04, 0.42, VERTEX.z));
	float weight = neck;
	vec3 pivot = vec3(0, 0.20, -0.24);
	mat3 turn = turn_head(head_turn);
	VERTEX = pivot + mix(VERTEX - pivot, turn * (VERTEX - pivot), weight);
	NORMAL = normalize(mix(NORMAL, turn * NORMAL, weight));
	if (COLOR.a < .8) {
		vec3 eye = -(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
		vec3 face = normalize((MODELVIEW_MATRIX*vec4(NORMAL,0.)).xyz);
		float edge = 1.-smoothstep(.05,.39,abs(dot(face,normalize(eye))));
		float close = 1.-smoothstep(4.2,8.2,length(eye));
		VERTEX += NORMAL*(.028*COLOR.a*edge*close-.0037);
	}
}

void fragment() {
	// Convert the artist's sRGB vertex colours to the linear light used by the renderer.
	vec3 col = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	// Comb the down from throat toward tail. Work in the undeformed skin
	// so the fibre direction turns with the cheeks and the whole bib.
	vec3 uvw = vec3(rest_point.x+.10*rest_point.y,rest_point.y,
		rest_point.z+.68*rest_point.y) * vec3(108.,23.,86.);
	float footprint = max(length(dFdx(uvw)), length(dFdy(uvw)));
	float detail = 1.0 - smoothstep(0.45, 1.7, footprint);
	float nap = (soft_grain(uvw) - 0.5) * detail;
	float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
	float fluff = (soft_grain(rest_point*vec3(24.,13.,26.))-.5);
	// The down against the eyelid catches less light. Use the same
	// local tangent and centre as the sockets so this follows a head turn.
	if (eye_open > 0. && rest_point.y > .22 && rest_point.z < -.30) {
		vec3 p = vec3(abs(rest_point.x)-.184,rest_point.y-.349,rest_point.z+.473);
		float r = length(vec2(dot(p.xz,vec2(.738,.675))/.078,p.y/.075));
		col *= 1.-.24*eye_open*(1.-smoothstep(.80,1.33,r));
	}
	ALBEDO = col*(1.+.24*nap+.086*fluff);
	BACKLIGHT = col*vec3(.35,.30,.21);
	EMISSION = col*vec3(.145,.112,.075)*rim;
	RIM = .17;
	RIM_TINT = .83;
	ROUGHNESS = 0.82 + 0.07 * nap;
	SPECULAR = 0.28;
}
