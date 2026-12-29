// Éléments posés sur la page : connecteurs, cartes mentales, commentaires, signatures, stickers, verrouillage, style de la sélection.
// Connecteur : {k:'cx', a, b (id d'un bloc ou [x,y]), c, w, ar flèche, st droit}. Commentaire : {k:'cm', x, y, t, d, ok}.
const vis1 = p => !p.hid;
let auTap = () => false;   // remplacé par audio.js
const obCls = o => (o.bg && !o.nd && !o.bx ? ' nt' : '') + (o.nd ? ' nd' : '') + (o.bx ? ' bx' : '') + (o.fp ? ' fp' : '') + (o.lk ? ' lk' : '');
const txtCss = (o, dk) => ({ background: o.bg || '', color: o.bg ? onColor(o.bg) : dk ? '#f2f2f2' : '', '--bd': o.bd ? `2px solid ${o.bd}` : 'none' });

// ---- connecteurs ----
const cxPrune = l => { const ids = new Set(l.map(o => o.id)), ok = v => typeof v !== 'string' || ids.has(v); return l.every(o => o.k !== 'cx' || ok(o.a) && ok(o.b)) ? l : l.filter(o => o.k !== 'cx' || ok(o.a) && ok(o.b)); };
const objAt = (P, x, y) => [...P.o].reverse().find(o => (o.k === 'text' || o.k === 'img') && !o.fp && x > o.x - 6 && x < o.x + o.w + 6 && y > o.y - 6 && y < o.y + oh(P, o) + 6);
function cxBox(P, v) {
  if (typeof v !== 'string') return [v[0], v[1], 0, 0]; const e = P.ov.querySelector(`.ob[data-id="${v}"]`), o = objOf(P, v); if (!o) return null;
  if (e) return [parseFloat(e.style.left), parseFloat(e.style.top), e.offsetWidth, e.offsetHeight]; if (o.k === 'img') return [o.x, o.y, o.w, o.h];
  const m = h('div', { class: 'ob tb' + obCls(o), style: `width:${o.w}px` }, h('div', { class: 'rt' })); m.firstChild.append(...sanitize(o.html).childNodes); $('meas').append(m); const hh = m.offsetHeight; m.remove(); return [o.x, o.y, o.w, hh];
}
function cxPath(A, B, st) {   // [x1,y1, c1, c2, x2,y2], d'un bord à l'autre
  const c = b => [b[0] + b[2] / 2, b[1] + b[3] / 2], [ax, ay] = c(A), [bx, by] = c(B), gx = Math.abs(bx - ax) - (A[2] + B[2]) / 2, gy = Math.abs(by - ay) - (A[3] + B[3]) / 2, H = gx >= gy, s = H ? Math.sign(bx - ax) || 1 : Math.sign(by - ay) || 1;
  const x1 = H ? ax + s * A[2] / 2 : ax, y1 = H ? ay : ay + s * A[3] / 2, x2 = H ? bx - s * B[2] / 2 : bx, y2 = H ? by : by - s * B[3] / 2, k = st ? 0 : Math.max(18, (H ? Math.abs(x2 - x1) : Math.abs(y2 - y1)) / 2) * s;
  return H ? [x1, y1, x1 + k, y1, x2 - k, y2, x2, y2] : [x1, y1, x1, y1 + k, x2, y2 - k, x2, y2];
}
const cxOf = (P, o) => { const A = cxBox(P, o.a), B = cxBox(P, o.b); return A && B && cxPath(A, B, o.st); };
const cxHead = (q, st) => { const a = st ? Math.atan2(q[7] - q[1], q[6] - q[0]) : Math.atan2(q[7] - q[5], q[6] - q[4]), l = 11; return [q[6] - l * Math.cos(a - .5), q[7] - l * Math.sin(a - .5), q[6] - l * Math.cos(a + .5), q[7] - l * Math.sin(a + .5)]; };
const cxSvg = (q, o) => `M${q[0]} ${q[1]}` + (o.st ? `L${q[6]} ${q[7]}` : `C${q.slice(2).join(' ')}`) + (o.ar ? (t => `M${t[0]} ${t[1]}L${q[6]} ${q[7]}L${t[2]} ${t[3]}`)(cxHead(q, o.st)) : '');
function cxDraw(P) {
  let s = P.ov.querySelector('.cxs'); const l = P.o.filter(o => o.k === 'cx'); if (!l.length) return s?.remove(); const N = 'http://www.w3.org/2000/svg';
  if (!s) { s = document.createElementNS(N, 'svg'); s.setAttribute('class', 'cxs'); P.ov.prepend(s); } const dk = dkOf(P); s.replaceChildren(...l.map(o => { const q = cxOf(P, o), p = document.createElementNS(N, 'path'); if (q) { p.setAttribute('d', cxSvg(q, o)); p.setAttribute('stroke', inkC(o.c, dk)); p.setAttribute('stroke-width', o.w); } return p; }));
}
async function cxPaint(x, P) { for (const o of P.o) if (o.k === 'cx') { const q = cxOf(P, o); if (!q) continue; x.save(); x.strokeStyle = inkC(o.c, x.dk); x.lineWidth = o.w; x.lineCap = x.lineJoin = 'round'; x.stroke(new Path2D(cxSvg(q, o))); x.restore(); } }
function cxNear(P, x, y, r) { return P.o.find(o => { if (o.k !== 'cx') return false; const q = cxOf(P, o); if (!q) return false; let a = [q[0], q[1]]; for (let i = 1; i <= 24; i++) { const t = i / 24, u = 1 - t, b = o.st ? [q[0] + (q[6] - q[0]) * t, q[1] + (q[7] - q[1]) * t] : [0, 1].map(k => u * u * u * q[k] + 3 * u * u * t * q[2 + k] + 3 * u * t * t * q[4 + k] + t * t * t * q[6 + k]); if (segDist(x, y, ...a, ...b) < r) return true; a = b; } return false; }); }
const at0 = e => ({ left: e.clientX, top: e.clientY, bottom: e.clientY, width: 0 });
function cxMenu(P, o, e) {
  const up = q => edit(P, P.s, P.o.map(x => x.id === o.id ? { ...x, ...q } : x)); setTimeout(() => pop(at0(e), h('h3', {}, 'Connecteur'), mi('arrow', o.ar ? 'Retirer la flèche' : 'Ajouter une flèche', () => up({ ar: o.ar ? 0 : 1 })), mi('conn', o.st ? 'Tracé courbe' : 'Tracé droit', () => up({ st: o.st ? 0 : 1 })), swatches(PAL, o.c, c => { closePop(); up({ c }); }), mi('trash', 'Supprimer', () => edit(P, P.s, P.o.filter(x => x.id !== o.id)), 'red')), 0);
}
function cxDrag(a, e) { const [x, y] = loc(a, e), A = a.from ? cxBox(a.P, a.from.id) : [...a.b, 0, 0], to = objAt(a.P, x, y), B = to && to !== a.from ? cxBox(a.P, to.id) : [x, y, 0, 0], q = S.shape; tl.clearRect(0, 0, a.P.w, a.P.h); tl.strokeStyle = inkC(q.cols[q.c], dkOf(a.P)); tl.lineWidth = q.ws[q.w]; tl.lineCap = tl.lineJoin = 'round'; tl.stroke(new Path2D(cxSvg(cxPath(A, B), { ar: 1 }))); if (to && to !== a.from) { tl.strokeStyle = '#0a84ff'; tl.strokeRect(B[0] - 4, B[1] - 4, B[2] + 8, B[3] + 8); } a.mv = 1; }
function cxDrop(a, e) { const p = loc(a, e), to = objAt(a.P, ...p), q = S.shape; if (!a.mv || Math.hypot(p[0] - a.b[0], p[1] - a.b[1]) < 14 || to && to === a.from) return; edit(a.P, a.P.s, [...a.P.o, { id: uid(), k: 'cx', a: a.from?.id || a.b, b: to?.id || p, c: q.cols[q.c], w: q.ws[q.w], ar: 1 }]); }
document.addEventListener('input', e => { const P = e.target.closest?.('.ov')?.P; if (P && P.o.some(o => o.k === 'cx')) requestAnimationFrame(() => cxDraw(P)); });

