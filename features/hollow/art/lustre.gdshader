shader_type spatial;
render_mode unshaded, cull_disabled;

// A bright opening in the canopy above the beetle, a warm reflected bank
// underneath. Moving highlights give the two shells a different read from
// the satin segments on his tummy when he rolls over.
uniform float varnish : hint_range(0.,1.) = 0.44;
uniform float enamel : hint_range(0.,1.) = 0.;
varying vec3 obj;

void vertex(){
	obj = VERTEX * 1400.;
}

float dust(vec3 p){
	vec3 a=fract(p*vec3(.1099,.1311,.1247));
	a+=dot(a, a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}

void fragment(){
	vec3 n = normalize(NORMAL);
	vec3 key = normalize(vec3(-.59,.79,.38));
	vec3 cool = normalize(vec3(.58,.51,.62));
	vec3 bright = normalize(vec3(-.42,.25,.87));
	float up = .5+.5*n.y;
	float edge = pow(1.-clamp(dot(VIEW,n),0.,1.), 3.);
	float facing = max(0.,dot(key,n));
	float under = smoothstep(.12,.78,1.-up);
	vec3 tint = COLOR.rgb;
	float specks=dust(floor(obj));
	float grit = max(fwidth(obj.x)+fwidth(obj.y),fwidth(obj.z));
	float antialias = 1.-smoothstep(1.,6.,grit);
	if(enamel>0.){
		float etch = .5+.5*cos(obj.z*2.8+6.*sin(obj.x*.36+obj.y*.31))*cos(obj.x*1.7+3.*sin(obj.y*.7));
		float fire = mix(0.54,1.68,up) + .24*facing;
		tint = mix(tint,tint*vec3(.47,1.27,1.6)*fire + vec3(.032,.004,.086)*edge, enamel);
		tint *= 1. + (.32*(etch-.5)+.29*(specks-.5))*antialias;
	}
	vec3 c = tint*(vec3(.59,.54,.56) + vec3(1.79,1.57,1.35)*facing
	         + vec3(.25,.26,.38)*max(0.,dot(n,cool)) + vec3(1.20,.64,.21)*under);
	c += vec3(1.,.59,.23)*edge * (.22+.93*max(0.,n.y-.45*n.x));
	float spec = max(0.,dot(n,key));
	float fill = max(0.,dot(n,cool));
	float pearl = max(0.,dot(n,bright));
	c += varnish * (vec3(.65,.8,1.)*pow(fill,27.)*.35 + vec3(1.,.92,.76)*pow(spec,47.)*1.6
	               + vec3(1.,.94,.81)*pow(pearl,155.)*2.6 + vec3(.19,.44,1.)*pow(spec,5.)*enamel);
	c += vec3(.34,.75,1.)*smoothstep(.985,.999,specks)*enamel*antialias * (.14+.75*up);
	ALBEDO = c;
}
