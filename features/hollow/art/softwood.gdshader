shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://features/hollow/art/dapple.gdshaderinc"
varying vec3 here;
varying vec3 face;
uniform float bark : hint_range(0.,1.) = 0.;
uniform float silk : hint_range(0.,1.) = 0.;
void vertex(){
	here=VERTEX;
	face=NORMAL;
}
void fragment(){
	vec3 n=normalize(face);
	float sunlight=pool(here);
	float up=max(0.,.55+.45*dot(n,normalize(vec3(-.46,.86,.15))));
	float backlight=max(0.,dot(n,normalize(vec3(.65,.61,-.49))));
	float edge=1.-clamp(abs(dot(VIEW,NORMAL)),0.,1.);
	float grain=broken((here.xy+here.z*vec2(.71,-.52))*191.);
	float scratch=broken(vec2(UV.x*65.+broken(UV*12.)*1.5,UV.y*11.));
	float etch=.59*scratch+.41*grain;
	float relief=mix(.92+.14*grain,.64+.64*etch,bark);
	vec3 fill=vec3(.29,.34,.32)+vec3(.57,.58,.47)*up;
	vec3 direct=vec3(.95,.8,.63)*(sunlight+.53*backlight)*up;
	vec3 colour=COLOR.rgb*relief*(fill+direct);
	float rim=pow(edge,2.)*(.26+.98*up)*(.64+.66*sunlight);
	colour+=vec3(.74,.46,.21)*rim*(.33+.33*silk);
	colour+=vec3(1.,.85,.51)*pow(max(0.,dot(NORMAL,normalize(vec3(-.4,.6,.58)))),21.)*.18*silk;
	ALBEDO=colour*mix(vec3(.64,.79,.77),vec3(1.),stain(here));
}
