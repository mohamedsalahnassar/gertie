// A hermit crab who is proud of its house. colors: house, stripes, crab, ink, mouth of the house, white of the eyes.
// params: stripes, how many go round the house once; bigClaw, 1.2 is one large and one small claw
// ---- the pose. scene() sets it, map() reads it. The home pose is the one written here
float big=1.,lean=0.,turn=0.,squash=1.;        // the whole figure
vec3 off=vec3(0),roll=vec3(0);                 // where it is; how the house alone is tilted: sideways, forward, round itself
float low=0.;                                  // the house comes down to the floor
vec3 body=vec3(-.28,.42,.48);float bs=1.,legs=1.,feet=0.; // middle of the crab, its size, 0 with the legs folded, feet off the floor
vec3 eyeL=vec3(-.215,.41,.16),eyeR=vec3(.20,.48,.10);     // seen from the middle of the crab
const vec2 OPEN=vec2(1.0,-1.1),SHUT=vec2(-.34,-.28),GLAD=vec2(.40,.46); // how high the upper and the lower lid end, as angles
vec2 shutL=OPEN,shutR=OPEN;vec3 lookL=vec3(0,0,1),lookR=vec3(0,0,1);float dark=0.; // where the eyes look; 1: too deep in the house to be seen
vec3 clawL=vec3(-.72,-.05,.34),clawR=vec3(.62,-.10,.36);  // the wrists
vec2 turnL=vec2(.12,0),turnR=vec2(-.35,0);float openL=.30,openR=.30,flat_=0.; // where claws point: sideways, forward. How far open. flat_: they lie on their side
float run=0.;                                  // the stripes climb the house, 1 is one stripe
const float A=.44,B=1.24,C=.50,K=1.80,RL=.225,RR=.19;
vec3 hp,gl,gr,eL,eR;float hu,grip,deep;             // for the colours
// ---- the house: a tube that winds round an axis and grows, K times with every turn. Top at 0, y goes down to the mouth
vec3 house(vec3 p){p.y+=low;p-=vec3(.05,.10,0);p.xy=rot(roll.x)*p.xy;p.yz=rot(roll.y)*p.yz;p.xz=rot(roll.z)*p.xz;p+=vec3(.05,.10,0);
  vec3 q=p-vec3(.60,1.60,-.36);q.xy=rot(-.52)*q.xy;q.yz=rot(-.22)*q.yz;q.y=-q.y;return q;}
float shell(vec3 q){
  float r=length(q.xz),u=fract(atan(-q.z,-q.x)/TAU),lk=log(K),m=-log(max(q.y*.80+r*.18,.01)/B)/lk-u,d=1e3,f=clamp(floor(m),0.,6.);
  for(float i=0.;i<2.;i++){float t=u+min(f+i,6.),s=exp(-lk*t),e=length(vec2(r-A*s,q.y-B*s))-C*s;if(e<d)hu=t;d=melt(d,e,.05*s);}
  return d;}
float lids(vec3 v,float R,vec2 s){float a=-s.x,c=s.y,ball=length(v)-R*1.12;
  return min(max(ball,-dot(v,vec3(0,cos(a),sin(a)))),max(ball,dot(v,vec3(0,cos(c),-sin(c)))))-.008;}
// two fingers that bend towards one another
float claw(vec3 p,float o,float S){p/=S;
  float d=sdEgg(p-vec3(.0,.15,0),vec3(.20,.22,.165));
  vec3 q=p-vec3(-.06,.22,0);q.xy=rot(-(o-.30)*.5)*q.xy;
  d=melt(d,melt(sdLimb(q,vec3(0),vec3(-.095,.19,0),.13,.10),sdLimb(q,vec3(-.095,.19,0),vec3(.03,.40,.01),.10,.028),.05),.07);
  q=p-vec3(.10,.24,0);q.xy=rot(o-.35)*q.xy;float e=melt(sdLimb(q,vec3(0),vec3(.075,.15,0),.10,.078),sdLimb(q,vec3(.075,.15,0),vec3(-.02,.32,.01),.078,.026),.04);
  grip=p.y;return melt(d,e,.03)*S;}
