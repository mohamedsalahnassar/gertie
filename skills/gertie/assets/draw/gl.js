/* Scenes written as one GLSL function: vec4 scene(vec2 p). p is in points, 0,0 at the top left. It returns the colour and how solid the point is.
   What it can use is in kit.glsl, and in solid.glsl when it has a function map(vec3 p). */
(function (root) {
const TAIL = `
void main(){vec4 c=scene(uv0);float a=sat(c.a);vec3 k=max(c.rgb,0.);if(!toned)k=k/(1.+max(vec3(0),k-.86)*.6);frag=vec4(sat(k)*a,a);}`;
const VERT = `#version 300 es
out vec2 uv0;uniform vec2 size;void main(){vec2 p=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);uv0=vec2(p.x*.5+.5,.5-p.y*.5)*size;gl_Position=vec4(p,0,1);}`;
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);

/** Puts a program together. Throws with the line of the scene file */
root.glProgram = function (g, vert, frag, what = '') {
  const p = g.createProgram();
  for (const [type, text] of [[g.VERTEX_SHADER, vert], [g.FRAGMENT_SHADER, frag]]) { const x = g.createShader(type); g.shaderSource(x, text); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) throw Error(what + g.getShaderInfoLog(x)); g.attachShader(p, x); }
  g.linkProgram(p); if (!g.getProgramParameter(p, g.LINK_STATUS)) throw Error(what + g.getProgramInfoLog(p)); return p;
};
/** Returns a function that draws one moment into the framebuffer that is bound. Numbers and lists of 2 to 4 numbers in params become uniforms with the same name */
root.glDraw = function (g, src, r, W, H, w, h, clips = Object.keys(r.clips || {})) {
  const params = Object.entries(r.params || {}).filter(([, v]) => typeof v === 'number' || typeof v === 'boolean' || Array.isArray(v) && v.every(n => typeof n === 'number') && v.length > 1 && v.length < 5);
  const names = params.map(([n, v]) => `uniform ${Array.isArray(v) ? 'vec' + v.length : 'float'} ${n};\n`).join(''), id = n => n.replace(/\W/g, '_');
  // a clip that this recipe does not have is -1, so that one scene can serve several films
  const all = new Set([...clips.map(id), ...[...src.matchAll(/\bCLIP_(\w+)/g)].map(m => m[1])]), consts = [...all].map(n => `const int CLIP_${n}=${clips.findIndex(c => id(c) === n)};\n`).join(''), solid = /\bvec2\s+map\s*\(\s*vec3\b/.test(src);
  const p = root.glProgram(g, VERT, '#version 300 es\n' + 'precision highp float;out vec4 frag;\n' + root.GLSL.kit + (solid ? root.GLSL.solid : '') + names + consts + '#line 1\n' + src + TAIL, 'the scene does not compile. Line numbers are those of the scene file:\n');
  const at = Object.fromEntries(['size', 'px', 'col[0]', 'T', 'Lp', 'phase', 'open', 'at', 'sec', 'len', 'clip', 'step_', 'frame_'].map(n => [n, g.getUniformLocation(p, n)])), cols = (r.colors || []).slice(0, 6).map(rgb); while (cols.length < 6) cols.push([1, 1, 1]);
  g.useProgram(p); g.uniform2f(at.size, W, H); g.uniform1f(at.px, h / H); g.uniform3fv(at['col[0]'], cols.flat());
  for (const [n, v] of params) { const u = g.getUniformLocation(p, n); Array.isArray(v) ? g['uniform' + v.length + 'fv'](u, v) : g.uniform1f(u, +v); }
  return s => {
    g.useProgram(p); g.viewport(0, 0, w, h); g.disable(g.BLEND); g.uniform1i(at.clip, clips.indexOf(s.clip));
    for (const [n, v] of [['T', s.T], ['Lp', s.P], ['phase', s.phase], ['open', s.open], ['at', s.at], ['sec', s.sec], ['len', s.len], ['step_', s.step], ['frame_', s.frame]]) g.uniform1f(at[n], v ?? 0);
    // heavy scenes in strips, so that the machine can do other things in between
    const n = solid ? Math.ceil(w * h / 250000) : 1; g.enable(g.SCISSOR_TEST); for (let i = 0; i < n; i++) { const a = Math.floor(h * i / n), b = Math.floor(h * (i + 1) / n); g.scissor(0, a, w, b - a); g.drawArrays(g.TRIANGLES, 0, 3); if (n > 1) g.flush(); } g.disable(g.SCISSOR_TEST);
  };
};
/** The same on a canvas of its own, for a canvas scene that wants a shader for a part: glScene(text, recipe, width, height, pixels to a point) */
root.glScene = function (src, r, W, H, k) {
  const canvas = Object.assign(document.createElement('canvas'), { width: Math.round(W * k), height: Math.round(H * k) }), g = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true });
  if (!g) throw Error('this Chrome has no WebGL 2'); const f = root.glDraw(g, src, r, W, H, canvas.width, canvas.height); return s => { f(s); return canvas; };
};
})(window);
