#!/usr/bin/env node
/* Makes, changes and checks Gertie films: mp4 files that say themselves which frames play once and which repeat, with transparency.
   Run it anywhere inside a project. Needs Node 18, ffmpeg and Google Chrome.

     node gertie.cjs start                      begins a films/ folder here
     node gertie.cjs doctor                     is everything there that is needed
     node gertie.cjs list                       the films and their variants
     node gertie.cjs look <name> [variant]      one picture with six moments, to judge before making. A few seconds
     node gertie.cjs make <name|all> [variants] the mp4 files. variants: a name, a step, 1-30, or a list with commas. Default: all of them
     node gertie.cjs bring <video> <name>       turns any video into a film. --intro=0-105 --loop=105-600: which frames play once and which repeat.
                                                Or --loops: all of it already loops. --close: a plain shot, make it loop. --once: play once and stay on the last frame.
                                                --size=390x200: cut to this shape. --fade=140-198: fade out from 140 to 198 points. Transparency in the video is kept
     node gertie.cjs tag <file> --intro=0-150 --loop=150-870    changes only the tag of a finished film, no new encoding
     node gertie.cjs info <file.mp4>            what a file says about itself, and whether the players can follow it
     node gertie.cjs check                      tests all finished films again
     node gertie.cjs page                       rebuilds films/index.html, where all films can be tried

   The rules of a film are in references/format.md. */
const fs = require('fs'), path = require('path'), os = require('os'), crypto = require('crypto'), { spawn, execFileSync } = require('child_process'), chrome = require('./chrome.cjs');

const KIT = path.join(__dirname, '..'), FPS = 30, GAP = 8, MAX = 5e6;
const read = f => fs.readFileSync(f, 'utf8'), json = f => JSON.parse(read(f));
const die = m => { console.error('STOP: ' + m); process.exit(1); };
const argv = process.argv.slice(2), flags = Object.fromEntries(argv.filter(a => a.startsWith('--')).map(a => { const [k, ...v] = a.slice(2).split('='); return [k, v.length ? v.join('=') : true]; }));
const [cmd, ...args] = argv.filter(a => !a.startsWith('--'));

// ---- the project: the nearest folder above that has films/recipes.json
let ROOT = process.cwd();
while (!fs.existsSync(path.join(ROOT, 'films/recipes.json'))) { const up = path.dirname(ROOT); if (up === ROOT) { ROOT = null; break; } ROOT = up; }
const standalone = ['info', 'tag', 'doctor', undefined, 'help'].includes(cmd);
if (!ROOT && cmd !== 'start' && !standalone) die('no films/recipes.json here or above. Run "node gertie.cjs start" in the project folder to begin.');
const DIR = path.join(ROOT || process.cwd(), 'films'), LIST = path.join(DIR, 'films.json');
if (cmd === 'start') { fs.mkdirSync(DIR, { recursive: true }); if (!fs.existsSync(path.join(DIR, 'recipes.json'))) fs.writeFileSync(path.join(DIR, 'recipes.json'), JSON.stringify({ defaults: { size: [390, 200], scale: 3 }, films: {} }, null, 2) + '\n'); if (!fs.existsSync(path.join(DIR, '.gitignore'))) fs.writeFileSync(path.join(DIR, '.gitignore'), 'look/\n'); }
if (!standalone) for (const d of ['files', 'posters', 'scenes', 'art', 'look']) fs.mkdirSync(path.join(DIR, d), { recursive: true });
let BOOK = { films: {} };
if (!standalone) try { BOOK = json(path.join(DIR, 'recipes.json')); BOOK.films ||= {}; } catch (e) { die('films/recipes.json cannot be read: ' + e.message); }
const manifest = () => fs.existsSync(LIST) ? json(LIST) : { version: 1, films: [] };
const save = m => { const o = Object.keys(BOOK.films), n = f => { const i = o.indexOf(f.name); return i < 0 ? 999 : i; }; m.films.sort((a, b) => n(a) - n(b) || (+a.variant || 0) - (+b.variant || 0)); fs.writeFileSync(LIST + '.tmp', JSON.stringify(m, null, 1) + '\n'); fs.renameSync(LIST + '.tmp', LIST); };
const has = n => { try { execFileSync(n, ['-version'], { stdio: 'ignore' }); return true; } catch { return false; } };
const need = () => { for (const n of ['ffmpeg', 'ffprobe']) if (!has(n)) die(n + ' was not found. Install ffmpeg (macOS: brew install ffmpeg, Debian and Ubuntu: apt install ffmpeg, Windows: winget install ffmpeg).'); };

