// A lamp of a ball that bounces in the middle of nested rings, and every ring passes the push on to the next.
// At every full second the ball is down in the middle and the rings are at rest, so any clip can follow any other.
// colors: floor, rings near the middle, rings far out, ball.  params: push (how far the rings move), leap (how high it jumps), glow
#define RINGS 7
const float PITCH=.405;const float DOWN=.16;           // seconds the ball stays on the ground
float tall[RINGS];vec2 lean[RINGS];vec3 ball;float squash,level;bool bare=false;
float R(int i){return float(i)*PITCH;}
float rest(int i){return .10*float(i)+.016*float(i*i);} // together they are a shallow bowl
// what one push does: down, up a little too far, still. v: 0 to 1
float ringing(float v){return v<=0.||v>=1.?0.:-sin(v*TAU*1.5)*exp(-1.9*v)*(1.-v)*(1.-v)*2.;}
// a push at second t0 at the place o. quick: 1 takes a second in all, .5 half of it
void hit(float t0,vec2 o,float force,float quick){
  float t=sec-t0,far=length(o);if(t<0.)return;vec2 d=far>.01?o/far:vec2(0);
  for(int i=0;i<RINGS;i++){float gap=abs(R(i)-far)/PITCH,late=far>.01?max(0.,gap-1.):gap,v=(t-late*.058*quick)/(.60*quick),a=force*push*(.46-.036*gap);
    if(i==0&&far<.01){float s=t/DOWN;tall[0]+=t<DOWN?-.24*force*push*sin(s*3.14159):.24*force*push*.8*ringing(.33+.67*(t-DOWN)/(.55*quick))*step(t,.7);continue;}
    float w=ringing(v)*a;tall[i]+=w*(far>.01?.55:1.);if(R(i)>.01)lean[i]+=d*w*(far>.01?1.25:0.)/R(i)*min(1.,.5+R(i)*.3);}}
int nearest(vec2 o){return int(floor(length(o)/PITCH+.5));}
// the ball from a to b, down at t0 and down again at t1, h high
void fly(float t0,float t1,vec2 a,vec2 b,float h){
  if(sec<t0||sec>=t1)return;float t=(sec-t0-DOWN)/(t1-t0-DOWN);int i=nearest(a),j=nearest(b);
  if(t<0.){float y=rest(i)+tall[i]+dot(lean[i],a);ball=vec3(a.x,y,a.y);squash=.30*sin((sec-t0)/DOWN*3.14159)*sat(h*.8+.2);}
  else{vec2 q=mix(a,b,t);float y=mix(rest(i)+dot(lean[i],a)*0.,rest(j),t)+4.*h*t*(1.-t);ball=vec3(q.x,y,q.y);squash=-.10*sat(h)*pow(abs(2.*t-1.),3.)*smoothstep(0.,.12,t);}}
