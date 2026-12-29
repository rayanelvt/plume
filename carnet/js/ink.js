// Encre : géométrie, rendu, papiers. Unités : px CSS à 96 ppp (A4 = 794 × 1123).
// Trait : {t,c,w,p:Float32Array[x,y,f…],fl,ds,bb}. t : f plume, b bille, r pinceau, p crayon, c calligraphie, h surligneur, s forme (segments droits), o forme lisse.
const SIZES = { A4: [794, 1123], A5: [559, 794], Lettre: [816, 1056], iPad: [834, 1112] };

// ---- compactage ----
const enc = new WeakMap();
function pack(s) {
  if (enc.has(s)) return enc.get(s);
  const by = []; let a = 0, b = 0, c = 0;
  const v = n => { n = n < 0 ? -n * 2 - 1 : n * 2; while (n > 127) { by.push(n & 127 | 128); n = Math.floor(n / 128); } by.push(n); };
  for (let i = 0; i < s.p.length; i += 3) { const x = Math.round(s.p[i] * 16), y = Math.round(s.p[i + 1] * 16), f = Math.round(s.p[i + 2] * 40); v(x - a); v(y - b); v(f - c); a = x; b = y; c = f; }
  let t = ''; for (let i = 0; i < by.length; i += 8192) t += String.fromCharCode(...by.slice(i, i + 8192));
  const r = [s.t, s.c, +s.w.toFixed(2), s.fl || '', (s.ds ? 1 : 0) + (s.lk ? 2 : 0) || '', btoa(t)].join('|'); enc.set(s, r); return r;
}
function unpack(r) {
  const [t, c, w, fl, ds, d] = r.split('|'), by = atob(d), p = []; let i = 0, a = [0, 0, 0], k = 0;
  while (i < by.length) { let n = 0, m = 1, b; do { b = by.charCodeAt(i++); n += (b & 127) * m; m *= 128; } while (b > 127); a[k] += n % 2 ? -(n + 1) / 2 : n / 2; p.push(a[k] / (k < 2 ? 16 : 40)); k = (k + 1) % 3; }
  const s = { t, c, w: +w, p: Float32Array.from(p) }; if (fl) s.fl = fl; if (ds & 1) s.ds = 1; if (ds & 2) s.lk = 1; box(s); enc.set(s, r); return s;
}
function box(s) {
  let a = 1e9, b = 1e9, c = -1e9, d = -1e9, f = 1; const p = s.p;
  for (let i = 0; i < p.length; i += 3) { a = Math.min(a, p[i]); b = Math.min(b, p[i + 1]); c = Math.max(c, p[i]); d = Math.max(d, p[i + 1]); f = Math.max(f, p[i + 2]); }
  const m = s.w * f / 2 + 1; s.bb = [a - m, b - m, c + m, d + m]; return s;
}
const hitBB = (a, b) => a[0] <= b[2] && a[2] >= b[0] && a[1] <= b[3] && a[3] >= b[1];
const uni = (a, b) => a ? [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[2], b[2]), Math.max(a[3], b[3])] : b.slice();

