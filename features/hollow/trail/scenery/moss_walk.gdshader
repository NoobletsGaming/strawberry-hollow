shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
uniform vec3 bed_origin;
uniform float breeze = .35;
varying vec3 spot;
varying float edge;
varying float growth;
void vertex(){
	vec3 origin=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	vec3 local=origin-bed_origin;
	vec3 world=VERTEX;
	float size=length(MODEL_MATRIX[1].xyz);
	float sway=sin(local.x*7.1+local.z*2.17+TIME*2.3)+.6*cos(TIME*1.57+local.z*4.4);
	// Neighbouring shoots share a little of their colour, while each clump
	// keeps its own subtle variation. Both fields stay fixed to the soil.
	growth=.5+.30*sin(local.x*1.91+local.z*1.38)+.20*sin(local.z*4.3-local.x*2.7);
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
	// The crowded bases sit in shade. Only the lifted tips transmit light.
	float root=mix(.70,1.,smoothstep(.015,.30,edge));
	vec3 leaf=COLOR.rgb*mix(vec3(.90,.96,.90),vec3(1.05,1.01,.94),growth)*root;
	ALBEDO=underwood(leaf,sun);
	ROUGHNESS=.91;
	SPECULAR=.09;
	BACKLIGHT=leaf*vec3(.43,.43,.19)*(.19+.71*pin);
}
