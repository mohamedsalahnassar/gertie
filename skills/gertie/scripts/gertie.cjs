#!/usr/bin/env node
/* Makes, changes, checks and tags Gertie films: mp4 files that say themselves in which order their clips play, with transparency.
   Run it anywhere inside a project. Needs Node 18 and ffmpeg; Google Chrome only to draw.

     node gertie.cjs start                      begins a films/ folder here
     node gertie.cjs doctor                     is everything there that is needed
     node gertie.cjs list                       the films, their variants and how they play

   Drawn films: a recipe in films/recipes.json and a scene in films/scenes
     node gertie.cjs look <name> [variant]      a contact sheet of every clip and every join, before anything is made. Seconds
          --clip=wave                           only this clip, with more pictures and larger. --cells=24 how many
          --over=dark|light|photo|check|#rrggbb what lies behind. Default: some of each
                                                Joins are judged as "make" does, a little stricter
     node gertie.cjs make <name|all> [variants] the mp4 files. variants: a name, a step, 1-30, or a list with commas. Default: all of them
          --again                               also what has not changed. --jobs=2 films at a time. --anyway keeps a film with faults
                                                Size: a higher "quality" makes it smaller; "grain" makes it several times larger

   Films from elsewhere
     node gertie.cjs bring <source> <name>      any video, gif, or folder of png or jpg files (or frames/%04d.png). Transparency is kept, that of Apple's HEVC too (ffmpeg 8)
          --clips=... --timelines=...           JSON, or a file with it. A clip is [from, to] in frames, the end not included, or a number of seconds, one after another
          --cues=... --stills=...               {"pop":12} in frames, or {"pop":["hello",0.4]}: seconds into a clip
          --loops | --close | --once            instead of clips: it loops already | make a loop of it with a soft change | play once and stay
          --size=720x720 --fps=30               pixels and pictures a second. Default: those of the source
          --fade=140-198                        fade out between these rows, in pixels. --mask=below|beside, --ink=light|dark, --quality=22, --title=, --note=
     node gertie.cjs tag <file.mp4>             changes how a film plays: --clips, --timelines, --cues, --stills as above, --ink, --color=x,y,w,h, --mask=x,y,w,h, or --tag= for all of it.
                                                Pictures are copied, and encoded again only when a clip begins where there is no key frame, or with --again. --out=other.mp4

   Looking and checking
     node gertie.cjs info <file.mp4>            what is in a file, how it plays in words, and whether players can follow it. --json
     node gertie.cjs check [names or files]     tests finished films: the file, the tag, and every join its timelines can reach
     node gertie.cjs sheet <name or file.mp4>   the contact sheet of a finished film. --clip, --cells, --over as in look, --out=sheet.png
     node gertie.cjs poster <name or file.mp4>  one picture as png, with its transparency. --at=idle:1.5 or a frame, --timeline=rest, --out=poster.png
     node gertie.cjs page                       rebuilds films.json and films/index.html, where all films can be tried

   Exit code 0: fine. 1: a fault. Notes never fail. Files are described in references/format.md, recipes and scenes in references/scenes.md. */
const fs = require('fs'), path = require('path'), os = require('os'), http = require('http'), crypto = require('crypto'), { execFileSync } = require('child_process'), chrome = require('./chrome.cjs'), M = require('./media.cjs'), { Timeline, Film } = M;

const KIT = path.join(__dirname, '..'), ASSETS = path.join(KIT, 'assets'), RECIPE = 2; // goes up when the same recipe gives another film
const read = f => fs.readFileSync(f, 'utf8'), json = f => JSON.parse(read(f)), die = m => { throw Object.assign(Error(m), { plain: true }); }, sha = d => crypto.createHash('sha256').update(d).digest('hex'), some = (n, s) => `${n} ${s}${n === 1 ? '' : 's'}`;
const argv = process.argv.slice(2), flags = Object.fromEntries(argv.filter(a => a.startsWith('--')).map(a => { const [k, ...v] = a.slice(2).split('='); return [k, v.length ? v.join('=') : true]; })), [cmd, ...args] = argv.filter(a => !a.startsWith('--')), num = v => +(+v).toFixed(2);

// ---- the project: the nearest folder above that has films/recipes.json
let ROOT = process.cwd(); while (!fs.existsSync(path.join(ROOT, 'films/recipes.json'))) { const up = path.dirname(ROOT); if (up === ROOT) { ROOT = null; break; } ROOT = up; }
const DIR = path.join(ROOT || process.cwd(), 'films'), LIST = path.join(DIR, 'films.json'), at = (...p) => path.join(DIR, ...p); let BOOK = { films: {} };
function project() {
  if (!ROOT) die('there is no films/recipes.json here or above. Run "node gertie.cjs start" in the project folder to begin');
  for (const d of ['files', 'posters', 'scenes', 'art', 'look']) fs.mkdirSync(at(d), { recursive: true });
  try { BOOK = json(at('recipes.json')); } catch (e) { die('films/recipes.json is not JSON: ' + e.message); } BOOK.films ||= {}; const m = foreign(BOOK, ['films', 'defaults', 'scripts'], 'a part of films/recipes.json'); if (m) die(m);
}
const manifest = () => { try { return json(LIST).films || []; } catch { return []; } };
const has = n => { try { execFileSync(n, ['-version'], { stdio: 'ignore' }); return true; } catch { return false; } };
const need = () => { for (const n of ['ffmpeg', 'ffprobe']) if (!has(n)) die(n + ' was not found. Install ffmpeg: "brew install ffmpeg" on macOS, "apt install ffmpeg" on Debian and Ubuntu, "winget install ffmpeg" on Windows'); };

// ---- clips and timelines, the same for recipes, bring and tag
const { NAME } = Timeline, isMap = v => v && typeof v === 'object' && !Array.isArray(v);
/** A setting that is JSON on the command line, or the name of a file with it */
function given(k) { const v = flags[k]; if (v === undefined) return undefined; if (v === true) die(`--${k}= wants JSON or the name of a file with JSON`); const file = !/^\s*[[{]/.test(v); if (file && !fs.existsSync(v)) die(`--${k}: there is no file ${v}, and it is not JSON`); try { const o = JSON.parse(file ? read(v) : v); return file && isMap(o) && isMap(o[k]) ? o[k] : o; } catch (e) { die(`--${k} is not JSON: ${e.message}. In a shell put it in single quotes`); } }
/** Clips to frames. A number: that many seconds, one after another. A pair: frames */
function framesOf(clips, fps) {
  if (!isMap(clips) || !Object.keys(clips).length) die('clips is a list with names: {"hello":2,"idle":4} in seconds, one after another, or {"hello":[0,60]} in frames'); let end = 0; const o = Object.create(null);
  for (const [k, v] of Object.entries(clips)) {
    if (!NAME.test(k)) die(`"${k}" cannot be the name of a clip. Use letters, digits, - and _, a letter first, 64 at most`);
    if (typeof v === 'number') { const n = Math.round(v * fps); if (!(n >= 1)) die(`clip ${k} is ${v} s long. One picture is ${num(1 / fps)} s`); o[k] = [end, end + n]; end += n; }
    else if (Array.isArray(v) && v.length === 2 && v.every(Number.isInteger) && v[0] >= 0 && v[0] < v[1]) { o[k] = v; end = v[1]; } else die(`clip ${k} is a number of seconds, or [from, to] in whole frames, the end not included`);
  }
  return o;
}
/** Moments to frames: 12, [12, 40], ["hello", 0.4] or a list of those */
function moments(v, clips, fps, what) {
  const one = m => { if (Number.isInteger(m)) return m; if (Array.isArray(m) && typeof m[0] === 'string' && typeof (m[1] ?? 0) === 'number') { const c = Object.hasOwn(clips, m[0]) && clips[m[0]]; if (!c) die(`${what}: there is no clip called "${m[0]}"`); const f = c[0] + Math.round((m[1] ?? 0) * fps); if (f < c[0] || f > c[1]) die(`${what}: ${m[1]} s is not inside ${m[0]}, which is ${num((c[1] - c[0]) / fps)} s long`); return Math.min(f, c[1] - 1); } die(`${what} is a moment like ["hello", 0.4], the clip and the seconds into it, or a frame`); };
  return Array.isArray(v) && typeof v[0] !== 'string' ? v.map(one) : [one(v)];
}
const cuesOf = (o, clips, fps) => Object.fromEntries(Object.entries(o || {}).map(([k, v]) => [k, moments(v, clips, fps, 'cue ' + k)])), stillsOf = (o, clips, fps) => Object.fromEntries(Object.entries(o || {}).map(([k, v]) => [k, moments(v, clips, fps, 'still ' + k)[0]]));
/** Without timelines: every clip in its order, and the last one again and again */
const simple = clips => { const k = Object.keys(clips); return { main: [...k.slice(0, -1), { play: k.at(-1), times: 'forever' }] }; };
/** The word that was probably meant */
function likely(w, words) {
  // letters too many, missing, wrong, or two in the wrong order
  const far = (a, b) => { const d = [Array.from({ length: b.length + 1 }, (_, i) => i)]; for (let i = 1; i <= a.length; i++) { d.push([i]); for (let j = 1; j <= b.length; j++) d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1), i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1] ? d[i - 2][j - 2] + 1 : 1e9); } return d[a.length][b.length]; };
  const [best] = words.map(x => [far(w.toLowerCase(), x.toLowerCase()), x]).sort((a, b) => a[0] - b[0]); return best && best[0] <= Math.max(1, Math.floor(best[1].length / 3)) ? `. Did you mean "${best[1]}"?` : `. There is: ${words.join(', ')}`;
}
const foreign = (o, words, what) => { const k = isMap(o) && Object.keys(o).find(k => !words.includes(k)); return k ? `"${k}" is not ${what}${likely(k, words)}` : null; };
/** What players would pass over without a word, because a later version might know it. Here it is a typing mistake. null: nothing */
function strange(t) {
  if (!isMap(t)) return null; const step = (s, where) => { if (!isMap(s)) return null; const kind = Timeline.KINDS.find(k => Object.hasOwn(s, k)), more = Object.keys(Timeline.TAKES); // times and speed in the wrong place are refused by the players too, and with better words
    if (!kind) return foreign(s, [...Timeline.KINDS, ...more], `a kind of step, in ${where}`); return foreign(Object.fromEntries(Object.entries(s).filter(([k]) => k === kind || !Timeline.KINDS.includes(k) && !more.includes(k))), [kind, ...more.filter(k => Timeline.TAKES[k].includes(kind))], `a setting of a ${kind} step, in ${where}`) || (Array.isArray(s[kind]) && (kind === 'repeat' || kind === 'pick') ? list(s[kind], where) : null); }, list = (l, where) => { for (const s of Array.isArray(l) ? l : []) { const m = step(s, where); if (m) return m; } return null; };
  const top = foreign(t, ['gertie', 'fps', 'color', 'mask', 'ink', ...(t.gertie === 1 ? ['intro', 'loop'] : ['clips', 'timelines', 'cues', 'stills'])], 'a field of a tag'); if (top) return top;
  if (t.ink != null && !['light', 'dark'].includes(t.ink)) return 'ink is "light" or "dark"'; for (const k of isMap(t.timelines) ? Object.keys(t.timelines) : []) { const m = list(t.timelines[k], k); if (m) return m; } return null;
}
const understood = t => { const m = strange(JSON.parse(JSON.stringify(t))); if (m) die(m); try { return Timeline.parse(JSON.parse(JSON.stringify(t))); } catch (e) { die(`this tag would be refused: ${e.message}. Clips: ${Object.keys(t.clips || {}).join(', ') || 'none'}. Timelines: ${Object.keys(t.timelines || {}).join(', ') || 'none'}`); } };
/** The tag as it is written: only what is needed */
const tagFor = (l, fps, clips, timelines, cues, stills, ink) => ({ gertie: 2, fps, ...(l.mask ? { color: l.color, mask: l.mask } : {}), ...(ink ? { ink } : {}), clips, timelines, ...(Object.keys(cues || {}).length ? { cues } : {}), ...(Object.keys(stills || {}).length ? { stills } : {}) });