vec2 map(vec3 p){
  p-=off;p/=big;p.xz=rot(turn)*p.xz;p.xy=rot(lean)*p.xy;p.y/=squash;p.xz*=sqrt(squash);
  vec3 q=house(p);float s=shell(q);vec3 m0=vec3(-A,B,0.),m1=vec3(-A*1.05,B,.34);
  s=max(melt(s,sdLimb(q,m0-vec3(0,0,.1),m1,C*.98,C*1.02),.10),q.z-.52);
  float hole=min(sdLimb(q,m0+vec3(.05,-.02,-.12),m1+vec3(0,0,.2),C*.72,C*.95),sdLine(q,vec3(-.12,B*.90,-.40),m0-vec3(0,.02,0),C*.56));
  s=carve(s,hole,.06);hp=q;deep=hole<.05?smoothstep(.42,-.20,q.z):0.;vec2 r=vec2(s,hole<.05?2.:1.);if(dark>.93){r.x*=.85*min(1.,squash)*big;return r;}
  // the crab
  vec3 c=p-body;float d=sdEgg(c,vec3(.41,.30,.33)*bs);
  vec3 L=eyeL*bs,R=eyeR*bs;
  d=melt(d,sdLimb(c,vec3(-.13,.08,.05)*bs,L-vec3(0,.08,.03),.15*bs,.12*bs),.12);d=melt(d,sdLimb(c,vec3(.13,.08,.03)*bs,R-vec3(0,.08,.03),.14*bs,.10*bs),.12);
  eL=(c-L)/bs;eR=(c-R)/bs;
  d=melt(d,min(lids(eL,RL,shutL),lids(eR,RR,shutR))*bs,.02);
  vec3 sl=vec3(-.30,-.10,.10)*bs,sr=vec3(.29,-.12,.12)*bs,el=mix(sl,clawL,.55)+vec3(-.02,-.10,.04)*bs,er=mix(sr,clawR,.5)+vec3(.0,-.09,.05)*bs;
  d=melt(d,min(sdLimb(c,sl,el,.12*bs,.10*bs),sdLimb(c,sr,er,.10*bs,.085*bs)),.06);d=melt(d,min(sdLimb(c,el,clawL,.10*bs,.11*bs),sdLimb(c,er,clawR,.085*bs,.08*bs)),.03);
  gl=c-clawL;gl.xy=rot(-turnL.x)*gl.xy;gl.yz=rot(turnL.y)*gl.yz;gl.xz=rot(1.45*flat_)*gl.xz;gr=c-clawR;gr.xy=rot(-turnR.x)*gr.xy;gr.yz=rot(turnR.y)*gr.yz;gr.xz=rot(1.45*flat_)*gr.xz;gr.x=-gr.x;
  float gL=claw(gl,openL,bigClaw*bs),pL=grip,gR=claw(gr,openR,.82*bs),pR=grip;grip=gL<gR?pL:pR;if(min(gL,gR)>d+.02)grip=0.;
  d=melt(d,min(gL,gR),.04);
  for(float i=0.;i<2.;i++)for(float j=-1.;j<2.;j+=2.){vec3 a=vec3(j*.24,-.12,.06-.12*i)*bs,f=vec3(j*(.40+.32*i)-.28,.05+feet,.86-.34*i);f.xz=rot(turn)*f.xz;f.xy=rot(lean)*f.xy;f-=body;vec3 e=mix(a,f,.55)+vec3(j*.10,.10,0.);f=mix(a,f,legs);e=mix(a,e,legs);
    d=melt(d,min(sdLimb(c,a,e,.095*bs,.085*bs),sdLimb(c,e,f,.085*bs,.045*bs)),.03);}
  r=near(r,vec2(d,3.));r=near(r,vec2((length(eL)-RL)*bs,4.));r=near(r,vec2((length(eR)-RR)*bs,5.));
  r.x*=.85*min(1.,squash)*big;return r;}
Stuff eye(vec3 v,vec3 l,vec2 s){v=normalize(v);l=normalize(l);float a=acos(clamp(dot(v,l),-1.,1.));vec3 up=normalize(l+vec3(-.27,.32,0));
  vec3 c=mix(col[3],col[5],smoothstep(.62,.67,a));c=mix(vec3(1),c,smoothstep(.14,.19,acos(clamp(dot(v,up),-1.,1.))));return gloss(c);}
