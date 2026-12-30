shader_type spatial;
render_mode cull_disabled;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

// Distant oak meshes are shared with the survey. The side exposed on the
// walk back from the glen does not have the UVs of the hero tree. A pair
// of projections carries bark and moss continuously around its whole trunk.
uniform sampler2D grooves : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 grain;
varying vec3 axis;
void vertex(){
	grain = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz-MODEL_MATRIX[3].xyz;
	axis = normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment(){
	if (!FRONT_FACING) NORMAL=-NORMAL;
	vec3 p=grain;
	float plane=pow(abs(axis.x),3.);
	float blend=plane/max(.001,plane+pow(abs(axis.z),3.));
	float ripple=tuft(vec2(p.x+p.z*.23,p.y*.345));
	vec2 bend=vec2(.18*ripple+.075*sin(p.y*1.08),0.);
	vec2 xy=p.xy*vec2(.54,.245)+bend;
	vec2 zy=p.zy*vec2(.54,.245)+bend;
	vec3 b=mix(texture(grooves,xy).rgb,texture(grooves,zy).rgb,blend);
	float grooves_l = mix(tuft(xy*vec2(14.,4.1)),tuft(zy*vec2(14.,4.1)),blend);
	float vein=smoothstep(.13,.73,.63*grooves_l+.37*ripple);
	float sun=smoothstep(-.03,8.,p.y);
	vec3 timber=vec3(.107,.043,.026)+b*vec3(.53,.418,.267);
	timber*=.73+.49*vein+.19*sun;
	float growth=tuft(vec2(p.x+p.z,p.y)*.69+vec2(5.,16.));
	float moss=1.-smoothstep(1.+growth*2.,2.15+growth*3.,p.y);
	moss*=smoothstep(.22,.74,.63*ripple+.37*growth+.21*axis.y);
	vec3 leaf=mix(vec3(.056,.085,.021),vec3(.226,.307,.053),vein);
	ALBEDO=mix(timber,leaf,moss*.89);
	SPECULAR=.132;
	ROUGHNESS=.925;
}
