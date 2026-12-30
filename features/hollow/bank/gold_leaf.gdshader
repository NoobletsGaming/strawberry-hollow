shader_type spatial;
render_mode cull_disabled, depth_draw_never, fog_disabled;

#include "res://features/hollow/bank/wood_violet.gdshaderinc"

uniform float light = 0.;
varying vec2 point;

void vertex(){
	point = VERTEX.xz / .090;
}

void fragment(){
	vec2 p = mat2(vec2(.95,.312),vec2(-.312,.95))*point;
	vec2 leaf = violet(p);
	float d = leaf.y;
	float edge = max(.004, .65*length(fwidth(p)));
	float etch = 1.-smoothstep(.003,.014+edge,d);
	float wax = (1.-smoothstep(-edge,edge,leaf.x));
	vec2 q = abs(p);
	if(q.y>q.x) q = q.yx;
	float rib = 1.-smoothstep(.005,.014+edge,q.y);
	float secondary = abs(fract(3.9*(q.x-.61*q.y+.5*q.y*q.y))-.5);
	float vein = max(rib,.68*(1.-smoothstep(.007,.045+edge,secondary)));
	float heart = 1.-smoothstep(.0,.34,length(p));
	float felt = .5+.5*sin(211.*q.x+4.*cos(24.*q.y))*sin(q.y*127.);
	vec3 green = mix(vec3(.038,.053,.014),vec3(.147,.21,.046),.40+.52*felt);
	vec3 ground = mix(green,vec3(.312,.318,.106),vein*.83);
	vec3 line = mix(vec3(.068,.034,.012),vec3(1.,.76,.33),light);
	ALBEDO = mix(ground,line,etch);
	float scatter = exp(-17.*d);
	float hot = exp(-43.*d);
	float haze = exp(-1.74*dot(p,p));
	float strength = light*(.64+.36*light);
	vec3 fire = vec3(1.,.46,.048)*(.509*scatter+.183*haze+.103*heart);
	fire += vec3(1.,.864,.504)*(1.566*etch+.665*hot+wax*(.308*vein));
	EMISSION = strength*fire;
	ROUGHNESS = .94;
	float active = max(.621*wax,etch*.907);
	active = mix(active,clamp(.91*wax+1.41*scatter+.61*haze+.24*heart,.0,1.),light);
	ALPHA = active*(1.-smoothstep(1.33,1.66,length(p)));
}
