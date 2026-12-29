/* One recipe in, one picture for every frame out. Runs in the page that gertie.cjs opens.
   Clocks are aligned at the END of a clip, so an opening of any length runs into what follows, and every clip of whole beats begins and ends at the same moment of every steady movement. */
(function (root) {
const cl = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), TAU = Math.PI * 2, mix = (a, b, t) => a + (b - a) * t;
const ease = t => { t = cl(t); return t * t * (3 - 2 * t); }, easeIn = t => cl(t) ** 3, easeOut = t => 1 - (1 - cl(t)) ** 3, back = t => { t = cl(t) - 1; return 1 + t * t * (2.7 * t + 1.7); };
const spring = (t, swings = 2) => { t = cl(t); return 1 - Math.exp(-5 * t) * (1 - t) * Math.cos(t * TAU * swings); };
const bounce = t => { t = cl(t) * 2.75; return t < 1 ? t * t : t < 2 ? (t -= 1.5) * t + .75 : t < 2.5 ? (t -= 2.25) * t + .9375 : (t -= 2.625) * t + .984375; };
const hash = i => { const s = Math.sin(i * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const board = (w, h) => Object.assign(document.createElement('canvas'), { width: Math.ceil(w), height: Math.ceil(h) });
const picture = async src => { const i = new Image(); i.src = src; await i.decode(); return i; };
// colours are mixed as light mixes, so that blue to yellow does not pass through mud
const nums = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255), lin = v => v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, out = v => Math.round(255 * cl(v <= .0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - .055));
const color = (a, b = a, t = 0, alpha = 1) => { const p = nums(a).map(lin), q = nums(b).map(lin); return `rgba(${p.map((v, i) => out(mix(v, q[i], t))).join(',')},${alpha})`; };
/** Points on a smooth line through others. Each point is a list of numbers: x, y and whatever else changes along the line */
const smooth = (P, n = 12, closed = false) => { const o = [], N = P.length, g = i => closed ? P[(i % N + N) % N] : P[cl(i, 0, N - 1)]; for (let i = 0; i < (closed ? N : N - 1); i++) for (let j = 0; j < n; j++) { const t = j / n, A = g(i - 1), B = g(i), C = g(i + 1), D = g(i + 2); o.push(B.map((v, m) => .5 * (2 * v + (C[m] - A[m]) * t + (2 * A[m] - 5 * v + 4 * C[m] - D[m]) * t * t + (3 * v - A[m] - 3 * C[m] + D[m]) * t * t * t))); } if (!closed) o.push(P[N - 1]); return o; };
/** A closed soft shape through points [x, y] */
const blob = (P, n = 16) => { const p = new Path2D(); smooth(P, n, true).forEach(([x, y], i) => i ? p.lineTo(x, y) : p.moveTo(x, y)); p.closePath(); return p; };
/** A limb, a tail, a neck: a smooth line of points [x, y, radius]. It can bend as much as it likes, an outline would fold */
const tube = (P, n = 14) => { const p = new Path2D(), l = smooth(P, n); l.forEach(([x, y, r], i) => { r = Math.max(.05, r); p.moveTo(x + r, y); p.arc(x, y, r, 0, TAU); const q = l[i + 1]; if (!q) return; const d = Math.hypot(q[0] - x, q[1] - y), s = Math.max(.05, q[2]); if (d <= Math.abs(r - s) || d < .01) return; const a = Math.atan2(q[1] - y, q[0] - x), b = Math.acos((r - s) / d), at = (c, e, R, o) => [c + Math.cos(a + o) * R, e + Math.sin(a + o) * R]; p.moveTo(...at(x, y, r, -b)); p.lineTo(...at(q[0], q[1], s, -b)); p.lineTo(...at(q[0], q[1], s, b)); p.lineTo(...at(x, y, r, b)); p.closePath(); }); return p; };

const Scenes = root.Scenes = {
  // any picture as a film: it settles in, then breathes slowly
  picture: {
    async init(r, help) { this.i = await help.picture(r.pictureData); },
    draw(x, s) {
      const i = this.i, b = Math.max(s.W / i.width, s.H / i.height) * (1.06 + .10 * (1 - ease(s.open)) + .02 * Math.sin(s.phase * TAU)), w = i.width * b, h = i.height * b;
      x.imageSmoothingQuality = 'high'; x.globalAlpha = ease(s.open * 2);
      x.drawImage(i, (s.W - w) / 2 + 4 * Math.sin(s.phase * TAU), (s.H - h) / 2, w, h); x.globalAlpha = 1;
      s.glitter(x, (s.params.glitter ?? 0) * ease(s.open * 1.6 - .5));
    },
  },
};

/** The last step of every picture: several drawn pixels become one, camera, grade, grain, and a little noise so that rounding does not show. The grain changes 15 times a second: what changes faster the encoder throws away Hands back rgba, colours multiplied by how solid they are, top row first */
function finisher(g, w, h, r, W, H, fps) {
  const p = root.glProgram(g, `#version 300 es
void main(){vec2 p=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);gl_Position=vec4(p,0,1);}`, `#version 300 es
precision highp float;precision highp int;out vec4 o;uniform sampler2D t;uniform vec2 z;uniform vec3 cam;uniform vec4 gr;uniform float up,seed,grain;uniform int n;
float h1(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
void main(){vec4 s=vec4(0);for(int i=0;i<n;i++)for(int j=0;j<n;j++){vec2 u=(floor(gl_FragCoord.xy)+(vec2(i,j)+.5)/float(n))/z,q=(u-.5)/cam.z+.5-cam.xy;s+=texture(t,vec2(q.x,up>.5?1.-q.y:q.y));}s/=float(n*n);
vec3 c=s.rgb/max(s.a,.0001);if(gr!=vec4(0,1,1,1)){float a=gr.x;vec3 k=vec3(.57735);c=c*cos(a)+cross(k,c)*sin(a)+k*dot(k,c)*(1.-cos(a));float l=dot(c,vec3(.299,.587,.114));c=mix(vec3(l),c,gr.y)*gr.z;c=(c-.25)*gr.w+.25;}
vec2 f=floor(gl_FragCoord.xy);if(grain>0.){vec2 e=f*.75+seed*vec2(17.13,9.71);float k=h1(floor(e))+h1(floor(e)+41.3)-1.,l=dot(clamp(c,0.,1.),vec3(.3,.6,.1));c+=k*grain*.11*(.35+1.3*sqrt(l)*(1.-l));}
c=clamp(c,0.,1.)*s.a;vec3 b=vec3(h1(f),h1(f+19.7),h1(f+47.1))-.5;o=vec4(clamp(c+b*.98/255.,0.,1.)*step(.0005,s.a),clamp(s.a+b.g*.98/255.*step(.0005,s.a),0.,1.));o.rgb=min(o.rgb,vec3(o.a+.002));}`);
  const T = () => { const t = g.createTexture(); g.bindTexture(g.TEXTURE_2D, t); for (const [a, b] of [[g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE], [g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR]]) g.texParameteri(g.TEXTURE_2D, a, b); return t; };
  const end = T(), fbo = g.createFramebuffer(); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA8, w, h, 0, g.RGBA, g.UNSIGNED_BYTE, null); g.bindFramebuffer(g.FRAMEBUFFER, fbo); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, end, 0);
  const from = T(), at = n => g.getUniformLocation(p, n), m = r.camera || {}, q = r.grade || {}; g.useProgram(p);
  g.uniform2f(at('z'), w, h); g.uniform3f(at('cam'), (m.x || 0) / W, (m.y || 0) / H, m.zoom || 1); g.uniform4f(at('gr'), (q.hue || 0) * Math.PI / 180, q.saturation ?? 1, q.brightness ?? 1, q.contrast ?? 1); g.uniform1f(at('grain'), r.grain || 0); g.uniform1i(at('n'), r.samples); const up = at('up'), seed = at('seed');
  return (src, frame) => {
    const own = src instanceof WebGLTexture; g.bindFramebuffer(g.FRAMEBUFFER, fbo); g.useProgram(p); g.viewport(0, 0, w, h); g.disable(g.BLEND); g.bindTexture(g.TEXTURE_2D, own ? src : from);
    if (!own) { g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, src); }
    g.uniform1f(up, own ? 1 : 0); g.uniform1f(seed, Math.floor(frame * 15 / fps)); g.drawArrays(g.TRIANGLES, 0, 3); const o = new Uint8Array(w * h * 4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, o); return o;
  };
}

