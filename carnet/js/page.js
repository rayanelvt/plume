// Texte pleine page des cahiers : marges, alignement sur les lignes du papier, suite automatique d'une page à l'autre.
// Objet : {k:'text', fp:{t,r,b,l,rul,lh,ps,ti}, ct:1 si la page continue la précédente, html}
const IMGD = {};   // dimensions des images connues, pour mesurer sans attendre leur chargement
const CM = 37.8;
const fpOf = P => P?.o.find(o => o.fp);
const fpEl = P => { const o = fpOf(P); return o && P.ov.querySelector(`.ob[data-id="${o.id}"] .rt`); };
const lineStep = (r, k) => r.s * Math.max(1, Math.ceil(20 / r.s - .001)) * (k || 1);
const snapTop = (r, L, t) => r.y - L + Math.max(Math.ceil((L - r.y) / r.s), Math.round((t - r.y + L) / r.s)) * r.s;
function fpSet(P) { const r = ruleOf(ppaper(P.m)[0]); return { t: 84, r: 60, b: 72, l: r?.x ? r.x + 12 : 72, rul: r ? 1 : 0, lh: 1.45, ps: 9, ti: 0, ...(E.d.fp || {}) }; }
function fpBox(P, o) {
  const c = o.fp, r = c.rul && ruleOf(ppaper(P.m)[0]), w = Math.max(80, P.w - c.l - c.r); if (!r) return { x: c.l, y: c.t, w, h: Math.max(40, P.h - c.t - c.b), L: 0 };
  const L = lineStep(r, c.rul), y = snapTop(r, L, c.t); return { x: c.l, y, w, h: Math.max(1, Math.floor((P.h - c.b - y) / L + .02)) * L, L };
}
function fpDress(P, o, rt) {
  const b = fpBox(P, o), c = o.fp, s = rt.style; rt.classList.toggle('rul', !!b.L); s.minHeight = b.h + 'px'; s.setProperty('--rl', b.L + 'px'); s.setProperty('--lh', c.lh); s.setProperty('--ps', c.ps + 'px'); s.setProperty('--ti', c.ti + 'px');
  Object.assign(rt.parentNode.style, { left: b.x + 'px', top: b.y + 'px', width: b.w + 'px' }); snapRul(rt); return b;
}
// les commandes de liste du navigateur rangent la liste dans un paragraphe : on la remonte, curseur conservé
function unnest(rt) {
  let q, s; while (q = rt.querySelector(':scope>p>:is(ul,ol,table,div,p),:scope>div:not(.toc)>:is(ul,ol,table,div,p)')) { const b = q.parentNode; s ??= (g => g.rangeCount && rt.contains(g.anchorNode) ? [g.anchorNode, g.anchorOffset, g.focusNode, g.focusOffset] : 0)(getSelection()); const out = []; let p = null; for (const n of [...b.childNodes]) if (/^(UL|OL|TABLE|DIV|P)$/.test(n.nodeName)) { out.push(n); p = null; } else { if (!p) out.push(p = b.cloneNode(false)); p.append(n); } b.replaceWith(...out.filter(n => n.childNodes.length && (n.nodeName !== 'P' || n.textContent.trim() || n.querySelector('br,img,#cm')))); }
  if (s && s[0].isConnected && s[2].isConnected) getSelection().setBaseAndExtent(...s);
}
// ce qui n'est pas une ligne de texte est complété jusqu'à un nombre entier de lignes
function snapRul(rt) {
  unnest(rt);
  const L = rt.classList.contains('rul') ? parseFloat(rt.style.getPropertyValue('--rl')) : 0, B = 'p,li,h1,h2,h3';
  for (const s of rt.querySelectorAll('[style*="--fs"]')) s.style.removeProperty('--fs');
  if (L) for (const s of rt.querySelectorAll('[style*="font-size"]')) { const f = parseFloat(s.style.fontSize) * 1.1, b = s.closest(B); if (b && f > L && f > (parseFloat(b.style.getPropertyValue('--fs')) || 0)) b.style.setProperty('--fs', f + 'px'); }
  for (const t of rt.children) if (t.nodeName === 'TABLE' || t.classList.contains('toc') || t.querySelector('img')) { t.style.marginBottom = L ? '0px' : ''; if (L) { const k = (t.offsetHeight + (t.nodeName === 'TABLE' ? 7 : 0)) % L; if (k > .6 && L - k > .6) t.style.marginBottom = L - k + 'px'; } }
}
const shift = x => parseFloat(getComputedStyle(x).top) || 0;
const botOf = (x, y0) => x.getBoundingClientRect().bottom - y0 - shift(x);