void act(){
  for(int i=0;i<RINGS;i++){tall[i]=0.;lean[i]=vec2(0);}ball=vec3(0,rest(0),0);squash=0.;level=1.;const vec2 O=vec2(0);float H=1.7*leap;
  if(clip==CLIP_breath){level=.55;float t=sec/len;for(int i=0;i<RINGS;i++){float v=sat((t-.036*float(i))/.77),b=16.*v*v*(1.-v)*(1.-v);tall[i]=.17*push*b*(1.-.05*float(i));}ball.y+=tall[0];level+=.45*bump(.1,len*.85);}
  else if(clip==CLIP_lift){level=mix(.55,1.,ease(part(.1,.8)));
    for(int i=1;i<RINGS;i++){float a=.055*float(RINGS-1-i);tall[i]+=.17*push*bump(a,a+.62);}
    float go=.66;tall[0]=-.30*push*ease(part(.12,.50))*(1.-easeIn(part(.50,go)))+.17*push*ringing(.33+.67*part(go,1.4))*step(go,sec);
    if(sec<go){ball.y+=tall[0];squash=.22*bump(.18,go+.05);}else{float t=(sec-go)/(len-go);ball.y+=4.*H*t*(1.-t);squash=-.10*pow(abs(2.*t-1.),3.)*smoothstep(0.,.12,t);}}
  else if(clip==CLIP_beat){hit(0.,O,1.,1.);fly(0.,1.,O,O,H);}
  else if(clip==CLIP_splash){hit(0.,O,1.75,1.);fly(0.,1.,O,O,H);}
  else if(clip==CLIP_patter){hit(0.,O,.75,.5);hit(.5,O,.75,.5);fly(0.,.5,O,O,H*.36);fly(.5,1.,O,O,H*.36);}
  else if(clip==CLIP_leap){hit(0.,O,1.15,1.);fly(0.,2.,O,O,H*1.6);float e=bump(.75,2.0);for(int i=0;i<RINGS;i++){float a=.05*float(RINGS-1-i);tall[i]+=.10*push*bump(.80+a,1.45+a);}}
  else if(clip==CLIP_right||clip==CLIP_left){float s=clip==CLIP_right?1.:-1.;vec2 P=normalize(vec2(s,-.34))*PITCH*4.;hit(0.,O,.9,1.);hit(1.,P,.50,1.);fly(0.,1.,O,P,H*1.05);fly(1.,2.,P,O,H*1.05);}
  else if(clip==CLIP_whirl){hit(0.,O,.8,1.);fly(0.,2.,O,O,H*1.45);for(int i=1;i<RINGS;i++){float k=.035*float(i),e=bump(.12+k,1.68+k),a=(sec*1.15-.11*float(i))*TAU;lean[i]+=vec2(cos(a),sin(a))*e*.27*push/sqrt(R(i)+.25);}}
  else if(clip==CLIP_settle){level=mix(1.,.55,ease(part(.3,2.3)));hit(0.,O,.8,1.);hit(.74,O,.42,1.);hit(1.22,O,.2,1.);hit(1.52,O,.08,1.);fly(0.,.74,O,O,H*.34);fly(.74,1.22,O,O,H*.10);fly(1.22,1.52,O,O,H*.018);if(sec>=1.52)ball.y+=tall[0];}
  if(clip==CLIP_beat||clip==CLIP_splash||clip==CLIP_leap)level+=.45*smoothstep(0.,.07,sec)*exp(-sec*5.)*(1.-at);
}
const float BR=.34;
vec2 map(vec3 p){
  float r=length(p.xz);vec2 o=vec2(1e3,0.);int c=int(floor(r/PITCH+.5));const float W=.150;
  for(int k=-1;k<2;k++){int i=c+k;if(i<0||i>=RINGS)continue;float y=p.y-rest(i)-tall[i]-dot(lean[i],p.xz),d;
    if(i==0){d=sdBox(vec2(r,y+.70),vec2(.20,.70),.06);d=carve(d,length(vec2(r,y-BR-.05))-BR-.02,.05);}
    else d=sdBox(vec2(r-R(i),y+.90),vec2(W,.90),.146);
    o=near(o,vec2(d*.86,1.+float(i)));}
  o.x=min(o.x,length(vec2(1.5*PITCH-W,max(0.,p.y-rest(RINGS-1)-.7))));                          // the ring after next was not looked at: do not step over it
  if(c>=RINGS+1)o=vec2(length(max(vec2(r-R(RINGS-1)-W-.02,p.y-rest(RINGS-1)-.7),0.))*.9,20.);
  {vec2 q=vec2(R(RINGS-1)+W+.05-r,p.y-rest(RINGS-1)+.34);const float e=.10;q+=e;o=near(o,vec2(min(max(q.x,q.y),0.)+length(max(q,0.))-e,20.));} // the table, with a hole for them
  o=near(o,vec2(p.y+1.3,20.));
  if(!bare){vec3 b=p-ball-vec3(0,BR*(1.-squash)+.004,0);float w=sqrt(1./(1.-squash));o=near(o,vec2(sdEgg(b,BR*vec3(w,1.-squash,w)),30.));}
  return o;}
// shadowAt() looks past the lamp as well; this one stops there
float behind(vec3 p,vec3 l,float d){float s=1.,t=.03;for(int i=0;i<30&&t<d;i++){float h=map(p+l*t).x;s=min(s,.5+2.3*h/t);if(s<0.)break;t+=clamp(h*.7,.02,.35);}s=sat(s);return s*s*(3.-2.*s);}
Stuff stuff(float id,vec3 p){
  Stuff m;if(id>29.){float h=(p.y-ball.y)/(2.*BR);m=clay(blend(blend(col[1],col[2],.35),col[3],smoothstep(-.12,.62,h)));m.lamp=m.color*(.06+.26*level*glow);m.soft=.5;m.rim=.3;return m;}
  if(id>19.){m=clay(col[0]);m.rim=0.;m.shine=.15;}else{float k=(id-1.)/float(RINGS-1);m=satin(blend(col[1],col[2],smoothstep(0.,1.,k)));m.rough=.42;m.shine=.7;m.rim=.25;}
  // the light of the ball, with the shadows it throws outward
  bare=true;vec3 n=normalAt(p,.002),l=ball+vec3(0,BR+.12,0)-p;float d=length(l);l/=d;float lit=sat((dot(n,l)+.15)/1.15)*(id>19.?.55*sat((ball.y-.4)/1.6):mix(.42,1.,behind(p+n*.03,l,d-.1)*smoothstep(-.02,.30,dot(n,l))))/(.35+d*d*.55);bare=false;
  m.lamp+=(m.color+.012)*lin(col[3])*lit*2.5*level*vec3(1.,.80,.56)*glow;return m;}
vec4 scene(vec2 p){
  act();sun=vec3(-.42,1.2,.24);sunSize=.13;sunLight=vec3(.86,.72,.62)*day;skyLight=vec3(.22,.17,.18)*day;floorLight=vec3(.17,.11,.09)*day;
  vec4 s=solid(p,camera(vec3(0.,8.0,7.0),vec3(0.,.80,-.02),3.35));return vec4(s.rgb,1.);}