// the line of a shut eye, on the lid: hangs down in sleep, arches in joy
float lash(vec3 v,vec2 s){float shut=smoothstep(.45,.05,s.x-s.y),m=.5*(s.x+s.y);v=normalize(v);if(shut<=0.||v.z<0.)return 0.;float x=v.x/.72,k=smoothstep(-.3,.4,m);
  float y=m+mix(.26,-.46,k)*x*x+mix(-.05,.12,k);return shut*smoothstep(.115,.085,length(vec2(max(abs(x)-1.,0.)*.72,asin(clamp(v.y,-1.,1.))-y)));}
Stuff stuff(float id,vec3 p){Stuff m;
  if(id<1.5){float w=fract(hu*floor(stripes)+run),st=smoothstep(.0,.06,w)*smoothstep(.56,.50,w);m=satin(mix(col[0],col[1],st));m.rough=.55;m.shine=.2;return m;}
  if(id<2.5)return satin(mix(col[4],col[3],smoothstep(.25,-.35,hp.z)));
  if(id<3.5){float w=max(length(eL)<RL*1.3?lash(eL,shutL):0.,length(eR)<RR*1.3?lash(eR,shutR):0.);m=clay(mix(mix(col[2],col[1],.9*smoothstep(.40,.58,grip)),col[3],w));m.shine=.6;m.rough=.5;}
  else if(id<4.5)m=eye(eL,lookL,shutL);else m=eye(eR,lookR,shutR);
  deep=max(deep,dark);m.color*=1.-.985*deep;m.soft*=1.-deep;m.rim*=1.-deep;if(id<3.5)m.shine*=1.-deep;else m.shine*=1.-dark;return m;}

// ---- movement
#define PI_ 3.14159265
float hold(float a,float b,float c,float d){return ease(part(a,b))-ease(part(c,d));}   // comes, stays, goes
float swing(float a,float b,float n){float t=part(a,b);return sin(t*TAU*n)*exp(-3.2*t)*(1.-t)*step(.0001,t);} // shaken, then still
void gaze(vec2 l,vec2 r){lookL=normalize(vec3(l,1));lookR=normalize(vec3(r,1));}
void eyes(vec3 v){eyeL+=v;eyeR+=v;}
void lid(vec2 v){shutL=mix(shutL,SHUT,v.x);shutR=mix(shutR,SHUT,v.y);}
void smile(float k){shutL=mix(shutL,GLAD,k);shutR=mix(shutR,GLAD,k);}
// asleep on its big claw, the house on the floor
void nest(float k){flat_=k;low=mix(low,.27,k);body=mix(body,vec3(-.33,.42,.34),k);bs=mix(bs,.86,k);legs=mix(legs,.0,k);
  eyeL=mix(eyeL,vec3(-.215,.27,.24),k);eyeR=mix(eyeR,vec3(.20,.31,.20),k);
  clawL=mix(clawL,vec3(-.42,-.27,.52),k);turnL=mix(turnL,vec2(1.50,.0),k);openL=mix(openL,.05,k);clawR=mix(clawR,vec3(.42,-.30,.36),k);turnR=mix(turnR,vec2(1.55,.2),k);openR=mix(openR,.05,k);}
// nobody at home
void gone(float k){low=mix(low,.27,k);body=mix(body,vec3(-.40,.50,-.30),k);bs=mix(bs,.55,k);legs=mix(legs,0.,k);eyeL=mix(eyeL,vec3(-.24,.30,.16),k);eyeR=mix(eyeR,vec3(.24,.32,.14),k);
  clawL=mix(clawL,vec3(-.22,-.34,.12),k);clawR=mix(clawR,vec3(.20,-.32,.12),k);openL=mix(openL,.05,k);openR=mix(openR,.05,k);}
