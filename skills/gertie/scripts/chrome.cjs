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

async function open() {
  const exe = find();
  if (!exe) throw Error('Google Chrome was not found. Install it, or set the variable CHROME to its path.');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gertie-chrome-'));
  const c = spawn(exe, ['--headless=new', '--remote-debugging-pipe', '--no-first-run', '--no-default-browser-check', '--disable-extensions',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--force-color-profile=srgb', '--enable-unsafe-swiftshader',
    '--user-data-dir=' + dir, 'about:blank'], { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] });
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
    const end = () => { try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); } catch {} y(); };
    c.once('exit', end); send('Browser.close').catch(() => {}); setTimeout(() => c.exitCode === null && c.kill('SIGKILL'), 3000).unref();
  });
  return { run, call: (f, ...a) => run(`(${f})(...${JSON.stringify(a)})`), close };
}
module.exports = { open, find };
