shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, diffuse_burley;
// A soft pair of highlights along the rounded hinge pin. Reflected sky on
// the park side, a warmer strip from the opposite wall inside the gable.
varying vec3 world;
varying vec3 orientation;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	orientation=normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment(){
	vec3 n=normalize(orientation);
	if (!FRONT_FACING) NORMAL=-NORMAL;
	vec3 v=normalize(CAMERA_POSITION_WORLD-world);
	vec3 bounce=reflect(-v,n);
	float strip=pow(max(0.,dot(bounce,normalize(vec3(-.55,.36,.75)))),8.);
	float edge=pow(1.-abs(dot(v,n)),3.);
	float glint=pow(max(0.,dot(bounce,vec3(-.6,0.,-.8))),12.);
	float top=smoothstep(-.42,.88,bounce.y);
	float texture_=sin(2600.*world.y+4.*sin(world.x*84.))*.018;
	float level=.241+.377*top+.216*edge+texture_;
	vec3 colour=mix(vec3(.155,.066,.017),vec3(.49,.231,.046),smoothstep(.18,.68,COLOR.r));
	vec3 glow=vec3(1.,.74,.40)*(.37*strip+.279*glint);
	ALBEDO=colour;
	ROUGHNESS=.32+.24*abs(bounce.y);
	METALLIC=.59;
	EMISSION=colour*level+glow;
}
