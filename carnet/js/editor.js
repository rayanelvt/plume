// Éditeur : pages, zoom, stylet, outils, sélection, annulation.
const E = { d: null, k: '', z: 1, tool: 'pen', pages: [], gap: 24, un: [], re: [], act: null, sel: null, size: [794, 1123], minPages: () => 1, setPages: () => { }, lastPen: 0 };
const sc = $('scroll'), world = $('world'), wund = $('under'), over = $('over'), wtop = $('wtop'), wet = $('wet'), tail = $('tail'), wx = wet.getContext('2d'), tl = tail.getContext('2d');
const dpr = () => Math.min(window.devicePixelRatio || 1, 3);
let clip = null, stageR = { left: 0, top: 0, width: 1, height: 1 };

// ---- ouverture ----
async function openDoc(k, page = 0, quiet) {
  const d = DB.docs.get(k); if (!d || d.del) return; if (d.lock && !await unlock(k)) return; if (E.d && !quiet && E.k !== k) navMark(); if (E.d) TB.pos[E.k] = pageNow()?.i || 0;
  await closeDoc(true);
  E.k = k; E.d = d; E.un = []; E.re = []; E.pages = []; for (const x of [wund, world, over, wtop]) x.replaceChildren(); E.gap = 24;
  $('lib').hidden = true; $('edt').hidden = false; try { localStorage.pcOpen = k; } catch { }
  E.size = d.kind === 'doc' ? d.set.size.slice() : [Math.max(...d.pages.map(p => p.sz[0])), 0];
  E.vm = d.kind === 'doc' ? 'c' : d.vm || S.vm || 'c'; E.one = page; floatBar(); buildBars(); tabsBar(); navBtn(); applyHs(); auLoad(k); measure();
  if (d.kind === 'doc') {
    const m = d.set;
    const ed = h('div', { id: 'ed', class: 'rt', contenteditable: 'true', spellcheck: 'true', lang: 'fr', 'aria-label': 'Texte du document' });
    world.append(h('div', { id: 'flow', style: `width:${E.size[0]}px;padding:${m.mt}px ${m.mr}px 0 ${m.ml}px` }, h('div', { id: 'fbox' }, ed))); docDress();
    const b = await getPage(k, 'body'); if (E.k !== k) return;
    ed.append(...sanitize(b?.html || '').childNodes); if (!ed.firstChild) ed.append(h('p', {}, h('br'))); hydrate(ed, d).then(repaginate); E.tx0 = cleanHTML(ed);
    try { document.execCommand('defaultParagraphSeparator', false, 'p'); } catch { }
    wire(ed, d); let t; ed.addEventListener('input', () => { repaginate(); textDirty('body', ed); });
  }
  E.minPages = () => { let n = 1; d.pages.forEach((p, i) => { if (p.n) n = i + 1; }); return Math.max(n, d.min || 1); };
  E.setPages = N => { const p = d.pages; let c = 0; while (p.length < N) { p.push({ id: uid() }); c = 1; } while (p.length > N && !p.at(-1).n) { p.pop(); c = 1; } if (c || E.pages.length !== p.length) { layout(); } };
  layout(); fitWidth(); if (d.kind === 'doc') paginate();
  if (page) goPage(page, 1); else sc.scrollTop = 0;
  setTool(d.kind === 'doc' && !d.used ? 'text' : S.tool === 'text' && d.kind !== 'doc' ? 'pen' : S.tool); if (d.kind === 'doc' && !d.used) { const l = $('ed').lastElementChild, f = $('ed').firstElementChild; svR = document.createRange(); svR.selectNodeContents(f?.textContent ? f : l || $('ed')); svR.collapse(!f?.textContent); restore(); } d.used = 1;
  if (S.side && innerWidth > 700) toggleSide(true); update();
}
async function closeDoc(stay) {
  if (!E.d) return; if (AU.r) await auStop(); if (!E.d) return; const k = E.k, d = E.d; AU.el.pause(); AU.l = []; AU.cur = AU.src = null; $('aupl').hidden = true; blurText(); flushText(); await Promise.all(E.pages.map(p => savePage(p, true)));
  if (!d.lock) try { d.th = await coverThumb(); } catch { } if (d.chg) { delete d.chg; d.m = Date.now(); await putMeta(k, d); } snap(k); if (!stay) KEYS.clear();
  clearSel(); E.pages.forEach(unmount); E.d = null; E.k = ''; E.pages = []; for (const x of [wund, world, over, wtop]) x.replaceChildren(); $('find').hidden = true; $('mpan').hidden = true; $('rib').hidden = true; $('side').hidden = true; svR = null; closePop();
  if (!stay) { $('edt').hidden = true; $('edt').classList.remove('full'); $('fullx').hidden = true; $('lib').hidden = false; pks = null; try { delete localStorage.pcOpen; } catch { } renderLib(); }
}
function measure() {
  stageR = $('stage').getBoundingClientRect(); const D = dpr();
  for (const c of [wet, tail]) { const w = Math.round(stageR.width * D), hh = Math.round(stageR.height * D); if (c.width !== w || c.height !== hh) { c.width = w; c.height = hh; c.style.width = stageR.width + 'px'; c.style.height = stageR.height + 'px'; } }
}
const psize = p => E.d.kind === 'doc' ? E.size : p.sz;
// papier affiché : en mode sombre, les papiers clairs deviennent foncés à l'écran (jamais à l'export)
const isDark = () => { const t = document.documentElement.dataset.theme; return t ? t === 'dark' : matchMedia('(prefers-color-scheme:dark)').matches; };
const ppaper = (p, real = E.real) => { const [k, bg] = E.d.kind === 'doc' ? [E.d.paper || 'blanc', E.d.bg || '#ffffff'] : [p.p, p.bg || '#ffffff']; return [k, !real && S.dkp && isDark() && !p?.img && lum(bg) > .2 ? '#1c1c1e' : bg]; };
const dkOf = (P, real) => { const b = ppaper(P.m, real)[1]; return lum(b) < .2 ? b : null; };
function retheme() { if (!E.d) return; if (isDoc()) docDress(); layout(); buildOpts(); }
matchMedia('(prefers-color-scheme:dark)').addEventListener('change', retheme); new MutationObserver(retheme).observe(document.documentElement, { attributeFilter: ['data-theme'] });
function layout(quiet) {
  const d = E.d, old = new Map(E.pages.map(p => [p.id, p])), q0 = posOf(d); E.W = q0.W; E.H = q0.H;
  E.pages = d.pages.map((m, i) => {
    const [w, hh] = psize(m), P = old.get(m.id) || { id: m.id, s: [], o: [], on: false }; old.delete(m.id);
    const { x, y, hid } = q0.at[i]; Object.assign(P, { m, i, w, h: hh, x, y, hid });
    if (!P.el) { P.el = h('div', { class: 'pg' }); P.ov = h('div', { class: 'ov' }); P.ov.P = P; P.tv = h('div', { class: 'tv' }); P.q = s => [...P.ov.querySelectorAll(s), ...P.tv.querySelectorAll(s)]; }
    const [pt, bg] = ppaper(m); P.el.style.background = pap(pt).k === 'blanc' ? bg : paperURL(pt, w, hh, bg) + ' 0 0/100% 100%, ' + bg; const rp = P.bg !== undefined && P.bg !== bg && P.on && P.ok; P.bg = bg; const pk = [pt, bg, w, hh, m.img].join(); if (P.pk !== pk) { P.pk = pk; if (P.pap) { P.pap.width = 0; P.pap.remove(); P.pap = null; } P.pw = null; if (P.on && P.ok && !rp) paintPap(P); }
    for (const e of [P.ov, P.tv]) Object.assign(e.style, { left: P.x + 'px', top: y + 'px', width: w + 'px', height: hh + 'px' }); P.ov.classList.toggle('dk', lum(bg) < .2);  if (rp) { paintPage(P); P.ov.querySelectorAll('.ob').forEach(x => x.remove()); drawObjs(P); }
    if (!P.el.parentNode) wund.append(P.el); if (!P.ov.parentNode) world.append(P.ov); if (!P.tv.parentNode) wtop.append(P.tv);
    if (P.on && fpEl(P)) fpDress(P, fpOf(P), fpEl(P));
    P.ov.style.display = P.tv.style.display = hid ? 'none' : ''; placePg(P); headFoot(P); return P;
  });
  for (const P of old.values()) { unmount(P); P.el.remove(); P.ov.remove(); P.tv.remove(); }
  applyZ(); requestAnimationFrame(update); if (!$('side').hidden && !quiet) buildSide();
}
function headFoot(P) {
  P.ov.querySelectorAll('.hf').forEach(x => x.remove()); const m = E.d.set; if (E.d.kind !== 'doc') return;
  for (const q of hfList(P)) P.ov.append(h('div', { class: 'hf', style: { left: m.ml + 'px', right: m.mr + 'px', top: q.y + 'px', textAlign: q.al } }, q.t));
}
function hfList(P) { const m = E.d.set, o = [], n = `${P.i + 1}`; if (m.head) o.push({ t: m.head, y: Math.max(12, m.mt / 2 - 8), al: 'left' }); const y = P.h - Math.max(28, m.mb / 2 + 8); if (m.foot) o.push({ t: m.foot, y, al: 'left' }); if (m.num) o.push({ t: m.num === 2 ? `${n} / ${E.pages.length || E.d.pages.length}` : n, y, al: m.foot ? 'right' : 'center' }); return o; }

// ---- zoom ----
// Le papier et l'encre sont posés en taille réelle, hors du bloc agrandi : le système n'a jamais à les étirer.
// Ordre : #under (papier) < #world (texte, images) < #over (encre) < #wtop (caches, commentaires, sélection).
function placeCv(P, k) {
  const c = P[k], w = k === 'pap' ? P.pw : P.win; if (!c || !w) return; const D = dpr(), x = c.w || w, s = E.z / x.R, one = Math.abs(s * D - 1) < 1e-4, q = v => one ? Math.round(v * D) / D : v;
  Object.assign(c.style, { left: q((P.x + x.b[0]) * E.z) + 'px', top: q((P.y + x.b[1]) * E.z) + 'px', width: (one ? c.width / D : c.width * s) + 'px', height: (one ? c.height / D : c.height * s) + 'px', display: P.hid ? 'none' : '' });
}
function placePg(P) {
  const on = P.on && !P.hid; P.el.style.display = on ? '' : 'none'; if (on) Object.assign(P.el.style, { left: P.x * E.z + 'px', top: P.y * E.z + 'px', width: P.w * E.z + 'px', height: P.h * E.z + 'px' });
  for (const k of ['pap', 'hlc', 'ink']) placeCv(P, k);
}
function applyZ() { for (const x of [world, wtop]) { x.style.transform = `scale(${E.z})`; x.style.width = E.W + 'px'; x.style.height = E.H + 'px'; } for (const P of E.pages) if (P.on) placePg(P); const H = $('hold'); H.style.setProperty('--iz', 1 / E.z); { const w = E.W * E.z, D = dpr(), g = sc.clientWidth - w; H.style.width = (g > 0 ? sc.clientWidth - 2 * Math.round(g / 2 * D) / D : w) + 'px'; } H.style.height = E.H * E.z + 'px'; H.style.marginTop = (E.d.kind === 'doc' ? 68 : 16) + 'px'; H.style.marginBottom = Math.round(stageR.height * .5) + 'px'; }
let zt; function zoomTo(z, cx, cy) {
  z = clamp(z, .3, 5); const r = world.getBoundingClientRect(), wxp = (cx - r.left) / E.z, wy = (cy - r.top) / E.z; E.z = z; applyZ();
  const q = world.getBoundingClientRect(); sc.scrollLeft += q.left + wxp * z - cx; sc.scrollTop += q.top + wy * z - cy;
  const t = $('zoomtag'); t.textContent = Math.round(z / fitZ() * 100) + ' %'; t.classList.add('on'); clearTimeout(zt); zt = setTimeout(() => { t.classList.remove('on'); rerender(1); }, 120); sharp();
}
const fitZ = () => Math.min((stageR.width - (stageR.width > 700 ? 56 : 12)) / E.W, 1.6);
function fitWidth() { const y = sc.scrollTop / E.z; E.z = fitZ(); applyZ(); sc.scrollTop = y * E.z; rerender(); }
function goPage(i, quiet) { const P = E.pages[clamp(i, 0, E.pages.length - 1)]; if (!P) return; if (!quiet) navMark(); if (P.hid) { E.one = P.i; clearSel(); blurText(); layout(true); } sc.scrollTop = P.y * E.z + (E.d.kind === 'doc' ? 60 : 8); update(); }
function pageNow() { if (E.vm === '1') return E.pages[E.one] || E.pages[0]; const y = (sc.scrollTop + stageR.height * .35) / E.z; let r = E.pages[0]; for (const p of E.pages) if (p.y <= y && (E.vm !== '2' || p.y > r.y || p === E.lp)) r = p; return r; }