// the shadow on the floor in fine steps: large soft ones show stripes otherwise
vec4 ground(vec2 p,Cam c,float k){vec3 d=ray(p,c);if(d.y>-.001)return vec4(0);vec3 o=c.eye-d*c.eye.y/d.y,l=normalize(sun);float s=1.,t=.02,w=1e9,near_=0.;if(length(o.xz-vec2(.2,-.3))>2.6)return vec4(0);
  for(int i=0;i<90;i++){float h=map(o+l*t).x,y=h*h/(2.*w),e=sqrt(max(h*h-y*y,0.));s=min(s,.5+.5*e/(sunSize*max(.02,t-y))*(h>0.?1.:-1.));w=h;if(s<.002||t>3.2)break;t+=clamp(h*.45,.02,.12);}
  s=sat(s);s=1.-s*s*(3.-2.*s);for(int i=1;i<7;i++){float a=.07*float(i);near_+=max(0.,a-map(o+vec3(0,a,0)).x)/a/6.;}
  return vec4(floorLight*.05,sat(k*(.62*s+.55*near_*(1.-.5*s))*smoothstep(2.6,1.5,length(o.xz-vec2(.2,-.3)))));}
vec4 scene(vec2 p){
  sun=vec3(-.42,1.15,.62);sunSize=.24;float shade_=.5;hull=vec4(0.,1.0,0.,1.75);
  float br=sway(PI_,0.),lag=sway(PI_,-.9),lag2=sway(PI_,-1.6);
  float calm=1.;if(clip==CLIP_doze)calm=1.-ease(part(2.,3.2));if(clip==CLIP_sleep)calm=0.;if(clip==CLIP_wake)calm=ease(part(1.2,2.4));if(clip==CLIP_hello)calm=ease(part(2.6,3.6));
  body.y+=.014*br*calm;eyes(vec3(0,.010*lag*calm,0));clawL.y+=.016*lag2*calm;clawR.y+=.014*lag*calm;roll.x+=.010*lag*calm;low-=.006*lag*calm;openL+=.03*lag*calm;
  vec2 g=vec2(-.04,.02);gaze(g,g);

  if(clip==CLIP_hello){
    float fall=easeIn(part(.18,.50)),up=mix(.95,0.,fall);up+=.16*sin(3.14159*part(.50,.76))+.04*sin(3.14159*part(.76,.90));
    big=mix(.0,1.,back(part(0.,.26)));off.y=up;roll.z=-2.6*(1.-easeOut(part(0.,.5)));roll.x+=.16*swing(.5,1.7,3.);roll.y+=.10*swing(.55,1.7,2.5);
    squash=1.-.13*bump(.49,.68)+.06*bump(.05,.5);shade_*=sat(big)*mix(.35,1.,fall);
    float o=back(part(2.30,2.72)),peep=ease(part(1.45,1.75));
    gone(1.-o);bs*=mix(.45,1.,ease(part(1.30,1.75)));dark=1.-ease(part(1.40,1.75));if(o<.5)body.z+=.20*peep*(1.-sat(o*2.));lid(vec2(1.-peep+bump(1.9,2.1)));
    vec2 l=mix(vec2(-.5,.1),vec2(.45,.1),ease(part(1.80,1.98)));l=mix(l,g,ease(part(2.15,2.35)));gaze(l,l);
    low=mix(.27,low,back(part(2.55,2.95)));legs=ease(part(2.32,2.62));squash*=1.+.07*bump(2.35,2.8)-.05*bump(2.7,3.1);
    float w=hold(2.85,3.10,3.55,3.95);clawL+=vec3(-.02,.42,.05)*w;turnL.x+=.25*w*sin((sec-2.95)*11.)*bump(2.9,3.75)+.15*w;openL+=.35*w;smile(hold(2.8,3.0,3.5,3.8));}
  if(clip==CLIP_blink){float b=bump(.42,.64)+bump(.74,.98);lid(vec2(b,b));eyes(vec3(0,-.018*b,0));}
  if(clip==CLIP_look){
    float up=hold(.10,.50,3.1,3.7),u2=hold(.18,.60,3.2,3.8);eyeL.y+=.17*up-.03*bump(0.,.3);eyeR.y+=.17*u2-.03*bump(.05,.35);
    float a=hold(.30,.55,1.75,2.0),b=hold(1.75,2.0,3.05,3.35),a2=hold(.38,.62,1.83,2.08),b2=hold(1.83,2.08,3.1,3.4);
    gaze(g+vec2(-.75,.10)*a+vec2(.80,.22)*b,g+vec2(-.75,.10)*a2+vec2(.80,.22)*b2);float t=hold(.40,.95,1.8,2.4),t2=hold(1.8,2.4,3.1,3.8);
    turn=.20*t-.24*t2;eyes(vec3(-.05*t+.05*t2,0,0));float k=bump(1.72,1.98);lid(vec2(k));lean=-.03*t+.03*t2;clawL.y+=.05*t;clawR.y+=.06*t2;}
  if(clip==CLIP_polish){
    float r=hold(.45,.95,2.75,3.3),s=r*sin((sec-1.05)*TAU*2.2)*bump(.9,2.8);gaze(g+vec2(.85,.45)*hold(.15,.45,2.85,3.15),g+vec2(.85,.45)*hold(.2,.5,2.85,3.15));
    turn=-.16*hold(.3,.9,2.8,3.5);clawR+=vec3(.12,.44,-.02)*r+vec3(.08,.07,0)*s;turnR+=vec2(-.10,.0)*r;openR-=.22*r;roll.x+=-.02*s;roll.y+=.02*r;eyes(vec3(.05,.03,0)*r);
    smile(hold(1.05,1.3,3.1,3.4));body.y+=.03*bump(2.7,3.5);}
  if(clip==CLIP_click){
    float r=hold(.05,.35,1.45,1.95);clawL+=vec3(.0,.20,.04)*r;clawR+=vec3(.0,.24,.04)*r;openL=mix(openL,.75,r);openR=mix(openR,.75,r);
    float c1=bump(.44,.66),c2=bump(.74,.96),c3=bump(.94,1.14),c4=bump(1.10,1.34);openL-=.72*(c1+c3)*r;openR-=.72*(c2+c4)*r;clawL.y+=.05*(c1+c3);clawR.y+=.05*(c2+c4);
    lean=.035*(c1+c3)-.035*(c2+c4);body.y-=.02*(c1+c2+c3+c4);roll.x+=.03*(c2+c4-c1-c3);gaze(g+vec2(-.45,-.05)*(hold(.3,.42,.68,.78)+hold(.9,.98,1.06,1.12)),g+vec2(-.45,-.05)*(hold(.3,.42,.68,.78)+hold(.9,.98,1.06,1.12)));;}
  if(clip==CLIP_joy){hull.w=2.2;
    float j1=part(.20,.62),j2=part(.80,1.08),h=1.9*j1*(1.-j1)*2.+.5*j2*(1.-j2)*2.;off.y=.55*h;feet=.10*sat(h*2.);
    squash=1.-.20*bump(.02,.30)+.10*bump(.22,.5)-.17*bump(.58,.84)+.0-.07*bump(1.05,1.30);
    float r=hold(.16,.36,1.2,1.75),c=bump(.32,.50)+bump(.58,.74)+bump(.84,1.02);clawL+=vec3(-.02,.52,.02)*r;clawR+=vec3(.04,.56,.02)*r;turnL.x+=.20*r;turnR.x-=.10*r;openL=mix(openL,.8,r)-.78*c*r;openR=mix(openR,.8,r)-.78*c*r;
    smile(hold(.10,.28,1.35,1.8));eyes(vec3(0,.07*bump(.2,.62)-.05*bump(.58,.9),0));roll.x+=.13*swing(.6,2.,2.6);roll.y+=.06*bump(.2,.6);lean=.05*swing(.2,1.6,2.);}
  float mull=clip==CLIP_think?1.:clip==CLIP_ponder?ease(part(.10,1.1)):clip==CLIP_aha?1.-ease(part(.10,.42)):0.;
  if(mull>0.){
    float t=clip==CLIP_ponder?sec-2.:sec,a=t*TAU*.5;vec2 l=vec2(-.10+.42*sin(a),.62+.14*cos(2.*a));gaze(mix(g,l,mull),mix(g,l+vec2(.05,0),mull));
    turn=mix(0.,.05,mull);lean=mix(0.,-.05-.015*sin(a),mull);eyes(vec3(0,.05,-.03)*mull);
    float tap=pow(.5+.5*sin(a*4.),6.);clawL+=vec3(.20,.22,.10)*mull;turnL+=vec2(-.45,0)*mull;openL-=(.10+.0*tap)*mull;
    clawR.y+=.03*mull;openR+=(.25-.42*tap)*mull;}
  if(clip==CLIP_think)run=4.*at;
  if(clip==CLIP_ponder)run=4.*(at*at*at-.5*at*at*at*at);
  if(clip==CLIP_aha){float x=1.-at;run=2.-4.*(x*x*x-.5*x*x*x*x);
    float w=hold(.26,.44,1.05,1.6);eyes(vec3(0,.16,0)*w*(1.+.0)-vec3(0,.06,0)*bump(.08,.36));clawL+=vec3(-.03,.56,.02)*w;turnL.x+=.05*w;openL=mix(openL,.8,hold(.2,.34,.42,.48)+.0);squash=1.-.08*bump(.05,.36)+.07*bump(.3,.7);body.y+=.04*w;smile(hold(.75,.95,1.4,1.7));roll.x+=.06*swing(.4,1.7,2.);}
  float z=clip==CLIP_sleep?1.:0.;
  if(clip==CLIP_doze){
    float d1=ease(part(.25,1.05)),up=ease(part(1.18,1.32)),d2=ease(part(1.65,2.5)),s=d1*(1.-up)+d2;lid(vec2(s*.93+.07*d2,sat(s)));eyes(vec3(0,-.11,.03)*(s*(1.-ease(part(2.5,3.)))));body.y-=.03*s;lean=.03*s*(1.-ease(part(2.5,3.2)));clawL.y-=.03*s;gaze(g+vec2(0,-.3)*s,g+vec2(0,-.3)*s);eyes(vec3(0,.06,0)*bump(1.15,1.6));
    nest(ease(part(2.35,3.35)));squash=1.-.05*bump(3.2,3.6);roll.x+=.05*swing(3.25,4.,1.5);}
  if(clip==CLIP_sleep){nest(1.);lid(vec2(1));float b=.5-.5*cos(at*TAU),b2=.5-.5*cos(at*TAU*1.-.0);body.y+=.030*b;body.z+=.02*b;bs+=.022*b;eyes(vec3(0,.012*b2,0));roll.x-=.022*b;roll.y+=.018*b;clawL.y+=.012*b;}
  if(clip==CLIP_wake){
    nest(1.-back(part(1.25,1.85)));float l=1.-ease(part(.95,1.15)),r=1.-ease(part(.25,.50));l=sat(l+bump(1.32,1.54));r=sat(r+bump(.62,.80)+bump(1.32,1.54));lid(vec2(l,r));
    vec2 v=mix(vec2(-.6,.1),vec2(.6,.15),ease(part(.80,.95)));v=mix(v,g,ease(part(1.1,1.3)));gaze(v,v);eyeR.y+=.07*hold(.3,.6,1.0,1.2);
    float w=hold(1.5,1.9,2.15,2.7);clawL+=vec3(-.10,.46,0)*w;clawR+=vec3(.12,.48,0)*w;turnL.x+=.45*w;turnR.x-=.35*w;openL+=.4*w;openR+=.4*w;squash=1.+.07*w-.05*bump(2.2,2.7);smile(hold(1.62,1.82,2.2,2.5));roll.y+=.05*w;legs=sat(legs);}
  if(big<.02)return vec4(0);Cam c=camera(vec3(0.,2.1,8.),vec3(0.02,.94,0.),5.15);
  vec4 s=solid(p,c);if(s.a<.999)s=over(s,ground(p,c,shade_));
  if(clip==CLIP_polish){float k=bump(2.85,3.5);vec2 q=rot(.35*part(2.85,3.5))*(p-vec2(150.,104.)),a=abs(q);float r=15.*k+.01;s=over(vec4(1,1,1,k>.02?sat(edge(sqrt(a.x/r)+sqrt(a.y/r)>1.?.5:-.5)+.5*k*exp(-length(q)/4.)):0.),s);} // so clean that it glints
  return s;}
