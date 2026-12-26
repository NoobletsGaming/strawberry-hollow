shader_type spatial;
render_mode ambient_light_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler3D distances : filter_linear, repeat_disable;
uniform sampler2D paper : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color;
uniform float print_weight;
uniform vec4 repeat_offset;
uniform int finish;
uniform vec3 foot = vec3(-20.0);
uniform vec3 left_sole = vec3(-20.0);
uniform vec3 right_sole = vec3(-20.0);
uniform vec3 second = vec3(-20.0);
uniform vec3 third = vec3(-20.0);
varying vec3 room;
varying vec3 grain;
varying vec3 face;

void vertex(){
	room=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	grain=VERTEX;
}
float fleck(vec2 uv) {
	vec3 p=fract(uv.xyx*vec3(.1031,.103,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float wash(vec2 uv) {
	vec2 i=floor(uv),f=fract(uv);
	f=f*f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1,0)),f.x),mix(fleck(i+vec2(0,1)),fleck(i+1.),f.x),f.y);
}
// Distances to the static room surfaces, stored in 1/320 m units.
// Read along the receiver normal at three scales so even chair rails have weight.
float cavity(vec3 p,vec3 n,float radius) {
	vec3 uv=(p+n*radius+vec3(5,0,8))/vec3(10,6,8);
	return smoothstep(.06,.94,(texture(distances,uv).r*.796875+.009)/radius);
}
float footfall(vec3 p,vec3 at) {
	vec3 d=p-at;
	float rise=abs(d.y);
	return (1.-smoothstep(.03,.38,rise))*(.47*exp(-dot(d.xz,d.xz)*39.)+.18*exp(-dot(d.xz,d.xz)*8.));
}
float garden(vec2 v){
	vec2 sun=v*vec2(7.,5.);
	float leaves=wash(sun)+.44*wash(sun*2.8);
	return .35+.65*smoothstep(.45,.74,leaves);
}
float light_pane(vec2 v,vec2 halfsize){
	vec2 d=abs(v);
	vec2 edge=smoothstep(halfsize-.06,halfsize+.05,d);
	return (1.-edge.x)*(1.-edge.y);
}
float wood(vec2 p){
	float bend=wash(p*vec2(2.,6.));
	float cut=p.y*145.+bend*4.8+wash(p*vec2(4.,23.))*1.8;
	float fade=1.-smoothstep(.48,3.1,fwidth(cut));
	float rings=sin(cut)+.47*sin(cut*2.13);
	return .886+.15*bend+.095*wash(p*vec2(4.,98.))+.053*rings*fade;
}
void fragment(){
	vec3 p=room,n=normalize(face);
	// The existing orbit can enter the stair cheek and the east reveal.
	// Only cut away nearby set dressing on the room-facing side of the lens.
	vec3 eye=CAMERA_POSITION_WORLD;
	float depth=length(p-eye);
	// At the top of the flight the orbit grazes the wall-side handrail.
	// Clear that rail as the lens enters its width, leaving the paper behind it.
	if (eye.y>3.14 && eye.y<4.32 && eye.z< -7.37 && eye.x<1.
			&& p.x<.68 && p.y>2.69 && p.z< -7.54 && p.z> -7.797
			&& finish!=3 && depth<clamp((-7.37-eye.z)*4.8,0.,1.2)) { discard; }
	// The frame on the east landing sits proud of the wall by a few cm.
	// Keep it out of the view when looking along the wall from behind it.
	if (eye.y>3.35 && eye.x>2.18 && eye.x<2.46 && eye.z< -4.46
			&& p.x>2.18 && p.x<2.369 && p.z> -6.7 && p.z< -5.97
			&& p.y>4.14 && p.y<4.94 && finish!=3) { discard; }
	if (eye.y<2.26 && eye.z< -6.12 && eye.x<.44 && eye.x> -3.54
			&& p.z< -6.29 && p.x<.56 && p.y>.3 && p.z>eye.z-.42
			&& depth<clamp((-6.12-eye.z)*4.,0.,2.55)) { discard; }
	if (eye.y>3.37 && eye.x>4.43 && eye.z> -3.1 && p.x>4.49 && p.x<eye.x+.08
			&& depth<clamp((eye.x-4.43)*2.2,0.,.94)) { discard; }
	vec3 a=abs(n);
	vec2 uv=p.xz*a.y+p.xy*a.z+p.zy*a.x;
	vec3 c=dye;
	float tooth=wash(uv*240.);
	float mottled=wash(uv*4.3)*.57+wash(uv*14.8)*.43;
	float upper=smoothstep(2.76,3.,p.y);
	float rough=.74;
	if (finish==1 || finish==2 || finish==7) {
		vec2 boards=finish==2 ? p.xz : grain.xz*a.y+grain.xy*a.z+grain.zy*a.x;
		c*=wood(boards);
		if(finish==7 && p.x<.544 && p.z< -6.65 && p.z> -7.65 && n.y>.8 && p.y<2.99){
			float lip=fract((p.x+3.712)*4.);
			c*=.79+.29*smoothstep(.1,.8,1.-lip)+.34*(1.-smoothstep(.03,.13,lip));
		}
		rough=.53;
	} else if (finish==3) {
		vec3 ink=texture(paper,UV*repeat_offset.xy+repeat_offset.zw).rgb;
		vec3 wall=mix(vec3(1.,.815,.635),vec3(1.,.764,.544),upper);
		c=wall*mix(vec3(1.),ink,print_weight);
	} else if (finish==4 || finish==5) {
		float fade=1.-smoothstep(.45,2.8,length(fwidth(uv))*400.);
		float thread=sin(uv.x*650.)*cos(uv.y*635.);
		c*=.91+.12*tooth+.065*mottled+.055*thread*fade;
		c+=vec3(.125,.095,.071)*pow(1.-abs(dot(NORMAL,VIEW)),3.);
		if(finish==5){
			vec2 cell=fract((grain.xz-vec2(-.43,-.54))/vec2(.1825,.18));
			vec2 seam=min(cell,1.-cell);
			c*=.79+.21*smoothstep(.0,.16,min(seam.x,seam.y));
		}
	} else if (finish==6){
		rough=.29;
	} else if (finish==8){
		c*=.79+.28*wood(uv);
	} else if (finish==9){
		vec3 paint=texture(paper,UV*repeat_offset.xy+repeat_offset.zw).rgb;
		c*=mix(vec3(1.),paint,.47);
	} else if (finish==12){
		// Pressed fibre, a burnished fold and a warm rubbed outer edge.
		float rim=min(min(abs(p.z+2.005),abs(p.z+1.355)),abs(p.y-3.44));
		c*=.83+.19*tooth+.12*mottled+.21*(1.-smoothstep(.001,.009,rim));
	} else if (finish==10){
		// The flatwoven mats have a wide bound selvedge and stepped diamond centre.
		vec2 q=grain.xz;
		float band=min(.5-abs(q.x),.5-abs(q.y));
		float diamond=abs(fract(q.x*9.)-.5)+abs(fract(q.y*7.)-.5);
		float pattern=1.-smoothstep(.28,.36,diamond);
		pattern*=.52+.48*smoothstep(.06,.19,diamond);
		c=mix(c,vec3(.92,.66,.38),.46*pattern);
		if(band<.093)c=mix(c,vec3(1.,.78,.48),smoothstep(.29,.39,cos(band*151.))*.8);
		c*=.8+.32*tooth;
	}
	c*=.955+.057*mottled+.036*tooth;
	if(finish==5){
		c*=vec3(.97,.91,.96);
	}
	float near=cavity(p,n,.064);
	float middle=cavity(p,n,.172);
	float wide=cavity(p,n,.43);
	float ao=(.56+.44*near)*(.66+.34*middle)*(.78+.22*wide);
	if(finish==12) ao=mix(ao,1.,.35);
	if(finish==2 || finish==7 || finish==10) {
		float soles=max(footfall(p,left_sole),footfall(p,right_sole));
		float contact=max(footfall(p,foot),max(footfall(p,second),footfall(p,third)));
		ao*=1.-min(.66,.43*contact+.58*soles);
	}
	// Local window reveals and low reflected bounce. Lattice follows the same
	// projective coordinates across floor, wood, plaster, quilt and pottery.
	vec2 east=vec2(p.z+2.+(p.x-4.84)*.24,p.y-4.45-(p.x-4.84)*.59);
	vec2 front=vec2(p.x+2.3+(p.z+.14)*.46,p.y-1.72-(p.z+.14)*.61);
	vec2 sink=vec2(p.z+6.4+(p.x-4.84)*.24,p.y-1.7-(p.x-4.84)*.61);
	vec2 south=front+vec2(-5.3,-2.73);
	float sun=light_pane(east,vec2(.6,.75))*garden(east)*upper;
	sun+=light_pane(south,vec2(.68,.74))*garden(south)*upper*.57;
	sun+=light_pane(front,vec2(.88,.61))*garden(front)*(1.-upper)*.95;
	sun+=light_pane(sink,vec2(.49,.56))*garden(sink)*(1.-upper);
	sun*=.32+.68*max(0.,dot(n,normalize(vec3(.71,.63,.36))));
	if(finish==5) sun*=.25;
	vec3 source=mix(vec3(-2.3,1.7,-.12),vec3(4.81,1.8,-6.4),smoothstep(-.5,2.,p.x));
	source=mix(source,vec3(4.8,4.4,-2),upper);
	vec3 incident=source-p;
	float light=max(0.,dot(n,normalize(incident))+.22)/(1.+.22*dot(incident,incident));
	float overhead=clamp(.44+.48*n.y+.19*n.z-.08*n.x,0.,1.);
	vec3 indirect=mix(vec3(.27,.177,.174),vec3(.62,.52,.49),overhead);
	indirect+=light*vec3(.92,.86,.75);
	vec3 bounce=vec3(.14,.072,.038)*(1.-n.y)*(.38+.62*mottled);
	vec3 shade=mix(vec3(.84,.64,.58),vec3(1.),ao);
	EMISSION=c*(indirect+bounce+sun*vec3(2.28,1.57,.82))*ao*shade;
	if(finish==11) EMISSION=vec3(.67,.34,.135)+vec3(.44,.362,.26)*max(0.,-n.y);
	ALBEDO=c*(.26+.48*ao);
	ROUGHNESS=rough;
	SPECULAR=.28;
}