// ---- recipes
const KNOWN = 'title note scene params colors size scale fps clips timelines cues stills beat opening loop pace clock samples grain camera grade fade mask maskAt seeThrough edge picture quality ink variants steps'.split(' ');
const film = name => Object.hasOwn(BOOK.films, name) ? BOOK.films[name] : die(`no recipe called "${name}". There are: ${Object.keys(BOOK.films).join(', ') || 'none yet'}`);
/** The variants of a film: names from "variants", or 1 to "steps", or just one without a name */
const variants = name => { const f = film(name); return f.steps ? [...Array.from({ length: f.steps }, (_, i) => String(i + 1)), ...Object.keys(f.variants || {})] : f.variants ? Object.keys(f.variants) : ['']; };
function wanted(name, list) {
  if (!list) return variants(name); const all = variants(name), out = [];
  for (const p of list.split(',')) { const m = p.match(/^(\d+)-(\d+)$/); for (const v of m ? Array.from({ length: Math.max(0, m[2] - m[1] + 1) }, (_, i) => String(+m[1] + i)) : [p]) all.includes(v) ? out.push(v) : die(`${name} has no variant "${v}". It has: ${all.filter(Boolean).join(', ') || 'none'}`); }
  return [...new Set(out)];
}
const gcd = (a, b) => b ? gcd(b, a % b) : a, idOf = (name, v) => v ? `${name}-${v}` : name;
const data = f => `data:image/${path.extname(f).slice(1).toLowerCase().replace('jpg', 'jpeg').replace('svg', 'svg+xml')};base64,` + fs.readFileSync(f).toString('base64');
function recipe(name, variant) {
  const f = film(name), extra = (f.variants || {})[variant] || {}, bad = m => die(`${idOf(name, variant)}: ${m}`), notes = [];
  for (const k of [...Object.keys(BOOK.defaults || {}), ...Object.keys(f), ...Object.keys(extra)]) if (!KNOWN.includes(k)) bad(`"${k}" is not a setting${likely(k, KNOWN)}. Numbers of your own go into "params"`);
  const r = { size: [240, 240], scale: 3, fps: 30, pace: 1, clock: 12, samples: 1, ...BOOK.defaults, ...f, ...extra, params: { ...(BOOK.defaults || {}).params, ...f.params, ...extra.params } }; delete r.variants; delete r.steps;
  for (const [k, l] of Object.entries({ fade: ['from', 'to'], camera: ['zoom', 'x', 'y'], grade: ['hue', 'saturation', 'brightness', 'contrast'] })) { const m = foreign(r[k], l, `a setting of ${k}`); if (m) bad(m); }
  if (!Array.isArray(r.size) || r.size.length !== 2 || !r.size.every(v => v > 0) || !(r.scale > 0)) bad('size is [width, height] in points, and scale the pixels to a point');
  if (!Number.isInteger(r.fps) || r.fps < 1 || r.fps > 120) bad('fps is a whole number from 1 to 120'); const [W, H] = r.size, w = M.even(W * r.scale), h = M.even(H * r.scale);
  if (!Number.isInteger(r.samples) || r.samples < 1 || r.samples > 4) bad('samples goes from 1 to 4: 2 draws every pixel 2 x 2 times and takes the average, for smooth edges');
  if (Math.max(w, h) > 4096) bad(`${w} x ${h} pixels is more than video chips decode. Lower the scale`);
  if (r.colors && (!Array.isArray(r.colors) || r.colors.some(c => !/^#[0-9a-f]{6}$/i.test(c)))) bad('colors is a list of colours like "#1a2b3c"');
  if (r.edge && !/^#[0-9a-f]{6}$/i.test(r.edge)) bad('edge is a colour like "#1a2b3c"'); if (r.grain && !(r.grain >= 0 && r.grain <= 1)) bad('grain goes from 0 to 1'); if (!(r.pace > 0)) bad('pace is more than 0; 0.5 is half as fast');
  if (r.fade && !(r.fade.from >= 0 && r.fade.from < r.fade.to && r.fade.to <= H)) bad(`fade is false, or {"from":140,"to":198}: points from the top, 0 to ${H}`);
  if (r.maskAt && !['below', 'beside'].includes(r.maskAt)) bad('maskAt is "below" or "beside"'); if (r.ink && !['light', 'dark'].includes(r.ink)) bad('ink is "light" or "dark"');
  const z = r.camera?.zoom ?? 1; if (!(z >= 1 && z <= 3)) bad('camera.zoom goes from 1 to 3');
  if (!r.seeThrough && r.camera && (Math.abs(r.camera.x || 0) > W / 2 * (1 - 1 / z) + .01 || Math.abs(r.camera.y || 0) > H / 2 * (1 - 1 / z) + .01)) bad(`camera.x and y would show an empty edge. At zoom ${z} they can be up to ${(W / 2 * (1 - 1 / z)).toFixed(0)} and ${(H / 2 * (1 - 1 / z)).toFixed(0)}`);
  // clips
  const short = !r.clips; if (short) { if (!r.opening && !r.loop) bad('say how long it is: "clips": {"hello":2,"idle":4} in seconds, or "opening" and "loop"'); for (const k of ['opening', 'loop']) if (r[k] && !(r[k] > 0)) bad(k + ' is a number of seconds, or false'); }
  else if (r.opening || r.loop) bad('there is "clips", so "opening" and "loop" have no meaning. In a variant set the ones you do not want to false');
  const clips = framesOf(short ? { ...(r.opening ? { intro: r.opening } : {}), ...(r.loop ? { loop: r.loop } : {}) } : r.clips, r.fps), names = Object.keys(clips), first = names[0], long = k => clips[k][1] - clips[k][0];
  if (Object.values(r.clips || {}).some(v => typeof v !== 'number')) bad('clips of a recipe are seconds, in the order in which they lie in the film: {"hello":2,"idle":4}');
  const timelines = r.timelines || (short ? { main: [...(r.opening ? ['intro'] : []), ...(r.loop ? [{ play: 'loop', times: 'forever' }] : [])] } : simple(clips)), frames = Math.max(...Object.values(clips).map(c => c[1]));
  const masked = !!(r.seeThrough || r.fade || r.mask), l = M.layout(w, h, masked, r.maskAt), tag = tagFor(l, r.fps, clips, timelines, cuesOf(r.cues, clips, r.fps), stillsOf(r.stills, clips, r.fps), r.ink), T = understood(tag), J = Timeline.joins(T).inside;
  // the beat
  const itself = J.some(([a, b]) => a === first && b === first), beat = r.beat ? Math.round(r.beat * r.fps) : names.length > 1 ? names.slice(1).map(long).reduce(gcd) : itself ? long(first) : 0;
  if (r.beat !== undefined && !(r.beat > 0 && beat >= 1)) bad('beat is a number of seconds');
  if (beat && names.length > (short ? 2 : 1) && beat < r.fps) notes.push(`the beat is ${num(beat / r.fps)} s${r.beat ? '' : ', the longest that fits into every clip after the first'}. Every spin and sway has to make a whole round in it, so all of them are fast. Longer beats need clips whose lengths share one, such as 2, 4 and 6 s`);
  if (beat) for (const k of names) if (long(k) % beat && J.some(p => p[1] === k)) notes.push(`${k} is ${num(long(k) / r.fps)} s, no whole number of beats of ${num(beat / r.fps)} s: steady movements may jump or turn round where it begins`);
  const plan = { fps: r.fps, w, h, clips, beat, opens: !itself, runs: !J.some(p => p[1] === first) };
  if (r.grain >= .1) notes.push(`grain ${r.grain} costs many bytes, because fine noise looks new in every picture: 0.25 has made 11 MB of a film of 2.9 MB. Use it only where a soft dark gradient shows stripes`);
  // what the scene needs
  const file = f => { const p = path.resolve(DIR, f); return fs.existsSync(p) ? p : bad('there is no picture ' + p); }; if (r.scene === 'picture') { if (!r.picture) bad('a picture scene needs "picture": a file inside films/'); r.pictureData = data(file(r.picture)); } if (r.mask) r.maskData = data(file(r.mask));
  let own = null; if (r.scene !== 'picture') { if (!r.scene) bad('"scene" is missing: the name of a file in films/scenes'); const s = e => at('scenes', r.scene + e); own = fs.existsSync(s('.glsl')) ? { glsl: read(s('.glsl')) } : fs.existsSync(s('.js')) ? { js: read(s('.js')) } : (BOOK.scripts || []).length ? null : bad(`the scene "${r.scene}" is not in films/scenes. Write ${r.scene}.glsl or ${r.scene}.js there`); }
  // all that decides about the pictures, but not how they are played
  const { title, note, timelines: _t, cues: _c, stills: _s, ink: _i, clips: _l, opening: _o, loop: _p, beat: _b, ...looks } = r, made = sha(JSON.stringify([RECIPE, looks, plan, own, +variant || 0, shared()])).slice(0, 16);
  return { id: idOf(name, variant), name, variant, r, own, step: +variant || 0, plan, l, tag, T, frames, notes, made, title: (r.title || name) + (variant && !extra.title ? `, ${variant}` : ''), note: r.note || '' };
}
let sharedKey; const pics = () => fs.readdirSync(at('art')).filter(f => /\.(png|jpe?g|webp|svg)$/i.test(f)).sort(), shared = () => sharedKey ||= sha([...['kit.glsl', 'solid.glsl', 'gl.js', 'scene.js'].map(f => read(path.join(ASSETS, 'draw', f))), ...(BOOK.scripts || []).map(f => read(at(f))), ...pics().map(f => f + sha(fs.readFileSync(at('art', f))))].join('\0'));

// ---- drawing: Chrome draws, and sends every picture to a small server that only this machine can reach
async function studio() {
  const key = crypto.randomBytes(12).toString('hex'); let take = null;
  const server = http.createServer((q, s) => {
    if (q.method === 'GET' && q.url === `/${key}/`) return s.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html><title>Gertie</title>'); if (q.method !== 'POST' || !q.url.startsWith(`/${key}/`) || !take) return s.writeHead(404).end();
    const n = +q.url.split('/')[2], parts = []; q.on('data', d => parts.push(d)); q.on('end', () => take(n, Buffer.concat(parts)).then(() => s.writeHead(204).end(), () => s.writeHead(500).end()));
  }); await new Promise((y, n) => { server.on('error', n); server.listen(0, '127.0.0.1', y); });
  const base = `http://127.0.0.1:${server.address().port}/${key}/`; let p; const close = async () => { server.closeAllConnections?.(); server.close(); if (p) await p.close(); };
  try {
    p = await chrome.open(base); await p.call('g => { window.GLSL = g; }', { kit: read(path.join(ASSETS, 'draw/kit.glsl')), solid: read(path.join(ASSETS, 'draw/solid.glsl')) }); for (const f of ['gl.js', 'scene.js']) await p.run(read(path.join(ASSETS, 'draw', f)) + '\n;0');
    for (const f of BOOK.scripts || []) await p.run(read(at(f)) + '\n;0'); await p.call('a => SceneKit.load(a)', Object.fromEntries(pics().map(f => [path.parse(f).name, data(at('art', f))])));
  } catch (e) { await close(); throw e; }
  return { close,
    begin: async x => { x.cover = M.covers(x.l, x.r.fade, x.r.size[1], x.r.maskData && Buffer.from(await p.call('(a, w, h) => SceneKit.mask(a, w, h)', x.r.maskData, x.l.mask[2], x.l.mask[3]), 'base64')); await p.call('async (r, o, s, p) => { window.draw = await SceneKit.make(r, o, s, p); }', x.r, x.own, x.step, x.plan); },
    /** Each frame, in order, to give(rgba, frame). The page may be a few ahead */
    async draw(frames, give) {
      const early = new Map(); let i = 0, line = Promise.resolve(), broke = null;
      take = (n, b) => { early.set(n, b); line = line.then(async () => { while (!broke && early.has(frames[i])) { const f = frames[i++], b = early.get(f); early.delete(f); await give(b, f); } }).catch(e => { broke = e; }); return line.then(() => { if (broke) throw broke; }); };
      try { await p.call('(f, to) => SceneKit.send(draw, f, to)', frames, base); await line; } catch (e) { throw broke || e; } finally { take = null; } if (broke) throw broke;
    } };
}

// ---- checking
const MB = z => (z / 1e6).toFixed(z < 1e6 ? 2 : 1) + ' MB', where = d => `around ${Math.round(d.x * 100)}% from the left, ${Math.round(d.y * 100)}% from the top`;
const joinWords = j => j.all ? `${j.from} -> ${j.to} jumps: the whole picture changes by ${num(j.whole)} of 255, the pictures around it by ${num(j.near.whole)}` : `${j.from} -> ${j.to} jumps: ${num(j.spot)} of 255 ${where(j)}, the pictures around it change by ${num(j.near.spot)}`;
/** How a picture that is turned, or cut by an edit list, is told. null: it is as it lies in the file */
const phones = s => s.turned ? `the picture lies turned by ${s.turned} degrees in the file, as phones film it. Players turn a plain video themselves, but a film has to lie upright. "bring" makes one` : s.edited ? `the file has an edit list${s.hidden ? `: it holds ${some(s.frames, 'picture')}, and ${s.hidden} of them are to stay hidden, as after a cut on a phone` : ''}. Players ignore such lists and would show everything. "bring" makes a film of what is meant to be seen` : null;
/** The fastest that any timeline asks for */
const fastest = t => { const f = l => Math.max(1, ...l.map(s => s.play ? s.speed : s.repeat || s.pick ? f(s.repeat || s.pick) : 1)); return Math.max(...Object.values(t.timelines).map(f)); };
/** What players would do with a file. faults: it would not play, or not as it says. notes: worth knowing */
function gates(file) {
  const bytes = fs.readFileSync(file), faults = [], notes = [], q = M.probe(file), v = q.streams.find(s => s.codec_type === 'video'); if (!v) return { faults: ['there is no picture in the file'], notes };
  let s; try { s = Film.strip(new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.length)); } catch (e) { return { faults: [`${e.message}. "bring" makes a film of any video`], notes }; } const fps = Math.round(s.rate), W = s.width, H = s.height;
  const lies = phones(s); if (lies) faults.push(lies);
  if (v.codec_name !== 'h264' || v.pix_fmt !== 'yuv420p') faults.push(`it is ${v.codec_name} ${v.pix_fmt}; h264 with yuv420p is what every phone decodes. "bring" converts it`);
  if (v.color_range === 'pc') faults.push('full range colours: players expect the limited range of video and would show it too dark and too bright. "bring" converts it'); else if ([v.color_space, v.color_primaries].some(c => c && c !== 'bt709') || !v.color_space) notes.push(`the colours are marked ${v.color_space || 'as nothing'}; players read them as bt709, so they may look a little different. "bring" converts them`);
  if (!s.steady) faults.push('the pictures do not come at a steady rate; "bring" evens them out'); if (!s.first) faults.push('the index lies at the end of the file, so a film cannot start while it loads. "tag" moves it'); if (s.others) notes.push(`there is more in the file than the picture (sound?). Players ignore it, "tag" takes it out`);
  let tag = null; try { tag = Film.tag(s, Timeline); if (tag) Timeline.check(tag, s.frames, s.keys, W, H); else notes.push('there is no tag: players show all of it, again and again. "tag" adds one'); } catch (e) { faults.push('players refuse the tag: ' + e.message + (/key frame/.test(e.message) ? `. Key frames are at ${s.keys.slice(0, 12).join(', ')}${s.keys.length > 12 ? ' ...' : ''}; "tag" with the same clips adds the missing ones` : '')); }
  if (/^\s*\{[^]*"gertie"/.test(s.comment || '')) { let m = null; try { m = strange(JSON.parse(s.comment)); } catch {} if (m) faults.push(m); }
  if (tag && s.raw.length > 6e4) faults.push('the tag is longer than 60000 bytes, players would not read it'); if (tag && Math.abs(s.rate - tag.fps) > .01) faults.push(`the tag says ${tag.fps} pictures a second, the file has ${num(s.rate)}`);
  if (tag) { let used = 0; for (let i = 0; i < s.frames; i++) used += Object.values(tag.clips).some(([a, b]) => i >= a && i < b); if (used < s.frames) notes.push(`${some(s.frames - used, 'picture')} belong to no clip and only make the file larger`); }
  const gap = M.gapOf(tag ? tag.clips : { 'the film': [0, s.frames] }, s.keys); if (gap.frames > 4 * s.rate + .01) notes.push(`${gap.clip} goes ${num(gap.frames / s.rate)} s without a key frame. A player that comes back after a pause decodes all of that before it goes on. "make" and "bring" put one every ${M.LONG} s, "tag --again" adds them to this file`);
  const lo = Math.min(W, H), hi = Math.max(W, H), fast = tag ? fastest(tag) : 1, load = W * H * fps * fast, rush = fast > 1 ? ` (${fps} at speed ${fast})` : ''; if (hi > 4096 || lo > 2304) faults.push(`${W} x ${H} is more than the video chips of phones decode as h264`); else if (load > 4096 * 2304 * 60) faults.push(`${W} x ${H} at ${num(fps * fast)} pictures a second${rush} is more than the video chips of phones decode as h264`); else if (hi > 1920 || lo > 1088 || load > 1920 * 1088 * 60) notes.push(`${W} x ${H} at ${num(fps * fast)} a second${rush}. Phones of the last years decode it; 1920 x 1088 at 30 is what older and cheaper ones promise`);
  if (bytes.length > 5e6) notes.push(`${MB(bytes.length)}. If it is loaded over a phone network, think about a smaller size, fewer seconds, less fine noise, or a higher number for quality`);
  return { faults, notes, s, tag, bytes: bytes.length };
}
/** The file, and how its clips meet. again: do not say what the maker of the recipe was told already */
async function test(file, keep) {
  const g = gates(file); if (!g.s || g.faults.length) return g; const t = g.tag || Film.plain(g.s, Timeline), m = await M.measure(file, t, g.s, keep || []); g.m = m; g.played = t;
  for (const j of m.joins) if (!j.ok) g.faults.push(joinWords(j));
  for (const k in m.clips) { const c = m.clips[k], from = t.clips[k][0]; if (c.still) g.notes.push(`nothing moves in ${k}`); if (c.jump) g.notes.push(`in ${k} the picture changes at once after ${num((c.jump.frame - from) / t.fps)} s (frame ${c.jump.frame}). Fine if it is meant`); }
  const by = Object.create(null), few = l => l.length > 6 ? l.slice(0, 5).join(', ') + ` and ${l.length - 5} more` : l.join(', '), said = []; for (const j of m.app) (by[j.timeline] ||= []).push(j); let fine = 0;
  for (const k in by) { const b = [...new Set(by[k].filter(j => !j.ok).map(j => j.from))], a = [...new Set(by[k].filter(j => j.ok).map(j => j.from))].filter(c => !b.includes(c)); if (!b.length) fine++; else said.push(`${k}: ${a.length ? `smooth after ${few(a)}; jumps after ${b.length > 6 ? `${b.length} others` : few(b)}` : `jumps after ${b.length > 6 ? `all ${b.length} clips` : few(b)}`}`); }
  if (said.length) g.notes.push(`when the app calls play(), some orders jump. Fine for those it never asks for${fine ? `. ${some(fine, 'timeline')} smooth after every clip` : ''}${said.map(l => '\n         ' + l).join('')}`);
  return g;
}
const lines = (l, mark) => l.map(x => `\n       ${mark}${x}`).join('');
const report = (id, g, more = '') => console.log(`${g.faults.length ? 'FAIL' : 'ok  '} ${id}${g.s ? `  ${g.s.width} x ${g.s.height}, ${num(g.s.frames / g.s.rate)} s at ${num(g.s.rate)}, ${MB(g.bytes)}` : ''}${more}${lines(g.faults, '')}${lines(g.notes, 'note: ')}`);

// ---- the list of films, and the page
const looked = (file, tag) => { const m = tag.color || null; return m ? [m[2], m[3]] : null; };
function entry(id, file, g, extra) {
  const t = g.tag || Film.plain(g.s, Timeline), [w, h] = looked(file, t) || [g.s.width, g.s.height];
  return { id, title: extra.title || id, note: extra.note || '', file: 'files/' + id + '.mp4', width: w, height: h, seconds: num(g.s.frames / g.s.rate), bytes: g.bytes, timelines: Object.keys(t.timelines), cues: Object.keys(t.cues), poster: 'posters/' + id + '.png', sha256: sha(fs.readFileSync(file)), ...(extra.made ? { made: extra.made } : {}), ...(extra.from ? { from: extra.from } : {}) };
}
function list(e) { const m = manifest().filter(x => x.id !== e.id && fs.existsSync(at(x.file))); m.push(e); order(m); }
function order(m) { const o = Object.keys(BOOK.films).flatMap(k => variants(k).map(v => idOf(k, v))), n = x => { const i = o.indexOf(x.id); return i < 0 ? 1e6 : i; }; m.sort((a, b) => n(a) - n(b) || (a.id < b.id ? -1 : 1)); M.put(LIST, JSON.stringify({ version: 2, films: m }, null, 1) + '\n'); }
async function posterOf(file, g, frame, long, out) { const t = g.tag || Film.plain(g.s, Timeline), size = M.small(...(looked(file, t) || [g.s.width, g.s.height]), long); let p; await M.pictures(file, t, g.s.width, g.s.height, size, b => { p = b; }, [frame]); if (!p) die(`there is no frame ${frame}`); M.put(out, M.png(p, ...size)); }
/** Reads what is not in the list, or not as it should be, from the files themselves */
async function refresh() {
  const m = new Map(manifest().map(x => [x.id, x])), out = [], known = new Map(Object.keys(BOOK.films).flatMap(k => variants(k).map(v => { const f = BOOK.films[k], e = (f.variants || {})[v] || {}; return [idOf(k, v), { title: e.title || (f.title || k) + (v ? ', ' + v : ''), note: e.note ?? f.note ?? '' }]; })));
  for (const f of fs.readdirSync(at('files')).filter(f => f.endsWith('.mp4') && !f.startsWith('.')).sort()) { const id = f.slice(0, -4), file = at('files', f), old = m.get(id), g = gates(file); if (!g.s || !g.tag || phones(g.s)) { console.log(`FAIL ${f} is left out: ${g.faults[0] || 'it has no tag'}`); process.exitCode = 1; continue; } const e = entry(id, file, g, { ...old, ...known.get(id) }); if (!fs.existsSync(at(e.poster)) || old?.sha256 !== e.sha256) await posterOf(file, g, Timeline.still(g.tag), 480, at(e.poster)); out.push(e); }
  order(out); html();
}
/** The page. Opened as a file it may not read the films beside it, so each one also lies in look/ as a script. That folder is not for the repository */
function html() {
  const films = manifest(), safe = o => JSON.stringify(o).replace(/</g, '\\u003c'), put = { '/*FILMS*/null': safe(films), '/*TIMELINE*/': read(path.join(ASSETS, 'timeline.js')), '/*FILM*/': read(path.join(ASSETS, 'film.js')) };
  let s = read(path.join(ASSETS, 'try.html')); for (const k in put) s = s.replace(k, () => put[k]); M.put(at('index.html'), s); fs.mkdirSync(at('look/page'), { recursive: true });
  for (const f of films) { const o = at('look/page', f.id + '.js'), head = `/*${f.sha256}*/`; if (fs.existsSync(o)) { const d = Buffer.alloc(head.length), h = fs.openSync(o); fs.readSync(h, d, 0, d.length, 0); fs.closeSync(h); if (d.toString() === head) continue; } M.put(o, `${head}gertieFile(${JSON.stringify(f.id)},"${fs.readFileSync(at(f.file)).toString('base64')}")\n`); }
  for (const f of fs.readdirSync(at('look/page'))) if (!f.startsWith('.') && !films.some(x => x.id + '.js' === f)) fs.rmSync(at('look/page', f), { force: true });
}
/** A film with faults is put aside, and the one before stays in use */
async function settle(tmp, id, extra, tag, notes, t0) {
  const m = await test(tmp, Object.values(tag.stills || {})); m.notes = [...notes, ...m.notes]; const bad = m.faults.length && !flags.anyway;
  if (bad) { const k = at('look', id + '-refused.mp4'); fs.renameSync(tmp, k); report(id, m); console.log(`       kept for a look at ${k}: "sheet" shows its joins. The film before, if any, is untouched`); return false; }
  const f = at('files', id + '.mp4'); await posterOf(tmp, m, Timeline.still(m.tag), 480, at('posters', id + '.png')); const e = entry(id, tmp, m, extra); fs.renameSync(tmp, f); list(e); fs.rmSync(at('look', id + '-refused.mp4'), { force: true }); report(id, m, t0 ? `, made in ${((Date.now() - t0) / 1000).toFixed(1)} s` : ''); return !m.faults.length;
}
/** Light or dark text on the upper half, when that is solid enough to say */
async function inkOf(file, tag, s) { const size = M.small(...(tag.color ? tag.color.slice(2) : [s.width, s.height]), 96); let p; const T = Timeline.parse(tag); await M.pictures(file, tag, s.width, s.height, size, b => { p = b; }, [Timeline.still(T)]); let n = 0, l = 0, a = 0; for (let y = 0; y < size[1] >> 1; y++) for (let x = 0; x < size[0]; x++) { const i = (y * size[0] + x) * 4; n++; a += p[i + 3] / 255; l += (.299 * p[i] + .587 * p[i + 1] + .114 * p[i + 2]) * p[i + 3] / 255; } return a / n < .6 ? null : l / a > 140 ? 'dark' : 'light'; }

// ---- make
async function make(st, x) {
  const t0 = Date.now(), tmp = M.draft(at('files', x.id + '.mp4')), raw = M.draft(at('files', x.id + '.mp4'), '.raw.mp4'), { l, r, plan } = x; await st().then(s => s.begin(x));
  const e = M.encoder(raw, l, plan.fps, r.quality || 24, M.keysOf(plan.clips, plan.fps, x.frames)), pack = M.packer(l, x.cover, r.edge); let holes = false;
  try { await (await st()).draw(Array.from({ length: x.frames }, (_, i) => i), async b => { if (!l.mask && !holes) for (let i = 3; i < b.length; i += 4 * 97) if (b[i] < 250) { holes = true; break; } await e.write(pack(b)); }); await e.end(); } catch (err) { e.stop(); fs.rmSync(raw, { force: true }); throw err; }
  if (holes) x.notes.push('the scene leaves parts empty, and they are black now. "seeThrough": true makes them clear'); return finish(x, raw, tmp, t0);
}
async function finish(x, raw, tmp, t0) { try { const s = Film.strip(new Uint8Array(fs.readFileSync(raw))); if (!x.tag.ink) { const i = await inkOf(raw, x.tag, s); if (i) x.tag.ink = i; } M.write(raw, tmp, x.tag); } finally { if (path.basename(raw).startsWith('.')) fs.rmSync(raw, { force: true }); } return settle(tmp, x.id, x, x.tag, x.notes, t0); }
async function makeAll(jobs) {
  for (const d of ['files', 'posters', 'look/page', '.']) M.sweep(at(d)); jobs = jobs.filter((x, i) => jobs.findIndex(y => y.id === x.id) === i); const films = manifest(), todo = []; let ok = 0, same = 0, played = 0;
  for (const x of jobs) { const old = films.find(f => f.id === x.id), f = old && at(old.file); if (flags.again || !old || old.made !== x.made || !fs.existsSync(f) || sha(fs.readFileSync(f)) !== old.sha256) { todo.push(x); continue; }
    const had = Film.strip(new Uint8Array(fs.readFileSync(f))), was = JSON.parse(had.comment); /* from before there was a key frame every 2 seconds */ if (M.gapOf(x.plan.clips, had.keys).frames > M.LONG * x.plan.fps) { todo.push(x); continue; } if (!x.tag.ink && was.ink) x.tag.ink = was.ink; if (JSON.stringify(x.tag) === JSON.stringify(was)) { same++; if (old.title !== x.title || old.note !== x.note) list({ ...old, title: x.title, note: x.note }); console.log(`same ${x.id}`); continue; }
    played++; if (await finish(x, f, M.draft(f), 0)) ok++; } // only how it plays has changed: nothing is drawn
  const n = Math.min(todo.length, +flags.jobs || Math.max(1, Math.min(3, Math.floor(os.cpus().length / 4)))), q = [...todo]; if (todo.length > 1) console.log(`${todo.length} films, ${n} at a time`);
  await Promise.all(Array.from({ length: n }, async () => { let p = null; const st = () => p ||= studio(); try { for (let j; j = q.shift();) if (await make(st, j).catch(async e => { console.log(`FAIL ${j.id}  ${e.message}`); if (p) { const s = p; p = null; await (await s.catch(() => null))?.close(); } return false; })) ok++; } finally { if (p) await (await p.catch(() => null))?.close(); } }));
  html(); const all = todo.length + played; console.log(`${[all && `${ok} of ${all} made`, same && `${same} unchanged`].filter(Boolean).join(', ')}. To try them: ${at('index.html')}`); if (ok < all) process.exitCode = 1;
}

// ---- contact sheets
const mixed = ['dark', 'dark', 'light', 'light', 'photo', 'photo', 'check', 'dark'];
function sheetPlan(T, clipName, solid) {
  const names = clipName ? [Object.hasOwn(T.clips, clipName) ? clipName : die(`no clip called "${clipName}". There are: ${Object.keys(T.clips).join(', ')}`)] : Object.keys(T.clips), n = Math.max(1, Math.min(60, +flags.cells || (clipName ? 24 : 8))); if (flags.over && !M.ground(flags.over)) die('--over is dark, light, photo, check or a colour like #ff8800');
  const rows = names.map(k => { const [a, b] = T.clips[k], c = Math.min(n, b - a), f = Array.from({ length: c }, (_, i) => c === 1 ? a : Math.round(a + (b - 1 - a) * i / (c - 1))); return { title: `${k}  ${num((b - a) / T.fps)} s, frames ${a} to ${b - 1}`, frames: f, cells: f.map((v, i) => ({ frame: v, name: `${num((v - a) / T.fps)} s`, over: M.ground(flags.over || mixed[i % 8]) })) }; });
  return { rows, long: clipName ? 300 : 190, columns: clipName ? 6 : 8, over: M.ground(flags.over || 'check') };
}
const drawSheet = (size, plan, kept, joins) => { const to = M.small(...size, plan.long), p = b => M.reduce(b, size, to); return M.sheet(to, plan.rows.map(r => ({ title: r.title, cells: r.cells.map(c => ({ ...c, p: p(kept.get(c.frame)) })) })), joins.map(j => ({ ...j, a: p(j.a), b: p(j.b) })), plan.columns); };
const worst = (joins, T, kept, over) => [...joins].sort((a, b) => b.ratio - a.ratio).slice(0, 24).map(j => ({ title: `${j.from} > ${j.to} ${j.ok ? 'ok' : 'JUMPS'} ${num(j.spot)}/${num(j.near.spot)}`, ok: j.ok, a: kept.get(T.clips[j.from][1] - 1), b: kept.get(T.clips[j.to][0]), over }));
async function look(name, v) {
  const x = recipe(name, wanted(name, v || variants(name)[0])[0]), T = x.T, plan = sheetPlan(T, flags.clip), size = M.small(x.l.w, x.l.h, Math.max(M.JUDGE, plan.long)), J = flags.clip ? [] : Timeline.joins(T).inside, K = M.NEAR + 1, near = new Set(plan.rows.flatMap(r => r.frames)); for (const [a, b] of J) { const [p, q] = T.clips[a], [s, t] = T.clips[b]; for (let i = 0; i < K; i++) { near.add(Math.max(p, q - 1 - i)); near.add(Math.min(t - 1, s + i)); } }
  const frames = [...near].sort((a, b) => a - b), kept = new Map(), st = await studio(); try { await st.begin(x); const pack = M.packer(x.l, x.cover, x.r.edge); await st.draw(frames, async (b, f) => { kept.set(f, M.shrink(pack(b), x.l, size)); }); } finally { await st.close(); }
  // as "make" judges it, and a little stricter: the encoder adds something of its own, and drawing a film for nothing takes long
  const joins = J.map(([a, b]) => { const [p, q] = T.clips[a], [s, t] = T.clips[b], l = []; for (let i = 0; i < K - 1; i++) { if (q - 2 - i >= p) l.push(M.apart(kept.get(q - 2 - i), kept.get(q - 1 - i), size)); if (s + 1 + i < t) l.push(M.apart(kept.get(s + i), kept.get(s + 1 + i), size)); } return { from: a, to: b, ...M.verdict(M.apart(kept.get(q - 1), kept.get(s), size), { spot: Math.max(0, ...l.map(d => d.spot)), whole: Math.max(0, ...l.map(d => d.whole)) }) }; }); for (const j of joins) { j.close = j.ok && j.ratio > .85; j.ok &&= !j.close; }
  const f = at('look', x.id + (flags.clip ? '-' + flags.clip : '') + '.png'); fs.writeFileSync(f, drawSheet(size, plan, kept, worst(joins, T, kept, plan.over))); console.log(f); for (const n of x.notes) console.log('note: ' + n); for (const j of joins) if (!j.ok) console.log('JUMPS ' + joinWords(j) + (j.close ? '. That is close to the limit: "make" may refuse it' : '')); if (joins.length) console.log(`${joins.filter(j => j.ok).length} of ${some(joins.length, 'join')} smooth`);
}
/** A name from the list, or any file */
function fileOf(a) { if (!a) die('which film? A name or a file'); if (fs.existsSync(a) && fs.statSync(a).isFile()) return path.resolve(a); if (ROOT) for (const f of [at('files', a + '.mp4'), at('look', a + '.mp4')]) if (fs.existsSync(f)) return f; die(`there is no film ${a}`); }

// ---- bring
async function bring(src, name) {
  if (!src) die('bring what? node gertie.cjs bring clip.mov name --loops'); if (!/^[a-z0-9][a-z0-9-]*$/.test(name || '')) die('give it a name in small letters, digits and hyphens: node gertie.cjs bring clip.mov hello --loops');
  // where the pictures come from
  let input, feed = null, v, seconds, rate; const stills = /\.(png|jpe?g)$/i, dir = fs.existsSync(src) && fs.statSync(src).isDirectory(), row = /%\d*d/.test(src) ? new RegExp('^' + path.basename(src).replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/%0?(\d*)d/, (_, n) => n ? `\\d{${+n},}` : '\\d+') + '$') : null;
  if (dir || row) { const d = dir ? src : path.dirname(src); feed = (fs.existsSync(d) ? fs.readdirSync(d) : []).filter(f => row ? row.test(f) : stills.test(f)).sort((a, b) => a.localeCompare(b, 'en', { numeric: true })).map(f => path.join(d, f)); if (!feed.length) die(`there are no png or jpg files in ${d}`); const kinds = new Set(feed.map(f => path.extname(f).toLowerCase().replace('jpeg', 'jpg'))); if (kinds.size > 1) die('the pictures are not all of one kind, png or jpg'); v = M.probe(feed[0]).streams[0]; rate = +flags.fps || 30; seconds = feed.length / rate; input = ['-f', 'image2pipe', '-framerate', String(rate), '-c:v', kinds.has('.png') ? 'png' : 'mjpeg', '-i', '-']; }
  else {
    if (!fs.existsSync(src)) die('there is no file ' + src); const q = M.probe(src); v = q.streams.find(s => s.codec_type === 'video'); if (!v) die('there is no picture in that file'); if (q.format.tags?.comment?.includes('"gertie"') && /"mask"/.test(q.format.tags.comment)) die('that is a film already. "tag" changes how it plays');
    seconds = +(v.duration || q.format.duration); if (!(seconds > 0) || /^(png|mjpeg|webp|bmp|tiff)$/.test(v.codec_name) && !(+v.nb_frames > 1)) die('that is one still picture. Copy it into films/art and add a recipe with "scene": "picture", so that it moves');
    if (/smpte2084|arib-std-b67/.test(v.color_transfer || '')) die('that video is HDR. Ask for an SDR export; a guess at the colours would look wrong'); const [a, b] = (v.avg_frame_rate || '0/1').split('/'); rate = a / b || 30; input = [...(v.codec_name === 'vp9' ? ['-c:v', 'libvpx-vp9'] : v.codec_name === 'vp8' ? ['-c:v', 'libvpx'] : []), '-i', src];
  }
  const layer = v.codec_name === 'hevc' ? await appleAlpha(src, v) : null;
  // whole rates stay, 29.97 becomes 30, 12.5 becomes 25
  const near = Math.round(rate), fps = flags.fps ? +flags.fps : Math.abs(rate - near) < near * .002 ? Math.min(60, Math.max(1, near)) : Math.abs(rate * 2 - Math.round(rate * 2)) < .01 && rate < 30 ? Math.round(rate * 2) : 30; if (!Number.isInteger(fps) || fps < 1 || fps > 120) die('--fps is a whole number from 1 to 120');
  const m = flags.size ? /^(\d+)x(\d+)$/.exec(flags.size) || die('--size=720x720: width and height in pixels') : null, turned = Math.abs(+(v.side_data_list || []).find(d => d.rotation !== undefined)?.rotation || 0) % 180 === 90, w = M.even(m ? +m[1] : turned ? v.height : v.width), h = M.even(m ? +m[2] : turned ? v.width : v.height), notes = []; if (Math.max(w, h) > 4096) die(`${w} x ${h} is too large. Say --size=1080x1920 or smaller`);
  if (m && v.width < w * .8 && !turned) notes.push(`the source is ${v.width} wide and the film ${w}, so it will look soft`);
  const alpha = !!layer || /yuva|rgba|bgra|argb|abgr|gbrap|ya8|ya16|pal8/.test(v.pix_fmt) || v.tags?.alpha_mode === '1' || v.tags?.ALPHA_MODE === '1', fit = `${feed ? '' : `fps=${fps}:round=near,`}${layer ? layer.first + 'format=gbrap,' + (layer.premultiplied ? '' : 'premultiply=inplace=1,') : alpha ? 'format=gbrap,premultiply=inplace=1,' : ''}scale=${w}:${h}:force_original_aspect_ratio=increase:flags=lanczos+accurate_rnd+full_chroma_int:out_range=pc,crop=${w}:${h},setsar=1`;
  if (layer?.note) notes.push(layer.note);
  const total = await count(input, fit, feed); if (!total) die('there are no pictures in it');
  // which pictures, and how they play
  const how = ['clips', 'loops', 'close', 'once'].filter(k => flags[k] !== undefined), pair = k => { const p = /^(\d+)-(\d+)$/.exec(flags[k] ?? ''); return flags[k] === undefined ? null : p ? [+p[1], +p[2]] : die(`--${k}=from-to in frames. The source has ${total} at ${fps} a second`); }, pi = pair('intro'), pl = pair('loop'); if (pi || pl) how.push('clips');
  if (how.length !== 1) die(`say how it plays, with one of these: --clips='{"hello":[0,${Math.round(total / 3)}],"idle":[${Math.round(total / 3)},${total}]}' and --timelines='...', or --loops, --close, --once. It has ${total} frames, ${num(total / fps)} s at ${fps} a second`);
  let clips, timelines = given('timelines'), soft = 0; if (how[0] === 'clips') clips = framesOf(given('clips') || { ...(pi ? { intro: pi } : {}), ...(pl ? { loop: pl } : {}) }, fps); else { clips = { [flags.once ? 'once' : 'loop']: [0, total] }; if (flags.once) timelines ||= { main: ['once'] }; }
  if (flags.close) { soft = Math.round((flags.close === true ? 1 : +flags.close) * fps); if (!(soft >= 1) || total < soft * 3) die(`--close takes the first ${num(soft / fps)} s and lays them softly over the last. It needs ${num(soft * 3 / fps)} s at least, or a shorter change such as --close=0.3`); clips.loop = [0, total - soft]; }
  for (const k in clips) if (clips[k][1] > total) die(`clip ${k} ends at frame ${clips[k][1]}, but the source has ${total} at ${fps} a second`);
  // pictures of no clip are left out, and the numbers close up
  const used = Array.from({ length: total }, (_, i) => soft ? true : Object.values(clips).some(([a, b]) => i >= a && i < b)), place = [0]; used.forEach((u, i) => place.push(place[i] + (u ? 1 : 0))); const move = f => { if (!used[f]) die(`frame ${f} is in no clip`); return place[f]; }, map = (o, f) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, f(v)]));
  const cues = map(cuesOf(given('cues'), clips, fps), v => v.map(move)), stay = map(stillsOf(given('stills'), clips, fps), move), laid = map(clips, ([a, b]) => [place[a], place[b]]), frames = soft ? total - soft : place[total]; if (frames < total && !soft) notes.push(`${some(total - frames, 'picture')} of the source are in no clip and were left out`);
  // the mask
  const fd = flags.fade ? /^(\d+)-(\d+)$/.exec(flags.fade) || die('--fade=from-to in rows of pixels from the top') : null; if (fd && !(+fd[1] < +fd[2] && +fd[2] <= h)) die(`--fade=from-to: 0 to ${h}`); if (flags.mask && !['below', 'beside'].includes(flags.mask)) die('--mask is below or beside');
  const clear = alpha && await seen(input, fit, feed), l = M.layout(w, h, clear || !!fd, flags.mask), tag = tagFor(l, fps, laid, timelines || simple(laid), cues, stay, flags.ink); if (flags.ink && !['light', 'dark'].includes(flags.ink)) die('--ink is light or dark'); understood(tag); if (alpha && !clear) notes.push('the source could be transparent but is solid everywhere, so there is no mask');
  const raw = M.draft(at('files', name + '.mp4'), '.raw.mp4'), tmp = M.draft(at('files', name + '.mp4')), keys = M.keysOf(laid, fps, frames, true), e = M.encoder(raw, l, fps, +flags.quality || 22, keys), pack = M.packer(l, M.covers(l, fd && { from: +fd[1], to: +fd[2] }, h)), head = [], t0 = Date.now();
  try { await M.pour([...input, '-vf', fit + ',format=rgba', '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'], w * h * 4, async (b, i) => { if (!used[i]) return; if (soft && i < soft) { head.push(b); return; } if (soft && i >= total - soft) { const j = i - (total - soft), t = (j + 1) / (soft + 1), k = t * t * (3 - 2 * t), a = head[j]; for (let n = 0; n < b.length; n++) b[n] = b[n] + (a[n] - b[n]) * k + .5; } await e.write(pack(b)); }, feed); await e.end(); } catch (err) { e.stop(); fs.rmSync(raw, { force: true }); throw err; }
  const x = { id: name, tag, notes, title: flags.title || name, note: flags.note || '', from: path.basename(src) }; if (!await finish(x, raw, tmp, t0)) process.exitCode = 1; html(); console.log('plays: ' + Object.entries(Timeline.parse(tag).timelines).map(([k, s]) => `${k}: ${Timeline.words(s)}`).join('. '));
}
const count = (input, fit, feed) => M.pour([...input, '-vf', fit.replace(/scale=.*$/, 'scale=2:2') + ',format=gray', '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'], 4, () => {}, feed);
/** The second layer of an HEVC film: is it there, does this ffmpeg read it, and are the colours already multiplied by it? The file says so, but ffmpeg writes "yes" also when they are not. Then something is brighter than it is solid */
async function appleAlpha(src, v) {
  let says = null; try { says = M.hevcAlpha(Film.strip(new Uint8Array(fs.readFileSync(src))).description); } catch {} const fmt = M.probe(src, '-select_streams', 'v:0', '-read_intervals', '%+#1', '-show_frames').frames?.[0]?.pix_fmt || '';
  if (!/yuva/.test(fmt)) { if (says) die('that is HEVC with transparency, and this ffmpeg reads only its colours. Version 8 or newer reads both. Or export the film as ProRes 4444, or as a folder of png files'); return null; }
  let much = 0; if (says?.premultiplied !== false) await M.pour(['-i', src, '-vf', 'scale=160:160:flags=area,format=yuva444p,format=yuva444p', '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'], 160 * 160 * 4, b => { const n = 160 * 160; let k = 0; for (let i = 0; i < n; i++) if ((b[i] - 16) * 255 / 219 > b[i + 3 * n] + 24) k++; much = Math.max(much, k); });
  const straight = says?.premultiplied === false || much > 20; return { premultiplied: !straight, first: v.color_space && v.color_space !== 'unknown' ? '' : 'setparams=colorspace=bt709:color_primaries=bt709:range=tv,', note: says?.premultiplied && straight ? 'the file says that its colours are multiplied by its transparency, but they are not, so it was read as it is. Apple\'s players show such a film with bright edges' : '' };
}
/** Is anything in it really transparent */
async function seen(input, fit, feed) { let y = false; await M.pour([...input, '-vf', fit.replace(/^(fps=[^,]*,)?.*$/, '$1') + 'format=gbrap,scale=160:160:flags=area,format=rgba', '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'], 160 * 160 * 4, b => { for (let i = 3; i < b.length; i += 4) if (b[i] < 250) { y = true; return false; } }, feed); return y; }

