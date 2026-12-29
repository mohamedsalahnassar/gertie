/* One recipe in, one picture a moment out. Runs in the page that gertie.cjs opens.
   t is seconds: below 0 is the intro, 0 to L the loop. The picture at L is the picture at 0. */
(function (root) {
const cl = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), ease = t => { t = cl(t); return t * t * (3 - 2 * t); }, TAU = Math.PI * 2;
const hash = i => { const s = Math.sin(i * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const board = (w, h) => Object.assign(document.createElement('canvas'), { width: w, height: h });
const picture = async src => { const i = new Image(); i.src = src; await i.decode(); return i; };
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

// zoom, move and colour of the finished picture
function grader(w, h) {
  const c = board(w, h), g = c.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true }), p = g.createProgram();
  const add = (t, s) => { const x = g.createShader(t); g.shaderSource(x, s); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) throw Error(g.getShaderInfoLog(x)); g.attachShader(p, x); };
  add(g.VERTEX_SHADER, `#version 300 es
out vec2 u;void main(){vec2 p=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);u=vec2(p.x*.5+.5,.5-p.y*.5);gl_Position=vec4(p,0,1);}`);
  add(g.FRAGMENT_SHADER, `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D t;uniform vec3 cam;uniform vec4 gr;
void main(){vec2 q=(u-.5)/cam.z+.5-cam.xy;vec4 s=texture(t,q);vec3 c=s.rgb/max(s.a,.001);float a=gr.x;vec3 k=vec3(.57735);c=c*cos(a)+cross(k,c)*sin(a)+k*dot(k,c)*(1.-cos(a));
float l=dot(c,vec3(.299,.587,.114));c=mix(vec3(l),c,gr.y)*gr.z;c=(c-.25)*gr.w+.25;o=vec4(clamp(c,0.,1.)*s.a,s.a);}`);
  g.linkProgram(p); g.useProgram(p); g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
  g.bindTexture(g.TEXTURE_2D, g.createTexture());
  for (const [a, b] of [[g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE], [g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR]]) g.texParameteri(g.TEXTURE_2D, a, b);
  const at = n => g.getUniformLocation(p, n);
  return (src, r, W, H) => {
    const m = r.camera || {}, q = r.grade || {}; g.viewport(0, 0, w, h);
    g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, src);
    g.uniform3f(at('cam'), (m.x || 0) / W, (m.y || 0) / H, m.zoom || 1);
    g.uniform4f(at('gr'), (q.hue || 0) * Math.PI / 180, q.saturation ?? 1, q.brightness ?? 1, q.contrast ?? 1);
    g.drawArrays(g.TRIANGLES, 0, 3); return c;
  };
}

// slow glitter for scenes drawn on a canvas. Every speck swells a whole number of times in a loop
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

/* The film holds two pictures, one above the other: the colours at full size, and how solid each point is, white for solid, at half height.
   Between them 8 rows repeat the last row of colour, so that the encoder does not mix the two.
   fade: false for solid down to the edge, or {from,to}: solid above from, gone below to, in points. mask: a picture of one's own, white for solid.
   seeThrough: the scene leaves parts of its canvas empty, and that becomes the mask. */
async function packer(r, W, H, k) {
  const w = W * k, h = H * k, c = board(w, h + 8 + h / 2), x = c.getContext('2d'), m = board(w, h / 2), y = m.getContext('2d');
  const own = r.maskData ? await picture(r.maskData) : null, f = r.fade || null;
  const paint = () => {
    y.globalCompositeOperation = 'source-over'; y.fillStyle = '#fff'; y.fillRect(0, 0, w, h / 2); y.globalCompositeOperation = 'multiply';
    if (f) for (let j = 0; j < h / 2; j++) { const v = Math.round(255 * (1 - ease(((j + .5) * 2 / k - f.from) / (f.to - f.from)))); y.fillStyle = `rgb(${v},${v},${v})`; y.fillRect(0, j, w, 1); }
    if (own) y.drawImage(own, 0, 0, w, h / 2);
  };
  paint();
  // empty parts are filled with colour from what is around them, or edges would turn dark when the phone scales the picture
  const s = r.seeThrough && board(w, h / 2), z = s && s.getContext('2d'), e = s && board(Math.ceil(W / 6), Math.ceil(H / 6)), q = s && e.getContext('2d');
  return src => {
    if (s) {
      z.globalCompositeOperation = 'copy'; z.filter = 'brightness(0) invert(1)'; z.drawImage(src, 0, 0, w, h / 2); z.filter = 'none';
      z.globalCompositeOperation = 'destination-over'; z.fillStyle = '#000'; z.fillRect(0, 0, w, h / 2); paint(); y.drawImage(s, 0, 0);
      q.globalCompositeOperation = 'copy'; q.filter = 'blur(2px)'; q.drawImage(src, 0, 0, e.width, e.height);
      x.fillStyle = r.edge || '#000'; x.fillRect(0, 0, w, h); for (let i = 0; i < 6; i++) x.drawImage(e, 0, 0, w, h);
    }
    x.drawImage(src, 0, 0); x.drawImage(c, 0, h - 1, w, 1, 0, h, w, 8); x.drawImage(m, 0, h + 8); return c;
  };
}