// ---- dessin ----
const grain = new Map();
function pencilStyle(ctx, c) {
  let t = grain.get(c);
  if (!t) {
    t = document.createElement('canvas'); t.width = t.height = 128; const x = t.getContext('2d'); x.fillStyle = c; x.fillRect(0, 0, 128, 128);
    const d = x.getImageData(0, 0, 128, 128); let r = 7; for (let i = 3; i < d.data.length; i += 4) { r = (r * 16807) % 2147483647; const n = r / 2147483647; d.data[i] = n < .3 ? 0 : n < .55 ? 150 : 235; }
    x.putImageData(d, 0, 0); grain.set(c, t);
  }
  const p = ctx.createPattern(t, 'repeat'); p.setTransform?.(new DOMMatrix([.5, 0, 0, .5, 0, 0])); return p;
}
// sur une page foncée, l'encre trop sombre est affichée claire (le noir devient blanc) ; la couleur enregistrée ne change pas
const inkM = new Map();
function inkC(c, bg) {
  if (!bg) return c; const k = c + bg; if (inkM.has(k)) return inkM.get(k); const L = lum(bg), cr = x => (Math.max(lum(x), L) + .05) / (Math.min(lum(x), L) + .05); let r = c;
  if (cr(c) < 3.2) { const v = [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16)); if (Math.max(...v) - Math.min(...v) < 24) r = Math.max(...v) < 70 ? '#ffffff' : mix(c, '#ffffff', .5); else for (let q = .15; q < 1 && cr(r) < 4.5; q += .1) r = mix(c, '#ffffff', q); } inkM.set(k, r); return r;
}
function setup(ctx, s) { const c7 = s.c.slice(0, 7); s = { t: s.t, c: ctx.dk && !isHL(s) ? inkC(c7, ctx.dk) : c7 }; ctx.lineCap = s.t === 'k' ? 'butt' : 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = ctx.fillStyle = s.t === 'p' ? pencilStyle(ctx, s.c) : s.c; }
const flat = s => s.t === 'h' || s.t === 'k' || s.t === 'b' || s.t === 'm';   // épaisseur constante
const lw = (s, f) => Math.max(.25, Math.round(s.w * f * 8) / 8);
// morceau i : du milieu (i-1,i) au milieu (i,i+1), en passant par i
function piece(ctx, s, i) {
  const p = s.p, a = i * 3, b = a - 3, c = a + 3;
  if (i === 1) ctx.moveTo(p[b], p[b + 1]); else ctx.moveTo((p[b] + p[a]) / 2, (p[b + 1] + p[a + 1]) / 2);
  ctx.quadraticCurveTo(p[a], p[a + 1], (p[a] + p[c]) / 2, (p[a + 1] + p[c + 1]) / 2);
}
function drawPieces(ctx, s, from, to) {
  let w = -1;
  for (let i = from; i < to; i++) { const n = flat(s) ? s.w : lw(s, s.p[i * 3 + 2]); if (n !== w) { if (w >= 0) ctx.stroke(); ctx.beginPath(); ctx.lineWidth = w = n; } piece(ctx, s, i); }
  if (w >= 0) ctx.stroke();
}
function drawEnd(ctx, s, extra) {   // du dernier milieu à la pointe, plus les points prévus
  const p = s.p, n = p.length / 3, l = (n - 1) * 3; ctx.beginPath(); ctx.lineWidth = flat(s) ? s.w : lw(s, p[l + 2]);
  if (n < 3) ctx.moveTo(p[0], p[1]); else ctx.moveTo((p[l - 3] + p[l]) / 2, (p[l - 2] + p[l + 1]) / 2);
  ctx.lineTo(p[l], p[l + 1] + (n < 2 && !extra?.length ? .01 : 0)); if (extra) for (const e of extra) ctx.lineTo(e[0], e[1]); ctx.stroke();
}
const alOf = c => c.length > 7 ? parseInt(c.slice(7, 9), 16) / 255 : 1, withAl = (c, a) => c.slice(0, 7) + (a < .995 ? Math.round(a * 255).toString(16).padStart(2, '0') : '');
function drawStroke(ctx, s) {
  const al = alOf(s.c); if (al < 1 && s.bb) {   // opacité : le trait est composé à part pour ne pas foncer à ses recouvrements
    const m = ctx.getTransform(), b = s.bb, w = b[2] - b[0], hh = b[3] - b[1], k = Math.min(Math.hypot(m.a, m.b), Math.sqrt(6e6 / (w * hh + 1))), t = document.createElement('canvas'); t.width = Math.ceil(w * k) || 1; t.height = Math.ceil(hh * k) || 1;
    const y = t.getContext('2d'); y.dk = ctx.dk; y.setTransform(k, 0, 0, k, -b[0] * k, -b[1] * k); drawStroke(y, { ...s, c: s.c.slice(0, 7) }); ctx.save(); ctx.globalAlpha *= al; ctx.drawImage(t, b[0], b[1], t.width / k, t.height / k); ctx.restore(); t.width = 0; return;
  }
  setup(ctx, s); const p = s.p, n = p.length / 3; if (!n) return;
  if (s.t === 's' || s.t === 'o') {
    ctx.beginPath(); ctx.moveTo(p[0], p[1]);
    if (s.t === 'o') { for (let i = 1; i < n - 1; i++) { const a = i * 3; ctx.quadraticCurveTo(p[a], p[a + 1], (p[a] + p[a + 3]) / 2, (p[a + 1] + p[a + 4]) / 2); } ctx.lineTo(p[n * 3 - 3], p[n * 3 - 2]); }
    else for (let i = 1; i < n; i++) ctx.lineTo(p[i * 3], p[i * 3 + 1]);
    if (s.fl) { ctx.fillStyle = s.fl; ctx.fill(); }
    if (s.ds) ctx.setLineDash([s.w * 3.5, s.w * 3]); ctx.lineWidth = s.w; ctx.stroke(); ctx.setLineDash([]); return;
  }
  drawPieces(ctx, s, 1, n - 1); drawEnd(ctx, s);
}
const isHL = s => s.t === 'h' || s.t === 'k';

