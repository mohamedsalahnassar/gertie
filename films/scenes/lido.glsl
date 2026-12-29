// A sea-side pool with a diving tower, from morning to night. The hour is one number, Hr: 0 morning, 1 noon, 2 evening, 3 night, 4 morning again.
// 1 unit is a metre. The pool lies from x -10 to 6 and z -4 to 6, the tower stands to the right of it, the sea is behind. colors: coral, ivory, yellow, ink, water, skin
const vec2 POOL=vec2(-2.,1.),HALF=vec2(8.,5.);
const float WATER=-.28,BED=-2.2,DOOR=1.75,CABINS=9.,TOP=6.9;
float Hr,seg,mv,first_,late,sunK,opened[4],lampOn,glow;
float catOn,catSit,catGo,catDip,catLean,kidOn,gullOn,flap,burst;vec3 catAt,kidAt,gullAt,gullTo,drop;float kLean,kTurn,kThigh[2],kKnee[2],kArm[2],kElbow[2],dropT,dropA;
vec3 L,sunC,skyA,skyZ,skyH,haze;

vec3 four(vec3 a,vec3 b,vec3 c,vec3 d){vec3 A=seg<.5?a:seg<1.5?b:seg<2.5?c:d,B=seg<.5?b:seg<1.5?c:seg<2.5?d:a;return mix(A,B,mv);}
float four(float a,float b,float c,float d){return four(vec3(a),vec3(b),vec3(c),vec3(d)).x;}

// ---- things
float slab(vec2 p,vec2 a,vec2 b,float r,float s){vec2 q=p-a,d=b-a;float h=sat(dot(q,d)/dot(d,d));return length(q-d*h)-mix(r,s,h);}
float deep(float d,float z,float h){vec2 w=vec2(d,abs(z)-h);return min(max(w.x,w.y),0.)+length(max(w,0.));}
vec2 tower(vec3 p){
  // one ribbon of concrete: up, over, and out above the water
  vec2 q=p.xy-vec2(6.2,TOP-3.);float a=atan(q.y,q.x),th=mix(.27,.17,sat(a/1.57));
  float d=q.x>0.&&q.y>0.?abs(length(q)-3.)-th:1e3;d=min(d,sdBox(p.xy-vec2(9.2,1.9),vec2(.27,2.02),.0));d=min(d,slab(p.xy,vec2(6.25,TOP),vec2(2.9,TOP),.17,.11));
  vec2 r=vec2(deep(d,p.z,.95)-.02,1.);
  float b=deep(slab(p.xy,vec2(9.,3.55),vec2(5.6,3.55),.17,.11),p.z,.6)-.02;r=near(r,vec2(b,1.));
  r=near(r,vec2(sdBox(p-vec3(4.9,3.73,0.),vec3(1.5,.035,.27),.02),2.));                                     // the springboard
  // rails
  vec3 k=vec3(p.xy,abs(p.z)-.86);float e=sdLine(k,vec3(5.,TOP+1.,0.),vec3(7.6,TOP+.95,0.),.028);for(float i=0.;i<3.;i++)e=min(e,sdLine(k,vec3(5.+i*1.3,TOP,0.),vec3(5.+i*1.3,TOP+1.,0.),.024));
  vec3 g=vec3(p.x-9.95,p.y,abs(p.z)-.3);e=min(e,sdLine(g,vec3(0.,0.,0.),vec3(0.,5.,0.),.028));
  float y=clamp(floor(p.y/.36+.5),1.,13.)*.36;e=min(e,sdLine(vec3(p.x-9.95,p.y-y,p.z),vec3(0,0,-.3),vec3(0,0,.3),.02));
  return near(r,vec2(e,3.));}
vec2 cabins(vec3 p){
  float i=clamp(floor((p.x+13.)/DOOR+.5),0.,CABINS-1.);vec3 q=vec3(p.x+13.-i*DOOR,p.y,p.z+10.4);float ax=abs(q.x),n=.3297,top=3.3-ax*.62;
  float fold=slab(vec2(ax,q.y),vec2(0.,3.36),vec2(DOOR*.5,2.82),.055,.055);vec2 r=vec2(deep(fold,q.z-.35,1.95)*.95,6.);
  float w=max(sdBox(q-vec3(0,1.6,0),vec3(DOOR*.5+.001,1.75,1.4),0.),(q.y-top)*.85);w=max(w,-sdBox(q-vec3(0,1.02,1.4),vec3(.52,1.12,.14),.02));r=near(r,vec2(w,4.));
  r=near(r,vec2(sdBox(q-vec3(0,1.02,1.28),vec3(.52,1.1,.03),.01),5.));
  return near(r,vec2(sdBall(q-vec3(0.,2.42,1.52),.11),15.));}
vec3 shade_(int i){return i==0?vec3(-8.2,0.,-6.1):i==1?vec3(-4.1,0.,-6.1):i==2?vec3(0.,0.,-6.1):vec3(-6.6,0.,8.2);}
vec2 parasol(vec3 p,float u){
  float r=length(p.xz),a=atan(p.z,p.x),A=mix(.075,1.2,u);r-=(1.-u)*.035*sin(a*8.)*sat((2.95-p.y)*1.5);vec2 q=vec2(r,p.y),tip=vec2(0,2.95),rim=tip+1.75*vec2(sin(A),-cos(A));rim.y-=.0;
  vec2 mid=mix(tip,rim,.5)+u*vec2(.05,.13);float d=min(slab(q,tip,mid,.03,.03),slab(q,mid,rim,.03,.03));
  return near(vec2(d*.8,7.),vec2(min(sdLine(p,vec3(0),vec3(0,3.08,0),.035),sdDrum(p-vec3(0,.06,0),.06,.32,.02)),8.));}
vec2 lounger(vec3 p){float d=sdBox(p-vec3(0,.34,.35),vec3(.36,.05,.72),.03);vec3 q=p-vec3(0,.36,-.35);q.yz=rot(.75)*q.yz;d=min(d,sdBox(q-vec3(0,0.,-.42),vec3(.36,.05,.44),.03));
  float l=sdBox(vec3(abs(p.x)-.28,p.y-.15,abs(p.z-.35)-.5),vec3(.03,.17,.03),0.);return near(vec2(d,9.),vec2(l,3.));}