// ---- cartes mentales et diagrammes : des blocs reliés, modifiables un par un ----
const node = (x, y, w, t, bg, o) => ({ id: uid(), k: 'text', nd: 1, x, y, w, bg, html: `<p style="text-align:center">${xe(t)}</p>`, ...o });
const link = (a, b, c = '#6e6e73', ar = 0, o) => ({ id: uid(), k: 'cx', a: a.id, b: b.id, c, w: 2, ar, ...o });
const MC = ['#cfe9ff', '#cdf2d2', '#ffe2b8', '#ffc9d8', '#e3d6ff', '#fff2a8'];
function mindAdd(P, q) {
  const kids = P.o.filter(o => o.k === 'cx' && o.a === q.id && typeof o.b === 'string').map(o => objOf(P, o.b)).filter(Boolean), root = !P.o.some(o => o.k === 'cx' && o.b === q.id), left = q.x + q.w + 60 + 150 > P.w, w = 150, x = left ? Math.max(8, q.x - 60 - w) : q.x + q.w + 60, last = kids.sort((a, b) => a.y - b.y).at(-1);
  const n = node(x, last ? clamp(last.y + oh(P, last) + 16, 0, P.h - 60) : q.y, w, '', root ? MC[kids.length % MC.length] : q.bg); n.html = '<p style="text-align:center"><br></p>'; edit(P, P.s, [...P.o, n, link(q, n)]); focusObj(P, n.id);
}
function mindTidy(P, id) {   // range l'arbre qui part de ce bloc
  const pos = new Map(), seen = new Set(), kids = i => P.o.filter(o => o.k === 'cx' && o.a === i && typeof o.b === 'string' && !seen.has(o.b)).map(o => objOf(P, o.b)).filter(Boolean), r = objOf(P, id); let y = 40;
  const go = (o, x) => { seen.add(o.id); const k = kids(o.id), hh = oh(P, o); k.forEach(q => seen.add(q.id)); if (!k.length) { pos.set(o.id, [x, y]); y += hh + 18; return; } const y0 = y; k.forEach(q => go(q, x + o.w + 60)); const a = pos.get(k[0].id)[1], z = pos.get(k.at(-1).id)[1] + oh(P, k.at(-1)); pos.set(o.id, [x, (a + z - hh) / 2]); y = Math.max(y, y0 + hh + 18); };
  go(r, Math.min(r.x, 60)); const dy = clamp(r.y - pos.get(id)[1], 20 - Math.min(...[...pos.values()].map(p => p[1])), Math.max(0, P.h - y)); clearSel(); edit(P, P.s, P.o.map(o => pos.has(o.id) ? { ...o, x: pos.get(o.id)[0], y: pos.get(o.id)[1] + dy } : o));
}
const DIAG = {
  'Carte mentale': (x, y) => { const c = node(x + 20, y + 150, 160, 'Sujet', '#0068d6'), k = MC.slice(0, 4).map((b, i) => node(x + 260, y + 20 + i * 90, 160, 'Idée ' + (i + 1), b)); return [c, ...k, ...k.map(n => link(c, n))]; },
  Organigramme: (x, y) => { const c = node(x + 190, y, 170, 'Responsable', '#0068d6'), k = [0, 1, 2].map(i => node(x + i * 190, y + 130, 160, 'Équipe ' + (i + 1), MC[i])); return [c, ...k, ...k.map(n => link(c, n))]; },
  Étapes: (x, y) => { const k = ['Début', 'Étape', 'Décision', 'Fin'].map((t, i) => node(x + 190, y + i * 110, 170, t, MC[(i + 1) % 6])); return [...k, ...k.slice(1).map((n, i) => link(k[i], n, '#111111', 1))]; },
  Comparaison: (x, y) => { const c = node(x + 200, y, 160, 'Comparer', '#7b4bb3'), a = [0, 1].map(i => node(x + i * 320, y + 110, 240, 'Côté ' + 'AB'[i], MC[i])); return [c, ...a, ...a.map(n => link(c, n))]; },
  Frise: (x, y) => { const k = [0, 1, 2, 3].map(i => node(x + i * 150, y + (i % 2) * 90, 130, 'Date ' + (i + 1), MC[i])); return [...k, ...k.slice(1).map((n, i) => link(k[i], n, '#111111', 1, { st: 1 }))]; },
  Cycle: (x, y) => { const k = [0, 1, 2, 3].map(i => node(x + 190 + [0, 190, 0, -190][i], y + [0, 120, 240, 120][i], 150, 'Phase ' + (i + 1), MC[i])); return [...k, ...k.map((n, i) => link(n, k[(i + 1) % 4], '#111111', 1))]; }
};
async function putObjs(mk) { const P = pageNow(); await load(P); const y = clamp(view()[1] - P.y + 120, 40, Math.max(40, P.h - 480)), l = mk(Math.max(20, (P.w - 560) / 2), y); edit(P, P.s, [...P.o, ...l]); setTool('lasso'); select(P, new Set(), new Set(l.filter(o => o.k !== 'cx').map(o => o.id))); }

