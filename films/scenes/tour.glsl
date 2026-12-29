// Eight pieces, three pictures: a house, a boat, a beach. The roof is the hull is the parasol.
// colors: coral, cream, sun, sea, leaf, ink.  params: hop (how high they fly), wind, shadow
const int DISC=0,DOME=1,DRUM=2,ROD=3,SAIL=4,BALL=5,CASE=6,CUPS=7,N=8;
vec3 at0[N],big[N];mat3 turn[N];                       // where every piece is in this picture
vec2 A,B,C;                                            // corners of the leaf, the sail, the kite
vec3 w,knot;bool bare=false;float air,stripes,tide,foam,sail;         // w: how much each page is there

// ---- the three pictures: place, size, turn of every piece
vec3 place(int g,int i){
  if(g==0)return vec3[N](vec3(0,.24,0),vec3(-.52,1.47,0),vec3(-.52,.98,0),vec3(.82,.40,-.55),vec3(.82,.86,-.55),vec3(-1.42,3.02,-.9),vec3(.48,.70,.98),vec3(-.5,.95,0))[i];
  if(g==1)return vec3[N](vec3(0,.24,0),vec3(0,1.0,0),vec3(-.68,1.27,0),vec3(-.16,.70,0),vec3(-.06,1.30,0),vec3(1.30,3.12,-.9),vec3(.62,1.20,.26),vec3(-.68,1.2,0))[i];
  return vec3[N](vec3(0,.24,0),vec3(-.74,2.72,-.2),vec3(.10,.72,.42),vec3(-.50,.40,-.2),vec3(1.42,3.0,-.2),vec3(-1.12,.80,.86),vec3(1.12,.70,.10),vec3(.10,.95,.42))[i];}
vec3 extent(int g,int i){
  if(g==0)return vec3[N](vec3(1),vec3(.84,.80,.84),vec3(1),vec3(1,.7,1),vec3(1),vec3(1),vec3(1),vec3(.2))[i];
  if(g==1)return vec3[N](vec3(1),vec3(1.42,.92,.80),vec3(.56),vec3(1,2.75,1),vec3(1),vec3(1),vec3(.86),vec3(.2))[i];
  return vec3[N](vec3(1),vec3(1.24,.66,1.24),vec3(.80,.46,.80),vec3(1,2.45,1),vec3(1),vec3(1),vec3(1),vec3(1))[i];}
vec3 angle(int g,int i){const float P=3.14159265;
  if(g==0)return vec3[N](vec3(0),vec3(0),vec3(0,.12,0),vec3(0),vec3(0),vec3(0),vec3(0,-.38,0),vec3(0))[i];
  if(g==1)return vec3[N](vec3(0,0,P),vec3(0,0,P),vec3(0,2.27,0),vec3(0),vec3(0,P,0),vec3(0),vec3(0,.25,0),vec3(0))[i];
  return vec3[N](vec3(0,0,P*2.),vec3(0,0,P*2.+.10),vec3(0,4.01,0),vec3(0,0,.10),vec3(0,P*2.,-.5),vec3(0,0,P*2.),vec3(0,.42,0),vec3(0))[i];}
mat3 euler(vec3 a){vec3 c=cos(a),s=sin(a);return mat3(c.z,s.z,0,-s.z,c.z,0,0,0,1)*mat3(c.y,0,-s.y,0,1,0,s.y,0,c.y)*mat3(1,0,0,0,c.x,s.x,0,-s.x,c.x);}

float swell(vec2 p){float a=phase*TAU;return .050*sin(2.3*p.x+.5*p.y+a)+.026*sin(4.1*p.x-1.9*p.y+a*2.+1.)+.018*sin(2.2*p.y-1.7*p.x+a+2.);}