float knock;
vec3 ringAt(){return vec3(-3.6+.35*sway(1.6,.4)-.5*knock,WATER+.07+.03*sway(1.6,0.)+.16*knock*sin(sec*7.),1.7+.22*sway(1.6,2.)+.3*knock);}

// ---- who comes by
vec2 kidShape(vec3 p){ // looks to +x. Angles from hanging down, forward is plus
  vec3 q=p;q.xy=rot(kTurn)*q.xy;vec2 up=vec2(sin(kLean),cos(kLean));vec3 neck=vec3(up*.40,0.);
  float d=sdLimb(q,vec3(0,.02,0),neck,.095,.10);vec2 r=vec2(d,11.);r=near(r,vec2(sdLimb(q,vec3(0,-.05,0),vec3(up*.10,0.),.115,.112),12.));
  vec3 head=neck+vec3(up*.20,0.)+vec3(.02,0,0);r=near(r,vec2(sdEgg(q-head,vec3(.145,.165,.14)),11.));r=near(r,vec2(max(sdBall(q-head-vec3(-.022,.022,0),.165),dot(q-head,vec3(.72,-.69,0.))-.035),13.));
  for(int i=0;i<2;i++){float k=i==0?-1.:1.;vec3 h=vec3(0.,-.03,k*.075),a=h+.36*vec3(sin(kThigh[i]),-cos(kThigh[i]),0.),b=a+.36*vec3(sin(kThigh[i]-kKnee[i]),-cos(kThigh[i]-kKnee[i]),0.);
    r=near(r,vec2(sdLimb(q,h,mix(h,a,.55),.088,.095),12.));float g=min(sdLimb(q,h,a,.072,.060),sdLimb(q,a,b,.058,.042));vec2 e=vec2(sin(kThigh[i]-kKnee[i]+1.5),-cos(kThigh[i]-kKnee[i]+1.5));g=min(g,sdLine(q,b,b+vec3(e*.10,0.),.038));
    vec3 s=neck+vec3(-up*.05,k*.125),c=s+.25*vec3(sin(kArm[i]),-cos(kArm[i]),k*.10),o=c+.25*vec3(sin(kArm[i]+kElbow[i]),-cos(kArm[i]+kElbow[i]),0.);g=min(g,min(sdLimb(q,s,c,.05,.043),sdLimb(q,c,o,.043,.040)));r=near(r,vec2(g,11.));}
  return r;}
vec2 catShape(vec3 p){ // looks to +x, sitting or on its way
  float s=catSit,g=catGo;vec3 q=p/1.35;q.xz=rot(-.78*s)*q.xz;float br=.006*sway(3.14,0.);
  vec3 a=mix(vec3(-.24,.37,0),vec3(-.13,.17,0),s),b=mix(vec3(.17,.39,0),vec3(.09,.43+br,0),s)+vec3(catLean*.10,-catLean*.09,0.);float d=sdLimb(q,a,b,mix(.115,.175,s),mix(.115,.11,s));
  vec3 h=mix(vec3(.37,.53,0),vec3(.165,.615+br,0),s)+vec3(catLean*.17,-catLean*.17,-.03*catLean);d=melt(d,sdLimb(q,b,h,.095,.08),.06);
  vec3 u=q-h;u.xz=rot(.45*s-.25*catLean)*u.xz;u.xy=rot(catLean*.6)*u.xy;float e=sdEgg(u,vec3(.132,.118,.13));e=melt(e,sdEgg(u-vec3(.09,-.03,0),vec3(.055,.045,.055)),.04);
  float tw=clip==CLIP_night?bump(2.5,2.8):0.;vec3 v=vec3(u.x,u.y,abs(u.z));e=melt(e,sdLimb(v,vec3(-.01,.08,.070),vec3(-.03-.03*tw*step(0.,u.z),.200-.03*tw*step(0.,u.z),.095),.050,.008),.02);d=min(d,e);
  for(int i=0;i<2;i++){float k=i==0?-1.:1.,w=g+(i==0?0.:3.14);
    vec3 f0=b+vec3(.02,-.06,k*.055),f1=mix(vec3(.17+.15*sin(w),.02+.05*max(cos(w),0.),k*.055),vec3(.155,.02,k*.05),s);if(i==0)f1=mix(f1,vec3(.66,-.19,-.03),catDip)+vec3(0.,.12*sin(catDip*3.14),0.);
    vec3 m=mix(f0,f1,.5)+vec3(.02,0.,0.);d=melt(d,min(sdLimb(q,f0,m,.052,.042),sdLimb(q,m,f1,.042,.036)),.03);
    vec3 r0=a+vec3(0.,-.03,k*.06),r1=mix(vec3(-.24+.15*sin(w+1.9),.02+.05*max(cos(w+1.9),0.),k*.06),vec3(.03,.03,k*.10),s);d=melt(d,sdLimb(q,r0,mix(r0,r1,.5)+vec3(-.04*(1.-s),0.,0.),.07,.045),.03);d=min(d,sdLimb(q,mix(r0,r1,.5)+vec3(-.04*(1.-s),0.,0.),r1,.045,.037));}
  float z=sway(1.6,0.),y=sway(3.2,1.);vec3 t0=a+mix(vec3(-.09,.03,0),vec3(-.12,-.10,0),s),t1=mix(vec3(-.42,.52,.03*sin(g)),vec3(-.42,.045,.05),s),t2=mix(vec3(-.50,.72,.06*sin(g)),vec3(-.60,.06+.03*z,.10+.05*z),s),t3=mix(vec3(-.44,.86,.08*sin(g)),vec3(-.70,.17+.08*z+.03*y,.12+.09*z),s);
  d=min(d,min(sdLimb(q,t0,t1,.042,.036),min(sdLimb(q,t1,t2,.036,.032),sdLimb(q,t2,t3,.032,.024))));return vec2(d*1.35*.9,14.);}
