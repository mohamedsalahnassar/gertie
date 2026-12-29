/* Scenes written as one GLSL function: vec4 scene(vec2 p). p is in points, 0,0 at the top left. It returns the colour and how solid the point is.
   Everything that moves goes through spin, sway, pulse or drift. They end a loop exactly where it began, which is what makes the film repeat without a seam. */
(function (root) {
const HEAD = `#version 300 es
precision highp float; precision highp int;
out vec4 frag; in vec2 uv0;
uniform float T;       // the clock, in seconds. The same clock in the intro and in the loop, so nothing stops in between
uniform float Lp;      // how much of T passes in one loop
uniform float phase;   // 0 to 1 once in a loop, below 0 in the intro
uniform float open;    // 0 to 1 over the intro, 1 in the loop
uniform float step_;   // for a film in steps, such as a day: 1, 2, 3 ...
uniform vec2 size;     // of the scene, in points
uniform float px;      // pixels to a point
uniform vec3 col[6];   // "colors" of the recipe
#define TAU 6.28318530718
#define sat(v) clamp(v,0.,1.)
float h1(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
vec2 h2(vec2 p){return vec2(h1(p),h1(p+71.7));}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h1(i),h1(i+vec2(1,0)),f.x),mix(h1(i+vec2(0,1)),h1(i+1.),f.x),f.y);}
float ease(float t){t=sat(t);return t*t*(3.-2.*t);}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
// the nearest speed to w, in radians a second, that makes whole rounds in one loop
float whole(float w){return sign(w)*max(1.,floor(abs(w)*Lp/TAU+.5))*TAU/Lp;}
float spin(float w){return T*whole(w);}                                                          // an angle that keeps turning
float sway(float w,float ph){float q=whole(w);return sin(T*q+ph)*min(1.,sqrt(abs(w/q)));}         // back and forth. Smaller when it had to become faster
float pulse(float seconds,float ph,float sharp){return pow(.5+.5*sin(T*whole(TAU/seconds)+ph*TAU),sharp);}// mostly dark, then it swells and fades
float drift(vec2 p,vec2 v){float s=max(phase,0.),k=s*s*(3.-2.*s),t=phase*Lp;                      // noise that streams at v points a second and still repeats
  return k<=0.?noise(p-v*t):(mix(noise(p-v*t),noise(p-v*(t-Lp)),k)-.5)/sqrt(k*k+(1.-k)*(1.-k))+.5;}
// slow glitter in white. No two specks keep the same time
float glitter(vec2 p){float c=0.;for(float g=0.;g<2.;g++){float s=g<.5?31.:47.;vec2 v=p+vec2(sway(.05,g*2.)*7.+g*13.,3.*sway(.26,g*2.4)),i=floor(v/s),r=h2(i+g*57.);float k=h1(i+g*91.+4.);if(k<.42)continue;
  vec2 e=v-(i+.5+.34*(r-.5))*s,A=abs(e);float w=pulse(8.+8.*r.x,r.y+k,7.),R=.55+.5*k,x=(2.2+5.5*k)*w+.3;
  float f=exp(-dot(e,e)/(R*R*(1.+1.6*w)))*(.22+1.15*w)+w*(exp(-A.y*A.y/.22)*exp(-A.x/x*1.6)+exp(-A.x*A.x/.22)*exp(-A.y/x*1.6))*.62;c+=f*smoothstep(s*.5,s*.33,max(A.x,A.y));}return c;}
`;
const TAIL = `
void main(){vec4 c=scene(uv0);float a=sat(c.a);vec3 k=max(c.rgb,0.);k=k/(1.+max(vec3(0),k-.86)*.6);k+=(h1(uv0*7.3+fract(T))-.5)/200.;frag=vec4(sat(k)*a,a);}`;
const VERT = `#version 300 es
out vec2 uv0;uniform vec2 size;void main(){vec2 p=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);uv0=vec2(p.x*.5+.5,.5-p.y*.5)*size;gl_Position=vec4(p,0,1);}`;
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);

/** Returns a function that draws one moment and hands back its canvas. Numbers and lists of 2 to 4 numbers in params become uniforms with the same name. */
root.glScene = function (src, r, W, H, k) {
  const canvas = Object.assign(document.createElement('canvas'), { width: W * k, height: H * k });
  const g = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true });
  if (!g) throw Error('this Chrome has no WebGL 2');
  const params = Object.entries(r.params || {}).filter(([, v]) => typeof v === 'number' || typeof v === 'boolean' || Array.isArray(v) && v.every(n => typeof n === 'number') && v.length > 1 && v.length < 5);
  const names = params.map(([n, v]) => `uniform ${Array.isArray(v) ? 'vec' + v.length : 'float'} ${n};\n`).join('');
  const p = g.createProgram();
  for (const [type, text] of [[g.VERTEX_SHADER, VERT], [g.FRAGMENT_SHADER, HEAD + names + '#line 1\n' + src + TAIL]]) {
    const x = g.createShader(type); g.shaderSource(x, text); g.compileShader(x);
    if (!g.getShaderParameter(x, g.COMPILE_STATUS)) throw Error('the scene does not compile. Line numbers are those of the scene file:\n' + g.getShaderInfoLog(x));
    g.attachShader(p, x);
  }
  g.linkProgram(p); if (!g.getProgramParameter(p, g.LINK_STATUS)) throw Error(g.getProgramInfoLog(p));
  g.useProgram(p); g.viewport(0, 0, canvas.width, canvas.height);
  const at = n => g.getUniformLocation(p, n), cols = (r.colors || []).slice(0, 6).map(rgb);
  while (cols.length < 6) cols.push([1, 1, 1]);
  g.uniform2f(at('size'), W, H); g.uniform1f(at('px'), k); g.uniform3fv(at('col[0]'), cols.flat());
  for (const [n, v] of params) Array.isArray(v) ? g['uniform' + v.length + 'fv'](at(n), v) : g.uniform1f(at(n), +v);
  return s => {
    g.uniform1f(at('T'), s.T); g.uniform1f(at('Lp'), s.P); g.uniform1f(at('phase'), s.phase); g.uniform1f(at('open'), s.open); g.uniform1f(at('step_'), s.step);
    g.clearColor(0, 0, 0, 0); g.clear(g.COLOR_BUFFER_BIT); g.drawArrays(g.TRIANGLES, 0, 3); return canvas;
  };
};
})(window);