// ---- pages visibles ----
let upq = 0, idle; sc.addEventListener('scroll', () => { if (!upq) upq = requestAnimationFrame(() => { upq = 0; update(); sharp(); }); clearTimeout(idle); idle = setTimeout(() => { rerender(); if (!$('mpan').hidden) guides(); }, 140); }, { passive: true });
const topOff = () => parseFloat($('hold').style.marginTop) || 0;
const view = () => [(sc.scrollLeft - Math.max(0, (sc.clientWidth - E.W * E.z) / 2)) / E.z, (sc.scrollTop - topOff()) / E.z, sc.clientWidth / E.z, sc.clientHeight / E.z];
function update() {
  if (!E.d) return; const v = view(), m = v[3] * .7;
  for (const P of E.pages) { const s = P.y < v[1] + v[3] + m && P.y + P.h > v[1] - m; if (s && !P.on) mount(P); else if (!s && P.on && !(E.sel?.P === P) && !P.ov.contains(document.activeElement)) unmount(P); }
  const p = pageNow(); if (p && E.cur !== p.i + '/' + E.pages.length) { E.cur = p.i + '/' + E.pages.length; $('pgno').textContent = `${p.i + 1} sur ${E.pages.length}`; document.querySelectorAll('.th').forEach(t => t.classList.toggle('on', t.dataset.i == p.i)); }
  placeSel();
}
function load(P) {
  return P.ld ||= getPage(E.k, P.id).then(r => { P.s = (r?.s || []).map(unpack); P.o = r?.o || []; P.tx = r?.tx; P.oc = r?.oc; P.ocn = r?.ocn; P.ok = true; }).catch(e => { P.ld = null; throw e; });
}
async function mount(P) {
  P.on = true; placePg(P); if (P.m.img && !P.el.querySelector('img')) { const u = await assetURL(P.m.img, E.d); if (P.on) P.el.prepend(h('img', { src: u, alt: '' })); }
  const k = E.k; await load(P); if (P.on && E.k === k) { paintPage(P); drawObjs(P); auBadge(P); }
}
function unmount(P) { P.on = false; P.el.style.display = 'none'; for (const c of ['ink', 'hlc', 'pap']) if (P[c]) { P[c].width = P[c].height = 0; P[c].remove(); P[c] = null; } P.win = P.pw = null; P.q('.ob,.tp,.cmk,.cxs,.aub,.aus').forEach(x => x.remove()); P.el.querySelector('img')?.remove(); }
// Fenêtre dessinée d'une page, calée sur les pixels de l'écran : un point du canevas = un point de l'écran, donc rien n'est flou.
function wantWin(P, live) {
  const D = dpr(); let R = E.z * D, x0 = 0, y0 = 0, x1 = P.w, y1 = P.h;
  if (P.w * P.h * R * R > (live ? 5e6 : 7e6)) {
    const v = view(), a = v[2] * v[3] * R * R; if (a > 16e6) R *= Math.sqrt(16e6 / a);
    const m = live ? .06 : clamp((Math.sqrt(12e6 / a) - 1) / 2, 0, .3), mx = v[2] * m, my = v[3] * m;
    x0 = clamp(v[0] - P.x - mx, 0, P.w); y0 = clamp(v[1] - P.y - my, 0, P.h); x1 = clamp(v[0] - P.x + v[2] + mx, 0, P.w); y1 = clamp(v[1] - P.y + v[3] + my, 0, P.h);
  }
  const fl = (v, o) => Math.floor((v + o) * R + .01) / R - o, ce = (v, o) => Math.ceil((v + o) * R - .01) / R - o;
  return { b: [fl(x0, P.x), fl(y0, P.y), ce(x1, P.x), ce(y1, P.y)], R };
}
function covers(P, w = P.win) { if (!w) return false; const R = wantWin(P); if (Math.abs(R.R / w.R - 1) > 1e-5) return false; return seen(P, w); }
function seen(P, w) { const v = view(), c = [clamp(v[0] - P.x, 0, P.w), clamp(v[1] - P.y, 0, P.h), clamp(v[0] - P.x + v[2], 0, P.w), clamp(v[1] - P.y + v[3], 0, P.h)]; return c[2] <= c[0] || c[3] <= c[1] || c[0] >= w.b[0] - .5 && c[1] >= w.b[1] - .5 && c[2] <= w.b[2] + .5 && c[3] <= w.b[3] + .5; }
function rerender(f) { if (!E.d || E.act || E.pinch && !f) return; for (const P of E.pages) if (P.on && P.ok) { if (!covers(P)) paintPage(P); else if (!covers(P, P.pw)) paintPap(P); } placeSel(); }
// Pendant le zoom et le défilement : on redessine au fil du geste, tant que cela reste assez rapide pour ne pas le freiner.
let shT = 0; function sharp() {
  if (!E.d || E.act || performance.now() < shT) return; const t = performance.now(), R = E.z * dpr(), v = view(); let n = 0;
  for (const P of E.pages) {
    if (!P.on || !P.ok || P.hid || P.y > v[1] + v[3] || P.y + P.h < v[1] || P.x > v[0] + v[2] || P.x + P.w < v[0]) continue;
    const old = w => !w || !seen(P, w) || R / w.R > 1.1 || R / w.R < .75;
    if (old(P.pw) && !P.m.img) { paintPap(P, 1); n = 1; } if (old(P.win) && (P.ms || 0) < 14) { paintInk(P, 1); n = 1; }
  }
  if (n) shT = performance.now() + Math.max(50, (performance.now() - t) * 3);
}
const sizeCv = (c, w) => { c.w = w; c.width = Math.max(1, Math.round((w.b[2] - w.b[0]) * w.R)); c.height = Math.max(1, Math.round((w.b[3] - w.b[1]) * w.R)); };
// Papier : dessiné à la définition de l'écran par-dessus le fond, qui ne sert plus que de secours pendant un geste rapide.
function paintPap(P, live) {
  const w = P.pw = wantWin(P, live), [pt, bg] = ppaper(P.m), p = pap(pt); if (P.m.img) return void pdfSharp(P, w);
  if (p.k === 'blanc' && !p.g) { if (P.pap) { P.pap.width = 0; P.pap.remove(); P.pap = null; } return; }
  if (!P.pap) P.el.after(P.pap = h('canvas', { class: 'pap' })); sizeCv(P.pap, w); placeCv(P, 'pap');
  const x = P.pap.getContext('2d', { alpha: false }); x.setTransform(w.R, 0, 0, w.R, -w.b[0] * w.R, -w.b[1] * w.R); drawPaper(x, pt, P.w, P.h, bg);
}
// PDF importé : au-delà de la définition de son image, la partie visible est redessinée depuis le fichier d'origine.
const PDFS = new Map(); function pdfOf(k, d) {
  if (!PDFS.has(k)) { const p = (async () => { await lib('pdf.min.js'); pdfjsLib.GlobalWorkerOptions.workerSrc = 'lib/pdf.worker.min.js'; const i = await assetURL(k, d); return i ? pdfjsLib.getDocument({ data: await (await fetch(i)).arrayBuffer(), isEvalSupported: false }).promise : null; })().catch(() => null); PDFS.set(k, p); if (PDFS.size > 3) { const [o, q] = PDFS.entries().next().value; PDFS.delete(o); q.then(x => x?.destroy()); } }
  return PDFS.get(k);
}
async function pdfSharp(P, w) {
  P.pt?.cancel(); P.pt = null; const drop = () => { if (P.pap) { P.pap.width = 0; P.pap.remove(); P.pap = null; } }; if (!P.m.pf || w.R <= 2.25 || w.b[2] - w.b[0] < 1 || w.b[3] - w.b[1] < 1) return drop();
  const d = await pdfOf(P.m.pf, E.d); if (!d || P.pw !== w || !P.on) return; const c = h('canvas', { class: 'pap' });
  try { const g = await d.getPage(P.m.pn + 1); if (P.pw !== w || !P.on) return; const v0 = g.getViewport({ scale: 1 }); sizeCv(c, w); const x = c.getContext('2d', { alpha: false }); P.pt = g.render({ canvasContext: x, viewport: g.getViewport({ scale: P.w / v0.width * w.R, offsetX: -w.b[0] * w.R, offsetY: -w.b[1] * w.R }), background: '#fff' }); await P.pt.promise; } catch { c.width = 0; return; }
  if (P.pw !== w || !P.on) { c.width = 0; return; } P.pt = null; drop(); P.pap = c; placeCv(P, 'pap'); P.el.after(c);
}
function cv(P, k) {
  if (P[k]) return P[k].getContext('2d'); const c = h('canvas', { class: k + (dkOf(P) ? ' dk' : '') }); P[k] = c; const w = P.win;
  sizeCv(c, w);
  placeCv(P, k); over.append(c);
  const x = c.getContext('2d'); x.dk = dkOf(P); x.setTransform(w.R, 0, 0, w.R, -w.b[0] * w.R, -w.b[1] * w.R); return x;
}
function paintPage(P) { paintInk(P); if (!covers(P, P.pw)) paintPap(P); }
function paintInk(P, live) { const t0 = performance.now(); placePg(P); for (const k of ['ink', 'hlc']) if (P[k]) { P[k].width = 0; P[k].remove(); P[k] = null; } P.win = wantWin(P, live); cv(P, 'ink'); for (const s of P.s) if (!P.hide?.has(s)) drawStroke(cv(P, isHL(s) ? 'hlc' : 'ink'), s); P.ms = performance.now() - t0; }
function repaint(P, bb) {
  if (!P.on || !P.win || !bb) return; const b = [bb[0] - 2, bb[1] - 2, bb[2] + 2, bb[3] + 2];
  for (const k of ['hlc', 'ink']) { if (k === 'hlc' && !P.hlc && !P.s.some(isHL)) continue; const x = cv(P, k); x.save(); x.beginPath(); x.rect(b[0], b[1], b[2] - b[0], b[3] - b[1]); x.clip(); x.clearRect(b[0], b[1], b[2] - b[0], b[3] - b[1]); for (const s of P.s) if ((k === 'hlc') === isHL(s) && hitBB(s.bb, b) && !P.hide?.has(s)) drawStroke(x, s); x.restore(); }
}

// ---- objets : images, blocs de texte, ruban cache ----
function drawObjs(P) {
  const act = document.activeElement?.closest?.('.ob'), keep = act && act.parentNode === P.ov ? act.dataset.id : null;
  P.q('.ob,.tp,.cmk').forEach(x => { if (x.dataset.id !== keep || !P.o.some(o => o.id === keep)) x.remove(); });
  for (const o of P.o) { if (o.id === keep || o.k === 'cx') continue; const e = mkObj(P, o); o.k === 'tape' || o.k === 'cm' ? P.tv.append(e) : P.ov.append(e); } cxDraw(P);
}
const place = (e, o) => o.fp ? 0 : Object.assign(e.style, { left: o.x + 'px', top: o.y + 'px', width: o.w + 'px', height: o.k === 'img' ? o.h + 'px' : '', transform: o.r ? `rotate(${o.r}deg)` : '' });
function mkObj(P, o) {
  if (o.k === 'tape') { const l = Math.hypot(o.x2 - o.x1, o.y2 - o.y1), a = Math.atan2(o.y2 - o.y1, o.x2 - o.x1); return h('div', { class: 'tp' + (o.on ? ' off' : ''), 'data-id': o.id, style: `left:${o.x1}px;top:${o.y1 - o.w / 2}px;width:${l}px;height:${o.w}px;background-color:${o.c};transform:rotate(${a}rad)` }); }
  if (o.k === 'img') { const i = h('img', { alt: 'Image' }), e = h('div', { class: 'ob im', 'data-id': o.id }, i); assetURL(o.a, E.d).then(u => i.src = u); place(e, o); return e; }
  if (o.k === 'cm') return cmEl(P, o);
  const fp = o.fp, dk = !o.bg && dkOf(P), rt = h('div', { class: 'rt' + (fp ? ' fp' : '') + (dk ? ' dk' : ''), contenteditable: o.lk ? 'false' : 'true', spellcheck: 'true', lang: 'fr', style: txtCss(o, dk) }); rt.append(...sanitize(o.html || '').childNodes); if (!rt.firstChild) rt.append(h('p', {}, h('br'))); const hy = hydrate(rt, E.d), hydrateDone = () => rt.querySelector('img') ? hy : new Promise(() => { });
  const e = h('div', { class: 'ob tb' + obCls(o), 'data-id': o.id }, rt, fp || o.lk ? null : [ o.nd ? h('div', { class: 'h', 'data-h': 'add', style: 'left:calc(100% + 30px*var(--iz,1));top:50%' }, h('i', { style: 'background:#248a3d' }, ic('plus'))) : null,
    h('div', { class: 'h', 'data-h': 'move', style: 'left:50%;top:-20px' }, h('i', {}, ic('grip'))), h('div', { class: 'h', 'data-h': 'w', style: 'left:100%;top:50%' }, h('i')), h('div', { class: 'h', 'data-h': 'del', style: 'left:0;top:-20px' }, h('i', { style: 'background:#d70015' }, ic('close')))]);
  place(e, o); if (fp) { fpDress(P, o, rt); hydrateDone(rt).then(() => rt.isConnected && fpInput(P, rt, {})); fpKeys(P, rt); } wire(rt, E.d);
  rt.addEventListener('focus', () => { document.querySelectorAll('.ob.act').forEach(x => x !== e && x.classList.remove('act')); e.classList.add('act'); });
  rt.addEventListener('blur', () => setTimeout(() => { if (e.contains(document.activeElement) || curPop || !e.isConnected) return; e.classList.remove('act'); flushText(); if (!rt.textContent.trim() && !rt.querySelector('img,table') && !o.bg && !(fp && (!$('mpan').hidden || fpOf(E.pages[P.i + 1])?.ct))) { const q = objOf(P, o.id); if (q) edit(P, P.s, P.o.filter(x => x.id !== o.id)); } }, 150));
  rt.addEventListener('input', ev => { textDirty(o.id, rt, P); if (fp) fpInput(P, rt, ev); });
  e.addEventListener('pointerdown', ev => {
    const g = ev.target.closest('.h'); if (!g) return; ev.preventDefault(); ev.stopPropagation(); flushText(); const q = objOf(P, o.id); if (g.dataset.h === 'add') return void mindAdd(P, q); if (g.dataset.h === 'del') { rt.blur(); return edit(P, P.s, P.o.filter(x => x.id !== o.id)); }
    g.setPointerCapture(ev.pointerId); const x0 = ev.clientX, y0 = ev.clientY; let n = { ...q };
    const mv = m => { const dx = (m.clientX - x0) / E.z, dy = (m.clientY - y0) / E.z; n = g.dataset.h === 'w' ? { ...q, w: Math.max(60, q.w + dx) } : { ...q, x: clamp(q.x + dx, 20 - q.w, P.w - 20), y: clamp(q.y + dy, 0, P.h - 20) }; place(e, n); cxDraw(P); };
    const up = () => { g.removeEventListener('pointermove', mv); edit(P, P.s, P.o.map(x => x.id === o.id ? n : x)); }; g.addEventListener('pointermove', mv); g.addEventListener('pointerup', up, { once: true }); g.addEventListener('pointercancel', up, { once: true });
  });
  return e;
}
const objOf = (P, id) => P.o.find(o => o.id === id);
function newText(P, x, y, o = {}) { const n = { id: uid(), k: 'text', x: clamp(x, 8, P.w - 80), y, w: Math.min(320, P.w - x - 16 > 90 ? P.w - x - 16 : 300), html: '', ...o }; edit(P, P.s, [...P.o, n]); focusObj(P, n.id); return n; }
function focusObj(P, id) { const rt = P.ov.querySelector(`.ob[data-id="${id}"] .rt`); if (!rt) return; rt.focus({ preventScroll: true }); const r = document.createRange(); r.selectNodeContents(rt.lastElementChild || rt); r.collapse(false); const s = getSelection(); s.removeAllRanges(); s.addRange(r); svR = r.cloneRange(); }
function blurText() { if (edOf(document.activeElement)) document.activeElement.blur(); document.querySelectorAll('.ob.act').forEach(x => x.classList.remove('act')); }

