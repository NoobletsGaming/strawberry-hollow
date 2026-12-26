shader_type spatial;
render_mode cull_disabled;
uniform float clock;
varying vec3 leaf_pos; varying vec3 rest;
void vertex(){
 leaf_pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 rest=p;
 float sway=sin(clock+p.x*.78+p.z*.56)+.29*sin(2.*clock+1.7*p.z);
 float w=smoothstep(2.6,6.6,VERTEX.y);
 VERTEX.xz+=vec2(.077,.032)*w*sway;
 if(UV.x<1.5)VERTEX.y+=.022*UV.y*UV.y*sin(3.*clock+p.x*3.+p.z*2.);
}
void fragment(){
 vec3 c=COLOR.rgb;
 float u=abs(UV.x);
 float t=UV.y;
 if(u<1.4){
  // Sample the resting position so colour stays attached to each spray in wind.
  float pocket=sin(dot(rest,vec3(2.38,1.86,-1.08)))+.57*cos(dot(rest,vec3(-3.1,1.3,2.7)));
  float sky=smoothstep(2.8,5.3,leaf_pos.y+.46*pocket);
  float fresh=smoothstep(-.99,1.14,pocket+.64*sky);
  float honey=smoothstep(.68,1.35,cos(dot(rest,vec3(1.7,-2.1,3.15)))+.53*pocket);
  c*=mix(vec3(.62,.95,1.33),vec3(1.35,1.02,.78),fresh);
  c=mix(c,vec3(.40,.32,.041)*(.52+c.g),honey*.58);
  c*=.90+.13*sky;
  c+=vec3(.016,.024,.008)*(1.-sky);
  float span=pow(max(.0001,sin(PI*t)),.446)*(.59+.76*t);
  float x=u*span;
  float fade=1.-smoothstep(.012,.09,fwidth(t)+fwidth(x));
  float rim=smoothstep(.7,.99,u)+.62*smoothstep(.932,1.,t);
  float r=abs(fract((t-.28*x-.137*x*x)*5.75+.09*sin(14.*t))-.5);
  float rib=exp(-x*38.)*(1.-smoothstep(.65,.94,t));
  float vein=(1.-smoothstep(.005,.043+fwidth(r)*.45,r))*smoothstep(.018,.17,x)*(1.-smoothstep(.66,.98,u));
  float stipple=.5+.5*sin(dot(leaf_pos,vec3(93.,122.,48.)))*cos(dot(leaf_pos,vec3(166.,51.,97.)));
  c*=.86+.15*t+.075*stipple+.13*rim+fade*(.28*rib+.18*vein);
  c+=vec3(.062,.043,.008)*(rim+fade*(rib+.45*vein));
  float glint=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.6);
  ALBEDO=c;
  ROUGHNESS=.53;
  SPECULAR=.21;
  BACKLIGHT=(c*vec3(.84,.70,.27)+vec3(.12,.072,.004)*rim)*(.73+.71*rim);
  EMISSION=c*mix(vec3(.12,.20,.30),vec3(.26,.22,.09),fresh)+vec3(.081,.063,.009)*(glint+.42*rim);
 }else{
  ALBEDO=c;
  EMISSION=c*.11;
  ROUGHNESS=.84;
 }
}
