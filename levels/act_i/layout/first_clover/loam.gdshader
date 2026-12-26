shader_type spatial;
render_mode cull_disabled;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 pos;
void vertex() { pos = VERTEX*100.; TANGENT=vec3(1.,0.,0.); BINORMAL=vec3(0.,0.,1.); }
void fragment() {
	vec2 p = pos.xz;
	float sun = break_light(pos,TIME);
	float broad = tuft(p*.224);
	float vein = tuft(p*.82);
	float soil = tuft(p*2.74);
	float close = 1.-smoothstep(.04,.124,length(fwidth(p)));
	float grain = (tuft(p*9.6)-.5)*close;
	float chips = tuft(p*4.8+vein*.19);
	float crumbs = smoothstep(.67,.9,chips)*(.39+.61*close);
	float lane = .4*min(p.x,112.)+.069*max(0.,p.x-112.)+1.65*sin(.08*p.x);
	float gap = abs(lane+p.y);
	float wear = 1.-smoothstep(2.,8.9,gap+4.7*(broad-.48)+1.75*(vein-.5));
	wear *= smoothstep(2.,18.,p.x)*(1.-smoothstep(174.,213.,p.x));
	float shade = .47*broad+.29*vein+.24*soil;
	vec3 moss = mix(vec3(.034,.062,.009),vec3(.237,.329,.042),shade);
	vec3 dirt = mix(vec3(.132,.058,.028),vec3(.43,.249,.096),shade);
	float clay = smoothstep(.23,.77,wear*.77+.48*(.5-vein)+.36*(.5-soil));
	vec3 floor_color = mix(moss,dirt,clay*.88);
	floor_color *= .94+.52*grain+.31*(soil-.5)+.32*crumbs+.17*(chips-.5);
	vec2 patch_foot = (p-foot.xz)*vec2(.7,.93);
	float contact = (1.-smoothstep(.44,2.21,length(patch_foot)))*(1.-smoothstep(.24,2.8,foot.y));
	float shelter = (1.-smoothstep(1.,7.3,length(p-vec2(56,-17))))*.32;
	float western = smoothstep(-3.4,5.4,p.x+(broad-.5)*1.38);
	vec2 rug = p*.01-vec2(1.35,-.30);
	float fibre = .46*tuft(rug*22.)+.32*tuft(rug*110.)+.22*tuft(rug*720.);
	vec3 join_color = mix(vec3(.035,.075,.012),vec3(.15,.25,.045),fibre);
	ALBEDO = mix(join_color,underwood(floor_color,sun),western)*(1.-.41*contact-shelter);
	ROUGHNESS = .96;
	SPECULAR = .08;
	NORMAL_MAP = normalize(vec3(.55*(soil-.5)+.42*grain,.4*(chips-.5)-.45*grain,1.))*.5+.5;
	NORMAL_MAP_DEPTH = .82*western;
}