// ---- texte : historique et enregistrement ----
let txP = null, txT;
function textDirty(id, el, P) {
  if (AU.r) auLog(P || pageNow());
  if (txP && txP.id !== id) flushText();
  if (!txP) txP = { id, el, P, was: id === 'body' ? E.tx0 : objOf(P, id)?.html || '' };
  clearTimeout(txT); txT = setTimeout(flushText, 450);
}
function flushText() {
  clearTimeout(txT); const t = txP; txP = null; if (!t || !E.d) return; const now = cleanHTML(t.el); if (now === t.was) return;
  if (t.id === 'body') { hist({ body: 1, a: t.was, b: now }); E.tx0 = now; saveBody(now); }
  else { const o = objOf(t.P, t.id); if (!o) return; const n = { ...o, html: now }, a = t.P.o; t.P.o = a.map(x => x.id === t.id ? n : x); hist({ P: t.P.id, s0: t.P.s, o0: a, s1: t.P.s, o1: t.P.o }); savePage(t.P); }
}
function saveBody(html) { const d = E.d; d.chg = 1; if (!d.lock) d.ex = $('ed').textContent.slice(0, 20000); d.m = Date.now(); putPage(E.k, 'body', { html }); }
function setBody(html) { const ed = $('ed'); ed.replaceChildren(...sanitize(html).childNodes); hydrate(ed, E.d).then(repaginate); E.tx0 = html; saveBody(html); paginate(); svR = null; }

// ---- historique ----
function hist(x) { E.un.push(x); if (E.un.length > 200) E.un.shift(); E.re = []; undoState(); }
function undoState() { const a = $('bun'), b = $('bre'); if (a) { a.disabled = !E.un.length; b.disabled = !E.re.length; } }
function edit(P, s, o, bb) { if (o !== P.o) o = cxPrune(o); hist({ P: P.id, s0: P.s, o0: P.o, s1: s, o1: o }); setPage(P, s, o, bb); }
function setPage(P, s, o, bb) {
  if (s !== P.s) { if (bb === undefined) { const A = new Set(P.s), B = new Set(s); for (const x of P.s) if (!B.has(x)) bb = uni(bb, x.bb); for (const x of s) if (!A.has(x)) bb = uni(bb, x.bb); } if (AU.r && bb && s.length > P.s.length) auLog(P, bb); P.s = s; repaint(P, bb); }
  if (o !== P.o) { P.o = o; if (P.on) drawObjs(P); } savePage(P);
}
async function step(from, to, k) {
  if (E.act) return; flushText(); const x = from.pop(); if (!x) return; to.push(x); clearSel();
  if (x.body) setBody(k ? x.b : x.a); else if (x.fl) await fpUndo(k ? x.b : x.a);
  else if (x.pages) { E.d.pages = (k ? x.b : x.a).slice(); layout(); touchDoc(); }
  else { const P = E.pages.find(p => p.id === x.P); if (P) { await load(P); const v = view(); if (P.y > v[1] + v[3] || P.y + P.h < v[1]) goPage(P.i, 1); document.activeElement?.closest?.('.ob')?.querySelector('.rt').blur(); P.q('.ob,.cmk').forEach(e => e.remove()); setPage(P, k ? x.s1 : x.s0, k ? x.o1 : x.o0); if (P.on) drawObjs(P); } }
  undoState();
}
const undo = () => step(E.un, E.re, 0), redo = () => step(E.re, E.un, 1);
function savePage(P, now) {
  if (!P.ok) return; const k = E.k; const go = async () => { if (E.act && !now) { P.svt = setTimeout(go, 500); return; } P.svt = 0; const d = DB.docs.get(k); if (!d || d.del) return; const n = P.s.length || P.o.length ? 1 : 0; if (d.kind === 'doc' && !!P.m.n !== !!n) { P.m.n = n; if (E.k === k) repaginate(); } d.chg = 1; await putPage(k, P.id, { s: P.s.map(pack), o: P.o, tx: P.tx, oc: P.oc, ocn: P.ocn }); };
  if (now) { if (P.svt) { clearTimeout(P.svt); return go(); } return; }
  clearTimeout(P.svt); P.svt = setTimeout(go, 350); thumbDirty(P);
}
const touchDoc = () => { E.d.chg = 1; putMeta(E.k, E.d); };
for (const ev of ['pagehide', 'visibilitychange']) addEventListener(ev, () => { if (E.d && (ev === 'pagehide' || document.hidden)) { flushText(); E.pages.forEach(p => savePage(p, true)); flush(); } });

// ---- stylet ----
const drawing = () => E.tool !== 'text' && E.tool !== 'read';
function hitPage(e) { const r = world.getBoundingClientRect(), x = (e.clientX - r.left) / E.z, y = (e.clientY - r.top) / E.z; const P = E.pages.find(p => !p.hid && y >= p.y - E.gap / 2 && y < p.y + p.h + E.gap / 2 && x >= p.x && x <= p.x + p.w); if (P) E.lp = P; return P || null; }
sc.addEventListener('pointerdown', e => {
  if (!E.d || e.target.closest('#sel,.h,.aub')) return; if (e.pointerType === 'pen') E.lastPen = performance.now();
  if (!drawing()) return; const ok = e.pointerType === 'pen' || (e.pointerType === 'mouse' && e.button === 0) || (e.pointerType === 'touch' && S.finger && !E.pinch && performance.now() - E.lastPen > 500);
  if (!ok || E.act) return; const P = hitPage(e); if (!P || !P.ok || !P.win) return; e.preventDefault(); if (curPop) closePop(); clearSel(); wx.dk = tl.dk = dkOf(P); if (E.tool === 'hl') wet.style.mixBlendMode = tail.style.mixBlendMode = wx.dk ? '' : 'multiply';
  try { sc.setPointerCapture(e.pointerId); } catch { }
  const r = world.getBoundingClientRect(), z = E.z, D = dpr(), ox = r.left + P.x * z, oy = r.top + P.y * z, sx = ox - stageR.left, sy = oy - stageR.top;
  for (const c of [wx, tl]) { c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, wet.width, wet.height); c.save(); c.setTransform(D * z, 0, 0, D * z, sx * D, sy * D); c.beginPath(); c.rect(0, 0, P.w, P.h); c.clip(); }
  const t = e.buttons & 32 ? 'eraser' : E.tool;
  E.act = { id: e.pointerId, P, z, ox, oy, t, type: e.pointerType, p: [], n: 0, x0: 0, y0: 0, dirt: null }; T[t].down(E.act, e);
});
sc.addEventListener('pointermove', e => {
  const a = E.act; if (!a) { if (e.pointerType === 'pen' && !e.buttons && drawing()) hover(e); return; } if (e.pointerId !== a.id) return;
  if (a.type === 'pen') E.lastPen = performance.now();
  const c = e.getCoalescedEvents?.(); T[a.t].move(a, c && c.length ? c : [e], e);
});
function endAct(e, cancel) { const a = E.act; if (!a || e.pointerId !== a.id) return; if (a.type === 'pen') E.lastPen = performance.now(); clearTimeout(a.hold); try { T[a.t].up(a, e, cancel); } finally { E.act = null; wx.restore(); tl.restore(); if (a.t !== 'laser') wipe(); } if (dirty.size) kick(); }
sc.addEventListener('pointerup', e => endAct(e)); sc.addEventListener('pointercancel', e => endAct(e, true));
function wipe() { for (const c of [wx, tl]) { c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, wet.width, wet.height); } }
const loc = (a, e) => [(e.clientX - a.ox) / a.z, (e.clientY - a.oy) / a.z];
function wipeTail(a, bb) { if (a.dirt) { const d = a.dirt; tl.clearRect(d[0], d[1], d[2] - d[0], d[3] - d[1]); } a.dirt = bb; }
let hvT; function hover(e) {   // aperçu de la pointe au survol
  const b = brushNow(); if (!b) return; tl.setTransform(1, 0, 0, 1, 0, 0); tl.clearRect(0, 0, tail.width, tail.height); const D = dpr(), r = Math.max(1.5, b.w / 2 * E.z) * D; tl.beginPath(); tl.arc((e.clientX - stageR.left) * D, (e.clientY - stageR.top) * D, r, 0, 7); if (E.tool === 'eraser') { tl.strokeStyle = '#888'; tl.lineWidth = 1.5 * D; tl.stroke(); } else { const P = hitPage(e); tl.globalAlpha = .6; tl.fillStyle = P ? inkC(b.c, dkOf(P)) : b.c; tl.fill(); tl.globalAlpha = 1; } clearTimeout(hvT); hvT = setTimeout(() => { if (!E.act) wipe(); }, 160);
}
const ERW = new Proxy([10, 22, 44], { get: (t, i) => i in t && isFinite(i) ? S.er.ws?.[i] || t[i] : Reflect.get(t, i) });
function brushNow() { const t = E.tool, q = S.pen, l = S.hl; return t === 'pen' ? { t: q.t, c: q.cols[q.c], w: q.ws[q.w], al: q.al || 1 } : t === 'hl' ? l.t === 'u' ? { t: 'k', c: l.cols[l.c], w: 3.5, al: 1 } : { t: l.t || 'h', c: l.cols[l.c], w: l.ws[l.w], al: l.al || 1 } : t === 'eraser' ? { w: ERW[S.er.w] / E.z } : t === 'shape' ? { t: 's', c: S.shape.cols[S.shape.c], w: S.shape.ws[S.shape.w] } : null; }