vec2 gullShape(vec3 p){vec3 f=normalize(gullTo),s=normalize(cross(f,vec3(0,1,0))),u=cross(s,f);vec3 q=vec3(dot(p,f),dot(p,u),dot(p,s))/1.25;
  vec2 r=vec2(melt(sdEgg(q,vec3(.34,.11,.11)),sdEgg(q-vec3(.30,.05,0),vec3(.115,.085,.08)),.06),17.);r.x=min(r.x,sdEgg(q-vec3(-.38,.01,0),vec3(.14,.022,.09)));
  r=near(r,vec2(sdLimb(q,vec3(.38,.04,0),vec3(.50,.02,0),.030,.010),2.));vec3 w=vec3(q.x,q.y,abs(q.z));vec3 e=vec3(.04,.05+.26*flap,.42),t=vec3(-.16,.04+.42*flap-.12,.95);
  vec3 a=w-vec3(.06,.05,.0),b=e-vec3(.06,.05,0.);float h=sat(dot(a,b)/dot(b,b));vec3 k=a-b*h;float d1=length(vec3(k.x*.30,k.y,k.z))-.035;a=w-e;b=t-e;h=sat(dot(a,b)/dot(b,b));k=a-b*h;float d2=length(vec3(k.x*mix(.32,.75,h),k.y,k.z))-mix(.034,.012,h);
  return near(r,vec2(min(d1,d2)*.75,h>.72&&d2<d1?13.:17.))*vec2(1.25,1.);}
vec2 burstShape(vec3 p){float t=dropT,d=1e3;if(t<.0||t>1.9)return vec2(1e3,0.);
  for(float i=0.;i<13.;i++){vec2 h=h2(vec2(i,4.)),e=vec2(cos((i+.6*h.x)*.483),sin((i+.6*h.x)*.483));float big=step(mod(i,3.),.5),v=mix(4.4+2.6*h.y,7.4+2.6*h.y,big),o=mix(1.5+1.3*h.x,.55+.3*h.x,big),y=v*t-6.*t*t,R=.16+o*t,s=sat(1.35-t*.80);
    vec3 tip=vec3(e.x*R,max(y,-.4),e.y*R),low=vec3(e.x*(.30+.35*o*t),-.15,e.y*(.30+.35*o*t));float len=sat(1.42-t*2.9);d=melt(d,sdLimb(p,mix(tip,low,len),tip,.23*s*len*len+.012,.075*s+.012),.17*s*len+.02);d=min(d,sdBall(p-tip*vec3(1.35,1.13,1.35)-vec3(0,.12,0),.12*s*h.y+.015));d=min(d,sdBall(p-tip*vec3(1.8,.86,1.8),.09*s*h.x+.015));}
  return vec2(d*.8,19.);}

vec2 map(vec3 p){
  vec2 r=vec2(1e3,0.);float b;
  b=sdBox(p-vec3(6.6,4.1,0.),vec3(3.8,4.3,1.1),0.);r=near(r,b>1.?vec2(b,0.):tower(p));
  b=sdBox(p-vec3(-6.,1.75,-10.1),vec3(8.1,1.8,2.2),0.);if(b<r.x)r=near(r,b>1.?vec2(b,0.):cabins(p));
  for(int i=0;i<4;i++){vec3 q=p-shade_(i);b=sdBox(q-vec3(0,1.55,0),vec3(1.8,1.7,1.8),0.);if(b<r.x)r=near(r,b>.6?vec2(b,0.):parasol(q,opened[i]));}
  vec3 q=p-vec3(-4.1,0.,-6.1);q.x=q.x-clamp(floor(q.x/4.1+.5),-1.,1.)*4.1;q.x=abs(q.x)-.85;q.z+=.2;b=sdBox(q-vec3(0,.4,0),vec3(.5,.55,1.2),0.);if(b<r.x)r=near(r,b>.5?vec2(b,0.):lounger(q));
  q=p-ringAt();q.xy=rot(.06*sway(1.6,1.))*q.xy;r=near(r,vec2(sdRing(q,.62,.19),10.));
  r=near(r,vec2(sdBox(p-vec3(0.,.2,-13.2),vec3(40.,.62,.16),.03),16.));
  // the way out of the water
  q=vec3(p.x+6.5,p.y,abs(p.z+4.)-0.);q=vec3(abs(p.x+7.6)-.32,p.y,p.z+4.05);b=length(vec2(length(vec2(q.z,max(q.y-.5,0.)+min(q.y+3.,0.)))-.28,q.x))-.035;r=near(r,vec2(b,3.));
  if(kidOn>0.){q=p-kidAt;b=sdBall(q,.95);if(b<r.x)r=near(r,b>.4?vec2(b,0.):kidShape(vec3(-q.x,q.yz)));}
  if(catOn>0.){q=p-catAt;b=sdBox(q-vec3(-.15,.45,-.1),vec3(1.,1.,.7),0.);if(b<r.x)r=near(r,b>.4?vec2(b,0.):catShape(q));}
  if(gullOn>0.){q=p-gullAt;b=sdBall(q,1.35);if(b<r.x)r=near(r,b>.4?vec2(b,0.):gullShape(q));}
  if(burst>0.){q=p-drop;b=sdBox(q-vec3(0,1.6,0),vec3(3.2,2.4,3.2),0.);if(b<r.x)r=near(r,b>.4?vec2(b,0.):burstShape(q));}
  return r;}
Stuff stuff(float id,vec3 p){return clay(vec3(1));}

vec3 paint(float id,vec3 p,out float shine){shine=0.;vec3 w=col[1];
  if(id<1.5)return lin(w)*.92*(.95+.05*noise(p*3.));
  if(id<2.5)return lin(p.x<3.75?col[0]:w);
  if(id<3.5){shine=.6;return vec3(.62,.66,.66);}
  if(id<4.5)return lin(w);
  float i=floor((p.x+13.)/DOOR+.5);
  if(id<5.5){float s=smoothstep(.30,.36,abs(fract(p.y/.13)-.5));vec3 c=lin(mod(i,3.)<.5?col[0]:mod(i,3.)<1.5?col[2]:col[4]);return c*(1.-.35*s*step(.25,p.y)*step(p.y,1.85));}
  if(id<6.5)return lin(w);
  if(id<7.5){vec3 q=p;float b=1e9;for(int k=0;k<4;k++){vec3 v=p-shade_(k);if(dot(v.xz,v.xz)<b){b=dot(v.xz,v.xz);q=v;}}float a=fract(atan(q.z,q.x)/TAU*6.+.13);return lin(mix(w,col[0],smoothstep(.0,.02,a)*smoothstep(.52,.5,a)));}
  if(id<8.5)return lin(w)*.8;
  if(id<9.5)return lin(mix(w,col[2],step(.15,fract(p.x*3.6))*.0));
  if(id<10.5){vec3 q=p-ringAt();shine=.5;return lin(mix(col[2],w,step(.5,fract(atan(q.z,q.x)/TAU*4.+.1))));}
  if(id<11.5)return vec3(.50,.245,.135);
  if(id<12.5)return lin(col[2]);
  if(id<13.5)return lin(col[3])*.8;
  if(id<14.5){shine=.4;return lin(col[3])*1.15;}
  if(id<18.5)return lin(w);
  shine=1.;return mix(vec3(.62,.92,.92),vec3(.97),smoothstep(-.3,1.1,p.y));}