void pose(int i,vec3 p,vec3 s,vec3 a){at0[i]=p;big[i]=s;turn[i]=euler(a);}
void act(){
  int a=0,b=0;bool go=true;float dir=1.;
  if(clip==CLIP_to_two)b=1;else if(clip==CLIP_to_three){a=1;b=2;}else if(clip==CLIP_back_two){a=2;b=1;dir=-1.;}else if(clip==CLIP_back_one){a=1;dir=-1.;}
  else{go=false;if(clip==CLIP_sail||clip==CLIP_gust)a=b=1;else if(clip==CLIP_beach||clip==CLIP_kite)a=b=2;}
  bool enter=clip==CLIP_enter;
  // when each piece leaves and how long it flies
  float leave[N]=float[N](.34,.15,.19,.20,.22,.18,.14,.30),fly[N]=float[N](.70,.92,.96,1.0,1.08,1.0,1.26,.80),high[N]=float[N](.0,1.30,1.05,.80,.95,.30,1.75,1.0),side[N]=float[N](0.,0.,1.15,-1.0,-.8,-.3,.55,0.); // side: past each other, before or behind
  float ph=phase*TAU,land=go?part(.86,1.5):1.;vec3 one=vec3(a==0,a==1,a==2),two=vec3(b==0,b==1,b==2);
  w=go?one*(1.-ease(part(0.,.35)))+two*ease(part(.95,1.7)):one;if(enter)w=vec3(ease(part(1.1,1.8)),0,0);
  air=go?bump(.1,1.5):0.;float crouch=go?bump(0.,.36):0.;
  for(int i=0;i<N;i++){
    vec3 p=place(a,i),s=extent(a,i),r=angle(a,i);
    if(go){
      float t=part(leave[i],leave[i]+fly[i]),k=ease(t),up=4.*t*(1.-t);
      vec3 q=place(b,i);p=mix(p,q,k);p.y+=high[i]*hop*up;if(i!=DISC)p.y-=max(0.,p.y-3.0)*.55*up;p.z+=side[i]*up;p.x-=dir*.22*up*(1.-abs(p.x)*.3);
      s=mix(s,extent(b,i),k);float l=part(leave[i]+fly[i],leave[i]+fly[i]+.62),g=sin(l*TAU*1.5)*exp(-3.6*l)*(1.-l),st=.10*up*(1.-up)*4.*.5;
      s*=vec3(1.+.13*g+.10*crouch-st,1.-.17*g-.14*crouch+st*1.4,1.+.13*g+.10*crouch-st);
      vec3 z=angle(b,i);r=mix(r,z,ease(part(leave[i]+.02,leave[i]+fly[i]-.04)));r.z+=dir*.16*g;r.x+=.35*up*(1.-t)*float(i==CASE);r.z-=dir*.30*crouch*float(i!=DISC)*.3;
      if(i==DISC){p.y+=.55*up;s.xz*=1.-.36*up;p.y-=.05*crouch;}
      else p.y-=.12*crouch*(p.y-.4)*.4;
    }
    if(enter){
      float d=float[N](0.,.52,.34,.62,.74,.50,.95,.4)[i],t=part(d,d+.52),g,l=part(d+.40,d+1.02);g=sin(l*TAU*1.5)*exp(-3.6*l)*(1.-l);
      if(i==DISC){float z=max(.001,spring(part(0.,.95),1.4));s=vec3(z,mix(1.,z,.4)*sat(z*6.),z);}
      else{float z=back(part(d,d+.36));p.y+=(1.-easeIn(t/.78))*step(t,.78)*1.25*hop;s*=max(.001,z);s*=vec3(1.+.16*g,1.-.2*g,1.+.16*g);r.z+=(1.-ease(t))*(i==ROD||i==SAIL?0.:.5);
        if(i==BALL){p=mix(vec3(-.9,.7,-1.2),place(0,i),back(part(.5,1.35)));}}
    }
    // what every page does while it waits
    if(i==BALL){p.y+=.05*sin(ph)*(w.x+w.y);}
    if(i==SAIL&&w.x>0.)r.z+=w.x*.028*sin(ph);
    if(i==DOME||i==DRUM)s.y*=1.+.008*w.x*sin(ph);
    if(i==CASE&&clip==CLIP_eager){float h1_=max(bump(.12,.52),0.),h2_=bump(.62,1.12),c=bump(0.,.2)+bump(.46,.68)*.9+bump(1.06,1.36);p.y+=.22*h1_+.56*h2_;r.z+=.16*h1_-.24*h2_;s*=vec3(1.+.09*c,1.-.15*c,1.+.09*c);r.y+=.5*h2_;}
    if(i!=DISC&&s.x<.02)p.y=-9.;                       // not here yet: no shadow either
    pose(i,p,s,r);
  }
  // the boat rides the water with everything on it
  float g=clip==CLIP_gust?bump(.1,1.9):0.,heave=(swell(vec2(0))+.03)*w.y+.16*g,roll=w.y*(.045*sin(ph+.9))+.13*sin(at*TAU)*g*w.y;
  mat3 m=euler(vec3(0,0,roll));vec3 o=vec3(0,.62,0);
  if(w.y>0.)for(int i=DOME;i<N;i++)if(i!=BALL){at0[i]=o+m*(at0[i]-o)+vec3(0,heave,0);if(i==CASE)at0[i].y+=.22*(clip==CLIP_gust?bump(.75,1.35):0.);turn[i]=m*turn[i];}
  sail=w.y;
  // the kite pulls, and once in a while it flies a round
  if(w.z>0.){float l=clip==CLIP_kite?ease(part(.15,1.75)):0.,q=l*TAU;vec3 d=vec3(.13*sin(ph),.09*sin(ph*2.+.6),0)*w.z;d+=vec3(-.42*sin(q),.0-.46*(1.-cos(q)),0);
    at0[SAIL]+=d;turn[SAIL]=euler(vec3(0,0,.20*sin(ph+.8)*w.z+q))*turn[SAIL];
  }
  int e=go?b:a;float k=go?ease(part(leave[SAIL]+.1,leave[SAIL]+fly[SAIL]-.05)):1.;
  vec2 As=vec2[3](vec2(-.56,0),vec2(.0,.0),vec2(-.42,.0))[a],Bs=vec2[3](vec2(.56,0),vec2(-1.28,.02),vec2(.42,.0))[a],Cs=vec2[3](vec2(0,2.0),vec2(0,1.95),vec2(0,.78))[a];
  A=mix(As,vec2[3](vec2(-.56,0),vec2(.0,.0),vec2(-.42,.0))[e],k);B=mix(Bs,vec2[3](vec2(.56,0),vec2(-1.28,.02),vec2(.42,.0))[e],k);C=mix(Cs,vec2[3](vec2(0,2.0),vec2(0,1.95),vec2(0,.78))[e],k);
  stripes=enter?0.:go?mix(one.z,two.z,ease(part(.45,.8))):one.z;
  float ts=enter?0.:go?mix(one.z,two.z,b==2?ease(part(.95,1.8)):ease(part(0.,.3))):one.z;tide=ts*(1.+.10*sin(ph));
  foam=w.y;knot=at0[CASE]+turn[CASE]*vec3(0,.29,0);
}