function addPt(a, e) {
  let [x, y] = loc(a, e); const s = a.s, p = a.p, n = p.length; if (a.rul) [x, y] = a.rul(x, y); a.raw = [x, y];
  const pr = a.pr = e.pointerType === 'pen' ? e.pressure || a.pr || .3 : e.pressure > 0 && e.pointerType !== 'mouse' && e.pressure < 1 ? e.pressure : .5; let f = 1; const g = S.press;
  if (n) { const k = 1 - S.stab * .75; x = p[n - 3] + (x - p[n - 3]) * k; y = p[n - 2] + (y - p[n - 2]) * k; const d = Math.hypot(x - p[n - 3], y - p[n - 2]); if (d < .45 / a.z) return false; a.dir = Math.atan2(y - p[n - 2], x - p[n - 3]); }
  if (s.t === 'f') f = 1 - g * .75 + pr * g * 1.5; if (s.t === 'r') f = .3 + Math.pow(pr, 1.4) * 4.2 * (.4 + g); if (s.t === 'p') { let al = e.altitudeAngle; if (al == null) al = Math.PI / 2 - Math.hypot(e.tiltX || 0, e.tiltY || 0) * Math.PI / 180; f = (.7 + pr * .7) * (al < .8 ? 1 + (.8 - al) * 9 : 1); } if (s.t === 'c') f = .35 + 1.7 * Math.abs(Math.sin((a.dir ?? .8) + Math.PI / 4)) * (1 - g * .4 + pr * g * .8);
  if (n) f = p[n - 1] + (f - p[n - 1]) * .35; else if (s.t === 'f' || s.t === 'r') f *= .75;
  p.push(x, y, f); return true;
}
const T = {};
T.pen = T.hl = {
  down(a, e) { const b = brushNow(); if (wx.dk && dkOf(a.P, 1) !== wx.dk && a.t === 'pen' && lum(b.c) > .8) b.c = '#111111'; a.al = b.al; a.s = { t: b.t, c: b.c.slice(0, 7), w: b.w, p: a.p }; a.rul = rulerSnap(a, e); setup(wx, a.s); setup(tl, a.s); addPt(a, e); drawEnd(tl, a.s); a.dirt = [a.p[0] - 60, a.p[1] - 60, a.p[0] + 60, a.p[1] + 60]; a.hp = [e.clientX, e.clientY]; this.arm(a); },
  arm(a) { clearTimeout(a.hold); if (S.hold && !a.snap) a.hold = setTimeout(() => { if (E.act !== a || a.snap) return; const r = recognise(a.p); if (!r) return; a.snap = r; a.sp = a.p.slice(0, 2); wx.clearRect(0, 0, a.P.w, a.P.h); this.snapDraw(a); }, 480); },
  snapDraw(a) { a.dirt = null; tl.clearRect(0, 0, a.P.w, a.P.h); a.fin = box({ t: isHL(a.s) ? a.s.t : a.snap.k === 'ellipse' ? 'o' : 's', c: a.s.c, w: a.s.w, p: a.snap.pts }); drawStroke(tl, a.fin); },
  move(a, evs, e) {
    if (Math.hypot(e.clientX - a.hp[0], e.clientY - a.hp[1]) > 4) { a.hp = [e.clientX, e.clientY]; this.arm(a); }
    if (a.snap) { if (a.snap.k === 'line') { const [x, y] = loc(a, e); a.snap.pts = shapePts('line', ...a.sp, x, y); this.snapDraw(a); } return; }
    if (a.t === 'hl' && (S.hl.straight || S.hl.t === 'u')) { const [x, y] = loc(a, e); a.p.length = 3; const dy = Math.abs(y - a.p[1]) < 14 ? a.p[1] : y; a.p.push(x, dy, 1); wipeTail(a, null); tl.clearRect(0, 0, a.P.w, a.P.h); drawStroke(tl, a.s); return; }
    for (const q of evs) addPt(a, q);
    const n = a.p.length / 3; if (n - 1 > Math.max(1, a.n)) { drawPieces(wx, a.s, Math.max(1, a.n), n - 1); a.n = n - 1; }
    // pointe : du dernier point lissé à la position réelle, puis à la position prévue
    const ex = [a.raw]; if (S.predict && !a.rul) for (const q of (e.getPredictedEvents?.() || []).slice(0, 2)) ex.push(loc(a, q));
    const l = a.p.length - 3, m = a.s.w * Math.max(1, a.p[l + 2]) + 3; let bb = [a.p[l], a.p[l + 1], a.p[l], a.p[l + 1]]; if (l) bb = uni(bb, [a.p[l - 3], a.p[l - 2], a.p[l - 3], a.p[l - 2]]); for (const q of ex) bb = uni(bb, [q[0], q[1], q[0], q[1]]);
    wipeTail(a, [bb[0] - m, bb[1] - m, bb[2] + m, bb[3] + m]); drawEnd(tl, a.s, ex);
  },
  up(a, e, cancel) {
    if (cancel && a.p.length < 9) return; if (!a.snap && !(a.t === 'hl' && (S.hl.straight || S.hl.t === 'u')) && a.p.length > 3 && a.raw) { const l = a.p.length; if (Math.hypot(a.raw[0] - a.p[l - 3], a.raw[1] - a.p[l - 2]) > .3) a.p.push(a.raw[0], a.raw[1], a.p[l - 1]); }
    const s = a.fin || box({ ...a.s, p: Float32Array.from(a.p) }), P = a.P; if (!s.p.length) return; s.c = withAl(s.c, a.al);
    if (S.scribErase && a.t === 'pen' && !a.snap) { const hit = scribble(P, s); if (hit) { edit(P, P.s.filter(x => !hit.has(x)), P.o); return; } }
    const o = P.o, was = P.s; P.s = [...was, s]; drawStroke(cv(P, isHL(s) ? 'hlc' : 'ink'), s); hist({ P: P.id, s0: was, o0: o, s1: P.s, o1: o }); if (AU.r) auLog(P, s.bb); savePage(P);
  }
};
function scribble(P, s) { const p = s.p; let tv = 0, last = 0, L = 0; const W = s.bb[2] - s.bb[0], H = s.bb[3] - s.bb[1], ax = W > H ? 0 : 1; for (let i = 6; i < p.length; i += 3) { const d = p[i + ax] - p[i + ax - 6]; L += Math.hypot(p[i] - p[i - 3], p[i + 1] - p[i - 2]); if (Math.abs(d) > .8) { const g = Math.sign(d); if (last && g !== last) tv++; last = g; } } if (tv < 5 || L < Math.max(W, H) * 4.5) return null; const r = new Set(P.s.filter(x => { if (x.lk || !hitBB(x.bb, s.bb)) return false; const ix = Math.min(x.bb[2], s.bb[2]) - Math.max(x.bb[0], s.bb[0]), iy = Math.min(x.bb[3], s.bb[3]) - Math.max(x.bb[1], s.bb[1]); return ix * iy > .45 * (x.bb[2] - x.bb[0]) * (x.bb[3] - x.bb[1]); })); return r.size ? r : null; }
T.eraser = {
  down(a, e) { a.s0 = a.P.s; a.o0 = a.P.o; a.r = ERW[S.er.w] / 2 / a.z; a.l = loc(a, e); this.move(a, [e], e); },
  move(a, evs, e) {
    const P = a.P, only = S.er.only; let bb = null, ob = P.o;
    for (const q of evs) {
      const [x, y] = loc(a, q), n = Math.max(1, Math.ceil(Math.hypot(x - a.l[0], y - a.l[1]) / a.r));
      for (let i = 1; i <= n; i++) { const X = a.l[0] + (x - a.l[0]) * i / n, Y = a.l[1] + (y - a.l[1]) * i / n; let ch = false; const out = []; for (const s of P.s) { if (s.lk || (only && !isHL(s)) || !near(s, X, Y, a.r)) { out.push(s); continue; } ch = true; bb = uni(bb, s.bb); if (S.er.mode === 'seg') out.push(...segCut(s, X, Y, P.s)); else if (S.er.mode === 'pixel') out.push(...cutStroke(s, X, Y, a.r + s.w / 3) || [s]); } if (ch) P.s = out; if (!only) ob = ob.filter(o => o.k !== 'tape' || segDist(X, Y, o.x1, o.y1, o.x2, o.y2) > o.w / 2); }
      a.l = [x, y];
    }
    if (bb) repaint(P, bb); if (ob.length !== P.o.length) { P.o = ob; drawObjs(P); }
    const [x, y] = a.l, m = a.r + 3; wipeTail(a, [x - m, y - m, x + m, y + m]); tl.beginPath(); tl.arc(x, y, a.r, 0, 7); tl.fillStyle = '#8882'; tl.strokeStyle = '#888'; tl.lineWidth = 1.2 / a.z; tl.fill(); tl.stroke();
  },
  up(a) { const P = a.P; if (P.s !== a.s0 || P.o !== a.o0) { hist({ P: P.id, s0: a.s0, o0: a.o0, s1: P.s, o1: P.o }); savePage(P); } if (S.er.auto && E.tool === 'eraser') setTimeout(() => setTool(E.prev || 'pen'), 0); }
};
T.shape = {
  down(a, e) { const q = S.shape; a.b = loc(a, e); if (q.k === 'conn') { a.from = objAt(a.P, ...a.b); return; } a.st = { t: 's', c: q.cols[q.c], w: q.ws[q.w], fl: q.fill && !/^(line|arrow|dbl)$/.test(q.k) ? withAl(q.fill, q.fa ?? 1) : undefined, ds: q.dash ? 1 : undefined }; if (q.k === 'auto') { a.s = { ...a.st, t: 'b', p: a.p }; setup(wx, a.s); setup(tl, a.s); addPt(a, e); } },
  move(a, evs, e) {
    if (S.shape.k === 'conn') return cxDrag(a, e); if (S.shape.k === 'auto') { for (const q of evs) addPt(a, q); const n = a.p.length / 3; if (n - 1 > Math.max(1, a.n)) { drawPieces(wx, a.s, Math.max(1, a.n), n - 1); a.n = n - 1; } return; }
    let [x, y] = loc(a, e); const [x0, y0] = a.b, k = S.shape.k; if (k === 'line' || k === 'arrow' || k === 'dbl') { if (Math.abs(y - y0) < 6) y = y0; if (Math.abs(x - x0) < 6) x = x0; } else if (Math.abs(Math.abs(x - x0) - Math.abs(y - y0)) < 9) y = y0 + Math.sign(y - y0) * Math.abs(x - x0);
    a.fin = box({ ...a.st, t: k === 'ellipse' ? 'o' : 's', p: shapePts(k, x0, y0, x, y) }); tl.clearRect(0, 0, a.P.w, a.P.h); drawStroke(tl, a.fin);
  },
  up(a, e, c) { if (c) return; if (S.shape.k === 'conn') return cxDrop(a, e); let s = a.fin; if (S.shape.k === 'auto') { if (a.p.length < 9) return; const r = recognise(a.p); s = r ? box({ ...a.st, t: r.k === 'ellipse' ? 'o' : 's', p: r.pts }) : box({ ...a.s, fl: undefined, p: Float32Array.from(a.p) }); } if (s && s.bb[2] - s.bb[0] + s.bb[3] - s.bb[1] > 8) edit(a.P, [...a.P.s, s], a.P.o); }
};
T.tape = {
  down(a, e) { a.b = loc(a, e); }, line(a, e) { let [x, y] = loc(a, e); if (Math.abs(y - a.b[1]) < 12) y = a.b[1]; return [x, y]; },
  move(a, ev, e) { const [x, y] = this.line(a, e); tl.clearRect(0, 0, a.P.w, a.P.h); tl.beginPath(); tl.moveTo(...a.b); tl.lineTo(x, y); tl.lineCap = 'butt'; tl.strokeStyle = S.tape.c; tl.lineWidth = S.tape.ws[S.tape.w]; tl.stroke(); a.mv = 1; },
  up(a, e, c) { if (c) return; const [x, y] = this.line(a, e); if (Math.hypot(x - a.b[0], y - a.b[1]) < 8) return void tapTape(a.P, ...a.b); edit(a.P, a.P.s, [...a.P.o, { id: uid(), k: 'tape', x1: a.b[0], y1: a.b[1], x2: x, y2: y, w: S.tape.ws[S.tape.w], c: S.tape.c }]); }
};
function tapTape(P, x, y) { const o = [...P.o].reverse().find(o => o.k === 'tape' && segDist(x, y, o.x1, o.y1, o.x2, o.y2) < o.w / 2 + 2); if (!o) return false; setPage(P, P.s, P.o.map(q => q === o ? { ...o, on: o.on ? 0 : 1 } : q)); return true; }
let lzT; T.laser = {
  down(a, e) { clearInterval(lzT); a.q = [loc(a, e)]; }, move(a, ev) { for (const q of ev) a.q.push(loc(a, q)); if (a.q.length > 60) a.q.splice(0, a.q.length - 60); this.draw(a, 1); },
  draw(a, al) { tl.clearRect(0, 0, a.P.w, a.P.h); tl.lineCap = tl.lineJoin = 'round'; for (const [w, c] of [[9, '#ff2d1e55'], [3.5, '#ff2d1e'], [1.4, '#fff']]) { tl.globalAlpha = al; tl.strokeStyle = c; tl.lineWidth = w; tl.beginPath(); a.q.forEach((p, i) => i ? tl.lineTo(...p) : tl.moveTo(...p)); tl.stroke(); } tl.globalAlpha = 1; },
  up() { lzT = setTimeout(wipe, 700); }
};
T.lasso = {
  down(a, e) { a.q = [loc(a, e)]; }, move(a, ev) { for (const q of ev) a.q.push(loc(a, q)); tl.clearRect(0, 0, a.P.w, a.P.h); tl.beginPath(); a.q.forEach((p, i) => i ? tl.lineTo(...p) : tl.moveTo(...p)); tl.closePath(); tl.setLineDash([6 / a.z, 5 / a.z]); tl.strokeStyle = '#0a84ff'; tl.lineWidth = 1.8 / a.z; tl.stroke(); tl.fillStyle = '#0a84ff14'; tl.fill(); tl.setLineDash([]); },
  up(a, e, c) {
    if (c) return; const P = a.P, q = a.q, [x, y] = q[0]; let w = 0; q.forEach(p => w = Math.max(w, Math.hypot(p[0] - x, p[1] - y)));
    if (w < 8 / a.z) { const o = [...P.o].reverse().find(o => o.k !== 'tape' && o.k !== 'cx' && !o.fp && x > o.x && x < o.x + o.w && y > o.y && y < o.y + oh(P, o)); if (o?.lk) return unlockMenu(P, null, o, e); if (o) return select(P, new Set(), new Set([o.id])); const s = [...P.s].reverse().find(s => near(s, x, y, 6 / a.z)); if (s?.lk) return unlockMenu(P, s, null, e); if (s) return select(P, new Set([s]), new Set()); const cx = cxNear(P, x, y, 9 / a.z); if (cx) return cxMenu(P, cx, e); if (clip) pasteMenu(P, x, y, e); return; }
    const s = new Set(P.s.filter(s => { if (s.lk) return false; let i = 0, n = 0; const p = s.p.length < 30 ? densify(s, 8) : s.p; for (let k = 0; k < p.length; k += 3) { n++; if (inPoly(p[k], p[k + 1], q)) i++; } return i / n > .55; }));
    const o = new Set(P.o.filter(o => !o.fp && !o.lk && o.k !== 'cx').filter(o => o.k === 'tape' ? inPoly((o.x1 + o.x2) / 2, (o.y1 + o.y2) / 2, q) : inPoly(o.x + o.w / 2, o.y + oh(P, o) / 2, q)).map(o => o.id)); if (s.size || o.size) select(P, s, o);
  }
};
const oh = (P, o) => o.k === 'img' || o.k === 'cm' ? o.h : P.ov.querySelector(`.ob[data-id="${o.id}"]`)?.offsetHeight || 40;

