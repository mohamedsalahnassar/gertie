/* Everything about pictures and files: where colours and mask lie, encoding, decoding small copies, measuring joins, PNG files and contact sheets. */
const fs = require('fs'), path = require('path'), zlib = require('zlib'), os = require('os'), { spawn, execFileSync } = require('child_process');
const Film = require('../assets/film.js'), Timeline = require('../assets/timeline.js');

const GAP = 8, even = v => Math.max(2, 2 * Math.round(v / 2));
/** Where colours and mask lie for a picture of w x h. The mask has half the size, below or beside, whichever keeps the longer side shorter: that is what decoders are short of */
function layout(w, h, masked, place) {
  if (!masked) return { w, h, W: w, H: h, color: null, mask: null };
  const mh = 2 * Math.ceil(h / 4), mw = 2 * Math.ceil(w / 4), below = place ? place === 'below' : Math.max(w, h + GAP + mh) <= Math.max(w + GAP + mw, h);
  return below ? { w, h, W: w, H: h + GAP + mh, color: [0, 0, w, h], mask: [0, h + GAP, w, mh], below } : { w, h, W: w + GAP + mw, H: h, color: [0, 0, w, h], mask: [w + GAP, 0, mw, h], below };
}

/** Puts one picture (premultiplied rgba) into the frame of the film. cover: how solid each point of the mask may be at most, 0-1, or null */
function packer(l, cover, edge) {
  const { w, h, W, H } = l; if (!l.mask) return src => src;
  const out = Buffer.alloc(W * H * 4, 255), o32 = new Uint32Array(out.buffer, out.byteOffset, W * H), [mx, my, mw, mh] = l.mask;
  // empty parts take the colour of what is near, or edges would turn dark when a phone scales the picture. A small picture of the solid parts, twice made coarser. Farther away it is one colour for the whole film: what changes there costs as much as what is seen
  const C = 16, gw = Math.ceil(w / C) + 1, gh = Math.ceil(h / C) + 1, levels = [[gw, gh]]; for (let i = 0; i < 2; i++) levels.push(levels.at(-1).map(v => Math.ceil(v / 2)));
  const grid = levels.map(([a, b]) => new Float32Array(a * b * 4)), all = [0, 0, 0, 0]; let E = edge ? [1, 3, 5].map(i => parseInt(edge.slice(i, i + 2), 16)) : null;
  const fill = src => {
    grid.forEach(g => g.fill(0)); const g0 = grid[0];
    for (let y = 0; y < h; y += 2) for (let x = 0, i = y * w * 4, r = (y / C | 0) * gw; x < w; x += 2, i += 8) { const a = src[i + 3]; if (a) { const c = (r + (x / C | 0)) * 4; g0[c] += src[i]; g0[c + 1] += src[i + 1]; g0[c + 2] += src[i + 2]; g0[c + 3] += a; } }
    for (let n = 1; n < grid.length; n++) { const [a, b] = levels[n - 1], [p] = levels[n], g = grid[n - 1], q = grid[n]; for (let y = 0; y < b; y++) for (let x = 0; x < a; x++) { const i = (y * a + x) * 4, j = ((y >> 1) * p + (x >> 1)) * 4; for (let k = 0; k < 4; k++) q[j + k] += g[i + k]; } }
    const full = 255 * C * C / 4; if (!E) { for (let i = 0; i < g0.length; i++) all[i & 3] += g0[i]; if (all[3] > full) E = all.slice(0, 3).map(v => 255 * v / all[3]); } const F = E || [0, 0, 0];
    for (let n = grid.length - 1; n >= 0; n--) { // each coarse colour is handed down, and gives way to the finer one where there is something
      const [a, b] = levels[n], [p, q] = levels[n + 1] || [1, 1], g = grid[n], u = grid[n + 1] || F;
      for (let y = 0; y < b; y++) { const fy = Math.max(0, y / 2 - .25), y0 = Math.min(q - 1, fy | 0), y1 = Math.min(q - 1, y0 + 1), ty = fy - y0; for (let x = 0; x < a; x++) { const i = (y * a + x) * 4, s = g[i + 3], t = Math.min(1, s / full * 8), fx = Math.max(0, x / 2 - .25), x0 = Math.min(p - 1, fx | 0), x1 = Math.min(p - 1, x0 + 1), tx = fx - x0;
        for (let k = 0; k < 3; k++) { const c = (u[(y0 * p + x0) * 4 + k] * (1 - tx) + u[(y0 * p + x1) * 4 + k] * tx) * (1 - ty) + (u[(y1 * p + x0) * 4 + k] * (1 - tx) + u[(y1 * p + x1) * 4 + k] * tx) * ty; g[i + k] = s ? c * (1 - t) + 255 * g[i + k] / s * t : c; } } }
    }
  };
  const rowA = new Int32Array(mh), rowB = new Int32Array(mh), rowT = new Float32Array(mh), colA = new Int32Array(mw), colB = new Int32Array(mw), colT = new Float32Array(mw), axis = (n, m, A, B, T) => { for (let j = 0; j < m; j++) { const c = Math.max(0, (j + .5) * n / m - .5); A[j] = c; B[j] = Math.min(n - 1, A[j] + 1); T[j] = c - A[j]; } }; axis(h, mh, rowA, rowB, rowT); axis(w, mw, colA, colB, colT);
  // the colour of clear parts, one for 4 x 4 points: nobody sees it, and it changes slowly
  const qw = Math.ceil(w / 4), line = new Float32Array(qw * 3), flat = new Uint32Array(qw), g = grid[0], lay = y => {
    const fy = Math.max(0, (y + 2) / C - .5), y0 = fy | 0, y1 = Math.min(gh - 1, y0 + 1), ty = fy - y0;
    for (let q = 0; q < qw; q++) { const fx = Math.max(0, (q * 4 + 2) / C - .5), x0 = fx | 0, x1 = Math.min(gw - 1, x0 + 1), tx = fx - x0, A = (y0 * gw + x0) * 4, B = (y0 * gw + x1) * 4, D = (y1 * gw + x0) * 4, F = (y1 * gw + x1) * 4; for (let k = 0; k < 3; k++) line[q * 3 + k] = (g[A + k] * (1 - tx) + g[B + k] * tx) * (1 - ty) + (g[D + k] * (1 - tx) + g[F + k] * tx) * ty; flat[q] = 0xff000000 | (line[q * 3 + 2] + .5) << 16 | (line[q * 3 + 1] + .5) << 8 | (line[q * 3] + .5); }
  };
  return raw => {
    const src = new Uint8Array(raw.buffer, raw.byteOffset, w * h * 4), s32 = raw.byteOffset % 4 ? new Uint32Array(src.slice().buffer) : new Uint32Array(raw.buffer, raw.byteOffset, w * h); let clear = false; for (let i = 0; i < s32.length; i++) if (s32[i] >>> 24 !== 255) { clear = true; break; }
    if (clear) fill(src);
    for (let y = 0; y < h; y++) {
      const d = y * W, s = y * w; if (!clear) { o32.set(s32.subarray(s, s + w), d); continue; } if (!(y & 3)) lay(y);
      for (let x = 0; x < w; x++) {
        const v = s32[s + x], a = v >>> 24; if (a === 255) { o32[d + x] = v; continue; } if (!a) { o32[d + x] = flat[x >> 2]; continue; }
        const t = a > 40 ? 1 : a / 40, u = 255 / a * t, e = 1 - t, j = (x >> 2) * 3, R = Math.min(255, (v & 255) * u + line[j] * e + .5), G = Math.min(255, (v >>> 8 & 255) * u + line[j + 1] * e + .5), B = Math.min(255, (v >>> 16 & 255) * u + line[j + 2] * e + .5); // almost clear points have no colour worth keeping
        o32[d + x] = 0xff000000 | B << 16 | G << 8 | R;
      }
    }
    if (l.below) for (let j = 0; j < GAP; j++) o32.copyWithin((h + j) * W, (h - 1) * W, h * W); else for (let y = 0; y < h; y++) o32.fill(o32[y * W + w - 1], y * W + w, y * W + w + GAP);
    for (let y = 0; y < mh; y++) {
      const o = (my + y) * W + mx, A = l.below ? rowA[y] * w : y * w, B = l.below ? rowB[y] * w : A, r = rowT[y], c = y * mw;
      for (let x = 0; x < mw; x++) { let v = 255; if (clear) { const p = s32[l.below ? A + x : A + colA[x]] >>> 24, q = s32[l.below ? B + x : A + colB[x]] >>> 24; v = p === q ? p : p + (q - p) * (l.below ? r : colT[x]); } if (cover) v *= cover[c + x]; v = v + .5 | 0; o32[o + x] = 0xff000000 | v << 16 | v << 8 | v; }
    }
    return out;
  };
}
/** The part of the mask that never changes: a fade in points from the top, and a picture (bytes, one for each point of the mask) */
function covers(l, fade, high, picture) {
  if (!fade && !picture) return null; const [, , mw, mh] = l.mask, out = new Float32Array(mw * mh);
  for (let y = 0; y < mh; y++) { const t = fade ? Math.min(1, Math.max(0, ((y + .5) / mh * high - fade.from) / (fade.to - fade.from))) : 0, v = 1 - t * t * (3 - 2 * t); for (let x = 0; x < mw; x++) out[y * mw + x] = v * (picture ? picture[y * mw + x] / 255 : 1); }
  return out;
}