// ---- commentaires ----
T.note = { down(a, e) { a.b = loc(a, e); }, move() { }, up(a, e, c) { if (c) return; const P = a.P, [x, y] = a.b; if (cmTap(P, x, y)) return; cmEdit(P, { id: uid(), k: 'cm', x: clamp(x - 15, 0, P.w - 30), y: clamp(y - 15, 0, P.h - 30), w: 30, h: 30, t: '', c: S.cmc || '#ffcc00', d: Date.now() }, true); } };
const cmEl = (P, o) => h('div', { class: 'cmk' + (o.ok ? ' ok' : ''), 'data-id': o.id, role: 'img', 'aria-label': 'Commentaire : ' + o.t, style: { left: o.x + 'px', top: o.y + 'px', background: o.c, color: onColor(o.c) } }, ic(o.ok ? 'check' : 'comment'));
function cmTap(P, x, y) { const o = [...P.o].reverse().find(o => o.k === 'cm' && Math.hypot(x - o.x - 15, y - o.y - 15) < Math.max(20, 22 / E.z)); if (!o) return false; if (E.tool === 'lasso') { select(P, new Set(), new Set([o.id])); return true; } cmEdit(P, o); return true; }
function cmEdit(P, o, neu) {
  const t = h('textarea', { class: 'in ta', id: 'cmt', rows: 5, placeholder: 'Ton commentaire', 'aria-label': 'Commentaire' }); t.value = o.t; let c = o.c, im = o.im; const cs = h('div', {}), dr = () => cs.replaceChildren(h('div', { class: 'sw' }, ['#ffcc00', '#ff8fc4', '#6fd8ff', '#8ff06a', '#ffb340', '#c9a2ff', '#ffffff'].map(q => h('button', { class: q === c ? 'on' : '', 'aria-label': 'Couleur ' + q, onclick: () => { c = q; dr(); } }, h('i', { style: { background: q } }))))); dr();
  const save = q => { const n = { ...o, t: t.value.trim(), c, im: im ? 1 : 0, ...q }; S.cmc = c; saveS(); if (!n.t) return neu ? undefined : del(); edit(P, P.s, neu ? [...P.o, n] : P.o.map(x => x.id === o.id ? n : x)); if (!$('side').hidden) buildSide(); }, del = () => { edit(P, P.s, P.o.filter(x => x.id !== o.id)); if (!$('side').hidden) buildSide(); };
  dialog(neu ? 'Nouveau commentaire' : 'Commentaire du ' + fmtDate(o.d), h('div', {}, t, cs, sw('Important', im, v => im = v, 'cmim')), [neu ? null : ['Supprimer', del, 'r'], neu ? null : [o.ok ? 'Rouvrir' : 'Marquer traité', () => save({ ok: o.ok ? 0 : 1 }), 'g'], ['Enregistrer', () => save()]].filter(Boolean)); setTimeout(() => t.focus(), 60);
}
function cmPaint(x, o) { x.save(); x.globalAlpha = o.ok ? .5 : 1; x.fillStyle = o.c; x.beginPath(); x.roundRect(o.x + 2, o.y + 2, 26, 22, 6); x.fill(); x.beginPath(); x.moveTo(o.x + 8, o.y + 23); x.lineTo(o.x + 8, o.y + 30); x.lineTo(o.x + 16, o.y + 23); x.fill(); x.strokeStyle = onColor(o.c); x.lineWidth = 2; for (const k of [9, 14]) { x.beginPath(); x.moveTo(o.x + 8, o.y + k); x.lineTo(o.x + 22, o.y + k); x.stroke(); } x.restore(); }

