void vertex(){
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float h=max(0.,VERTEX.y-UV2.x);
 float k=smoothstep(.0,.325,h);
 vec3 wind=vec3(.082,-.011,.038)*breeze(p,phase-.08-.16*h)*h;
 wind+=vec3(.003,.001,.0015)*k*sin(phase*4.1-p.x-p.z*2.4);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*(wind+parting(p,k*.82));
}
void fragment(){
 float x=abs(UV.x);
 float t=UV.y;
 float kind=UV2.y;
 vec3 c=COLOR.rgb;
 if(x>3.95){
  float line=pow(.5+.5*cos(29.*x+sin(t*6.)*.63),9.);
  float vein=exp(-abs(x-4.5)*35.);
  float rim=smoothstep(.91,.992,t);
  float lift=smoothstep(.085,.78,t);
  vec3 cream=mix(vec3(.59,.385,.19),vec3(.91,.865,.753),lift);
  float edge=smoothstep(.28,.48,abs(x-4.5));
  cream*=mix(vec3(1.,.945,.919),vec3(1.,1.,1.),lift);
  cream*=.91+.062*smoothstep(.28,.43,abs(x-4.5))+.048*line-.075*vein;
  if(kind>3.5)cream*=vec3(.64,.45,1.21);
  else if(kind>2.5)cream*=vec3(1.07,.31,.43);
  else if(kind>.5 && kind<1.5)cream*=vec3(1.06,.59,.69);
  ALBEDO=cream;
  EMISSION=cream*(.035+.043*edge);
  BACKLIGHT=cream*vec3(.39,.29,.17)*(.54+.38*rim+.23*edge);
  SPECULAR=.235;
  ROUGHNESS=.61;
 }else{
  ALBEDO=c*vec3(.85,.86,.94);
  BACKLIGHT=c*vec3(.64,.58,.41)*.66;
  SPECULAR=.27;
  ROUGHNESS=.55;
 }
}
