shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/art/dapple.gdshaderinc"
// The foot, the branch collars and all of the smaller wood use this same
// grain in tree space. Black alder, papery pink inner bark, ochre edges.
varying vec3 local;
varying vec3 side;
void vertex(){
	local=VERTEX;
	side=NORMAL;
}

float scales(vec2 v){
	vec2 warp=vec2(broken(v*.39),broken(v*.51+41.7));
	v+=.92*warp;
	float a=broken(v+warp);
	float b=broken(v*vec2(1.83,.74)+warp.yx);
	float cut=abs(a-b);
	return smoothstep(.02,.097,cut)*.39+.31*b+.3*a;
}
void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	vec3 p=local;
	float outer=smoothstep(.4,2.,length(p.xz));
	float height=p.y-.54*outer*length(p.xz);
	vec2 q=p.xz+p.y*vec2(.74,.5);
	float stain_at=broken(q*2.6);
	float sun=smoothstep(.47,.76,.52*stain_at+.33*broken(q*11.4)+.15*broken(q*24.));
	// Vary the run of the bark around the gnarled side that faces the path.
	float wash=broken(vec2(p.z*2.91,p.y*1.84)+p.x*.9);
	vec2 axis=vec2(p.x+p.z*.27,height);
	vec2 back=vec2(p.z-p.x*.29,height);
	vec2 shift=vec2(.108*wash,.058*stain_at);
	axis+=shift;
	back+=shift;
	float under=smoothstep(.18,.91,abs(side.x));
	vec2 rate=vec2(16.3,6.1);
	float lid=mix(scales(axis*rate),scales(back*rate),under);
	float rib=mix(broken(axis*vec2(75.,6.3)),broken(back*vec2(75.,6.3)),under);
	float cut=mix(broken(axis*vec2(19.,84.)),broken(back*vec2(19.,84.)),under);
	float fade=1.-smoothstep(.006,.046,length(fwidth(p)));
	float peel=smoothstep(.57,.77,cut)*smoothstep(.35,.67,rib);
	float raised=(lid*.87+rib*.13-.48)*(.52+.48*fade);
	float notch=1.-smoothstep(.0,.13,abs(length((p.zy-vec2(-.27,1.17))*vec2(6.,4.))-.82));
	float warm=clamp(.31+raised+.51*(wash-.43)+.17*peel-.22*notch,.0,1.);
	vec3 body=mix(vec3(.139,.046,.028),vec3(.464,.216,.085),warm);
	body*=.86+.24*stain_at+.18*raised;
	body+=vec3(.064,.029,.009)*peel*fade;
	float damp=smoothstep(.36,.71,stain_at*.33+wash*.32+side.y*.39-p.y*.72+.25);
	float moss=clamp(damp*(.59+.63*cut),.0,1.);
	body=mix(body,mix(vec3(.064,.096,.023),vec3(.266,.337,.045),rib*.74+.26*cut),moss);
	body*=.43+.57*smoothstep(-.09,.36,local.y);
	// Shade only the small changes of relief. The main silhouette is geometry.
	vec3 px=dFdx(VERTEX);
	vec3 py=dFdy(VERTEX);
	vec3 vx=cross(py,NORMAL);
	vec3 vy=cross(NORMAL,px);
	float det=dot(px,vx);
	float relief=(raised+.13*cut+.19*peel)*.009*fade;
	vec3 tilt=(dFdx(relief)*vx+dFdy(relief)*vy)*sign(det)/max(.0000001,abs(det));
	NORMAL=normalize(NORMAL-tilt*.51);
	ALBEDO=body;
	EMISSION=body*vec3(1.,.84,.62)*(.093+.48*sun);
	ROUGHNESS=.82;
	SPECULAR=.217;
}
