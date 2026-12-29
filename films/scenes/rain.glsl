// A window at night. Drops hang on the glass and turn the street upside down, others run. In the intro the glass is fogged and clears.
// params: rain 0-1, fog 0-1. colors: sky above, sky below, then four colours of light
vec3 street(vec2 p,float soft){
  vec3 c=mix(col[0],col[1],pow(sat(p.y/size.y),1.4));
  for(float g=0.;g<4.;g++){ // four rows of lamps, the far ones small and close together
    float s=24.+g*15.,R=(4.5+g*3.6)*(1.+soft*.5);vec2 q=p-vec2(g*17.+sway(.05,g)*3.,size.y*(.34+.17*g));float x=floor(q.x/s);
    for(float i=-1.;i<2.;i++){vec2 r=h2(vec2(x+i,g*9.)),o=vec2((x+i+.2+.6*r.x)*s,(r.y-.5)*size.y*.30);float d=length(q-o)-R*(.65+.5*r.y),e=1.6+soft*9.+g*.4,on=.72+.28*pulse(5.+9.*r.x,r.y,2.);
      vec3 k=col[2+int(mod(floor(r.x*37.)+g,4.))];c+=k*on*(smoothstep(e,-e,d)*(.20+.20*smoothstep(-R*.55,0.,d))+.06*exp(-max(d,0.)/14.))*(1.-.10*g);}}
  return c;}
// height of the water on the glass
float still(vec2 p,float s,float g){vec2 i=floor(p/s),r=h2(i+g*31.),e=p-(i+.5+.55*(r-.5))*s;float k=h1(i+g*7.),life=fract(phase+k),R=s*.33*(.35+.65*r.x)*smoothstep(0.,.08,life)*smoothstep(1.,.97,life);if(k>.35+.5*rain||R<.2)return 0.;
  e.y*=.86;float a=atan(e.y,e.x),d=length(e)/(R*(1.+.07*sin(a*2.+k*19.)+.04*sin(a*3.+k*41.)));return R*sqrt(max(0.,1.-d*d));}
float running(vec2 p,float s,float g){float i=floor(p.x/s),k=h1(vec2(i,g)),k2=h1(vec2(i,g+5.));if(k>.30+.55*rain)return 0.;float n=1.+floor(k2*2.),u=fract(phase*n+k2*7.3),y=(u+.035*sin(u*TAU*4.)+.012*sin(u*TAU*11.))*(size.y+90.)-40.;
  float x=(i+.5)*s+sin(p.y*.045+k*20.)*s*.13;vec2 e=vec2(p.x-x,p.y-y);float R=3.0+2.4*k,h=0.;e.y=e.y<0.?e.y*.55:e.y;float d=length(e)/R;h=R*sqrt(max(0.,1.-d*d));
  float up=y-p.y;if(up>0.){float w=R*.52*exp(-up/70.);float t=abs(p.x-x)/max(w,.1);h=max(h,.35*w*sqrt(max(0.,1.-t*t))*step(up,150.));// the wet track, and the beads it breaks into
    float c=floor(p.y/7.),q=h1(vec2(c,i+g));vec2 b=vec2(p.x-x-(q-.5)*2.,p.y-(c+.5)*7.);float r=1.7*q*smoothstep(170.,20.,up);h=max(h,sqrt(max(0.,r*r-dot(b,b))));}return h;}
float water(vec2 p){float h=max(still(p,11.,0.),still(p+3.7,6.,1.)*.8);h=max(h,still(p+9.1,19.,2.));return max(h,max(running(p,34.,3.),running(p+15.,47.,4.)));}
vec4 scene(vec2 p){
  float o=ease(open*1.15-.05),h=water(p);vec2 d=vec2(water(p+vec2(.5,0.))-water(p-vec2(.5,0.)),water(p+vec2(0.,.5))-water(p-vec2(0.,.5)));float on=smoothstep(.02,.5,h);
  float misty=fog*(.35+.35*noise(p*.03)+.2*noise(p*.09+7.))+(1.-o)*1.1;
  vec3 c=street(p,1.1+misty*1.6);c=mix(c,vec3(dot(c,vec3(.33)))*.55+col[1]*.75+.05,sat(misty)*.62);
  vec3 lens=street(vec2(p.x-d.x*26.,size.y*.62-(p.y-size.y*.45)*.35-d.y*30.),.25)*1.25;// a drop shows the street small and the wrong way up
  float l=length(d);vec3 w=lens*(1.-.55*smoothstep(.55,1.5,l));w+=vec3(.85,.95,1.)*pow(sat(dot(normalize(vec3(-d,1.)),normalize(vec3(-.45,-.62,.62)))),26.)*.85;
  c=mix(c,w,on);c*=mix(1.,.80,smoothstep(.5,0.,h)*smoothstep(0.,.02,water(p-vec2(0.,1.2))));
  return vec4(c*(.25+.75*ease(open*2.2)),1.);}