// the phone's half of it, for looking at: colour with its mask, over any background
function lay(x, c, X, Y, W, H, w, h) {
  const o = lay.o || (lay.o = board(1, 1)); o.width = w; o.height = h; const y = o.getContext('2d', { willReadFrequently: true });
  y.drawImage(c, 0, h + 8, w, h / 2, 0, 0, w, h); const m = y.getImageData(0, 0, w, h).data;
  y.drawImage(c, 0, 0, w, h, 0, 0, w, h); const a = y.getImageData(0, 0, w, h); for (let i = 0; i < m.length; i += 4) a.data[i + 3] = m[i];
  y.putImageData(a, 0, 0); x.drawImage(o, X, Y, W, H);
}

root.SceneKit = {
  Pictures: {},
  async load(pics) { for (const k in pics) this.Pictures[k] = await picture(pics[k]); },
  /* r: the recipe with the variant already merged in. own: {glsl} or {js}, the text of the scene file */
  async make(r, own, step) {
    const [W, H] = r.size, k = r.scale, O = r.opening, L = r.loop, T0 = r.clock, pace = r.pace, P = (L || 1e6) * pace;
    const whole = w => Math.sign(w) * Math.max(1, Math.round(Math.abs(w) * P / TAU)) * TAU / P;
    const now = t => {
      const T = T0 + t * pace, s = { t, T, P, L, W, H, step, r, params: r.params || {}, colors: r.colors || [], phase: L ? t / L : 0, open: O ? cl((t + O) / O) : 1,
        // the same names as in gl.js
        spin: w => T * whole(w), sway: (w, ph = 0) => { const q = whole(w); return Math.sin(T * q + ph) * Math.min(1, Math.sqrt(Math.abs(w / q))); },
        pulse: (sec, ph = 0, sharp = 4) => Math.pow(.5 + .5 * Math.sin(T * whole(TAU / sec) + ph * TAU), sharp), hash, ease, clamp: cl };
      s.glitter = (x, a, c) => glitter(x, s, a, c); return s;
    };
    let one;
    if (own && own.glsl) { const f = root.glScene(own.glsl, r, W, H, k); one = t => f(now(t)); }
    else {
      if (own && own.js) (0, eval)(own.js);
      const S = Scenes[r.scene]; if (!S) throw Error(`the scene file must set Scenes["${r.scene}"] = { draw(x, s) { ... } }`);
      const help = { picture, pictures: this.Pictures, board, hash, ease, glScene: root.glScene, step }; if (S.init) await S.init(r, help);
      const q = board(W * k, H * k), y = q.getContext('2d'), clean = () => { y.setTransform(k, 0, 0, k, 0, 0); y.globalAlpha = 1; y.globalCompositeOperation = 'source-over'; y.filter = 'none'; };
      one = S.canvas ? t => S.canvas(now(t)) : t => { clean(); y.clearRect(0, 0, W, H); y.save(); S.draw(y, now(t)); y.restore(); return q; };
    }
    const grade = r.camera || r.grade ? grader(W * k, H * k) : null, pack = await packer(r, W, H, k);
    return t => { const c = one(t); return pack(grade ? grade(c, r, W, H) : c); };
  },
  // six moments over three backgrounds, for judging a recipe before the film is made
  sheet(draw, r, times, names) {
    const [W, H] = r.size, z = Math.min(1.5, 700 / W), gap = 14, c = board(2 * W * z + 3 * gap, 3 * (H * z + 34) + gap), x = c.getContext('2d'); x.fillStyle = '#d9dce1'; x.fillRect(0, 0, c.width, c.height); x.font = '14px system-ui';
    times.forEach((t, i) => {
      const X = gap + (i % 2) * (W * z + gap), Y = gap + (i >> 1) * (H * z + 34), g = x.createLinearGradient(X, Y, X + W * z, Y + H * z);
      [['#17191d', '#17191d'], ['#ffffff', '#ffffff'], ['#5b2a86', '#e07a5f']][[0, 0, 0, 1, 2, 0][i]].forEach((q, j) => g.addColorStop(j, q)); x.fillStyle = g; x.fillRect(X, Y, W * z, H * z);
      lay(x, draw(t), X, Y, W * z, H * z, W * r.scale, H * r.scale); x.fillStyle = '#222'; x.fillText(names[i], X, Y + H * z + 19);
    });
    return c.toDataURL('image/png').split(',')[1];
  },
};
})(window);
