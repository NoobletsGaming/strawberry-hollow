shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// A single pass on the opaque image. Clear silk and fine lettering draw later.
// No mip generation or time-varying sample pattern, even at the lowest scale.
uniform sampler2D screen_copy : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depths : hint_depth_texture, repeat_disable, filter_linear;
uniform float clear_to = 4.46;
uniform float portrait = 0.;
uniform float noon = 1.;
uniform float room = 0.;
uniform float oak_light = 0.;
uniform float afterglow = 0.;
uniform bool fine = true;
uniform vec3 light_dir = vec3(.3,.8,.5);
const mat2 TURN = mat2(vec2(-.737369,.675490),vec2(-.675490,-.737369));
const vec3 SUN = vec3(1.,.739,.46);

void vertex() {
	POSITION=vec4(VERTEX.xy,1.,1.);
}

float distance_at(vec2 uv,mat4 inv) {
	float z=textureLod(depths,uv,0.).r;
	vec4 eye=inv*vec4(0.,0.,z,1.);
	return min(210.,-eye.z/max(eye.w,.000001));
}

float contact(float d, float span) {
	return d*inversesqrt(d*d+span*span+.0000002)*(1.-smoothstep(.009+span*2.05,.025+span*4.15,abs(d)));
}


// Through a gap in the canopy. Project the rough shape of two tiers of
// leaves along the real sun vector, so a patch falls on the grass, a
// sleeve and a passing wren at the same spot. Never sample a UI layer.
float opening_at(vec2 cell) {
	vec3 c=fract(cell.xyx*vec3(.109,.103,.122));
	c+=dot(c,c.yzx+29.49);
	return fract(c.z*(c.x+c.y));
}
float gauze(vec2 p) {
	// Hash exactly the same corner from either side of a cell. At the far
	// pools, reassociation of floating offsets left a line across the bank.
	ivec2 cell=ivec2(floor(p));
	vec2 d=fract(p);
	d=d*d*(3.-2.*d);
	return mix(mix(opening_at(vec2(cell)),opening_at(vec2(cell+ivec2(1,0))),d.x),
			mix(opening_at(vec2(cell+ivec2(0,1))),opening_at(vec2(cell+ivec2(1,1))),d.x),d.y);
}
vec2 leaf_plane(vec3 p){
	return p.xz-p.y*light_dir.xz/max(.28,light_dir.y);
}
vec3 through_leaves(vec3 base,vec3 ray,vec3 eye,float z,float reach,float power){
	vec2 wind=vec2(.067,.029)*sin(TIME*.383)+vec2(.019,-.014)*sin(TIME*.87);
	vec2 p=leaf_plane(eye+ray*z);
	vec2 q=p*.57+wind;
	float holes=gauze(q)*.60+gauze(q*2.57+vec2(1.,7.3))*.27+gauze(p*4.28+wind.yx)*.13;
	float sun=smoothstep(.422,.641,holes);
	float glint=smoothstep(.563,.726,holes);
	// Pale gold in the light, cool reflected sky in the leaf shadows.
	// Preserve the darks and let the white petals roll off gently.
	float y=dot(base,vec3(.214,.715,.071));
	float mid=smoothstep(.006,.107,y)*(1.-smoothstep(.56,1.04,y));
	vec3 pigment=mix(vec3(.786,.901,1.102),vec3(1.42,1.235,.963),sun);
	vec3 paint=base*(1.+(pigment-1.)*(.43+.57*mid));
	paint+=vec3(.084,.061,.018)*glint*mid;
	vec2 m=leaf_plane(eye+ray*min(z*.68,9.6))*.57+wind;
	float shaft=smoothstep(.484,.783,gauze(m)*.73+gauze(m*2.57+vec2(1.,7.3))*.27);
	float air=smoothstep(2.92,14.8,z)*(.23+.77*max(.0,dot(light_dir,normalize(ray))));
	paint=mix(paint,base,reach*.86);
	paint+=vec3(.211,.163,.079)*air*shaft;
	return mix(base,paint,power);
}

