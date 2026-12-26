shader_type spatial;
render_mode cull_disabled;
uniform vec4 tracks[8];
uniform vec4 forces[8];
vec3 rock_palette(float hue){return mix(vec3(.019,.043,.006),vec3(.255,.304,.032),clamp(hue,0.,1.));}

vec2 shoe_uv(vec2 pos,vec4 shoe){
 vec2 d=pos-shoe.xy;
 return vec2(dot(d,vec2(-shoe.w,shoe.z)),dot(d,shoe.zw));
}
float sole_mask(vec2 q){
 float toe=length((q-vec2(0.,.048))/vec2(.077,.092));
 float heel=length((q+vec2(0.,.079))/vec2(.061,.064));
 float waist=length(q/vec2(.052,.092));
 return 1.-smoothstep(.84,1.10,min(min(toe,heel),waist));
}
varying float pressure;
varying vec3 point;
// kind 0 reference stone, 1 soil, 2 log, 3 root, 4 soft trail
uniform int kind=0;
uniform int stage=1;
uniform int tier=-1;
uniform vec2 window_m;
uniform vec3 eye_local;
varying float distance_m;
varying vec3 smooth_n;
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return texture(nap_map,st*1.95);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void vertex(){
 point=VERTEX;
 distance_m=length(eye_local-VERTEX);
 float collapse=0.;
 if(tier>0){
  vec3 anchor=CUSTOM0.xyz;
  float fraction=smoothstep(window_m.x,window_m.y,length(eye_local-anchor));
  collapse=smoothstep(.44*CUSTOM0.w,.54+.44*CUSTOM0.w,fraction);
  VERTEX=mix(VERTEX,anchor,collapse);
 }
 pressure=0.;
 vec3 world=(MODEL_MATRIX*vec4(tier>0 ? CUSTOM0.xyz : VERTEX,1.)).xyz-vec3(115.,0.,-2.);
 if((kind==1 || kind==4) && world.y<.21){
  for(int i=0;i<4;i++){
   if(abs(forces[i].x)>.001){
    float f=forces[i].x*sole_mask(shoe_uv(world.xz,tracks[i]));
    if(abs(f)>abs(pressure)){pressure=f;}
   }
  }
  float depth_limit=.028;
  if(stage>=4 && kind==4){depth_limit=min(.028,COLOR.g*.08);}
  VERTEX.y-=pressure*(depth_limit+.006*(1.-collapse)*max(0.,UV.x-2.));
 }
 vec3 dir=NORMAL;
 if(kind==0){dir=normalize(NORMAL*.72+normalize(VERTEX+vec3(0.,.1,0.))*.28);}
 if(kind==3 && UV.x>1.5){dir=normalize(NORMAL*.31+vec3(0.,.78,.08));}
 if(kind==4){dir=normalize(NORMAL*.8+vec3(0.,.2,0.));}
 smooth_n=normalize(MODELVIEW_NORMAL_MATRIX*dir);
}
void fragment(){
 vec4 nap=nap_sample(point);
 vec4 crossnap=texture(nap_map,point.zy*1.67+point.x*vec2(-1.28,1.45));
 nap=mix(nap,crossnap,.37);
 vec3 axis=normalize(smooth_n);
 if(dot(axis,VIEW)<0.)axis=-axis;
 float blade=step(1.8,UV.x);
 float tip=clamp(UV.x-2.*blade,0.,1.);
 float fibre=tip*blade;
 float lightness=kind==4 ? COLOR.r : .36+.25*clamp(UV.y,0.,1.);
 vec3 moss=coat_color(nap,lightness);
 vec3 patch=point*vec3(31.,37.,26.);
 float variation=.47+.24*sin(patch.x+.48*patch.y+sin(patch.z))+.21*cos(patch.z-patch.x*.57)+.13*sin(3.9*patch.y+patch.z*1.7);
 float flecks=texture(nap_map,point.xz*5.7+point.y*vec2(3.17,4.3)).a;
 moss*=.54+.58*smoothstep(.18,.86,variation)+.35*flecks;
 moss+=vec3(.061,.043,.003)*smoothstep(.7,.92,flecks)*variation;
 moss+=vec3(.035,.031,.004)*smoothstep(.57,.89,nap.a);

 vec3 tilt=VIEW_MATRIX[0].xyz*(nap.r-.5)+VIEW_MATRIX[2].xyz*(nap.g-.5);
 NORMAL=normalize(axis+tilt*(.99-.57*blade)+VIEW_MATRIX[1].xyz*.16);
 float rim=1.-abs(dot(axis,VIEW));
 float glow=rim*rim;
 float density=smoothstep(.02,.55,UV.y);
 float under=1.-clamp(dot(axis,VIEW_MATRIX[1].xyz),0.,1.);
 float relief=mix(.81,1.06,density)*(.88+.24*nap.a);
 float brightness=relief+fibre*.40+.07*under;
 if(kind==3){brightness*=.84;}
 if(kind==0){
   float light=smoothstep(.22,.72,.51*variation+.32*nap.b+.17*nap.a);
   brightness*=.59+.34*light;
   moss*=vec3(.87,.96,.82);
 }
 if(kind==1 || kind==4){brightness*=.89+.22*variation;}
 // The exposed shoulder catches direct sun. Keep the gold tips readable
 // against cooler, darker recesses in the cushion.
 if(kind==2){
   float veil=smoothstep(.22,.87,variation*.71+nap.a*.29);
   brightness*=mix(.41,.69,veil);
   moss*=vec3(.85,.94,.83);
   float crown=smoothstep(.14,.86,UV.y);
   moss*=.69+.37*crown+.17*veil;
   vec4 fine=texture(nap_map,point.zy*4.17+point.x*vec2(2.78,-3.65));
   float recess=smoothstep(.32,.76,fine.b*.58+fine.a*.42);
   moss*=.57+.33*fine.b+.21*fine.a+.29*recess;
   moss+=vec3(.036,.028,.001)*crown*flecks;
   moss*=1.-.37*(1.-crown)*(1.-blade);
   NORMAL=normalize(NORMAL+VIEW_MATRIX[1].xyz*.29);
 }

 ALBEDO=(moss*brightness+vec3(.046,.039,.004)*(fibre+.54*glow))*(1.-.55*pressure);
 BACKLIGHT=ALBEDO*vec3(1.,.93,.65)*(.21+.58*fibre+.39*glow);
 EMISSION=ALBEDO*(.034+.098*glow+.11*fibre);
 if(kind==2){ BACKLIGHT*=.86; EMISSION+=ALBEDO*(.11+.16*glow); }
 ROUGHNESS=.91-.16*fibre;
 SPECULAR=.13;
}
