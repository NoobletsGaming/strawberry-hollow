shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

#include "res://features/hollow/glen/rain/gravel.gdshaderinc"

uniform int kind = 0; // 0 is flowing, 1 is the still pool
uniform int season = 0;
// Sun through the opening is read from the shared day. Remain independent
// of game state and let the boat and both banks use the same local light.
uniform float sunshine = .84;
uniform float low_sun = 0.0;
uniform float air = .4;
uniform float flow = 0.0;
uniform bool adjust_level = false;
uniform float level_y = 0.205;
uniform sampler2D grounding : hint_default_black, filter_linear, repeat_disable;
uniform float front = 1.08;
uniform float tail = -0.08;
uniform float waves = -1.0;
uniform vec2 ring_source = vec2(0.0);
varying vec3 local_p;
varying vec3 world_p;
varying vec3 view_x;
varying vec3 view_z;
varying vec2 surface_uv;

void vertex() {
	surface_uv = UV;
	if (adjust_level) {
		// The last part sinks just under the pool, at every supplied level.
		VERTEX.y = mix(VERTEX.y, level_y - 0.012, smoothstep(0.76, 1.0, UV.x));
	}
	local_p = VERTEX;
	// The same light falls on the bank and water. Ripples use local space.
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	view_x = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	view_z = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

// Local shadows follow the moving hulls, even without a filtered shadow map.
uniform vec2 pier = vec2(10.0);
uniform vec3 skiff = vec3(10.0, 10.0, 0.0);

// Transform water samples into the moving boat's local frame. Each
// of fold_boat.B -> R's six panels has two triangles. Their planes
// intersect for a convex fold or join for a concave fold. Leave
// 1.4 mm for the stitched paper edge. Roll and pitch both matter.
uniform mat4 skiff_local;
bool in_paper(vec4 h) {
	return
	max(dot(h, vec4(0.431182, -0.753406, 0.496449, -0.107660)),
		dot(h, vec4(0.418197, -0.470487, 0.777016, -0.174173))) <= 0.0014 &&
	max(dot(h, vec4(0.549478, -0.835508, 0.000000, -0.044839)),
		dot(h, vec4(0.582200, -0.812883, 0.016258, -0.049505))) <= 0.0014 &&
	min(dot(h, vec4(0.632717, -0.429551, -0.644326, -0.144973)),
		dot(h, vec4(0.272982, -0.696767, -0.663322, -0.122520))) <= 0.0014 &&
	max(dot(h, vec4(-0.389852, -0.792181, -0.469538, -0.102771)),
		dot(h, vec4(-0.376401, -0.513906, -0.770859, -0.173443))) <= 0.0014 &&
	min(dot(h, vec4(-0.584690, -0.811257, 0.000000, -0.047323)),
		dot(h, vec4(-0.552647, -0.833249, 0.016665, -0.042579))) <= 0.0014 &&
	min(dot(h, vec4(-0.660633, -0.388833, 0.642163, -0.143945)),
		dot(h, vec4(-0.316209, -0.653616, 0.687604, -0.126370))) <= 0.0014;
}

// Evaluate the four integer grid addresses together. A corner is
// identical on either side of the join, including as a ripple crosses
// a negative coordinate. Avoid mixing tiny offsets into the address.
float moving_grain(vec2 p) {
	vec2 tile = floor(p);
	vec2 f = p - tile;
	f = f*f*(3.0 - 2.0*f);
	uvec2 id = uvec2(ivec2(tile));
	uint cell = id.x*92837111u + id.y*689287499u;
	uvec4 v = uvec4(cell) + uvec4(0u,92837111u,689287499u,782124610u);
	v = (v ^ (v >> uvec4(15u))) * uvec4(1759714729u);
	v = (v ^ (v >> uvec4(13u))) * uvec4(1132462527u);
	vec4 h = vec4(v >> uvec4(16u)) * (1.0 / 65535.0);
	vec2 row = mix(h.xz,h.yw,f.x);
	return mix(row.x,row.y,f.y);
}

void fragment() {
	vec2 p = local_p.xz;
	bool basin = kind == 1;
	// At the overlap the pool and stream see exactly the same pebbles,
	// wind and depth. The seam fades out as the last water runs through.
	float along = 1.0-smoothstep(-5.23,-4.74,p.y);
	float cross_in = abs(abs(p.x)-1.13);
	float tongue = (1.0-smoothstep(.22,.34,cross_in))*(1.0-along)*flow;
	float pool_mix = basin ? 1.0-tongue : (adjust_level ? along : 0.0);
	// Blend the wave fields themselves. Multiplying TIME by a speed
	// varying over the pool causes extreme stretching after a long walk.
	float age = TIME * 0.57;
	float quiet_age = TIME * 0.21;
	vec2 current = vec2(0.044*sin(age), age);
	vec2 drift = vec2(-0.11*cos(quiet_age),quiet_age);
	float roll_a = moving_grain(p*vec2(3.3,4.7)+current);
	float roll_b = moving_grain(p*vec2(4.1,4.5)+drift);
	float rolling = mix(roll_a,roll_b,pool_mix);
	float small = mix(moving_grain(p*vec2(8.5,10.7)+vec2(roll_a*1.33,age*2.41)),
		moving_grain(p*vec2(8.5,10.7)+vec2(roll_b*1.33,quiet_age*2.41)),pool_mix);
	float crest = 0.0;
	float wake = 0.0;
	float inlet = 0.0;
	float edge = 0.0;
	float d = length(p-ring_source);
	if (!basin) {
		float t = surface_uv.x;
		float u = abs(surface_uv.y);
		float end = t + 0.026 * (small - 0.50) + u * u * 0.032;
		if (end > front || end < tail) { discard; }
		// Thin, broken glints leave the wet edge visible without a white bar.
		crest = smoothstep(front-0.060,front,end) + 0.26*(1.0-smoothstep(tail,tail+0.054,end));
		crest *= mix(0.34, 1.0, smoothstep(0.24, 0.72, 0.65*rolling+0.35*small));
		float flowline = cos((adjust_level ? 50.0 : 10.0)*t-11.1*TIME+3.7*small+1.97*u);
		wake = (0.20+0.40*small) * smoothstep(0.78,1.0,flowline) * flow
			* smoothstep(0.21,0.67,rolling);
		edge = smoothstep(0.53, 0.99, u);
	} else {
		edge = smoothstep(mix(0.61,0.68,flow), 0.94, surface_uv.x);
		edge = mix(edge,smoothstep(.154,.283,cross_in),tongue);
		if (waves >= 0.0) {
			// The pulse still travels from the actual contact point. Gentle
			// anisotropy and noise break the mechanically perfect circles.
			vec2 radial = p - ring_source;
			float bent_d = length(radial * vec2(0.97, 1.03));
			bent_d += smoothstep(0.03,0.24,d) * (0.034*(rolling-0.5)+0.018*(small-0.5));
			float age_at_p = 1.49 * waves - bent_d;
			float mask = smoothstep(-0.02,0.03,age_at_p)*(1.0-smoothstep(0.01,0.72,age_at_p));
			float broken = mix(0.36,1.0,smoothstep(0.27,0.69,0.64*rolling+0.36*small));
			wake = mask * sin(34.0*age_at_p+0.34*small) * broken;
			inlet = (1.0-smoothstep(0.0,0.28,d))*min(4.0*waves,1.0)*(1.0-smoothstep(.98,1.36,waves));
		}
	}
	float a = p.x*17.0 + p.y*9.0 + rolling*4.0;
	float b = p.y*29.0 - p.x*5.0 + small*2.1;
	vec2 waves_here = mix(cos(vec2(a,b)+age*vec2(3.,6.)),
		cos(vec2(a,b)+quiet_age*vec2(3.,6.)),pool_mix);
	vec2 grad = mat2(vec2(.78,.31),vec2(-.34,.57))*waves_here;
	grad *= mix(.062,.036,pool_mix)*(.8+.50*air);
	if (basin) { grad += (p-ring_source) / max(d,0.001) * wake * 0.105; }
	NORMAL = normalize(NORMAL - view_x * grad.x - view_z * grad.y);
	if (dot(NORMAL,VIEW)<0.0) { NORMAL = -NORMAL; }
	float rim = pow(1.0-abs(clamp(dot(NORMAL,VIEW), -1.0, 1.0)),2.4);

	// Refraction through the running stream and the deeper, quieter pool.
	// World height stays out of these calculations so the bed cannot drift.
	vec2 to_eye = vec2(dot(VIEW,view_x),dot(VIEW,view_z));
	float gaze = max(0.2,abs(dot(NORMAL,VIEW)));
	float mouth = pool_mix;
	float depth = mix(0.062,clamp(level_y-0.04,0.09,0.24),mouth)*(1.0-0.79*edge);
	vec2 bent = to_eye * inversesqrt(1.78-dot(to_eye,to_eye));
	vec2 bed_p = p - bent * depth + grad * depth * 0.77;
	float cell_read = 1.0 - smoothstep(0.018,0.054,max(length(dFdx(p)),length(dFdy(p))));
	// Individual pieces of gravel are easy to see in the shallows.
	// Suspended sediment softens them across the deeper bowl.
	float settled = smoothstep(.081,.27,depth/max(.63,gaze));
	vec3 bed = creek_floor(bed_p,cell_read*(1.-.25*settled));
	// Moving slivers of light focus on the rounded stones, not on a fixed grid.
	vec2 lens_p = (bed_p+0.38*grad)*vec2(6.7,10.2);
	float lace_a = moving_grain(lens_p+current*.23);
	float lace_b = moving_grain(lens_p-drift*.18);
	float lace = mix(lace_a,lace_b,pool_mix);
	// A broken network of moving light ribbons. Broaden and fade at
	// distance, retaining the small dark shapes between the pebbles.
	float aa = min(fwidth(lace),0.16);
	float tendril = mix(small,rolling,.54);
	float net = abs(lace-.5+.13*(small-.5));
	float caustic = (1.-smoothstep(.009,.049+aa,net))
			* smoothstep(.32,.76,tendril)*cell_read*(.50+.5*sunshine);
	float bend = pow(max(.0,1.-5.2*abs(small-.61)),2.)*smoothstep(.52,.81,lace);
	bed *= .82+.37*rolling+1.68*caustic+.73*bend*sunshine;
	vec3 transmission = exp(-vec3(3.70,2.3,1.44)*depth/max(0.60,gaze));
	vec3 teal = mix(vec3(.009,.083,.092),vec3(.027,.221,.194),small*.29+rolling*.71);
	vec3 water = mix(teal,bed*transmission+teal*.55,.81-rim*.46);
	// Keep the overhead gap attached to the world as the eye passes under it.
	vec2 mirror = p - 1.26*to_eye + 3.9*grad;
	float reed = moving_grain(mirror*vec2(1.45,0.78) + rolling*0.28);
	float sky = smoothstep(0.25,0.75,0.64*reed + 0.24*rolling + 0.12*small);
	vec3 reflection = mix(vec3(.074,.137,.057),vec3(.30,.482,.495),sky);
	water = mix(water,reflection,clamp(0.088+rim*0.58+0.15*sky,0.0,0.63));
	if (season == 2) { water *= vec3(1.14,0.98,0.89); }
	if (season == 3) { water *= vec3(0.82,0.95,1.08); }
	water *= mix(vec3(1.0),vec3(0.68,0.77,0.70),smoothstep(0.58,0.98,edge));
	float gleam = clamp(0.18*max(0.0,wake)+0.30*crest + inlet*0.18,0.0,0.45);
	float band = dot(p,normalize(vec2(.84,-.375))) + .42*to_eye.x;
	float glow = cos(8.9*band+2.7*rolling+.66*small);
	float beam = 0.115+0.885*smoothstep(0.24,0.87,0.22*rolling+0.39*reed+.46*glow);
	float spark = catch_light(p, TIME*0.87,grad,beam,0.67+0.33*gaze) * (1.0-edge*0.7);
	vec2 arm = vec2(cos(skiff.z),-sin(skiff.z));
	vec2 at = p - skiff.xy;
	float inside_x = abs(dot(at,arm));
	float inside_z = abs(dot(at,vec2(-arm.y,arm.x)));
	// Use the full moving paper hull at the bend and the pool seam.
	if (dot(at,at) < 0.126 && in_paper(skiff_local * vec4(local_p,1.0))) { discard; }
	float under = 1.0-smoothstep(.45,1.1,length(vec2(inside_x*4.5,inside_z*3.0)));
	if (basin) {
		under = max(under, 1.0-smoothstep(.67,1.32,length((p-pier)*vec2(4.1,3.9))));
	}
	// A short reflecting lip follows the real paper hull and its turn.
	vec2 keel = vec2(inside_x*5.2,inside_z*3.0);
	float fine = max(0.015,fwidth(length(keel)));
	float line = 1.0-smoothstep(0.007,0.028+min(fine,0.09),abs(length(keel)-1.01+0.10*(rolling-0.5)));
	gleam += (0.11+0.04*abs(wake))*line*smoothstep(0.43,0.82,0.43*rolling+0.57*small);
	// Join the rock to its reflection. Interpolate the footprint during a
	// pour instead of sliding a decal or using scene depth.
	vec4 feet = texture(grounding,(p+vec2(2.15,7.4))/vec2(4.3,7.4));
	float fill = clamp((level_y-.13)/.075,0.0,2.0);
	float contact = mix(mix(feet.r,feet.g,min(fill,1.0)),feet.b,max(fill-1.0,0.0));
	float shade = clamp(contact*1.38,0.0,1.0);
	float soft = min(.17,.5*fwidth(contact));
	float lip = 1.0-smoothstep(.004,.042+soft,abs(contact-.395+.052*(small-.5)));
	gleam += lip*smoothstep(.28,.79,small)*.123;
	spark *= (1.0-shade);
	// The quiet, broad bands at grazing angles come from the same little
	// opening above the channel as the individual glittering crests.
	float wash = smoothstep(.64,.98,beam)*smoothstep(.26,.76,small)*(.12+.41*rim);
	// Near the horizon the narrow canopy opening reflects a broader,
	// low amber streak. It fades with the same clouds as the land.
	vec3 fleeting = mix(vec3(1.0,.79,.43),vec3(1.,.48,.14),low_sun);
	water += fleeting*wash*(.54*sunshine+.41*low_sun);
	float yard_light = .014+.975*sunshine+.42*low_sun;
	water = mix(water,vec3(.024,.064,.042),shade*.82);
	water = mix(water,vec3(0.60,0.88,0.89),gleam);
	ALBEDO = mix(in_canopy(water,world_p),water,.48)*(1.0-.74*under);
	EMISSION = (vec3(0.002,0.015,0.022)+vec3(0.38,0.66,0.61)*gleam*.29
			+ fleeting*(spark*3.9*yard_light+.091*wash*low_sun))*(1.0-.95*under);
	ROUGHNESS = 0.76;
	SPECULAR = 0.0;
}
