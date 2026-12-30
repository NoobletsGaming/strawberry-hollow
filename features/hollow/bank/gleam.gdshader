shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
varying float energy;
varying float evening;

void vertex(){
	vec4 eye=VIEW_MATRIX*MODEL_MATRIX[3];
	float size=length(MODEL_MATRIX[0].xyz);
	// A glint still has a readable centre when seen from across the pitch.
	float diameter=size*clamp(.56-.147*eye.z,.72,1.81);
	eye.xy+=VERTEX.xy*diameter;
	POSITION=PROJECTION_MATRIX*eye;
	energy=INSTANCE_CUSTOM.x;
	evening=INSTANCE_CUSTOM.y;
}

void fragment(){
	vec2 p=abs(UV-.5)*2.;
	float radial=length(p);
	float points=exp(-19.*min(p.x,p.y))*exp(-3.85*max(p.x,p.y));
	float body=1.-smoothstep(.022,.253,radial);
	float light=body+.67*points+.29*exp(-3.87*radial);
	ALBEDO=mix(vec3(1.,.44,.139),vec3(1.,.868,.476),body+.13*evening);
	ALPHA=light*energy*(1.-smoothstep(.75,1.,radial));
}