// ---- light
float shade(vec3 p,float soft){if(sunK<.01)return 1.;float s=1.,t=.04;for(int i=0;i<90;i++){vec3 q=p+L*t;float h=map(q).x;s=min(s,h/(t*soft*1.4+.006));if(s<.01||q.y>8.5||t>34.)break;t+=clamp(h*.8,.02,2.5);}s=sat(s);return s*s*(3.-2.*s);}
float nook(vec3 p,vec3 n){float o=0.,s=1.;for(int i=1;i<6;i++){float h=.05+.16*float(i*i)*.35;o+=max(0.,h-min(map(p+n*h).x,abs(p.x-POOL.x)<HALF.x&&abs(p.z-POOL.y)<HALF.y?1e3:p.y+n.y*h+.02))/h*s;s*=.72;}return sat(1.-.42*o);}
// the web of light that waves throw. Each cell walks a small round in one beat
float web(vec2 p){float c=0.;for(float g=0.;g<2.;g++){vec2 q=rot(.5+g*1.1)*p*(1.25+g*.8)+g*7.3;q+=.30*sin(q.yx*1.3+vec2(phase*TAU,-phase*TAU+1.))+.10*sin(q.yx*3.1-vec2(phase*TAU+2.,-phase*TAU));vec2 i=floor(q),f=q-i;float a=9.,b=9.;
  for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 o=vec2(x,y),h=h2(i+o+g*31.);float d=length(o+.5+.38*sin(TAU*(h+phase))-f);if(d<a){b=a;a=d;}else b=min(b,d);}
  float e=b-a;c+=(exp(-e*e*70.)*.9+exp(-e*5.)*.35)*smoothstep(.15,.75,a)*(1.2-g*.45);}return c;}
vec3 poolLight(vec3 p,vec3 n){if(glow<.01)return vec3(0);vec3 c=vec3(clamp(p.x,POOL.x-HALF.x,POOL.x+HALF.x),WATER,clamp(p.z,POOL.y-HALF.y,POOL.y+HALF.y)),v=c-p;float d=length(v);v.xz+=(POOL-p.xz)*.12;v=normalize(v);
  vec2 u=(abs(n.y)>.5?p.xz:p.xy+p.z)*.55;float w=mix(web(u),1.2*flow(u*2.3,.8),.45);return vec3(.10,.62,.56)*glow*sat(dot(n,v)*.85+.13)*(.40+1.1*w)*2.1/(1.+.10*d*d)*(n.y>.5?exp(-d*1.1)*1.6:1.);}
vec3 lampLight(vec3 p,vec3 n){if(lampOn<.01)return vec3(0);vec3 s=vec3(0);float i=clamp(floor((p.x+13.)/DOOR+.5),0.,CABINS-1.);
  for(float k=-1.;k<2.;k++){float j=i+k;if(j<0.||j>CABINS-1.)continue;float on=sat(lampOn*(CABINS+3.)-j)*(.9+.1*h1(vec2(j,3.)));vec3 v=vec3(-13.+j*DOOR,2.36,-8.72)-p;float d=dot(v,v);s+=on*sat(dot(n,v)/sqrt(d)*.85+.15)/(.18+d);}return s*vec3(1.,.55,.22)*1.15;}
vec3 lit(vec3 p,vec3 n,vec3 c,float shine,vec3 d,float shadow,float hole){
  float nl=sat(dot(n,L));vec3 s=sunC*sunK*nl*shadow,a=mix(haze*.55,skyA,.5+.5*n.y)*hole;a+=c*sunC*sunK*.10*hole*(1.-.6*n.y);                               // ground light, warm
  vec3 o=c*(s+a+poolLight(p,n)+lampLight(p,n)*hole);vec3 h=normalize(L-d);return o+shine*(sunC*sunK*shadow*pow(sat(dot(n,h)),60.)*2.+.25*skyH*pow(1.-sat(dot(n,-d)),3.));}

// ---- sky and sea
float pn(vec2 p,float per){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);i.x=mod(i.x,per);float j=mod(i.x+1.,per);return mix(mix(h1(i),h1(vec2(j,i.y)),f.x),mix(h1(i+vec2(0,1)),h1(vec2(j,i.y+1.)),f.x),f.y);}
vec3 sky(vec3 d){float y=max(d.y,0.);vec3 c=mix(skyH,skyZ,1.-exp(-y*5.2));
  vec2 s=normalize(d.xz),l=normalize(L.xz+1e-4);float side=dot(s,l);c+=haze*sunK*pow(.5+.5*side,3.)*exp(-y*7.)*four(.55,.0,.75,.15);
  // flat clouds; a day is once around
  vec2 q=vec2(atan(d.x,-d.z)*3.2+(Hr)*2.,y*17.);float f=0.,a=.55,per=8.;vec2 v=q;for(int i=0;i<5;i++){f+=a*pn(v,per);v*=2.;v.y+=5.3;per*=2.;a*=.48;}
  float k=smoothstep(.56,.80,f+.10*exp(-pow((y-.13)*9.,2.))-.05)*smoothstep(.015,.09,y);
  float m0=mv;mv=first_;vec3 lightc=four(vec3(1.,.93,.80),vec3(1.05,1.05,1.03),vec3(1.1,.36,.20),vec3(.045,.085,.105));c=mix(c,lightc,k*four(.75,.85,.8,.55));mv=m0;
  float st=four(0.,0.,0.,1.);if(st>.01){vec2 g=vec2(atan(d.x,-d.z),d.y)*62.,i=floor(g),h=h2(i);float w=h1(i+9.);if(w>.80){float z=length(g-i-.2-.6*h);c+=st*vec3(.8,.95,1.)*smoothstep(.10+.09*h.x,.01,z)*(w-.8)*4.5*(.55+.45*pulse(4.,h.y,2.))*smoothstep(.02,.14,y)*(1.-k);}}
  return c;}
