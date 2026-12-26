varying vec3 pos;
void vertex(){
 pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float h=clamp(VERTEX.y-UV2.x,0.,1.35);
 float gust=breeze(p,phase-.15);
 float k=smoothstep(.01,max(.09,UV2.y-UV2.x),h);
 vec3 shift=vec3(.102,-.011,.053)*gust*h*k+vec3(.003,-.001,.002)*k*sin(phase*3.4+p.x*4.2+p.z*2.5)+parting(p,k*.55);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
}
void fragment(){
 float t=UV.y;
 float grain=sin(pos.x*560.+pos.z*348.)*sin(pos.y*820.+pos.z*327.);
 ALBEDO=COLOR.rgb; ROUGHNESS=.74; SPECULAR=.15;
 BACKLIGHT=ALBEDO*.49;
 if(UV.x>10.){
  float s=UV.x-12.;
  float a=abs(s);
  float f=clamp(t,0.,1.);
  float y=(f-.36*a-.074*a*a+.022*sin(f*14.+s*2.))*5.;
  float w=max(.016,.7*fwidth(y));
  float b=abs(fract(y+.5)-.5);
  float branch=(1.-smoothstep(.002,w+.009,b))*smoothstep(.025,.16,a)*(1.-smoothstep(.5,.94,a))*smoothstep(.01,.6,y);
  float twig=(1.-smoothstep(.002,.04,abs(fract((a+.36*f)*11.+.5)-.5)))*(1.-smoothstep(.05,.37,b));
  float fork=abs(fract(y*2.2+a*2.8+.075*sin(a*30.+y))-.5);
  twig+=.88*(1.-smoothstep(.004,.065,fork))*(1.-smoothstep(.2,.54,b));
  float rib=(1.-smoothstep(.001,.017+.7*fwidth(a),a))*(1.-smoothstep(.05,.83,f));
  float radius=pow(max(.0001,sin(PI*f)),.51)*(.43+1.06*f);
  float edge=smoothstep(.78,1.04,a/max(.001,radius));
  float facing=clamp(abs(dot(NORMAL,VIEW)),0.,1.);
  float fringe=pow(1.-facing,2.);
  float texture_detail=(1.-smoothstep(.00041,.0018,length(fwidth(pos))))*sin(pos.x*1882.+sin(pos.z*1053.)*1.9)*cos(pos.z*1620.+pos.y*1384.);
  vec3 dye=COLOR.rgb*vec3(.75,.78,.85)*(.84+.18*f+.12*edge+.048*texture_detail+.05*grain);
  dye+=vec3(.088,.09,.021)*(.55*rib+.35*branch+.17*twig);
  float crease=exp(-a*7.)*(1.-smoothstep(.24,.86,f));
  // Pale crescent follows each leaflet fold. Fade the grain outside close views.
  float mark=1.-smoothstep(.018,.094,abs(f-.45-.17*a-.012*sin(16.*a)));
  dye*=.99-.24*crease+.094*mark;
  dye+=mark*vec3(.023,.028,.004);
  float top=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y,0.,1.);
  dye*=mix(vec3(.79,.90,.88),vec3(1.13,1.03,.94),top);
  float border=pow(1.-facing,3.)+.31*edge;
  ALBEDO=dye;
  SPECULAR=.33;
  ROUGHNESS=.38+.034*texture_detail;
  BACKLIGHT=dye*vec3(.75,.62,.26)*(.23+.68*edge);
  EMISSION=dye*vec3(.045,.054,.037)+vec3(.062,.055,.009)*border;
 }

}
