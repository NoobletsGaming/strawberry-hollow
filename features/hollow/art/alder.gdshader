shader_type spatial;
render_mode specular_disabled,cull_disabled;
varying vec3 pos;
void vertex() {
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
	float a=UV.x*6.283185;
	float grain=a+sin(pos.y*2.+a*4.)*.061+sin(pos.y*6.78+a*9.1)*.02;
	float bark=sin(grain*21.+sin(grain*14.))*.16+sin(grain*7.+pos.y*.97)*.16+.615;
	float detail=1.-smoothstep(.0028,.012,length(fwidth(UV)));
	float line=.5-.5*cos(a*49.+sin(a*11.+pos.y*3.)*2.);
	float sun=.14+.86*smoothstep(-.087,.69,UV.y);
	ALBEDO=mix(vec3(.073,.031,.023),vec3(.398,.173,.055),bark*sun);
	ALBEDO*=.77+.23*line*detail;
	ROUGHNESS=.774;
}
