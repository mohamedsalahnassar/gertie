// Solid shapes with soft light, for scenes that have a function  vec2 map(vec3 p): the distance to the nearest surface, and a number for what it is made of,
// and one  Stuff stuff(float id, vec3 p). y is up, the floor is where you put it, the light comes from the upper left.
struct Stuff{vec3 color;float rough,shine,soft,rim,metal,clear;vec3 lamp;}; // color and lamp: linear
struct Cam{vec3 eye;mat3 turn;float zoom;};
vec2 map(vec3 p); Stuff stuff(float id,vec3 p);

// set any of these at the top of scene()
vec3 sun=vec3(-.5,.85,.6);            // where the light comes from
float sunSize=.16;                    // 0.02 hard shadows, 0.3 very soft
vec3 sunLight=vec3(1.02,.96,.88),skyLight=vec3(.30,.34,.42),floorLight=vec3(.24,.19,.16); // linear
float reach=30.;                      // how far to look
float shadowEdge=.07;                 // contact() fades out before the picture ends, over this part of it. 0: not at all, for a floor that fills the picture
vec4 hull=vec4(0);                    // middle and size of a ball around everything. Not needed, but twice as fast

// ---- materials, from the colours of the recipe
Stuff clay(vec3 c){return Stuff(lin(c),.8,.35,.7,.45,0.,0.,vec3(0));}       // soft, warm in the shadows
Stuff satin(vec3 c){return Stuff(lin(c),.38,1.,.35,.35,0.,0.,vec3(0));}     // painted wood, soft plastic
Stuff gloss(vec3 c){return Stuff(lin(c),.12,1.,.25,.3,0.,0.,vec3(0));}      // lacquer, toys
Stuff metal(vec3 c){return Stuff(lin(c),.22,1.,0.,.2,1.,0.,vec3(0));}
Stuff glass(vec3 c){return Stuff(lin(c),.05,1.,0.,.6,0.,.85,vec3(0));}      // tinted; the app shows through a little
Stuff lamp(vec3 c,float k){return Stuff(lin(c),.6,.3,.5,0.,0.,0.,lin(c)*k);}// gives light by itself
Stuff mixed(Stuff a,Stuff b,float t){return Stuff(mix(a.color,b.color,t),mix(a.rough,b.rough,t),mix(a.shine,b.shine,t),mix(a.soft,b.soft,t),mix(a.rim,b.rim,t),mix(a.metal,b.metal,t),mix(a.clear,b.clear,t),mix(a.lamp,b.lamp,t));}