vec3 sea(vec3 o,vec3 d){float t=(-3.-o.y)/min(d.y,-1e-4);vec2 p=o.xz+d.xz*t;float far=exp(-t*.0055);vec3 n=vec3(0,1,0);
  vec2 g=vec2(0);for(float i=0.;i<4.;i++){float a=1.2+i*1.35,k=.5+i*.45;vec2 e=vec2(cos(a),sin(a));g+=e*cos(dot(e,p)*k+T*whole(1.6+i*.8)+i*2.)*.05;}n=normalize(vec3(g.x,1.,g.y));
  float f=.03+.97*pow(1.-sat(dot(n,-d)),5.);vec3 body=four(vec3(.09,.25,.28),vec3(.02,.24,.32),vec3(.07,.13,.18),vec3(.004,.020,.028));
  vec3 c=mix(body*(1.),sky(normalize(reflect(d,n)*vec3(1,1,1))),sat(f*.75));
  // sun and moon break up on the waves
  vec2 u=vec2(d.x/-d.z*95.,-d.y*330.);vec2 i=floor(u),h=h2(i);float w=h1(i+5.),sp=smoothstep(.42,.12,length((u-i-.5-.25*(h-.5))*vec2(.85/(.4+w),1.9)))*pow(pulse(2.+2.*step(.5,h.y),w,1.),3.);
  float lane=exp(-pow((d.x/-d.z-four(-.42,-.1,.36,-.02))*four(5.,2.,4.6,11.),2.));c+=sunC*lane*sp*step(.35,h.x)*four(.9,.35,1.3,9.)*max(sunK,.02)*far;
  return mix(sky(vec3(d.x,.004,d.z)),c,sat(far*1.25));}

// ---- the pool
vec3 waves(vec2 p,float k){vec2 g=vec2(0);for(float i=0.;i<7.;i++){float a=i*2.4+.6,q=1.1+i*.62;vec2 e=vec2(cos(a),sin(a));g+=e*cos(dot(e,p)*q+T*whole(1.6+i*.55)+i*1.7)*.016;}
  g*=k;if(dropA>0.&&dropT>0.){vec2 v=p-drop.xz;float R=length(v),f=dropT*2.1+.15,w=exp(-pow((R-f*.72)/(.35+f*.22),2.));g+=v/max(R,.05)*sin((R-f)*(9./(1.+.25*f)))*w*dropA;}
  return normalize(vec3(g.x,1.,g.y));}
vec3 bed(vec3 p,vec3 r,vec3 n0,out float len){
  // out through the floor or a wall of the pool
  vec3 c=vec3(POOL.x,(WATER+BED)*.5,POOL.y),h=vec3(HALF.x,(WATER-BED)*.5,HALF.y),m=1./r,k=abs(m)*h-(p-c)*m;len=min(k.x,min(k.y,k.z));vec3 q=p+r*len,n=len==k.y?vec3(0,1,0):len==k.x?vec3(-sign(r.x),0,0):vec3(0,0,-sign(r.z));
  vec2 u=n.y>.5?q.xz:n.z!=0.?q.xy:q.zy;vec2 g=abs(fract(u/.5)-.5);float line=smoothstep(.47,.5,max(g.x,g.y));vec3 a=vec3(.80,.92,.90)*(1.-.10*line);
  if(n.y>.5){float z=q.z-POOL.y,la=abs(abs(z)-1.67),x=abs(q.x-POOL.x);a=mix(a,vec3(.05,.20,.26),smoothstep(.14,.11,la)*smoothstep(7.,6.97,x));}
  else a=mix(a,vec3(.05,.20,.26),smoothstep(.02,.0,abs(q.y+.62)-.10)*.9);
  // the sun comes in bent, so shadows on the floor lie where they do in water
  vec3 s=-refract(-L,vec3(0,1,0),.75);float up=(WATER-q.y)/s.y;vec3 e=q+s*up;vec2 in_=HALF-abs(e.xz-POOL);float lit_=sat(min(in_.x,in_.y)*8.+.5)*sat(dot(n,s));
  float w=web(q.xz*.62+q.y*.3);if(lit_>0.)lit_*=shade(vec3(e.x,WATER,e.z),.05);
  vec3 warm=mix(sunC,vec3(dot(sunC,vec3(.33))),.30);vec3 o=a*(warm*sunK*lit_*(.42+1.05*w)+skyA*.75*(.72+.28*smoothstep(0.,1.2,min(HALF.x-abs(q.x-POOL.x),HALF.y-abs(q.z-POOL.y)))));
  // lamps in the walls
  if(glow>.01){float s=0.;for(float i=0.;i<4.;i++){float X=POOL.x-6.+i*4.;for(float k=-1.;k<2.;k+=2.){vec3 v=vec3(X,-1.1,POOL.y+k*4.95)-q;float d=dot(v,v);s+=(.35+.65*sat(dot(n,v)/sqrt(d)))/(1.+.55*d);}}
    o+=a*vec3(.42,1.,.86)*glow*s*(.65+.55*w)*1.5;if(n.z>.5){vec2 z=vec2(mod(q.x-POOL.x+2.,4.)-2.,q.y+1.1);z.x=mod(q.x-POOL.x+6.+2.,4.)-2.;o+=vec3(.75,1.,.92)*glow*(smoothstep(.2,.15,length(z))*5.+.8*exp(-length(z)*2.6));}}
  return o;}
