#include "res://features/hollow/art/plant_sight.gdshaderinc"
varying vec3 pos;
varying vec3 sight_world;
void vertex(){
 pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	sight_world=p;
 float h=clamp(VERTEX.y,0.,1.3);
 float gust=breeze(p,phase-.32);
 float k=smoothstep(.02,.43,h);
 vec3 shift=vec3(.072,-.009,.034)*gust*h*h+parting(p,k*.86)+vec3(.007,-.006,.004)*k*sin(phase*3.6+p.x*4.+p.z*2.)*smoothstep(.05,1.,UV.y)*(1.-step(1.35,abs(UV.x)));
 VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
}
void fragment(){
	if (in_plant_sight(sight_world, CAMERA_POSITION_WORLD, -INV_VIEW_MATRIX[2].xyz, FRAGCOORD.xy)) discard;
 float x=abs(UV.x);
 float t=UV.y;
 vec3 dye=COLOR.rgb;
 float rim=0.;
 if(x<1.36){
  float u=x/max(.001,pow(max(.0001,sin(PI*t)),.53)*(.55+.859*t));
  float q=(t-.27*x-.14*x*x)*5.6+.068*sin(15.*t);
  float vein=abs(fract(q)-.5);
  float aa=max(.001,fwidth(q));
  float feather=(1.-smoothstep(.07,.35,aa))*smoothstep(.015,.14,x)*(1.-smoothstep(.73,.98,u));
  float rib=exp(-x*44.)*(1.-smoothstep(.73,.985,t));
  float filaments=(1.-smoothstep(.006,.042+aa*.54,vein))*feather;
  rim=smoothstep(.78,.99,u);
  float cells=sin(462.*pos.x+156.*pos.y)*cos(422.*pos.z+168.*pos.x);
  float young=smoothstep(.035,.22,dye.r);
  dye*=mix(vec3(1.),vec3(.47,.62,.94),young);
  dye*=.78+.16*t+.046*cells-.24*exp(-7.*x)-.125*feather*exp(-8.*vein);
  float channel=exp(-abs(vein-.085)*22.)*feather;
  dye*=1.-young*(.19*channel+.15*exp(-abs(x-.06)*31.));
  dye*=1.+.45*rib+.36*filaments+.19*rim;
  dye+=vec3(.044,.046,.009)*(.91*rib+.34*filaments+.46*rim);
 }
 float canopy=smoothstep(.09,.81,pos.y+.145*sin(pos.x*9.+pos.z*5.));
 dye*=mix(vec3(.46,.58,.65),vec3(1.04,.98,.92),canopy);
 float edge=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
 float sky=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y*.5+.5,0.,1.); ALBEDO=dye*mix(vec3(.73,.81,.91),vec3(1.24,1.08,.87),sky);
 ROUGHNESS=.55;
 SPECULAR=.17;
 EMISSION=dye*.027+vec3(.023,.021,.007)*edge;
 BACKLIGHT=dye*vec3(.48,.46,.19)*(.36+.72*rim);
}