// ---- tag
async function tag(name) {
  const f = fileOf(name), out = flags.out ? path.resolve(flags.out) : f, bytes = new Uint8Array(fs.readFileSync(f)), s = Film.strip(bytes), lies = phones(s); if (lies) die(lies); let t = given('tag');
  if (!t && s.raw) { let is = null, why = ''; try { is = Timeline.read(s.raw); } catch (e) { why = e.message; } if (/^not readable/.test(why)) die(`the tag in this file is damaged (${why}). What it says about colours and mask would be lost, so the file was not changed. --tag='{...}' writes a whole new one`); if (is || why) t = JSON.parse(s.comment); } t ||= { gertie: 2, fps: Math.round(s.rate) };
  if (t.gertie === 1 && ['clips', 'timelines', 'cues', 'stills'].some(k => flags[k] !== undefined)) { const o = Timeline.parse(t), { intro, loop, ...rest } = t; t = { ...rest, gertie: 2, clips: o.clips, timelines: { main: [...(intro ? ['intro'] : []), ...(loop ? [{ play: 'loop', times: 'forever' }] : [])] } }; }
  const fps = t.fps, pair = k => flags[k] === undefined ? undefined : flags[k].match?.(/^(\d+)-(\d+)$/)?.slice(1).map(Number) || die(`--${k}=from-to in frames`), short = pair('intro') || pair('loop') ? framesOf({ ...(flags.intro ? { intro: pair('intro') } : {}), ...(flags.loop ? { loop: pair('loop') } : {}) }, fps) : null, clips = given('clips') ? framesOf(given('clips'), fps) : short; if (clips) { t.clips = clips; delete t.intro; delete t.loop; t.gertie = 2; if (!given('timelines') && (!t.timelines || short)) t.timelines = simple(clips); }
  if (given('timelines')) t.timelines = given('timelines'); if (!t.clips && !t.intro && !t.loop) die(`say which clips it has: --clips='{"all":[0,${s.frames}]}'. It has ${s.frames} frames at ${num(s.rate)} a second`); if (t.clips && !t.timelines) t.timelines = simple(t.clips);
  if (given('cues')) t.cues = cuesOf(given('cues'), t.clips, fps); if (given('stills')) t.stills = stillsOf(given('stills'), t.clips, fps); if (flags.ink) t.ink = flags.ink;
  for (const k of ['color', 'mask']) if (flags[k]) { if (flags[k] === 'none') delete t[k]; else { const a = String(flags[k]).split(',').map(Number); if (a.length !== 4 || !a.every(Number.isInteger)) die(`--${k}=x,y,width,height in pixels, or none`); t[k] = a; } }
  for (const k in t.clips) if (t.clips[k][1] > s.frames) die(`clip ${k} ends at frame ${t.clips[k][1]}, but the film has ${s.frames}`); const T = understood(t); try { Timeline.check(T, s.frames, [...Array(s.frames).keys()], s.width, s.height); } catch (e) { die('players would refuse this: ' + e.message); }
  const missing = [...new Set(Object.values(T.clips).flat())].filter(f => f < s.frames && !s.keys.includes(f)), tmp = M.draft(out);
  try { if (missing.length || flags.again) { console.log('encoded again' + (missing.length ? `: there ${missing.length > 1 ? 'were no key frames' : 'was no key frame'} at ${missing.join(', ')}` : '')); M.write(f, tmp, t, { fps, crf: +flags.quality || 17, keys: M.keysOf(T.clips, fps, s.frames, true) }); } else M.write(f, tmp, t); } catch (e) { fs.rmSync(tmp, { force: true }); throw e; }
  const g = await test(tmp); if (g.faults.length && !flags.anyway) { report(path.basename(out), g); fs.rmSync(tmp); die('the file was not changed. --anyway writes it all the same'); } fs.renameSync(tmp, out); report(path.basename(out), g); console.log(JSON.stringify(t)); for (const k in T.timelines) console.log(`${k}: ${Timeline.words(T.timelines[k])}`);
  if (ROOT && path.dirname(out) === at('files')) { const id = path.basename(out, '.mp4'), { made, ...old } = manifest().find(x => x.id === id) || {}; await posterOf(out, g, Timeline.still(g.tag), 480, at('posters', id + '.png')); list(entry(id, out, g, old)); html(); if (made) console.log('note: this film has a recipe. "make" writes the timelines of the recipe again'); }
}