vec3 trace(vec3 o,vec3 d,float end,int n,out float t,out float id){t=.02;id=0.;for(int i=0;i<n;i++){vec2 h=map(o+d*t);if(h.x<.0006*t+.0005){id=h.y;break;}t+=h.x*.93;if(t>end)break;}return o+d*t;}
vec3 water(vec3 p,vec3 d){
  vec3 n=waves(p.xz,four(.75,1.2,1.,.8)),r=refract(d,n,.75);float len;vec3 b=bed(p,r,n,len);vec3 tint=lin(col[4]);
  vec3 deep=exp(-len*vec3(.50,.075,.095));vec3 c=b*deep+tint*(1.-exp(-len*.13))*(sunC*sunK*.30*sat(L.y+.2)+skyA*.6+vec3(.3,1.,.9)*glow*.25);
  float f=.02+.98*pow(1.-sat(dot(n,-d)),5.);vec3 q=normalize(reflect(d,n));q.y=abs(q.y);float t,id;vec3 h=trace(p+vec3(0,.02,0),q,40.,60,t,id);vec3 m;
  if(id>0.){vec3 k=normalAt(h,.01);float sh;vec3 a=paint(id,h,sh);m=lit(h,k,a,0.,q,1.,1.);if(id>14.5&&id<15.5)m+=vec3(1.,.6,.25)*8.*lampOn;}else m=sky(q);
  c=mix(c,m,f);c+=sunC*sunK*pow(sat(dot(q,L)),500.)*6.;
  if(burst>0.&&dropT>0.){vec2 v=p.xz-drop.xz;float R=length(v),a=sat(dropT*6.)*(1.-ease(dropT/3.)),z=(1.7+.9*easeOut(dropT*.5))*a,k=fbm(vec3(v*2.6,dropT*.5));c=mix(c,vec3(.82,.95,.94)*(sunC*.30+skyA*.7),smoothstep(-.05,.10,k-.40-.32*sat(R/max(z,.05))-.22*sat(dropT*.45))*smoothstep(z,z*.6,R)*.92*sat(a*2.));}
  return c;}

vec3 deck(vec3 p,vec3 d){ // terracotta tiles, a white rim, a towel
  vec2 q=p.xz;vec2 in_=abs(q-POOL)-HALF;float e=max(in_.x,in_.y);vec3 c=lin(col[5]);
  vec2 g=q/vec2(1.6,1.6);g.x+=.5*mod(floor(g.y),2.);vec2 i=floor(g),f=abs(fract(g)-.5);c*=.93+.10*h1(i)+.05*(noise(q*5.)-.5);c*=1.-.28*smoothstep(.488,.497,max(f.x,f.y));
  vec2 w=rot(-.32)*(q-vec2(5.1,8.3));if(abs(w.x)<.62&&abs(w.y)<1.25)c=lin(mix(col[1],col[4],step(.5,fract(w.x*2.42+.25))*step(abs(w.y),1.13)));
  c=mix(c,vec3(.075,.15,.19),four(0.,0.,0.,.72));
  if(e<.55){c=lin(col[1])*(.97-.25*smoothstep(.012,.0,abs(e-.54)));vec2 k=vec2(in_.x>in_.y?q.y:q.x,0.);c*=1.-.18*smoothstep(.488,.498,abs(fract(k.x/.8)-.5));}
  c*=1.-.25*exp(-max(-p.z-11.5,0.)*0.);return c;}