// ---- shapes
float sdTri(vec2 p,vec2 a,vec2 b,vec2 c){vec2 e=b-a,f=c-b,g=a-c,v=p-a,u=p-b,t=p-c,x=v-e*sat(dot(v,e)/dot(e,e)),y=u-f*sat(dot(u,f)/dot(f,f)),z=t-g*sat(dot(t,g)/dot(g,g));float s=sign(e.x*g.y-e.y*g.x);
  vec2 d=min(min(vec2(dot(x,x),s*(v.x*e.y-v.y*e.x)),vec2(dot(y,y),s*(u.x*f.y-u.y*f.x))),vec2(dot(z,z),s*(t.x*g.y-t.y*g.x)));return -sqrt(d.x)*sign(d.y);}
vec3 into(int i,vec3 p){return (p-at0[i])*turn[i]/big[i];}
float least(int i){return min(big[i].x,min(big[i].y,big[i].z));}
float dome(vec3 q){float d=sdEgg(q,vec3(1));return carve(d,q.y,.10);}
float belly(vec3 q){return sail*(.20+.05*sin(phase*TAU))*sin(sat(q.y/2.1)*3.14)*sat(-q.x*1.6);}
float leaf(vec3 q){vec2 m=(A+B+C)/3.;const float r=.13;q.z-=belly(q);
  float d=sdTri(q.xy,m+(A-m)*.80,m+(B-m)*.80,m+(C-m)*.86)-r;vec2 v=vec2(d+.045,abs(q.z)-.075+.045);return (min(max(v.x,v.y),0.)+length(max(v,0.))-.045)*.86;}
