shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
varying vec3 leaf;
varying float height;
void vertex(){
	leaf=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	height=VERTEX.y;
	float s=sin(TIME*1.36+leaf.x*.74-leaf.z*.91)+.317*cos(TIME*2.85+leaf.z*3.84);
	VERTEX.x+=.034*s*clamp(height+.08,0.,.49);
	VERTEX.z+=.012*s*clamp(height+.04,0.,.4);
}
void fragment(){
	vec3 n=FRONT_FACING? NORMAL : -NORMAL;
	vec3 view_up=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
	vec3 world=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float facing=.5+.5*dot(world,normalize(vec3(-.51,.76,.45)));
	float bloom=smoothstep(.15,.45,COLOR.r+COLOR.b*.8);
	float edge=sqrt(max(.0,1.-abs(UV.y-.5)*2.));
	float grain=sin(leaf.y*161.+leaf.x*243.)*sin(leaf.z*121.+leaf.y*113.);
	float root=1.-smoothstep(-.11,.36,height);
	vec3 pigment=COLOR.rgb*(.84+.136*edge+.054*grain);
	pigment*=1.-root*mix(.43,.135,bloom);
	NORMAL=normalize(n+view_up*.208);
	ALBEDO=pigment*.756;
	BACKLIGHT=pigment*.242;
	ROUGHNESS=.842;
	SPECULAR=.143;
	EMISSION=pigment*(.088+.228*facing);
}
