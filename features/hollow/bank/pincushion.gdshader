shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/art/dapple.gdshaderinc"

uniform bool sprigs = false;
varying vec3 here;
varying float height;

void vertex(){
	here=VERTEX;
	height=UV.y;
}

void fragment() {
	if(!FRONT_FACING) NORMAL=-NORMAL;
	vec2 p = here.xz*vec2(7.253,8.25);
	vec2 u = mat2(vec2(.913,.408),vec2(-.408,.913))*p;
	float w = broken(u*.81);
	float m = broken(p*2.317+vec2(.032,.054));
	float detail = length(fwidth(p));
	float clump = broken(p*7.1+vec2(.319,.566)*w);
	float nap = mix(.48,broken(p*35.+vec2(m-.5,w-.27)),1.-smoothstep(.009,.053,detail));
	float speck = mix(.5,broken(p*96.+vec2(.47,.33)),1.-smoothstep(.002,.022,detail));
	float tip = sprigs?pow(height,1.65):0.;
	float seed = .35*m+.27*clump+.22*nap+.16*speck;
	float cushion = smoothstep(.29,.767,w*.32+seed*.68+.11*tip);
	float sun = smoothstep(.402,.707,broken((here.xz+here.y*vec2(-.54,-.73))*vec2(7.7,14.31))+.24*w);
	float moss = smoothstep(.113,.583,COLOR.r+.211*(clump-.5)+.226*(m-.5));
	vec3 soil = mix(vec3(.093,.046,.018),vec3(.413,.174,.069),smoothstep(.29,.68,seed));
	vec3 turf = mix(vec3(.065,.083,.007),vec3(.346,.358,.066),cushion);
	turf *= mix(vec3(.877,.817,.764),vec3(1.16,1.05,.911),sun);
	float fuzz = smoothstep(.681,.911,nap+.32*(speck-.39));
	ALBEDO = mix(soil,turf,moss)*(.69+.276*sun+.33*tip);
	AO = mix(.61,.97,smoothstep(.089,.67,seed));
	ROUGHNESS = .94;
	EMISSION = mix(vec3(.026,.012,.007),vec3(.011,.018,.001),moss)+vec3(1.,.613,.184)*moss*sun*(.091*tip+.076*fuzz);
	BACKLIGHT = ALBEDO*.87*tip;
	SPECULAR=.21;
}