// ---- verrouillage ----
function unlockMenu(P, s, o, e) { setTimeout(() => menu(at0(e), [['unlock', 'Déverrouiller', () => { if (s) { const n = { ...s }; delete n.lk; edit(P, P.s.map(x => x === s ? n : x), P.o); select(P, new Set([n]), new Set()); } else { edit(P, P.s, P.o.map(x => x.id === o.id ? { ...x, lk: 0 } : x)); select(P, new Set(), new Set([o.id])); } }], ['unlock', 'Tout déverrouiller sur la page', () => edit(P, P.s.map(x => { if (!x.lk) return x; const n = { ...x }; delete n.lk; return n; }), P.o.map(x => x.lk ? { ...x, lk: 0 } : x))]]), 0); }

// ---- barre et style de la sélection ----
function selBar() {
  const { P, s, o } = E.sel, one = o.size === 1 && !s.size && objOf(P, [...o][0]), tx = P.o.filter(x => o.has(x.id) && x.k === 'text'), b = (l, fn) => h('button', { onclick: fn }, l);
  const order = f => { const a = P.o.filter(x => o.has(x.id)), r = P.o.filter(x => !o.has(x.id)); edit(P, P.s, f ? [...r, ...a] : [...a, ...r]); };
  return h('div', { id: 'selm' }, s.size || tx.length ? b('Style', e => styleMenu(e.currentTarget)) : null, one?.nd ? b('Ajouter une branche', () => { clearSel(); setTool('text'); mindAdd(P, one); }) : null, one?.nd ? b('Ranger', () => mindTidy(P, one.id)) : null,
    b('Copier', () => { selCopy(); toast('Copié'); }), b('Couper', () => { selCopy(); selDel(); }), b('Dupliquer', () => { selCopy(); paste(P, 24, 24); }), s.size && caps.ai ? b('Convertir en texte', () => selOCR()) : null, o.size ? b('Ordre', e => menu(e.currentTarget, [['up', 'Mettre devant', () => order(1)], ['down', 'Mettre derrière', () => order(0)]])) : null,
    b('Verrouiller', () => { selMap(x => ({ ...x, lk: 1 }), x => ({ ...x, lk: 1 })); clearSel(); toast('Verrouillé. Touche-le au lasso pour le déverrouiller.'); }), b('Fiche', selCard), b('Élément', () => saveElem()), b('Image', () => selShot()), b('Supprimer', selDel));
}
function styleMenu(a) {   // les réglages continus sont appliqués une seule fois, à la fermeture
  const { P, s, o } = E.sel, st = [...s], tx = P.o.filter(x => o.has(x.id) && x.k === 'text' && !x.fp), sh = st.filter(x => /[so]/.test(x.t)), q = {}, now = (fs, fo) => { closePop(); selMap(fs || (x => x), fo); };
  const k = []; if (st.length) k.push(h('h3', {}, 'Couleur du trait'), swatches(PAL, st[0].c.slice(0, 7), c => now(x => box({ ...x, c: withAl(c, alOf(x.c)) }))), h('div', { class: 'pad' }, range('Épaisseur du trait', st[0].w, .5, 40, .1, v => q.w = v, v => v.toFixed(1) + ' px'), range('Opacité du trait', alOf(st[0].c), .1, 1, .05, v => q.al = v, v => Math.round(v * 100) + ' %')));
  if (sh.length) k.push(h('h3', {}, 'Fond de la forme'), swatches(PAL, sh[0].fl?.slice(0, 7), c => now(x => /[so]/.test(x.t) ? { ...x, fl: c ? withAl(c, sh[0].fl ? alOf(sh[0].fl) : 1) : undefined } : x), 'Aucun'), h('div', { class: 'pad' }, sh[0].fl ? range('Opacité du fond', alOf(sh[0].fl), .1, 1, .05, v => q.fa = v, v => Math.round(v * 100) + ' %') : null, sw('Contour en tirets', sh[0].ds, v => q.ds = v)));
  if (tx.length) k.push(h('h3', {}, 'Fond du bloc'), swatches(['#fff2a8', '#ffe2b8', '#ffc9d8', '#e3d6ff', '#cfe9ff', '#cdf2d2', '#ffffff', '#0068d6', '#248a3d', '#d70015', '#7b4bb3', '#111111', '#ececf0', '#8b5e3c'], tx[0].bg, c => now(null, x => x.k === 'text' ? { ...x, bg: c || undefined, bx: x.nd ? 0 : 1 } : x), 'Sans fond'), h('h3', {}, 'Bordure'), swatches(PAL, tx[0].bd, c => now(null, x => x.k === 'text' ? { ...x, bd: c || undefined, bx: x.nd ? 0 : 1 } : x), 'Sans bordure'));
  pop(a, k); curPop.done = () => { if (!E.sel || !Object.keys(q).length) return; const z = { ...q }; for (const i in q) delete q[i]; selMap(x => { const n = { ...x }; if (z.w) n.w = z.w; if (z.al) n.c = withAl(n.c, z.al); if (/[so]/.test(x.t)) { if (z.fa && n.fl) n.fl = withAl(n.fl, z.fa); if ('ds' in z) z.ds ? n.ds = 1 : delete n.ds; } return box(n); }); };
}

