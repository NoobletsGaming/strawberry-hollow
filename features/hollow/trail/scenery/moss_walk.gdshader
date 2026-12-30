shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
uniform vec3 bed_origin;
uniform float breeze = .35;
varying vec3 spot;
varying float edge;
void vertex(){
	vec3 origin=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	vec3 local=origin-bed_origin;
	vec3 world=VERTEX;
	float size=length(MODEL_MATRIX[1].xyz);
	float sway=sin(local.x*7.1+local.z*2.17+TIME*2.3)+.6*cos(TIME*1.57+local.z*4.4);
	float h=max(0.,world.y-origin.y);
	vec2 away=local.xz-foot.xz;
	float press=(1.-smoothstep(.074,.292,length(away)))*(1.-smoothstep(.03,.44,abs(foot.y-local.y)));
	world.xz+=away*h*press*3.77;
	world.y-=h*press*.79;
	world.xz+=vec2(.8,.34)*sway*h*h*1.19*breeze;
	// Retreat into the turf before the small beds leave their draw range.
	float dist=distance(origin,CAMERA_POSITION_WORLD);
	world.y-=smoothstep(8.4,11.8,dist)*(.28*size+.02);
	spot=world-bed_origin;
	edge=clamp(h*10.,0.,1.);
	VERTEX=world;
}
void fragment(){
	if(!FRONT_FACING){NORMAL=-NORMAL;}
	float pin=smoothstep(.48,.981,UV.y)*(.25+.75*edge);
	float sun=break_light((spot+vec3(44.,.0,-11.))*5.,TIME);
	vec3 leaf=COLOR.rgb*vec3(1.04,1.,.92);
	ALBEDO=underwood(leaf,sun);
	ROUGHNESS=.82;
	SPECULAR=.14;
	BACKLIGHT=leaf*vec3(.59,.52,.186)*(.33+.74*pin);
}
