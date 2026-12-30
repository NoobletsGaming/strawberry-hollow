// The lookup contains two vectors for the stalk, followed by a direction,
// curl and pigment for each of the three heart-shaped leaves.
varying vec3 pos;
uniform sampler2D leaf_data : filter_nearest, repeat_disable;
void vertex(){
	ivec2 start=ivec2(INSTANCE_CUSTOM.xy+.5)*ivec2(8,1);
	vec4 stem=texelFetch(leaf_data,start,0);
	int id=int(UV2.x+.5);
	vec3 local;
	if (id==0) {
		vec3 bend=texelFetch(leaf_data,start+ivec2(1,0),0).xyz;
		float t=UV.y;
		vec3 centre=stem.xyz*t+bend*sin(t*PI);
		vec3 n=normalize(stem.xyz+bend*PI*cos(t*PI));
		vec3 side=normalize(cross(n,vec3(0.,0.,-1.)));
		vec3 across=cross(n,side);
		vec3 axis=side*VERTEX.x+across*VERTEX.z;
		local=centre+axis*stem.w*(1.-.29*t);
		NORMAL=normalize(axis+n*stem.w*.29/max(.015,length(stem.xyz)));
	} else {
		vec4 blade=texelFetch(leaf_data,start+ivec2(id*2,0),0);
		vec3 dye=texelFetch(leaf_data,start+ivec2(id*2+1,0),0).xyz;
		vec3 d=blade.xyz;
		vec3 n=normalize(d);
		vec3 width=normalize(cross(vec3(.0,1.,.0),n));
		vec3 normal=cross(n,width);
		float curl=blade.w;
		float s=VERTEX.x;
		float x=VERTEX.y;
		float t=UV2.y;
		float f=21.*s+2.*curl+x;
		float g=x*2.5+curl;
		float lift=VERTEX.z-curl*(.148*s*s*s+.024*x*t)+.043*sin(g)*t+.012*cos(f)*x*x;
		local=stem.xyz+d*s+length(d)*(.698*width*x+normal*lift);
		// Transform normals with the inverse transpose of the fold.
		float ds=-curl*(.444*s*s+.024*x)+.043*sin(g)-.252*x*x*sin(f);
		float dx=-curl*.024*t+.1075*cos(g)*t+.024*x*cos(f)-.012*x*x*sin(f);
		vec2 slopes=NORMAL.xy-NORMAL.z*vec2(ds,dx);
		NORMAL=normalize(n*slopes.x+width*(slopes.y/.698)+normal*NORMAL.z);
		vec3 srgb=clamp(dye*COLOR.r,vec3(.0),vec3(1.));
		COLOR.rgb=mix(srgb/12.92,pow((srgb+.055)/1.055,vec3(2.4)),step(vec3(.04045),srgb));
	}
	vec3 p=(MODEL_MATRIX*vec4(local,1.)).xyz;
	pos=p;
	float h=clamp(local.y,0.,1.35);
	float gust=breeze(p,phase-.15);
	float k=smoothstep(.01,max(.09,stem.y),h);
	vec3 shift=vec3(.102,-.011,.053)*gust*h*k+vec3(.003,-.001,.002)*k*sin(phase*3.4+p.x*4.2+p.z*2.5)+parting(p,k*.55);
	VERTEX=local+inverse(mat3(MODEL_MATRIX))*shift;
}