// ---- sélection ----
const obb = (P, o) => o.k === 'tape' ? [Math.min(o.x1, o.x2) - 4, Math.min(o.y1, o.y2) - o.w / 2, Math.max(o.x1, o.x2) + 4, Math.max(o.y1, o.y2) + o.w / 2] : [o.x, o.y, o.x + o.w, o.y + oh(P, o)];
function select(P, s, o) { clearSel(); let bb = null; s.forEach(x => bb = uni(bb, x.bb)); P.o.forEach(x => { if (o.has(x.id)) bb = uni(bb, obb(P, x)); }); if (!bb) return; E.sel = { P, s, o, bb }; drawSel(); }
function clearSel() { $('sel')?.remove(); $('selm')?.remove(); if (E.sel) { const P = E.sel.P; E.sel = null; if (P.hide) { P.hide = null; paintPage(P); } } }
function drawSel() {
  $('sel')?.remove(); $('selm')?.remove(); const { P, bb } = E.sel;
  const f = h('div', { id: 'sel', style: `left:${P.x + bb[0] - 6}px;top:${P.y + bb[1] - 6}px;width:${bb[2] - bb[0] + 12}px;height:${bb[3] - bb[1] + 12}px` }, h('div', { class: 'h', 'data-h': 'size', style: 'left:100%;top:100%' }, h('i')), h('div', { class: 'h', 'data-h': 'sx', style: 'left:100%;top:50%' }, h('i')), h('div', { class: 'h', 'data-h': 'sy', style: 'left:0;top:100%' }, h('i')), h('div', { class: 'h', 'data-h': 'rot', style: 'left:50%;top:calc(100% + 28px*var(--iz))' }, h('i', {}, ic('rotate'))));
  f.addEventListener('pointerdown', selDrag); wtop.append(f);
  $('stage').append(selBar()); placeSel();
}
function placeSel() { const m = $('selm'), f = $('sel'); if (!m || !f) return; const r = f.getBoundingClientRect(), w = m.offsetWidth; m.style.left = clamp(r.left - stageR.left + r.width / 2 - w / 2, 8, Math.max(8, stageR.width - w - 8)) + 'px'; let y = r.top - stageR.top - 62; if (y < 8) y = Math.min(r.bottom - stageR.top + 60, stageR.height - 60); m.style.top = Math.max(8, y) + 'px'; }
function selMap(fs, fo = o => o, P2) {
  const { P, s, o } = E.sel, ns = new Set(), S1 = P.s.map(x => { if (!s.has(x)) return x; const n = fs(x); ns.add(n); return n; }), O1 = P.o.map(x => o.has(x.id) ? fo(x) : x);
  P.hide = null; if (P2 && P2 !== P) { const dy = P.y - P2.y, dx = P.x - P2.x, f = (x, y) => [x + dx, y + dy]; const mo = x => x.k === 'tape' ? { ...x, x1: x.x1 + dx, x2: x.x2 + dx, y1: x.y1 + dy, y2: x.y2 + dy } : { ...x, x: x.x + dx, y: x.y + dy }; const mv = [...ns].map(x => xform(x, f)), ob = [...O1.filter(x => o.has(x.id)).map(mo), ...O1.filter(x => x.k === 'cx' && o.has(x.a) && o.has(x.b))]; const ids = new Set(o); E.sel = null; edit(P, S1.filter(x => !ns.has(x)), O1.filter(x => !ids.has(x.id))); paintPage(P); edit(P2, [...P2.s, ...mv], [...P2.o, ...ob]); select(P2, new Set(mv), ids); return; }
  edit(P, S1, O1, null); paintPage(P); const ids = new Set(o); E.sel = null; select(P, ns, ids);
}
function selDrag(e) {
  e.preventDefault(); e.stopPropagation(); const f = $('sel'), S0 = E.sel, { P, s, o, bb } = S0, k = e.target.closest('.h')?.dataset.h || 'move'; f.setPointerCapture(e.pointerId); $('selm').style.visibility = 'hidden';
  // l'encre choisie est dessinée une fois, puis seul le cadre bouge
  if (s.size) { const R = Math.min(E.z * dpr(), Math.sqrt(9e6 / ((bb[2] - bb[0]) * (bb[3] - bb[1]) + 1))), c = h('canvas', { width: Math.ceil((bb[2] - bb[0]) * R), height: Math.ceil((bb[3] - bb[1]) * R), style: `left:${6}px;top:${6}px;width:${bb[2] - bb[0]}px;height:${bb[3] - bb[1]}px` }), x = c.getContext('2d'); x.dk = dkOf(P); x.setTransform(R, 0, 0, R, -bb[0] * R, -bb[1] * R); for (const q of s) { x.globalAlpha = isHL(q) ? .5 : 1; drawStroke(x, q); } f.prepend(c); P.hide = s; paintPage(P); }
  const els = P.o.filter(x => o.has(x.id)).map(x => [x, P.q(`[data-id="${x.id}"]`)[0]]), x0 = e.clientX, y0 = e.clientY, w = bb[2] - bb[0], hh = bb[3] - bb[1], cx = (bb[0] + bb[2]) / 2, cy = (bb[1] + bb[3]) / 2; let dx = 0, dy = 0, q = 1, qx = 1, qy = 1, an = 0, moved = false;
  const wr = world.getBoundingClientRect(), a0 = Math.atan2(y0 - wr.top - (P.y + cy) * E.z, x0 - wr.left - (P.x + cx) * E.z);
  const fp = (x, y) => k === 'move' ? [x + dx, y + dy] : k[0] === 's' ? [bb[0] + (x - bb[0]) * qx, bb[1] + (y - bb[1]) * qy] : [cx + (x - cx) * Math.cos(an) - (y - cy) * Math.sin(an), cy + (x - cx) * Math.sin(an) + (y - cy) * Math.cos(an)];
  const fo = x => { if (x.k === 'tape') { const [x1, y1] = fp(x.x1, x.y1), [x2, y2] = fp(x.x2, x.y2); return { ...x, x1, y1, x2, y2, w: x.w * q }; } if (x.k === 'cm') { const [a, b] = fp(x.x + 15, x.y + 15); return { ...x, x: a - 15, y: b - 15 }; } const H = oh(P, x), [a, b] = fp(x.x + x.w / 2, x.y + H / 2), n = { ...x, w: x.w * qx, r: ((x.r || 0) + an * 180 / Math.PI) % 360 }; if (x.k === 'img') n.h = x.h * qy; const nh = x.k === 'img' ? n.h : H; n.x = a - n.w / 2; n.y = k[0] === 's' && x.k !== 'img' ? bb[1] + (x.y - bb[1]) * qy : b - nh / 2; return n; };
  const mv = m => {
    dx = (m.clientX - x0) / E.z; dy = (m.clientY - y0) / E.z; if (Math.abs(dx) + Math.abs(dy) > 1) moved = true; if (k[0] === 's') { if (k === 'size') q = qx = qy = clamp(Math.max((w + dx) / w, (hh + dy) / hh), .1, 12); else if (k === 'sx') qx = clamp((w + dx) / w, .1, 12); else qy = clamp((hh + dy) / hh, .1, 12); f.style.transformOrigin = '6px 6px'; f.style.transform = `scale(${qx},${qy})`; } else if (k === 'rot') { an = Math.atan2(m.clientY - wr.top - (P.y + cy) * E.z, m.clientX - wr.left - (P.x + cx) * E.z) - a0; const st = Math.round(an / (Math.PI / 4)) * Math.PI / 4; if (Math.abs(an - st) < .05) an = st; f.style.transform = `rotate(${an}rad)`; } else f.style.transform = `translate(${dx}px,${dy}px)`;
    for (const [x, el] of els) if (el) { const n = fo(x); if (x.k === 'tape') el.style.transform = k === 'move' ? `translate(${dx}px,${dy}px) rotate(${Math.atan2(x.y2 - x.y1, x.x2 - x.x1)}rad)` : el.style.transform; else place(el, n); } cxDraw(P);
  };
  const up = () => { f.removeEventListener('pointermove', mv); if (!moved) { P.hide = null; paintPage(P); drawSel(); return; } const c = fp(cx, cy)[1] + P.y, cX = fp(cx, cy)[0] + P.x, P2 = k === 'move' ? E.pages.find(p => vis1(p) && c >= p.y && c < p.y + p.h && cX >= p.x - E.gap && cX < p.x + p.w + E.gap && p.ok) : P; P.q('.ob,.cmk').forEach(x => o.has(x.dataset.id) && x.remove()); selMap(x => xform(x, fp, q), fo, P2); };
  f.addEventListener('pointermove', mv); f.addEventListener('pointerup', up, { once: true }); f.addEventListener('pointercancel', up, { once: true });
}
const selData = () => { const { P, s, o, bb } = E.sel; return { s: P.s.filter(x => s.has(x)), o: P.o.filter(x => o.has(x.id) || x.k === 'cx' && o.has(x.a) && o.has(x.b)), bb, as: E.d.as }; };
function selCopy() { clip = selData(); }
function selDel() { const { P, s, o } = E.sel; E.sel = null; $('sel')?.remove(); $('selm')?.remove(); P.hide = null; edit(P, P.s.filter(x => !s.has(x)), P.o.filter(x => !o.has(x.id))); }
function paste(P, dx, dy, c = clip) {
  if (!c) return; for (const o of c.o) if (o.a) (E.d.as ||= {})[o.a] ??= c.as?.[o.a] || ''; const ids = new Map(c.o.map(x => [x.id, uid()])), s = c.s.map(x => xform(x, (a, b) => [a + dx, b + dy])), o = c.o.map(x => x.k === 'cx' ? { ...x, id: ids.get(x.id), a: ids.get(x.a), b: ids.get(x.b) } : x.k === 'tape' ? { ...x, id: ids.get(x.id), x1: x.x1 + dx, x2: x.x2 + dx, y1: x.y1 + dy, y2: x.y2 + dy } : { ...x, id: ids.get(x.id), x: x.x + dx, y: x.y + dy }); edit(P, [...P.s, ...s], [...P.o, ...o]); if (E.tool !== 'lasso') setTool('lasso'); select(P, new Set(s), new Set(o.filter(x => x.k !== 'cx').map(x => x.id)));
}
function pasteMenu(P, x, y, e) { const c = clip; setTimeout(() => menu({ left: e.clientX, bottom: e.clientY, top: e.clientY, width: 0 }, [['paste', 'Coller ici', () => paste(P, x - (c.bb[0] + c.bb[2]) / 2, y - (c.bb[1] + c.bb[3]) / 2)]]), 0); }
async function putImage(blob, P = pageNow()) {
  await load(P); const b = await shrink(blob), k = await addAsset(b, E.d), i = await assetImg(k, E.d); if (!i) return toast('Image illisible'); const w = Math.min(i.naturalWidth, P.w * .6), v = view(), y = clamp(v[1] + v[3] * .25 - P.y, 20, P.h - 80), o = { id: uid(), k: 'img', a: k, x: (P.w - w) / 2, y, w, h: w * i.naturalHeight / i.naturalWidth }; edit(P, P.s, [...P.o, o]); setTool('lasso'); select(P, new Set(), new Set([o.id]));
}

// ---- doigts : défilement natif, pincer, tapes ----
let tch = { n: 0 };
const mid = t => [(t[0].clientX + t[1].clientX) / 2, (t[0].clientY + t[1].clientY) / 2, Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY)];
sc.addEventListener('touchstart', e => {
  if (!E.d) return; const sty = [...e.changedTouches].some(t => t.touchType === 'stylus'), d = drawing();
  if (e.target.closest('#sel,.h')) return;
  if (d && (sty || E.act?.type === 'pen' || performance.now() - E.lastPen < 250)) { e.preventDefault(); tch.n = 0; return; }   // stylet et paume : jamais de défilement
  const n = e.touches.length; if (n === 1) tch = { n: 1, t: performance.now(), x: e.touches[0].clientX, y: e.touches[0].clientY, mv: 0 }; else tch.n = Math.max(tch.n, n);
  if (n >= 2) { e.preventDefault(); if (E.act?.type === 'touch') { const a = E.act; clearTimeout(a.hold); E.act = null; if (a.s0) { a.P.s = a.s0; a.P.o = a.o0; paintPage(a.P); } wx.restore(); tl.restore(); wipe(); } if (n === 2) { const m = mid(e.touches); E.pinch = { m, z: E.z }; } }
  else if (d && S.finger) e.preventDefault();
}, { passive: false });
sc.addEventListener('touchmove', e => {
  if (E.act) { e.preventDefault(); return; }   // évite aussi que « Griffonner » avale des traits
  if (E.pinch && e.touches.length === 2) { e.preventDefault(); const m = mid(e.touches), p = E.pinch; if (Math.abs(m[2] - p.m[2]) > 12 || Math.hypot(m[0] - p.m[0], m[1] - p.m[1]) > 10) tch.mv = 1; if (!tch.mv) return; const l = p.l || p.m; sc.scrollLeft -= m[0] - l[0]; sc.scrollTop -= m[1] - l[1]; if (Math.abs(m[2] / p.m[2] - 1) > .05 || p.zz) { p.zz = 1; zoomTo(p.z * m[2] / p.m[2], m[0], m[1]); } p.l = m; return; }
  const t = e.touches[0]; if (t && Math.hypot(t.clientX - tch.x, t.clientY - tch.y) > 9) tch.mv = 1;
}, { passive: false });
function tEnd(e) {
  if (e.touches.length < 2 && E.pinch) { E.pinch = null; const f = fitZ(); if (Math.abs(E.z / f - 1) < .04) fitWidth(); else rerender(); } if (e.touches.length) return; const g = tch; tch = { n: 0 }; if (e.type === 'touchcancel' || !g.n || g.mv || performance.now() - g.t > 320) return;
  if (g.n === 2) { undo(); toast('Annulé', 700); } else if (g.n === 3) { redo(); toast('Rétabli', 700); } else if (g.n === 1 && !(S.finger && drawing())) fingerTap(g.x, g.y);
}
sc.addEventListener('touchend', tEnd); sc.addEventListener('touchcancel', tEnd);
function fingerTap(cx, cy) { const e = { clientX: cx, clientY: cy }, P = hitPage(e); if (!P) return; const r = world.getBoundingClientRect(), x = (cx - r.left) / E.z - P.x, y = (cy - r.top) / E.z - P.y; if (tapTape(P, x, y) || cmTap(P, x, y) || auTap(P, x, y)) return; if (drawing()) { const s = $('sel'); if (s) return clearSel(); const o = [...P.o].reverse().find(o => o.k === 'img' && x > o.x && x < o.x + o.w && y > o.y && y < o.y + o.h); if (o) { setTool('lasso'); select(P, new Set(), new Set([o.id])); } } }
sc.addEventListener('click', e => {   // outil Texte : toucher crée un bloc ; lecture : liens et caches
  if (!E.d || e.target.closest('.h,#sel')) return; const P = hitPage(e); if (!P || drawing()) return; const r = world.getBoundingClientRect(), x = (e.clientX - r.left) / E.z - P.x, y = (e.clientY - r.top) / E.z - P.y;
  if (cmTap(P, x, y)) return; if (E.tool === 'read') { if (!('ontouchstart' in window)) tapTape(P, x, y) || auTap(P, x, y); return; }
  const rt = e.target.closest('.ob .rt'); if (rt) { if (S.tmode === 'page' || !rt.classList.contains('fp')) return; const l = rt.lastElementChild; if (l && rt.textContent.trim() && e.clientY < l.getBoundingClientRect().bottom + 6) { S.tmode = 'page'; saveS(); buildOpts(); return; } rt.blur(); return void newText(P, x - 6, Math.max(0, y - 18)); }
  const im = e.target.closest('.ob.im'); if (im) { setTool('lasso'); return select(P, new Set(), new Set([im.dataset.id])); }
  if (E.d.kind === 'doc' && !E.box) { if (!e.target.closest('#ed') && document.activeElement !== $('ed')) { const q = document.caretRangeFromPoint?.(e.clientX, e.clientY); $('ed').focus({ preventScroll: true }); if (q && $('ed').contains(q.startContainer)) { getSelection().removeAllRanges(); getSelection().addRange(q); } } return; }
  if (!P.ok) return; if (S.tmode === 'page' && !E.box) return fpOpen(P, e); if (document.querySelector('.ob.act') && !E.box) { blurText(); return; } E.box = false; newText(P, x - 6, Math.max(0, y - 18));
});
for (const g of ['gesturestart', 'gesturechange', 'gestureend']) document.addEventListener(g, e => e.preventDefault(), { passive: false });
for (const g of ['touchstart', 'touchmove']) document.addEventListener(g, e => { if (e.touches.length > 1 && e.cancelable) e.preventDefault(); }, { passive: false });   // sinon iPadOS agrandit toute la page, et tout devient flou
document.addEventListener('dblclick', e => { if (!e.target.closest('.rt,input')) e.preventDefault(); });
$('stage').addEventListener('wheel', e => { if (e.ctrlKey || e.metaKey) { e.preventDefault(); zoomTo(E.z * Math.exp(-e.deltaY / 300), e.clientX, e.clientY); } }, { passive: false });
sc.addEventListener('contextmenu', e => { if (!e.target.closest('.rt')) e.preventDefault(); });

