shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/bank/wood_violet.gdshaderinc"
uniform bool fore;
varying vec2 span;
void vertex(){
	span=vec2(abs(VERTEX.x),VERTEX.z);
}
void fragment(){
 float r=UV.y;
 float v=UV.x*11.+.19*sin(r*3.8+UV.x*8.);
 float vein=1.-smoothstep(.007,.057,abs(fract(v)-.5));
 float rim=smoothstep(.75,.88,r+.03*sin(TAU*v));
 vec3 gold=mix(vec3(.83,.122,.012),vec3(1.,.59,.053),smoothstep(.16,.81,r));
 vec3 pigment=mix(gold,vec3(.131,.032,.023),max(rim,.51*vein));
 float spots=length(vec2(fract(v)-.04,(r-.858)*4.8));
 pigment=mix(pigment,vec3(1.,.89,.52),1.-smoothstep(.085,.19,spots));
 if(fore){
	vec2 p = (span - vec2(.158,-.094))/.064;
	vec2 leaf = violet(mat2(vec2(.951,-.309), vec2(.309,.951))*p);
	float detail = max(.022, .49*length(fwidth(p)));
	float silk = 1.-smoothstep(.011, .041+detail, leaf.y);
	pigment = mix(pigment, vec3(1.,.821,.354), .56*silk*(1.-smoothstep(.23,.86,detail)));
 }
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ALBEDO=pigment;
	 BACKLIGHT=pigment*.24;
	 EMISSION=pigment*.07;
 ROUGHNESS=.68;
}