// ---- coupe d'un contenu à une hauteur donnée ----
const isList = x => x?.nodeName === 'UL' || x?.nodeName === 'OL';
function cutText(b, H, y0) {   // renvoie la suite, b si rien ne tient, null si tout tient
  const w = document.createTreeWalker(b, 4), ns = []; let n, N = 0; while (n = w.nextNode()) if (n.length) { ns.push([n, N]); N += n.length; } if (!N) return b;
  const at = i => { let k = ns.length - 1; while (ns[k][1] > i) k--; return [ns[k][0], i - ns[k][1]]; }, g = document.createRange(), sh = shift(b);
  const over = i => { for (; i < N; i++) { const [t, o] = at(i); g.setStart(t, o); g.setEnd(t, o + 1); const r = [...g.getClientRects()].at(-1); if (!r || !r.height) continue; const lh = parseFloat(getComputedStyle(t.parentElement).lineHeight) || parseFloat(getComputedStyle(b).lineHeight) || r.height; return (r.top + r.bottom) / 2 + Math.max(lh, r.height) / 2 - y0 - sh > H + 1.5; } return false; };
  let lo = 0, hi = N; while (lo < hi) { const m = lo + hi >> 1; over(m) ? hi = m : lo = m + 1; } if (!lo) return b; if (lo >= N) return b.nodeName === 'LI' || !b.textContent.trim() ? null : null;
  const [t, o] = at(lo), tr = t.parentElement.closest('tr'), tb = tr && b.contains(tr) ? tr.closest('table') : null; if (tb) { g.setStart(b, 0); g.setEndBefore(tr); if (!g.toString().trim()) return b; g.setStartBefore(tr); } else g.setStart(t, o); g.setEnd(b, b.childNodes.length); const r = b.cloneNode(false); r.append(g.extractContents()); r.classList.add('cnt'); if (tb) r.querySelector('table')?.classList.add('cnt');
  b.querySelectorAll('li').forEach(x => { if (!x.textContent && !x.querySelector('img,br,#cm')) x.remove(); else if (x === b.querySelector('li:last-child') && o) r.querySelector('li')?.classList.add('cnt'); }); return r;
}
function cut(M, H) {
  const y0 = M.getBoundingClientRect().top, ks = [...M.children]; let k = ks.findIndex(x => botOf(x, y0) > H + 1.5); const pb = ks.findIndex(x => x.matches('hr.pb')); if (pb >= 0 && (k < 0 || pb < k)) { const r = ks.slice(pb + 1); r.forEach(x => x.remove()); return r; }
  if (k < 0) return []; const x = ks[k], rest = ks.slice(k + 1); let p = x;
  if (isList(x)) {
    const li = [...x.children], i = li.findIndex(q => botOf(q, y0) - shift(x) > H + 1.5); if (i < 0) p = null; else { const q = cutText(li[i], H, y0), mv = q === li[i] ? li.slice(i) : [q, ...li.slice(i + 1)].filter(Boolean); if (q === li[i] && !i) p = x; else if (!mv.length) p = null; else { p = x.cloneNode(false); p.classList.add('cnt'); if (x.nodeName === 'OL') p.setAttribute('start', (x.start || 1) + i + (q ? 0 : 1)); p.append(...mv); } }
  } else if (x.nodeName === 'TABLE') { const i = [...x.rows].findIndex(r => r.getBoundingClientRect().bottom - y0 > H + 1.5); if (i > 0) { p = x.cloneNode(false); p.classList.add('cnt'); p.append(h('tbody', {}, [...x.rows].slice(i))); } else if (i < 0) p = null; }
  else if (/^(P|H\d|BLOCKQUOTE|PRE|DIV)$/.test(x.nodeName) && !x.querySelector('img')) p = cutText(x, H, y0);
  if (p === x && !k) p = null;   // plus haut que la page : on le laisse déborder
  rest.forEach(q => q.remove()); if (p === x) x.remove(); return [p, ...rest].filter(Boolean);
}
function join(a, b) {   // recolle deux morceaux d'un même bloc
  if (a.nodeName === 'TABLE') { (a.tBodies[0] || a).append(...b.rows); return; }
  if (isList(a)) { const l = a.lastElementChild, f = b.firstElementChild; if (l && f?.classList.contains('cnt')) { f.remove(); join(l, f); } a.append(...b.childNodes); return; }
  const l = a.lastElementChild, f = b.firstElementChild; if (l?.nodeName === 'TABLE' && f?.nodeName === 'TABLE' && f.classList.contains('cnt')) { f.remove(); join(l, f); } else if (isList(l) && isList(f) && b.firstChild === f) { f.remove(); join(l, f); }
  if (!a.textContent) a.querySelectorAll('br').forEach(x => x.remove()); if (!b.textContent && a.textContent) b.querySelectorAll('br').forEach(x => x.remove()); a.append(...b.childNodes);
}
const TXB = /^(P|H\d|DIV|BLOCKQUOTE|PRE)$/;
function mergeInto(M, nodes) { for (const x of nodes) { const l = M.lastElementChild; if (x.nodeType === 1 && x.classList.contains('cnt')) { x.classList.remove('cnt'); if (!x.classList.length) x.removeAttribute('class'); if (l && (l.nodeName === x.nodeName || TXB.test(l.nodeName) && TXB.test(x.nodeName))) { join(l, x); continue; } if (x.nodeName === 'OL') x.removeAttribute('start'); } M.append(x); } }

