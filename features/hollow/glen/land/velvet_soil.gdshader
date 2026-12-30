shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Distances are local metres. Fold contact stays dark without relying on
// shadow map texels many times the size of the little stitches.
uniform float opening = 0.0;
uniform vec3 tint = vec3(1.0);
varying vec3 position;
varying vec2 metres;
float panel(vec2 p, vec2 size) {
	vec2 d=abs(p)-size+0.009;
	return length(max(d,vec2(0))) + min(0.0,max(d.x,d.y)) - 0.009;
}
void vertex() {
	position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	metres=VERTEX.xz;
}
void fragment() {
	if (!FRONT_FACING) {NORMAL=-NORMAL;}
	vec2 p=metres;
	float haze=grain_noise(5.1*p+vec2(63.,31.));
	float moss=grain_noise(31.0*p+haze*0.87);
	vec2 small=mat2(vec2(0.93,0.37),vec2(-0.37,0.93))*p;
	float tip=grain_noise(112.*small+1.32*moss);
	float dust=grain_noise(253.*small+1.12*tip);
	float bed=0.34*haze+0.36*moss+0.25*tip+0.05*dust;
	vec3 earth=mix(vec3(.026,.018,.005),vec3(.115,.061,.017),moss);
	vec3 leaf=mix(vec3(.024,.048,.009),vec3(.187,.215,.034),smoothstep(.28,.77,bed));
	leaf*=.79+.31*tip+.24*dust;
	vec3 colour=mix(earth,leaf,smoothstep(.15,.56,bed+.16*tip));
	float halo=1.0-smoothstep(.092,.49,length(p*vec2(.84,1.0)));
	float warm=halo*(.47+.53*smoothstep(.32,.68,haze*.61+moss*.39));
	colour*=mix(vec3(.91,.93,.82),vec3(1.53,1.12,.85),warm)*tint;
	float progress=smoothstep(.40,.78,opening);
	float contact=min(panel(p,vec2(.077+.108*progress,.054)),
					  panel(p,vec2(.077,.054+.105*progress)));
	float near=1.0-smoothstep(-.003,.015,contact);
	float side=1.0-smoothstep(-.005,.045,contact);
	float foot=1.0-smoothstep(.03,.134,length((p-vec2(.026,-.023))*vec2(.79,1.2)));
	float shade=(1.0-.67*near)*(1.0-.41*side)*(1.0-.58*foot*(1.-progress));
	colour*=shade;
	ALBEDO=colour;
	ROUGHNESS=.94;
	SPECULAR=.10;
	EMISSION=colour*vec3(.104,.068,.034)*warm;
}