// ---- stylos : opacité, favoris, palettes ----
const PALS = [['Cours', ['#111111', '#0068d6', '#d70015', '#248a3d', '#ff6b00']], ['Pastel', ['#6b7fd7', '#e58aa0', '#7cc49a', '#e0a458', '#a58bd6']], ['Terre', ['#5d4037', '#8b5e3c', '#c17f3a', '#7a8b2f', '#3f5d5a']], ['Océan', ['#0b3d91', '#0068d6', '#00838f', '#00c7be', '#5856d6']], ['Contraste', ['#111111', '#d70015', '#0b3d91']]];
const pct = v => Math.round(v * 100) + ' %';
function penMenu(a) {
  const p = S.pen; pop(a, PENS.map(([t, i, l]) => mi(i, l, () => { p.t = t; saveS(); buildOpts(); }, p.t === t ? 'on' : '')), h('hr'), h('div', { class: 'pad' }, range('Opacité', p.al || 1, .1, 1, .05, v => { p.al = v; saveS(); setTool('pen'); }, pct), range('Sensibilité à la pression', S.press, 0, 1, .05, v => { S.press = v; saveS(); }, pct), range('Stabilisation', S.stab, 0, .9, .05, v => { S.stab = v; saveS(); }, pct)), h('hr'), mi('palette', 'Palettes de couleurs…', palDlg), mi('star', 'Ajouter ce stylo aux favoris', favAdd));
}
function favAdd() { const p = S.pen, l = S.favs ||= []; const f = { t: p.t, c: p.cols[p.c], w: p.ws[p.w], al: p.al || 1 }; if (l.some(x => JSON.stringify(x) === JSON.stringify(f))) return toast('Ce stylo est déjà dans tes favoris'); if (l.length > 7) return toast('8 favoris au maximum : retire-en un d’abord'); l.push(f); saveS(); buildOpts(); }
const favBar = () => (S.favs || []).map((f, i) => h('button', { class: 'dot fv', 'aria-label': 'Stylo favori ' + (i + 1), title: (PENS.find(x => x[0] === f.t) || PENS[0])[2], onclick: e => { const p = S.pen, on = p.t === f.t && p.cols[p.c] === f.c && p.ws[p.w] === f.w; if (on) return menu(e.currentTarget, [['trash', 'Retirer des favoris', () => { S.favs.splice(i, 1); saveS(); buildOpts(); }]]); p.t = f.t; p.al = f.al; const k = p.cols.indexOf(f.c); if (k >= 0) p.c = k; else p.cols[p.c] = f.c; p.ws[p.w] = f.w; saveS(); setTool('pen'); } }, h('i', { style: { background: inkC(f.c, E.d ? dkOf(pageNow() || { m: E.d.pages[0] }) : null), height: clamp(f.w * 1.6, 3, 20) + 'px', opacity: f.al } }), ic((PENS.find(x => x[0] === f.t) || PENS[0])[1])));
function palDlg() {
  const g = h('div', {}), dr = () => g.replaceChildren(...[...PALS, ...(S.pals || [])].map(([n, c], i) => h('div', { class: 'ln' }, h('button', { class: 'pal', onclick: () => { S.pen.cols = c.slice(); S.pen.c = 0; saveS(); buildOpts(); toast('Palette appliquée au stylo'); } }, h('span', {}, n), c.map(q => h('i', { style: { background: q } }))), i >= PALS.length ? btn('trash', 'Supprimer ' + n, () => { S.pals.splice(i - PALS.length, 1); saveS(); dr(); }) : null))); dr();
  dialog('Palettes de couleurs', h('div', {}, h('p', {}, 'Touche une palette pour l’utiliser avec le stylo.'), g), [['Enregistrer mes couleurs actuelles', () => { askText('Nom de la palette', 'Ma palette', v => { (S.pals ||= []).push([v || 'Ma palette', S.pen.cols.slice()]); saveS(); dr(); }); return false; }, 'g'], ['Terminé']]);
}
function hlMenu(a) { const q = S.hl, up = () => { saveS(); setTool('hl'); }; pop(a, h('h3', {}, 'Pointe'), h('div', { class: 'pad' }, seg([['h', 'Ronde'], ['k', 'Biseautée'], ['u', 'Souligner']], q.t || 'h', v => { q.t = v; up(); }), range('Opacité', q.al || 1, .3, 1, .05, v => { q.al = v; up(); }, v => Math.round(v * 50) + ' %'), sw('Toujours tracer droit', q.straight, v => { q.straight = v; up(); })), h('hr'), mi('palette', 'Couleurs pastel', () => { q.cols = ['#fff3a3', '#c8f2c2', '#c4e6ff', '#ffd1e3', '#dfd0ff']; q.c = 0; up(); }), mi('palette', 'Couleurs vives', () => { q.cols = ['#ffe600', '#8ff06a', '#6fd8ff', '#ff8fc4']; q.c = 0; up(); })); }
function fillMenu(a) { const q = S.shape; pop(a, h('h3', {}, 'Remplissage'), swatches(PAL, q.fill, c => { q.fill = c; saveS(); closePop(); buildOpts(); }, 'Sans remplissage'), h('div', { class: 'pad' }, range('Opacité', q.fa ?? 1, .1, 1, .05, v => { q.fa = v; saveS(); }, pct))); }

