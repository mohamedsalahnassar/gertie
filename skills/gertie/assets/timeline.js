/* The timeline of a film: checks a tag and says what plays next. Used by the tool and by the page that tries films.
   The players for iOS and Android do exactly the same, and ios/Tests/GertieTests/Films/timelines.json holds them to it. */
(function (root) {
const FOREVER = Infinity, LIMITS = { clips: 256, timelines: 64, steps: 2000, deep: 8, times: 1e6, speed: [.1, 4], hold: 3600, cues: 256, bytes: 65536, nested: 24 };
const NAME = /^[A-Za-z][A-Za-z0-9_-]{0,63}$/, KINDS = ['play', 'repeat', 'pick', 'hold', 'go'], TAKES = { times: ['play', 'repeat'], speed: ['play'] };
const bad = m => { throw Error(m); };
const whole = (v, what, lo = 0, hi = 1e8) => Number.isInteger(v) && v >= lo && v <= hi ? v : bad(what);
const isMap = v => v && typeof v === 'object' && !Array.isArray(v), map = () => Object.create(null); // without a prototype, because names are its keys and "constructor" is a good name
const shallow = (v, d = 0) => { if (d > LIMITS.nested) bad('not readable'); if (v && typeof v === 'object') for (const x of Object.values(v)) shallow(x, d + 1); };
/** Only waiting, whatever chance decides */
const idle = s => !!s.hold || !!(s.repeat || s.pick)?.every(idle);

/** The tag in the bytes of a comment, or null when the comment is something else. One that begins as a tag and is damaged, too long or not UTF-8 is an error, never a plain video */
function read(bytes) {
  const start = Array.from(bytes.subarray(0, LIMITS.bytes + 1), c => String.fromCharCode(c)).join(''); if (!/^[ \t\r\n]*\{/.test(start) || !start.includes('"gertie"')) return null;
  if (bytes.length > LIMITS.bytes) bad('not readable: longer than ' + LIMITS.bytes + ' bytes'); let s; try { s = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(bytes); } catch { bad('not readable: not UTF-8'); } return parse(s);
}

/** Reads a tag of version 1 or 2. Throws when a player would refuse it */
function parse(o) {
  if (typeof o === 'string') { if (new TextEncoder().encode(o).length > LIMITS.bytes) bad('not readable'); try { o = JSON.parse(o); } catch { bad('not readable'); } }
  if (!isMap(o)) bad('not readable'); shallow(o);
  if (whole(o.gertie, 'gertie') !== 1 && o.gertie !== 2) bad('made for a newer version: ' + o.gertie);
  const t = { version: o.gertie, fps: whole(o.fps, 'fps', 1, 120), clips: map(), timelines: map(), cues: map(), stills: map(), color: null, mask: null, ink: ['light', 'dark'].includes(o.ink) ? o.ink : null };
  for (const k of ['color', 'mask']) if (o[k] != null) { const a = o[k]; if (!Array.isArray(a) || a.length !== 4) bad(k); a.forEach((v, i) => whole(v, k, i > 1 ? 1 : 0, 8192)); t[k] = a; }
  if (t.mask) { const [x, y, w, h] = t.mask, c = t.color; if (!c) bad('a mask without color'); if (x < c[0] + c[2] && c[0] < x + w && y < c[1] + c[3] && c[1] < y + h) bad('mask and color overlap'); }
  const named = (o, what) => { for (const k of Object.keys(o)) if (!NAME.test(k)) bad(`the name "${k.slice(0, 80)}" in ${what}: letters, digits, - and _, a letter first, 64 at most`); return o; };
  const span = (a, k) => { if (!Array.isArray(a) || a.length !== 2) bad(k); whole(a[0], k); whole(a[1], k); if (a[0] >= a[1]) bad(k); return a; };
  if (o.gertie === 1) {
    for (const k of ['intro', 'loop']) if (o[k] != null) t.clips[k] = span(o[k], k);
    if (!t.clips.intro && !t.clips.loop) bad('neither intro nor loop');
    t.timelines.main = [t.clips.intro && { play: 'intro', times: [1, 1], speed: 1 }, t.clips.loop && { play: 'loop', times: [FOREVER, FOREVER], speed: 1 }].filter(Boolean);
    return t;
  }
  if (!isMap(o.clips) || !Object.keys(o.clips).length || Object.keys(o.clips).length > LIMITS.clips) bad('clips'); named(o.clips, 'clips');
  for (const k in o.clips) t.clips[k] = span(o.clips[k], 'clip ' + k);
  const names = isMap(o.timelines) ? Object.keys(o.timelines) : []; if (!names.includes('main')) bad('no timeline called main'); if (names.length > LIMITS.timelines) bad('timelines'); named(o.timelines, 'timelines');
  let n = 0, id = 0;
  const times = (v, or, k) => v == null ? [or, or] : v === 'forever' ? [FOREVER, FOREVER] : Array.isArray(v) ? v.length === 2 && whole(v[0], k, 1, LIMITS.times) <= whole(v[1], k, 1, LIMITS.times) ? v : bad(k) : [whole(v, k, 1, LIMITS.times), v];
  const seconds = (v, k) => { const a = Array.isArray(v) ? v : [v, v]; if (a.length !== 2 || a.some(x => typeof x !== 'number' || !(x >= 0 && x <= LIMITS.hold)) || a[0] > a[1]) bad(k); return a; };
  const list = (a, where, deep) => { if (!Array.isArray(a) || !a.length) bad(where + ' is empty'); if (deep > LIMITS.deep) bad(where + ' is nested too deeply'); return a.map(s => step(s, where, deep)); };
  const step = (s, where, deep) => {
    if (++n > LIMITS.steps) bad('too many steps'); if (typeof s === 'string') s = { play: s }; if (!isMap(s)) bad('a step of ' + where);
    const kind = KINDS.filter(k => Object.hasOwn(s, k)); if (kind.length !== 1) bad('a step of ' + where);
    for (const k in TAKES) if (Object.hasOwn(s, k) && (s[k] === null || !TAKES[k].includes(kind[0]))) bad(`${k} in ${where}: ${s[k] === null ? 'it is null' : `only ${TAKES[k].join(' and ')} can have it`}`);
    if (kind[0] === 'play') { if (!(typeof s.play === 'string' && Object.hasOwn(t.clips, s.play))) bad(where + ' plays an unknown clip'); const v = s.speed ?? 1; if (typeof v !== 'number' || !(v >= LIMITS.speed[0] && v <= LIMITS.speed[1])) bad('speed in ' + where); return { play: s.play, times: times(s.times, 1, 'times in ' + where), speed: v }; }
    if (kind[0] === 'repeat') { const r = { repeat: list(s.repeat, where, deep + 1), times: times(s.times, FOREVER, 'times in ' + where) }; r.stuck = r.times[0] === FOREVER && r.repeat.every(idle); return r; } // stuck: one wait without end
    if (kind[0] === 'pick') return { pick: list(s.pick, where, deep + 1), id: id++ };
    if (kind[0] === 'hold') return { hold: seconds(s.hold, 'hold in ' + where) };
    if (!names.includes(s.go)) bad(where + ' goes to an unknown timeline'); return { go: s.go };
  };
  for (const k of names) t.timelines[k] = list(o.timelines[k], k, 1);
  if (o.cues != null) { if (!isMap(o.cues) || Object.keys(o.cues).length > LIMITS.cues) bad('cues'); named(o.cues, 'cues'); for (const k in o.cues) { const a = [].concat(o.cues[k]); if (!a.length || a.length > LIMITS.cues) bad('cue ' + k); t.cues[k] = a.map(v => whole(v, 'cue ' + k)); } }
  if (o.stills != null) { if (!isMap(o.stills)) bad('stills'); for (const k in o.stills) { if (!names.includes(k)) bad('a still for an unknown timeline'); t.stills[k] = whole(o.stills[k], 'still ' + k); } }
  return t;
}

/** The tag may only name frames that are there, and clips have to begin at a key frame and end before one, or at the end.
    keys: the frames at which a group begins, in order. n: how many frames there are */
function check(t, n, keys, width, height) {
  const at = new Set([...keys, n]);
  for (const k in t.clips) { const [a, b] = t.clips[k]; if (b > n) bad('frames that are not there'); if (!at.has(a) || !at.has(b)) bad(`clip ${k} is cut where there is no key frame`); }
  for (const v of [...Object.values(t.cues).flat(), ...Object.values(t.stills)]) if (v >= n) bad('frames that are not there');
  for (const r of [t.color, t.mask]) if (r && (r[0] + r[2] > width || r[1] + r[3] > height)) bad('pixels that are not there');
}

/** Follows a timeline. next() gives { clip, from, to, speed } or { hold: seconds }, Infinity for a wait without end, with `timeline` and `first` when a timeline has just begun; null at the end */
class Playhead {
  constructor(tag, name = 'main', random = Math.random) { this.tag = tag; this.random = random; this.last = map(); this.start(name); }
  start(name) { this.name = name; this.first = true; this.stack = [{ steps: this.tag.timelines[name], i: 0, left: 1 }]; this.over = false; }
  count([a, b]) { return a === b ? a : a + Math.min(b - a, Math.floor(this.random() * (b - a + 1))); }
  next() {
    for (let quiet = 0; quiet < 1000; quiet++) { // a timeline that never shows anything ends here
      const f = this.stack.at(-1); if (!f) break;
      if (f.i >= f.steps.length) { f.left--; if (f.left > 0) f.i = 0; else this.stack.pop(); continue; }
      const s = f.steps[f.i];
      if (f.play) { f.i++; const [from, to] = this.tag.clips[s.play]; return this.out({ clip: s.play, from, to, speed: s.speed }); }
      if (s.stuck) return this.out({ hold: FOREVER }); // and the same again, whoever asks
      f.i++; this.enter(s); if (s.hold && this.waits != null) { const h = this.waits; this.waits = null; if (h > 0) return this.out({ hold: h }); }
    }
    this.over = true; this.stack = []; return null;
  }
  enter(s) {
    if (s.play) this.stack.push({ steps: [s], i: 0, left: this.count(s.times), play: true });
    else if (s.repeat) this.stack.push({ steps: s.repeat, i: 0, left: this.count(s.times) });
    else if (s.pick) { const n = s.pick.length, l = this.last[s.id]; let k = 0; if (n > 1) { const m = l == null ? n : n - 1; k = Math.min(m - 1, Math.floor(this.random() * m)); if (l != null && k >= l) k++; } this.last[s.id] = k; this.stack.push({ steps: [s.pick[k]], i: 0, left: 1 }); }
    else if (s.hold) this.waits = s.hold[0] === s.hold[1] ? s.hold[0] : s.hold[0] + this.random() * (s.hold[1] - s.hold[0]);
    else if (s.go) this.start(s.go);
  }
  out(r) { r.timeline = this.name; r.first = this.first; this.first = false; return r; }
}

/** The frame that stands for a timeline when nothing should move: what the file says, or the beginning of its first endless loop, or its last frame. Where it waits without end, the picture that stands there */
function still(t, name = 'main') {
  if (name in t.stills) return t.stills[name];
  const endless = s => s.times && s.times[0] === FOREVER, least = Math.min(...Object.values(t.clips).map(c => c[0])), first = l => { for (const s of l) { if (s.stuck) return last ?? least; if (s.play) return t.clips[s.play][0]; const r = first(s.repeat || s.pick || []); if (r != null) return r; } return null; };
  const seen = new Set(); let last = null;
  const walk = name => {
    if (seen.has(name)) return null; seen.add(name); if (name in t.stills) return t.stills[name];
    const go = l => { for (const s of l) { if (s.stuck) return last ?? least; if (endless(s)) { const r = s.play ? t.clips[s.play][0] : first(s.repeat); if (r != null) return r; } if (s.play) last = t.clips[s.play][1] - 1; else if (s.go) return walk(s.go); else if (s.repeat || s.pick) { const r = go(s.repeat || s.pick.slice(0, 1)); if (r != null) return r; } } return null; };
    return go(t.timelines[name]);
  };
  const f = walk(name); return f ?? last ?? least;
}

/** How long a timeline takes at least, in seconds: the lower end of every range, and the first of every choice. Infinity when it does not end by itself */
function lasts(t, name = 'main') {
  const seen = new Set([name]); let over = false;
  const walk = l => { let sum = 0; for (const s of l) { if (over) break;
    if (s.play) { const [a, b] = t.clips[s.play]; sum += (b - a) / (t.fps * s.speed) * s.times[0]; over = s.times[0] === FOREVER; }
    else if (s.repeat) { const one = walk(s.repeat); if (over) sum += one; else if (s.times[0] === FOREVER) { sum = FOREVER; over = true; } else sum += one * s.times[0]; }
    else if (s.pick) sum += walk([s.pick[0]]); else if (s.hold) sum += s.hold[0]; else { sum += seen.has(s.go) ? FOREVER : (seen.add(s.go), walk(t.timelines[s.go])); over = true; }
  } return sum; };
  return walk(t.timelines[name]);
}

/** inside: every pair of clips that can follow one another in the timelines, also a clip and itself. heads: the clips each timeline can begin with.
    Walks as a player does: past waits, through "go", round every repeat, into every pick but not twice the same way. What no player reaches is not in it */
function joins(t) {
  let id = 0; const tops = map(), tree = (steps, up) => { const l = { id: id++, steps, up }; l.inner = steps.map((s, i) => (s.repeat ? [s.repeat] : s.pick ? s.pick.map(x => [x]) : []).map((x, n) => tree(x, { l, i, s, n }))); return l; };
  for (const k in t.timelines) tops[k] = tree(t.timelines[k], null);
  const key = ([l, i]) => l.id + ' ' + i;
  // the places of the clips that can be shown next, seen from a place
  const next = from => {
    // [list, step, what the picks on the way chose last]: a place inside a pick knows which way it came
    const seen = new Set(), out = [], came = {}, todo = [[...from, came]]; for (let u = from[0].up; u; u = u.l.up) if (u.s.pick) came[u.s.id] ??= u.n;
    for (let p; p = todo.pop();) {
      const [l, i, w] = p, s = l.steps[i], k = key(p) + JSON.stringify(w); if (seen.has(k)) continue; seen.add(k);
      if (!s) { if (!l.up) continue; const u = l.up; if (u.s.repeat && u.s.times[1] > 1) todo.push([l, 0, w]); if (!u.s.repeat || u.s.times[0] !== FOREVER) todo.push([u.l, u.i + 1, w]); }
      else if (s.play) out.push([l, i]); else if (s.go) todo.push([tops[s.go], 0, w]); else if (s.hold) todo.push([l, i + 1, w]); else l.inner[i].forEach((x, n) => { if (s.repeat) todo.push([x, 0, w]); else if (n !== w[s.id] || s.pick.length < 2) todo.push([x, 0, { ...w, [s.id]: n }]); });
    }
    return out;
  };
  const clip = ([l, i]) => l.steps[i].play, pairs = new Map(), add = (a, b) => pairs.set(a + '\u0000' + b, [a, b]), heads = map(), done = new Set(), todo = [];
  for (const k in tops) { const h = next([tops[k], 0]); heads[k] = new Set(h.map(clip)); todo.push(...h); }
  for (let p; p = todo.pop();) {
    if (done.has(key(p))) continue; done.add(key(p)); const [l, i] = p, s = l.steps[i];
    if (s.times[1] > 1) add(s.play, s.play); if (s.times[0] === FOREVER) continue;
    for (const q of next([l, i + 1])) { add(s.play, clip(q)); todo.push(q); }
  }
  return { inside: [...pairs.values()], heads };
}

/** A timeline in words, for people and agents */
const words = l => l.map(s => { const n = s.times && (s.times[0] === FOREVER ? ' forever' : s.times[0] === s.times[1] ? s.times[0] > 1 ? ` ${s.times[0]} times` : '' : ` ${s.times[0]} to ${s.times[1]} times`), v = a => a[0] === a[1] ? a[0] + ' s' : `${a[0]} to ${a[1]} s`; return s.play ? s.play + n + (s.speed !== 1 ? ` at speed ${s.speed}` : '') : s.repeat ? `(${words(s.repeat)})${n}` : s.pick ? `one of (${s.pick.map(x => words([x])).join(' | ')})` : s.hold ? `hold ${v(s.hold)}` : `go to ${s.go}`; }).join(', ');

const api = { NAME, KINDS, TAKES, read, parse, check, Playhead, still, lasts, joins, words };
if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.Timeline = api;
})(typeof window === 'undefined' ? globalThis : window);
