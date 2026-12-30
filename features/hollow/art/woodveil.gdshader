shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, shadows_disabled;

uniform vec3 cover = vec3(.094,.0,.0);
uniform vec3 sweep = vec3(1.,0.,.0);
varying vec3 feet;
varying vec3 normal_y;
varying float crown;
varying float tone;
void vertex(){
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	feet=p;
	normal_y=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	crown=1.-smoothstep(.25,.7,COLOR.a);
	tone=INSTANCE_CUSTOM.x;
	float air=sin(TIME*.69+p.x*.18+p.z*.061)+.43*sin(TIME*1.13+p.z*.31);
	VERTEX.x+=air*crown*.071;
}
float seed(vec2 p){
	vec3 q=fract(p.xyx*vec3(.315,.267,.273));
	q+=dot(q,q.yzx+21.471);
	return fract(q.z*(q.y+q.x));
}
float smooth_grain(vec2 p){
	vec2 cell=floor(p);
	vec2 w=fract(p);
	w=w*w*(3.-2.*w);
	return mix(mix(seed(cell),seed(cell+vec2(1.,0.)),w.x),
			mix(seed(cell+vec2(.0,1.)),seed(cell+vec2(1.,1.)),w.x),w.y);
}
void fragment(){
	vec2 spot=feet.xz+feet.y*vec2(.63,.28);
	float grove=smooth_grain(spot*.167)*.48+smooth_grain(spot*.581)*.29
			+smooth_grain(spot*1.26)*.15+smooth_grain(spot*3.76)*.08;
	float bright=smoothstep(.27,.69,grove+normal_y.y*.105);
	float streak=smooth_grain(vec2(UV.x*24.+feet.y*.031,UV.y*.306));
	float bark=mix(.69,1.13,streak);
	float vein=mix(.63,1.09,smoothstep(.29,.82,smooth_grain(spot*6.57)));
	float high=smoothstep(1.,32.,feet.y);
	float low_sun=clamp(sweep.y+sweep.z*.83,.0,1.);
	vec3 base=COLOR.rgb*mix(bark,vein,crown);
	vec3 green=mix(vec3(.041,.087,.07),vec3(.41,.52,.11),bright)*(.73+high*.25);
	vec3 plant=mix(base,green,crown*.32);
	plant*=mix(.73,1.06,tone);
	float d=length(VERTEX);
	float mist=smoothstep(24.,166.,d);
	plant*=.39+bright*.53+high*.13;
	ALBEDO=mix(plant,vec3(.067,.125,.12),mist*.51);
	vec3 haze=mix(vec3(.023,.034,.071),vec3(.105,.199,.162),sweep.x);
	haze=mix(haze,vec3(.274,.156,.129),low_sun);
	EMISSION=haze*(.27+mist*.75);
	EMISSION+=vec3(.085,.087,.065)*sweep.x*cover.y*mist;
	float fringe=pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),3.);
	EMISSION+=vec3(.278,.244,.071)*(sweep.x*.7+sweep.y*.56)*crown*bright*fringe;
	ROUGHNESS=1.;
}