// ---- répartition sur les pages ----
const pathTo = (root, n, o) => { const p = [o]; while (n !== root) { p.unshift([...n.parentNode.childNodes].indexOf(n)); n = n.parentNode; } return p; };
function fpFlow(P, opt = {}) {
  const ps = E.pages, k = E.k; if (!fpOf(P)) return; let a = P.i, z = P.i; const need = i => ps[i] && !ps[i].ok; const later = i => load(ps[i]).then(() => { if (E.k === k && E.pages.includes(P)) fpFlow(P, opt); });
  while (a > 0 && fpOf(ps[a]).ct) { if (need(a - 1)) return later(a - 1); if (!fpOf(ps[a - 1])) break; a--; if (!opt.set && !opt.head && a < P.i) break; }
  if (opt.join && a === P.i && a) a--;
  for (; ;) { if (need(z + 1)) return later(z + 1); if (!fpOf(ps[z + 1])?.ct) break; z++; }
  const o0 = {}, pages0 = E.d.pages.slice(), sel = getSelection(), act = document.activeElement; for (let i = a; i <= z; i++) o0[ps[i].id] = ps[i].o;
  // copie de travail, avec un repère à la place du curseur
  const M = h('div', { class: 'rt fp' }), W = h('div', { class: 'ob tb fp', style: 'position:absolute' }, M); $('meas').append(W); let car = -1; const src = [];
  for (let i = a; i <= z; i++) {
    const rt = fpEl(ps[i]), f = h('div', {}); f.append(...(rt || sanitize(fpOf(ps[i]).html)).cloneNode(true).childNodes);
    if (rt && rt === act && sel.rangeCount && rt.contains(sel.focusNode)) { car = i; const p = pathTo(rt, sel.focusNode, sel.focusOffset), o = p.pop(); let n = f; for (const q of p) n = n.childNodes[q]; const g = document.createRange(); g.setStart(n, Math.min(o, n.nodeType === 3 ? n.length : n.childNodes.length)); g.insertNode(h('span', { id: 'cm' })); }
    if (opt.join && ps[i] === P) { const l = src.at(-1)?.lastElementChild; if (l?.matches('hr.pb')) l.remove(); else f.firstElementChild?.classList.add('cnt'); } src.push(f);
  }
  const cfg = { ...fpOf(ps[a]).fp, ...(opt.set || {}) }; src.forEach((f, n) => { f.querySelectorAll('img[data-a]').forEach(i => { const d = IMGD[i.dataset.a]; if (d) { i.setAttribute('width', d[0]); i.setAttribute('height', d[1]); } }); unnest(f); n ? mergeInto(M, [...f.childNodes]) : M.append(...f.childNodes); });
  const list = pages0.slice(), out = []; let i = a, rest = [];
  for (; i < a + 600; i++) {
    let Q = ps[i] && list[i] === ps[i].m ? ps[i] : null; if (i > z) { if (!rest.length) break; const N = ps.find(p => p.m === list[i]); if (N && N.ok && !N.o.length && !N.s.length && !N.m.img) Q = N; else { const m = newPage(list[i - 1], { au: 1 }); delete m.img; list.splice(i, 0, m); Q = { m, w: m.sz[0], h: m.sz[1], id: m.id, o: [], neu: 1 }; } }
    if (i > a) M.replaceChildren(...rest); const o = { ...(fpOf(Q) || { id: uid(), k: 'text', x: cfg.l, y: cfg.t, w: 100 }), fp: { ...cfg } }; if (i > a) o.ct = 1; const b = fpDress(Q, o, M); rest = cut(M, b.h); out.push({ Q, o, n: [...M.childNodes] });
  }
  W.remove(); let caret = null, chg = !!opt.set;
  for (const x of out) {
    const f = h('div', {}); f.append(...x.n); f.querySelectorAll('img').forEach(q => { q.removeAttribute('width'); q.removeAttribute('height'); }); const c = f.querySelector('#cm'); if (c) { const p = c.previousSibling, q = c.nextSibling, u = c.parentNode; caret = p?.nodeType === 3 ? [x, p, p.length] : q?.nodeType === 3 ? [x, q, 0] : [x, u, [...u.childNodes].indexOf(c)]; c.remove(); u.normalize(); if (caret[1].nodeType === 3 && !caret[1].parentNode) caret = [x, u, 0]; }
    x.f = f; x.empty = !f.firstElementChild; const el = x.Q.neu ? null : fpEl(x.Q); x.o.html = cleanHTML(f); x.same = !x.empty && !!fpOf(x.Q) && (el ? cleanHTML(el) : fpOf(x.Q).html) === x.o.html && !!fpOf(x.Q).ct === !!x.o.ct; if (!x.same && !(x.empty && !fpOf(x.Q))) chg = true;
  }
  if (!chg) return;
  if (txP && txP.P && o0[txP.P.id]) { const t = txP; txP = null; clearTimeout(txT); o0[t.P.id] = t.P.o.map(q => q.id === t.id ? { ...q, html: t.was } : q); } else flushText();
  const drop = new Set(); for (const x of out) if (x.empty && x.Q.i !== a) { const L = x.Q.o.filter(q => !q.fp); if (x.Q.m.au && !L.length && !x.Q.s?.length) drop.add(x.Q.m); }
  const l2 = list.filter(m => !drop.has(m)); if (l2.length !== pages0.length || l2.some((m, j) => m !== pages0[j])) { E.d.pages = l2; layout(); touchDoc(); }
  const oa = {}, ob = {};
  for (const x of out) {
    const Q = E.pages.find(p => p.m === x.Q.m); if (!Q) { if (!x.Q.neu) oa[x.Q.id] = o0[x.Q.id] || x.Q.o; continue; } if (x.Q.neu) { Q.s = []; Q.o = []; Q.ok = true; Q.ld = Promise.resolve(); }
    oa[Q.id] = o0[Q.id] || Q.o; const el = fpEl(Q), others = Q.o.filter(q => !q.fp); if (x.empty && x.Q.i !== a) { Q.o = others; el?.parentNode.remove(); } else { if (x.empty) x.f.append(h('p', {}, h('br'))); Q.o = [x.o, ...others]; if (el) { if (!x.same) el.replaceChildren(...x.f.childNodes); fpDress(Q, x.o, el); } else if (Q.on || caret?.[0] === x) { if (!Q.on || !Q.win) { Q.on = true; paintPage(Q); } drawObjs(Q); const e2 = fpEl(Q); e2.replaceChildren(...x.f.childNodes); fpDress(Q, x.o, e2); } }
    ob[Q.id] = Q.o; savePage(Q); x.P = Q;
  }
  const last = opt.merge && E.un.at(-1); if (last?.pages) E.un.pop(); else if (last?.mg) { E.un.pop(); Object.assign(oa, { ...oa, ...last.a.o }); for (const q in last.b.o) ob[q] ??= last.b.o[q]; }
  hist({ fl: 1, mg: opt.merge, a: { pages: last?.pages ? last.a : last?.mg ? last.a.pages : pages0, o: oa }, b: { pages: E.d.pages.slice(), o: ob } });
  if (caret && !(caret[0].same && caret[0].Q === ps[car])) { const e = caret[0].P && fpEl(caret[0].P); if (e && e.contains(caret[1])) { if (document.activeElement !== e) e.focus({ preventScroll: true }); sel.collapse(caret[1], Math.min(caret[2], caret[1].nodeType === 3 ? caret[1].length : caret[1].childNodes.length)); svR = sel.getRangeAt(0).cloneRange(); caretIn(); } }
  if (!$('mpan').hidden) guides();
}
function caretIn() { const s = getSelection(); if (!s.rangeCount) return; const hp = document.activeElement?.closest?.('.ov')?.P; if (hp?.hid) { const g = s.getRangeAt(0).cloneRange(), a = document.activeElement; E.one = hp.i; layout(true); a.focus({ preventScroll: true }); s.removeAllRanges(); s.addRange(g); } const g = s.getRangeAt(0), n = g.startContainer; let r = g.getClientRects()[0] || (n.nodeType === 1 ? n.childNodes[g.startOffset]?.getBoundingClientRect?.() || n.getBoundingClientRect() : n.parentElement.getBoundingClientRect()); const hi = stageR.top + 90, lo = stageR.top + stageR.height * .6; if (r.bottom > stageR.bottom - 40 || r.top < hi) sc.scrollTop += r.bottom - lo; }
async function fpUndo(v) {
  document.activeElement?.closest?.('.ob')?.querySelector('.rt').blur(); E.d.pages = v.pages.slice(); layout(); touchDoc();
  for (const id in v.o) { const P = E.pages.find(p => p.id === id); if (!P) continue; await load(P); P.o = v.o[id]; P.ov.querySelectorAll('.ob').forEach(e => e.remove()); if (P.on) drawObjs(P); savePage(P); } update();
}

