shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/art/dapple.gdshaderinc"

// Sizes are in park metres. One soft pool of light extends from the moss,
// through the blades and up the sides of the petals.
uniform int part = 0;
uniform float phase = 0.;
uniform vec4 heel = vec4(0.);
varying vec3 site;
varying vec3 norm;
void vertex(){
	site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	norm=normalize(mat3(MODEL_MATRIX)*NORMAL);
	if(part<=2){
		float tip=smoothstep(.0,.457,VERTEX.y);
		float sway=sin(phase*1.33+site.x*3.41+.92*site.z)+.19*sin(phase*3.19+site.z*1.13);
		VERTEX+=vec3(.012,sin(phase*.73)*.002,.004)*tip*sway;
		if(part==0 && heel.w>0.){
			vec3 gap=site-heel.xyz;
			float brush=heel.w*(1.-smoothstep(.09,.64,length(gap)));
			vec2 push=gap.xz*inversesqrt(dot(gap.xz,gap.xz)+.003);
			vec3 breeze=vec3(push.x,-.46,push.y);
			VERTEX+=transpose(mat3(MODEL_MATRIX))*breeze*brush*tip*.17;
		}
	}
}

void fragment(){
	if(!FRONT_FACING)NORMAL=-NORMAL;
	vec2 uv=(site.xz+site.y*vec2(.716,.497));
	float dust=broken(uv*15.27)*.54+broken(uv*5.19)*.46;
	float dap=smoothstep(.25,.67,dust);
	vec3 base=COLOR.rgb;
	float glow=.10;
	ROUGHNESS=.795;
	SPECULAR=.18;
	if(part==0){
		// The raised spine and two rows of lateral veins on each frond.
		float width=abs(UV.x-.5);
		float rib=1.-smoothstep(.016,.056+fwidth(width),width);
		float line=UV.y*6.37-width*1.53;
		float arc=1.-smoothstep(.006,.046+fwidth(line)*.29,abs(fract(line)-.5));
		float distance_fade=1.-smoothstep(.13,.6,fwidth(width));
		base+=vec3(.128,.127,.034)*(rib+.38*arc)*distance_fade;
		base*=.92+.171*UV.y+.092*width;
		glow=.155+.17*dap;
		BACKLIGHT=base*vec3(.64,.82,.27);
	}else if(part==1){
		base*=.95+.13*dap;
		SPECULAR=.26;
		ROUGHNESS=.61;
		glow=.209+.125*dap;
		BACKLIGHT=base*.45;
	}else if(part==3){
		// Grey-purple creek stones have a thin cap of moss on the damp side.
		float grit=broken(uv*118.);
		float film=smoothstep(.61,.79,dust*.61+grit*.21+norm.y*.39);
		vec3 fern=mix(vec3(.069,.128,.027),vec3(.329,.417,.048),grit*.44+dust*.56);
		base=mix(base*(.68+.43*grit+.35*dust),fern,film);
		base*=.71+.29*max(.0,norm.y);
	}else if(part==4){
		base*=.72+.45*dap+.15*broken(uv*231.);
		glow=.156;
	}
	ALBEDO=base;
	EMISSION=base*vec3(1.,.926,.78)*glow;
}
