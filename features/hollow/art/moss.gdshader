shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://features/hollow/art/dapple.gdshaderinc"

uniform bool carpet = false;
uniform float visit = 0.;
uniform vec3 pip;
uniform vec3 beetle;
uniform float twig = 0.;
varying vec3 here;
varying vec3 face;

void vertex(){
	here = VERTEX;
	face = NORMAL;
}

// Beside the beetle each blade catches the light at the tip. At a distance,
// attenuate the shortest fibres first so a moving camera doesn't shimmer.
void fragment(){
	vec2 p=here.xz;
	vec2 ground=vec2(p.x-.28*p.y,p.y+.28*p.x);
	float grit = length(fwidth(ground));
	float t0 = broken(ground*7.);
	float t1 = broken(ground*29.);
	float t2 = broken(ground*77.);
	float m=clamp(.47*t0+.33*t1+.2*t2,0.,1.);
	float nap = broken(ground*228.+vec2(t1*.82,t2*.49));
	float tuft = mix(.51,nap,1.-smoothstep(.002,.017,grit));
	float spec = smoothstep(.49,.88,tuft)*smoothstep(.19,.76,t2);
	float light=pool(here);
	// Three gaps in the canopy running diagonally back into the trees.
	vec2 sunward = vec2(.919*p.x-.395*p.y,.395*p.x+.919*p.y);
	float patches = broken(sunward*vec2(2.45,6.53)+.37*vec2(t0,t1));
	float sunbeam = smoothstep(.38,.72,patches+.17*light);
	light *= .43+.57*sunbeam;
	float clumps=smoothstep(.29,.83,m+.22*(tuft-.46));
	vec3 shade = mix(vec3(.045,.046,.009),vec3(.235,.305,.036),clumps);
	vec3 gleam = mix(vec3(.288,.204,.008),vec3(1.24,.854,.128),clumps);
	vec3 garden=mix(shade,gleam,light);
	if(carpet){
		float boundary = length((p-vec2(1.,-.2))*vec2(.317,.385));
		if(boundary>.76+.17*t0+.064*t1+.02*t2){ discard; }
		garden *= .825+.17*t1+.188*t2;
		garden += vec3(1.,.72,.295)*spec*light*.66;
	}else{
		float up = .56+.44*max(0.,dot(normalize(face),normalize(vec3(-.5,.8,.4))));
		garden=mix(garden,COLOR.rgb,.35)*(.49+.91*UV.y)*up;
		garden += vec3(1.,.78,.32)*light*pow(UV.y,4.)*(.14+spec*.26);
	}
	float shade_left = plume(p,vec2(-.03,0.), vec2(.52,.41))*.74
			+plume(p,vec2(.19,.135),vec2(.43,.27))*.66;
	float shade_right = plume(p,pip.xz,vec2(.46,.36))*(.83-0.59*clamp(pip.y,0.,1.));
	float b = plume(p,beetle.xz,vec2(.188,.14))*.83;
	float outside = plume(p,vec2(-.67,-.87),vec2(.93,.78))*.67
		+plume(p,vec2(2.79,-1.39),vec2(1.42,.94))*.73;
	float s = clamp((shade_left+shade_right)*visit+(b+twig_contact(p)*.74)*twig+outside,.0,.94);
	garden = mix(garden,garden*vec3(.119,.091,.084)+vec3(.015,.006,.002),s);
	float bank=smoothstep(-.36,1.1,p.y);
	garden*= (1.-.25*bank)*(.68+.32*stain(here));
	ALBEDO = garden;
}