const commands = {
  start() { ROOT ||= process.cwd(); fs.mkdirSync(at('files'), { recursive: true }); if (!fs.existsSync(at('recipes.json'))) fs.writeFileSync(at('recipes.json'), JSON.stringify({ defaults: { size: [240, 240], scale: 3, fps: 30 }, films: {} }, null, 2) + '\n'); if (!fs.existsSync(at('.gitignore'))) fs.writeFileSync(at('.gitignore'), 'look/\nfiles/.*\n'); project(); html(); console.log('ready: ' + DIR + '\nNext: write a scene into films/scenes and a recipe into films/recipes.json, then "look" and "make". Or "bring" a video.'); },
  doctor() { const l = [['Node 18 or newer', +process.versions.node.split('.')[0] >= 18, 'nodejs.org'], ['ffmpeg', has('ffmpeg'), 'brew install ffmpeg, apt install ffmpeg or winget install ffmpeg'], ['ffprobe', has('ffprobe'), 'comes with ffmpeg'], ['the encoder libx264 in ffmpeg', has('ffmpeg') && /libx264 /.test(execFileSync('ffmpeg', ['-hide_banner', '-encoders'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })), 'an ffmpeg with x264'], ['Google Chrome', !!chrome.find(), 'google.com/chrome, or set CHROME to its path. Only needed to draw: "bring", "tag" and "check" work without it']]; for (const [n, ok, how] of l) console.log(`${ok ? 'ok     ' : 'MISSING'} ${n}${ok ? '' : ': ' + how}`); if (l.some(x => !x[1])) process.exitCode = 1; },
  list() { project(); const m = manifest(); for (const k of Object.keys(BOOK.films)) for (const v of variants(k)) { const id = idOf(k, v), x = m.find(f => f.id === id); console.log(`${id.padEnd(20)} ${x ? `${x.width} x ${x.height}, ${x.seconds} s, ${MB(x.bytes)}, timelines ${x.timelines.join(', ')}` : 'not made yet'}`); } for (const x of m) if (!Object.keys(BOOK.films).some(k => variants(k).some(v => idOf(k, v) === x.id))) console.log(`${x.id.padEnd(20)} ${x.width} x ${x.height}, ${x.seconds} s, ${MB(x.bytes)}, timelines ${x.timelines.join(', ')}${x.from ? `. From ${x.from}` : ''}`); },
  async look() { project(); if (!args[0]) die('which film? node gertie.cjs look name'); await look(...args); },
  async make() { project(); need(); const [name, v] = args; if (!name) die('which film? A name, names with commas, or all'); const jobs = (name === 'all' ? Object.keys(BOOK.films) : name.split(',')).flatMap(k => wanted(k, v).map(w => recipe(k, w))); if (!jobs.length) die('there are no recipes yet'); await makeAll(jobs); },
  async bring() { project(); need(); await bring(...args); },
  async tag() { need(); if (ROOT) project(); await tag(args[0]); },
  async info() {
    need(); const f = fileOf(args[0]), g = await test(f); if (!g.s) die(g.faults[0]); const t = g.tag, s = g.s, r = t || Film.plain(s, Timeline), fps = r.fps, j = g.m?.joins || [];
    if (flags.json) { console.log(JSON.stringify({ file: f, bytes: g.bytes, width: s.width, height: s.height, picture: looked(f, r) || [s.width, s.height], fps: num(s.rate), frames: s.frames, keyFrames: s.keys, tag: t ? JSON.parse(s.comment) : null, words: Object.fromEntries(Object.entries(r.timelines).map(([k, l]) => [k, Timeline.words(l)])), stills: Object.fromEntries(Object.keys(r.timelines).map(k => [k, Timeline.still(r, k)])), joins: j.map(({ from, to, spot, whole, ok, near }) => ({ from, to, change: num(spot), around: num(near.spot), ok })), faults: g.faults, notes: g.notes }, null, 1)); }
    else {
      const [w, h] = looked(f, r) || [s.width, s.height]; console.log(`${path.basename(f)}: ${w} x ${h}, ${num(s.frames / s.rate)} s, ${s.frames} frames at ${num(s.rate)} a second, ${MB(g.bytes)}, ${r.mask ? `with transparency, the mask ${r.mask[1] ? 'below' : 'beside'} the colours (${s.width} x ${s.height} in all)` : 'solid'}${r.ink ? `. For ${r.ink} text` : ''}`);
      console.log('\nClips'); for (const k in r.clips) { const [a, b] = r.clips[k]; console.log(`  ${k.padEnd(12)} ${num((b - a) / fps)} s, frames ${a} to ${b - 1}`); } console.log('\nIt plays'); for (const k in r.timelines) console.log(`  ${k.padEnd(12)} ${Timeline.words(r.timelines[k])}. Standing still: frame ${Timeline.still(r, k)}`);
      if (Object.keys(r.cues).length) { console.log('\nCues'); for (const k in r.cues) console.log(`  ${k.padEnd(12)} ${r.cues[k].map(v => { const c = Object.keys(r.clips).find(c => v >= r.clips[c][0] && v < r.clips[c][1]); return `frame ${v}${c ? `, ${num((v - r.clips[c][0]) / fps)} s into ${c}` : ', in no clip'}`; }).join('; ')}`); } if (j.length) console.log(`\nJoins: ${j.map(x => `${x.from} -> ${x.to}${x.ok ? '' : ' JUMPS'}`).join(', ')}`);
      console.log(`\n${g.faults.length ? 'Not ready:' + lines(g.faults, '') : 'Ready for the players'}${lines(g.notes, 'note: ')}`);
    } if (g.faults.length) process.exitCode = 1;
  },
  async check() { need(); if (ROOT) project(); else if (!args.length) die('which file? Outside of a project say its name'); const m = ROOT ? manifest() : [], all = args.length ? args.flatMap(a => { const l = m.filter(x => x.id === a || Object.hasOwn(BOOK.films, a) && variants(a).some(v => idOf(a, v) === x.id)); return l.length ? l.map(x => at(x.file)) : [fileOf(a)]; }) : m.map(x => at(x.file)); let n = 0;
    for (const f of all) { const x = m.find(x => at(x.file) === f); let g; try { g = fs.existsSync(f) ? await test(f) : { faults: ['the file is gone. "make" it again, or "page" takes it off the list'], notes: [] }; } catch (e) { g = { faults: [e.message], notes: [] }; } if (x && g.s && sha(fs.readFileSync(f)) !== x.sha256) g.notes.push('the file has changed since it was listed. "page" brings the list up to date'); if (g.faults.length) n++; report(x?.id || path.basename(f), g); }
    if (ROOT && !args.length) for (const f of fs.readdirSync(at('files'))) if (f.endsWith('.mp4') && !f.startsWith('.') && !m.some(x => x.file === 'files/' + f)) console.log(`note: files/${f} is not in films.json. "page" adds it`); console.log(`${some(all.length, 'film')}, ${n ? n + ' with a fault' : 'no faults'}`); if (n) process.exitCode = 1; },
  async sheet() { need(); const f = fileOf(args[0]), g = gates(f); if (!g.s || phones(g.s)) die(g.faults[0]); const T = g.tag || Film.plain(g.s, Timeline), plan = sheetPlan(T, flags.clip), m = await M.measure(f, T, g.s, plan.rows.flatMap(r => r.frames), Math.max(M.JUDGE, plan.long)), id = path.basename(f, '.mp4') + (flags.clip ? '-' + flags.clip : '') + '-made.png', out = flags.out ? path.resolve(flags.out) : ROOT ? at('look', id) : path.resolve(id); fs.writeFileSync(out, drawSheet(m.size, plan, m.kept, flags.clip ? [] : worst(m.joins, T, m.kept, plan.over))); console.log(out); for (const j of m.joins) if (!j.ok) console.log('JUMPS ' + joinWords(j)); },
  async poster() { need(); const f = fileOf(args[0]), g = gates(f); if (!g.s || phones(g.s)) die(g.faults[0]); const T = g.tag || Film.plain(g.s, Timeline), a = String(flags.at ?? ''), c = /^([^:]+):([\d.]+)$/.exec(a); if (flags.timeline && !Object.hasOwn(T.timelines, flags.timeline)) die(`no timeline called "${flags.timeline}". There are: ${Object.keys(T.timelines).join(', ')}`); const frame = c ? moments([c[1], +c[2]], T.clips, T.fps, '--at')[0] : /^\d+$/.test(a) ? +a : a ? die('--at=idle:1.5, a clip and the seconds into it, or a frame') : Timeline.still(T, flags.timeline || 'main'), out = path.resolve(flags.out || path.basename(f, '.mp4') + '.png'); await posterOf(f, g, frame, 4096, out); console.log(out); },
  async page() { project(); need(); await refresh(); console.log(at('index.html')); },
};
const usage = () => console.log(read(__filename).match(/\/\*([\s\S]*?)\*\//)[1].trim());
if (!cmd || cmd === 'help' || flags.help) usage(); else if (!Object.hasOwn(commands, cmd)) { console.error(`STOP: there is no command "${cmd}". Commands: ${Object.keys(commands).join(', ')}. "help" explains them`); process.exitCode = 1; }
else Promise.resolve().then(commands[cmd]).catch(e => { console.error('STOP: ' + (process.env.DEBUG ? e.stack : e.message)); process.exitCode = 1; });
