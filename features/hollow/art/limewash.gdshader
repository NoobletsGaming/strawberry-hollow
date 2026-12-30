shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx,cull_disabled;
varying vec3 where;
float grain(vec3 p){
	p=fract(p*.1031);
	p+=dot(p,p.zxy+23.01);
	return fract((p.x+p.y)*p.z);
}
float plaster(vec3 v){
	vec3 b=floor(v),q=fract(v);
	q=q*q*(3.-2.*q);
	return mix(mix(grain(b),grain(b+vec3(1.,0.,0.)),q.x),mix(grain(b+vec3(0.,1.,0.)),grain(b+vec3(1.,1.,0.)),q.x),q.y);
}
void vertex() {
	where=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
	vec2 u=vec2(where.x+where.z*.812,where.y+where.z*.376);
	float size_=length(fwidth(u));
	float wash=plaster(vec3(u*2.47,7.0))-.5;
	float small=plaster(vec3(u*49.,12.0))-.5;
	float chalk=(grain(vec3(floor(u*321.),52.0))-.5)*(1.-smoothstep(.004,.024,size_));
	float fleck=.087*wash+.121*small*(1.-smoothstep(.017,.078,size_))+.153*chalk;
	ALBEDO=COLOR.rgb*(1.+fleck);
	ROUGHNESS=.812;
	SPECULAR=.24;
	BACKLIGHT=COLOR.rgb*.066;
}
