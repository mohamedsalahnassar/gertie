// A wall of seven slats. They turn round and a picture is on them; they turn on and the app is behind them.
// 1 unit is 100 points, so the slats fill the screen to the edge. colors: ground, white, orange, ink
// Your own mark: change mark(). It is given points of the screen, and returns the colour there
const float W=3.9/7.;
float turn_[9],at_[9],shut,dark;

vec3 mark(vec2 p){
  vec3 c=col[0];
  // legs, body, tail, neck and head
  float x=p.x-232.,k=abs(x)-34.;float legs=sdBox(vec2(k,p.y-640.),vec2(5.,50.),0.);float foot=min(length(p-vec2(187.,692.)),length(p-vec2(255.,692.)))-23.;legs=min(legs,max(foot,p.y-692.));c=mix(c,col[2],edge(legs));
  vec2 b=p-vec2(220.,486.);float body=max(length(b)-130.,-b.y),tail=max(max(b.x-130.,b.y-1.),(130.-b.x-b.y-78.)*-.7071);tail=max(max(b.x-130.,b.y-1.),dot(b-vec2(130.,-78.),vec2(-.7071,-.7071)));body=min(body,tail);
  float neck=sdBox(p-vec2(119.,390.),vec2(29.,97.),0.),head=length(p-vec2(134.,286.))-44.;
  vec2 v=p-vec2(161.,473.);float fill=max(max(abs(v.x),abs(v.y))-13.5,26.-length(v-vec2(13.,-13.)));                             // round where the neck meets the back
  vec2 q=p-vec2(98.,292.);float beak=max(max(q.x,abs(q.y)-(q.x+58.)*.40),-q.x-58.);c=mix(c,col[2],edge(beak));
  c=mix(c,col[1],edge(min(min(body,neck),min(head,fill))));
  vec2 w=p-vec2(190.,486.);float wing=max(max(length(w)-78.,-w.y),-w.x);c=mix(c,blend(col[1],col[2],.20),edge(wing));
  // the eye, and the lid that comes down over it
  vec2 e=p-vec2(131.,278.);float eye=length(e)-7.5;c=mix(c,col[3],shut>.12?edge(max(eye,-e.y-7.5+15.*(1.-shut))):edge(abs(length(e-vec2(0.,-4.))-8.)-1.3)*step(1.,e.y));
  return c;}

vec2 map(vec3 p){vec2 r=vec2(1e3,0.);for(int i=0;i<9;i++){vec3 q=p-vec3(at_[i],0.,0.);if(abs(q.x)>r.x+.4)continue;q.xz=rot(-turn_[i])*q.xz;r=near(r,vec2(sdBox(q,vec3(W*.5-.0015,7.,.045),.012),float(i)+1.));}return r;}
Stuff paint(vec3 c){return Stuff(lin(c),.42,.42,.15,.10,0.,0.,vec3(0));}
Stuff stuff(float id,vec3 p){int i=int(id+.5)-1;vec3 q=p-vec3(at_[i],0.,0.);q.xz=rot(-turn_[i])*q.xz;
  if(q.z>.035)return paint(mark(vec2((q.x+(float(i)-1.+.5)*W)*100.,422.-p.y*100.)));
  if(q.z<-.035)return paint(col[0]);
  return paint(col[2]);}

vec4 scene(vec2 p){
  shut=clip==CLIP_blink?1.-max(bump(.25,.5),bump(.62,.87)):1.;float still_=clip==CLIP_open?ease(part(1.6,2.6)):clip==CLIP_leave?1.-ease(part(0.,.3)):1.;dark=1.;
  for(int i=0;i<9;i++){float k=float(i)-1.,m=abs(k-3.);at_[i]=(k-3.)*W;float a=.085*sin((clip==CLIP_leave?sec*.5:phase)*TAU-k*.75)*still_;
    if(clip==CLIP_open){float t=sec-.22-k*.105;float z=max(t-.6,0.);a+=.20*bump(.0+k*.105,.5+k*.105)+3.14159*(1.-ease(t/.85))-.34*sin(z*7.)*exp(-z*3.8)*ease(z*4.)*(1.-ease((sec-2.1)/.5));}
    if(clip==CLIP_ripple){float t=sec-.12-k*.11;a+=.62*sin(sat(t/.95)*TAU)*(1.-sat(t/.95))*ease(t*6.);}
    if(clip==CLIP_leave){float t=sec-.05*m;a+=-.20*ease(t/.26)*(1.-ease((t-.24)/.2))+1.5708*back((t-.26)/.55);float o=easeIn((sec-.62-.07*(3.-m))/.85);at_[i]+=(k<3.?-1.:1.)*o*(3.4);if(k==3.)at_[i]=o*(3.4);dark=1.-ease(part(.22,.62));}
    turn_[i]=a;}
  sun=vec3(-.42,.62,.95);sunSize=.10;sunLight=vec3(.86,.83,.78);skyLight=vec3(.30,.33,.36);floorLight=vec3(.20,.21,.18);reach=22.;
  // a little closer than the slats need, or the seams beside the outer two would show at the edge when they sway
  Cam c=camera(vec3(0.,0.,14.),vec3(0.),14./4.22*1.01);vec4 s=solid(p,c);
  if(s.a<.999){vec3 d=ray(p,c);float t=(-.42-c.eye.z)/d.z;vec3 q=c.eye+d*t;float sh=1.-shadowAt(q,normalize(sun));vec3 deep=srgb(lin(col[0])*.05);s=over(s,vec4(deep,max(dark,sh*.30*(clip==CLIP_leave?1.-.6*part(.6,1.4):1.))));}
  if(clip==CLIP_open)s.rgb=mix(col[0],s.rgb,ease(sec*4.)); // the first picture is one flat colour: that of the app's launch screen
  return s;}
