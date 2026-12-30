shader_type spatial;
render_mode cull_disabled;

// UV carries arc length along wood, the rib of a blade or the cup of a flower.
// 0 branch, 1 leaves, 2 petals, 3 buds and pollen, 4 massed blossom.
uniform int part=0;
uniform float phase=0.;
varying vec3 position;
float h(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1188,.1413,.1031));
	q+=dot(q,q.yzx+19.79);
	return fract((q.y+q.z)*q.x);
}
float cloud(vec2 p){
	vec2 b=floor(p);
	vec2 t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(h(b),h(b+vec2(1,0)),t.x),mix(h(b+vec2(0,1)),h(b+vec2(1)),t.x),t.y);
}
void vertex(){
	position=VERTEX;
	vec3 point=(MODEL_MATRIX*vec4(position,1.)).xyz;
	float tide=sin(phase*1.45+point.x*1.87+point.z*1.04)+.28*sin(phase*3.2+point.y*4.);
	float growth=smoothstep(.6,4.,position.y);
	VERTEX+=tide*vec3(.016,.002,.009)*growth;
	if (part==1 || part==2) VERTEX.y+=.0068*UV.y*growth*sin(phase*2.75+point.x*5.1);
}
void fragment(){
	vec3 base=COLOR.rgb;
	vec3 face=NORMAL;
	if(!FRONT_FACING) face=-face;
	NORMAL=face;
	ROUGHNESS=.7;
	SPECULAR=.215;
	if(part==0){
		float fold=cloud(UV*vec2(11.,1.65));
		vec2 pos=UV*vec2(61.,4.6)+vec2(fold*2.,.0);
		float curl=cloud(pos)*.6+cloud(pos*2.41)*.4;
		float fissure=smoothstep(.15,.26,curl+.11*fold);
		float grain=cloud(pos*vec2(.39,6.9));
		float scar=smoothstep(.775,.866,grain)*smoothstep(.04,.7,curl);
		base*= (.53+.52*curl+.52*fold)*(.51+.49*fissure);
		base+=vec3(.106,.055,.023)*scar;
		ROUGHNESS=.88;
	}else if(part==1){
		float u=abs(UV.x);
		float rib=1.-smoothstep(.004,.034+fwidth(u)*.42,u);
		float tilt=UV.y-u*.33;
		float arcs=1.-smoothstep(.0,.056+fwidth(tilt)*3.,abs(fract(tilt*6.)-.5));
		base+=vec3(.154,.144,.019)*(rib*.82+arcs*.32*(1.-u));
		BACKLIGHT=base*vec3(.66,.78,.25);
		EMISSION=base*vec3(.102,.087,.024);
	}else if(part==2){
		float hem=smoothstep(.75,1.,UV.y);
		float ripple=cos(22.*UV.x+3.*UV.y);
		base*=1.+ripple*.027;
		base=mix(base,vec3(.99,.67,.674),.32*hem);
		BACKLIGHT=base*vec3(.72,.45,.36);
		EMISSION=base*vec3(.162,.137,.105);
		ROUGHNESS=.58;
	}else if(part==4){
		vec2 pos=(position.xz+position.y*vec2(.45,1.1))*9.;
		float green=cloud(pos*.68);
		float petal=cloud(pos+green*.39);
		float sh=cloud(pos*1.91);
		base*=.80+.38*petal+.29*sh-.18*(1.-green);
		base=mix(base,vec3(.165,.248,.038),.62*smoothstep(.65,.9,green));
		BACKLIGHT=base*.32;
		EMISSION=base*.135;
	}else{
		BACKLIGHT=base*.53;
		EMISSION=base*.19;
	}
	ALBEDO=base;
}
