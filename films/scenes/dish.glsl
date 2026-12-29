// A marble in a dish of rings. It rolls round for as long as the app works; then it is in, or it is out.
// colors: marble, outer ring, inner ring, the rings when it is done, stripe of the marble, dark of the hole. params: rise, how high the rings stand up when it is done
#define PI_ 3.14159265
const float BALL=.30,WAY=.80;                       // radius of the marble, and of its way round
float H[4]=float[4](.10,.20,.32,.50),G[4]=float[4](0.,0.,0.,0.); // how high each ring stands, from the middle out; how green it is
vec2 L[4]=vec2[4](vec2(0),vec2(0),vec2(0),vec2(0)); // how it leans
float plate=.03;vec3 ball=vec3(0,1,0),axis=vec3(0,1,0);  // floor of the hole; the marble and what its stripe turns round
float ringOf(float i,float h,vec2 q){float m=.465+.24*i;return sdBox(vec2(q.x-m,q.y-h*.5),vec2(.112,max(h*.5,.05)),.05);}
vec2 map(vec3 p){
  float r=length(p.xz);vec2 a=vec2(1e3,0.);
  for(int i=0;i<4;i++)a=near(a,vec2(ringOf(float(i),H[i]+dot(L[i],p.xz),vec2(r,p.y)),float(i)+1.));
  a=near(a,vec2(sdBox(vec2(r,p.y-plate*.5),vec2(.335,max(plate*.5,.02)),.02),6.));
  a=near(a,vec2(sdBox(vec2(r,p.y-.03),vec2(1.24,.03),.02),6.)); // nothing shines through between the rings
  a=near(a,vec2(sdBall(p-ball,BALL),7.));a.x*=.9;return a;}
Stuff stuff(float id,vec3 p){
  if(id<5.5){int i=int(id+.5)-1;float k=float(i)/3.;vec3 c=blend(blend(col[2],col[1],k),blend(col[3],vec3(1),.48*k),G[i]);Stuff m=satin(c);m.rough=.45;m.shine=.6;m.soft=.55;return m;}
  if(id<6.5){Stuff m=clay(blend(col[5],col[3],G[0]*.7));m.shine=.1;return m;}
  float y=abs(dot(normalize(p-ball),axis));Stuff m=gloss(mix(col[0],col[4],smoothstep(.215,.19,y)));m.rough=.18;return m;}
// ---- movement
float seat(float r){return .30+.10+.22*smoothstep(.36,WAY,r);}   // how high the marble lies on the rings
vec3 way(float a,float r){return vec3(cos(a)*r,0.,-sin(a)*r);}
vec3 about(vec3 v,vec3 k,float a){return v*cos(a)+cross(k,v)*sin(a)+k*dot(k,v)*(1.-cos(a));}
void roll(float a,float r){ball=way(a,r)+vec3(0,seat(r),0);axis=normalize(cos(2.5*a)*way(a+PI_*.5,1.)+sin(2.5*a)*vec3(0,1,0));} // half a turn is the same stripe
void bend(float k){for(int i=0;i<4;i++){float a=-.42*float(3-i);vec2 v=normalize(ball.xz+1e-4);v=rot(a)*v;L[i]=-k*v*(.045+.02*float(3-i));}ball.y+=dot(L[2],ball.xz)*.8;} // the rings give way under the marble, the inner ones later
float hermite(float a,float b,float va,float vb,float u){float v=u*u,w=v*u;return a*(2.*w-3.*v+1.)+b*(3.*v-2.*w)+va*(w-2.*v+u)+vb*(w-v);}
float hop(float a,float b,float h){float t=part(a,b);return 4.*h*t*(1.-t);}
const float HOME=-PI_*.80;
const float FLAT[4]=float[4](.08,.12,.17,.24);
vec3 lying(){return way(-1.02,1.62)+vec3(0,BALL,0);}               // where the marble lies when it is out
void finished(float k0,float k1,float k2,float k3){float k[4]=float[4](k0,k1,k2,k3),up[4]=float[4](.92,.68,.45,.24),lo[4]=float[4](.10,.20,.32,.50);for(int i=0;i<4;i++){H[i]=mix(lo[i],up[i]*mix(1.,rise,float(3-i)/3.),k[i]);G[i]=sat(k[i]);}}
float TOP(){return H[0]-.13;}
vec4 ground(vec2 p,Cam c,float k){vec3 d=ray(p,c),o=c.eye-d*c.eye.y/d.y,l=normalize(sun);float s=1.,t=.02,w=1e9,n=0.,far=length(o.xz);if(far>2.7)return vec4(0);
  for(int i=0;i<60;i++){float h=map(o+l*t).x,y=h*h/(2.*w),e=sqrt(max(h*h-y*y,0.));s=min(s,.5+.5*e/(sunSize*max(.02,t-y))*(h>0.?1.:-1.));w=h;if(s<.002||t>2.4)break;t+=clamp(h*.5,.02,.12);}
  s=sat(s);s=1.-s*s*(3.-2.*s);for(int i=1;i<6;i++){float a=.07*float(i);n+=max(0.,a-map(o+vec3(0,a,0)).x)/a/5.;}
  return vec4(floorLight*.05,sat(k*(.6*s+.5*n*(1.-.5*s))*smoothstep(2.7,1.7,far)));}
