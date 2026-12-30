shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D print_art: source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float panel=0.;
varying vec2 mm;

void vertex(){
	mm=VERTEX.xz*1000.;
}

float fleck(vec2 p){
	vec3 s=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	s+=dot(s,s.yzx+33.33);
	return fract((s.x+s.y)*s.z);
}

float fibres(vec2 point){
	vec2 i=floor(point);
	vec2 w=fract(point);
	w=w*w*(3.-2.*w);
	return mix(mix(fleck(i),fleck(i+vec2(1.,0.)),w.x),
		mix(fleck(i+vec2(0.,1.)),fleck(i+vec2(1.,1.)),w.x),w.y);
}

void fragment(){
	vec3 pigment=texture(print_art,UV).rgb;
	vec2 p=mm+vec2(panel*99.,0.);
	float volume=1.-smoothstep(.32,1.24,max(fwidth(p).x,fwidth(p).y));
	float grain=.62*fibres(p*3.27)+.38*fibres(p*vec2(1.96,6.14));
	float deckle=fibres(p*.56);
	float shade=.89+.113*deckle+.137*(grain-.47)*volume;
	// Warm wood pulp, cool ink, and a narrow ridge worn pale on the folds.
	vec3 stock=mix(vec3(1.),vec3(1.019,1.,.918),volume);
	stock*=mix(1.,shade,.84*volume);
	float f=abs(mm.x);
	float edge=min(f,abs(99.-mm.x))+.179*(deckle-.5);
	float crease=exp(-edge*.301);
	float rub=exp(-edge*1.81);
	float ridge=(panel<.5 || panel>1.5)?.021:-.039;
	stock*=1.-(.169*crease-.155*rub)*volume;
	pigment=mix(pigment,vec3(.94,.807,.558),.18*rub*volume);
	pigment*=1.+ridge*exp(-.076*edge);
	ALBEDO=pigment*stock;
	ROUGHNESS=.864+grain*.083;
	SPECULAR=.215;
}
