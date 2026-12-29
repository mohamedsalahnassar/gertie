// What every GLSL scene has. Colours are the numbers of sRGB, 0-1, unless a line says "linear"
precision highp float; precision highp int;
in vec2 uv0; uniform float T;  // the clock, in seconds. Every beat ends where it began, so nothing jumps between clips
uniform float Lp;      // how much of T passes in one beat
uniform float phase;   // 0 to 1 once in a beat, below 0 in an opening
uniform float open;    // 0 to 1 over the first clip, 1 in all others
uniform float at;      // 0 to 1 over the clip that is playing
uniform float sec;     // seconds since that clip began
uniform float len;     // and how long it is
uniform int clip;      // which one: if (clip == CLIP_wave)
uniform float step_;   // for a film in steps, such as a day: 1, 2, 3 ...
uniform float frame_;  // the number of the picture
uniform vec2 size;     // of the scene, in points
uniform float px;      // drawn pixels to a point
uniform vec3 col[6];   // "colors" of the recipe
#define TAU 6.28318530718
#define sat(v) clamp(v,0.,1.)
bool toned=false;      // set by film(): the light is already brought into range

// ---- chance and noise
float h1(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
vec2 h2(vec2 p){return vec2(h1(p),h1(p+71.7));}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h1(i),h1(i+vec2(1,0)),f.x),mix(h1(i+vec2(0,1)),h1(i+1.),f.x),f.y);}
vec4 h4(vec4 p){p=fract(p*vec4(.1031,.1030,.0973,.1099));p+=dot(p,p.wzxy+33.33);return fract((p.xxyz+p.yzzw)*p.zywx)*2.-1.;}
// the same for solid things and for things that change. Slopes and not values at the corners, so no squares show
float noise(vec4 p){vec4 i=floor(p),f=fract(p),u=f*f*f*(f*(f*6.-15.)+10.);float s=0.;for(int k=0;k<16;k++){vec4 c=vec4(k&1,k>>1&1,k>>2&1,k>>3&1),w=mix(1.-u,u,c);s+=w.x*w.y*w.z*w.w*dot(h4(i+c),f-c);}return sat(.5+.85*s);}
float noise(vec3 p){vec3 i=floor(p),f=fract(p),u=f*f*f*(f*(f*6.-15.)+10.);float s=0.;for(int k=0;k<8;k++){vec3 c=vec3(k&1,k>>1&1,k>>2&1),w=mix(1.-u,u,c);s+=w.x*w.y*w.z*dot(h4(vec4(i+c,7.)).xyz,f-c);}return sat(.5+.9*s);}
// clouds: several sizes of noise, 0-1 with .5 in the middle
float fbm(vec3 p){float s=0.,a=.5;for(int i=0;i<4;i++){s+=a*(noise(p)-.5);p=p*2.03+17.3;a*=.5;}return sat(.5+1.25*s);}
float fbm(vec2 p){return fbm(vec3(mat2(.8,.6,-.6,.8)*p,3.7));}
// noise and clouds that change where they are and are back after a beat. much: how far they change, 1 is lively
float flow(vec2 p,float much){float a=phase*TAU;return noise(vec4(p,much*cos(a)+31.,much*sin(a)+47.));}
float clouds(vec2 p,float much){float s=0.,a=.5;for(int i=0;i<4;i++){s+=a*(flow(p,much)-.5);p=mat2(1.6,1.2,-1.2,1.6)*p+17.3;a*=.5;}return sat(.5+1.25*s);}
// film grain, -1 to 1, another one in every picture. The setting "grain" of a recipe puts it over everything
float grain(vec2 p){vec2 q=floor(p*px)+frame_*vec2(17.13,9.71);return h1(q)+h1(q+41.3)-1.;}

