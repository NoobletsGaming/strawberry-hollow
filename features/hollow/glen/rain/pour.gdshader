shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

// Coordinates are local to this little patch, including the hit. A moving
// spout and its falling ribbon meet exactly even at a low frame rate.
uniform vec3 mouth = vec3(0.0,1.0,0.0);
uniform vec3 target = vec3(0.0,0.0,-0.2);
uniform float phase = 0.0;
uniform float pressure = 0.0;
uniform float width = 0.037;
uniform float advance = 1.0;
uniform float retreat = 0.0;
varying float edge;
varying float foam;

void vertex(){
	vec3 p = VERTEX;
	float run = UV.x;
	float part = UV2.x;
	if (part < 0.5) {
		float t = mix(retreat, advance, run);
		float a = UV.y;
		vec3 move = target-mouth;
		float k = 0.88*move.y;
		vec3 dir = normalize(move + vec3(0.0, k*(2.0*t-1.0),0.0));
		vec3 s = normalize(cross(dir, abs(dir.x) < 0.88 ? vec3(1,0,0) : vec3(0,0,1)));
		vec3 b = cross(dir,s);
		vec3 n = s*cos(a)+b*sin(a);
		float spin = 22.5*t-phase*17.0;
		float wobble = sin(spin)*0.067+0.046*cos(11.0*t+phase*9.1);
		float r = width * (0.23+0.77*pressure) * (1.0+wobble) / sqrt(1.0+1.15*t);
		r *= 1.0 - 0.7*smoothstep(0.93,1.0,run)*step(advance,0.995);
		p = mouth + move*t + vec3(0.0, k*t*(t-1.0), 0.0);
		p += n*r + b*(width*wobble*sin(3.14159*t));
		NORMAL = normalize(n+dir*0.16*cos(spin));
		edge = pow(max(0.0,sin(2.0*a+0.11*sin(spin))),14.0);
		foam = smoothstep(0.86,1.0,t);
	} else {
		float t = fract(phase * (1.9+fract(0.73*part)) + part*0.43);
		float a = 2.39996*part + 0.25*sin(phase*2.0+part);
		float height = (0.048+0.116*fract(part*0.713))*pressure;
		vec3 span = vec3(cos(a),0,sin(a)) * (0.072+0.095*fract(0.431*part));
		float size = width * (0.34+0.13*sin(2.56*part)) * (1.0-t*t) * pressure;
		size *= smoothstep(0.9,1.0,advance);
		p = p*size + target + t*span + vec3(0.0,4.0*t*(1.0-t)*height,0.0);
		edge = 0.48;
		foam = 0.65;
	}
	VERTEX=p;
}
void fragment(){
	if (!FRONT_FACING) {NORMAL = -NORMAL;}
	float rim=pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.4);
	float sheen = max(rim,edge);
	ALBEDO = mix(vec3(0.009,0.16,0.205),vec3(0.47,0.79,0.64),0.075+0.27*foam+0.61*sheen);
	EMISSION = vec3(0.75,0.98,0.90)*(0.022+0.22*sheen);
	ROUGHNESS = 0.74;
	SPECULAR = 0.0;
}
