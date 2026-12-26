shader_type spatial;
render_mode cull_disabled;
uniform float clock;
varying vec3 pos;
void vertex(){
 pos=VERTEX;
 float k=smoothstep(-.16,.11,pos.y);
 VERTEX.xz+=vec2(.005,.002)*k*(sin(clock*2.8+pos.x*.8)+.44*sin(clock*4.2+pos.z));
}
float hash3(vec3 cell){
 vec3 r=fract(cell*vec3(.1031,.1030,.0973));
 r+=dot(r,r.yxz+33.33);
 return fract((r.x+r.y)*r.z);
}
float pulp(vec3 uv){
 vec3 i=floor(uv),f=fract(uv);
 f=f*f*(3.-2.*f);
 vec3 x=vec3(1.,0.,0.),y=x.zxy,z=x.yzx;
 return mix(mix(mix(hash3(i),hash3(i+x),f.x),mix(hash3(i+y),hash3(i+y+x),f.x),f.y),
            mix(mix(hash3(i+z),hash3(i+z+x),f.x),mix(hash3(i+y+z),hash3(i+z+y+x),f.x),f.y),f.z)-.5;
}
void fragment(){
 vec3 col=COLOR.rgb;
 float footprint=length(fwidth(pos));
 float micro=1.-smoothstep(.00041,.0016,footprint);
 float grain=0.;
 float bloom=0.;
 if(UV.x>2.5 && UV.x<4.5){
  vec3 uv=pos*685.;
  grain=micro*pulp(uv);
  bloom=pulp(pos*115.)*(1.-smoothstep(.002,.008,footprint));
  bloom+=.44*pulp(pos*357.)*(1.-smoothstep(.001,.005,footprint));
  vec3 detail=vec3(grain,micro*pulp(uv+17.1),micro*pulp(uv-8.5));
  NORMAL=normalize(NORMAL+.045*mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*detail);
 }
 vec3 ref=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
 float sky=max(0.,dot(ref,normalize(vec3(-.38,.84,-.53))));
 float sky2=max(0.,dot(ref,normalize(vec3(-.82,.55,.24))));
 if(UV.x>4.5){
  ALBEDO=col*mix(vec3(.69,.43,.22),vec3(1.,.93,.8),smoothstep(.1,.86,UV.y));
  EMISSION=col*(.13+.48*pow(sky,9.));
  ROUGHNESS=.31;
 }else if(UV.x>2.5){
  float well=UV.x-3.;
  float pale=smoothstep(.055,.46,col.g);

  float shine=.097*pow(sky,8.)+.27*pow(sky,55.)+.15*pow(sky2,36.);
  float fleck=pow(max(0.,dot(ref,normalize(vec3(-.21,.83,-.67)))),345.);
  ALBEDO=col*(.67+.21*smoothstep(.1,.78,UV.y)+.13*grain+.14*bloom-.14*well);
  ROUGHNESS=.26+.10*pale+.21*well+.092*grain+.064*bloom;
  SPECULAR=.31;
  EMISSION=col*.067+vec3(1.,.87,.72)*(shine+.23*fleck)*(1.-.45*pale)*(1.-.82*well);
  BACKLIGHT=col*vec3(.26,.09,.032);
 }else{
  float x=abs(UV.x);
  if(x<1.5){
   float rib=exp(-x*32.)*(1.-smoothstep(.62,.99,UV.y));
   float branch=abs(fract((UV.y-.36*x-.09*x*x)*5.)-.5);
   float veins=(1.-smoothstep(.005,.044+fwidth(branch),branch))*smoothstep(.015,.14,x);
   col*=.93+.16*veins+.22*rib+.11*smoothstep(.72,.94,x);
   col+=vec3(.059,.069,.012)*(rib+.28*veins);
  }
  ALBEDO=col;
  EMISSION=col*.1;
  BACKLIGHT=col*.42;
  ROUGHNESS=.52;
 }
}
