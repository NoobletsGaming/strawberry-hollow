shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/art/dapple.gdshaderinc"

varying vec3 here;
uniform bool veins = false;

void vertex(){
	here=VERTEX;
	float high = smoothstep(.252,.821,VERTEX.y-.34*abs(VERTEX.x));
	if(veins){
		VERTEX.x+=high*high*(sin(TIME*1.39+VERTEX.z*4.5)*.021+.009*sin(2.21*VERTEX.z+TIME*1.57));
		VERTEX.z+=high*high*(cos(TIME*1.66+VERTEX.x*3.18)*.015);
	}
}

void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	float sun = smoothstep(.33,.70,broken((here.xz+here.y*vec2(.13,.67))*8.31)+.24*broken(here.xy*15.3));
	vec3 pigment=COLOR.rgb;
	if (veins){
		float rib=1.-smoothstep(.0,.089,abs(UV.x-.5));
		float v=abs(fract(UV.y*5.31-abs(UV.x-.5)*1.51)-.5);
		pigment+=vec3(.061,.054,.015)*(rib+.42*(1.-smoothstep(.0,.059,v)));
	}
	ALBEDO=pigment*mix(.69,.966,sun);
	ROUGHNESS=.826;
	BACKLIGHT=pigment*.35;
	RIM=.19;
	RIM_TINT=.78;
	SPECULAR=.28;
	EMISSION=pigment*vec3(1.,.894,.891)*(.053+.114*sun);
}