float suit(vec3 q){float d=sdBox(q,vec3(.33,.235,.13),.075);vec3 h=q-vec3(0,.235,0);d=min(d,sdBox(vec3(h.xy,0.),vec3(.12,.075,.03),.03)>0.?length(vec2(sdBox(h.xy,vec2(.105,.075),.045),h.z))-.024:length(vec2(sdBox(h.xy,vec2(.105,.075),.045),h.z))-.024);return d;}
vec2 map(vec3 p){
  vec2 r=vec2(1e3,0.);
  {vec3 q=into(DISC,p);float up=q.y;q.y+=foam*swell(p.xz)*smoothstep(.02,-.2,q.y);r=vec2(sdDrum(q,.24,1.9,.10)*least(DISC)*.94,10.);}
  {vec3 q=into(DOME,p);r=near(r,vec2(dome(q)*least(DOME),11.));}
  {vec3 q=into(DRUM,p);r=near(r,vec2(sdDrum(q,.5,.62,.07)*least(DRUM),12.));}
  {vec3 q=(p-at0[ROD])*turn[ROD];float l=big[ROD].y,k=.055*min(1.,big[ROD].x*1.2);r=near(r,vec2(sdLine(q,vec3(0),vec3(0,l,0),k),13.));}
  if(!bare||w.z<.5){vec3 q=into(SAIL,p);r=near(r,vec2(leaf(q)*least(SAIL),14.));}
  if(!bare||at0[BALL].y<1.6){vec3 q=into(BALL,p);r=near(r,vec2(sdBall(q,.34)*least(BALL),15.));}
  {vec3 q=into(CASE,p);r=near(r,vec2(suit(q)*least(CASE),16.));}
  if(w.z>.01&&!bare){vec3 q=p-at0[DRUM]-turn[DRUM]*vec3(0,.23+.13*back(w.z),0);vec3 u=q-vec3(-.17,0,.08),v=q-vec3(.18,-.0,-.04);r=near(r,vec2(min(sdDrum(u,.13,.085,.03),sdDrum(v,.13,.085,.03)),17.));
    vec3 e=at0[SAIL]+turn[SAIL]*vec3(0,-.10,0),m=(e+knot)*.5+vec3(.10,-.16,0);float s=1e3;vec3 o=knot;for(int i=1;i<6;i++){float t=float(i)/5.;vec3 n=mix(mix(knot,m,t),mix(m,e,t),t);s=min(s,sdLine(p,o,n,.013*sat(w.z*2.)));o=n;}r=near(r,vec2(s,18.));}
  return r;}