// ---- frappe ----
let fpT; function fpInput(P, rt, e) {
  if (e.isComposing) return; clearTimeout(fpT); const o = fpOf(P); if (!o) return; const b = fpBox(P, o); unnest(rt); if (b.L) snapRul(rt); const l = rt.lastElementChild; if (!l) return;
  if (botOf(l, rt.getBoundingClientRect().top) / E.z > b.h + 1.5 && rt.childNodes.length && (rt.children.length > 1 || !rt.querySelector('img'))) return fpFlow(P);
  if (rt.querySelector('hr.pb:not(:last-child)')) return fpFlow(P); if (fpOf(E.pages[P.i + 1])?.ct || o.ct) fpT = setTimeout(() => { if (E.pages.includes(P)) fpFlow(P); }, 500);
}
function edge(rt, end) { const s = getSelection(); if (!s.isCollapsed || !s.rangeCount) return false; const g = s.getRangeAt(0).cloneRange(); end ? g.setEnd(rt, rt.childNodes.length) : g.setStart(rt, 0); const f = g.cloneContents(); if (f.textContent.replace(/\u200b/g, '')) return false; return end ? f.querySelectorAll('p,li,h1,h2,h3').length < 2 : f.querySelectorAll('p,li,h1,h2,h3,table,img').length < 2 && !f.querySelector('table,img'); }
function fpKeys(P, rt) {
  const back = e => { if (!P.i || !fpOf(E.pages[P.i - 1]) || !edge(rt, false)) return; e.preventDefault(); const o = fpOf(P); if (!rt.textContent.trim() && rt.children.length < 2 && !o.ct) return go(-1); fpFlow(P, { join: 1 }); };
  const go = d => { const Q = E.pages[P.i + d]; if (!fpOf(Q)) return false; if (!Q.on) { Q.on = true; paintPage(Q); drawObjs(Q); } const e = fpEl(Q), g = document.createRange(); e.focus({ preventScroll: true }); g.selectNodeContents(d < 0 ? e.lastElementChild || e : e.firstElementChild || e); g.collapse(d > 0); const s = getSelection(); s.removeAllRanges(); s.addRange(g); caretIn(); return true; };
  rt.addEventListener('beforeinput', e => { if (e.inputType === 'deleteContentBackward') back(e); });
  rt.addEventListener('compositionend', () => fpInput(P, rt, {}));
  rt.addEventListener('keydown', e => { if (e.shiftKey || e.metaKey || e.ctrlKey || e.altKey) return; if (e.key === 'Backspace') back(e); else if (/^Arrow(Down|Right)$/.test(e.key) && edge(rt, true)) { if (go(1)) e.preventDefault(); } else if (/^Arrow(Up|Left)$/.test(e.key) && edge(rt, false)) { if (go(-1)) e.preventDefault(); } });
}
function fpOpen(P, pt) {
  if (!P.ok) return; if (!fpOf(P)) { const c = fpSet(P); edit(P, P.s, [{ id: uid(), k: 'text', fp: c, x: c.l, y: c.t, w: P.w - c.l - c.r, html: '' }, ...P.o]); } if (!P.on) { P.on = true; paintPage(P); drawObjs(P); }
  const e = fpEl(P); if (!e) return; focusObj(P, fpOf(P).id); if (pt) { const q = document.caretRangeFromPoint?.(pt.clientX, pt.clientY); if (q && e.contains(q.startContainer) && q.startContainer !== e) { const s = getSelection(); s.removeAllRanges(); s.addRange(q); } } if (!$('mpan').hidden) marginPanel(true);
}