// slow glitter for scenes drawn on a canvas. Every speck swells a whole number of times in a beat
function glitter(x, s, k, colors = ['#FFFFFF']) {
  if (k <= 0) return;
  x.save(); x.globalCompositeOperation = 'lighter';
  for (let i = 0; i < 70; i++) {
    const X = hash(i) * s.W, Y = hash(i + 200) * s.H, w = s.pulse(8 + 8 * hash(i + 400), hash(i + 600), 7), a = k * (.12 + .88 * w) * (.4 + .6 * hash(i + 800)), l = (1.6 + 5 * hash(i + 900)) * w + .4;
    x.fillStyle = colors[i % colors.length]; x.globalAlpha = Math.min(1, a); x.beginPath(); x.arc(X, Y, .35 + .5 * w, 0, 7); x.fill();
    x.globalAlpha = Math.min(1, a * .7); x.fillRect(X - l, Y - .22, 2 * l, .44); x.fillRect(X - .22, Y - l, .44, 2 * l);
  }
  x.restore();
}

/** Light for shapes on a canvas. px: drawn pixels to a point, since the filter of a canvas does not know about points */
function painter(px) {
  let spare = [];
  const layer = (x, f) => { const c = spare.pop() || board(1, 1), y = c.getContext('2d'); c.width = x.canvas.width; c.height = x.canvas.height; y.setTransform(x.getTransform()); f(y); return c; };
  const put = (x, c, blur, how, alpha) => { x.save(); x.setTransform(1, 0, 0, 1, 0, 0); x.globalCompositeOperation = how; x.globalAlpha *= alpha; if (blur > 0) x.filter = `blur(${blur * px}px)`; x.drawImage(c, 0, 0); x.restore(); spare.push(c); };
  return {
    /** What f(y) draws, out of focus */
    blur: (x, points, f, alpha = 1) => put(x, layer(x, f), points, 'source-over', alpha),
    /** What f(y) draws, with light around it */
    glow(x, points, strength, f) { const c = layer(x, f); for (const [k, a] of [[1, .55], [.4, .45]]) { x.save(); x.setTransform(1, 0, 0, 1, 0, 0); x.globalCompositeOperation = 'lighter'; x.globalAlpha *= Math.min(1, strength * a); x.filter = `blur(${points * k * px}px)`; x.drawImage(c, 0, 0); x.restore(); } put(x, c, 0, 'source-over', 1); },
    /** Something drawn only inside a shape */
    inside(x, path, f) { x.save(); x.clip(path); f(x); x.restore(); },
    /** Where something stands: soft and wide, and dark where it touches. Half clear, so it falls on whatever the app shows */
    shadow(x, X, Y, rx, ry, strength = .35, c = '#000000') { x.save(); x.translate(X, Y); x.scale(1, ry / rx); for (const [k, a] of [[1, .55], [.62, .6]]) { const R = rx * k, g = x.createRadialGradient(0, 0, 0, 0, 0, R); for (let i = 0; i <= 8; i++) { const t = i / 8; g.addColorStop(t, color(c, c, 0, strength * a * (1 - ease(t)))); } x.fillStyle = g; x.beginPath(); x.arc(0, 0, R, 0, TAU); x.fill(); } x.restore(); },
    /** Fills a shape as if it were round: light from the upper left, warm shade, a rim of light. box: [x, y, width, height] around it */
    clay(x, path, c, [X, Y, w, h], o = {}) {
      const { light = '#FFFFFF', shade = '#2A1030', gloss = .5, rim = .5 } = o, R = Math.max(w, h); x.save(); x.clip(path);
      const g = x.createRadialGradient(X + w * .34, Y + h * .26, R * .04, X + w * .46, Y + h * .46, R * .72); for (const [t, a, k] of [[0, light, .34], [.28, light, .10], [.5, c, 0], [.78, shade, .20], [1, shade, .46]]) g.addColorStop(t, color(c, a, k)); x.fillStyle = g; x.fillRect(X - R, Y - R, w + 2 * R, h + 2 * R);
      if (rim) { const e = layer(x, y => { y.fillStyle = color(c, light, .6); y.fill(path); y.globalCompositeOperation = 'destination-out'; y.filter = `blur(${R * .05 * px}px)`; y.translate(R * .01, R * .018); y.fill(path); }); put(x, e, 0, 'screen', Math.min(1, rim * 1.5)); } // what is left of the shape when its soft copy is taken away
      if (gloss) { const q = x.createRadialGradient(0, 0, 0, 0, 0, 1); q.addColorStop(0, `rgba(255,255,255,${gloss})`); q.addColorStop(.5, `rgba(255,255,255,${gloss * .35})`); q.addColorStop(1, 'rgba(255,255,255,0)'); x.translate(X + w * .32, Y + h * .2); x.rotate(-.5); x.scale(w * .16, h * .09); x.fillStyle = q; x.fillRect(-1, -1, 2, 2); }
      x.restore();
    },
  };
}

