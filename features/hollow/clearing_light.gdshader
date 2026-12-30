shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// A single, depth-aware pass between opaque surfaces and clear silk.
// Distances are in metres in the miniature set. The mobile renderer never
// needs to generate mipmaps for either of these viewport attachments.
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_z : hint_depth_texture, repeat_disable, filter_nearest;
uniform float sharp_to = 2.8;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float sitting = 0.0;
uniform float detail = 1.0;
// A metre on each set occupies a different number of Godot units.
// Leave these at their defaults for the conversation under the clover.
uniform float model_scale = 1.0;
uniform float focal_span = 2.97;
uniform float diameter = .0078;
uniform float woodland = 0.;
uniform float airlight = 0.;
uniform float wonder = 0.;
uniform vec2 glimmer = vec2(.7,.82);
uniform float ignition = 0.;
const vec3 SUN = vec3(1.,.717,.393);
const mat2 TURN = mat2(vec2(-.737369,.675490),vec2(-.675490,-.737369));

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float metres(vec2 uv, mat4 inv_proj) {
	float z = textureLod(scene_z, uv, 0.).r;
	vec4 v = inv_proj * vec4(0.,0.,z,1.);
	return -v.z/(max(.00001,v.w)*model_scale);
}

float elevation(float gap, float radius) {
	float slope = gap*inversesqrt(gap*gap+radius*radius+.00000001);
	return slope*(1.-smoothstep(radius*2.55,radius*5.77+.016,abs(gap)));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 scale = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.);
	float dist = metres(uv, INV_PROJECTION_MATRIX);
	float behind = smoothstep(sharp_to+.03, sharp_to+focal_span, dist);
	float front = sitting*(1.-smoothstep(.55,.749, dist/sharp_to));
	float blur = max(front, behind);
	float aperture = mix(.00185, diameter, blur);
	vec3 clean = textureLod(scene_tex, uv, 0.).rgb;
	vec3 soft = clean;
	vec3 glow = vec3(.0);
	float wrapping = 0.;
	float shadow = 0.;
	float lens = .5*PROJECTION_MATRIX[1][1]/max(dist,.001);
	float metre_pixel = 1./(lens*VIEWPORT_SIZE.y);
	vec2 d = vec2(.893,.45);
	float mass = 0.;
	float rings = detail>.9 ? 9. : 5.;
	for (int i=0;i<9;i++) {
		float index = float(i);
		if (index>=rings) {break;}
		float w = (index+.5)/rings;
		float reach = max(1.36*metre_pixel,mix(.0045,.045,w*w)*clamp(dist*.54,.58,1.7));
		// At the width of a palm the old world-space radius spans a
		// fifth of the frame. Keep the penumbra at print size instead.
		if(woodland>.0) {
			reach = min(reach, (.002+.011*w*w)/lens);
		}
		vec2 offset = scale*d*(lens*reach);
		// Opposite directions cancel on a planar slope. A nearby fold
		// darkens the furrow. Distant geometry cannot cast a contact shadow.
		if (behind<.999){
			float lo = dist-metres(uv+offset,INV_PROJECTION_MATRIX);
			float hi = dist-metres(uv-offset,INV_PROJECTION_MATRIX);
			float band = elevation(lo,reach)+elevation(hi,reach);
			shadow += max(.0,band-.066)*(1.23-.46*w);
			// A lit silhouette has a bright return on its edge. Weight it
			// toward the opening above the two faces, away from the ground.
			vec2 facing = vec2(.51,1.21)-uv;
			float side = sign(hi-lo);
			float rim = smoothstep(.064,.42,-min(lo,hi))*(1.-smoothstep(.0017,.0054,length(offset)));
			wrapping += rim*max(.0,dot(d*side,facing))*(1.0-w);
		}
		vec2 dv = scale*d*sqrt(w)*aperture;
		vec3 a = textureLod(scene_tex,uv+dv,0.).rgb;
		vec3 b = textureLod(scene_tex,uv-dv,0.).rgb;
		soft += a+b;
		// The disc of confusion also supplies a little halation on
		// bright veins, flower edges and the warm beads of water.
		glow += max(vec3(0.),a-.59)+max(vec3(0.),b-.59);
		mass += 2.;
		d = TURN*d;
	}
	soft /= mass+1.;
	shadow=clamp((1.-behind)*shadow/rings*mix(1.234,.958,woodland),.0,.74);
	vec3 colour=mix(clean,soft,smoothstep(.015,1.,blur)*.964);
	colour *= 1.-shadow*vec3(.78,.877,.842);
	float y=dot(colour,vec3(.215,.714,.071));
	float shaft = 1.-smoothstep(.0,.386,abs(uv.x+.50*uv.y-.627));
	float upper=1.-smoothstep(.0,.96,uv.y);
	vec3 distance_tint=mix(vec3(.70,.76,.73),vec3(.72,.78,.66),sitting);
	vec3 shade = colour*distance_tint+vec3(.009,.015,.022);
	shade += vec3(.135,.088,.034)*upper*shaft;
	vec3 clear = colour*mix(vec3(.946,.89,.845),vec3(1.072,1.011,.953),smoothstep(.078,.65,y));
	clear += vec3(.0027,.0031,.005);
	float foil = clamp(4.45*wrapping/rings,.0,.68)*(.54+.46*smoothstep(.04,.65,y));
	clear += SUN*foil*(.56+.44*sitting);
	vec3 result=mix(clear,shade,behind);
	result += glow*SUN*(.61/mass);
	if (woodland>0.) {
		// Sun breaks through the canopy beyond the ribbon. The narrow
		// patches of sunlight recede as the slope slips out of focus.
		float r = uv.x+.421*uv.y;
		float scatter = .63*exp(-5.1*abs(r-1.034))+.27*exp(-11.*abs(r-.83))+.23*exp(-17.*abs(r-.55));
		float haze = scatter*upper*.43*behind;
		vec3 bank = result*vec3(1.016,.991,.978);
		bank += vec3(1.,.711,.431)*haze*airlight;
		bank += vec3(.038,.071,.097)*behind*airlight;
		bank += vec3(1.,.638,.27)*max(.0,foil-.025)*.46;
		// Gold reflected on the cloth and bright, out-of-focus pollen.
		float spread = length((uv-glimmer)/scale);
		bank += ignition*exp(-9.32*spread)*vec3(.438,.187,.049);
		float fleck = .42*exp(-5.*length((uv-vec2(.74,.27))/scale));
		fleck += .25*exp(-5.*length((uv-vec2(.22,.79))/scale));
		float fire = (fleck+.247*behind+.119*upper)*wonder;
		bank = mix(bank,vec3(1.,.713,.353),.42*fire);
		bank += (vec3(.687,.365,.162)*fire+glow*(.89/mass))*wonder;
		result = mix(result,bank,woodland);
	}
	float corner = smoothstep(.19,.766,length((uv-vec2(.52,.46))*vec2(.93,1.)));
	result *= 1.-corner*vec3(.287,.313,.263);
	ALBEDO = mix(clean,result,amount);
	ALPHA = 1.;
}
