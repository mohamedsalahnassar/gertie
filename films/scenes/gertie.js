// Gertie, after Winsor McCay's dinosaur of 1914. She walks in, looks at you and bows, as she did on stage.
// colors: skin, belly, far legs, spots, ink
Scenes.gertie = {
  draw(x, s) {
    const [skin, belly, far, spots, ink] = s.colors, o = s.open, TAU = Math.PI * 2, go = s.ease(Math.min(1, o / .80)), walk = Math.min(1, (1 - Math.min(1, o / .80)) * 6), k = s.H / 200;
    // the bow: once in a loop, slowly down and up again
    const u = s.phase, bow = s.ease((u - .30) / .09) - s.ease((u - .47) / .10), look = s.ease((u - .66) / .05) - s.ease((u - .88) / .06);
    const step = o < 1 ? (1 - go) * 3.6 * TAU : 0, breath = s.sway(1.05), nod = s.sway(.52, 1);
    x.scale(k, k); const W = s.W / k, X = W * .58 + (1 - go) * W * .85, base = 188; x.translate(X, base);
    x.lineJoin = x.lineCap = 'round';
    const lift = Math.abs(Math.sin(step)) * 2.4 * walk; x.translate(0, -lift);
    // every part is a row of discs along a smooth line, so nothing can fold or show a seam
    const along = (P, n) => { const out = [], at = i => P[Math.max(0, Math.min(P.length - 1, i))]; for (let i = 0; i < P.length - 1; i++) for (let j = 0; j < n; j++) { const t = j / n, A = at(i - 1), B = at(i), C = at(i + 1), D = at(i + 2); out.push(B.map((v, m) => .5 * (2 * v + (C[m] - A[m]) * t + (2 * A[m] - 5 * v + 4 * C[m] - D[m]) * t * t + (3 * v - A[m] - 3 * C[m] + D[m]) * t * t * t))); } out.push(P[P.length - 1]); return out; };
    const discs = L => { const p = new Path2D(); for (const [a, b, r] of L) { p.moveTo(a + r, b); p.arc(a, b, Math.max(.2, r), 0, TAU); } return p; };
    // a leg: hip, knee, ankle, and a foot with three toes
    const leg = (hx, hy, ph, c, w) => { const a = Math.sin(step + ph) * 20 * walk, up = Math.max(0, Math.cos(step + ph)) * 10 * walk, fx = hx + a, fy = lift - up;
      x.fillStyle = c; x.fill(discs(along([[hx, hy, w * .76], [hx + a * .25 - up * .5, hy + 20, w * .55], [fx + 1, fy - 17, w * .39], [fx - .5, fy - 9, w * .41]], 14))); x.beginPath(); x.moveTo(fx - w * .42, fy - 9); x.quadraticCurveTo(fx - w * .74, fy - 3, fx - w * .66, fy); x.lineTo(fx + w * .44, fy); x.quadraticCurveTo(fx + w * .52, fy - 4, fx + w * .42, fy - 9); x.fill();
      x.fillStyle = ink; x.globalAlpha = .5; for (const t of [-.50, -.24, .02]) { x.beginPath(); x.ellipse(fx + t * w, fy - .2, 1.9, 2.6, 0, Math.PI, TAU); x.fill(); } x.globalAlpha = 1; };
    leg(-31, -60, Math.PI, far, 21); leg(43, -60, 0, far, 23);
    // tail, body and neck are one line with a changing width
    const b = breath * 1.3, down = bow, hx = -104 - down * 26 + nod * 2.5 + look * 10, hy = -160 + down * 98 + nod * 1.8, tw = s.sway(.79, 2) * 9, tw2 = s.sway(1.05, .7) * 7, mix = (p, q) => p + (q - p) * down;
    const spine = along([[182, -40 + tw + tw2 * .8, 1.2], [150, -24 + tw * .7, 5], [112, -38 + tw * .2, 13], [70, -62, 25], [22, -76 - b * .6, 33 + b], [-24, -76 - b * .4, 27 + b * .4], [mix(-58, -62), mix(-96, -76), 17], [mix(-76, -94) + nod, mix(-128, -70), 12], [hx + 9, hy + 5, 10]], 22);
    const side = spine.map((q, i) => { const a = spine[Math.max(0, i - 2)], c = spine[Math.min(spine.length - 1, i + 2)], l = Math.hypot(c[0] - a[0], c[1] - a[1]) || 1; return [-(c[1] - a[1]) / l, (c[0] - a[0]) / l]; });
    const body = discs(spine); x.fillStyle = belly; x.fill(body); x.save(); x.clip(body);
    x.fillStyle = skin; x.fill(discs(spine.map((q, i) => [q[0] + side[i][0] * q[2] * .52, q[1] + side[i][1] * q[2] * .52, q[2] * 1.04])));
    x.fillStyle = spots; for (let i = 26; i < spine.length - 26; i += 9) { const q = spine[i], t = .40 + .30 * s.hash(i); x.beginPath(); x.ellipse(q[0] + side[i][0] * q[2] * t, q[1] + side[i][1] * q[2] * t, q[2] * (.13 + .09 * s.hash(i + 3)) + .8, q[2] * (.10 + .06 * s.hash(i + 5)) + .7, s.hash(i) * 2, 0, 7); x.fill(); } x.restore();
    leg(-22, -62, 0, skin, 23); leg(57, -60, Math.PI, skin, 25);
    // head: long mouth, a smile, an eye that blinks
    const ang = -.10 + down * .62 + nod * .05 - look * .10; x.save(); x.translate(hx, hy); x.rotate(ang); x.fillStyle = skin; x.beginPath(); x.moveTo(17, 9); x.bezierCurveTo(12, -13, -4, -16, -12, -8); x.bezierCurveTo(-20, -4, -33, -5, -35, 3); x.bezierCurveTo(-36, 10, -26, 13, -15, 12); x.bezierCurveTo(-4, 15, 10, 19, 17, 9); x.closePath(); x.fill();
    x.fillStyle = belly; x.globalAlpha = .9; x.beginPath(); x.moveTo(-34, 6.5); x.quadraticCurveTo(-20, 9, -8, 7); x.quadraticCurveTo(-2, 13, 6, 13.5); x.quadraticCurveTo(-8, 15, -15, 12); x.bezierCurveTo(-26, 13, -34, 11, -34, 6.5); x.fill(); x.globalAlpha = 1;
    x.strokeStyle = ink; x.lineWidth = 1.5; x.beginPath(); x.moveTo(-34.5, 5.6); x.quadraticCurveTo(-20, 8.4, -9, 6.6); x.quadraticCurveTo(-5.5, 5.4, -5.2, 2.6); x.stroke(); x.fillStyle = ink; x.beginPath(); x.ellipse(-30, -.4, 1.1, .8, -.4, 0, 7); x.fill();
    const shut = Math.max(...[.12, .345, .56, .77, .93].map(t => Math.max(0, 1 - Math.abs(u - t) * s.L / .11)), bow > .6 ? (bow - .6) * 2.5 : 0), ey = 4.1 * (1 - shut); x.fillStyle = '#fff'; x.beginPath(); x.ellipse(-3.5, -5, 4.1, Math.max(.3, ey), 0, 0, 7); x.fill(); x.lineWidth = 1.2; x.stroke(); if (ey > 1) { x.save(); x.beginPath(); x.ellipse(-3.5, -5, 4.1, ey, 0, 0, 7); x.clip(); x.fillStyle = ink; x.beginPath(); x.arc(-4.6 + look * 1.9, -4.6 + down * 1.4, 2.3, 0, 7); x.fill(); x.fillStyle = '#fff'; x.beginPath(); x.arc(-5.3 + look * 1.9, -5.5 + down * 1.4, .8, 0, 7); x.fill(); x.restore(); }
    x.restore();
  },
};