// ---- papiers ----
const PAPERS = [['blanc', 'Blanc'], ['ligne', 'Ligné'], ['fin', 'Ligné serré'], ['seyes', 'Grands carreaux'], ['carreau', 'Petits carreaux'], ['c10', 'Carreaux 10 mm'], ['milli', 'Millimétré'], ['iso', 'Isométrique'], ['points', 'Pointillé'], ['cornell', 'Cornell'], ['liste', 'Liste à cocher'], ['semaine', 'Semaine'], ['musique', 'Portées']];
const PCOL = [['#ffffff', 'Blanc'], ['#fdf8e8', 'Crème'], ['#eef6ff', 'Bleuté'], ['#f1e4cf', 'Sable'], ['#fff0f3', 'Rosé'], ['#e9eaed', 'Gris'], ['#1f2023', 'Sombre'], ['#000000', 'Noir'], ['#1d3b32', 'Tableau vert']];
const STEP = { ligne: 30, fin: 23, seyes: 30.24, carreau: 18.9, c10: 37.8, iso: 24, points: 18.9, cornell: 30, liste: 40 };   // pas par défaut, en px
// un papier personnalisé est écrit « type~pas~couleur~épaisseur~marge » (champ vide : valeur du modèle)
function pap(t) { const [k, s, c, w, m, g] = (t || 'blanc').split('~'); return { k, g: +g || 0, s: +s > 3 ? +s : STEP[k], c: /^#[0-9a-f]{6}$/i.test(c || '') ? c : '', w: +w || 1, m: m === '' || m == null ? 1 : +m, own: !!(s || c || w || m || g) }; }
const papStr = o => { const s = [o.k, o.s && Math.abs(o.s - STEP[o.k]) > .05 ? +o.s.toFixed(2) : '', o.c || '', o.w !== 1 ? o.w : '', o.m ? '' : 0]; if (o.g) s.push(+o.g.toFixed(2)); return s.slice(1).every(x => x === '') ? o.k : s.join('~'); };
// lignes d'écriture : première ligne, pas, position du trait de marge
function ruleOf(t) { const p = pap(t), s = p.s, k = p.k, x = p.m ? { ligne: 84, fin: 84, seyes: 113.4, cornell: 220 }[k] : k === 'cornell' ? 220 : 0; const y = { ligne: 90, fin: 90, seyes: 90, cornell: 120, liste: 118, carreau: s, c10: s, points: 28 }[k]; return k === 'milli' ? { y: 37.8, s: 37.8, x: 0 } : y ? { y, s, x } : null; }
const mix = (a, b, k) => '#' + [1, 3, 5].map(i => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - k) + parseInt(b.slice(i, i + 2), 16) * k).toString(16).padStart(2, '0')).join('');
function paperLines(t, w, hh, bg) {
  const P = pap(t), K = P.k, s = P.s, dk = lum(bg) < .2, a = P.c || (dk ? '#4a4c55' : '#b9cbe2'), r = dk ? '#7c4048' : '#eda3a8', g = P.c ? mix(P.c, bg, K === 'seyes' ? .55 : 0) : dk ? '#3d3f48' : '#d0d9e7', o = [];
  const L = (x1, y1, x2, y2, c, k = 1, d) => o.push([x1, y1, x2, y2, c, k * P.w, d]);
  if (K === 'ligne' || K === 'fin') { for (let y = 90; y < hh - 20; y += s) L(0, y, w, y, a); if (P.m) L(84, 0, 84, hh, r); }
  if (K === 'seyes') { for (let y = 90, i = 0; y < hh - 20; y += s / 4, i++) L(0, y, w, y, i % 4 ? g : P.c || (dk ? '#626aa0' : '#9a9fd6'), i % 4 ? .7 : 1.1); const x0 = P.m ? 113.4 : 0; for (let x = x0 + s; x < w; x += s) L(x, 0, x, hh, P.c ? mix(P.c, bg, .3) : dk ? '#4d5280' : '#c0c4ea', .9); if (P.m) L(113.4, 0, 113.4, hh, r, 1.3); }
  if (K === 'carreau' || K === 'c10') { for (let y = s; y < hh; y += s) L(0, y, w, y, g, .9); for (let x = s; x < w; x += s) L(x, 0, x, hh, g, .9); }
  if (K === 'milli') { const c = P.c || (dk ? '#8a5a45' : '#e39a78'), q = [mix(c, bg, .7), mix(c, bg, .4), c], m = n => n % 10 ? n % 5 ? 0 : 1 : 2; for (let i = 1; i * 3.78 < hh; i++) L(0, i * 3.78, w, i * 3.78, q[m(i)], [.5, .7, 1][m(i)]); for (let i = 1; i * 3.78 < w; i++) L(i * 3.78, 0, i * 3.78, hh, q[m(i)], [.5, .7, 1][m(i)]); }
  if (K === 'iso') { const d = w * Math.tan(Math.PI / 6), dx = s * Math.cos(Math.PI / 6); for (let x = dx; x < w; x += dx) L(x, 0, x, hh, g, .9); for (let y = -Math.ceil(d / s) * s; y < hh + d; y += s) { L(0, y, w, y + d, g, .9); L(0, y, w, y - d, g, .9); } }
  if (K === 'points') for (let y = 28; y < hh; y += s) L(18.9, y, w, y, P.c || (dk ? '#666a75' : '#a9b4c4'), 1.7, [0, s]);
  if (K === 'cornell') { for (let y = 120; y < hh - 200; y += s) L(220, y, w, y, a); L(0, 90, w, 90, r, 1.4); L(220, 90, 220, hh - 200, r, 1.4); L(0, hh - 200, w, hh - 200, r, 1.4); }
  if (K === 'liste') for (let y = 90; y < hh - 40; y += s) { L(92, y + 28, w - 50, y + 28, a); const x = 52, z = y + 8; L(x, z, x + 20, z, a, 1.5); L(x + 20, z, x + 20, z + 20, a, 1.5); L(x + 20, z + 20, x, z + 20, a, 1.5); L(x, z + 20, x, z, a, 1.5); }
  if (K === 'semaine') { const y0 = 80, k = (hh - y0 - 30) / 4; for (let i = 0; i <= 4; i++) L(30, y0 + i * k, w - 30, y0 + i * k, a, 1.3); L(w / 2, y0, w / 2, y0 + 4 * k, a, 1.3); }
  if (K === 'musique') for (let y = 100; y < hh - 60; y += 92) for (let i = 0; i < 5; i++) L(50, y + i * 10, w - 50, y + i * 10, P.c || (dk ? '#74767f' : '#8b8f99'), .9);
  return o;
}
const DAYS = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche', 'À retenir'];
const dayPos = (i, w, hh) => [(i % 2 ? w / 2 : 30) + 10, 80 + Math.floor(i / 2) * (hh - 110) / 4 + 24];
const svgCache = new Map();
function paperURL(t, w, hh, bg) {
  const k = [t, w, hh, bg].join(); if (svgCache.has(k)) return svgCache.get(k);
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${hh}" width="${w}" height="${hh}"><rect width="100%" height="100%" fill="${bg}"/>`;
  for (const [x1, y1, x2, y2, c, l, d] of paperLines(t, w, hh, bg)) s += `<path d="M${x1} ${y1.toFixed(1)}L${x2} ${y2.toFixed(1)}" stroke="${c}" stroke-width="${l}"${d ? ` stroke-dasharray="${d}" stroke-linecap="round"` : ''}/>`;
  if (pap(t).k === 'semaine') DAYS.forEach((d, i) => { const [x, y] = dayPos(i, w, hh); s += `<text x="${x}" y="${y}" font-family="sans-serif" font-size="15" font-weight="600" fill="#7d8796">${d}</text>`; });
  const u = `url("data:image/svg+xml,${encodeURIComponent(s + '</svg>')}")`; svgCache.set(k, u); return u;
}
// grain du papier : petite tuile répétée, la même à l'écran et à l'export
const grC = new Map(); function grainTile(g, bg) {
  const k = g + '/' + (lum(bg) < .2); if (grC.has(k)) return grC.get(k); const c = document.createElement('canvas'); c.width = c.height = 160; const x = c.getContext('2d'), d = x.createImageData(160, 160), v = lum(bg) < .2 ? 255 : 60; let r = 11; const rnd = () => (r = r * 16807 % 2147483647) / 2147483647, base = Array.from({ length: 160 * 160 }, rnd);
  for (let i = 0; i < 25600; i++) { const y = i / 160 | 0, X = i % 160, q = (a, b) => base[((y + b + 160) % 160) * 160 + (X + a + 160) % 160], n = (q(0, 0) * 2 + q(1, 0) + q(0, 1) + q(2, 0)) / 5; d.data.set([v, v, v, Math.max(0, n - .42) * 190 * g], i * 4); } x.putImageData(d, 0, 0); c.u = `url(${c.toDataURL()})`; grC.set(k, c); return c;
}
const paperBg = (t, w, hh, bg) => { const p = pap(t); return `${p.g ? grainTile(p.g, bg).u + ' 0 0/160px, ' : ''}${p.k === 'blanc' ? '' : paperURL(t, w, hh, bg) + ', '}linear-gradient(${bg}, ${bg})`; };
function drawPaper(ctx, t, w, hh, bg) {
  ctx.fillStyle = bg; ctx.fillRect(0, 0, w, hh);
  for (const [x1, y1, x2, y2, c, l, d] of paperLines(t, w, hh, bg)) { ctx.strokeStyle = c; ctx.lineWidth = l; ctx.lineCap = d ? 'round' : 'butt'; ctx.setLineDash(d || []); ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke(); }
  ctx.setLineDash([]); const gr = pap(t).g; if (gr) { ctx.fillStyle = ctx.createPattern(grainTile(gr, bg), 'repeat'); ctx.fillRect(0, 0, w, hh); }
  if (pap(t).k === 'semaine') { ctx.fillStyle = '#7d8796'; ctx.font = '600 15px sans-serif'; DAYS.forEach((d, i) => ctx.fillText(d, ...dayPos(i, w, hh))); }
}