root.SceneKit = {
  Pictures: {},
  async load(pics) { for (const k in pics) this.Pictures[k] = await picture(pics[k]); },
  /** A picture as a mask: how white each point is, over white */
  async mask(src, w, h) { const c = board(w, h), x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, w, h); x.drawImage(await picture(src), 0, 0, w, h); const d = x.getImageData(0, 0, w, h).data; let o = ''; for (let i = 0; i < d.length; i += 4) o += String.fromCharCode(Math.round(.299 * d[i] + .587 * d[i + 1] + .114 * d[i + 2])); return btoa(o); },
  /* r: the recipe with the variant already merged in. own: {glsl} or {js}, the text of the scene file.
     plan: { fps, w, h, clips: { name: [from, to] }, beat: frames or 0, opens: is the first clip an opening for `open`, runs: does its clock come from below 0 } */
  async make(r, own, step, plan) {
    const [W, H] = r.size, { fps, w, h, clips } = plan, names = Object.keys(clips), n = r.samples, dw = w * n, dh = h * n, B = plan.beat, beat = B / fps, T0 = r.clock, pace = r.pace, P = (beat || 1e6) * pace, px = dh / H;
    const whole = v => Math.sign(v) * Math.max(1, Math.round(Math.abs(v) * P / TAU)) * TAU / P, light = painter(px);
    const now = frame => {
      const clip = names.find(k => frame >= clips[k][0] && frame < clips[k][1]) ?? names[0], [a, b] = clips[clip], first = clip === names[0], l = b - a, sec = (frame - a) / fps, at = (frame - a) / l;
      // frames on the clock: counted from the end of the clip. A clip that others lead into starts again in every beat
      const c = first && plan.runs || !B ? frame - b : frame - b + Math.ceil(l / B - 1e-9) * B, t = c / fps, T = T0 + t * pace;
      const s = { frame, fps, clip, at, sec, len: l / fps, t, T, P, L: beat || (first ? 0 : l / fps), W, H, px, step, r, params: r.params || {}, colors: r.colors || [], phase: first && plan.runs || !B ? c / (B || 1e6 * fps) : (c % B) / B, open: first && plan.opens ? at : 1,
        // the same names as in kit.glsl
        spin: v => T * whole(v), sway: (v, ph = 0) => { const q = whole(v); return Math.sin(T * q + ph) * Math.min(1, Math.sqrt(Math.abs(v / q))); },
        pulse: (each, ph = 0, sharp = 4) => Math.pow(.5 + .5 * Math.sin(T * whole(TAU / each) + ph * TAU), sharp),
        part: (a, b) => cl((sec - a) / (b - a)), bump: (a, b) => { const t = cl((sec - a) / (b - a)); return 16 * t * t * (1 - t) * (1 - t); },
        /** A value that goes through [second, value] pairs of the clip, softly */
        keys: (list, how = ease) => { let i = list.findIndex(k => k[0] > sec); if (i < 0) return list.at(-1)[1]; if (!i) return list[0][1]; const [p, u] = list[i - 1], [q, v] = list[i]; return mix(u, v, how((sec - p) / (q - p))); },
        hash, ease, easeIn, easeOut, back, spring, bounce, clamp: cl, mix, color, smooth, blob, tube, ...light };
      s.glitter = (x, a, c) => glitter(x, s, a, c); return s;
    };
    const lab = board(1, 1), g = lab.getContext('webgl2', { alpha: true, antialias: false }); if (!g) throw Error('this Chrome has no WebGL 2'); g.getExtension('EXT_color_buffer_float'); g.getExtension('EXT_color_buffer_half_float');
    const most = g.getParameter(g.MAX_TEXTURE_SIZE); if (dw > most || dh > most) throw Error(`${dw} x ${dh} is more than this Chrome can draw. Lower "samples"`);
    let one; const finish = finisher(g, w, h, r, W, H, fps);
    if (own && own.glsl) { // drawn with 16 bits, and only the finished picture is rounded
      const f = root.glDraw(g, own.glsl, r, W, H, dw, dh, names), t = g.createTexture(), b = g.createFramebuffer(); g.bindTexture(g.TEXTURE_2D, t); g.texStorage2D(g.TEXTURE_2D, 1, g.RGBA16F, dw, dh); for (const [a, v] of [[g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE], [g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR]]) g.texParameteri(g.TEXTURE_2D, a, v);
      g.bindFramebuffer(g.FRAMEBUFFER, b); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, t, 0); if (g.checkFramebufferStatus(g.FRAMEBUFFER) !== g.FRAMEBUFFER_COMPLETE) throw Error('this Chrome cannot draw with 16 bits');
      one = s => { g.bindFramebuffer(g.FRAMEBUFFER, b); f(s); return t; };
    } else {
      if (own && own.js) (0, eval)(own.js);
      const S = Scenes[r.scene]; if (!S) throw Error(`the scene file must set Scenes["${r.scene}"] = { draw(x, s) { ... } }`);
      const help = { picture, pictures: this.Pictures, board, hash, ease, color, smooth, blob, tube, glScene: root.glScene, step, px }; if (S.init) await S.init(r, help);
      const q = board(dw, dh), y = q.getContext('2d'), clean = () => { y.setTransform(dw / W, 0, 0, dh / H, 0, 0); y.globalAlpha = 1; y.globalCompositeOperation = 'source-over'; y.filter = 'none'; };
      one = S.canvas ? s => S.canvas(s) : s => { clean(); y.clearRect(0, 0, W, H); y.save(); S.draw(y, s); y.restore(); return q; };
    }
    return frame => { const s = now(frame), o = finish(one(s), frame); const e = g.getError(); if (e || g.isContextLost()) throw Error('Chrome lost the graphics chip while drawing. The scene may be too heavy: fewer steps, or a lower "samples"'); return o; };
  },
  /** Draws these frames and sends each to the tool. A few are under way at the same time */
  async send(draw, frames, to) { const busy = new Set(); for (const f of frames) { const b = draw(f), p = fetch(to + f, { method: 'POST', body: b }).then(r => { if (!r.ok) throw Error('the tool has stopped'); }).finally(() => busy.delete(p)); busy.add(p); if (busy.size > 2) await Promise.race(busy); } await Promise.all(busy); },
};
})(window);
