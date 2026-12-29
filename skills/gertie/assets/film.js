/* A film in the browser and in the tool. strip() reads the mp4 as the players do: frames, sizes, which groups stand alone, the tag.
   Screen plays it on a canvas, picture for picture, with the browser's own decoder (WebCodecs), so a join between clips is no different from any other step. */
(function (root) {
const bad = m => { throw Error(m); };

/** The strip of frames in an mp4. groups: frames that need nothing from outside. d: a Uint8Array */
function strip(d) {
  const v = new DataView(d.buffer, d.byteOffset, d.byteLength), u32 = i => i + 4 <= d.length ? v.getUint32(i) : bad('the file is cut off'), u16 = i => v.getUint16(i), name = i => String.fromCharCode(...d.subarray(i, i + 4));
  const boxes = (a, b) => { const out = []; while (a + 8 <= b) { let size = u32(a), head = 8; if (size === 1) { size = u32(a + 8) * 2 ** 32 + u32(a + 12); head = 16; } else if (!size) size = b - a; if (size < head || size > b - a) break; out.push({ name: name(a + 4), a: a + head, b: a + size, size }); a += size; } return out; };
  const find = (b, ...path) => path.reduce((b, n) => b && boxes(b.a, b.b).find(x => x.name === n), b), all = boxes(0, d.length), moov = all.find(b => b.name === 'moov'); if (!moov) bad('this is not an mp4, or it is cut off');
  const text = m => new TextDecoder().decode(m); let raw = null;
  const meta = find(moov, 'udta', 'meta'), list = meta && (boxes(meta.a + 4, meta.b).find(b => b.name === 'ilst') || find(meta, 'ilst')), c = list && find(list, '\u00a9cmt', 'data'); if (c && c.b - c.a > 8) raw = d.subarray(c.a + 8, c.b);
  const traks = boxes(moov.a, moov.b).filter(b => b.name === 'trak'), kind = t => { const h = find(t, 'mdia', 'hdlr'); return h && name(h.a + 8); }, trak = traks.find(t => kind(t) === 'vide'), stbl = trak && find(trak, 'mdia', 'minf', 'stbl'); if (!stbl) bad('there is no picture in the file');
  const get = n => find(stbl, n) || bad('the index of the file is not complete'), stsd = get('stsd'), entry = boxes(stsd.a + 8, stsd.b)[0], stsz = get('stsz'), stsc = get('stsc'), stts = get('stts'), stco = find(stbl, 'stco'), chunk = stco || get('co64'), mdhd = find(trak, 'mdia', 'mdhd'), scale = u32(mdhd.a + (d[mdhd.a] ? 20 : 12));
  const conf = boxes(entry.a + 78, entry.b).find(b => b.name === 'avcC' || b.name === 'hvcC'), hex = i => d[i].toString(16).padStart(2, '0');
  const n = u32(stsz.a + 8), same = u32(stsz.a + 4), m = u32(chunk.a + 4), runs = u32(stsc.a + 4), size = Array.from({ length: n }, (_, i) => same || u32(stsz.a + 12 + 4 * i)), place = []; if (!n) bad('there is no picture in the file');
  for (let r = 0; r < runs; r++) { const from = u32(stsc.a + 8 + 12 * r), per = u32(stsc.a + 12 + 12 * r), to = r + 1 < runs ? u32(stsc.a + 20 + 12 * r) : m + 1; for (let c = from; c < to; c++) { let at = stco ? u32(chunk.a + 4 + 4 * c) : u32(chunk.a + 8 * c) * 2 ** 32 + u32(chunk.a + 4 + 8 * c); for (let k = 0; k < per && place.length < n; k++) { place.push(at); at += size[place.length - 1]; } } }
  if (place.length < n || place.some((p, i) => p + size[i] > d.length)) bad('the file is cut off');
  const time = []; let t = 0; for (let i = 0; i < u32(stts.a + 4); i++) for (let k = u32(stts.a + 8 + 8 * i), s = u32(stts.a + 12 + 8 * i); k-- && time.length < n;) { time.push(t); t += s; }
  const steady = u32(stts.a + 4) === 1 || new Set(Array.from({ length: u32(stts.a + 4) - 1 }, (_, i) => u32(stts.a + 12 + 8 * i))).size === 1, ctts = find(stbl, 'ctts'); if (ctts) for (let i = 0, e = 0; e < u32(ctts.a + 4); e++) for (let k = u32(ctts.a + 8 + 8 * e), s = v.getInt32(ctts.a + 12 + 8 * e); k-- && i < n;) time[i++] += s;
  const stss = find(stbl, 'stss'), keys = new Set(stss ? Array.from({ length: u32(stss.a + 4) }, (_, i) => u32(stss.a + 8 + 4 * i) - 1) : Array(n).keys()), index = []; Array.from({ length: n }, (_, i) => i).sort((a, b) => time[a] - time[b] || a - b).forEach((s, i) => index[s] = i);
  // how phones note that the picture has to be turned, and an edit list, which hides pictures that are in the file. Players know only the first, and only for videos without a tag
  const head = find(trak, 'tkhd'), mat = head && head.a + (d[head.a] ? 52 : 40), x = head ? v.getInt32(mat) : 1, y = head ? v.getInt32(mat + 4) : 0, turned = !x && y > 0 ? 90 : !x && y < 0 ? 270 : x < 0 && !y ? 180 : 0;
  const elst = find(trak, 'edts', 'elst'), mvhd = find(moov, 'mvhd'), one = t / n, edits = []; if (elst) { const long = d[elst.a], big = i => u32(i) * 2 ** 32 + u32(i + 4), size = long ? 20 : 12, per = scale / u32(mvhd.a + (d[mvhd.a] ? 20 : 12)); for (let i = 0; i < u32(elst.a + 4); i++) { const p = elst.a + 8 + i * size, from = long ? v.getInt32(p + 8) * 2 ** 32 + u32(p + 12) : v.getInt32(p + 4), length = long ? big(p) : u32(p); if (from >= 0) edits.push({ from, to: length ? from + length * per : Infinity, usual: v.getInt32(p + size - 4) === 65536 }); } }
  const hidden = edits.length ? time.filter(t => !edits.some(e => t >= e.from - one / 2 && t + one / 2 < e.to)).length : 0, edited = hidden > 0 || edits.length > 1 || edits.some(e => !e.usual);
  // a group begins at a key frame when everything before it is also shown before it
  const samples = place.map((at, i) => ({ at, size: size[i], index: index[i], key: keys.has(i) })), groups = []; let high = -1, from = 0;
  samples.forEach((s, i) => { if (i && s.key && high === i - 1 && s.index === i) { groups.push({ first: from, end: i }); from = i; } high = Math.max(high, s.index); }); groups.push({ first: from, end: n });
  return { width: u16(entry.a + 24), height: u16(entry.a + 26), frames: n, rate: n * scale / t, steady, samples, groups, keys: groups.map(g => g.first), turned, edited, hidden, raw, comment: raw && text(raw), bytes: d.length, others: traks.length - 1, first: all.findIndex(b => b.name === 'moov') < all.findIndex(b => b.name === 'mdat'),
    kind: entry.name, codec: conf?.name === 'avcC' ? `avc1.${hex(conf.a + 1)}${hex(conf.a + 2)}${hex(conf.a + 3)}` : entry.name, description: conf && d.slice(conf.a, conf.b), data: s => d.subarray(s.at, s.at + s.size) };
}
/** The tag of a strip, or null when it is an ordinary video. Throws when it is damaged */
const tag = (s, T = root.Timeline) => s.raw && T.read(s.raw);
/** How an ordinary video plays: all of it, again and again */
const plain = (s, T = root.Timeline) => T.parse({ gertie: 1, fps: Math.max(1, Math.min(120, Math.round(s.rate))), loop: [0, s.frames] });

const VERT = `attribute vec2 a;varying vec2 p;void main(){p=vec2(a.x*.5+.5,.5-a.y*.5);gl_Position=vec4(a,0,1);}`;
const FRAG = `precision highp float;varying vec2 p;uniform sampler2D t;uniform vec4 c,m;uniform vec2 h;uniform float on;
vec2 inside(vec4 r){return clamp(r.xy+p*r.zw,r.xy+h,r.xy+r.zw-h);}
void main(){float s=on<.5?1.:clamp((texture2D(t,inside(m)).g-.01)/.98,0.,1.);gl_FragColor=vec4(texture2D(t,inside(c)).rgb*s,s);}`;

/** Plays one film. on: { ready, timeline, clip, cue, end, frame, error }. The clock waits when a picture is late, so none is ever left out unnoticed */
class Screen {
  constructor(canvas, on = {}) {
    this.canvas = canvas; this.on = on; this.speed = 1; this.t = 0; this.going = false; this.line = []; this.free = []; this.byId = new Map(); this.words = []; this.id = 0; this.late = 0;
    const g = this.g = canvas.getContext('webgl', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true }); if (!g) bad('this browser has no WebGL');
    const p = g.createProgram(); for (const [k, s] of [[g.VERTEX_SHADER, VERT], [g.FRAGMENT_SHADER, FRAG]]) { const x = g.createShader(k); g.shaderSource(x, s); g.compileShader(x); g.attachShader(p, x); } g.linkProgram(p); g.useProgram(p);
    g.bindBuffer(g.ARRAY_BUFFER, g.createBuffer()); g.bufferData(g.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), g.STATIC_DRAW); g.enableVertexAttribArray(0); g.bindAttribLocation(p, 0, 'a'); g.linkProgram(p); g.useProgram(p); g.vertexAttribPointer(0, 2, g.FLOAT, false, 0, 0); this.at = n => g.getUniformLocation(p, n);
    const tick = now => { if (this.dead) return; this.beat(now); this.raf = requestAnimationFrame(tick); }; this.raf = requestAnimationFrame(tick);
  }
  /** bytes: the whole mp4. The first picture is shown; run(true) starts it */
  load(bytes, timeline = 'main', random) {
    if (typeof VideoDecoder === 'undefined') bad('this browser cannot decode single pictures. Chrome, Edge, Safari 16.4 and Firefox 130 can, on https or from a file');
    const s = this.strip = strip(bytes); this.tag = tag(s) || plain(s); root.Timeline.check(this.tag, s.frames, s.keys, s.width, s.height);
    const c = this.tag.color || [0, 0, s.width, s.height], m = this.tag.mask, r = a => [a[0] / s.width, a[1] / s.height, a[2] / s.width, a[3] / s.height], g = this.g; this.canvas.width = c[2]; this.canvas.height = c[3]; g.viewport(0, 0, c[2], c[3]);
    g.uniform4fv(this.at('c'), r(c)); g.uniform4fv(this.at('m'), m ? r(m) : [0, 0, 1, 1]); g.uniform2f(this.at('h'), .5 / s.width, .5 / s.height); g.uniform1f(this.at('on'), m ? 1 : 0);
    this.cues = new Map(); for (const k in this.tag.cues) for (const f of this.tag.cues[k]) this.cues.set(f, [...(this.cues.get(f) || []), k]);
    this.head = new root.Timeline.Playhead(this.tag, timeline, random); this.open(); this.fill();
  }
  open() { try { this.decoder?.close(); } catch {} this.byId.clear(); this.decoder = new VideoDecoder({ output: f => this.came(f), error: e => { this.going = false; this.on.error?.(e); } }); this.decoder.configure({ codec: this.strip.codec, description: this.strip.description, codedWidth: this.strip.width, codedHeight: this.strip.height, optimizeForLatency: true }); }
  run(on) { this.going = on; }
  get over() { return !!this.ended; }
  /** Another timeline: when the clip that is playing has ended, or at once */
  play(name, now = false) {
    if (!Object.hasOwn(this.tag.timelines, name)) return false;
    const e = this.shown, wait = !now && e && this.t < e.pass.end - 1e-6 && !this.ended, cut = wait ? e.pass.end : this.t;
    for (const x of this.line) if (!(wait && x.pass === e.pass)) this.drop(x); this.line = this.line.filter(x => !x.gone); this.words = this.words.filter(w => w[0] < cut - 1e-6);
    if (!(wait && this.pass === e.pass)) this.pass = null; this.laid = cut; this.last = this.ended = this.told = false; this.flushed = false; this.head.start(name); this.fill(); return true;
  }
  /** One frame, standing still */
  still(frame) { this.going = false; for (const x of this.line) this.drop(x); this.line = []; const g = this.strip.groups.find(g => frame >= g.first && frame < g.end); this.pass = { clip: null, from: g.first, to: g.end, i: g.first, at: this.t, d: 0, end: this.t, only: frame }; this.last = true; this.flushed = false; this.fill(); }
  drop(x) { x.gone = true; if (x.tex) { this.free.push(x.tex); x.tex = null; } }
  fill() {
    const AHEAD = 2; let quiet = 0; // seconds. A timeline may do nothing but wait, for ever
    // so many pictures ahead. More when the decoder gives nothing back, some hold on to a few
    while (this.line.length < (this.starved > 6 ? 48 : 14)) {
      let p = this.pass;
      if (!p || p.i >= p.to) {
        if (this.last || this.head.over) { this.last = true; if (!this.flushed) { this.flushed = true; this.decoder.flush().catch(() => {}); } return; }
        // far enough ahead. What the decoder still holds comes out first. Before the first picture there is no clock, so then it goes on to that one
        if (quiet > 999 || (this.laid || 0) > this.t + AHEAD && (this.shown || this.line.length || this.waited > 999)) { if (!this.flushed) { this.flushed = true; this.decoder.flush().catch(() => {}); } if (!this.shown && !this.line.length && !this.byId.size) this.stand(); return; }
        const r = this.head.next(), at = this.laid || 0; if (!r) { this.last = true; continue; }
        if (r.hold != null) { this.laid = at + r.hold; if (r.first) this.words.push([at, r.timeline]); this.waited = (this.waited || 0) + 1; quiet++; continue; }
        const d = 1 / (this.tag.fps * r.speed); p = this.pass = { clip: r.clip, timeline: r.timeline, first: r.first, from: r.from, to: r.to, i: r.from, at, d, end: at + (r.to - r.from) * d }; this.waited = 0; this.laid = p.end;
      }
      this.feed(p);
    }
  }
  /** The next picture of a pass goes to the decoder */
  feed(p) {
    const s = this.strip.samples[p.i++], x = { pass: p, frame: s.index, at: p.at + (s.index - p.from) * p.d, id: ++this.id }; this.byId.set(x.id, x);
    if (p.only == null) { let k = this.line.length; while (k && this.line[k - 1].at > x.at + 1e-9) k--; this.line.splice(k, 0, x); } else if (s.index === p.only) this.line.push(x); else x.gone = true;
    this.decoder.decode(new EncodedVideoChunk({ type: s.key ? 'key' : 'delta', timestamp: x.id * 1000, data: this.strip.data(s) })); this.flushed = false;
  }
  /** A film that begins with waiting and never comes to a clip shows the picture that stands for it */
  stand() { const f = root.Timeline.still(this.tag, this.head.name), g = this.strip.groups.find(g => f >= g.first && f < g.end), p = this.pass = { clip: null, from: g.first, to: g.end, i: g.first, at: this.t, d: 0, end: this.t, only: f }; while (p.i < p.to) this.feed(p); this.flushed = true; this.decoder.flush().catch(() => {}); }
  /** Timelines that begin with waiting: the word is said when their time has come */
  say(t) { while (this.words.length && this.words[0][0] <= t + 1e-6) this.on.timeline?.(this.words.shift()[1]); }
  came(f) {
    const x = this.byId.get(Math.round(f.timestamp / 1000)); this.byId.delete(x?.id); if (!x || x.gone) return f.close();
    const g = this.g, t = x.tex = this.free.pop() || g.createTexture(); g.bindTexture(g.TEXTURE_2D, t); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, f); for (const [k, v] of [[g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE], [g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR]]) g.texParameteri(g.TEXTURE_2D, k, v); f.close();
  }
  beat(now) {
    const dt = Math.min(.1, (now - (this.was ?? now)) / 1000) * this.speed; this.was = now; if (!this.strip) return;
    let t = this.t + (this.going && this.shown ? dt : 0), show = null, waits = false;
    while (this.line.length) { const x = this.line[0]; if (x.at > t + 1e-6 && (this.shown || show)) break; if (!x.tex) { if (this.shown && this.going && x.at < t) { this.late++; t = Math.max(this.t, x.at); } waits = true; break; } this.line.shift(); if (show) this.drop(show); show = x; this.meet(x); if (!this.going) break; }
    this.starved = waits ? (this.starved || 0) + 1 : 0; this.t = t; if (show) { if (this.shown) this.drop(this.shown); this.shown = show; this.draw(); if (!this.ready) { this.ready = true; this.on.ready?.(); } }
    if (this.shown) this.say(t); this.fill(); if (this.last && !this.line.length && !this.ended && this.shown && t >= Math.max(this.shown.pass.end, this.laid || 0) && this.going) { this.ended = true; this.on.end?.(this.shown.pass.timeline); }
  }
  meet(x) { const p = x.pass; if (p.only != null) return; this.say(x.at); if (x.frame === p.from) { if (p.first) this.on.timeline?.(p.timeline); this.on.clip?.(p.clip); } this.on.frame?.(x.frame, x.at, p); for (const c of this.cues.get(x.frame) || []) this.on.cue?.(c); }
  draw() { const g = this.g; g.clearColor(0, 0, 0, 0); g.clear(g.COLOR_BUFFER_BIT); g.bindTexture(g.TEXTURE_2D, this.shown.tex); g.drawArrays(g.TRIANGLES, 0, 3); }
  close() { this.dead = true; cancelAnimationFrame(this.raf); try { this.decoder?.close(); } catch {} this.g.getExtension('WEBGL_lose_context')?.loseContext(); }
}

const api = { strip, tag, plain, Screen };
if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.Film = api;
})(typeof window === 'undefined' ? globalThis : window);