// ---- transformations ----
function xform(s, f, k = 1) { const p = s.p.slice(); for (let i = 0; i < p.length; i += 3) [p[i], p[i + 1]] = f(p[i], p[i + 1]); return box({ ...s, w: s.w * k, p }); }
function inPoly(x, y, P) { let r = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const a = P[i], b = P[j]; if ((a[1] > y) !== (b[1] > y) && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) r = !r; } return r; }
function segDist(px, py, ax, ay, bx, by) { const dx = bx - ax, dy = by - ay, l = dx * dx + dy * dy, t = l ? clamp(((px - ax) * dx + (py - ay) * dy) / l, 0, 1) : 0; return Math.hypot(px - ax - t * dx, py - ay - t * dy); }
function near(s, x, y, r) {
  const p = s.p, m = r + s.w / 2; if (x < s.bb[0] - r || x > s.bb[2] + r || y < s.bb[1] - r || y > s.bb[3] + r) return false;
  if (p.length === 3) return Math.hypot(p[0] - x, p[1] - y) < m;
  for (let i = 3; i < p.length; i += 3) if (segDist(x, y, p[i - 3], p[i - 2], p[i], p[i + 1]) < m) return true;
  return false;
}
function densify(s, st) { const o = [], p = s.p; for (let i = 0; i < p.length; i += 3) { if (i) { const d = Math.hypot(p[i] - p[i - 3], p[i + 1] - p[i - 2]), n = Math.ceil(d / st); for (let k = 1; k < n; k++) { const t = k / n; o.push(p[i - 3] + (p[i] - p[i - 3]) * t, p[i - 2] + (p[i + 1] - p[i - 2]) * t, p[i - 1] + (p[i + 2] - p[i - 1]) * t); } } o.push(p[i], p[i + 1], p[i + 2]); } return o; }
function cutStroke(s, x, y, r) {   // gomme de précision : rend les morceaux restants
  if (!near(s, x, y, r)) return null;
  const p = densify(s, Math.max(1, r / 3)), out = []; let cur = [];
  const end = () => { if (cur.length >= 6) out.push(box({ ...s, fl: undefined, t: s.t === 'o' ? 'b' : s.t, p: Float32Array.from(cur) })); cur = []; };
  for (let i = 0; i < p.length; i += 3) if (Math.hypot(p[i] - x, p[i + 1] - y) < r) end(); else cur.push(p[i], p[i + 1], p[i + 2]);
  end(); return out;
}