void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 aspect=vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
	vec3 clear=textureLod(screen_copy,uv,0.).rgb;
	float dist=distance_at(uv,INV_PROJECTION_MATRIX);
	float near_edge=clear_to;
	if(portrait>.1){
		// Keep the close subjects sharp if a wing or feeler crosses centre.
		float a=distance_at(vec2(.432,.504),INV_PROJECTION_MATRIX);
		float b=distance_at(vec2(.53,.486),INV_PROJECTION_MATRIX);
		float c=distance_at(vec2(.491,.563),INV_PROJECTION_MATRIX);
		float middle=max(min(a,b),min(c,max(a,b)));
		near_edge=clamp(middle+.196,.41,6.68);
	}
	vec3 direction=normalize((VIEW_MATRIX*vec4(light_dir,0.)).xyz);
	vec2 grazing=normalize(direction.xy+vec2(.01,.243));
	float dispersal=mix(10.42,max(1.34,near_edge*1.046),portrait);
	float far_edge=smoothstep(near_edge+.023,near_edge+dispersal,dist);
	float start=smoothstep(.06,near_edge*(.47+.19*portrait),dist);
	float defocus=max((1.-start)*(.28+.61*portrait),far_edge);
	float pupil=mix(.00193,mix(.00544,.00849,portrait),defocus);
	float lens=.5*PROJECTION_MATRIX[1][1]/max(.001,dist);
	float daylight=noon*(1.-room*.61);
	float mass=fine?8.:5.;
	vec2 ray=vec2(.976,.21777);
	vec3 diffused=clear;
	vec3 light=vec3(0.);
	float valley=0.;
	float fringe=0.;
	for(int i=0;i<8;i++){
		if(float(i)>=mass){break;}
		float f=(float(i)+.5)/mass;
		// Opposed pairs cancel on a plane, even on the steep east bank.
		float disc=(.0017+.011*f*f)/lens;
		float metres=min(max(1.24/(VIEWPORT_SIZE.y*lens),.008+f*f*.108),disc);
		vec2 at=aspect*ray*metres*lens;
		if(far_edge<.99){
			float left=dist-distance_at(uv+at,INV_PROJECTION_MATRIX);
			float right=dist-distance_at(uv-at,INV_PROJECTION_MATRIX);
			float cavity=contact(left,metres)+contact(right,metres);
			valley+=max(.0,cavity-.096)*(1.26-.537*f);
			float edge=smoothstep(.049,.37,-min(left,right))*(1.-smoothstep(.0017,.0069,length(at)));
			fringe+=edge*max(.0,dot(grazing,ray*sign(right-left)))*(1.-f);
		}
		vec2 step_uv=aspect*ray*sqrt(f)*pupil;
		vec3 x=textureLod(screen_copy,uv+step_uv,0.).rgb;
		vec3 y=textureLod(screen_copy,uv-step_uv,0.).rgb;
		diffused+=x+y;
		light+=max(vec3(.0),x-.62)+max(vec3(.0),y-.62);
		ray=TURN*ray;
	}
	diffused/=1.+2.*mass;
	light/=2.*mass;
	vec3 colour=mix(clear,diffused,.072+smoothstep(.016,1.,defocus)*.888);
	float recess=min(.56,valley/mass*.98)*(1.-far_edge);
	colour*=1.-recess*vec3(.79,.927,.883);
	float luma=dot(colour,vec3(.214,.715,.071));
	vec3 reflected=mix(vec3(.004,.007,.014),vec3(.003,.006,.008),daylight);
	vec3 near_tint=mix(vec3(.792,.822,.871),vec3(1.119,1.042,.959),smoothstep(.043,.583,luma));
	colour=colour*mix(vec3(.97,.96,1.02),near_tint,.77+.23*noon)+reflected;
	// A warm glint on nearby shoulders and leaf edges. A bright line
	// around every distant clover flattens the view from Fern Bank.
	float rim=clamp(fringe/mass*1.39,.0,.32)*(1.-far_edge);
	rim*=mix(.93,.24,smoothstep(1.64,6.66,dist));
	colour+=rim*mix(vec3(.435,.523,.829),SUN,daylight)*(.42+.32*noon+.26*portrait)*(.44+.56*smoothstep(.043,.43,luma));
	// Cool under the leaves. The far wash follows the sun, including when
	// walking back out of the small door or following the moths after dusk.
	float sky=1.-smoothstep(.0,1.,uv.y);
	float band=abs(uv.x+.357*uv.y-.53-.421*direction.x);
	float shaft=.62*exp(-7.*band)+.21*exp(-24.*abs(band-.254));
	float window=shaft*sky*daylight*(1.-oak_light*.91);
	vec3 air=mix(vec3(.039,.053,.11),vec3(.156,.217,.195),daylight);
	air=mix(air,vec3(.33,.194,.179),afterglow);
	vec3 trees=colour*vec3(.772,.809,.844)+.233*air;
	trees+=vec3(.167,.135,.08)*window;
	colour=mix(colour,trees,far_edge);
	if(fine && oak_light>.018 && dist<115.) {
		vec4 world_ray=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,.5,1.);
		vec3 sight=mat3(INV_VIEW_MATRIX)*world_ray.xyz/max(.0001,-world_ray.z);
		float strength=oak_light*(1.-smoothstep(63.,115.,dist));
		colour=through_leaves(colour,sight,CAMERA_POSITION_WORLD,dist,far_edge,strength);
	}
	colour+=light*(.417+.297*portrait)*mix(vec3(.72,.824,1.),SUN,noon);
	float corner=smoothstep(.128,.764,length((uv-vec2(.504,.455))*vec2(.895,1.035)));
	colour*=1.-corner*vec3(.346,.373,.341)*(.719+.281*portrait);
	ALBEDO=colour;
	ALPHA=1.;
}
