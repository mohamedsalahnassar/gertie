// A page in Google Chrome, driven over two pipes. Nothing to install from npm.
const { spawn } = require('child_process'), fs = require('fs'), os = require('os'), path = require('path');

const places = [
  process.env.CHROME,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser', '/snap/bin/chromium',
  ...[process.env.PROGRAMFILES, process.env['PROGRAMFILES(X86)'], process.env.LOCALAPPDATA].filter(Boolean).map(p => path.join(p, 'Google/Chrome/Application/chrome.exe')),
];
const find = () => places.find(p => p && fs.existsSync(p));

/** options: size [width, height] of the window, dark, calm: what the page is told about the person's wishes */
async function open(url = 'about:blank', { size = [1280, 800], dark = false, calm = false } = {}) {
  const exe = find();
  if (!exe) throw Error('Google Chrome was not found. Install it, or set the variable CHROME to its path.');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gertie-chrome-'));
  const c = spawn(exe, ['--headless=new', '--remote-debugging-pipe', '--no-first-run', '--no-default-browser-check', '--disable-extensions',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--force-color-profile=srgb', '--enable-unsafe-swiftshader',
    '--autoplay-policy=no-user-gesture-required', `--window-size=${size.join(',')}`, '--user-data-dir=' + dir, 'about:blank'], { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] });
  const drop = () => { try { c.kill('SIGKILL'); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 20 }); } catch {} }; process.on('exit', drop); // also when it is stopped
  let id = 0, parts = [];
  const wait = new Map(), fail = m => { for (const w of wait.values()) w[1](Error(m)); wait.clear(); };
  c.on('exit', () => fail('Chrome closed')); c.on('error', e => fail(e.message)); c.stdio[3].on('error', () => {});
  c.stdio[4].on('data', d => {
    let a = 0, i;
    while ((i = d.indexOf(0, a)) >= 0) {
      parts.push(d.subarray(a, i));
      const m = JSON.parse(Buffer.concat(parts).toString()); parts = []; a = i + 1;
      const w = wait.get(m.id); if (w) { wait.delete(m.id); m.error ? w[1](Error(m.error.message)) : w[0](m.result); }
    }
    parts.push(d.subarray(a));
  });
  const send = (method, params = {}, sessionId) => new Promise((y, n) => { wait.set(++id, [y, n]); c.stdio[3].write(JSON.stringify({ id, method, params, sessionId }) + '\0'); });
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const run = async expression => {
    const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }, sessionId);
    if (r.exceptionDetails) throw Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result.value;
  };
  const close = () => new Promise(y => {
    const end = () => { process.off('exit', drop); try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); } catch {} y(); };
    c.once('exit', end); send('Browser.close').catch(() => {}); setTimeout(() => c.exitCode === null && c.kill('SIGKILL'), 3000).unref();
  });
  const go = async to => { await send('Page.navigate', { url: to }, sessionId); for (let i = 0; i < 200; i++) { if (await run(`location.href !== 'about:blank' && document.readyState === 'complete'`).catch(() => false)) return; await new Promise(y => setTimeout(y, 50)); } throw Error('Chrome did not open ' + to); };
  if (size) await send('Emulation.setDeviceMetricsOverride', { width: size[0], height: size[1], deviceScaleFactor: 1, mobile: false }, sessionId); await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: dark ? 'dark' : 'light' }, { name: 'prefers-reduced-motion', value: calm ? 'reduce' : 'no-preference' }] }, sessionId);
  if (url !== 'about:blank') await go(url);
  /** A picture of the page as png */
  const shot = async (full = false) => Buffer.from((await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: full }, sessionId)).data, 'base64');
  return { go, shot, send: (m, p) => send(m, p, sessionId), run, call: (f, ...a) => run(`(${f})(...${JSON.stringify(a)})`), close };
}
module.exports = { open, find };