// the stripe comes to lie where it should, after one more turn. No jump at either end
void settle(vec3 from,vec3 to,float z){vec3 k=normalize(cross(from,vec3(.31,.2,-.93)));axis=about(normalize(mix(from,to*(dot(from,to)<0.?-1.:1.),z)),k,TAU*z);}
const vec3 IN_=vec3(.48,.66,-.578),OUT_=vec3(-.62,.55,-.56);
void rest(){roll(HOME,WAY);bend(.55);}
vec4 scene(vec2 p){
  sun=vec3(-.45,1.15,.35);sunSize=.22;hull=vec4(0.,.45,0.,2.1);vec3 A0;
  if(clip==CLIP_fidget){roll(HOME+.26*sin(sec*TAU/.6)*bump(-.1,1.2)*ease(sec/.2),WAY);bend(.55);}
  if(clip==CLIP_go){roll(hermite(HOME,0.,-1.6,TAU,at),WAY);bend(mix(.55,1.,ease(at)));}
  if(clip==CLIP_round){roll(at*TAU,WAY);bend(1.);}
  if(clip==CLIP_near){float s=sin(at*PI_);s*=s;roll(at*TAU-.5*s*sin(at*TAU),WAY-.37*s*s);bend(1.);} // nearly in
  if(clip==CLIP_done){
    const float HIT=.90,T0=.60;float t=min(sec,HIT),u=t/HIT;vec3 b;
    float v=min(t,T0);roll(TAU*(v/1.2+.55*pow(v/HIT,3.)),WAY);A0=axis;
    roll(TAU*(t/1.2+.55*u*u*u),WAY*(1.-smoothstep(.12,1.,u)));bend(1.-ease(part(.45,HIT)));if(sec>T0)settle(A0,normalize(IN_),ease(part(T0,1.75)));
    ball.y=mix(ball.y,plate+BALL,easeIn(part(.66,HIT)));
    finished(spring(part(.98,2.4),2.2),spring(part(1.05,2.4),2.1),spring(part(1.12,2.4),2.),spring(part(1.19,2.4),1.9));H[0]-=.05*bump(HIT-.02,1.06);
    if(sec>HIT){plate=max(.03,TOP());ball=vec3(0,plate+BALL+hop(1.17,1.58,.42)+hop(1.58,1.78,.07),0);}}
  if(clip==CLIP_fail){
    const float T0=.85,LAND=1.32;float a=hermite(0.,TAU-1.02,TAU/1.2*1.3,.6,part(0.,1.3)),r=mix(WAY,.37,ease(part(.05,.62)));r=mix(r,1.74,part(.80,LAND)*part(.80,LAND)*(1.6-.6*part(.80,LAND)));r-=.12*ease(part(LAND+.1,2.05));
    if(sec>T0){roll(hermite(0.,TAU-1.02,TAU/1.2*1.3,.6,T0/1.3),WAY);A0=axis;}
    roll(a,r);bend((1.-ease(part(.9,1.25))));vec3 b=ball;if(sec>T0)settle(A0,normalize(OUT_),ease(part(T0,2.05)));
    ball.y=mix(b.y,BALL,easeIn(part(.86,LAND)))+hop(.80,LAND,.52)+hop(LAND,1.58,.13)+hop(1.58,1.72,.03);
    for(int i=0;i<4;i++)H[i]=mix(H[i],FLAT[i],spring(part(1.32+.08*float(3-i),2.4),1.6));} // the rings sigh
  if(clip==CLIP_back){
    rest();vec3 b=ball,x=axis;float z=ease(part(.12,.72));
    for(int i=0;i<4;i++)H[i]=mix(FLAT[i],H[i],spring(part(.02+.05*float(i),1.2),1.4));
    ball=mix(lying(),b,vec3(z,ease(part(.12,.6)),z));ball.y+=hop(.12,.72,.66)+hop(.72,.92,.07);settle(normalize(OUT_),x,z);float k=.55*ease(part(.62,.9));for(int i=0;i<4;i++){vec2 v=rot(-.42*float(3-i))*normalize(way(HOME,1.).xz);L[i]=-k*v*(.045+.02*float(3-i));}}
  if(clip==CLIP_reset){
    rest();vec3 b=ball,x=axis;float z=ease(part(.20,.78));for(int i=0;i<4;i++)L[i]*=ease(part(.65,.95));
    finished(1.-back(part(.30,.80)),1.-back(part(.38,.90)),1.-back(part(.46,1.)),1.-back(part(.54,1.1)));H[0]+=-.10*bump(.0,.30)+.06*bump(.18,.42);plate=max(.03,TOP());
    vec3 f=vec3(0,.92*1.-.13-.10*bump(0.,.30)+BALL,0);ball=mix(f,b,vec3(z,easeIn(part(.24,.78)),z));ball.y+=hop(.20,.78,.40)+hop(.78,.98,.07);settle(normalize(IN_),x,z);}
  Cam c=camera(vec3(0.,6.0,5.6),vec3(.06,.30,.16),4.75);
  vec4 s=solid(p,c);return s.a>.999?s:over(s,ground(p,c,.5));}
