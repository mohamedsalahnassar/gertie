// Three lenses roll over painted waves and bend them. Solid to every edge, for a card.
// colors: ground, then four paints. params: waves (width of a wave in points), bend 0-1
vec3 paint(vec2 p){
  float o=1.-ease(open),y=p.y+sin(p.x*.018+spin(.26))*17.+sin(p.x*.041-spin(.52)+1.7)*6.+o*170.,u=(p.x*.42+y)/waves-spin(.26)/TAU*5.,i=floor(u),f=fract(u);
  int k=int(mod(i,5.));vec3 a=col[k],b=col[int(mod(i+1.,5.))];float w=fwidth(u);vec3 c=mix(a,b,smoothstep(1.-w*1.2,1.,f));
  return c*(1.-.16*smoothstep(.30,0.,f));}// every wave lies a little over the next
vec4 scene(vec2 p){
  vec3 c=paint(p);
  for(float i=0.;i<3.;i++){
    float R=size.y*(.40-.075*i),a=spin(i<1.5?.26:-.26)+i*2.1,in0=ease(open*1.5-.18*i-.1);
    vec2 m=vec2(size.x*(.27+.25*i)+cos(a)*size.x*.09,size.y*(.50+.10*sin(i*2.))+sin(a)*size.y*.13)+vec2(0.,(1.-in0)*size.y*1.3),v=p-m;float l=length(v),z=l/R;
    c*=1.-.34*exp(-max(0.,length(v-vec2(3.,7.))-R)/9.)*step(1.,z)*in0;if(z>=1.)continue;
    vec2 n=v/max(l,.01);float e=1.-sqrt(max(0.,1.-z*z)),k=bend*(.30+1.25*e*e);// a thick lens: larger in the middle, turned over at the rim
    vec2 q=m+v*(1.-k)*mix(.72,1.,z);vec3 g=vec3(paint(q-n*e*2.4).r,paint(q).g,paint(q+n*e*2.4).b);
    float up=dot(n,normalize(vec2(-.5,-.86)));g=g*(1.02-.22*pow(z,6.))+.05;
    g+=vec3(1.)*pow(z,18.)*(.30+.65*max(0.,up)+.30*max(0.,-up));vec2 s=rot(.5)*(v/R-vec2(-.36,-.52));g+=.55*exp(-dot(s*vec2(2.6,7.),s*vec2(2.6,7.)));
    c=mix(c,g,smoothstep(1.,1.-1.4/(R*px),z));}
  return vec4(c,1.);}