// ---- règle ----
const RU = { x: 0, y: 0, a: 0 };
function placeRuler() { $('ruler').style.left = RU.x + 'px'; $('ruler').style.top = RU.y + 'px'; $('ruler').style.transform = `rotate(${RU.a}rad)`; }
function toggleRuler() { const r = $('ruler'); r.hidden = !r.hidden; if (!r.hidden && !RU.x) { RU.x = stageR.width / 2; RU.y = stageR.height * .45; } placeRuler(); }
function rulerSnap(a, e) {
  if ($('ruler').hidden || a.t === 'hl' && 0) return null; const c = Math.cos(RU.a), s = Math.sin(RU.a), X = e.clientX - stageR.left - RU.x, Y = e.clientY - stageR.top - RU.y, v = -X * s + Y * c; if (Math.abs(Math.abs(v) - 42) > 26) return null; const side = Math.sign(v) * (42 + 1);
  return (x, y) => { const px = x * a.z + a.ox - stageR.left - RU.x, py = y * a.z + a.oy - stageR.top - RU.y, u = px * c + py * s; return [(u * c - side * s + RU.x + stageR.left - a.ox) / a.z, (u * s + side * c + RU.y + stageR.top - a.oy) / a.z]; };
}
$('rrot').append(ic('rotate'));
$('ruler').addEventListener('pointerdown', e => {
  e.preventDefault(); const r = $('ruler'), rot = e.target.closest('#rrot'), x0 = e.clientX, y0 = e.clientY, b = { ...RU }; r.setPointerCapture(e.pointerId);
  const mv = m => { if (rot) { let a = Math.atan2(m.clientY - stageR.top - RU.y, m.clientX - stageR.left - RU.x); const st = Math.round(a / (Math.PI / 12)) * Math.PI / 12; if (Math.abs(a - st) < .03) a = st; RU.a = a; } else { RU.x = clamp(b.x + m.clientX - x0, 0, stageR.width); RU.y = clamp(b.y + m.clientY - y0, 0, stageR.height); } placeRuler(); if (rot) { const t = $('zoomtag'); t.textContent = Math.round(RU.a * 180 / Math.PI) + '°'; t.classList.add('on'); } };
  r.addEventListener('pointermove', mv); r.addEventListener('pointerup', () => { r.removeEventListener('pointermove', mv); $('zoomtag').classList.remove('on'); }, { once: true });
});