// gomme par segment : enlève la partie comprise entre deux croisements
const crossSeg = (a, b, c, d, e, f, g, i) => { const o = (x1, y1, x2, y2, x3, y3) => (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1); return o(a, b, c, d, e, f) * o(a, b, c, d, g, i) < 0 && o(e, f, g, i, a, b) * o(e, f, g, i, c, d) < 0; };
function segCut(s, x, y, all) {
  const p = densify(s, 3), n = p.length / 3, ot = all.filter(q => q !== s && hitBB(q.bb, s.bb)); let k = 0, m = 1e9; for (let i = 0; i < n; i++) { const d = Math.hypot(p[i * 3] - x, p[i * 3 + 1] - y); if (d < m) { m = d; k = i; } }
  const cr = i => { const a = i * 3, x1 = p[a - 3], y1 = p[a - 2], x2 = p[a], y2 = p[a + 1]; return ot.some(q => { const r = q.p; if (Math.max(x1, x2) < q.bb[0] || Math.min(x1, x2) > q.bb[2] || Math.max(y1, y2) < q.bb[1] || Math.min(y1, y2) > q.bb[3]) return false; for (let j = 3; j < r.length; j += 3) if (crossSeg(x1, y1, x2, y2, r[j - 3], r[j - 2], r[j], r[j + 1])) return true; return false; }); };
  let a = k, b = k + 1; while (a > 0 && !cr(a)) a--; while (b < n && !cr(b)) b++; return [p.slice(0, a * 3), p.slice(b * 3)].filter(q => q.length >= 6).map(q => box({ ...s, fl: undefined, t: s.t === 'o' ? 'b' : s.t, p: Float32Array.from(q) }));
}

