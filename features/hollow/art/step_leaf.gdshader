shader_type spatial;
render_mode cull_disabled;
varying vec4 tint;
void vertex() {
	tint=INSTANCE_CUSTOM;
	VERTEX.y+=UV.y*UV.y*.09*sin(6.*UV.y+8.*tint.w);
}
void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	float u=abs(UV.x);
	float rib=1.-smoothstep(.0,.077+fwidth(UV.x),u);
	float branch=(1.-smoothstep(.11,.24,abs(fract((UV.y-u*.12)*5.0)-.5)))*(1.-u);
	vec3 face=tint.rgb*(.69+.27*UV.y+.31*u);
	ALBEDO=face+vec3(.13,.128,.038)*(rib+.23*branch);
	EMISSION=face*.141;
	ROUGHNESS=.84;
	SPECULAR=.125;
	BACKLIGHT=face*.64;
}
