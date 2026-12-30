shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 skin : source_color = vec4(0.70,0.46,0.31,1.0);
uniform vec4 light_skin : source_color = vec4(0.88,0.63,0.45,1.0);
uniform vec4 cheek : source_color = vec4(0.68,0.36,0.27,1.0);
uniform vec4 lid : source_color = vec4(0.32,0.20,0.15,1.0);
uniform vec4 sclera : source_color = vec4(0.79,0.72,0.58,1.0);
uniform vec4 iris_dark : source_color = vec4(0.19,0.27,0.20,1.0);
uniform vec4 iris_light : source_color = vec4(0.42,0.42,0.24,1.0);
uniform vec4 pupil : source_color = vec4(0.10,0.12,0.09,1.0);
uniform vec4 brow_tint : source_color = vec4(0.34,0.20,0.12,1.0);
uniform float eye_open = 1.0;
uniform vec2 eye_look = vec2(0.0);
uniform float smile = 0.0;
varying vec3 p;
varying vec3 nx;
varying vec3 ny;
varying vec3 nz;

float fleck(vec2 at, vec2 centre, float radius) {
	float dist = length(at-centre);
	float aa = clamp(fwidth(dist),0.001,0.025);
	return 1.0-smoothstep(radius-aa,radius+aa,dist);
}

void vertex() {
	p = VERTEX;
	nx = normalize(MODELVIEW_NORMAL_MATRIX * vec3(1.0,0.0,0.0));
	ny = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0.0,1.0,0.0));
	nz = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0.0,0.0,1.0));
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 d = normalize(p);
	float warm = clamp(0.32 + 0.08 * d.y, 0.0, 1.0);
	vec3 base = mix(skin.rgb, light_skin.rgb, warm);
	float blush = 0.0;
	float eye_mask = 0.0;
	float glint = 0.0;
	float brow = 0.0;
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		// Eyebrows are softly tapered marks on the face, so their edges
		// remain stable when they cover only a fraction of a pixel.
		float bx = (side*d.x-0.365)/0.17;
		float by = d.y-(0.31+0.040*(1.0-bx*bx)+0.022*smile);
		float bw = 0.022+0.016*max(0.0,1.0-abs(bx));
		float baa = clamp(fwidth(by),0.004,0.12);
		float ba = (1.0-smoothstep(max(0.0,bw-baa),bw+baa,abs(by)));
		ba *= min(1.0,bw/baa)*(1.0-smoothstep(0.69,1.12,abs(bx)));
		brow = max(brow,ba*smoothstep(0.58,0.80,d.z));
		vec2 cheek_q = (d.xy - vec2(side * 0.58, -0.24)) / vec2(0.24,0.16);
		float cheek_a = (1.0 - smoothstep(0.10,1.40,length(cheek_q))) * smoothstep(0.32,0.67,d.z);
		blush = max(blush, cheek_a);
		vec3 centre = normalize(vec3(side * 0.39,0.03,0.92));
		vec3 across = normalize(cross(vec3(0.0,1.0,0.0),centre));
		vec3 up = normalize(cross(centre,across));
		float facing = smoothstep(0.60,0.79,dot(d,centre));
		vec2 q = vec2(dot(d,across) / 0.24, dot(d,up) / 0.22);
		q.y += side * q.x * 0.075;
		float socket = (1.0 - smoothstep(0.95,1.55,length(q))) * facing;
		base = mix(base, lid.rgb, 0.12 * socket);
		q.y /= max(eye_open,0.045);
		q.y *= 1.0 + 0.36 * pow(min(abs(q.x),2.0),3.0);
		float r = length(q);
		float aa = clamp(fwidth(r),0.015,0.15);
		float rim = (1.0 - smoothstep(1.0-aa,1.0+aa,r)) * facing;
		float upper = smoothstep(-0.20,0.60,q.y);
		base = mix(base,lid.rgb,rim * (0.28 + 0.56 * upper));
		float white = (1.0 - smoothstep(0.84-aa,0.84+aa,r)) * facing;
		base = mix(base,sclera.rgb * (0.89 - 0.07 * upper),white);
		vec2 iq = (q - eye_look) / vec2(0.59,0.81);
		float iris = (1.0 - smoothstep(0.94-aa,0.94+aa,length(iq))) * white;
		vec3 green = mix(iris_dark.rgb,iris_light.rgb,clamp(0.27 - 0.31 * iq.y,0.0,0.60));
		base = mix(base,green,iris);
		float dark = (1.0 - smoothstep(0.92-aa,0.92+aa,length(iq / vec2(0.54,0.65)))) * iris;
		base = mix(base,pupil.rgb,dark);
		float spark = (1.0 - smoothstep(0.13,0.23,length(iq - vec2(-0.29,0.36)))) * iris;
		float small = (1.0 - smoothstep(0.08,0.15,length(iq - vec2(0.31,-0.26)))) * iris;
		base = mix(base,vec3(0.95,0.87,0.68),0.87 * spark + 0.43 * small);
		vec3 slope = across * clamp(q.x,-1.0,1.0) + up * clamp(q.y,-1.0,1.0);
		NORMAL = normalize(NORMAL + (nx*slope.x + ny*slope.y + nz*slope.z) * white * eye_open * 0.11);
		eye_mask = max(eye_mask,white);
		glint = max(glint,spark);
	}
	base = mix(base,cheek.rgb,0.52 * blush * (1.0-eye_mask));
	base = mix(base,brow_tint.rgb,0.91*brow);
	float nose = (1.0 - smoothstep(0.35,1.3,length((d.xy - vec2(0.0,-0.15)) / vec2(0.17,0.12)))) * smoothstep(0.65,0.89,d.z);
	base = mix(base,cheek.rgb,0.21 * nose);
	float nostril = 0.0;
	float freckles = 0.0;
	for (int i=0; i<2; i++) {
		float side = i==0 ? -1.0 : 1.0;
		nostril = max(nostril,fleck(d.xy,vec2(side*0.086,-0.195),0.021));
		freckles = max(freckles,fleck(d.xy,vec2(side*0.30,-0.22),0.017));
		freckles = max(freckles,fleck(d.xy,vec2(side*0.42,-0.27),0.020));
		freckles = max(freckles,fleck(d.xy,vec2(side*0.54,-0.20),0.016));
		freckles = max(freckles,fleck(d.xy,vec2(side*0.64,-0.29),0.018));
	}
	base = mix(base,lid.rgb,0.38 * nostril * smoothstep(0.70,0.90,d.z));
	base = mix(base,lid.rgb,0.26 * freckles * smoothstep(0.62,0.85,d.z));
	ALBEDO = base;
	ROUGHNESS = mix(0.82,0.25,eye_mask);
	SPECULAR = mix(0.19,0.50,eye_mask);
	RIM = mix(0.12,0.04,eye_mask);
	// A restrained warm fill from one side keeps the unlit cheek legible.
	float bounce = max(0.0,dot(d,normalize(vec3(-0.78,-0.18,0.56))));
	bounce *= bounce;
	EMISSION = base*vec3(1.0,0.68,0.40)*(0.018+0.085*bounce)*(1.0-0.85*eye_mask)
		+ vec3(0.018,0.014,0.008)*glint;
}
