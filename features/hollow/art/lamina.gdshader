shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://features/hollow/art/dapple.gdshaderinc"

varying vec3 here;
varying vec3 normal;
void vertex(){
	normal=NORMAL;
	here=VERTEX;
}
void fragment(){
	float t=UV.y;
	float u=abs(UV.x*2.-1.);
	float width=max(.002,fwidth(u));
	float centre=(1.-smoothstep(.003,.020+width,u))*(1.-t*.76);
	float lip=smoothstep(.964-width,.998,u)+smoothstep(.985-width,1.,t);
	float cells=broken(vec2(t*18.,UV.x*26.));
	float nap=broken(vec2(t*93.,UV.x*137.));
	float aa=1.-smoothstep(.003,.012,length(fwidth(here)));
	float grit=mix(.5,broken(here.xy*364.+here.z*137.),aa);
	// Larger cell fields between the lateral veins scatter more light
	// than either the central spine or the waxy edge.
	float tuft=broken(here.xz*11.87+normal.xz*.16);
	float pore=broken(here.xz*73.62+vec2(nap,cells)*1.02);
	float cant=t-.18*u-.070*u*u+.023*cells;
	float channel=abs(fract(28.5*(cant+.019*pore)+.5)-.5);
	float fine=1.-smoothstep(.014,.086+width*12.,channel);
	float spur=abs(fract(7.*cant+.5)-.5);
	float tiny=abs(fract(23.*(t-.075*u+.044*nap)+.5)-.5);
	float vein=(1.-smoothstep(.009,.035+width,spur))*(1.-u);
	float stitch=(1.-smoothstep(.014,.055+width,tiny))*(1.-smoothstep(.012,.17,spur));
	float fern=1.-smoothstep(.01,.072,abs(t-.52+.135*u));
	float edge=1.-abs(dot(VIEW,NORMAL));
	float glow=clamp(.25+.75*pool(here)+.38*max(0.,normal.y)+.09*normal.x,0.,1.15);
	float back=smoothstep(.52,1.65,here.y)*max(0.,normal.y);
	float leaf=.56+cells*.22+nap*.23+.11*grit+.27*u+.26*t+.13*fern;
	vec3 colour=COLOR.rgb*leaf*(.33+glow*.56);
	// Warm light reaches the thin outer half of the high clover leaf.
	// The dark junction and the secondary veins stay visible underneath.
	float high=smoothstep(.86,1.294,here.y);
	float film=smoothstep(.07,.91,.56*t+.45*u+.29*(tuft-.47));
	float beam=smoothstep(.32,.84,.6*t+.298*tuft+.22*u+.089*pore);
	float scatter=(.46+.54*glow)*back*film;
	colour *= mix(.91+tuft*.21,.46+.52*film+.18*tuft,high);
	colour += vec3(.61,.457,.024)*scatter*(.21+.79*beam);
	colour += vec3(.17,.099,.018)*scatter*pow(fine,2.)*aa;
	colour *= 1.+aa*.218*(pore-.52);
	colour += vec3(.44,.368,.061)*(.63*centre+.32*vein+.21*lip+.156*stitch)*glow;
	colour += vec3(.47,.38,.18)*pow(edge,4.0)*(.5+.5*glow);
	colour*= .55+smoothstep(0.,.42,t)*.49;
	ALBEDO=colour*(.53+.47*stain(here));
}