// ---- shapes: distance to the surface
float sdBall(vec3 p,float r){return length(p)-r;}
float sdEgg(vec3 p,vec3 r){float k=length(p/r),m=length(p/(r*r));return m<1e-4?-min(r.x,min(r.y,r.z)):k*(k-1.)/m;}
float sdBox(vec3 p,vec3 b,float r){vec3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
float sdLine(vec3 p,vec3 a,vec3 b,float r){vec3 q=p-a,d=b-a;return length(q-d*sat(dot(q,d)/dot(d,d)))-r;}
float sdLimb(vec3 p,vec3 a,vec3 b,float r,float s){vec3 q=p-a,d=b-a;float h=sat(dot(q,d)/dot(d,d));return length(q-d*h)-mix(r,s,h);} // a line with two thicknesses
float sdRing(vec3 p,float R,float r){return length(vec2(length(p.xz)-R,p.y))-r;}                    // lies flat
float sdDrum(vec3 p,float h,float R,float r){vec2 q=vec2(length(p.xz)-R,abs(p.y)-h)+r;return min(max(q.x,q.y),0.)+length(max(q,0.))-r;} // stands; h: half its height
float sdArc(vec3 p,vec2 sc,float R,float r){p.x=abs(p.x);float k=sc.y*p.x>sc.x*p.y?dot(p.xy,sc):length(p.xy);return sqrt(max(0.,dot(p,p)+R*R-2.*R*k))-r;} // sc: sin and cos of half the opening. A smile, a handle
vec2 near(vec2 a,vec2 b){return a.x<b.x?a:b;}                                                       // two things, the nearer one with its stuff
vec2 melt(vec2 a,vec2 b,float k){float h=sat(.5+.5*(b.x-a.x)/k);return vec2(melt(a.x,b.x,k),mix(b.y,a.y,h));} // flowing into one; the number goes from one to the other, for mixed()

Cam camera(vec3 eye,vec3 look,float zoom){vec3 f=normalize(look-eye),r=normalize(cross(f,vec3(0,1,0)));return Cam(eye,mat3(r,cross(r,f),f),zoom);} // zoom 1 wide, 3 like a portrait
vec3 ray(vec2 p,Cam c){vec2 q=(p-size*.5)*vec2(2,-2)/size.y;return normalize(c.turn*vec3(q,c.zoom));}

vec3 normalAt(vec3 p,float e){vec2 k=vec2(1,-1);return normalize(k.xyy*map(p+k.xyy*e).x+k.yyx*map(p+k.yyx*e).x+k.yxy*map(p+k.yxy*e).x+k.xxx*map(p+k.xxx*e).x);}
// how much of the sun is seen from p. A cone as wide as the sun: long steps where nothing is in it, short ones where something is, and between them the narrowest place is worked out, or soft shadows show the steps as stripes
float shadowAt(vec3 p,vec3 l,float far){float s=1.,t=.02,S=max(sunSize,.01),a=9.,b=9.,ta=0.,tb=0.;for(int i=0;i<48;i++){float r=map(p+l*t).x/t;s=min(s,.5+.5*r/S);
  if(b<a&&b<r&&b<S){float u=tb-ta,v=t-tb,m=(min(a,S)-b)*v,n=(min(r,S)-b)*u,q=m*v-n*u;s=min(s,.5+.5*(b-q*q/max(4.*u*v*(u+v)*(m+n),1e-9))/S);}
  if(s<0.||t>far)break;a=b;ta=tb;b=r;tb=t;t+=r>S?max(.012,(r-S)*t/(1.+S))+.03*t:clamp(r*t*.7,.012+.03*t,.012+.08*t);}s=sat(s);return s*s*(3.-2.*s);}
float shadowAt(vec3 p,vec3 l){return shadowAt(p,l,8.);} // with a third number: how far away the light is, for a lamp in the scene
float hollowAt(vec3 p,vec3 n){float o=0.,s=1.;for(int i=0;i<6;i++){float h=.015+.09*float(i);o+=(h-map(p+n*h).x)*s;s*=.78;}return max(.12,1.-1.05*o);} // dark where things are close
float thinAt(vec3 p,vec3 n,vec3 l){float s=0.;for(int i=1;i<5;i++){float d=.07*float(i);s+=max(0.,map(p-n*d*.6+l*d).x+d*.3)/d;}return sat(s*.3);}   // how much light comes through

// the room that shiny things reflect: a sky, a floor, one large window and a strip light. pane_: a bar with soft edges and no crease along its middle, however rough the surface is
float pane_(float x,float b,float w){return smoothstep(w,-w,sqrt(x*x+.16*w*w)-b-.08*w);}
vec3 room(vec3 d,float rough){vec3 l=normalize(sun);float w=.10+.5*rough;vec3 c=mix(floorLight,skyLight*1.6,smoothstep(-.4-rough,.7+rough,d.y));
  vec3 u=normalize(cross(l,vec3(0,1,0))),v=cross(u,l);float win=pane_(dot(d,u),.34,w)*pane_(dot(d,v),.28,w)*smoothstep(0.,.3+.4*rough,dot(d,l));
  float strip=pane_(dot(d,normalize(vec3(.95,.12,.25)))-.92,.05,w)*smoothstep(-.4,.2,d.y);return c+sunLight*(win*2.6+strip*.9)/(1.+3.*rough);}

vec3 shade(vec3 p,vec3 n,vec3 d,Stuff m){
  vec3 l=normalize(sun),v=-d,h=normalize(l+v);float nl=dot(n,l),nv=sat(dot(n,v)),nh=sat(dot(n,h)),w=.45*m.soft,sh=nl>0.?shadowAt(p+n*.01,l):1.,a=hollowAt(p,n);sh=mix(1.,sh,smoothstep(0.,.3,nl));
  vec3 dark=pow(vec3(max(sh,.0001)),mix(vec3(1),vec3(.75,1.05,1.2),m.soft)),day=sunLight*sat((nl+w)/(1.+w))*dark;       // the edge of a shadow is warm on soft things
  vec3 deep=pow(vec3(a),1.-.45*m.color),sky=mix(floorLight,skyLight,.5+.5*n.y)*deep*1.35;                              // light goes back and forth in hollows and takes their colour
  vec3 c=m.color*(1.-m.metal)*(day+sky);
  if(m.soft>0.)c+=m.color*sqrt(m.color+.02)*sunLight*m.soft*thinAt(p,n,l)*(.12+.30*pow(sat(dot(v,-l)*.5+.5),2.))*a;      // light from inside
  float r=max(m.rough*m.rough,.004),q=nh*nh*(r*r-1.)+1.,F0=.04*m.shine,f=pow(1.-nv,5.);vec3 F=mix(vec3(F0),m.color,m.metal);F+=(max(vec3(1.-m.rough),F)-F)*f*m.shine;
  c+=sunLight*F*sat(nl)*sh*min(r*r/(q*q)*.25/max(.1,mix(nv,1.,r)*mix(sat(nl),1.,r)),14.);
  c+=room(reflect(d,n),m.rough)*F*mix(1.,a,.8);
  return c+skyLight*m.rim*pow(1.-nv,3.)*(.65+.35*n.y)*a*(.4+m.color)*2.+m.lamp;}

/** A picture of map(), seen by the camera, with clear parts where nothing is */
vec4 solid(vec2 at_,Cam c){
  vec3 o=c.eye,d=ray(at_,c);float t=0.,end=reach,pix=1./(c.zoom*size.y*px),best=1e9,bt=0.;bool hit=false;
  if(hull.w>0.){vec3 q=o-hull.xyz;float b=dot(q,d),e=b*b-dot(q,q)+hull.w*hull.w;if(e<0.)return vec4(0);e=sqrt(e);t=max(0.,-b-e);end=min(end,-b+e);}
  for(int i=0;i<140;i++){float h=map(o+d*t).x,k=h/(t*pix+1e-5);if(k<best){best=k;bt=t;}if(k<.25){hit=true;break;}t+=h*.92;if(t>end)break;}
  float cover=hit?1.:sat(1.-best);if(cover<=0.)return vec4(0);if(!hit)t=bt;     // a near miss is an edge: part of the pixel
  vec3 p=o+d*t,n=normalAt(p,max(.0008,t*pix));Stuff m=stuff(map(p).y,p);if(dot(n,d)>0.)n=normalize(n-d*dot(n,d)*1.01);vec3 q=shade(p,n,d,m);
  if(m.clear>0.){                                                              // glass: bent on the way in and out, darker where it is thick
    float f=pow(1.-sat(dot(n,-d)),4.);vec3 r=refract(d,n,1./1.35),a=p-n*.02;float s=.02;for(int i=0;i<40;i++){float h=-map(a+r*s).x;if(h<.002)break;s+=max(h,.01);}
    vec3 e=a+r*s,k=-normalAt(e,.002),g=refract(r,k,1.35);if(dot(g,g)<.1)g=reflect(r,k);vec3 through=room(g,.25)*exp(-s*(1.-m.color)*1.6)*mix(vec3(1),m.color,.6);
    vec3 top=room(reflect(d,n),m.rough)*(.05+.75*f);float A=1.-m.clear*(1.-f)*.55;q=mix(q,(through*.8+top+sunLight*pow(sat(dot(reflect(d,n),normalize(sun))),180.)*4.),m.clear);return vec4(film(q),cover*sat(max(A,max(top.r,max(top.g,top.b)))));}
  return vec4(film(q),cover);}

/** The shadow of map() on a floor at height y, as something dark and half clear, so that it falls on whatever the app shows. Also where a thing touches the floor */
vec4 contact(vec2 at_,Cam c,float y,float strength){
  vec3 d=ray(at_,c);float t=(y-c.eye.y)/d.y,fade=shadowEdge>0.?smoothstep(0.,shadowEdge*min(size.x,size.y),min(min(at_.x,at_.y),min(size.x-at_.x,size.y-at_.y))):1.;if(d.y>-.001||t>reach||fade<=0.)return vec4(0);vec3 p=c.eye+d*t;float h=map(p+vec3(0,.01,0)).x;
  // in the soft edge six rays to different parts of the sun, or the places where one shape takes over from another show as streaks
  vec3 q=p+vec3(0,.012,0),l=normalize(sun),u=normalize(cross(l,vec3(.3,.1,1))),v=cross(l,u);float s=shadowAt(q,l),S=sunSize,o=0.;
  if(s>0.&&s<1.){s=0.;sunSize=S*.5;for(int i=0;i<6;i++){float a=TAU*(float(i)+.5)/6.;s+=shadowAt(q,normalize(l+(u*cos(a)+v*sin(a))*S*.55))/6.;}sunSize=S;}s=1.-s;
  for(int i=1;i<6;i++){float k=.08*float(i);o+=max(0.,k-map(p+vec3(0,k,0)).x)/k*.2;}
  return vec4(floorLight*.05,sat(strength*(1.-(1.-.62*s)*(1.-.55*o)*(1.-.35*exp(-max(h,0.)*14.)*smoothstep(0.,.2,o)))*smoothstep(reach,reach*.6,t)*fade));}
/** Both: things standing on a floor nobody sees */
vec4 stage(vec2 p,Cam c,float y,float strength){vec4 s=solid(p,c);return s.a>.999?s:over(s,contact(p,c,y,strength));}