// ---- paint
const vec3 SAND=vec3(.955,.835,.640);
Stuff stuff(float id,vec3 p){
  if(id<10.5){vec3 q=into(DISC,p);float up=q.y,rad=length(q.xz);
    Stuff sand=clay(SAND);
    if(tide>0.){float shore=dot(p.xz-vec2(1.02,1.02),normalize(vec2(.55,.8)))-.12*sin(p.x*2.2-p.z*1.4+1.)+(1.-tide)*1.25;float in_=smoothstep(-.012,.012,shore),wet=smoothstep(-.26,0.,shore)*.35;
      sand=mixed(sand,clay(SAND*vec3(.86,.78,.68)),wet);sand=mixed(sand,satin(mix(col[3],col[1],smoothstep(.10,.075,shore)*.92)),in_*step(-.05,up));}
    Stuff sea=satin(col[3]);sea.rough=.26;sea.soft=.6;
    if(foam>0.&&up<-.1){vec2 z=(p.xz-at0[DOME].xz)/vec2(1.36,.76);float d=length(z)-1.,c=smoothstep(.13,.08,d+.05*sin(atan(z.y,z.x)*7.+phase*TAU));
      float s=p.x+1.9*fract(phase),line=0.;for(float k=-1.;k<2.;k++){vec2 b=vec2(p.x+3.8*(phase-.5)+3.8*k,p.z);line=max(line,smoothstep(.012,-.012,sdLine(b,vec2(.3,1.22),vec2(.85,1.22),.022)));line=max(line,smoothstep(.012,-.012,sdLine(b,vec2(-1.1,1.44),vec2(-.72,1.44),.022)));line=max(line,smoothstep(.012,-.012,sdLine(b,vec2(1.1,-1.15),vec2(1.6,-1.15),.022)));}
      line*=smoothstep(1.86,1.6,rad);sea=mixed(sea,clay(col[1]),max(c,line*.8)*foam);}
    return mixed(sea,sand,smoothstep(-.012,.012,up+.03));}
  if(id<11.5){vec3 q=into(DOME,p);float u=length(q.xz);vec3 c=mix(col[0],col[1],smoothstep(.012,-.012,q.y-.13));
    float a=atan(q.z,q.x)/TAU*10.+.5,st=smoothstep(-.02,.02,abs(fract(a)-.5)-.25);c=mix(c,col[1],st*stripes*step(.13,q.y));if(q.y<.03&&u<.93)c=mix(c,SAND*vec3(.97,.90,.80),1.);return satin(c);}
  if(id<12.5){vec3 q=into(DRUM,p);vec3 c=col[1];Stuff m=clay(c);if(q.z>0.&&abs(q.y)<.49){vec2 d=vec2(q.x,q.y+.5);float door=max(sdBox(d-vec2(-.12,.27),vec2(.15,.27),.02),-9.);door=min(sdBox(d-vec2(-.12,.2),vec2(.15,.24),.0),length(d-vec2(-.12,.44))-.15);float win=sdBox(d-vec2(.27,.50),vec2(.085,.10),.03);
      m=mixed(m,satin(col[4]),smoothstep(.008,-.008,door));m=mixed(m,gloss(col[5]),smoothstep(.008,-.008,win));m=mixed(m,gloss(col[2]),smoothstep(.006,-.006,length(d-vec2(-.03,.30))-.022));}
    vec2 f=vec2(dot(q.xz,vec2(-.766,-.643)),dot(q.xz,vec2(.643,-.766)));if(f.x>0.){float o=length(vec2(f.y,q.y-.04));m=mixed(m,satin(col[0]),smoothstep(.01,-.01,o-.27));m=mixed(m,gloss(col[5]),smoothstep(.01,-.01,o-.18));}return m;}
  if(id<13.5)return clay(SAND*vec3(.78,.62,.46));
  if(id<14.5){vec3 q=into(SAIL,p);Stuff m=mixed(clay(col[1]),clay(col[4]),smoothstep(-.02,.02,q.z-belly(q)));m.lamp=lin(col[1])*.07*sail;m.rim=.08;m.shine=.12;return mixed(m,clay(col[1]),w.z*smoothstep(-.01,.01,q.x)*.999);}
  if(id<15.5){vec3 q=into(BALL,p);Stuff m=clay(col[2]);m.lamp=lin(col[2])*.10;return m;}
  if(id<16.5){vec3 q=into(CASE,p);float s=smoothstep(.008,-.008,abs(abs(q.x)-.19)-.032)*step(q.y,.24);return mixed(satin(col[5]),satin(col[2]),s);}
  if(id<17.5)return satin(p.x<at0[DRUM].x?col[0]:col[4]);
  return clay(col[1]*.75);}

vec4 scene(vec2 p){
  act();hull=vec4(0,2.0,0,3.4);sunSize=.13;sun=vec3(-.55,1.,.62);skyLight=vec3(.33,.36,.42);
  Cam c=camera(vec3(0.,3.9,9.6),vec3(0.,1.60+.12*air,0.),3.5-.38*air);vec4 s=solid(p,c);if(s.a>.999)return s;
  bare=true;vec2 e=min(p,size-p);return over(s,contact(p,c,0.,shadow*sat(big[DISC].x)*smoothstep(4.,60.,min(e.x,e.y))));}