// ---- marges et lignes ----
const pgText = () => { const a = document.activeElement?.closest?.('.ov')?.P; return a && fpOf(a) ? a : pageNow(); };
const isDoc = () => E.d.kind === 'doc';
const mget = () => { if (isDoc()) { const m = E.d.set; return { t: m.mt, r: m.mr, b: m.mb, l: m.ml, rul: docRul(E.d) }; } const P = pgText(); return fpOf(P)?.fp || fpSet(P); };
function mset(p, quiet) {
  if (isDoc()) { const m = E.d.set, k = { t: 'mt', r: 'mr', b: 'mb', l: 'ml', rul: 'rul' }; for (const q in p) if (k[q]) m[k[q]] = p[q]; docDress(); $('fbox').querySelectorAll(':scope>s').forEach(x => x.remove()); layout(); paginate(); touchDoc(); }
  else { const P = pgText(); E.d.fp = { ...(E.d.fp || {}), ...p }; touchDoc(); if (fpOf(P)) fpFlow(P, { set: p }); }
  if (!quiet) marginPanel(true); guides();
}
const docRul = d => d.set.rul ?? (/^(ligne|fin|seyes|cornell)/.test(d.paper || '') ? 1 : 0);
function docDress() {
  const d = E.d, m = d.set, ed = $('ed'), r = docRul(d) && ruleOf(d.paper || 'blanc'), L = r ? lineStep(r, docRul(d)) : 0; if (L) m.mt = snapTop(r, L, m.mt); ed.classList.toggle('rul', !!L); ed.style.setProperty('--rl', (L || 24) + 'px');
  const dk = lum(ppaper()[1]) < .2; ed.classList.toggle('dk', dk); ed.style.color = dk ? '#f2f2f2' : '#111'; $('flow').style.padding = `${m.mt}px ${m.mr}px 0 ${m.ml}px`;
}
const cm = v => (v / CM).toFixed(1).replace('.', ',') + ' cm';
function marginPanel(v = $('mpan').hidden) {
  const p = $('mpan'); p.hidden = !v; $('bmarg')?.classList.toggle('on', v); if (!v) { guides(); return; } if (!$('find').hidden) toggleFind(false);
  const c = mget(), doc = isDoc(), P = pgText(), r = ruleOf(doc ? E.d.paper || 'blanc' : ppaper(P.m)[0]), st = (l, k, max) => h('div', { class: 'ln stp' }, l, h('span', {}, keep(h('button', { 'aria-label': 'Réduire ' + l, onclick: () => mset({ [k]: Math.max(0, (Math.round(c[k] / CM * 2) - 1) / 2 * CM) }) }, '−')), h('output', {}, cm(c[k])), keep(h('button', { 'aria-label': 'Augmenter ' + l, onclick: () => mset({ [k]: Math.min(max, (Math.round(c[k] / CM * 2) + 1) / 2 * CM) }) }, '+'))));
  const near5 = (x, y) => Math.abs(x - y) < 6, same = q => near5(c.l, q) && near5(c.r, q) && (near5(c.b, q)), sg = (o, val, f) => { const s = seg(o, val, f); s.querySelectorAll('button').forEach(keep); return s; }, pre = [48, 84, 120].find(same);
  p.replaceChildren(...[h('header', {}, h('b', {}, 'Marges et lignes'), keep(btn('close', 'Fermer les marges', () => marginPanel(false)))),
    sg([[48, 'Étroites'], [84, 'Normales'], [120, 'Larges'], ...(r?.x && !doc ? [['p', 'Du papier']] : [])], pre ?? (r?.x && near5(c.l, r.x + 12) ? 'p' : null), q => mset(q === 'p' ? { l: r.x + 12, r: 48, t: 84, b: 72 } : { l: q, r: q, t: q, b: q })),
    st('Gauche', 'l', P.w / 2 - 60), st('Droite', 'r', P.w / 2 - 60), st('Haut', 't', P.h / 2 - 60), st('Bas', 'b', P.h / 2 - 60),
    r ? h('div', {}, h('h3', {}, 'Lignes du papier'), sg([[0, 'Ignorer'], [1, 'Chaque ligne'], [2, 'Une sur deux']], c.rul || 0, q => mset({ rul: q }))) : null,
    doc || c.rul && r ? null : h('div', {}, h('h3', {}, 'Interligne'), sg([[1.2, 'Simple'], [1.45, '1,15'], [1.8, '1,5'], [2.4, 'Double']], c.lh, q => mset({ lh: q })), h('h3', {}, 'Entre les paragraphes'), sg([[0, 'Aucun'], [9, 'Petit'], [18, 'Grand']], c.ps, q => mset({ ps: q }))),
    doc ? null : h('div', {}, h('h3', {}, 'Première ligne'), sg([[0, 'Sans retrait'], [CM, 'Retrait de 1 cm']], c.ti ? CM : 0, q => mset({ ti: q }))),
    h('div', { class: 'acts', style: 'margin-top:14px' }, doc ? h('button', { class: 'btn g', onclick: () => { marginPanel(false); pageSetup(); } }, 'Format et en-têtes') : h('button', { class: 'btn g', onclick: fpAll }, 'Appliquer à tout le cahier'))].filter(Boolean)); guides();
}
async function fpAll() { const k = E.k, c = mget(); await Promise.all(E.pages.map(load)); if (E.k !== k) return; E.d.fp = { ...c }; touchDoc(); for (const id of E.pages.map(p => p.id)) { const P = E.pages.find(p => p.id === id); if (P && fpOf(P) && !fpOf(P).ct) fpFlow(P, { set: c }); } toast('Marges appliquées à tout le cahier'); }
// repères déplaçables au doigt ou au Pencil
function guides() {
  $('gd')?.remove(); if (!E.d || $('mpan').hidden || E.tool !== 'text') return; const P = pgText(), c = mget(), v = view(), hy = clamp(v[1] + v[3] * .84 - P.y, c.t + 20, P.h - c.b - 20), hx = clamp(P.w * .3, c.l + 40, P.w - c.r - 40), g = h('div', { id: 'gd', style: `left:${P.x}px;top:${P.y}px;width:${P.w}px;height:${P.h}px` });
  const pos = (e, k, val) => { e.style[{ l: 'left', r: 'right', t: 'top', b: 'bottom' }[k]] = val + 'px'; };
  for (const [k, l] of [['l', 'gauche'], ['r', 'droite'], ['t', 'haut'], ['b', 'bas']]) {
    const V = k === 'l' || k === 'r', e = h('div', { class: 'gl ' + (V ? 'v' : 'o') }, h('div', { class: 'h', role: 'slider', 'aria-label': 'Marge ' + l, 'aria-valuetext': cm(c[k]), style: V ? `top:${hy}px;left:0` : `left:${hx}px;top:0` }, h('i', {}))); pos(e, k, c[k]);
    e.firstChild.addEventListener('pointerdown', ev => {
      ev.preventDefault(); ev.stopPropagation(); const q = e.firstChild; q.setPointerCapture(ev.pointerId); const x0 = ev.clientX, y0 = ev.clientY; let n = c[k]; const t = $('zoomtag');
      const mv = m => { const d = V ? (m.clientX - x0) / E.z * (k === 'l' ? 1 : -1) : (m.clientY - y0) / E.z * (k === 't' ? 1 : -1); n = clamp(Math.round((c[k] + d) / CM * 10) / 10 * CM, 0, (V ? P.w : P.h) / 2 - 60); pos(e, k, n); t.textContent = cm(n); t.classList.add('on'); };
      const up = () => { q.removeEventListener('pointermove', mv); t.classList.remove('on'); if (n !== c[k]) mset({ [k]: n }); }; q.addEventListener('pointermove', mv); q.addEventListener('pointerup', up, { once: true }); q.addEventListener('pointercancel', up, { once: true });
    }); g.append(e);
  } world.append(g);
}
