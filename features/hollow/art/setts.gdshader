shader_type spatial;
uniform bool border = false;
uniform bool kerbstone = false;
uniform vec4 stone_a : source_color;
uniform vec4 stone_b : source_color;
uniform vec4 joint : source_color;
varying vec3 world;
varying vec3 up_normal;
varying float variation;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float grain(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	up_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	variation=INSTANCE_CUSTOM.r;
}
void fragment() {
	vec2 pos=world.xz;
	float fine=grain(pos*36.);
	float mottled=grain(pos*2.64);
	float width=length(fwidth(pos));
	float focus=1.-smoothstep(.012,.068,width);
	float clarity=1.-smoothstep(.048,.167,width);
	float seam=0., shadow=0., tone=variation;
	vec2 lift=vec2(0.);
	if (!kerbstone) {
		vec2 xy=pos+vec2(.025,.022)*(mottled-.5);
		vec2 uv=xy/vec2(.326,.213);
		vec2 x_axis=vec2(1.,0.);
		vec2 y_axis=vec2(0.,1.);
		vec2 from=xy-vec2(-4.25,13.32);
		// At the end of the street each course has a whole number
		// of setts, with a short straight section for the drive.
		if (border) {
			uv=xy/vec2(.692,.431);
		} else if (length(from)<8.947 && length(from)>.612) {
			float row=length(from)/.213;
			float n=floor((floor(row)+.5)*4.24+.5);
			uv=vec2((.5+atan(from.y,from.x)*.15915494)*n,row);
			y_axis=normalize(from);
			x_axis=vec2(-y_axis.y,y_axis.x);
		}
		float row=floor(uv.y);
		uv.x+=mod(row,2.)*.5+(hash21(vec2(14.,row))-.5)*.27;
		vec2 id=floor(uv);
		vec2 cell=fract(uv)-.5;
		tone=hash21(id);
		cell+=vec2(-cell.y,cell.x)*(tone-.5)*.065;
		// Rounded bed and a bevel that turns the actual paving normal.
		vec2 halfsize=vec2(.483,.476);
		vec2 v=(abs(cell)-halfsize)*vec2(1.519,1.)+.106;
		vec2 above=max(v,vec2(.0));
		float edge=length(above)+min(max(v.x,v.y),0.)-.106;
		edge+=(fine-.5)*.027;
		float aa=clamp(width*1.26,.008,.26);
		seam=smoothstep(-aa,aa,edge)*clarity;
		shadow=smoothstep(-.123,.02,edge)*clarity;
		vec2 d=sign(cell)*above/max(.0001,length(above));
		lift=(x_axis*d.x+y_axis*d.y)*smoothstep(-.106,.006,edge)*(1.-seam)*.87;
	}
	vec3 rock=mix(stone_a.rgb,stone_b.rgb,mix(.53,tone,kerbstone?1.:clarity));
	rock*=.851+.215*mottled+.156*(fine-.5)*focus;
	rock+=vec3(.055,.04,.024)*smoothstep(.68,.92,mottled);
	rock=mix(rock*(1.-.19*shadow),joint.rgb,seam*.833);
	// Filtered sun through the cherry in front of the house. The
	// branches nearest the doorway admit larger pools of light.
	float cover=length((pos-vec2(-5.98,6.18))*vec2(.122,.16));
	float dapple=grain(pos*.82)*.38+grain(pos*2.97)*.35+grain(pos*6.44)*.27;
	rock*=mix(vec3(1.),vec3(.552,.611,.728),(1.-smoothstep(.42,.98,cover))*smoothstep(.374,.62,dapple));
	ALBEDO=rock;
	ROUGHNESS=.827+.081*mottled;
	SPECULAR=.275;
	if (up_normal.y>.7) {
		vec2 delta=vec2(grain(pos*13.+vec2(.06,0))-grain(pos*13.-vec2(.06,0)),
			grain(pos*13.+vec2(0,.06))-grain(pos*13.-vec2(0,.06)));
		vec2 relief=lift*clarity-delta*.72*focus;
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(relief.x,0.,relief.y,0.)).xyz);
	}
}