// ---- bibliothèque d'éléments ----
const STICK = [...'⭐❤️✅❌❗❓💡📌🔥🎯📚✏️📎🧠⏰🏆👍👀🌱☀️🎉🚀🔑⚠️'.matchAll(/\p{Extended_Pictographic}\ufe0f?/gu)].map(m => m[0]);
function elemMenu(a) {
  const P = pageNow(), y0 = d => clamp(view()[1] - P.y + 120, 20, P.h - d), els = [...DB.elems].filter(([, x]) => !x.del && x.bb), put = async x => { closePop(); await load(P); paste(P, 80 - x.bb[0], y0(120) - x.bb[1], { s: x.s.map(unpack), o: x.o, bb: x.bb, as: x.as }); };
  const grid = l => h('div', { class: 'paps', style: 'padding:4px 10px;width:320px' }, l.map(([, x]) => h('button', { onclick: () => put(x) }, h('i', { style: { backgroundImage: `url(${x.th})`, backgroundSize: 'contain', backgroundPosition: 'center', backgroundRepeat: 'no-repeat', backgroundColor: '#fff', aspectRatio: x.sig ? 2 : 1 } }), x.t))), sig = els.filter(([, x]) => x.sig), own = els.filter(([, x]) => !x.sig);
  pop(a, h('h3', {}, 'Notes repositionnables'), h('div', { class: 'sw' }, ['#fff2a8', '#ffd3a8', '#ffc9d8', '#cfe9ff', '#cdf2d2', '#e3d6ff', '#ffffff'].map(c => h('button', { 'aria-label': 'Note ' + c, onclick: () => { closePop(); setTool('text'); newText(P, 80, y0(200), { w: 220, bg: c }); } }, h('i', { style: { background: c, borderRadius: '6px' } })))),
    h('h3', {}, 'Schémas'), h('div', { class: 'chips' }, Object.keys(DIAG).map(k => h('button', { onclick: () => { closePop(); putObjs(DIAG[k]); } }, k))), h('h3', {}, 'Stickers'), h('div', { class: 'syms' }, STICK.map(c => h('button', { 'aria-label': 'Sticker ' + c, onclick: () => { closePop(); putObjs((x, y) => [{ id: uid(), k: 'text', x: x + 200, y, w: 90, html: `<p style="text-align:center"><span style="font-size:56px">${c}</span></p>` }]); } }, c))),
    h('h3', {}, 'Signatures'), sig.length ? grid(sig) : null, mi('sign', 'Nouvelle signature…', signDlg), h('h3', {}, 'Mes éléments'), own.length ? grid(own) : h('p', { class: 'hint' }, 'Entoure un dessin au lasso, puis « Élément » : il sera réutilisable ici.'),
    els.length ? mi('trash', 'Supprimer des éléments', () => dialog('Supprimer des éléments', h('div', { class: 'paps' }, els.map(([k, x]) => h('button', { onclick: e => { putMeta(k, { del: 1 }); e.currentTarget.remove(); } }, h('i', { style: { backgroundImage: `url(${x.th})`, backgroundSize: 'contain', backgroundRepeat: 'no-repeat', backgroundPosition: 'center', backgroundColor: '#fff' } }), 'Supprimer'))))) : null);
}
function signDlg() {
  const c = h('canvas', { width: 1000, height: 440, class: 'pad2', 'aria-label': 'Zone de signature' }), x = c.getContext('2d'); let st = [], s = null, col = '#1d2f6f'; const at = e => { const r = c.getBoundingClientRect(), k = 500 / r.width; return [(e.clientX - r.left) * k, (e.clientY - r.top) * k, e.pointerType === 'pen' ? .4 + (e.pressure || .5) * 1.1 : 1]; }, dr = () => { x.setTransform(2, 0, 0, 2, 0, 0); x.clearRect(0, 0, 500, 220); st.forEach(q => drawStroke(x, q)); };
  c.addEventListener('pointerdown', e => { e.preventDefault(); c.setPointerCapture(e.pointerId); s = { t: 'f', c: col, w: 2.6, p: at(e) }; st.push(s); dr(); }); c.addEventListener('pointermove', e => { if (!s) return; for (const q of e.getCoalescedEvents?.() || [e]) s.p.push(...at(q)); dr(); }); for (const n of ['pointerup', 'pointercancel']) c.addEventListener(n, () => { s = null; });
  dialog('Nouvelle signature', h('div', {}, h('p', {}, 'Signe dans le cadre. Elle sera gardée dans tes éléments.'), c, seg([['#1d2f6f', 'Encre bleue'], ['#111111', 'Encre noire']], col, v => { col = v; st.forEach(q => q.c = v); dr(); })), [['Effacer', () => { st = []; dr(); return false; }, 'g'], ['Enregistrer', async () => {
    if (!st.length) { toast('Signe d’abord dans le cadre'); return false; } const l = st.map(q => box({ ...q, p: Float32Array.from(q.p) })); let bb = null; l.forEach(q => bb = uni(bb, q.bb)); const t = document.createElement('canvas'); t.width = 200; t.height = 100; const y = t.getContext('2d'), k = Math.min(190 / (bb[2] - bb[0]), 90 / (bb[3] - bb[1])); y.setTransform(k, 0, 0, k, 100 - (bb[0] + bb[2]) / 2 * k, 50 - (bb[1] + bb[3]) / 2 * k); l.forEach(q => drawStroke(y, q)); await putMeta('e_' + uid(), { t: 'Signature', sig: 1, s: l.map(pack), o: [], bb, th: t.toDataURL() }); toast('Signature enregistrée : retrouve-la dans Éléments');
  }]]);
}