// ---- barres ----
function applyBar() {
  const c = S.bar === 'cahier' ? (E.d ? E.d.cov : 'auto') : S.bar; const r = document.documentElement.style;
  for (const b of document.querySelectorAll('.bar')) { if (!/^#/.test(c || '')) { ['--bar', '--barink', '--barfill'].forEach(v => b.style.removeProperty(v)); continue; } const k = onColor(c); b.style.setProperty('--bar', c); b.style.setProperty('--barink', k); b.style.setProperty('--barfill', k === '#ffffff' ? '#ffffff3d' : '#0000001f'); }
}
const BARS = ['#0b3d91', '#0068d6', '#00838f', '#1b6b3a', '#7a8b2f', '#f2c230', '#f28c28', '#d8412f', '#c2185b', '#f4b6c8', '#7b4bb3', '#c9b8f0', '#5d4037', '#2c2c2e', '#bfe3f5'];
function barMenu(a) {
  const set = v => { S.bar = v; saveS(); applyBar(); barMenu(a); };
  pop(a, h('h3', {}, 'Couleur de la barre du haut'), seg([['auto', 'Automatique'], ['cahier', 'Couleur du cahier']], S.bar, set), h('div', { style: 'height:8px' }), swatches(BARS, S.bar, set));
}
const TOOLS = [['pen', 'pen', 'Stylo'], ['hl', 'hl', 'Surligneur'], ['eraser', 'eraser', 'Gomme'], ['lasso', 'lasso', 'Lasso'], ['shape', 'shapes', 'Formes'], ['text', 'text', 'Texte'], ['image', 'image', 'Image'], ['elem', 'elem', 'Éléments'], ['tape', 'tape', 'Ruban cache'], ['note', 'comment', 'Commentaire'], ['laser', 'laser', 'Pointeur laser'], ['ruler', 'ruler', 'Règle']];
function buildBars() {
  const d = E.d, r1 = $('r1'), r2 = $('r2'), sy = h('span', { id: 'sync' });
  r1.replaceChildren(btn('back', 'Bibliothèque', () => closeDoc()), btn('side', 'Pages et plan', () => toggleSide()), h('button', { id: 'ttl', title: 'Renommer', onclick: () => askText('Renommer', d.title, v => { if (v) { d.title = v; $('ttl').textContent = v; touchDoc(); } }) }, d.title), sy, h('div', { class: 'sp' }),
    h('button', { class: 'b', id: 'bun', 'aria-label': 'Annuler', title: 'Annuler', onclick: undo }, ic('undo')), h('button', { class: 'b', id: 'bre', 'aria-label': 'Rétablir', title: 'Rétablir', onclick: redo }, ic('redo')), h('i', { class: 'vr' }),
    btn('eye', 'Mode lecture', () => setTool(E.tool === 'read' ? E.prev || 'pen' : 'read'), 'opt'), btn('search', 'Rechercher', () => toggleFind()), btn('addpage', 'Ajouter une page', e => addPageMenu(e.currentTarget), 'opt'), btn('full', 'Plein écran', () => fullOn(), 'opt'), btn('mic', 'Audio', () => auPanel()), btn('spark', 'Aide de Claude', () => assistDlg(), 'opt'), btn('share', 'Exporter', e => exportMenu(e.currentTarget)), btn('more', 'Réglages', e => moreMenu(e.currentTarget)));
  paintSync(sy);
  r2.replaceChildren(h('div', { class: 'hs', id: 'tools' }, TOOLS.map(([t, i, l]) => h('button', { class: 'b sm', 'data-t': t, 'aria-label': l, title: l, onclick: e => pickTool(t, e.currentTarget) }, ic(i)))), h('i', { class: 'vr' }), h('div', { class: 'hs', id: 'opts' }));
  undoState(); applyBar();
}
function pickTool(t, b) {
  if (t === 'image') return pickFile('image/*', f => f.forEach(x => E.tool === 'text' && curEd() ? insertImgText(x) : putImage(x)), true);
  if (t === 'elem') return elemMenu(b); if (t === 'ruler') { toggleRuler(); b.classList.toggle('on', !$('ruler').hidden); return; }
  if (t === E.tool) { if (t === 'pen') penMenu(b); if (t === 'eraser') eraserMenu(b); if (t === 'hl') hlMenu(b); return; } setTool(t);
}
function setTool(t) {
  if (t !== 'text') { flushText(); blurText(); } if (t !== 'lasso') clearSel(); if (E.tool !== t && !['eraser', 'lasso', 'read'].includes(E.tool)) E.prev = E.tool; E.tool = t; if (t !== 'read' && t !== 'laser') { S.tool = t; saveS(); }
  world.className = t === 'text' ? 'txt' : t === 'read' ? 'read' : 'draw'; if ($('ed')) $('ed').contentEditable = t === 'text' ? 'true' : 'false';
  for (const c of [wet, tail]) { c.style.opacity = t === 'hl' ? .5 * (S.hl.al || 1) : t === 'pen' ? S.pen.al || 1 : 1; c.style.mixBlendMode = t === 'hl' && lum(ppaper(E.d.pages[0])[1]) > .2 ? 'multiply' : ''; }
  document.querySelectorAll('#tools [data-t]').forEach(b => { b.classList.toggle('on', b.dataset.t === t || (b.dataset.t === 'ruler' && !$('ruler').hidden)); b.setAttribute('aria-pressed', b.dataset.t === t); });
  document.querySelector('#r1 [aria-label="Mode lecture"]')?.classList.toggle('on', t === 'read'); $('rib').hidden = t !== 'text'; if (t === 'text') buildRib(); else if (!$('mpan').hidden) marginPanel(false); buildOpts();
}
const dots = (o, list, nm) => o.cols.map((c, i) => h('button', { class: 'dot' + (o.c === i ? ' on' : ''), 'aria-label': 'Couleur ' + (i + 1), onclick: e => { if (o.c === i) { const b = e.currentTarget; pop(b, swatches(list, c, v => { o.cols[i] = v; saveS(); closePop(); buildOpts(); }), o.cols.length > 1 ? mi('trash', 'Retirer ce raccourci', () => { o.cols.splice(i, 1); o.c = 0; saveS(); buildOpts(); }) : null); } else { o.c = i; saveS(); buildOpts(); } } }, h('i', { style: { background: list === PAL && E.d ? inkC(c, dkOf(pageNow() || { m: E.d.pages[0] })) : c } })));
const addDot = (o, list) => o.cols.length < 8 ? btn('plus', 'Ajouter une couleur', e => pop(e.currentTarget, swatches(list, '', v => { o.cols.push(v); o.c = o.cols.length - 1; saveS(); closePop(); buildOpts(); })), 'sm') : null;
const widths = (o, mx) => o.ws.map((w, i) => h('button', { class: 'dot wd' + (o.w === i ? ' on' : ''), style: 'border-radius:10px', 'aria-label': 'Épaisseur ' + (i + 1), onclick: e => { if (o.w === i) { const b = e.currentTarget; pop(b, h('div', { class: 'pad' }, range('Épaisseur', o.ws[i], .5, mx, .1, v => { o.ws[i] = v; saveS(); b.firstChild.style.height = clamp(v * (mx > 20 ? .45 : 1.4), 1.5, 20) + 'px'; }, v => v.toFixed(1) + ' px'))); } else { o.w = i; saveS(); buildOpts(); } } }, h('i', { style: `height:${clamp(w * (mx > 20 ? .45 : 1.4), 1.5, 20)}px` })));
const V = () => h('i', { class: 'vr' });
const PENS = [['f', 'nib', 'Stylo plume'], ['b', 'pen', 'Stylo bille'], ['r', 'brush', 'Pinceau'], ['p', 'pencil', 'Crayon'], ['c', 'calli', 'Calligraphie'], ['m', 'marker', 'Feutre']];
const SHP = [['auto', 'auto', 'Reconnaissance'], ['line', 'line', 'Ligne'], ['arrow', 'arrow', 'Flèche'], ['dbl', 'dblarrow', 'Double flèche'], ['conn', 'conn', 'Connecteur'], ['rect', 'rect', 'Rectangle'], ['ellipse', 'ellipse', 'Ellipse'], ['tri', 'tri', 'Triangle'], ['diamond', 'diamond', 'Losange'], ['penta', 'penta', 'Pentagone'], ['hexa', 'hexa', 'Hexagone'], ['star', 'starp', 'Étoile'], ['bubble', 'bubble', 'Bulle']];
function buildOpts() {
  const t = E.tool, o = $('opts'); let k = [];
  if (t === 'pen') { const p = PENS.find(x => x[0] === S.pen.t); k = [h('button', { class: 'b t', onclick: e => penMenu(e.currentTarget) }, ic(p[1]), p[2], ic('down')), V(), dots(S.pen, PAL), addDot(S.pen, PAL), V(), widths(S.pen, 12), V(), favBar()]; }
  if (t === 'hl') k = [h('button', { class: 'b t', onclick: e => hlMenu(e.currentTarget) }, ic('hl'), { k: 'Biseauté', u: 'Souligner' }[S.hl.t] || 'Rond', ic('down')), V(), dots(S.hl, HLP), addDot(S.hl, HLP), V(), widths(S.hl, 44), V(), h('button', { class: 'b t' + (S.hl.straight ? ' on' : ''), onclick: () => { S.hl.straight = !S.hl.straight; saveS(); buildOpts(); } }, 'Trait droit')];
  if (t === 'eraser') k = [h('div', { style: 'width:270px;flex:none' }, seg([['stroke', 'Trait'], ['seg', 'Segment'], ['pixel', 'Précision']], S.er.mode, v => { S.er.mode = v; saveS(); })), V(), ERW.map((w, i) => h('button', { class: 'dot' + (S.er.w === i ? ' on' : ''), 'aria-label': 'Taille ' + (i + 1), onclick: () => { S.er.w = i; saveS(); buildOpts(); } }, h('i', { style: `width:${9 + i * 7}px;height:${9 + i * 7}px;background:currentColor` }))), V(), btn('more', 'Options de la gomme', e => eraserMenu(e.currentTarget))];
  if (t === 'shape') k = [SHP.map(([s, i, l]) => h('button', { class: 'b sm' + (S.shape.k === s ? ' on' : ''), 'aria-label': l, title: l, onclick: () => { S.shape.k = s; saveS(); buildOpts(); } }, ic(i))), V(), dots(S.shape, PAL), V(), widths(S.shape, 12), V(), h('button', { class: 'b t', onclick: e => fillMenu(e.currentTarget) }, h('i', { style: { width: '20px', height: '20px', borderRadius: '5px', border: '2px solid currentColor', background: S.shape.fill || 'transparent' } }), 'Fond'), h('button', { class: 'b t' + (S.shape.dash ? ' on' : ''), onclick: () => { S.shape.dash = !S.shape.dash; saveS(); buildOpts(); } }, 'Tirets')];
  if (t === 'tape') k = [['#ff9f0a', '#0a84ff', '#30b868', '#ff6482', '#8e8e93', '#111111'].map(c => h('button', { class: 'dot' + (S.tape.c === c ? ' on' : ''), 'aria-label': 'Couleur ' + c, onclick: () => { S.tape.c = c; saveS(); buildOpts(); } }, h('i', { style: { background: c } }))), V(), widths(S.tape, 60), V(), h('button', { class: 'b t', onclick: () => tapes(1) }, 'Tout révéler'), h('button', { class: 'b t', onclick: () => tapes(0) }, 'Tout cacher')];
  if (t === 'lasso') k = [h('span', { style: 'padding:0 10px;white-space:nowrap;font-size:15px' }, 'Entoure ce que tu veux déplacer, ou touche un élément'), clip ? h('button', { class: 'b t', onclick: () => { const P = pageNow(); paste(P, 20, 20); } }, 'Coller') : null];
  if (t === 'note') k = [h('span', { style: 'padding:0 10px;font-size:15px;white-space:nowrap' }, 'Touche la page pour poser un commentaire'), h('button', { class: 'b t', onclick: () => { sideTab = 'n'; toggleSide(true); } }, 'Voir la liste')];
  if (t === 'laser') k = [h('span', { style: 'padding:0 10px;font-size:15px;white-space:nowrap' }, 'Le trait s’efface tout seul')];
  if (t === 'text') k = [E.d.kind === 'doc' ? h('button', { class: 'b t', onclick: () => { E.box = true; toast('Touche la page à l’endroit voulu'); } }, ic('plus'), 'Bloc de texte libre') : h('div', { style: 'width:216px;flex:none' }, seg([['page', 'Page entière'], ['bloc', 'Bloc libre']], S.tmode, v => { S.tmode = v; saveS(); if (v === 'page') { const P = pageNow(); if (P) { blurText(); fpOpen(P); } } else { blurText(); marginPanel(false); } })), V(), h('button', { class: 'b t', id: 'bmarg', 'aria-label': 'Marges et lignes', title: 'Marges et lignes', onclick: () => { if (!isDoc() && $('mpan').hidden) { if (S.tmode !== 'page') { S.tmode = 'page'; saveS(); buildOpts(); } const P = pgText(); if (!fpEl(P)?.contains(document.activeElement)) fpOpen(P); } marginPanel(); } }, ic('margin'), h('span', {}, 'Marges et lignes'))];
  if (t === 'read') k = [h('span', { style: 'padding:0 10px;font-size:15px;white-space:nowrap' }, 'Lecture : rien ne s’écrit, les caches s’ouvrent au toucher')];
  o.replaceChildren(...k.flat().filter(Boolean)); o.scrollLeft = 0;
}
function tapes(on) { for (const P of E.pages) if (P.ok && P.o.some(o => o.k === 'tape')) setPage(P, P.s, P.o.map(o => o.k === 'tape' ? { ...o, on } : o)); }
function eraserMenu(a) { pop(a, h('div', { class: 'pad' }, range('Taille de la gomme', ERW[S.er.w], 4, 90, 1, v => { (S.er.ws ||= [10, 22, 44])[S.er.w] = v; saveS(); }, v => v + ' px'), sw('Surligneur seulement', S.er.only, v => { S.er.only = v; saveS(); }), sw('Revenir au stylo après usage', S.er.auto, v => { S.er.auto = v; saveS(); })), h('hr'), mi('trash', 'Effacer la page', async () => { const P = pageNow(); await load(P); edit(P, P.s.filter(x => x.lk), P.o); toast('Page effacée. Annuler la rétablit.'); }, 'red')); }

// ---- ruban de mise en forme ----
const keep = b => { b.addEventListener('mousedown', e => e.preventDefault()); return b; };   // garde le curseur dans le texte
const rb = (i, l, f, id) => keep(h('button', { class: 'b sm', 'aria-label': l, title: l, 'data-c': id, onclick: f }, ic(i)));
function popK(a, ...k) { const p = pop(a, ...k); p.addEventListener('mousedown', e => { if (!e.target.closest('input')) e.preventDefault(); }); return p; }
function buildRib() {
  const r = $('rib'); r.className = 'hs';
  const colorPop = (e, cmd, list, none) => popK(e.currentTarget, swatches(list, '', c => { closePop(); ex(cmd, c || (cmd === 'foreColor' ? '#111111' : 'transparent')); }, none));
  r.replaceChildren(
    keep(h('button', { class: 'sel', id: 'rsty', style: 'min-width:96px', onclick: e => popK(e.currentTarget, STY.map(([k, l]) => { const m = mi('', l, () => setStyle(k)); m.firstChild.style.cssText = { ti: 'font-size:26px;font-weight:700', st: 'font-size:19px;opacity:.7', h1: 'font-size:23px;font-weight:700', h2: 'font-size:20px;font-weight:700', h3: 'font-size:18px;font-weight:700', blockquote: 'font-style:italic', pre: 'font-family:Menlo,monospace;font-size:15px' }[k] || ''; return m; }), h('hr'), mi('sliders', 'Modifier les styles…', stylesDlg)) }, 'Normal', ic('down'))),
    keep(h('button', { class: 'sel', id: 'rfon', onclick: e => fontMenu(e.currentTarget) }, 'Police', ic('down'))),
    keep(h('button', { class: 'sel', id: 'rsiz', onclick: e => popK(e.currentTarget, SZ.map(s => mi('', pt(s) + ' pt', () => setSize(s)))) }, '12', ic('down'))),
    rb('bold', 'Gras', () => ex('bold'), 'bold'), rb('italic', 'Italique', () => ex('italic'), 'italic'), rb('underline', 'Souligné', () => ex('underline'), 'underline'), rb('strike', 'Barré', () => ex('strikeThrough'), 'strikeThrough'),
    rb('color', 'Couleur du texte', e => colorPop(e, 'foreColor', PAL)), rb('mark', 'Surlignage', e => colorPop(e, 'hiliteColor', HLP, 'Aucun')), V(),
    rb('al', 'Alignement', e => popK(e.currentTarget, [['al', 'À gauche', 'justifyLeft'], ['ac', 'Centré', 'justifyCenter'], ['ar', 'À droite', 'justifyRight'], ['aj', 'Justifié', 'justifyFull']].map(([i, l, c]) => mi(i, l, () => ex(c))))),
    rb('ul', 'Liste à puces', () => ex('insertUnorderedList'), 'insertUnorderedList'), rb('ol', 'Liste numérotée', () => ex('insertOrderedList'), 'insertOrderedList'),
    rb('ck', 'Liste à cocher', () => { let e = restore(); if (!e) return; const at = () => { const n = getSelection().anchorNode; return (n.nodeType === 1 ? n : n.parentElement).closest('ul'); }; const u = at(); if (u) u.classList.toggle('ck'); else { document.execCommand('insertUnorderedList'); at()?.classList.add('ck'); } changed(e); }),
    rb('out', 'Diminuer le retrait', () => ex('outdent')), rb('ind', 'Augmenter le retrait', () => ex('indent')),
    rb('space', 'Interligne et espacement', e => popK(e.currentTarget, h('h3', {}, 'Interligne'), [1, 1.15, 1.45, 2].map(v => mi('', String(v).replace('.', ','), () => setBlock(b => b.style.lineHeight = v))), h('h3', {}, 'Après le paragraphe'), [['Aucun', 0], ['Petit', 6], ['Grand', 18]].map(([l, v]) => mi('', l, () => setBlock(b => b.style.marginBottom = v + 'px'))))), V(),
    rb('plus', 'Insérer', e => insertMenu(e.currentTarget)), rb('table', 'Tableau', e => tableMenu(e.currentTarget)),
    rb('paint', 'Reproduire la mise en forme', () => { const c = curStyle(); if (!c) return; painter = { color: c.color, fontFamily: c.fontFamily, fontSize: c.fontSize, fontWeight: c.fontWeight, fontStyle: c.fontStyle, backgroundColor: c.backgroundColor }; toast('Sélectionne le texte à mettre en forme'); }), rb('clean', 'Effacer la mise en forme', () => { ex('removeFormat'); }),
    caps.ai ? rb('spark', 'Aide à la rédaction', e => aiMenu(e.currentTarget)) : '', rb('more', 'Exposant, indice', e => popK(e.currentTarget, mi('sup', 'Exposant', () => ex('superscript')), mi('sub', 'Indice', () => ex('subscript')))));
  ribState();
}
let rsT; function ribState() {
  if (E.tool !== 'text' || $('rib').hidden) return; clearTimeout(rsT); rsT = setTimeout(() => {
    for (const c of ['bold', 'italic', 'underline', 'strikeThrough', 'insertUnorderedList', 'insertOrderedList']) { let v = false; try { v = document.queryCommandState(c); } catch { } $('rib').querySelector(`[data-c=${c}]`)?.classList.toggle('on', v); }
    const cs = curEd() && curStyle(); if (cs) { $('rsiz').firstChild.data = pt(Math.round(parseFloat(cs.fontSize))); const f = FONTS.find(([l, q]) => cs.fontFamily.replace(/"/g, '').split(',')[0] === q.replace(/"/g, '').split(',')[0]); $('rfon').firstChild.data = f ? f[0] : 'Police'; const n = getSelection().anchorNode, b = (n.nodeType === 1 ? n : n.parentElement).closest('p,h1,h2,h3,blockquote,pre'); const k = !b ? 'p' : b.classList.contains('ti') ? 'ti' : b.classList.contains('st') ? 'st' : b.nodeName.toLowerCase(); $('rsty').firstChild.data = STY.find(s => s[0] === k)?.[1] || 'Normal'; }
    caretView();
  }, 60);
}
document.addEventListener('pointerup', () => { if (painter && E.tool === 'text') setTimeout(() => { if (!getSelection().isCollapsed && curEd()) applyPainter(); }, 80); });
function caretView() { if (!matchMedia('(pointer:coarse)').matches || !curEd() || !getSelection().rangeCount || !edOf(document.activeElement)) return; const g = getSelection().getRangeAt(0); let r = g.getClientRects()[0]; if (!r) { const n = g.startContainer; r = (n.nodeType === 1 ? n : n.parentElement).getBoundingClientRect(); } const vh = window.visualViewport ? visualViewport.height + visualViewport.offsetTop : innerHeight, lim = stageR.top + (Math.min(vh, stageR.bottom) - stageR.top) * (vh < innerHeight - 120 ? .85 : .56); if (r.bottom > lim) sc.scrollTop += r.bottom - lim + 40; }
function insertMenu(a) {
  const doc = E.d.kind === 'doc' && curEd()?.id !== undefined; popK(a, mi('image', 'Image', () => pickFile('image/*', f => insertImgText(f[0]))), mi('link', 'Lien', () => { const s = getSelection().toString(); const i = h('input', { class: 'in', id: 'lnk', type: 'url', placeholder: 'https://', 'aria-label': 'Adresse' }), t = h('input', { class: 'in', id: 'lnt', value: s, placeholder: 'Texte affiché', 'aria-label': 'Texte affiché', style: 'margin-bottom:10px' }); const r = svR; dialog('Insérer un lien', h('div', {}, t, i), [['Annuler', null, 'g'], ['Insérer', () => { let u = i.value.trim(); if (!u) return false; if (!/^\w+:/.test(u)) u = 'https://' + u; svR = r; const e = h('a', { href: u }, t.value || u); insertHTML(e.outerHTML + '&nbsp;'); }]]); }),
    h('h3', {}, 'Encadrés'), h('div', { class: 'chips' }, Object.keys(ENC).map(k => h('button', { onclick: () => { closePop(); insertEnc(k); } }, k))), h('h3', {}, 'Colonnes'), h('div', { class: 'chips' }, [2, 3].map(n => h('button', { onclick: () => { closePop(); insertCols(n); } }, n + ' colonnes'))), h('hr'), mi('hr', 'Ligne de séparation', () => insertBlock(h('hr'))), doc || curEd()?.classList.contains('fp') ? mi('brk', 'Saut de page', () => insertBlock(h('hr', { class: 'pb' }))) : null, mi('cal', 'Date du jour', () => ex('insertText', new Date().toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }))),
    doc ? mi('toc', 'Sommaire automatique', insertToc) : null, doc ? mi('note', 'Note numérotée', addNote) : null,
    mi('omega', 'Symbole', () => setTimeout(() => popK(a, h('div', { class: 'syms' }, [...'αβγδεθλμπρσφωΔΣΩ∞≈≠≤≥±×÷√∫∂∑→←↔⇒⇔∈∉⊂∪∩∀∃∅°€£«»…–—•✓✗½¼¾²³'].map(c => h('button', { onclick: () => ex('insertText', c) }, c)))), 0)));
}
function tableMenu(a) {
  if (curEd() && layTable(cellNow())) return boxMenu(a); if (curEd() && cellNow()) return popK(a, mi('', 'Ligne au-dessous', () => tableOp('r+')), mi('', 'Ligne au-dessus', () => tableOp('r^')), mi('', 'Colonne à droite', () => tableOp('c+')), mi('', 'Ligne d’en-tête', () => tableOp('th')), h('hr'), h('h3', {}, 'Couleur de la case'), h('div', { class: 'sw' }, ['#', '#fff3b0', '#d9f2dc', '#d6e9ff', '#ffdbe3', '#e8defc', '#ececf0'].map(c => h('button', { 'aria-label': 'Fond ' + c, onclick: () => { closePop(); tableOp(c); } }, h('i', { style: { background: c === '#' ? '#fff' : c } }))), ), h('hr'), mi('trash', 'Supprimer la ligne', () => tableOp('r-'), 'red'), mi('trash', 'Supprimer la colonne', () => tableOp('c-'), 'red'), mi('trash', 'Supprimer le tableau', () => tableOp('t-'), 'red'));
  const t = h('h3', {}, 'Choisis la taille'), g = h('div', { class: 'tgrid' }, Array.from({ length: 48 }, (_, i) => h('i', { 'data-i': i }))); let c = 0, r = 0; const hv = e => { const i = document.elementFromPoint(e.clientX, e.clientY)?.dataset?.i; if (i == null) return; c = i % 8 + 1; r = Math.floor(i / 8) + 1; t.textContent = `${r} × ${c}`;[...g.children].forEach((x, k) => x.classList.toggle('on', k % 8 < c && k / 8 < r)); };
  g.addEventListener('pointerdown', hv); g.addEventListener('pointermove', hv); g.addEventListener('pointerup', () => { if (!r) return; closePop(); insertBlock(h('table', {}, h('tbody', {}, Array.from({ length: r }, (_, i) => h('tr', {}, Array.from({ length: c }, () => h(i || r < 2 ? 'td' : 'th', {}, h('br')))))))); }); popK(a, t, g);
}