// ---- recipes
const KNOWN = { title: 1, note: 1, scene: 1, params: 1, colors: 1, size: 1, scale: 1, opening: 1, loop: 1, pace: 1, clock: 1, camera: 1, grade: 1, fade: 1, mask: 1, seeThrough: 1, edge: 1, picture: 1, quality: 1, ink: 1, variants: 1, steps: 1 };
const film = name => BOOK.films[name] || die(`no film called "${name}". There are: ${Object.keys(BOOK.films).join(', ') || 'none yet'}`);
/** The variants of a film: names from "variants", or 1 to "steps", or just one without a name */
const variants = name => { const f = film(name); return f.steps ? [...Array.from({ length: f.steps }, (_, i) => String(i + 1)), ...Object.keys(f.variants || {})] : f.variants ? Object.keys(f.variants) : ['']; };
function wanted(name, list) {
  if (!list) return variants(name); const all = variants(name), out = [];
  for (const p of list.split(',')) { const m = p.match(/^(\d+)-(\d+)$/); for (const v of m ? Array.from({ length: Math.max(0, m[2] - m[1] + 1) }, (_, i) => String(+m[1] + i)) : [p]) all.includes(v) ? out.push(v) : die(`${name} has no variant "${v}". It has: ${all.join(', ') || 'none'}`); }
  return [...new Set(out)];
}
function recipe(name, variant) {
  const f = film(name), extra = (f.variants || {})[variant] || {}, bad = m => die(`${name}: ${m}`);
  for (const k of [...Object.keys(f), ...Object.keys(extra)]) if (!KNOWN[k]) bad(`"${k}" is not a setting. Settings: ${Object.keys(KNOWN).join(', ')}. Numbers of your own go into "params"`);
  const r = { size: [390, 200], scale: 3, opening: 5, loop: 24, pace: 1, clock: 12, ...BOOK.defaults, ...f, ...extra, params: { ...(BOOK.defaults || {}).params, ...f.params, ...extra.params } }; delete r.variants; delete r.steps;
  const [W, H] = r.size, k = r.scale, whole = v => Number.isInteger(+(v * FPS).toFixed(6));
  if (!(Array.isArray(r.size) && W > 0 && H > 0) || !Number.isInteger(W * k) || W * k % 2 || !Number.isInteger(H * k) || H * k % 4) bad(`size x scale must give a whole even width and a height that can be divided by 4. It gives ${W * k} x ${H * k}`);
  if (W * k > 1920 || W * k > 1088 && H * k * 1.5 + GAP > 1088 || H * k * 1.5 + GAP > 1920) bad(`${W * k} x ${H * k * 1.5 + GAP} with the mask is more than older phones can decode. Keep it inside 1920 x 1088, or 1088 x 1920`);
  if (r.opening === false) r.opening = 0; if (r.loop === false) r.loop = 0;
  if (!(r.opening === 0 || r.opening >= .5 && r.opening <= 10) || !whole(r.opening)) bad('opening goes from 0.5 to 10 seconds, or 0 for none');
  if (!(r.loop === 0 || r.loop >= 3 && r.loop <= 30) || !whole(r.loop)) bad('loop goes from 3 to 30 seconds, or 0 to stay on the last picture');
  if (!r.opening && !r.loop) bad('there is neither an opening nor a loop');
  if (r.colors) { if (!Array.isArray(r.colors) || r.colors.length > 6 || r.colors.some(c => !/^#[0-9a-f]{6}$/i.test(c))) bad('colors is a list of up to six colours like #1a2b3c'); }
  if (r.fade) { const { from, to } = r.fade; if (!(from >= 0 && from < to && to <= H)) bad(`fade is false, or {"from":140,"to":198}: points from the top, 0 to ${H}`); }
  const z = r.camera?.zoom ?? 1; if (z < 1 || z > 3) bad('camera.zoom goes from 1 to 3');
  if (!r.seeThrough && r.camera && (Math.abs(r.camera.x || 0) > W / 2 * (1 - 1 / z) + .01 || Math.abs(r.camera.y || 0) > H / 2 * (1 - 1 / z) + .01)) bad(`camera.x and y would show an empty edge. At zoom ${z} they can be up to ${(W / 2 * (1 - 1 / z)).toFixed(0)} and ${(H / 2 * (1 - 1 / z)).toFixed(0)}`);
  const data = f => { const p = path.resolve(DIR, f); if (!fs.existsSync(p)) bad('picture not found: ' + p); return `data:image/${path.extname(p).slice(1).toLowerCase().replace('jpg', 'jpeg').replace('svg', 'svg+xml')};base64,` + fs.readFileSync(p).toString('base64'); };
  if (r.scene === 'picture') { if (!r.picture) bad('a picture scene needs "picture": a file inside films/'); r.pictureData = data(r.picture); }
  if (r.mask) r.maskData = data(r.mask);
  let own = null; if (r.scene !== 'picture') { const at = e => path.join(DIR, 'scenes', r.scene + e); own = fs.existsSync(at('.glsl')) ? { glsl: read(at('.glsl')) } : fs.existsSync(at('.js')) ? { js: read(at('.js')) } : (BOOK.scripts || []).length ? null : bad(`the scene "${r.scene}" is not in films/scenes. Write ${r.scene}.glsl or ${r.scene}.js there`); }
  return { r, own, step: +variant || 0 };
}

// ---- the page that draws
async function page() {
  const p = await chrome.open(); for (const f of ['gl.js', 'scene.js']) await p.run(read(path.join(KIT, 'assets/draw', f)) + '\n;0');
  // a project may bring scripts and pictures of its own that several scenes share
  for (const f of BOOK.scripts || []) await p.run(read(path.join(DIR, f)) + '\n;0');
  const art = path.join(DIR, 'art'), pics = {}; for (const f of fs.readdirSync(art)) if (/\.(png|jpe?g|webp|svg)$/i.test(f)) pics[path.parse(f).name] = `data:image/${path.extname(f).slice(1).toLowerCase().replace('jpg', 'jpeg').replace('svg', 'svg+xml')};base64,` + fs.readFileSync(path.join(art, f)).toString('base64');
  await p.call('a => SceneKit.load(a)', pics); return p;
}
const begin = (p, x) => p.call('async (r, o, s) => { window.draw = await SceneKit.make(r, o, s); }', x.r, x.own, x.step);

// ---- encoding
const sizes = r => { const w = r.size[0] * r.scale, h = r.size[1] * r.scale; return { w, h, full: h * 1.5 + GAP, sw: Math.round(w / 6) * 2, sh: Math.round(h / 6) * 2, sm: Math.round((h * 1.5 + GAP) / 6) * 2 }; };
const TAGS = 'setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv';
const toYuv = z => `scale=${z.w}:${z.full}:out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p,${TAGS}`;
const toSmall = z => `scale=${z.sw}:${z.sm}:flags=area,format=rgb24`; // colours and mask: some films move only in the mask
const x264 = (q, o) => ['-c:v', 'libx264', '-profile:v', 'high', '-preset', 'slow', '-crf', String(q), '-x264-params', 'aq-mode=3:keyint=300', '-force_key_frames', '0,' + o / FPS, '-color_primaries', 'bt709', '-color_trc', 'iec61966-2-1', '-colorspace', 'bt709', '-color_range', 'tv', '-an', '-map_metadata', '-1', '-movflags', '+faststart'];
const finish = c => new Promise((y, n) => c.on('close', code => code ? n(Error('ffmpeg failed')) : y()));

/** Measures how much changes from one picture to the next, on small copies without loss */
class Steps {
  constructor(o, z) { this.o = o; this.z = z; this.s = []; this.n = 0; this.rest = Buffer.alloc(0); }
  push(d) { this.rest = Buffer.concat([this.rest, d]); const z = this.z.sw * this.z.sm * 3; while (this.rest.length >= z) { const f = Buffer.from(this.rest.subarray(0, z)); this.rest = this.rest.subarray(z); if (this.prev) this.s.push(Steps.d(this.prev, f)); if (this.n === this.o) this.first = f; this.prev = f; this.n++; } }
  static d(a, b) { let s = 0; for (let i = 0; i < a.length; i++) s += Math.abs(a[i] - b[i]); return s / a.length; }
  /** Is the join, or any other moment, a visible jump against the steps around it */
  judge() {
    const o = this.o, bad = []; if (this.n <= o) return { join: 0, step: 0, bad };
    const l = this.s.slice(o), sort = [...l].sort((a, b) => a - b), p95 = sort[Math.floor(sort.length * .95)], max = sort.at(-1), join = Steps.d(this.prev, this.first);
    if (join > Math.max(.08, 1.5 * p95)) bad.push(`the loop jumps where it starts again: ${join.toFixed(2)} against ${p95.toFixed(2)}. Something does not end where it began`);
    if (o) { const into = this.s[o - 1], near = Math.max(...this.s.slice(Math.max(0, o - 20), o - 1), ...this.s.slice(o, o + 20)); if (into > Math.max(.08, 1.6 * near)) bad.push(`the intro jumps into the loop: ${into.toFixed(2)} against ${near.toFixed(2)}`); }
    if (max > Math.max(.5, 3 * p95)) bad.push(`something jumps ${((l.indexOf(max) + 1) / FPS).toFixed(1)} s into the loop: ${max.toFixed(2)} against ${p95.toFixed(2)}`);
    if (p95 < .002) bad.push('nothing moves in the loop');
    return { join: +join.toFixed(3), step: +p95.toFixed(3), bad };
  }
  get bright() { let s = 0; const f = this.first || this.prev, n = this.z.sw * (this.z.sh >> 1); for (let i = 0; i < n; i++) s += .299 * f[i * 3] + .587 * f[i * 3 + 1] + .114 * f[i * 3 + 2]; return s / n; }
}

// ---- the tag: one line of JSON in the comment of the mp4. Players read it and need nothing else
const tagOf = (st, z, ink) => ({ gertie: 1, fps: FPS, ...(st.o ? { intro: [0, st.o] } : {}), ...(st.n > st.o ? { loop: [st.o, st.n] } : {}), color: [0, 0, z.w, z.h], mask: [0, z.h + GAP, z.w, z.h / 2], ink: ink || (st.bright > 140 ? 'dark' : 'light') });
const probe = f => fs.existsSync(f) ? JSON.parse(execFileSync('ffprobe', ['-v', 'error', '-show_streams', '-show_format', '-show_entries', 'packet=pts_time,flags', '-of', 'json', f], { maxBuffer: 2e8 })) : die('not found: ' + f);
function writeTag(f, t) { const o = f.replace(/\.mp4$/i, '') + '.tagged.mp4'; execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', f, '-map', '0:v:0', '-c', 'copy', '-map_metadata', '-1', '-movflags', '+faststart', '-metadata', 'comment=' + JSON.stringify(t), o]); fs.renameSync(o, f); }
function tagIn(q) { const c = q.format.tags?.comment; if (!c || !c.includes('"gertie"')) return null; try { return JSON.parse(c); } catch { return { damaged: c }; } }
/** Can the players follow this file? Used on every film, whoever made it */
function gates(f, max = MAX) {
  const bad = [], q = probe(f), v = q.streams.find(s => s.codec_type === 'video'); if (!v) return ['there is no picture in the file'];
  const n = q.packets.length, fps = +v.r_frame_rate.split('/')[0] / +v.r_frame_rate.split('/')[1], keys = q.packets.filter(p => p.flags[0] === 'K').map(p => +p.pts_time), t = tagIn(q), z = +q.format.size;
  if (q.streams.length > 1) bad.push('there is more in the file than the picture (sound?)');
  if (v.codec_name !== 'h264' || v.pix_fmt !== 'yuv420p') bad.push(`${v.codec_name} ${v.pix_fmt}: only h264 yuv420p plays on every phone`);
  if (v.width > 1920 || v.height > 1920 || Math.min(v.width, v.height) > 1088) bad.push(`${v.width} x ${v.height} is more than older phones can decode`);
  if ([v.color_space, v.color_transfer, v.color_primaries].join() !== 'bt709,iec61966-2-1,bt709') bad.push('the colour tags are not bt709, iec61966-2-1, bt709: Apple would show other colours than Android');
  if (z > max) bad.push(`${(z / 1e6).toFixed(1)} MB, the limit is ${max / 1e6} MB. Raise "quality" by 2 or shorten the loop`);
  if (!fs.readFileSync(f).subarray(0, 65536).includes('moov')) bad.push('the index is at the end of the file');
  if (!t) { bad.push('there is no tag: players would repeat all of it and show the mask'); return bad; }
  const range = a => Array.isArray(a) && a.length === 2 && a.every(Number.isInteger) && a[0] >= 0 && a[0] < a[1] && a[1] <= n, rect = a => a === undefined || Array.isArray(a) && a.length === 4 && a.every(Number.isInteger) && a[0] >= 0 && a[1] >= 0 && a[2] > 0 && a[3] > 0 && a[0] + a[2] <= v.width && a[1] + a[3] <= v.height;
  if (t.gertie !== 1 || t.fps !== fps) bad.push(`the tag says version ${t.gertie} and ${t.fps} pictures a second, the file has ${fps}`);
  if (!t.intro && !t.loop) bad.push('the tag has neither intro nor loop');
  for (const k of ['intro', 'loop']) if (t[k]) { if (!range(t[k])) bad.push(`${k} ${JSON.stringify(t[k])} names frames that are not there, the file has ${n}`); else if (!keys.some(x => Math.abs(x - t[k][0] / fps) < .001)) bad.push(`no key frame at frame ${t[k][0]}: players cannot jump there without a stutter`); }
  if (!rect(t.color) || !rect(t.mask)) bad.push('color or mask names pixels that are not there');
  const last = Math.max(t.intro?.[1] || 0, t.loop?.[1] || 0); if (last < n) bad.push(`${n - last} pictures at the end are never shown`);
  return bad;
}
const sha = f => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
function enter(name, variant, title, st, extra = {}) {
  const id = variant ? `${name}-${variant}` : name, f = path.join(DIR, 'files', id + '.mp4'), poster = path.join(DIR, 'posters', id + '.png'), tag = tagIn(probe(f)), [, , w, h] = tag.color, z = st.z, at = tag.loop ? tag.loop[0] : tag.intro[1] - 1;
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-ss', String(at / FPS), '-i', f, '-frames:v', '1', '-filter_complex', `[0]split[a][b];[a]crop=${w}:${h}:0:0,scale=${z.sw}:${z.sh},format=rgb24[c];[b]crop=${tag.mask[2]}:${tag.mask[3]}:0:${tag.mask[1]},scale=${z.sw}:${z.sh}:out_range=pc,format=gray[m];[c][m]alphamerge`, poster]);
  const m = manifest(), e = { id, name, variant, title, file: 'files/' + id + '.mp4', poster: 'posters/' + id + '.png', bytes: fs.statSync(f).size, sha256: sha(f), tag, join: st.r.join, step: st.r.step, ...extra };
  m.films = m.films.filter(x => x.id !== id); m.films.push(e); save(m); return e;
}
const seconds = a => a ? +((a[1] - a[0]) / FPS).toFixed(2) + ' s' : 'none';
const report = (id, bytes, tag, r, bad, t) => console.log(`${bad.length ? 'FAIL' : 'ok  '} ${id}  ${(bytes / 1e6).toFixed(2)} MB, intro ${seconds(tag.intro)}, loop ${seconds(tag.loop)}${tag.loop ? `, join ${r.join} against ${r.step}` : ''}${t ? `, made in ${t} s` : ''}${bad.map(b => '\n       ' + b).join('')}`);
/** A film that fails is put aside, and the one before stays in use */
function settle(tmp, id, name, variant, title, st, bad, t, extra) {
  const tag = tagIn(probe(tmp));
  if (bad.length && !flags.anyway) { report(id, fs.statSync(tmp).size, tag, st.r, bad); const k = path.join(DIR, 'look', id + '-refused.mp4'); fs.renameSync(tmp, k); console.log('       kept for a look at ' + k + '. The film before, if any, is untouched'); return false; }
  fs.renameSync(tmp, path.join(DIR, 'files', id + '.mp4')); const e = enter(name, variant, title, st, extra); report(id, e.bytes, e.tag, st.r, bad, t); return true;
}

async function make(p, name, variant) {
  const t0 = Date.now(), x = recipe(name, variant), z = sizes(x.r), id = variant ? `${name}-${variant}` : name, tmp = path.join(DIR, 'files', '.' + id + '.mp4');
  const o = Math.round(x.r.opening * FPS), N = o + Math.round(x.r.loop * FPS), st = new Steps(o, z); await begin(p, x);
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'png', '-i', '-', '-filter_complex', `[0]split[a][b];[a]${toYuv(z)}[v];[b]${toSmall(z)}[s]`, '-map', '[v]', ...x264(x.r.quality || 26, o), tmp, '-map', '[s]', '-f', 'rawvideo', '-'], { stdio: ['pipe', 'pipe', 'inherit'] });
  ff.stdout.on('data', d => st.push(d)); ff.stdin.on('error', () => {}); const done = finish(ff); done.catch(() => {});
  for (let n = 0; n < N; n += 6) for (const s of await p.call('a => a.map(t => draw(t).toDataURL("image/png").split(",")[1])', Array.from({ length: Math.min(6, N - n) }, (_, i) => (n + i - o) / FPS))) if (!ff.stdin.write(Buffer.from(s, 'base64'))) await new Promise(y => ff.stdin.once('drain', y));
  ff.stdin.end(); await done; st.r = st.judge(); writeTag(tmp, tagOf(st, z, x.r.ink));
  return settle(tmp, id, name, variant, (x.r.title || name) + (variant && !film(name).variants?.[variant]?.title ? `, ${variant}` : ''), st, [...st.r.bad, ...gates(tmp)], Math.round((Date.now() - t0) / 1000));
}
async function makeAll(jobs) {
  const n = Math.min(jobs.length, Math.max(1, Math.min(4, Math.floor(os.cpus().length / 2.5)))), q = [...jobs]; let ok = 0;
  console.log(`${jobs.length} film${jobs.length > 1 ? 's' : ''}, ${n} at a time`);
  await Promise.all(Array.from({ length: n }, async () => { const p = await page(); try { for (let j; j = q.shift();) if (await make(p, ...j).catch(e => { console.log(`FAIL ${j.filter(Boolean).join('-')}  ${e.message}`); return false; })) ok++; } finally { await p.close(); } }));
  html(); console.log(`${ok} of ${jobs.length} made`); if (ok < jobs.length) process.exitCode = 1;
}

// ---- a video from somewhere else
const span = (k, n) => { const v = flags[k]; if (v === undefined) return null; const m = /^(\d+)-(\d+)$/.exec(v); if (!m || +m[1] >= +m[2] || +m[2] > n) die(`--${k}=from-to: frame numbers, the end not included. The video has ${n} at ${FPS} a second`); return [+m[1], +m[2]]; };
async function bring(src, name) {
  if (!src || !fs.existsSync(src)) die('not found: ' + src); if (!/^[a-z0-9-]+$/.test(name || '')) die('give it a name in small letters, digits and hyphens');
  const q = probe(src), v = q.streams.find(s => s.codec_type === 'video'); if (!v) die('there is no picture in that file');
  if (!(+v.duration || +q.format.duration) || /^(png|webp|bmp|tiff)$/.test(v.codec_name) && !(+v.nb_frames > 1)) die('that is a still picture. Copy it into films/art and add a recipe with "scene": "picture", so that it moves');
  if (/smpte2084|arib-std-b67/.test(v.color_transfer || '')) die('that video is HDR. Ask for an SDR export, a guess at the colours would look wrong');
  // what shape
  const old = tagIn(q); if (old?.mask) die('that file is a film already. "tag" changes its ranges');
  const m = /^(\d+)x(\d+)$/.exec(flags.size || ''), k = 3; let w = v.width, h = v.height; if (m) { w = m[1] * k; h = m[2] * k; }
  const room = Math.min(1, 1920 / w, w > 1088 ? (1088 - GAP) / 1.5 / h : (1920 - GAP) / 1.5 / h); w = Math.floor(w * room / 2) * 2; h = Math.floor(h * room / 4) * 4; const z = { w, h, full: h * 1.5 + GAP, sw: Math.round(w / 6) * 2, sh: Math.round(h / 6) * 2, sm: Math.round((h * 1.5 + GAP) / 6) * 2 };
  if (v.width < w) console.log(`note: the source is ${v.width} wide and the film ${w}, so it will look soft`);
  const clear = /yuva|rgba|bgra|argb|abgr|gbrap|ya8|ya16/.test(v.pix_fmt) || v.tags?.alpha_mode === '1' || v.tags?.ALPHA_MODE === '1'; // ffmpeg drops transparency on its own unless every step is told to keep it
  const D = +(v.duration || q.format.duration), n = Math.floor(D * FPS + .5), base = `fps=${FPS},scale=${w}:${h}:force_original_aspect_ratio=increase:flags=lanczos,crop=${w}:${h},setsar=1${clear ? ',format=gbrap' : ''}`, cut = (from, to) => `trim=start_frame=${from}:end_frame=${to},setpts=PTS-STARTPTS`;
  // which frames
  let o, N, g; const si = span('intro', n), sl = span('loop', n), how = [sl && 'loop', flags.loops && 'loops', flags.close && 'close', flags.once && 'once'].filter(Boolean);
  if (how.length !== 1) die(`say how it repeats, with one of these. --intro=0-105 --loop=105-${n}, --loops, --close or --once. The video has ${n} frames at ${FPS} a second`); if (si && !sl) die('--intro needs --loop too: which frames repeat');
  if (sl) { const i = si || (sl[0] ? [0, sl[0]] : null); o = i ? i[1] - i[0] : 0; N = o + sl[1] - sl[0]; g = i ? `[0:v]${base},split[p][q];[p]${cut(...i)}[p1];[q]${cut(...sl)}[q1];[p1][q1]concat=n=2:v=1[z]` : `[0:v]${base},${cut(...sl)}[z]`; }
  else if (flags.once) { o = N = n; g = `[0:v]${base},${cut(0, n)}[z]`; }
  else if (flags.loops) { o = 0; N = n; g = `[0:v]${base},${cut(0, n)}[z]`; }
  else { o = 0; N = n - FPS; if (N < 3 * FPS) die('too short to close: it needs at least 4 seconds'); g = `[0:v]${base},split[p][q];[p]${cut(FPS, n)}[p1];[q]${cut(0, FPS)}[q1];[p1][q1]xfade=transition=fade:duration=1:offset=${(N - FPS) / FPS}[z]`; }
  if (N - o > 30 * FPS) die('a loop is 30 s at most'); if (N > o && N - o < 3 * FPS) die('a loop is 3 s at least'); if (o > 15 * FPS) die('an intro is 15 s at most');
  // the mask: transparency of the source, and the fade asked for
  const fd = flags.fade ? String(flags.fade).split('-').map(Number) : null, high = m ? +m[2] : h / k; if (fd && !(fd[0] >= 0 && fd[0] < fd[1] && fd[1] <= high)) die(`--fade=from-to: points from the top, 0 to ${Math.floor(high)}. A point is ${k} pixels unless --size says otherwise`);
  const lum = fd ? `st(0,clip(((Y+0.5)/${h / 2}*${high}-${fd[0]})/${fd[1] - fd[0]},0,1));255*(1-ld(0)*ld(0)*(3-2*ld(0)))` : '255', sheet = `color=white:s=${w}x${h / 2}:r=${FPS},format=gray,geq=lum='${lum}',loop=-1:1`;
  const lay = (clear ? `[z]split[z1][z2];[z1]format=rgb24[col];[z2]format=gbrap,alphaextract,scale=${w}:${h / 2},format=gray[al];${sheet}[gr];[al][gr]blend=all_mode=multiply:shortest=1[mk]` : `[z]format=rgb24[col];${sheet}[mk]`) + `;[col]pad=${w}:${h + GAP},fillborders=bottom=${GAP}:mode=smear[top];[mk]format=rgb24[bot];[top][bot]vstack=shortest=1[full]`;
  const dec = clear && /^vp[89]$/.test(v.codec_name) ? ['-c:v', v.codec_name === 'vp9' ? 'libvpx-vp9' : 'libvpx'] : [], tmp = path.join(DIR, 'files', '.' + name + '.mp4'); let st;
  for (const crf of flags.quality ? [+flags.quality] : [21, 24, 26, 28, 30, 32]) {
    st = new Steps(o, z); const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', ...dec, '-i', src, '-filter_complex', `${g};${lay};[full]trim=end_frame=${N},split[a][b];[a]${toYuv(z)}[v];[b]${toSmall(z)}[s]`, '-map', '[v]', ...x264(crf, o === N ? 0 : o), tmp, '-map', '[s]', '-f', 'rawvideo', '-'], { stdio: ['ignore', 'pipe', 'inherit'] });
    ff.stdout.on('data', d => st.push(d)); await finish(ff); if (fs.statSync(tmp).size <= MAX * .7) break;
  }
  st.r = st.judge(); writeTag(tmp, tagOf(st, z, flags.ink)); if (!settle(tmp, name, name, '', flags.title || name, st, [...st.r.bad, ...gates(tmp)], 0, { from: path.basename(src) })) process.exitCode = 1; html();
}

function html() { fs.writeFileSync(path.join(DIR, 'index.html'), read(path.join(KIT, 'assets/try.html')).replace('/*FILMS*/null', () => JSON.stringify(manifest().films).replace(/</g, '\\u003c'))); }

const commands = {
  start() { html(); console.log('ready: ' + DIR + '\nNext: write a scene into films/scenes, a recipe into films/recipes.json, then "look" and "make". Or "bring" a video.'); },
  doctor() { const l = [['Node 18 or newer', +process.versions.node.split('.')[0] >= 18, 'nodejs.org'], ['ffmpeg', has('ffmpeg'), 'brew install ffmpeg, apt install ffmpeg or winget install ffmpeg'], ['ffprobe', has('ffprobe'), 'comes with ffmpeg'], ['Google Chrome', !!chrome.find(), 'google.com/chrome, or set CHROME to its path. Only needed to draw, not for "bring"']]; for (const [n, ok, how] of l) console.log(`${ok ? 'ok     ' : 'MISSING'} ${n}${ok ? '' : ': ' + how}`); if (l.some(x => !x[1])) process.exitCode = 1; },
  list() { const m = manifest().films; for (const k of Object.keys(BOOK.films)) { const f = m.filter(x => x.name === k).length, v = variants(k); console.log(`${k.padEnd(16)} ${(BOOK.films[k].title || '').padEnd(28)} ${f} of ${v.length} made${v[0] ? '  (' + (v.length > 8 ? `${v[0]} to ${v.at(-1)}` : v.join(', ')) + ')' : ''}`); } for (const x of m.filter(x => !BOOK.films[x.name])) console.log(`${x.name.padEnd(16)} brought in from ${x.from}`); },
  async look() {
    const [name, v] = args; if (!name) die('which film?'); const x = recipe(name, wanted(name, v || variants(name)[0])[0]), p = await page(), { opening: O, loop: L } = x.r, id = v ? `${name}-${v}` : name;
    try { await begin(p, x); const t = O && L ? [-.8 * O, -.55 * O, -.25 * O, 0, L * .35, L * .7] : L ? [0, L / 6, L / 3, L / 2, L * .7, L * .85] : [-.95, -.75, -.5, -.25, -.1, -1 / FPS / O].map(v => v * O), f = path.join(DIR, 'look', id + '.png'); fs.writeFileSync(f, Buffer.from(await p.call('(r, t, n) => SceneKit.sheet(draw, r, t, n)', x.r, t, t.map(s => s < 0 ? `intro, ${(s + O).toFixed(1)} s` : `loop, ${s.toFixed(1)} s`)), 'base64')); console.log(f); } finally { await p.close(); }
  },
  async make() { need(); const [name, v] = args; if (!name) die('which film? A name or all'); const jobs = (name === 'all' ? Object.keys(BOOK.films) : name.split(',')).flatMap(k => wanted(k, v).map(w => { recipe(k, w); return [k, w]; })); if (!jobs.length) die('there are no recipes yet'); await makeAll(jobs); },
  async bring() { need(); await bring(...args); },
  tag() { need(); const f = path.resolve(args[0] || die('which file?')), q = probe(f), n = q.packets.length, t = tagIn(q) || { gertie: 1, fps: FPS }; for (const k of ['intro', 'loop']) if (flags[k] === 'none') delete t[k]; else { const s = span(k, n); if (s) t[k] = s; } for (const k of ['color', 'mask']) if (flags[k]) t[k] = String(flags[k]).split(',').map(Number); if (flags.ink) t.ink = flags.ink;
    const o = f.replace(/\.mp4$/i, '') + '.new.mp4'; fs.copyFileSync(f, o); writeTag(o, t); const bad = gates(o); console.log(JSON.stringify(t)); if (bad.length && !flags.anyway) { fs.rmSync(o); die('the file was not changed:\n       ' + bad.join('\n       ')); } fs.renameSync(o, f);
    if (ROOT) { const m = manifest(), e = m.films.find(x => path.join(DIR, x.file) === f); if (e) { Object.assign(e, { tag: t, bytes: fs.statSync(f).size, sha256: sha(f) }); save(m); html(); } } },
  info() { need(); const f = path.resolve(args[0] || die('which file?')); if (!fs.existsSync(f)) die('not found: ' + f); console.log(JSON.stringify(tagIn(probe(f)))); const b = gates(f); console.log(b.length ? b.map(x => 'not ready: ' + x).join('\n') : 'ready for the players'); if (b.length) process.exitCode = 1; },
  check() { need(); const m = manifest().films, all = m.filter(x => !args[0] || x.name === args[0]); let n = 0; for (const x of all) { const f = path.join(DIR, x.file), b = !fs.existsSync(f) ? ['the file is gone'] : [...gates(f), ...(sha(f) !== x.sha256 ? ['the file changed after it was listed'] : [])]; if (b.length) { n++; report(x.id, x.bytes, x.tag, x, b); } } for (const f of fs.readdirSync(path.join(DIR, 'files'))) if (f.endsWith('.mp4') && !f.startsWith('.') && !m.some(x => x.file === 'files/' + f)) { n++; console.log(`FAIL ${f}  is not in films.json`); } console.log(`${all.length} films, ${n} with a problem`); if (n) process.exitCode = 1; },
  page() { html(); console.log(path.join(DIR, 'index.html')); },
};
if (!commands[cmd]) { console.log(read(__filename).match(/\/\*([\s\S]*?)\*\//)[1].trim()); process.exit(cmd && cmd !== 'help' ? 1 : 0); }
Promise.resolve().then(commands[cmd]).catch(e => die(e.message));