// ---- time
float ease(float t){t=sat(t);return t*t*(3.-2.*t);}
float easeIn(float t){t=sat(t);return t*t*t;}
float easeOut(float t){t=1.-sat(t);return 1.-t*t*t;}
float back(float t){t=sat(t)-1.;return 1.+t*t*(2.7*t+1.7);}                                         // a little too far, then home
float spring(float t,float swings){t=sat(t);return 1.-exp(-5.*t)*(1.-t)*cos(t*TAU*swings);}         // 0 to 1, swinging. Still at the end
float bounce(float t){t=sat(t)*2.75;return t<1.?t*t:t<2.?(t-=1.5,t*t+.75):t<2.5?(t-=2.25,t*t+.9375):(t-=2.625,t*t+.984375);}
float part(float a,float b){return sat((sec-a)/(b-a));}                                             // 0 to 1 while the clip goes from second a to b
float bump(float a,float b){float t=part(a,b);return 16.*t*t*(1.-t)*(1.-t);}                        // 0, up to 1, 0 again
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
// the nearest speed to w, in radians a second, that makes whole rounds in one beat
float whole(float w){return sign(w)*max(1.,floor(abs(w)*Lp/TAU+.5))*TAU/Lp;}
float spin(float w){return T*whole(w);}                                                          // an angle that keeps turning
float sway(float w,float ph){float q=whole(w);return sin(T*q+ph)*min(1.,sqrt(abs(w/q)));}         // back and forth. Smaller when it had to become faster
float pulse(float seconds,float ph,float sharp){return pow(.5+.5*sin(T*whole(TAU/seconds)+ph*TAU),sharp);}// mostly dark, then it swells and fades
float drift(vec2 p,vec2 v){float s=max(phase,0.),k=s*s*(3.-2.*s),t=phase*Lp;                      // noise that streams at v points a second and still repeats
  return k<=0.?noise(p-v*t):(mix(noise(p-v*t),noise(p-v*(t-Lp)),k)-.5)/sqrt(k*k+(1.-k)*(1.-k))+.5;}

// ---- colour and light
vec3 lin(vec3 c){return mix(c/12.92,pow((max(c,0.)+.055)/1.055,vec3(2.4)),step(.04045,c));}         // to linear light. Add and multiply light there
vec3 srgb(vec3 c){c=max(c,0.);return mix(c*12.92,1.055*pow(c,vec3(1./2.4))-.055,step(.0031308,c));} // and back
vec3 blend(vec3 a,vec3 b,float t){return srgb(mix(lin(a),lin(b),t));}                               // from one colour to another as light mixes, without the grey in between
// linear light of any strength to colours. Below .76 nothing changes, so the colours of a brand stay what they are; above, it rolls off to white
vec3 film(vec3 c){toned=true;c=max(c,0.);float p=max(c.r,max(c.g,c.b)),s=.76;if(p<s)return srgb(c);float d=1.-s,q=1.-d*d/(p+d-s);return srgb(mix(c*q/p,vec3(q),1.-1./(.15*(p-q)+1.)));}
vec4 over(vec4 a,vec4 b){float o=a.a+b.a*(1.-a.a);return vec4((a.rgb*a.a+b.rgb*b.a*(1.-a.a))/max(o,1e-4),o);}// a in front of b
// slow glitter in white. No two specks keep the same time
float glitter(vec2 p){float c=0.;for(float g=0.;g<2.;g++){float s=g<.5?31.:47.;vec2 v=p+vec2(sway(.05,g*2.)*7.+g*13.,3.*sway(.26,g*2.4)),i=floor(v/s),r=h2(i+g*57.);float k=h1(i+g*91.+4.);if(k<.42)continue;
  vec2 e=v-(i+.5+.34*(r-.5))*s,A=abs(e);float w=pulse(8.+8.*r.x,r.y+k,7.),R=.55+.5*k,x=(2.2+5.5*k)*w+.3;
  float f=exp(-dot(e,e)/(R*R*(1.+1.6*w)))*(.22+1.15*w)+w*(exp(-A.y*A.y/.22)*exp(-A.x/x*1.6)+exp(-A.x*A.x/.22)*exp(-A.y/x*1.6))*.62;c+=f*smoothstep(s*.5,s*.33,max(A.x,A.y));}return c;}

// ---- flat shapes: the distance to the edge, below 0 inside. In points, or in whatever p is in
float sdBox(vec2 p,vec2 b,float r){vec2 q=abs(p)-b+r;return min(max(q.x,q.y),0.)+length(max(q,0.))-r;}// b: half its size, r: round corners
float sdLine(vec2 p,vec2 a,vec2 b,float r){vec2 q=p-a,d=b-a;return length(q-d*sat(dot(q,d)/dot(d,d)))-r;}
float sdRing(vec2 p,float R,float r){return abs(length(p)-R)-r;}
float edge(float d){return sat(.5-d*px);}                                                           // 1 inside, 0 outside, one pixel wide between. d in points
float halo(float d,float r){d=max(d,0.)/r;return exp(-d)*.6+.4*exp(-d*d*.35);}                      // light around a shape
float melt(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*h*k/6.;}       // two shapes that flow into one. k: how far they feel each other
float carve(float a,float b,float k){return -melt(-a,b,k);}                                         // b taken out of a, with a soft edge