void hour(){
  seg=0.;mv=0.;if(clip==CLIP_noon||clip==CLIP_splash)seg=1.;if(clip==CLIP_evening||clip==CLIP_swifts)seg=2.;if(clip==CLIP_night||clip==CLIP_paw)seg=3.;
  if(clip==CLIP_toNoon){seg=0.;mv=1.;}if(clip==CLIP_toEvening){seg=1.;mv=1.;}if(clip==CLIP_toNight){seg=2.;mv=1.;}if(clip==CLIP_toMorning){seg=3.;mv=1.;}
  bool go=mv>.5;mv*=ease(at);Hr=seg+mv;
  vec3 a=vec3(-.80,.42,.26),b=vec3(.26,.90,.30),c=vec3(.84,.44,-.30),m=vec3(-.35,.62,.38);
  L=four(a,b,c,m);sunK=1.;
  if(seg==2.&&go){float k=ease(at*2.);L=at<.55?mix(c,vec3(.95,.03,.2),k):m;sunK=at<.55?1.-ease(at*2.):ease(at*2.2-1.2);}
  if(seg==3.&&go){L=at<.4?m:mix(vec3(-.95,.03,.1),a,ease((at-.4)/.6));sunK=at<.4?1.-ease(at*2.6):ease((at-.42)/.5);}
  L=normalize(L);
  bool moon=seg==3.&&(!go||at<.4)||seg==2.&&go&&at>=.55;
  sunC=moon?vec3(.10,.19,.24):four(vec3(2.0,1.62,1.16),vec3(2.45,2.28,2.0),vec3(3.0,1.22,.38),vec3(0));if(seg==2.&&!moon)sunC=vec3(3.1,1.18,.36);if(seg==3.&&!moon)sunC=vec3(2.0,1.62,1.16);
  // the top of the sky turns first in the evening and last in the morning, the rim over the sea the other way round
  float m0=mv,b0=4.*mv*(1.-mv);first_=late=mv;if(go&&seg==2.){first_=1.-pow(1.-mv,2.6);late=pow(mv,1.7);}if(go&&seg==3.){first_=pow(mv,1.8);late=1.-pow(1.-mv,1.8);}mv=first_;
  skyA=four(vec3(.34,.48,.56),vec3(.36,.50,.62),vec3(.17,.23,.36),vec3(.014,.036,.050));
  skyZ=four(vec3(.30,.60,.66),vec3(.05,.33,.62),vec3(.07,.20,.32),vec3(.002,.010,.020));
  mv=late;skyH=four(vec3(.92,.86,.70),vec3(.50,.76,.86),vec3(1.05,.46,.17),vec3(.010,.050,.068));if(go&&seg==2.)skyH+=b0*vec3(.10,-.02,.10);if(go&&seg==3.)skyH+=b0*vec3(.34,.04,.04);mv=m0;
  haze=four(vec3(.80,.66,.44),vec3(.8,.75,.65),vec3(1.,.42,.16),vec3(.02,.05,.06));
  lampOn=four(0.,0.,.0,1.);glow=four(0.,0.,0.,1.);
  if(seg==2.&&go){lampOn=ease((at-.35)/.5);glow=ease((at-.55)/.35);}if(seg==3.&&go){lampOn=1.-ease(at/.35);glow=1.-ease(at/.45);}
  for(int i=0;i<4;i++){float k=float(i)*.11;opened[i]=seg==1.?1.:0.;if(go&&seg==0.)opened[i]=back((at-.25-k)/.4);if(go&&seg==1.)opened[i]=1.-ease((at-.3-k)/.35);}
}
vec3 through(vec3 a,vec3 b,vec3 c,vec3 d,float t){return .5*(2.*b+(c-a)*t+(2.*a-5.*b+4.*c-d)*t*t+(3.*b-a-3.*c+d)*t*t*t);}
vec3 gullPath(float t){vec3 a=vec3(-33.,4.8,-2.),b=vec3(-8.6,2.7,-.2),c=vec3(-1.,.17,1.4),d=vec3(5.6,2.9,2.8),e=vec3(12.5,7.6,4.6);t=clamp(t,0.,.9999)*4.;return t<1.?through(a*2.-b,a,b,c,t):t<2.?through(a,b,c,d,t-1.):t<3.?through(b,c,d,e,t-2.):through(c,d,e,e*2.-d,t-3.);}
void pose(float lean,float tl,float kl,float tr,float kr,float al,float el,float ar,float er,float k){kLean=mix(kLean,lean,k);kThigh[0]=mix(kThigh[0],tl,k);kKnee[0]=mix(kKnee[0],kl,k);kThigh[1]=mix(kThigh[1],tr,k);kKnee[1]=mix(kKnee[1],kr,k);kArm[0]=mix(kArm[0],al,k);kElbow[0]=mix(kElbow[0],el,k);kArm[1]=mix(kArm[1],ar,k);kElbow[1]=mix(kElbow[1],er,k);}
void life(){
  catOn=0.;kidOn=0.;gullOn=0.;burst=0.;dropT=-1.;dropA=0.;knock=0.;catSit=1.;catGo=0.;catDip=0.;catLean=0.;catAt=vec3(-1.9,0.,6.10);
  if(clip==CLIP_night||clip==CLIP_paw)catOn=1.;
  if(clip==CLIP_toNight){catOn=1.;float k=part(.9,3.25);catAt.x=mix(-10.2,-1.9,1.-pow(1.-k,1.6));catSit=ease(part(3.05,3.75));catGo=catAt.x*3.6;}
  if(clip==CLIP_toMorning){catOn=1.;float k=part(.45,3.3);catAt.x=-1.9+12.5*k*k*(1.6-.6*k);catSit=1.-ease(part(.05,.6));catGo=catAt.x*3.6;if(catAt.x>9.6)catOn=0.;}
  if(clip==CLIP_paw){catLean=ease(part(.25,.75))-ease(part(1.75,2.4));catDip=ease(part(.8,1.15))-.35*bump(1.12,1.4)-ease(part(1.42,1.75));catDip+=.10*sin(sec*38.)*bump(1.7,2.5);catDip=max(catDip,0.);drop=vec3(-1.9+.62,WATER,6.10-.64);dropT=sec-1.12;dropA=.16*exp(-max(dropT,0.)*.9)*(1.-ease(part(2.8,3.9)));}
  if(clip==CLIP_gull){gullOn=1.;float t=at*.98+.01;gullAt=gullPath(t);gullTo=gullPath(t+.012)-gullPath(t-.012);float e=1.-bump(.7,2.3)*1.0;flap=.32+.75*sin(sec*15.)*sat(.0+max(1.-part(.5,.95),part(2.0,2.25))) ;drop=vec3(-1.,WATER,1.4);dropT=sec-2.;dropA=.13*exp(-max(dropT,0.)*.9)*(1.-ease(part(3.,3.95)));}
  if(clip==CLIP_splash){float t=sec,R=3.27;kidOn=1.;kLean=0.;kTurn=0.;for(int i=0;i<2;i++){kThigh[i]=0.;kKnee[i]=0.;kArm[i]=0.;kElbow[i]=0.;}
    const float STAND=.70,EDGE=3.05,OFF=3.2,G=12.,VY=3.7;
    // up the ladder, out of sight, and over the shoulder
    float c=t*9.;if(t<1.6){float u=t<.5?-.55*(1.-t/.5):1.42*ease((t-.5)/1.1);vec2 n=u<0.?vec2(1.,0.):vec2(cos(u),sin(u));vec2 b=u<0.?vec2(9.45,3.9+u*3.):vec2(6.2,3.9)+n*R;float up=sat(u/1.42);kidAt=vec3(b+n*mix(.34,.66,up)+vec2(0.,.0),-.35+.35*up);
      pose(mix(.05,.5,sin(up*3.14)),1.1+.6*sin(c),1.6+.5*sin(c),1.1-.6*sin(c),1.6-.5*sin(c),2.4+.5*sin(c),.4,2.4-.5*sin(c),.4,1.-ease((t-1.25)/.35));}
    vec2 st=vec2(6.2+R*cos(1.42),3.9+R*sin(1.42)+.02);if(t>=1.6)kidAt=vec3(st.x,TOP+.17+STAND+.08*0.,0.);
    if(t<1.6)kidAt.y=mix(kidAt.y,TOP+.17+STAND,ease((t-1.2)/.4));
    // both arms up: look at me. Then low, and off
    float look=ease((t-1.55)/.2)-ease((t-2.1)/.15);pose(-.08,.05,.05,-.05,.05,2.75+.25*sin(t*22.),.2,2.75-.25*sin(t*22.),.2,look);if(t>1.55&&t<2.15)kidAt.y+=.10*abs(sin((t-1.6)*11.))*look;
    float low=ease((t-2.1)/.18)-ease((t-2.38)/.14);pose(.55,.95,1.7,.5,1.5,-.9,.3,-.9,.3,low);if(t<2.6)kidAt.y-=.22*low;
    float run=ease((t-2.35)/.15)-ease((t-OFF)/.12);if(t>2.35){float k=sat((t-2.35)/(OFF-2.35));kidAt.x=mix(st.x,EDGE,k*k*(1.5-.5*k)*1.);float w=(t-2.35)*17.;pose(.30,.95*sin(w),.75+.75*cos(w),-.95*sin(w),.75-.75*cos(w),-1.1*sin(w),1.3,1.1*sin(w),1.3,run);if(t<OFF)kidAt.y+=.05*abs(sin(w));}
    if(t>OFF){float f=t-OFF;kidAt=vec3(EDGE-2.65*f,TOP+.17+STAND+VY*f-.5*G*f*f,0.);
      pose(-.15,.7,.5,-.4,.4,2.7,.1,2.4,.1,ease(f/.14)*(1.-ease((f-.25)/.25)));pose(.45,2.25,2.35,2.15,2.30,1.45,1.1,1.45,1.1,ease((f-.25)/.28));kTurn=.35*ease(f/.3)-1.05*ease((f-.3)/.9);}
    float hit=OFF+(VY+sqrt(VY*VY+2.*G*(TOP+.17+STAND-WATER+.1)))/G;drop=vec3(EDGE-2.65*(hit-OFF),WATER,0.);dropT=t-hit;
    if(dropT>.0){burst=1.;dropA=.46*exp(-dropT*.75)*(1.-ease((t-6.9)/1.));knock=exp(-max(dropT-.45,0.)*1.1)*ease((dropT-.25)/.4)*(1.-ease((t-6.8)/1.1));
      if(dropT>.12){float u=back((dropT-.85)/.4)-ease((t-7.05)/.3);kidOn=u>.0?1.:0.;kidAt=vec3(drop.x,WATER-1.05+.66*u+.03*sin(t*5.),0.);kTurn=0.;pose(.08+.05*sin(t*6.),.3,.6,.1,.6,1.5+.4*sin(t*7.),.4,1.5-.4*sin(t*7.),.4,1.);if(kidOn>0.)dropA+=.10*u;}}
  }
}
// screaming swifts, high up
float swifts(vec2 p){float s=0.;if(clip!=CLIP_swifts)return 0.;for(float i=0.;i<9.;i++){vec2 h=h2(vec2(i,2.));float t=part(.05+.28*h.x,3.55+.40*h.y);if(t<=0.||t>=1.)continue;
  vec2 q[2];for(int k=0;k<2;k++){float u=t+float(k)*.012,a=-1.2+u*7.2+h.x*.5;q[k]=vec2(mix(430.,-40.,u),78.+26.*(h.y-.5))+(34.+16.*h.x)*vec2(sin(a),.62*cos(a))*smoothstep(0.,.3,u)*smoothstep(1.,.7,u)+vec2(0.,18.*u);}
  vec2 v=q[1]-q[0],f=normalize(v),e=p-q[0];float z=3.4+1.6*h.y;e=vec2(dot(e,f),dot(e,vec2(-f.y,f.x)))/z;float b=.55+.45*sin(sec*(24.+8.*h.x)+i*2.)*step(.45,fract(t*3.+h.y));e.y/=mix(.55,1.,b);
  float w=abs(e.y),d=abs(e.x-.35+.55*w*w)-.20*(1.-w*.72);d=max(d,w-1.35);d=min(d,length(e*vec2(.42,1.6))-.30);s=max(s,edge(d*z));}return s;}