// ---- encoding
const COLOURS = ['-color_primaries', 'bt709', '-color_trc', 'iec61966-2-1', '-colorspace', 'bt709', '-color_range', 'tv'];
const x264 = (fps, crf, keys) => ['-c:v', 'libx264', '-profile:v', 'high', '-preset', 'slow', '-crf', String(crf), '-x264-params', `aq-mode=3:keyint=${Math.max(250, fps * 10)}:open-gop=0:threads=${Math.max(2, Math.min(6, os.cpus().length - 2))}`,
  // a little before each frame, or rounding puts the key frame one too late
  '-force_key_frames', keys.map(k => k ? ((k - .5) / fps).toFixed(6) : '0').join(','), ...COLOURS, '-an', '-map_metadata', '-1', '-video_track_timescale', String(fps * 512), '-movflags', '+faststart', '-fflags', '+bitexact', '-flags:v', '+bitexact'];
const TO_YUV = 'scale=in_range=pc:out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p,setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv';
/** Frames in, mp4 out. write() waits when the encoder is busy */
function encoder(file, l, fps, crf, keys) {
  const c = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb0', '-s', `${l.W}x${l.H}`, '-framerate', String(fps), '-i', '-', '-vf', TO_YUV, ...x264(fps, crf, keys), file], { stdio: ['pipe', 'ignore', 'pipe'] });
  let say = '', over = false; c.stderr.on('data', d => say += d); c.stdin.on('error', () => {}); const done = new Promise((y, n) => { c.on('error', n); c.on('close', code => { over = true; code ? n(Error('ffmpeg could not write the film: ' + say.trim())) : y(); }); }); done.catch(() => {});
  let busy = 0, free = null; // three pictures may wait, so that drawing and encoding go on side by side
  return { write: async b => { if (over) { await done; throw Error('ffmpeg stopped'); } busy++; c.stdin.write(Buffer.from(b), () => { busy--; free?.(); }); if (busy > 3) await Promise.race([new Promise(y => { free = y; }), done]); }, end: () => { c.stdin.end(); return done; }, stop: () => c.kill() };
}
/** Raw pictures out of ffmpeg, one at a time. The next one waits until take() is done with this one. feed: files that go in one after another */
async function pour(args, bytes, take, feed) {
  const c = spawn('ffmpeg', ['-loglevel', 'error', ...args], { stdio: [feed ? 'pipe' : 'ignore', 'pipe', 'pipe'] }); let say = '', n = 0, fill = 0, buf = Buffer.alloc(bytes), stopped = false;
  c.stderr.on('data', d => say += d); const done = new Promise((y, no) => { c.on('error', no); c.on('close', y); });
  if (feed) { c.stdin.on('error', () => {}); (async () => { for (const f of feed) if (!c.stdin.write(fs.readFileSync(f))) await Promise.race([new Promise(y => c.stdin.once('drain', y)), done]); c.stdin.end(); })().catch(() => c.kill()); }
  for await (const d of c.stdout) for (let i = 0; i < d.length && !stopped;) { const k = Math.min(bytes - fill, d.length - i); d.copy(buf, fill, i, i + k); fill += k; i += k; if (fill === bytes) { const b = buf; buf = Buffer.alloc(bytes); fill = 0; if (await take(b, n++) === false) { stopped = true; c.kill(); } } }
  const code = await done; if (code && !stopped) throw Error('ffmpeg: ' + (say.trim().split('\n').slice(-3).join('\n') || 'stopped')); return n;
}
const quote = s => s.replace(/[=;#\\\n]/g, m => '\\' + m);
/** Where key frames go: where a clip begins, and every 2 seconds inside it. A player that comes back after a pause decodes from the last one. ends: also where a clip ends */
const LONG = 2;
function keysOf(clips, fps, frames, ends) { const k = new Set(); for (const [a, b] of Object.values(clips)) { for (let f = a; f < b; f += LONG * fps) k.add(f); if (ends) k.add(b); } return [...k].filter(f => f < frames).sort((a, b) => a - b); }
/** The longest way from one key frame to the next inside a clip: { clip, frames } */
function gapOf(clips, keys) { let most = { clip: null, frames: 0 }; for (const k in clips) { const [a, b] = clips[k], l = [a, ...keys.filter(f => f > a && f < b), b]; for (let i = 1; i < l.length; i++) if (l[i] - l[i - 1] > most.frames) most = { clip: k, frames: l[i] - l[i - 1] }; } return most; }

/** Files on their way have a name of their own for every process and every use, or two runs at once would write into one another. They take their place when they are whole */
const mine = new Set(); let count = 0;
const draft = (file, end = path.extname(file)) => { const f = path.join(path.dirname(file), `.${path.basename(file, path.extname(file))}.${process.pid}-${++count}${end}`); mine.add(f); return f; };
const put = (file, data) => { const f = draft(file); fs.writeFileSync(f, data); fs.renameSync(f, file); mine.delete(f); };
process.on('exit', () => { for (const f of mine) for (const x of [f, f + '.txt']) try { fs.rmSync(x, { force: true }); } catch {} }); for (const [s, n] of [['SIGINT', 130], ['SIGTERM', 143]]) process.on(s, () => process.exit(n));
/** What a run left behind that was killed */
function sweep(dir) { for (const f of fs.existsSync(dir) ? fs.readdirSync(dir) : []) { const m = /^\..+\.(\d+)-\d+\.[a-z0-9.]+$/.exec(f); if (!m) { if (/^\.[a-z0-9-]+(\.raw|\.tag)?\.mp4(\.txt)?$/.test(f) && Date.now() - fs.statSync(path.join(dir, f)).mtimeMs > 36e5) fs.rmSync(path.join(dir, f), { force: true }); continue; } try { process.kill(+m[1], 0); } catch (e) { if (e.code === 'ESRCH') fs.rmSync(path.join(dir, f), { force: true }); } } }

/** HEVC with a second layer for transparency, as Apple makes it. ffprobe does not say so: it is a message in the description of the stream. null, or { premultiplied } */
function hevcAlpha(d) {
  if (!d || d.length < 23) return null; let i = 23; for (let n = d[22]; n-- && i + 3 <= d.length;) { let k = d[i + 1] << 8 | d[i + 2]; i += 3; for (; k-- && i + 2 <= d.length;) { const l = d[i] << 8 | d[i + 1], u = d.subarray(i + 2, i + 2 + l); i += 2 + l; if ((u[0] >> 1 & 63) === 39 && u[2] === 165 && u.length > 4 && !(u[4] & 128)) return { premultiplied: (u[4] >> 4 & 7) === 1 }; } } return null;
}
/** Writes the tag into the comment. The pictures are copied, or encoded again when there are key frames to add */
function write(file, out, tag, again) {
  const meta = out + '.txt'; fs.writeFileSync(meta, ';FFMETADATA1\ncomment=' + quote(JSON.stringify(tag)) + '\n');
  try { execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', file, '-i', meta, '-map', '0:v:0', ...(again ? ['-vf', again.vf || 'null', ...x264(again.fps, again.crf, again.keys)] : ['-c', 'copy']), '-map_metadata', '1', '-map_chapters', '-1', '-movflags', '+faststart', '-fflags', '+bitexact', out], { stdio: ['ignore', 'ignore', 'pipe'] }); }
  catch (e) { throw Error('ffmpeg could not write the tag: ' + String(e.stderr || e.message).trim()); } finally { fs.rmSync(meta, { force: true }); }
}
const probe = (f, ...more) => { try { return JSON.parse(execFileSync('ffprobe', ['-v', 'error', '-show_streams', '-show_format', ...more, '-of', 'json', f], { maxBuffer: 2e8, stdio: ['ignore', 'pipe', 'pipe'] })); } catch (e) { throw Error(`${path.basename(f)} cannot be read as a film: ${String(e.stderr || e.message).trim().split('\n').pop()}`); } };

// ---- small copies
const small = (w, h, long = 240) => { const k = Math.min(1, long / Math.max(w, h)); return [Math.max(2, Math.round(w * k)), Math.max(2, Math.round(h * k))]; };
const firm = b => { for (let i = 3; i < b.length; i += 4) b[i] = Math.max(0, Math.min(255, (b[i] - 2.55) / .98)); return b; }; // as the players do: just under solid is solid
/** All pictures of a film as rgba with sw x sh, with their transparency. pick: only these frames */
function pictures(file, tag, W, H, [sw, sh], take, pick) {
  const [x, y, w, h] = tag.color || [0, 0, W, H], m = tag.mask, sel = pick ? `select='${pick.map(f => `eq(n,${f})`).join('+')}',` : '', yuv = 'in_color_matrix=bt709:in_range=tv:out_range=pc';
  const g = m ? `[0:v]${sel}split[a][b];[a]crop=${w}:${h}:${x}:${y}:exact=1,scale=${sw}:${sh}:flags=area+accurate_rnd+full_chroma_int:${yuv},format=gbrp[c];[b]crop=${m[2]}:${m[3]}:${m[0]}:${m[1]}:exact=1,scale=${sw}:${sh}:flags=${m[3] > sh ? 'area' : 'bilinear'}+accurate_rnd:${yuv},format=gray[m];[c][m]alphamerge,format=rgba[o]` : `[0:v]${sel}crop=${w}:${h}:${x}:${y}:exact=1,scale=${sw}:${sh}:flags=area+accurate_rnd+full_chroma_int:${yuv},format=rgba[o]`;
  return pour(['-i', file, '-filter_complex', g, '-map', '[o]', '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'], sw * sh * 4, (b, n) => take(m ? firm(b) : b, pick ? pick[n] : n));
}
/** The same small copy from a frame that was just drawn */
function shrink(p, l, [sw, sh]) {
  const out = Buffer.alloc(sw * sh * 4, 255), box = (X, Y, w, h, k0, k1, at) => { for (let y = 0; y < sh; y++) { const a = Math.floor(y * h / sh), b = Math.max(a + 1, Math.floor((y + 1) * h / sh)); for (let x = 0; x < sw; x++) { const c = Math.floor(x * w / sw), d = Math.max(c + 1, Math.floor((x + 1) * w / sw)); for (let k = k0; k < k1; k++) { let s = 0; for (let j = a; j < b; j++) for (let i = c; i < d; i++) s += p[((Y + j) * l.W + X + i) * 4 + k]; out[(y * sw + x) * 4 + at + k - k0] = s / ((b - a) * (d - c)) + .5; } } } };
  box(0, 0, l.w, l.h, 0, 3, 0); if (l.mask) box(...l.mask, 0, 1, 3); return out;
}

/** A small picture smaller still, for a sheet */
function reduce(p, [w, h], [sw, sh]) {
  if (w === sw && h === sh) return p; const out = Buffer.alloc(sw * sh * 4), kx = w / sw, ky = h / sh;
  for (let y = 0; y < sh; y++) for (let x = 0; x < sw; x++) { const s = [0, 0, 0, 0]; let n = 0; for (let j = Math.floor(y * ky); j < (y + 1) * ky; j++) for (let i = Math.floor(x * kx); i < (x + 1) * kx; i++) { const u = (Math.min(i + 1, (x + 1) * kx) - Math.max(i, x * kx)) * (Math.min(j + 1, (y + 1) * ky) - Math.max(j, y * ky)), o = (Math.min(h - 1, j) * w + Math.min(w - 1, i)) * 4; n += u; for (let k = 0; k < 4; k++) s[k] += p[o + k] * u; } for (let k = 0; k < 4; k++) out[(y * sw + x) * 4 + k] = s[k] / n + .5; }
  return out;
}
/** How different two pictures look, over black or white, whichever shows more. whole: on average; spot: where it changes most; x, y: where that is, 0-1 */
function apart(a, b, [w, h]) {
  const B = 8, bw = Math.ceil(w / B), bh = Math.ceil(h / B), dark = new Float32Array(bw * bh), light = new Float32Array(bw * bh), n = new Float32Array(bw * bh);
  for (let y = 0, i = 0; y < h; y++) for (let x = 0; x < w; x++, i += 4) { const k = (y >> 3) * bw + (x >> 3), p = a[i + 3], q = b[i + 3]; let s = 0, t = 0; for (let c = 0; c < 3; c++) { const d = (a[i + c] * p - b[i + c] * q) / 255; s += Math.abs(d); t += Math.abs(d - p + q); } dark[k] += s; light[k] += t; n[k]++; }
  let D = 0, L = 0; const v = []; for (let k = 0; k < n.length; k++) { D += dark[k]; L += light[k]; v.push([Math.max(dark[k], light[k]) / 3 / n[k], k]); } v.sort((p, q) => q[0] - p[0]);
  const m = Math.max(2, Math.round(v.length / 100)), k = v[0][1]; return { whole: Math.max(D, L) / 3 / w / h, spot: v.slice(0, m).reduce((s, x) => s + x[0], 0) / m, x: ((k % bw) + .5) / bw, y: (Math.floor(k / bw) + .5) / bh };
}
// a join is good when it looks like any other step around it. Below the first numbers nobody sees it: the encoder makes such differences itself, at every key frame
// All joins are judged on pictures of one size: a jump looks half as large on a thumbnail
const FLOOR = { spot: 7, whole: 2 }, MORE = 1.7, JUDGE = 240;
const verdict = (d, near) => { const a = d.spot / Math.max(FLOOR.spot, MORE * near.spot), b = d.whole / Math.max(FLOOR.whole, MORE * near.whole), r = Math.max(a, b); return { ...d, near, ratio: r, ok: r <= 1, all: a <= 1 }; };
const NEAR = 6;

/** Goes through a film once. steps[i]: the change from frame i-1 to i; joins: every pair of clips in the timelines, and those only the app can cause */
async function measure(file, tag, strip, keep = [], long = JUDGE) {
  const size = small(...(tag.color ? tag.color.slice(2) : [strip.width, strip.height]), long), steps = [null], kept = new Map(), J = Timeline.joins(tag), want = new Set([...keep, ...Object.values(tag.clips).flatMap(([a, b]) => [a, b - 1])]); let prev = null;
  await pictures(file, tag, strip.width, strip.height, size, (b, n) => { if (prev) steps[n] = apart(prev, b, size); if (want.has(n)) kept.set(n, b); prev = b; });
  const near = (a, b) => { const l = []; for (const [f, t] of [[Math.max(a[0] + 1, a[1] - NEAR), a[1]], [b[0] + 1, Math.min(b[1], b[0] + 1 + NEAR)]]) for (let i = f; i < t; i++) if (steps[i]) l.push(steps[i]); return { spot: Math.max(0, ...l.map(s => s.spot)), whole: Math.max(0, ...l.map(s => s.whole)) }; };
  const join = ([a, b]) => ({ from: a, to: b, ...verdict(apart(kept.get(tag.clips[a][1] - 1), kept.get(tag.clips[b][0]), size), near(tag.clips[a], tag.clips[b])) });
  const joins = J.inside.map(join), reached = new Set(Object.values(tag.timelines).flatMap(function f(l) { return l.flatMap(s => s.go ? [s.go] : s.repeat || s.pick ? f(s.repeat || s.pick) : []); }));
  // what only play(name) can bring about
  const app = []; for (const k in J.heads) if (k !== 'main' && !reached.has(k)) for (const b of J.heads[k]) for (const a in tag.clips) if (!J.inside.some(p => p[0] === a && p[1] === b)) app.push({ timeline: k, ...join([a, b]) });
  const clips = Object.create(null); for (const k in tag.clips) { const [a, b] = tag.clips[k], s = steps.slice(a + 1, b).filter(Boolean), l = s.map(x => x.spot).sort((x, y) => x - y), usual = l[Math.floor(l.length * .95)] || 0, i = s.findIndex(x => x.spot > Math.max(25, 4 * usual)); clips[k] = { usual, still: s.length > 0 && l.at(-1) < 1 && Math.max(...s.map(x => x.whole)) < .05, jump: i < 0 ? null : { frame: a + 1 + i, spot: s[i].spot } }; }
  return { size, steps, kept, joins, app, clips };
}

// ---- PNG and contact sheets, drawn here so that nothing has to be installed
const crcs = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ n >>> 1 : n >>> 1; return n; });
function png(rgba, w, h) {
  const part = (t, d) => { const b = Buffer.concat([Buffer.from(t, 'latin1'), d]), o = Buffer.alloc(b.length + 8); o.writeUInt32BE(d.length); b.copy(o, 4); let c = ~0; for (const v of b) c = crcs[(c ^ v) & 255] ^ c >>> 8; o.writeUInt32BE(~c >>> 0, b.length + 4); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6; const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { const o = y * (w * 4 + 1), s = y * w * 4; raw[o] = y ? 2 : 0; for (let i = 0; i < w * 4; i++) raw[o + 1 + i] = rgba[s + i] - (y ? rgba[s + i - w * 4] : 0); }
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part('IHDR', head), part('IDAT', zlib.deflateSync(raw, { level: 9 })), part('IEND', Buffer.alloc(0))]);
}
// letters as strokes of a pen: points on a grid of 5 x 9, two digits each, a comma lifts it. Lines at 0, 2, 6 and 8
const PEN = Object.fromEntries('062046,1434 00063645443303,3342413000 4130100105163645 00062644422000 40000646,0333 400006,0333 41301001051636454323 0006,4046,0343 1030,2026,1636 204045361605 0006,400346 000646 0600234046 06004640 100105163645413010 06003041423303 100105163645413010,2446 06003041423303,2346 413010010213334445361605 0040,2026 000516364540 002640 0016233640 0046,4006 002340,2326 00400646 12324346,4414051646 00063645433202 421203051646 40461605031242 044443321203051646 40302126,0343 461605031242473818 0006,02324346 2020,1222,2226,1636 3030,32372818 0006,420446 10202536 0602324346,2226 0602324346 123243453616050312 08023243453606 48421203051646 0602,042242 4212031434453606 20253646,0242 02051646,4246 022642 0216243642 0246,4206 02051646,42473818 02420646 100105163645413010,1432 112026,1636 01103041420646 004022324345361605 36300444 4000023243453606 40100105163645443303 004016 13334241301001021304051636454433 06364541301001021343 2626 262718 2323,2626 30121436 10323416 014305 0640 0343 0747 0343,2125 0242,0444 01103041422324,2626'.split(' ').map((s, i) => ['ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.,:()>/-_+=?'[i], s.split(',').map(l => l.match(/../g).map(p => [+p[0], +p[1]]))]));
class Board {
  constructor(w, h, c = [236, 238, 241]) { this.w = w; this.h = h; this.d = Buffer.alloc(w * h * 4, 255); this.rect(0, 0, w, h, c); }
  rect(X, Y, w, h, c) { for (let y = Math.max(0, Y); y < Math.min(this.h, Y + h); y++) for (let x = Math.max(0, X), i = (y * this.w + x) * 4; x < Math.min(this.w, X + w); x++, i += 4) { this.d[i] = c[0]; this.d[i + 1] = c[1]; this.d[i + 2] = c[2]; } }
  text(s, X, Y, c = [28, 32, 38], k = 2) { for (const ch of String(s)) { for (const l of ch === ' ' ? [] : PEN[ch] || PEN['?']) l.forEach((p, i) => { const q = l[Math.min(i + 1, l.length - 1)], n = Math.max(1, k * Math.max(Math.abs(q[0] - p[0]), Math.abs(q[1] - p[1]))); for (let j = 0; j <= n; j++) this.rect(X + Math.round(k * (p[0] + (q[0] - p[0]) * j / n)), Y + Math.round(k * (p[1] + (q[1] - p[1]) * j / n)), k, k, c); }); X += 6 * k; } return X; }
  /** p: small rgba. over: a function of place that gives the ground */
  picture(p, [w, h], X, Y, over) { for (let y = 0; y < h; y++) for (let x = 0, i = y * w * 4, o = ((Y + y) * this.w + X) * 4; x < w; x++, i += 4, o += 4) { const a = p[i + 3] / 255, g = a < 1 ? over(x / w, y / h, x, y) : over.none; for (let k = 0; k < 3; k++) this.d[o + k] = p[i + k] * a + (a < 1 ? g[k] * (1 - a) : 0) + .5; } }
  get png() { return png(this.d, this.w, this.h); }
}
const rgb = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16)), GROUNDS = { dark: () => [21, 24, 29], light: () => [255, 255, 255], photo: (x, y) => [96 + 120 * y + 24 * Math.sin(x * 9 + y * 4), 74 + 60 * x + 30 * Math.sin(y * 7), 150 - 90 * y + 40 * x], check: (_, __, x, y) => (x >> 3) + (y >> 3) & 1 ? [255, 255, 255] : [214, 217, 222] };
const ground = n => GROUNDS[n] || (/^#[0-9a-f]{6}$/i.test(n) ? () => rgb(n) : null);

/** rows: [{ title, cells: [{ p, name, over }] }], joins: [{ title, ok, a, b }] */
function sheet(size, rows, joins, columns) {
  const [w, h] = size, gap = 10, line = 22, tall = h + line, cw = w + gap, triple = 3 * w + 2 * 4, W = gap + Math.max(columns * cw, joins.length ? Math.min(joins.length, 2) * (triple + 3 * gap) : 0, 620), per = Math.max(1, Math.floor((W - gap) / (triple + 2 * gap)));
  const H = gap + rows.reduce((s, r) => s + line + 6 + Math.ceil(r.cells.length / columns) * tall + gap, 0) + (joins.length ? line + 6 + Math.ceil(joins.length / per) * (tall + line + gap) : 0), b = new Board(W, H); let y = gap;
  for (const r of rows) { b.text(r.title, gap, y); y += line + 6; r.cells.forEach((c, i) => { const X = gap + i % columns * cw, Y = y + Math.floor(i / columns) * tall; b.picture(c.p, size, X, Y, c.over); b.text(c.name, X, Y + h + 5, [90, 98, 110], 1); }); y += Math.ceil(r.cells.length / columns) * tall + gap; }
  if (joins.length) { b.text('joins: last picture, first picture, what changes (4 times as strong)', gap, y); y += line + 6; joins.forEach((j, i) => { const X = gap + i % per * (triple + 2 * gap), Y = y + Math.floor(i / per) * (tall + line + gap); b.text(j.title.slice(0, Math.floor(triple / 12)), X, Y, j.ok ? [30, 110, 60] : [190, 30, 30]); b.picture(j.a, size, X, Y + line, j.over); b.picture(j.b, size, X + w + 4, Y + line, j.over);
    const d = Buffer.alloc(w * h * 4, 255); for (let k = 0; k < d.length; k += 4) for (let c = 0; c < 3; c++) d[k + c] = Math.min(255, 4 * Math.max(Math.abs(j.a[k + c] * j.a[k + 3] - j.b[k + c] * j.b[k + 3]) / 255, Math.abs(j.a[k + 3] - j.b[k + 3]))); b.picture(d, size, X + 2 * (w + 4), Y + line, GROUNDS.dark); }); }
  return b.png;
}

module.exports = { GAP, LONG, keysOf, gapOf, draft, put, sweep, hevcAlpha, even, layout, packer, covers, encoder, pour, write, probe, small, NEAR, JUDGE, pictures, shrink, reduce, apart, verdict, measure, png, sheet, ground, GROUNDS, x264, TO_YUV, Film, Timeline };
