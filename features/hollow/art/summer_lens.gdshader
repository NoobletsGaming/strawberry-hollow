shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;
// Mobile-compatible, depth-aware contact and a mild falloff for the
// background of a staged shot. No engine post stack or extra camera.
uniform sampler2D frame_colour : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D frame_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float clear_to = 15.;
uniform float close_up = .0;
uniform float quality = 1.;

void vertex() {
	POSITION=vec4(VERTEX.xy,1.,1.);
}

float metres(vec2 uv,mat4 inverse_projection) {
	float raw=textureLod(frame_depth,uv,0.).r;
	vec4 eye=inverse_projection*vec4(.0,.0,raw,1.);
	return -eye.z/max(.000001,eye.w);
}

float elevation(float delta,float baseline,float radius) {
	// Truncate the influence of surfaces too far from the sample.
	float tangent=delta*inversesqrt(delta*delta+baseline*baseline+.0000001);
	return tangent*(1.-smoothstep(radius*.52,radius,abs(delta)));
}

void fragment(){
	vec2 uv=SCREEN_UV;
	vec3 crisp=textureLod(frame_colour,uv,.0).rgb;
	float z=metres(uv,INV_PROJECTION_MATRIX);
	float far_scene=smoothstep(24.,68.,z);
	vec2 aspect=vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
	float focal_y=PROJECTION_MATRIX[1][1]*.5;
	float pixel=z/(focal_y*VIEWPORT_SIZE.y);
	vec3 c=crisp;
	if (far_scene<1.) {
		// Opposing depth slopes cancel on flat surfaces, even on a ramp.
		// Two rings allow a tight fold at a shoe and a softer shadow at
		// the foot of a tree without outlining distant silhouettes.
		vec2 d=vec2(.9544,.2985);
		mat2 turn=mat2(vec2(.362358,.932039),vec2(-.932039,.362358));
		float shade=.0;
		float count=.0;
		for (int i=0;i<8;i++){
			if (i>=5 && quality<.9){break;}
			float span=max(pixel*1.375,min(.245,mix(.008,.069,clamp(z*.052,.0,1.)))*(.58+.269*float(i)));
			span=min(span,z*.058);
			vec2 step_uv=aspect*d*(span*focal_y/max(.01,z));
			float range_=max(.145,span*4.5);
			float dp=z-metres(uv+step_uv,INV_PROJECTION_MATRIX);
			float dm=z-metres(uv-step_uv,INV_PROJECTION_MATRIX);
			float horizon=elevation(dp,span,range_)+elevation(dm,span,range_);
			float w=1.-.0625*float(i);
			shade+=w*max(.0,horizon-.073);
			count+=w;
			d=turn*d;
		}
		float amount=clamp(1.31*shade/count,.0,.81)*(1.-far_scene);
		c*=1.-vec3(.76,.81,.725)*amount;
	}
	float range_=max(2.,clear_to*.6);
	float distant=smoothstep(clear_to+.65,clear_to+range_+1.,z);
	float blurred=distant*mix(.37,.96,close_up)*quality;
	if (blurred>.01){
		vec3 sum=crisp*1.45;
		vec2 direction=vec2(1.,0.);
		mat2 turn=mat2(vec2(-.737369,.67549),vec2(-.67549,-.737369));
		float aperture=mix(.00164,.00753,close_up)*mix(.68,1.,distant);
		for(int i=0;i<6;i++){
			vec2 radius=aspect*direction*aperture*sqrt((float(i)+.5)/6.);
			sum+=textureLod(frame_colour,uv+radius,.0).rgb;
			sum+=textureLod(frame_colour,uv-radius,.0).rgb;
			direction=turn*direction;
		}
		c=mix(c,sum/13.45,blurred);
	}
	// Cream highlights and reflected blue in the occluded corners.
	float light=dot(c,vec3(.214,.714,.072));
	// Keep soft cloth and skin in the same light on all quality settings.
	// Ease the loudest petals and sunlit leaves towards their own luminance.
	float intensity=max(max(c.r,c.g),c.b)-min(min(c.r,c.g),c.b);
	c=mix(c,vec3(light),.066*smoothstep(.15,.61,intensity));
	c*=mix(vec3(.96,.947,.976),vec3(1.032,1.014,.994),smoothstep(.05,.525,light));
	c+=vec3(.003,.0037,.0078)*(1.-smoothstep(.04,.35,light));
	float edge=smoothstep(.25,.75,length((uv-vec2(.51,.46))*vec2(.916,.874)));
	c*=1.-edge*mix(.224,.319,close_up);
	if(close_up>.43){
		vec3 sunlight = vec3(1.,.8,.556);
		float soft = smoothstep(.43,1.,close_up);
		float glint = 1.-smoothstep(.0,.784,length((uv-vec2(.713,.022))*vec2(1.00,.89)));
		c += soft*sunlight*(distant*.064*glint+.0067);
		c *= vec3(1.)-soft*distant*vec3(.0874,.096,.084);
	}
	ALBEDO=max(vec3(.0),c);
	ALPHA=1.;
}