// ---- formes ----
function shapePts(k, x0, y0, x1, y1) {
  const o = [], P = (...a) => { for (let i = 0; i < a.length; i += 2) o.push(a[i], a[i + 1], 1); };
  if (k === 'line') P(x0, y0, x1, y1);
  if (k === 'arrow') { const a = Math.atan2(y1 - y0, x1 - x0), l = Math.min(22, Math.hypot(x1 - x0, y1 - y0) * .4); P(x0, y0, x1, y1, x1 - l * Math.cos(a - .5), y1 - l * Math.sin(a - .5), x1, y1, x1 - l * Math.cos(a + .5), y1 - l * Math.sin(a + .5)); }
  if (k === 'dbl') { const a = Math.atan2(y1 - y0, x1 - x0), l = Math.min(22, Math.hypot(x1 - x0, y1 - y0) * .3), q = (x, y, s) => [x + s * l * Math.cos(a - .5), y + s * l * Math.sin(a - .5), x, y, x + s * l * Math.cos(a + .5), y + s * l * Math.sin(a + .5), x, y]; P(...q(x0, y0, 1), ...q(x1, y1, -1)); }
  if (/^(penta|hexa|star)$/.test(k)) { const n = k === 'hexa' ? 6 : 5, N = k === 'star' ? 10 : n, cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, q = Array.from({ length: N }, (_, i) => { const a = (k === 'hexa' ? 0 : -Math.PI / 2) + i * 2 * Math.PI / N, r = k === 'star' && i % 2 ? .4 : 1; return [Math.cos(a) * r, Math.sin(a) * r]; }), mx = Math.max(...q.map(v => Math.abs(v[0]))), t = Math.min(...q.map(v => v[1])), b = Math.max(...q.map(v => v[1])); for (const v of [...q, q[0]]) P(cx + v[0] / mx * (x1 - x0) / 2, y0 + (v[1] - t) / (b - t) * (y1 - y0)); }
  if (k === 'bubble') { const W = x1 - x0, H = y1 - y0, yb = y0 + H * .78, r = Math.min(Math.abs(W), Math.abs(H)) * .16, sx = Math.sign(W), sy = Math.sign(H), arc = (x, y, a) => { for (let i = 0; i <= 6; i++) { const t = a + i * Math.PI / 12; P(x + sx * r * Math.cos(t), y + sy * r * Math.sin(t)); } }; arc(x0 + sx * r, y0 + sy * r, Math.PI); arc(x1 - sx * r, y0 + sy * r, -Math.PI / 2); arc(x1 - sx * r, yb - sy * r, 0); P(x0 + W * .42, yb, x0 + W * .2, y1, x0 + W * .24, yb); arc(x0 + sx * r, yb - sy * r, Math.PI / 2); P(x0, y0 + sy * r); }
  if (k === 'rect') P(x0, y0, x1, y0, x1, y1, x0, y1, x0, y0);
  if (k === 'tri') P((x0 + x1) / 2, y0, x1, y1, x0, y1, (x0 + x1) / 2, y0);
  if (k === 'diamond') P((x0 + x1) / 2, y0, x1, (y0 + y1) / 2, (x0 + x1) / 2, y1, x0, (y0 + y1) / 2, (x0 + x1) / 2, y0);
  if (k === 'ellipse') for (let i = 0; i <= 64; i++) { const a = i / 64 * 2 * Math.PI; P((x0 + x1) / 2 + Math.cos(a) * (x1 - x0) / 2, (y0 + y1) / 2 + Math.sin(a) * (y1 - y0) / 2); }
  return Float32Array.from(o);
}
function rdp(P, e) { if (P.length < 3) return P; const a = P[0], b = P.at(-1); let m = 0, k = 0; for (let i = 1; i < P.length - 1; i++) { const d = segDist(P[i][0], P[i][1], a[0], a[1], b[0], b[1]); if (d > m) { m = d; k = i; } } return m > e ? [...rdp(P.slice(0, k + 1), e).slice(0, -1), ...rdp(P.slice(k), e)] : [a, b]; }
function recognise(p) {   // renvoie {k, pts} ou null
  const P = []; for (let i = 0; i < p.length; i += 3) P.push([p[i], p[i + 1]]);
  if (P.length < 4) return null;
  let len = 0, bb = [1e9, 1e9, -1e9, -1e9]; P.forEach((q, i) => { if (i) len += Math.hypot(q[0] - P[i - 1][0], q[1] - P[i - 1][1]); bb = uni(bb, [q[0], q[1], q[0], q[1]]); });
  const a = P[0], b = P.at(-1), W = bb[2] - bb[0], H = bb[3] - bb[1], D = Math.hypot(W, H), gap = Math.hypot(a[0] - b[0], a[1] - b[1]);
  if (D < 14) return null;
  if (gap > len * .93 && P.every(q => segDist(q[0], q[1], ...a, ...b) < Math.max(5, len * .06))) { const sn = Math.abs(a[1] - b[1]) < len * .05 ? [b[0], a[1]] : Math.abs(a[0] - b[0]) < len * .05 ? [a[0], b[1]] : b; return { k: 'line', pts: shapePts('line', ...a, ...sn) }; }
  if (gap > D * .3) return null;
  const cx = (bb[0] + bb[2]) / 2, cy = (bb[1] + bb[3]) / 2, rx = W / 2 || 1, ry = H / 2 || 1;
  let err = 0; P.forEach(q => err += Math.abs(Math.hypot((q[0] - cx) / rx, (q[1] - cy) / ry) - 1)); err /= P.length;
  if (err < .085) { const rd = Math.abs(rx - ry) < Math.max(rx, ry) * .16 ? (rx + ry) / 2 : 0; return { k: 'ellipse', pts: shapePts('ellipse', cx - (rd || rx), cy - (rd || ry), cx + (rd || rx), cy + (rd || ry)) }; }
  // sommets : on part du point le plus éloigné du centre
  let s = 0, m = 0; P.forEach((q, i) => { const d = Math.hypot(q[0] - cx, q[1] - cy); if (d > m) { m = d; s = i; } });
  const R = [...P.slice(s), ...P.slice(0, s + 1)], v = rdp(R, D * .09).slice(0, -1);
  if (v.length === 3) return { k: 'tri', pts: Float32Array.from([...v, v[0]].flatMap(q => [q[0], q[1], 1])) };
  if (v.length === 4) {
    const side = v.every((q, i) => { const n = v[(i + 1) % 4], an = Math.abs(Math.atan2(n[1] - q[1], n[0] - q[0])) % (Math.PI / 2); return Math.min(an, Math.PI / 2 - an) < .28; });
    return { k: 'rect', pts: side ? shapePts('rect', ...bb) : Float32Array.from([...v, v[0]].flatMap(q => [q[0], q[1], 1])) };
  }
  return null;
}
