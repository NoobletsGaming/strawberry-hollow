shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;

// Local quads on a pooled MultiMesh. Dust stays warm and translucent.
// A point of reflected light is a separate woodland-only material.
uniform bool reflection = false;
varying vec4 tone;
void vertex() {
	tone=INSTANCE_CUSTOM;
	float s=length(MODEL_MATRIX[0].xyz);
	vec3 p=MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(
		vec4(INV_VIEW_MATRIX[0].xyz*s,0.),
		vec4(INV_VIEW_MATRIX[1].xyz*s,0.),
		vec4(INV_VIEW_MATRIX[2].xyz*s,0.),
		vec4(p,1.));
}
void fragment() {
	vec2 p=UV*2.-1.;
	float r=length(p);
	if(reflection){
		vec2 arms=abs(p)*vec2(1.37,1.);
		float core=1.-smoothstep(.04,.2,r);
		float fleck=(1.-smoothstep(.015,.048,arms.x*arms.y))*(1.-smoothstep(.13,.87,length(arms)));
		float haze=1.-smoothstep(.12,1.,r);
		ALBEDO=tone.rgb*(1.0+core*.68);
		ALPHA=tone.a*min(1.,core+fleck+.21*haze);
	}else{
		float edge=r+.09*sin(12.*p.x+5.*p.y)+.061*sin(16.*p.y-6.*p.x);
		ALBEDO=tone.rgb;
		ALPHA=tone.a*pow(max(0.,1.-smoothstep(.12,1.,edge)),1.4);
	}
}
