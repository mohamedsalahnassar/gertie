// Koi seen from above, with nothing around them but their shadows and the rings on the water: the app's own background is the pond.
// params: fish 1-5. colors: body, first patch, second patch, fins, shadow
Scenes.koi = {
  init(r, help) { this.hash = help.hash; },
  // where a fish is after a share u of its round. Everybody swims whole rounds in a loop
  at(i, u, s) {
    const W = s.W, H = s.H, a = u * Math.PI * 2, h = this.hash, cx = W * (.5 + .13 * Math.sin(i * 2.4)), cy = H * (.50 + .07 * Math.cos(i * 1.7)), rx = W * (.33 + .07 * h(i + 3)), ry = H * (.24 + .06 * h(i + 8));
    return [cx + rx * Math.cos(a) + 11 * Math.sin(2 * a + i), cy + ry * Math.sin(a) + 8 * Math.sin(3 * a + i * 2)];
  },
  fish(x, s, i, shade) {
    const dir = i % 2 ? -1 : 1, size = [1.0, .84, .72, .92, .66][i], big = 74 * size, late = 1 - s.ease(s.open * 1.25 - i * .07), [body, one, two, fin, dark] = s.colors, N = 26;
    const u0 = this.hash(i + 1) + dir * (s.T / s.P) - dir * late * .30, round = 2 * Math.PI * Math.sqrt((s.W * .36) ** 2 / 2 + (s.H * .27) ** 2 / 2), away = late * late * 260 * (i % 2 ? 1 : -1), P = [];
    const beat = s.spin(3.1 + .5 * i);
    for (let j = 0; j <= N; j++) { const v = j / N, [a, b] = this.at(i, u0 - dir * v * big / round, s); P.push([a + away, b]); }
    // the body swings from side to side, more towards the tail
    const Q = P.map(([a, b], j) => { const p = P[Math.max(0, j - 1)], n = P[Math.min(N, j + 1)], l = Math.hypot(n[0] - p[0], n[1] - p[1]) || 1, nx = -(n[1] - p[1]) / l, ny = (n[0] - p[0]) / l, v = j / N, w = Math.sin(beat - v * 4.4) * big * .085 * v * v * 1.6; return { x: a + nx * w, y: b + ny * w, nx, ny, tx: (n[0] - p[0]) / l, ty: (n[1] - p[1]) / l }; });
    const wide = v => big * .132 * Math.pow(Math.sin(Math.PI * Math.pow(Math.min(1, v * .97 + .03), .60)), .82), side = (j, k, m = 1) => { const q = Q[j], w = wide(j / N) * k * m; return [q.x + q.nx * w, q.y + q.ny * w]; };
    const outline = () => { x.beginPath(); x.moveTo(Q[0].x - Q[0].tx * big * .02, Q[0].y - Q[0].ty * big * .02); for (let j = 1; j <= N; j++) x.lineTo(...side(j, 1)); for (let j = N; j >= 1; j--) x.lineTo(...side(j, -1)); x.closePath(); };
    // fins: a leaf from a root, along a direction, opened by a small angle
    const leaf = (rx, ry, ang, len, w, bow) => { x.save(); x.translate(rx, ry); x.rotate(ang); x.beginPath(); x.moveTo(0, 0); x.bezierCurveTo(len * .35, -w * .9, len * .85, -w + bow, len, bow * 1.5); x.bezierCurveTo(len * .8, w * .55 + bow, len * .4, w * .5, 0, 0); x.closePath(); x.fill(); x.restore(); };
    const fins = () => {
      const j = Math.round(N * .30), q = Q[j], back = Math.atan2(q.ty, q.tx), flap = Math.sin(s.spin(1.3) + i) * .16;
      for (const k of [1, -1]) { const [a, b] = side(j, k, .8); x.save(); x.translate(a, b); x.rotate(back); x.scale(1, k); leaf(0, 0, .85 + flap, big * .30, big * .10, big * .02); x.restore(); const m = Math.round(N * .60), [c, d] = side(m, k, .7), w = Q[m]; x.save(); x.translate(c, d); x.rotate(Math.atan2(w.ty, w.tx)); x.scale(1, k); leaf(0, 0, .55 + flap * .6, big * .16, big * .05, 0); x.restore(); }
      const t = Q[N - 1], a = Math.atan2(t.ty, t.tx) + Math.sin(beat - 5.0) * .34; for (const k of [1, -1]) { x.save(); x.translate(t.x, t.y); x.rotate(a); x.scale(1, k); leaf(0, 0, .22, big * .40, big * .105, big * .035); x.restore(); }
    };
    if (shade) { x.translate(7, 12); x.fillStyle = dark; x.globalAlpha = .30; x.filter = 'blur(5px)'; outline(); x.fill(); fins(); return; }
    x.fillStyle = fin; x.globalAlpha = .72; fins(); x.globalAlpha = 1;
    outline(); x.fillStyle = body; x.fill(); x.save(); outline(); x.clip();
    // patches, and a back that is round
    const h = this.hash; for (let n = 0; n < 6; n++) { const v = .06 + n * .155 + .05 * h(i * 9 + n), q = Q[Math.min(N, Math.round(v * N))], w = big * (.075 + .06 * h(i * 5 + n)); if (h(i * 13 + n * 3) < .22) continue; x.fillStyle = n % 3 === 2 ? two : one; x.beginPath(); for (let k = 0; k < 14; k++) { const a = k / 14 * Math.PI * 2, r = w * (.75 + .42 * h(i * 31 + n * 14 + k)); x.lineTo(q.x + q.nx * (h(n + i) - .5) * w + Math.cos(a) * r * 1.25, q.y + q.ny * (h(n + i) - .5) * w + Math.sin(a) * r); } x.closePath(); x.fill(); }
    x.lineCap = 'round'; x.lineJoin = 'round';
    for (const [k, c, w, a] of [[.82, 'rgba(70,20,10,1)', .10, .22], [-.82, 'rgba(70,20,10,1)', .10, .22], [-.30, '#fff', .045, .50]]) { x.beginPath(); for (let j = 1; j < N; j++) x.lineTo(...side(j, k)); x.strokeStyle = c; x.lineWidth = big * w; x.globalAlpha = a; x.filter = `blur(${big * .02}px)`; x.stroke(); }
    x.restore(); x.filter = 'none'; x.globalAlpha = .55; x.fillStyle = fin; { const j = Math.round(N * .34), q = Q[j], e = Q[Math.round(N * .62)]; x.beginPath(); x.moveTo(q.x, q.y); const w = Math.sin(beat - 2.2) * big * .03; x.quadraticCurveTo((q.x + e.x) / 2 + q.nx * (big * .045 + w), (q.y + e.y) / 2 + q.ny * (big * .045 + w), e.x, e.y); x.quadraticCurveTo((q.x + e.x) / 2 - q.nx * big * .01, (q.y + e.y) / 2 - q.ny * big * .01, q.x, q.y); x.fill(); }
    x.globalAlpha = 1; for (const k of [1, -1]) { const [a, b] = side(2, k, .80); x.fillStyle = '#1b1210'; x.beginPath(); x.arc(a, b, big * .019, 0, 7); x.fill(); }
  },
  draw(x, s) {
    const n = Math.round(s.params.fish || 3);
    // rings: each spot has its own moment in the loop
    for (let i = 0; i < 7; i++) { const u = ((s.phase + s.hash(i + 40)) % 1 + 1) % 1 * 7; if (u > 1 || s.open < .7) continue; const X = s.W * (.08 + .84 * s.hash(i + 50)), Y = s.H * (.1 + .75 * s.hash(i + 60)); for (const d of [0, .16, .30]) { const v = u - d; if (v <= 0) continue; const a = .55 * Math.pow(1 - u, 1.6) * Math.min(1, v * 9), R = 58 * Math.sqrt(v); x.lineWidth = 1.5; x.strokeStyle = '#fff'; x.globalAlpha = a; x.beginPath(); x.ellipse(X, Y, R, R * .92, 0, 0, 7); x.stroke(); x.strokeStyle = s.colors[4]; x.globalAlpha = a * .5; x.beginPath(); x.ellipse(X, Y + 1, R + 1.6, R * .92 + 1.6, 0, 0, 7); x.stroke(); } }
    x.globalAlpha = 1; for (let i = n - 1; i >= 0; i--) { x.save(); this.fish(x, s, i, true); x.restore(); } for (let i = n - 1; i >= 0; i--) { x.save(); this.fish(x, s, i, false); x.restore(); }
  },
};