vec4 scene(vec2 p){
  hour();life();vec3 o=vec3(0.,6.4,17.2);Cam cam=camera(o,o+vec3(-.02,-.25,-1.),1.92);vec3 d=ray(p,cam);
  float t,id;vec3 h=trace(o,d,90.,150,t,id);float g=d.y<0.?-o.y/d.y:1e9;vec3 c;
  if(id>0.&&(t<g||h.y>WATER-.01&&abs(h.x-POOL.x)<HALF.x&&abs(h.z-POOL.y)<HALF.y)){
    vec3 n=normalAt(h,.004+.0006*t);float sh;vec3 a=paint(id,h,sh);c=lit(h,n,a,sh,d,dot(n,L)>0.?shade(h+n*.02,.035):0.,nook(h,n));
    if(id>18.5)c+=sunC*vec3(.20,.24,.24)+skyA*.25; // light goes through it
    if(id>14.5&&id<15.5){float i=floor((h.x+13.)/DOOR+.5);c=mix(c,vec3(1.,.70,.36)*3.2,sat(lampOn*(CABINS+3.)-i));}
  }else{vec3 q=o+d*g;vec2 in_=abs(q.xz-POOL)-HALF;
    if(d.y>=0.)c=sky(d);else if(q.z<-13.2)c=sea(o,d);
    else if(max(in_.x,in_.y)<0.){float k=(WATER-o.y)/d.y;vec3 w=o+d*k;in_=abs(w.xz-POOL)-HALF;if(max(in_.x,in_.y)<0.)c=water(w,d);
      else{vec3 n=in_.y>in_.x?vec3(0,0,1):vec3(-sign(d.x),0,0);float e=in_.y>in_.x?(POOL.y-HALF.y-o.z)/d.z:(POOL.x+sign(d.x)*HALF.x-o.x)/d.x;w=o+d*e;c=lit(w,n,lin(col[1])*.9,0.,d,shade(w+n*.02,.035),.7);}}
    else c=lit(q,vec3(0,1,0),deck(q,d),0.,d,shade(q+vec3(0,.01,0),.035),nook(q,vec3(0,1,0)));}
  if(id<=0.)c=mix(c,lin(col[3])*.6,swifts(p)*.9);
  // the pool is warmer than the morning
  float st=seg<.5&&mv<=0.?1.:seg<.5?1.-ease(mv*1.6):seg>2.5?ease(mv*2.-1.):0.;if(st>.01&&d.y<0.){float a=0.;for(float i=0.;i<3.;i++){float y=.12+.36*i,k=(y-o.y)/d.y;if(id>0.&&t<k)continue;vec2 v=o.xz+d.xz*k,b=HALF-abs(v-POOL);a+=smoothstep(-.6,1.6,min(b.x,b.y))*smoothstep(.46,.86,clouds(v*vec2(.42,.6)+i*9.+vec2(0.,i*.4),.55))*(.62-.14*i);}c=mix(c,skyH*.85+.12,sat(a)*st*.55);}
  return vec4(film(c),1.);}
