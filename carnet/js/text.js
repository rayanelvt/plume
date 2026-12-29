// Texte : nettoyage, pagination du document, commandes de mise en forme, dessin du texte sur canevas.
const OKT = new Set('P DIV H1 H2 H3 BR B STRONG I EM U S STRIKE DEL SUB SUP SPAN A UL OL LI TABLE TBODY THEAD TR TD TH IMG HR BLOCKQUOTE PRE CODE'.split(' '));
const OKS = ['color', 'background-color', 'font-size', 'font-family', 'font-weight', 'font-style', 'text-decoration-line', 'text-decoration', 'text-align', 'line-height', 'margin-left', 'margin-top', 'margin-bottom', 'text-indent', 'width'];
const OKC = new Set(['pb', 'ck', 'toc', 'nts', 'ti', 'st', 'cnt']);
function sanitize(html, plain) {
  const d = new DOMParser().parseFromString('<body>' + html, 'text/html'), out = document.createElement('div');
  const go = (n, to) => {
    for (const c of n.childNodes) {
      if (c.nodeType === 3) { to.append(c.data.replace(/[\n\t]+/g, n.nodeName === 'PRE' ? '\n' : ' ')); continue; }
      if (c.nodeType !== 1) continue;
      let t = c.nodeName; if (/^(STYLE|SCRIPT|HEAD|TITLE|META|LINK|SVG|MATH|TEMPLATE|OBJECT|IFRAME)$/i.test(t)) continue;
      if (/^H[4-6]$/.test(t)) t = 'H3';
      if (!OKT.has(t) && t !== 'FONT') { go(c, to); continue; }
      const e = document.createElement(t === 'FONT' ? 'span' : t);
      if (t === 'IMG') { const a = c.getAttribute('data-a'), s = c.getAttribute('src') || ''; if (/^a_\w+$/.test(a || '')) e.dataset.a = a; else if (/^data:image\/(png|jpe?g|gif|webp);/.test(s)) e.src = s; else continue; if (/^plume-encre-\d+$/.test(c.alt)) e.alt = c.alt; }
      if (t === 'A') { const u = c.getAttribute('href') || ''; if (/^(https?:|mailto:|#)/i.test(u)) e.setAttribute('href', u); }
      for (const k of OKS) { const v = c.style.getPropertyValue(k); if (v && !/url|expression/i.test(v) && !(plain && /font-family|line-height|margin|^color|background/.test(k))) e.style.setProperty(k, v); }
      if (t === 'FONT') { if (c.color) e.style.color = c.color; if (c.face) e.style.fontFamily = c.face; }
      for (const k of c.classList) if (OKC.has(k)) e.classList.add(k);
      if (c.hasAttribute('data-on')) e.dataset.on = '';
      for (const k of ['colspan', 'rowspan', 'start']) if (+c.getAttribute(k) > 0) e.setAttribute(k, +c.getAttribute(k));
      if (e.classList.contains('toc')) e.contentEditable = 'false';
      go(c, e); to.append(e);
    }
  };
  go(d.body, out); return out;
}
async function hydrate(root, owner) {
  for (const i of root.querySelectorAll('img')) {
    if (i.dataset.a) { if (!i.src) { const u = await assetURL(i.dataset.a, owner); if (u) i.src = u; } }
    else if (i.src.startsWith('data:')) { const [m, b] = i.src.split(','), a = Uint8Array.from(atob(b), c => c.charCodeAt(0)), bl = new Blob([a], { type: m.slice(5, m.indexOf(';')) }); i.dataset.a = await addAsset(bl, owner); i.src = URL.createObjectURL(bl); }
    if (!i.complete) await new Promise(r => { i.onload = i.onerror = r; setTimeout(r, 4000); }); if (i.naturalWidth && i.dataset.a) IMGD[i.dataset.a] = [i.naturalWidth, i.naturalHeight];
  }
}
function cleanHTML(el) { const c = el.cloneNode(true); c.querySelectorAll('img[data-a]').forEach(i => i.removeAttribute('src')); c.querySelectorAll('hr.pb').forEach(i => i.removeAttribute('style')); c.querySelectorAll('[style*="--fs"]').forEach(i => { i.style.removeProperty('--fs'); if (!i.getAttribute('style')) i.removeAttribute('style'); }); return c.innerHTML.replace(/\u200b/g, ''); }

// ---- pagination ----
// Des blocs flottants pleine largeur occupent marges et intervalles : chaque ligne saute d'elle-même à la page suivante.
function paginate() {
  const d = E.d; if (!d || d.kind !== 'doc') return;
  const m = d.set, [W, H] = E.size, BH = H - m.mt - m.mb, G = E.gap, SK = m.mb + G + m.mt, ed = $('ed'), bx = $('fbox'); if (ed.classList.contains('rul')) snapRul(ed);
  for (const t of ed.querySelectorAll('table')) { if (t.offsetHeight > BH && t.rows.length > 1) { let k = 1; const y = t.getBoundingClientRect().top; while (k < t.rows.length && (t.rows[k].getBoundingClientRect().bottom - y) / E.z < BH - 20) k++; const n = t.cloneNode(false), b = document.createElement('tbody'); [...t.rows].slice(k).forEach(r => b.append(r)); n.append(b); t.after(n); } }
  let N = Math.max(1, E.minPages());
  for (let it = 0; it < 400; it++) {
    const have = bx.querySelectorAll(':scope>s').length / 2;
    for (let i = have; i < N; i++) { ed.before(h('s', { style: `height:${BH}px`, contenteditable: 'false' }), h('s', { class: 'g', style: `height:${SK}px`, contenteditable: 'false' })); }
    if (have > N) [...bx.querySelectorAll(':scope>s')].slice(N * 2).forEach(x => x.remove());
    const top = ed.getBoundingClientRect().top;
    for (const b of ed.querySelectorAll('hr.pb')) { b.style.height = '1px'; const y = (b.getBoundingClientRect().top - top) / E.z, pg = Math.floor(y / (H + G)); b.style.height = Math.max(1, (pg + 1) * (H + G) - y) + 'px'; }
    const l = ed.lastElementChild, bot = l ? (l.getBoundingClientRect().bottom - top) / E.z : 0;
    const need = Math.max(E.minPages(), Math.floor(Math.max(0, bot - 1) / (H + G)) + 1);
    if (need <= N) { if (need < N) { N = need; [...bx.querySelectorAll(':scope>s')].slice(N * 2).forEach(x => x.remove()); } break; }
    N = need;
  }
  ed.style.minHeight = (N * (H + G) - G - m.mt - m.mb) + 'px';
  E.setPages(N);
}
let pgT; const repaginate = () => { cancelAnimationFrame(pgT); pgT = requestAnimationFrame(paginate); };

// ---- sélection et commandes ----
let svR = null;
const edOf = n => (n?.nodeType === 1 ? n : n?.parentElement)?.closest('.rt[contenteditable=true]');
document.addEventListener('selectionchange', () => { const s = getSelection(); if (s.rangeCount && edOf(s.anchorNode)) { svR = s.getRangeAt(0).cloneRange(); ribState(); } });
function curEd() { return svR && edOf(svR.startContainer); }
function restore() {
  let e = curEd(); if (!e || !e.isConnected) { if (E.d?.kind !== 'doc') return null; e = $('ed'); svR = document.createRange(); svR.selectNodeContents(e); svR.collapse(false); }
  if (document.activeElement !== e) e.focus({ preventScroll: true }); const s = getSelection(); s.removeAllRanges(); s.addRange(svR); return e;
}
function changed(e) { e.dispatchEvent(new Event('input', { bubbles: true })); }
function ex(c, v) {
  if (/^(in|out)dent$/.test(c)) { const n = curEd() && svR.startContainer, b = (n?.nodeType === 1 ? n : n?.parentElement)?.closest('li,blockquote'); if (n && !b) return setBlock(x => { const m = Math.max(0, (parseFloat(x.style.marginLeft) || 0) + (c === 'indent' ? 38 : -38)); x.style.marginLeft = m ? m + 'px' : ''; }); } const e = restore(); if (!e) return toast('Touche la page pour placer du texte'); document.execCommand('styleWithCSS', false, true); document.execCommand(c, false, v); changed(e); ribState(); }
function blocks(e) {
  const r = getSelection().getRangeAt(0), o = [...e.querySelectorAll('p,h1,h2,h3,li,blockquote,pre,td,th,div:not(.toc)')].filter(b => r.intersectsNode(b) && !b.querySelector('p,h1,h2,h3,li,div'));
  return o;
}
function setBlock(fn) { const e = restore(); if (!e) return; let b = blocks(e); if (!b.length) { document.execCommand('formatBlock', false, 'p'); b = blocks(e); } b.forEach(fn); changed(e); }
function setSize(px) {
  const e = restore(); if (!e) return; const q = getSelection();
  if (q.isCollapsed) {   // sans sélection : la taille vaut pour la suite de la frappe
    const s = h('span', { style: `font-size:${px}px` }, '\u200b'), g = q.getRangeAt(0); if (g.startContainer.nodeType === 1 && g.startContainer.childNodes[g.startOffset]?.nodeName === 'BR') g.startContainer.childNodes[g.startOffset].remove(); g.insertNode(s); q.collapse(s.firstChild, 1); svR = q.getRangeAt(0).cloneRange(); ribState(); return;
  }
  document.execCommand('styleWithCSS', false, false); document.execCommand('fontSize', false, 7);
  e.querySelectorAll('font[size="7"]').forEach(f => { const s = h('span', { style: `font-size:${px}px` }); s.append(...f.childNodes); s.querySelectorAll('[style]').forEach(x => x.style.fontSize = ''); f.replaceWith(s); const r = getSelection(); if (r.isCollapsed) r.collapse(s, s.childNodes.length); else svR && 0; });
  if (e.querySelector('font')) e.querySelectorAll('font').forEach(f => f.replaceWith(...f.childNodes));
  changed(e); ribState();
}
const STY = [['p', 'Normal'], ['ti', 'Titre du document'], ['st', 'Sous-titre'], ['h1', 'Titre 1'], ['h2', 'Titre 2'], ['h3', 'Titre 3'], ['blockquote', 'Citation'], ['pre', 'Code']];
function setStyle(k) {
  const e = restore(); if (!e) return; document.execCommand('formatBlock', false, k === 'ti' ? 'h1' : k === 'st' ? 'p' : k);
  for (const b of blocks(e)) { b.classList.remove('ti', 'st'); if (k === 'ti' || k === 'st') b.classList.add(k); if (/^h|ti/.test(k)) b.querySelectorAll('span').forEach(s => s.style.fontSize = ''); } changed(e); ribState();
}
const FONTS = [['Système', '-apple-system, sans-serif'], ['New York', 'ui-serif, "New York", Georgia, serif'], ['Arrondie', 'ui-rounded, "SF Pro Rounded", sans-serif'], ['Arial', 'Arial, sans-serif'], ['Helvetica Neue', '"Helvetica Neue", Helvetica, sans-serif'], ['Times New Roman', '"Times New Roman", Times, serif'], ['Georgia', 'Georgia, serif'], ['Palatino', 'Palatino, serif'], ['Baskerville', 'Baskerville, serif'], ['Didot', 'Didot, serif'], ['Avenir Next', '"Avenir Next", sans-serif'], ['Futura', 'Futura, sans-serif'], ['Verdana', 'Verdana, sans-serif'], ['Courier New', '"Courier New", monospace'], ['Menlo', 'Menlo, monospace'], ['Noteworthy', 'Noteworthy, cursive'], ['Bradley Hand', '"Bradley Hand", cursive'], ['Marker Felt', '"Marker Felt", fantasy']];
const SZ = [11, 12, 13, 14, 16, 18, 20, 24, 28, 32, 40, 48, 64];   // px affichés en points (×0,75)
const pt = px => +(px * .75).toFixed(1);
function insertHTML(html) { const e = restore(); if (!e) return toast('Touche la page pour placer du texte'); document.execCommand('insertHTML', false, html); changed(e); }
function insertBlock(node, after = true) {
  const e = restore(); if (!e) return toast('Touche la page pour placer du texte'); let n = getSelection().anchorNode; while (n && n.parentNode !== e) n = n === e ? null : n.parentNode;
  if (n) { n.after(node); if (n.textContent === '' && /^(P|DIV)$/.test(n.nodeName) && !n.querySelector('img')) n.remove(); } else e.append(node);
  if (after && !node.nextElementSibling) node.after(h('p', {}, h('br')));
  const t = node.querySelector?.('td,th') || node.nextElementSibling; if (t) { const s = getSelection(); s.collapse(t, 0); svR = s.getRangeAt(0).cloneRange(); } changed(e);
}
const cellNow = () => { const s = getSelection(); return s.rangeCount && (s.anchorNode.nodeType === 1 ? s.anchorNode : s.anchorNode.parentElement)?.closest('td,th'); };
function tableOp(o) {
  const e = restore(), c = cellNow(); if (!c) return; const r = c.parentNode, t = c.closest('table'), i = c.cellIndex; const nr = () => { const x = r.cloneNode(true); x.querySelectorAll('td,th').forEach(y => { y.innerHTML = '<br>'; if (y.nodeName === 'TH') { y.replaceWith(h('td', {}, h('br'))); } }); return x; };
  if (o === 'r+') r.after(nr()); if (o === 'r^') r.before(nr());
  if (o === 'c+') [...t.rows].forEach(x => x.cells[i]?.after(h(x.cells[i].nodeName, {}, h('br'))));
  if (o === 'r-') t.rows.length > 1 ? r.remove() : t.remove(); if (o === 'c-') r.cells.length > 1 ? [...t.rows].forEach(x => x.cells[i]?.remove()) : t.remove();
  if (o === 't-') t.remove();
  if (o === 'th') [...t.rows[0].cells].forEach(x => { const n = h(x.nodeName === 'TH' ? 'td' : 'th', {}); n.append(...x.childNodes); x.replaceWith(n); });
  if (o.startsWith?.('#')) c.style.backgroundColor = o === '#' ? '' : o;
  changed(e);
}
let painter = null;
function curStyle() { const s = getSelection(); if (!s.rangeCount) return null; const n = s.anchorNode.nodeType === 1 ? (s.anchorNode.childNodes[s.anchorOffset] || s.anchorNode) : s.anchorNode.parentElement; return getComputedStyle(n.nodeType === 1 ? n : n.parentElement); }
function applyPainter() { const p = painter; painter = null; const r = getSelection(); if (r.isCollapsed) return; const e = restore(), g = r.getRangeAt(0), sp = h('span', { style: { color: p.color, fontFamily: p.fontFamily, fontSize: p.fontSize, fontWeight: p.fontWeight, fontStyle: p.fontStyle, backgroundColor: p.backgroundColor === 'rgba(0, 0, 0, 0)' ? '' : p.backgroundColor } }); sp.textContent = g.toString(); insertHTML(sp.outerHTML); changed(e); }
function heads() { return [...$('ed').querySelectorAll('h1,h2,h3')].filter(x => x.textContent.trim() && !x.classList.contains('ti')); }
const pageOfEl = x => Math.floor((x.getBoundingClientRect().top - $('world').getBoundingClientRect().top) / E.z / (E.size[1] + E.gap));
function buildToc(t) { t.replaceChildren(h('p', {}, h('b', {}, 'Sommaire')), ...heads().map(x => h('p', { style: `margin-left:${(+x.nodeName[1] - 1) * 18}px` }, h('span', {}, x.textContent.trim()), h('span', {}, String(pageOfEl(x) + 1))))); }
function insertToc() { let t = $('ed').querySelector('.toc'); if (!t) { t = h('div', { class: 'toc', contenteditable: 'false' }); insertBlock(t); } buildToc(t); paginate(); buildToc(t); changed($('ed')); }
function addNote() {
  const e = $('ed'); if (!restore()) return; const id = 'x' + uid(); insertHTML(`<sup><a href="#${id}">0</a></sup>&nbsp;`);
  let l = e.querySelector('ol.nts'); if (!l) { l = h('ol', { class: 'nts' }); e.append(l); }
  const as = [...e.querySelectorAll('sup a[href^="#x"]')]; const i = as.findIndex(a => a.getAttribute('href') === '#' + id); const li = h('li', {}, 'Note'); l.insertBefore(li, l.children[i] || null);
  as.forEach((a, k) => a.textContent = k + 1); const r = document.createRange(); r.selectNodeContents(li); svR = r; restore(); li.scrollIntoView({ block: 'center' }); changed(e);
}
// raccourcis à la frappe : « # », « - », « 1. », « [] », « > »
function autoFmt(e) {
  const s = getSelection(), n = s.anchorNode; if (!s.isCollapsed || n?.nodeType !== 3) return; const b = n.parentElement.closest('p,div,li,h1,h2,h3'); if (!b || b === e || /LI|H/.test(b.nodeName)) return;
  const m = /^(#{1,3}|-|\*|1\.|\[\]|>)[\s\u00a0]$/.exec(b.textContent); if (!m) return;
  b.innerHTML = '<br>'; s.collapse(b, 0); const k = m[1];
  if (k[0] === '#') document.execCommand('formatBlock', false, 'h' + k.length); else if (k === '1.') document.execCommand('insertOrderedList'); else if (k === '>') document.execCommand('formatBlock', false, 'blockquote'); else { document.execCommand('insertUnorderedList'); if (k === '[]') { const x = getSelection().anchorNode; (x.nodeType === 1 ? x : x.parentElement).closest('ul')?.classList.add('ck'); } }
}
function wire(el, owner) {   // événements communs au corps et aux blocs de texte
  el.addEventListener('beforeinput', e => { if (e.inputType === 'historyUndo') { e.preventDefault(); undo(); } if (e.inputType === 'historyRedo') { e.preventDefault(); redo(); } });
  el.addEventListener('input', e => { if (e.inputType === 'insertText' && /\s/.test(e.data || '')) autoFmt(el); });
  el.addEventListener('paste', async e => {
    e.preventDefault(); const f = [...e.clipboardData.files].find(x => x.type.startsWith('image/')); restore();
    if (f && !e.clipboardData.getData('text/html')) { await insertImgText(f); return; }
    const t = e.clipboardData.getData('text/html'); if (t) { const c = sanitize(t, true); insertHTML(c.innerHTML); await hydrate(el, owner); changed(el); } else document.execCommand('insertText', false, e.clipboardData.getData('text/plain'));
  });
  el.addEventListener('click', e => { const li = e.target.closest?.('ul.ck>li'); if (li && e.target === li) { const r = li.getBoundingClientRect(); if ((e.clientX - r.left) / E.z < 2) { li.toggleAttribute('data-on'); changed(el); return; } } const a = e.target.closest?.('a'); if (a && (E.tool !== 'text')) { e.preventDefault(); openLink(a.getAttribute('href')); } });
  el.addEventListener('keydown', e => { if (e.key === 'Tab') { e.preventDefault(); const c = cellNow(); if (c && layTable(c)?.matches('.cols')) { const n = c[e.shiftKey ? 'previousElementSibling' : 'nextElementSibling']; if (n) { caretTo(n.querySelector('p') || n); return; } } if (c && !layTable(c)) { const cs = [...c.closest('table').querySelectorAll('td,th')], n = cs[cs.indexOf(c) + (e.shiftKey ? -1 : 1)]; if (n) getSelection().collapse(n, 0); else if (!e.shiftKey) { tableOp('r+'); } } else ex(e.shiftKey ? 'outdent' : 'indent'); } });
}
async function insertImgText(f) { const o = E.d, b = await shrink(f), k = await addAsset(b, o), u = await assetURL(k, o); insertHTML(`<img data-a="${k}" src="${u}">`); setTimeout(repaginate, 200); }
function openLink(u) { if (/^https?:|^mailto:/.test(u || '')) h('a', { href: u, target: '_blank', rel: 'noopener' }).click(); }

// ---- dessin du texte sur canevas (vignettes, PDF, impression) ----
const okBg = c => c && c !== 'transparent' && !/, 0\)$/.test(c);
function paintDom(ctx, root, ref, z, y0, y1, words) {
  const mctx = ctx, asc = new Map();
  const R = r => [(r.left - ref.left) / z, (r.top - ref.top) / z, r.width / z, r.height / z];
  const vis = (y, hh) => y + hh > y0 && y < y1;
  const go = el => {
    const b = R(el.getBoundingClientRect()); if (!vis(b[1], b[3]) && b[3]) return;
    const cs = getComputedStyle(el), N = el.nodeName;
    if (cs.display === 'none') return;
    if (N === 'IMG') { if (el.complete && el.naturalWidth) ctx.drawImage(el, b[0], b[1], b[2], b[3]); return; }
    if (N === 'HR') { if (!el.classList.contains('pb')) { ctx.strokeStyle = '#b5b5bc'; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.moveTo(b[0], b[1]); ctx.lineTo(b[0] + b[2], b[1]); ctx.stroke(); } return; }
    if (okBg(cs.backgroundColor)) { ctx.fillStyle = cs.backgroundColor; for (const r of cs.display === 'inline' ? el.getClientRects() : [el.getBoundingClientRect()]) ctx.fillRect(...R(r)); }
    if (N === 'TD' && el.closest('.enc')) { ctx.fillStyle = cs.borderLeftColor; ctx.fillRect(b[0], b[1], 5, b[3]); } else if (N === 'TD' && el.closest('.cols')) { } else if (/^T[DH]$/.test(N) || el.classList.contains('toc')) { ctx.strokeStyle = '#9a9aa2'; ctx.lineWidth = 1; ctx.strokeRect(...b); }
    if (N === 'BLOCKQUOTE') { ctx.fillStyle = '#b9bcc4'; ctx.fillRect(b[0], Math.max(b[1], y0), 4, Math.min(b[1] + b[3], y1) - Math.max(b[1], y0)); }
    if (N === 'LI') {
      const fs = parseFloat(cs.fontSize), rg = document.createRange(); rg.selectNodeContents(el); const f = rg.getClientRects()[0], q = f ? R(f) : b, my = q[1] + q[3] / 2;
      if (vis(q[1], q[3]) && !el.classList.contains('cnt')) { ctx.fillStyle = cs.color; if (el.parentNode.classList.contains('ck')) { ctx.strokeStyle = '#8a8a90'; ctx.lineWidth = 1.6; ctx.beginPath(); ctx.arc(b[0] - fs, my, fs * .48, 0, 7); if ('on' in el.dataset) { ctx.fillStyle = '#0a84ff'; ctx.fill(); ctx.strokeStyle = '#fff'; ctx.beginPath(); ctx.moveTo(b[0] - fs * 1.22, my); ctx.lineTo(b[0] - fs * 1.05, my + fs * .18); ctx.lineTo(b[0] - fs * .76, my - fs * .2); } ctx.stroke(); } else if (el.parentNode.nodeName === 'OL') { ctx.font = `${fs}px ${cs.fontFamily}`; ctx.textAlign = 'right'; ctx.textBaseline = 'middle'; ctx.fillText([...el.parentNode.children].indexOf(el) + (el.parentNode.start || 1) + '.', b[0] - 6, my); ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic'; } else { ctx.beginPath(); ctx.arc(b[0] - fs * .7, my, fs * .17, 0, 7); ctx.fill(); } }
    }
    for (const c of el.childNodes) {
      if (c.nodeType === 1) go(c);
      else if (c.nodeType === 3 && c.data.trim()) {
        const font = `${cs.fontStyle} ${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`; mctx.font = font; if (!asc.has(font)) { const m = mctx.measureText('Hg'); asc.set(font, [m.fontBoundingBoxAscent, m.fontBoundingBoxDescent]); } const [A, D] = asc.get(font);
        let un = false, st = false; for (let p = el; p && p !== root.parentNode; p = p.parentNode) { const t = getComputedStyle(p).textDecorationLine; un ||= t.includes('underline'); st ||= t.includes('line-through'); }
        const rg = document.createRange(); ctx.fillStyle = cs.color;
        for (const m of c.data.matchAll(/\S+/g)) {
          rg.setStart(c, m.index); rg.setEnd(c, m.index + m[0].length); const rs = rg.getClientRects(); let parts = [[m[0], rs[0]]];
          if (rs.length > 1) { parts = []; let from = m.index; for (let i = m.index + 1; i <= m.index + m[0].length; i++) { rg.setStart(c, from); rg.setEnd(c, i); if (rg.getClientRects().length > 1) { rg.setEnd(c, i - 1); parts.push([c.data.slice(from, i - 1), rg.getBoundingClientRect()]); from = i - 1; } } rg.setStart(c, from); rg.setEnd(c, m.index + m[0].length); parts.push([c.data.slice(from, m.index + m[0].length), rg.getBoundingClientRect()]); }
          for (const [w, r0] of parts) { if (!r0) continue; const r = R(r0); if (r[1] + r[3] / 2 < y0 || r[1] + r[3] / 2 > y1) continue; const y = r[1] + (r[3] - A - D) / 2 + A; ctx.fillText(w, r[0], y); const fs = parseFloat(cs.fontSize); if (un) ctx.fillRect(r[0], y + fs * .12, r[2] + (un ? fs * .2 : 0), Math.max(1, fs / 15)); if (st) ctx.fillRect(r[0], y - fs * .28, r[2] + fs * .2, Math.max(1, fs / 15)); words?.push([w, r[0], y, fs]); }
        }
      }
    }
  };
  go(root);
}