// ---- pages ----
// papier de toutes les pages (P absent) ou d'une seule ; annulable
async function setPaper(o, P) {
  const L = E.d.pages.map(m => m.img || P && m !== P.m ? m : { ...m, p: o.p, bg: o.bg }), i = pageNow().i; setPagesList(L, i); const k = E.k;
  for (const m of L) { let Q = E.pages.find(p => p.m === m); if (!Q || P && Q.id !== P.id) continue; await load(Q); if (E.k !== k) return; if (fpOf(Q) && !fpOf(Q).ct) fpFlow(Q, { head: 1, merge: 1 }); } buildOpts();
}
function paperPick(o, fn) {
  const w = h('div', {}), look = h('div', { class: 'plook', 'aria-hidden': 'true' }), show = () => { look.style.background = `${o.bg} ${paperURL(o.p, 794, 1123, o.bg)} 0 -40px/794px auto no-repeat`; }, dr = () => {
    const c = pap(o.p), up = q => { o.p = papStr({ ...c, ...q }); Object.assign(c, q); show(); fn?.(); }, LC = ['#b9cbe2', '#9a9fd6', '#0068d6', '#8e8e93', '#111111', '#e58aa0', '#7cc49a'];
    w.replaceChildren(look, h('div', { class: 'paps', style: 'margin-top:12px' }, PAPERS.map(([k, l]) => h('button', { class: c.k === k ? 'on' : '', onclick: () => { o.p = k; dr(); fn?.(); } }, h('i', { style: { backgroundImage: paperURL(k, 794, 1123, o.bg) } }), l))),
      h('h3', {}, 'Couleur du papier'), h('div', { class: 'sw' }, PCOL.map(([q, l]) => h('button', { class: o.bg === q ? 'on' : '', 'aria-label': 'Papier ' + l, onclick: () => { o.bg = q; dr(); fn?.(); } }, h('i', { style: { background: q } })))), h('label', { class: 'ln', style: 'padding:0 12px' }, 'Autre couleur de papier', h('input', { type: 'color', id: 'papbg', value: o.bg, onchange: e => { o.bg = e.target.value; dr(); fn?.(); } })),
      range('Grain du papier', c.g || 0, 0, 3, .1, v => up({ g: v }), v => v ? v.toFixed(1).replace('.', ',') : 'Lisse'),
      c.k === 'blanc' ? null : h('div', {}, h('h3', {}, 'Personnaliser les lignes'),
        STEP[c.k] ? range('Espacement', +(c.s / 3.78).toFixed(1), c.k === 'points' || c.k === 'carreau' || c.k === 'iso' ? 3 : 5, 16, .5, v => up({ s: v * 3.78 }), v => v.toFixed(1).replace('.', ',') + ' mm') : null, range('Épaisseur des lignes', c.w, .5, 2.5, .25, v => up({ w: v }), v => '× ' + String(v).replace('.', ',')),
        /^(ligne|fin|seyes)$/.test(c.k) ? sw('Trait de marge', c.m, v => up({ m: v ? 1 : 0 }), 'pmarge') : null, h('div', { class: 'ln' }, 'Couleur des lignes'), swatches(LC, c.c, v => { up({ c: v }); dr(); }, 'Couleur d’origine'))); show();
  }; dr(); return w;
}
function paperDlg(t, m, ok, all) { const o = { p: m.p || 'ligne', bg: m.bg || '#ffffff' }; dialog(t, paperPick(o), [['Annuler', null, 'g'], all ? ['Toutes les pages', () => ok(o, true), 'g'] : null, [all ? 'Cette page' : 'Choisir', () => ok(o)]].filter(Boolean)); }
// titre, couverture et papier du cahier, depuis l'éditeur ou la bibliothèque
function bookDlg(k) {
  const d = DB.docs.get(k), here = E.k === k, m = here ? pageNow().m : d.pages.find(p => !p.img) || d.pages[0], o = { p: m.p || 'ligne', bg: m.bg || '#ffffff' }, p0 = o.p + o.bg; let cov = d.cov; const t = h('input', { class: 'in', id: 'bkt', value: d.title, 'aria-label': 'Titre du cahier' }), cv = h('div', {}), dr = () => cv.replaceChildren(swatches(COV, cov, v => { cov = v; dr(); })); dr();
  const ap = all => { d.title = t.value.trim() || d.title; d.cov = cov; if (here) { $('ttl').textContent = d.title; if (o.p + o.bg !== p0 || all) setPaper(o, all ? null : pageNow()); applyBar(); touchDoc(); } else { if (o.p + o.bg !== p0) d.pages = d.pages.map(q => q.img ? q : { ...q, p: o.p, bg: o.bg }); putMeta(k, d); renderLib(); } };
  dialog('Personnaliser le cahier', h('div', {}, t, h('h3', {}, 'Couverture'), cv, h('h3', {}, 'Papier et carreaux'), paperPick(o), h('hr'), darkSw()), [['Annuler', null, 'g'], here && d.pages.length > 1 ? ['Cette page', () => ap(false), 'g'] : null, [d.pages.length > 1 ? 'Toutes les pages' : 'Appliquer', () => ap(true)]].filter(Boolean));
}
const darkSw = () => sw('Pages sombres quand l’iPad est en mode sombre', S.dkp, v => { S.dkp = v; saveS(); retheme(); }, 'dkp');

// ---- volet latéral ----
function toggleSide(v = $('side').hidden) { $('side').hidden = !v; S.side = v; saveS(); if (v) buildSide(); const z = Math.abs(E.z / fitZ() - 1) < .05; measure(); if (z) fitWidth(); else { applyZ(); update(); } }
async function drawThumb(t) { const P = t.P; if (!P || t.done || !E.d) return; t.done = 1; const c = t.querySelector('canvas'); try { await renderPage(P, 380 / P.w, c, { scr: 1 }); } catch { t.done = 0; } }
const thumbDirty = P => { const t = P.th; if (!t?.isConnected) return; t.done = 0; clearTimeout(t.tm); t.tm = setTimeout(() => { if (E.act) return thumbDirty(P); const r = t.getBoundingClientRect(); if (r.bottom > 0 && r.top < innerHeight) drawThumb(t); }, 1600); };
async function coverThumb() { const P = E.pages[0]; if (!P || E.d.kind !== 'doc' && !E.d.pv) return E.d.th; const c = document.createElement('canvas'); await renderPage(P, 300 / P.w, c); return c.toDataURL('image/jpeg', .6); }

// ---- rendu d'une page (vignettes, PDF, image) ----
async function renderPage(P, R, c = document.createElement('canvas'), opt = {}) {
  await load(P); c.width = Math.round(P.w * R); c.height = Math.round(P.h * R); const x = c.getContext('2d'), d = E.d, words = opt.words; x.setTransform(R, 0, 0, R, 0, 0);
  const [pt, bg] = ppaper(P.m, !opt.scr); x.dk = lum(bg) < .2 && (!opt.inkOnly || opt.dk) ? bg : null; if (!opt.inkOnly) { drawPaper(x, pt, P.w, P.h, bg); if (P.m.img) { const i = await assetImg(P.m.img, d); if (i) x.drawImage(i, 0, 0, P.w, P.h); }
    if (d.kind === 'doc') { x.save(); x.translate(0, -P.y); const r = world.getBoundingClientRect(), w0 = [], was = E.real; if (!opt.scr) { E.real = true; docDress(); } paintDom(x, $('ed'), r, E.z, P.y + d.set.mt - 6, P.y + P.h - d.set.mb + 6, w0); E.real = was; if (!opt.scr) docDress(); x.restore(); words && w0.forEach(w => words.push([w[0], w[1], w[2] - P.y, w[3]])); x.fillStyle = x.dk ? '#aaa' : '#555'; x.font = '13px -apple-system,sans-serif'; for (const q of hfList(P)) { x.textAlign = q.al; x.fillText(q.t, q.al === 'left' ? d.set.ml : q.al === 'right' ? P.w - d.set.mr : (d.set.ml + P.w - d.set.mr) / 2, q.y + 13); } x.textAlign = 'left'; } }
  if (P.o.some(o => o.k === 'cx') && !opt.clean && opt.part !== 'h') await cxPaint(x, P);
  const all = opt.clean ? [] : opt.part ? P.s.filter(s => (opt.part === 'h') === isHL(s)) : P.s; for (const q of opt.part === 'h' ? [] : opt.clean ? P.o.filter(o => o.fp) : P.o) { const o = q.fp ? { ...q, ...fpBox(P, q) } : q;
    if (o.k === 'tape' || o.k === 'cx' || o.k === 'cm') continue; x.save();
    if (o.k === 'img') { const i = await assetImg(o.a, d); if (i) { x.translate(o.x + o.w / 2, o.y + o.h / 2); x.rotate((o.r || 0) * Math.PI / 180); x.drawImage(i, -o.w / 2, -o.h / 2, o.w, o.h); } }
    else { const m = h('div', { class: 'ob tb' + obCls(o), style: `left:0;top:0;width:${o.w}px` }, h('div', { class: 'rt' + (o.fp ? ' fp' : '') + (!o.bg && x.dk ? ' dk' : ''), style: txtCss(o, x.dk) })); m.firstChild.append(...sanitize(o.html).childNodes); $('meas').append(m); await hydrate(m, d); if (o.fp) { fpDress(P, q, m.firstChild); m.style.left = m.style.top = 0; } const r = m.getBoundingClientRect(), H = m.offsetHeight; x.translate(o.x + o.w / 2, o.y + H / 2); x.rotate((o.r || 0) * Math.PI / 180); x.translate(-o.w / 2, -H / 2); if ((o.nd || o.bx) && (o.bg || o.bd)) { m.firstChild.style.background = 'none'; if (o.bg) { x.fillStyle = o.bg; x.beginPath(); x.roundRect(0, 0, o.w, H, o.nd ? 14 : 8); x.fill(); } } if (o.bd) { x.strokeStyle = o.bd; x.lineWidth = 2; x.beginPath(); x.roundRect?.(1, 1, o.w - 2, H - 2, o.nd ? 14 : 8); x.stroke(); } const w0 = []; paintDom(x, m.firstChild, r, 1, -1e6, 1e6, w0); if (words && !o.r) w0.forEach(w => words.push([w[0], w[1] + o.x, w[2] + o.y, w[3]])); m.remove(); } x.restore();
  }
  if (all.some(isHL)) { const t = document.createElement('canvas'); t.width = c.width; t.height = c.height; const y = t.getContext('2d'); y.setTransform(R, 0, 0, R, 0, 0); for (const s of all) if (isHL(s)) drawStroke(y, s); x.save(); x.setTransform(1, 0, 0, 1, 0, 0); x.globalAlpha = .5; if (lum(bg) > .2 && !opt.inkOnly) x.globalCompositeOperation = 'multiply'; x.drawImage(t, 0, 0); x.restore(); t.width = 0; }
  for (const s of all) if (!isHL(s)) drawStroke(x, s);
  if (!opt.inkOnly && !opt.noTape && !opt.clean) for (const o of P.o) if (o.k === 'tape') { x.globalAlpha = o.on ? .16 : 1; x.strokeStyle = o.c; x.lineWidth = o.w; x.lineCap = 'butt'; x.beginPath(); x.moveTo(o.x1, o.y1); x.lineTo(o.x2, o.y2); x.stroke(); x.globalAlpha = 1; }
  if (!opt.inkOnly && !opt.noCm && !opt.clean && !opt.scr) for (const o of P.o) if (o.k === 'cm') cmPaint(x, o);
  return c;
}

// ---- clavier et taille ----
addEventListener('keydown', e => {
  if (!E.d || document.querySelector('.veil.dim')) return; const m = e.metaKey || e.ctrlKey, k = e.key.toLowerCase(), inT = edOf(e.target) || /INPUT|TEXTAREA/.test(e.target.nodeName);
  if (m && k === 'z') { if (/INPUT/.test(e.target.nodeName)) return; e.preventDefault(); e.shiftKey ? redo() : undo(); } else if (m && k === 'f') { e.preventDefault(); toggleFind(true); } else if (m && (k === '=' || k === '+' || k === '-')) { e.preventDefault(); zoomTo(E.z * (k === '-' ? .8 : 1.25), stageR.left + stageR.width / 2, stageR.top + stageR.height / 2); } else if (m && k === '0') { e.preventDefault(); fitWidth(); } else if (m && k === 'v' && !inT && clip) paste(pageNow(), 24, 24); else if (m && k === 'c' && E.sel) selCopy();
  else if (!inT && !m) { if ((k === 'backspace' || k === 'delete') && E.sel) { e.preventDefault(); selDel(); } if (k === 'escape') { clearSel(); closePop(); } }
});
addEventListener('paste', e => { if (!E.d || edOf(e.target) || /INPUT/.test(e.target.nodeName)) return; const f = [...e.clipboardData.files].find(x => x.type.startsWith('image/')); if (f) putImage(f); });
new ResizeObserver(() => { if (!E.d) return; const f = E.z / (E.fz || E.z); measure(); const q = fitZ(); if (E.fz && Math.abs(f - 1) < .03) fitWidth(); else applyZ(); E.fz = q; update(); rerender(); }).observe($('stage'));
$('pgno').onclick = () => askText('Aller à la page', String(pageNow().i + 1), v => { const n = parseInt(v); if (n) goPage(n - 1); }, 'Aller');
