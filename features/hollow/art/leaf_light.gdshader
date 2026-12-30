shader_type spatial;
render_mode specular_disabled, diffuse_lambert_wrap, cull_disabled;
#include "res://features/hollow/art/plant_sight.gdshaderinc"

// The hue shifts from cool reflected sky, through the body of a leaf,
// to the yellow of a sunlit edge. All three are chosen per grove.
uniform vec3 shade : source_color;
uniform vec3 green : source_color;
uniform vec3 tip : source_color;
varying vec3 p;
varying float light;
varying float height;

float stitch(vec2 v) {
	vec3 u=fract(v.xyx*vec3(.117,.1147,.1231));
	u+=dot(u,u.yzx+33.33);
	return fract((u.x+u.y)*u.z);
}
float flock(vec2 v) {
	vec2 b=floor(v);
	vec2 f=fract(v);
	f=f*f*(3.-2.*f);
	return mix(mix(stitch(b),stitch(b+vec2(1.,0.)),f.x),
		mix(stitch(b+vec2(0.,1.)),stitch(b+vec2(1.)),f.x),f.y);
}
void vertex(){
	vec3 before=VERTEX;
	p=(MODEL_MATRIX*vec4(before,1.)).xyz;
	float wind=sin(dot(p,vec3(.57,.12,.27))+TIME*1.05)+.386*sin(p.z*2.11+TIME*2.61);
	VERTEX.x+=wind*(.003+COLOR.b*.008)*(.85+before.y);
	VERTEX.y+=.004*sin(p.z*1.34+TIME*2.02)*(.36+COLOR.b);
	vec3 normal=normalize(mat3(MODEL_MATRIX)*NORMAL);
	light=dot(normal,normalize(vec3(-.42,.81,.34)));
	height=before.y;
}
void fragment(){
	if (in_plant_sight(p, CAMERA_POSITION_WORLD, -INV_VIEW_MATRIX[2].xyz, FRAGCOORD.xy)) discard;
	vec2 uv=vec2(p.x-.945*p.z,p.y+.271*p.x+.62*p.z);
	float s=length(fwidth(uv));
	float patches=flock(uv*1.12)-.5;
	float twigs=flock(uv*4.68)-.5;
	// A pair of offset tapered leaf marks, fixed to world units. Fade them
	// out before they get smaller than a pixel. The sky never shows through
	// the main crown, even behind the survey trees.
	float fine=1.-smoothstep(.019,.112,s);
	vec2 stems=mat2(vec2(.90,.44),vec2(-.44,.90))*uv;
	stems*=vec2(6.68,8.2);
	stems.x+=twigs*.76;
	stems.y+=patches*1.28;
	vec2 cell=floor(stems);
	float seed=stitch(cell+13.42);
	vec2 a=fract(stems)-.5;
	a.y+=a.x*(seed-.5)*1.48;
	a.y+=(stitch(cell+6.2)-.5)*.28;
	float lens=abs(a.x)*.76 + abs(a.y)*1.44;
	float edge=1.-smoothstep(.16,.47,lens);
	float leaf=edge*(smoothstep(.19,.84,seed)-.27);
	float specks=flock(uv*18.72)-.5;
	float detail=patches*.224+twigs*.321+fine*(leaf*.32+specks*.365);
	float value=.38+height*.411+light*.331+.12*(COLOR.g-.5)+.13*(COLOR.r-.39)+.119*COLOR.b+detail;
	vec3 ink=mix(shade,green,smoothstep(.052,.8,value));
	ink=mix(ink,tip,smoothstep(.745,1.277,value));
	ink*=.855+.168*COLOR.r+.049*COLOR.b;
	ink*=1.+fine*(.21*leaf-.045*edge);
	vec3 light_tip=vec3(1.,.945,.58)*smoothstep(.965,1.28,value);
	ALBEDO=ink*.746;
	ROUGHNESS=.93;
	EMISSION=ink*.415+light_tip*.183;
	BACKLIGHT=ink*.245;
}
