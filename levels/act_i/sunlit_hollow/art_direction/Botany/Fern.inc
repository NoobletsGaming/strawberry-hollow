#include "res://features/hollow/art/plant_sight.gdshaderinc"
varying vec3 pos;
varying vec3 sight_world;
void vertex(){
 pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	sight_world=p;
 float h=clamp(VERTEX.y,0.,1.35);
 float gust=breeze(p,phase-.21-.25*h);
 float k=smoothstep(.01,.43,h);
 vec3 shift=vec3(.115,-.021,.054)*gust*h*h+vec3(.006,-.003,.003)*k*sin(phase*2.97+p.z*4.8+p.x*2.7)+parting(p,k*.99);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
}
void fragment(){
	if (in_plant_sight(sight_world, CAMERA_POSITION_WORLD, -INV_VIEW_MATRIX[2].xyz, FRAGCOORD.xy)) discard;
 float x=abs(UV.x);
 float t=UV.y;
 vec3 dye=COLOR.rgb;
 float rim=0.;
 if(x<1.35){
  float span=pow(max(.0001,sin(PI*t)),.49)*(.46+.936*t);
  rim=smoothstep(.8,1.,x/max(span,.001));
  float vein=abs(fract(5.*(t-.22*x-.1*x*x))-.5);
  float minor=(1.-smoothstep(.004,.03+fwidth(vein),vein))*smoothstep(.04,.24,x);
  float rib=exp(-x*36.)*(1.-smoothstep(.55,.95,t));
  float fibre=sin(64.*x+4.*sin(t*6.))*sin(78.*t+19.*x);
  dye*=.78+.235*t-.14*exp(-6.*x)+.029*fibre;
  dye+=vec3(.125,.112,.022)*(.75*rib+.36*rim+.31*minor);
 }
 float edge=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
 ALBEDO=dye*mix(vec3(.49,.61,.68),vec3(1.06,1.02,.94),smoothstep(.035,.38,pos.y));
 EMISSION=dye*.035+vec3(.061,.051,.017)*edge;
 SPECULAR=.21;
 ROUGHNESS=.53;
 BACKLIGHT=dye*vec3(.66,.55,.17)*(.61+.44*rim);
}
