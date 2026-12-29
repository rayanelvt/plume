// Bibliothèque : rubriques, dossiers imbriqués, étiquettes, grille ou liste, sélection multiple, glisser-déposer, recherche dans tout le contenu.
let view0 = 'all', query = '', picked = null, qRes = null;   // picked : Set des documents choisis, ou null hors sélection
const COV = ['#0b3d91', '#d8412f', '#1b6b3a', '#f2c230', '#7b4bb3', '#c2185b', '#00838f', '#f28c28', '#2c2c2e', '#8b5e3c', '#f4b6c8', '#bfe3f5'];
const alive = () => [...DB.docs].filter(([, d]) => !d.del);
const folds = () => [...DB.folders].filter(([, f]) => !f.del).sort((a, b) => a[1].t.localeCompare(b[1].t, 'fr', { numeric: true }));
const fold = k => { const f = DB.folders.get(k); return f && !f.del ? f : null; };
const parentOf = k => { const p = fold(k)?.p; return p && fold(p) ? p : ''; };
const subs = p => folds().filter(([k]) => parentOf(k) === p);
const under = k => [k, ...subs(k).flatMap(([q]) => under(q))];   // le dossier et tout ce qu'il contient
const tagsAll = () => [...new Set(alive().filter(([, d]) => !d.bin).flatMap(([, d]) => d.tg || []))].sort((a, b) => a.localeCompare(b, 'fr'));
const typeOf = d => d.kind === 'doc' ? 'Document' : d.pv ? 'PDF' : 'Cahier';
const inFolder = () => fold(view0) ? view0 : '';
const PLACES = { all: 'Documents', rec: 'Récents', fav: 'Favoris', arc: 'Archives', bin: 'Corbeille' };
const APPS = {};   // autres rubriques (étude, planning…) : clé → {t, i, draw(g), n()}

function renderLib() {
  if (!$('edt').hidden) return; applyBar(); if (!PLACES[view0] && !APPS[view0] && !fold(view0) && !view0.startsWith('#')) view0 = 'all'; libBar();
  const l = alive().filter(([, d]) => !d.bin), n = f => l.filter(([, d]) => f(d)).length, go = k => { view0 = k; query = ''; if ($('libq')) $('libq').value = ''; qRes = null; picked = null; renderLib(); $('grid').scrollTop = 0; };
  const it = (k, i, t, c, lv = 0) => h('button', { class: view0 === k ? 'on' : '', 'aria-label': t, 'data-k': k, style: lv ? `padding-left:${11 + lv * 16}px` : '', onclick: () => go(k) }, i.length < 14 && ICONS[i] ? ic(i) : h('span', { class: 'emo' }, i), h('span', {}, t), h('small', {}, c || ''));
  const tree = (p, lv) => subs(p).flatMap(([k, f]) => { const b = it(k, f.e || 'folder', f.t, n(d => d.fo === k && !d.ar), Math.min(lv, 4)); if (!f.e) b.firstChild.style.color = f.c || ''; const kids = subs(k).length; if (kids) b.append(h('span', { class: 'tw', role: 'button', 'aria-label': S.shut?.[k] ? 'Déplier' : 'Replier', onclick: e => { e.stopPropagation(); (S.shut ||= {})[k] = S.shut[k] ? 0 : 1; saveS(); renderLib(); } }, ic(S.shut?.[k] ? 'right' : 'down'))); return [b, ...(S.shut?.[k] ? [] : tree(k, lv + 1))]; });
  $('libnav').replaceChildren(it('all', 'home', 'Documents', n(d => !d.ar)), it('rec', 'clock', 'Récents'), it('fav', 'star', 'Favoris', n(d => d.fav)), ...Object.entries(APPS).map(([k, a]) => it(k, a.i, a.t, a.n?.())), h('h2', {}, 'Dossiers'), ...tree('', 0), h('button', { onclick: () => newFolder('') }, ic('plus'), h('span', {}, 'Nouveau dossier')),
    ...(tagsAll().length ? [h('h2', {}, 'Étiquettes'), ...tagsAll().map(t => it('#' + t, 'tag', t, n(d => d.tg?.includes(t))))] : []), h('h2', {}, 'Rangement'), it('arc', 'archive', 'Archives', n(d => d.ar)), it('bin', 'trash', 'Corbeille', alive().length - l.length));
  renderGrid();
}
function libBar() {
  const bar = $('libbar'); if (bar.firstChild) return; const q = h('input', { id: 'libq', type: 'search', placeholder: 'Rechercher partout', 'aria-label': 'Rechercher', oninput: e => { query = e.target.value; clearTimeout(q.t); if (APPS[view0]) { view0 = 'all'; renderLib(); } q.t = setTimeout(searchAll, 180); } });
  bar.append(h('div', { class: 'row' }, h('h1', {}, 'Plume Carnet'), h('div', { class: 'sp' }), h('label', { class: 'srch' }, ic('search'), q), btn('sort', 'Trier et afficher', e => sortMenu(e.currentTarget)), btn('ckall', 'Sélectionner', () => { picked = picked ? null : new Set(); if (APPS[view0]) view0 = 'all'; renderLib(); }), btn('more', 'Plus', e => libMenu(e.currentTarget)), btn('plus', 'Nouveau', e => newMenu(e.currentTarget))));
}
function sortMenu(a) {
  const st = (k, v) => () => { S[k] = v; saveS(); renderGrid(); };
  menu(a, [h('h3', {}, 'Affichage'), ['tiles', 'Grille', st('lview', 0), S.lview ? '' : 'on'], ['list', 'Liste', st('lview', 1), S.lview ? 'on' : ''], S.lview ? null : h('div', { class: 'pad' }, seg([[120, 'Petites'], [160, 'Moyennes'], [220, 'Grandes']], S.csz || 160, v => { S.csz = v; saveS(); renderGrid(); })), h('h3', {}, 'Trier par'), ...[['u', 'Modification'], ['c', 'Création'], ['t', 'Nom'], ['k', 'Type'], ['m', 'Ordre personnalisé']].map(([k, l]) => ['', l, st('sort', k), S.sort === k ? 'on' : '']), h('h3', {}, 'Montrer'), ...['', 'Cahier', 'Document', 'PDF'].map(k => ['', k ? k + 's' : 'Tous les types', st('only', k), (S.only || '') === k ? 'on' : ''])].filter(Boolean));
}
function libMenu(a) { menu(a, [['settings', 'Réglages', () => settingsHub()], ['palette', 'Couleur de la barre du haut', () => barMenu(a)], ...(caps.ai ? ['-', ['spark', 'Chercher par le sens…', askLib], ['folder', 'Proposer un rangement…', tidyLib]] : []), '-', ['download', 'Sauvegarder toute la bibliothèque', () => exportSafe(() => backup(alive().map(x => x[0])))], ['upload', 'Restaurer une sauvegarde', () => pickFile('.json,application/json', f => restoreFile(f[0]))]]); }

// ---- contenu ----
function docsIn(v = view0) {
  const T = v[0] === '#' ? v.slice(1) : null; let l = alive().filter(([, d]) => v === 'bin' ? d.bin : !d.bin && (v === 'arc' ? d.ar : !d.ar && (v === 'fav' ? d.fav : T ? d.tg?.includes(T) : v === 'all' || v === 'rec' || d.fo === v))); if (S.only) l = l.filter(([, d]) => typeOf(d) === S.only);
  const so = v === 'rec' ? 'u' : S.sort, nm = (a, b) => a.title.localeCompare(b.title, 'fr', { numeric: true }), tm = (a, b) => (b.m || b.c) - (a.m || a.c);
  l.sort(([, a], [, b]) => so === 't' ? nm(a, b) : so === 'c' ? b.c - a.c : so === 'k' ? typeOf(a).localeCompare(typeOf(b)) || nm(a, b) : so === 'm' ? (a.or ?? 1e9) - (b.or ?? 1e9) || tm(a, b) : tm(a, b)); return v === 'rec' ? l.slice(0, 20) : l;
}
function coverOf(d) {
  const pg = d.kind === 'doc' || d.pv, c = d.ci ? '#fff' : pg ? '#fff' : d.cov;
  return [h('span', { class: 'cin' }, d.lock ? h('span', { class: 'lkd' }, ic('lock'), h('b', {}, d.title)) : d.ci ? h('img', { src: d.ci, alt: '', draggable: 'false' }) : pg ? (d.th ? h('img', { src: d.th, alt: '', draggable: 'false' }) : h('span', { style: 'display:block;padding:22% 14px;color:#111;font-weight:700;font-size:15px' }, d.title)) : h('b', {}, d.title)), c, d.ci || !pg ? 'bk' : 'dc'];
}
function card(k, d, sub) {
  const [inn, c, cls] = coverOf(d), on = picked?.has(k), L = S.lview && !sub, open = () => { if (picked) { on ? picked.delete(k) : picked.add(k); return renderGrid(); } d.bin ? toast('Restaure le document pour l’ouvrir') : openDoc(k, sub?.p || 0); };
  const e = h('div', { class: (L ? 'li' : 'card') + (on ? ' pk' : ''), 'data-k': k }, d.fav && !L ? h('span', { class: 'fav' }, ic('star')) : null, h('button', { class: 'cov ' + cls + (d.lock ? ' lkc' : ''), style: { background: d.lock ? d.cov : c }, 'aria-label': (picked ? 'Sélectionner ' : 'Ouvrir ') + d.title, 'aria-pressed': picked ? !!on : null, onclick: open }, inn),
    picked ? h('span', { class: 'ckb' }, on ? ic('check') : null) : null, h('button', { class: 'nm', onclick: ev => picked ? open() : docMenu(ev.currentTarget, k) }, h('span', {}, d.title), L && d.fav ? ic('star') : null, picked ? null : ic(L ? 'more' : 'down')), h('div', { class: 'dt' }, L ? `${typeOf(d)} · ${d.pages.length} page${d.pages.length > 1 ? 's' : ''} · ${fmtDate(d.m || d.c)}` : fmtDate(d.m || d.c)), d.tg?.length && !sub ? h('div', { class: 'tgs' }, d.tg.slice(0, 3).map(t => h('span', {}, t))) : null, sub ? h('div', { class: 'hit' }, sub.t) : null);
  if (!picked && !d.bin && !sub) dragCard(e, k); return e;
}
function folderCard(k, f) { const n = docsIn(k).length + subs(k).length; return h('div', { class: S.lview ? 'li fold' : 'card fold', 'data-k': k }, h('button', { class: 'cov', style: { '--fc': f.c || '#0068d6' }, 'aria-label': 'Ouvrir le dossier ' + f.t, onclick: () => { view0 = k; renderLib(); } }, f.e ? h('span', { class: 'emo' }, f.e) : null), h('button', { class: 'nm', onclick: e => folderMenu(e.currentTarget, k) }, h('span', {}, f.t), ic(S.lview ? 'more' : 'down')), h('div', { class: 'dt' }, n + (n > 1 ? ' éléments' : ' élément'))); }
function renderGrid() {
  const g = $('grid'), app = APPS[view0]; g.className = app ? 'app' : S.lview && !query.trim() ? 'lst' : ''; g.style.setProperty('--cw', (S.csz || 160) + 'px'); if (app && !query.trim()) { pickBar(); return app.draw(g); } const kids = [], f = fold(view0), q = query.trim();
  if (q) { const r = qRes?.q === q ? qRes.l : null; kids.push(h('div', { class: 'crumb' }, h('b', {}, r ? `${r.length} résultat${r.length > 1 ? 's' : ''} pour « ${q} »` : 'Recherche…'))); for (const x of r || []) kids.push(card(x.k, DB.docs.get(x.k), x)); if (r && !r.length) kids.push(h('div', { class: 'empty' }, 'Rien trouvé dans les titres, le texte, les PDF, les commentaires et l’écriture déjà reconnue.')); g.replaceChildren(...kids); return pickBar(); }
  const l = docsIn(), chain = []; for (let k = f && view0; k; k = parentOf(k)) chain.unshift(k);
  kids.push(h('div', { class: 'crumb' }, f ? [h('button', { onclick: () => { view0 = 'all'; renderLib(); } }, 'Documents'), chain.map((k, i) => [ic('right'), h('button', { 'data-k': k, class: i === chain.length - 1 ? 'cur' : '', onclick: e => { if (k === view0) return folderMenu(e.currentTarget, k); view0 = k; renderLib(); } }, fold(k).t, k === view0 ? ic('down') : null)])] : h('b', {}, view0[0] === '#' ? view0.slice(1) : PLACES[view0]), h('div', { class: 'sp' }), view0 === 'bin' && l.length ? h('button', { class: 'btn r', onclick: () => confirmDel('Vider la corbeille', `${l.length} document(s) seront supprimés définitivement, sur tous tes appareils.`, 'Vider', async () => { for (const [k] of l) await delDoc(k); renderLib(); }) }, 'Vider la corbeille') : null));
  if (!picked && (view0 === 'all' || f)) kids.push(h('div', { class: S.lview ? 'li' : 'card' }, h('button', { class: 'cov newc', 'aria-label': 'Nouveau document', onclick: e => newMenu(e.currentTarget) }, ic('plus'), S.lview ? '' : 'Nouveau'), S.lview ? h('button', { class: 'nm', onclick: e => newMenu(e.currentTarget) }, h('span', {}, 'Nouveau')) : null));
  if (f) for (const [k, x] of subs(view0)) kids.push(folderCard(k, x)); for (const [k, d] of l) kids.push(card(k, d));
  if (!l.length && view0 !== 'all' && !f) kids.push(h('div', { class: 'empty' }, { bin: 'La corbeille est vide', fav: 'Touche le nom d’un document pour l’ajouter aux favoris', arc: 'Les documents archivés sont gardés ici, hors de la bibliothèque' }[view0] || 'Aucun document ici')); g.replaceChildren(...kids); pickBar();
}

// ---- recherche universelle : titres, étiquettes, texte, PDF, commentaires, écriture reconnue ----
const IX = new Map();
const recText = r => { const o = []; for (const x of r.o || []) if (x.html) o.push(new DOMParser().parseFromString(x.html.replace(/<\/(p|li|h\d|td|th|div)>/g, ' $&'), 'text/html').body.textContent); else if (x.k === 'cm') o.push(x.t); if (r.html) o.push(new DOMParser().parseFromString(r.html.replace(/<\/(p|li|h\d|td|th|div)>/g, ' $&'), 'text/html').body.textContent); if (r.tx) o.push(r.tx); if (r.oc) o.push(r.oc); for (const a of r.au || []) o.push(a.t, ...a.mk.map(m => m[1]), ...a.tr.map(t => t[1])); return o.join(' ').replace(/\s+/g, ' '); };
async function pageText(k, id) { const d = DB.docs.get(k), u = d.v?.[id] || 0, c = IX.get(k + '/' + id); if (c && c.u === u) return c.t; const r = await get('rec', k + '/' + id), t = r ? recText(r) : ''; IX.set(k + '/' + id, { u, t }); return t; }
async function searchAll() {
  const q = query.trim(), n = nz1(q); if (!q) { qRes = null; return renderGrid(); } const out = [], cutT = (t, i) => (i > 30 ? '…' : '') + t.slice(Math.max(0, i - 30), i + 80) + '…'; renderGrid();
  for (const [k, d] of alive()) {
    if (d.bin) continue; if (query.trim() !== q) return; let hit = nz1(d.title).includes(n) || (d.tg || []).some(t => nz1(t).includes(n)) ? { k, p: 0, t: 'Titre ou étiquette', s: 2 } : null; if (d.lock) { hit && out.push(hit); continue; }
    if (d.kind === 'doc') { const t = await pageText(k, 'body') || d.ex || '', i = nz1(t).indexOf(n); if (i >= 0) hit = { k, p: 0, t: cutT(t, i), s: hit ? 3 : 1 }; }
    { const t = await pageText(k, 'aud'), i = t ? nz1(t).indexOf(n) : -1; if (i >= 0 && !hit) hit = { k, p: 0, t: 'Audio : ' + cutT(t, i), s: 1 }; }
    let more = 0; for (let j = 0; j < d.pages.length; j++) { const t = await pageText(k, d.pages[j].id), i = t ? nz1(t).indexOf(n) : -1; if (i < 0) continue; if (hit?.p || hit && !hit.pg && hit.s === 1) { more++; continue; } hit = { k, p: j, pg: 1, t: `Page ${j + 1} : ${cutT(t, i)}`, s: hit ? 3 : 1 }; }
    if (!hit && d.ex && nz1(d.ex).includes(n)) hit = { k, p: 0, t: cutT(d.ex, nz1(d.ex).indexOf(n)), s: 1 }; if (hit) { if (more) hit.t += ` (et ${more} autre${more > 1 ? 's' : ''} page${more > 1 ? 's' : ''})`; out.push(hit); }
  }
  if (query.trim() !== q) return; out.sort((a, b) => b.s - a.s || (DB.docs.get(b.k).m || 0) - (DB.docs.get(a.k).m || 0)); qRes = { q, l: out }; renderGrid();
}

// ---- glisser vers un dossier, ou pour réordonner ----
function dragCard(e, k) {
  e.addEventListener('pointerdown', ev => {
    if (ev.button || ev.target.closest('.nm')) return; const x0 = ev.clientX, y0 = ev.clientY, touch = ev.pointerType !== 'mouse'; let gh = null, over = null, armed = !touch, T;
    const start = () => { gh = e.querySelector('.cov').cloneNode(true); gh.className += ' gh'; gh.style.width = Math.min(130, e.offsetWidth) + 'px'; document.body.append(gh); e.classList.add('lift'); move({ clientX: x0, clientY: y0 }); };
    const move = m => { if (!gh) { const far = Math.hypot(m.clientX - x0, m.clientY - y0) > 8; if (!far) return; if (!armed) return stop(); start(); } gh.style.transform = `translate(${m.clientX - 50}px,${m.clientY - 60}px)`; const t = document.elementFromPoint(m.clientX, m.clientY)?.closest('[data-k]'); if (t !== over) { over?.classList.remove('dropt'); const ok = t && t !== e && (fold(t.dataset.k) || /^(all|fav|arc|bin|#)/.test(t.dataset.k) && t.closest('#libnav') || S.sort === 'm' && DB.docs.has(t.dataset.k)); over = ok ? t : null; over?.classList.add('dropt'); } };
    const block = t => { if (gh || armed && touch) t.preventDefault(); };
    const stop = () => { clearTimeout(T); removeEventListener('pointermove', move); removeEventListener('pointerup', up); removeEventListener('pointercancel', stop); removeEventListener('touchmove', block); gh?.remove(); e.classList.remove('lift'); over?.classList.remove('dropt'); };
    const up = () => { const t = over, g = gh; stop(); if (!g) return; addEventListener('click', c => { c.stopPropagation(); c.preventDefault(); }, { capture: true, once: true }); setTimeout(() => dropOn([k], t?.dataset.k), 0); };
    if (touch) T = setTimeout(() => { armed = true; start(); }, 380); addEventListener('pointermove', move); addEventListener('pointerup', up); addEventListener('pointercancel', stop); addEventListener('touchmove', block, { passive: false });
  }); e.addEventListener('dragstart', x => x.preventDefault());
}
function dropOn(ks, to) {
  if (!to) return; const D = to[0] === 'n' && DB.docs.get(to); if (D) { const l = docsIn().map(x => x[0]).filter(x => !ks.includes(x)); l.splice(l.indexOf(to), 0, ...ks); l.forEach((x, i) => { const d = DB.docs.get(x); if (d.or !== i) { d.or = i; putMeta(x, d); } }); return renderLib(); }
  apply(ks, d => { if (to === 'all') { d.fo = ''; delete d.ar; } else if (to === 'fav') d.fav = true; else if (to === 'arc') d.ar = 1; else if (to === 'bin') d.bin = Date.now(); else if (to[0] === '#') d.tg = [...new Set([...(d.tg || []), to.slice(1)])]; else d.fo = to; }); toast(to === 'bin' ? 'Déplacé dans la corbeille' : to === 'arc' ? 'Archivé' : to === 'fav' ? 'Ajouté aux favoris' : to[0] === '#' ? 'Étiquette ajoutée' : `Déplacé dans « ${fold(to)?.t || 'Documents'} »`);
}
function apply(ks, fn) { for (const k of ks) { const d = DB.docs.get(k); fn(d); putMeta(k, d); } renderLib(); }

// ---- sélection multiple ----
function pickBar() {
  $('pbar')?.remove(); document.querySelector('#libbar [aria-label="Sélectionner"]')?.classList.toggle('on', !!picked); if (!picked) return; const n = picked.size, ks = () => [...picked], end = f => { f(); picked = null; renderLib(); }, b = (i, l, f, c) => h('button', { class: 'b t ' + (c || ''), disabled: !n, onclick: e => f(e.currentTarget) }, ic(i), h('span', {}, l)), bin = view0 === 'bin';
  $('lib').append(h('div', { id: 'pbar' }, h('b', {}, n ? `${n} choisi${n > 1 ? 's' : ''}` : 'Touche des documents'), h('button', { class: 'b t', onclick: () => { const l = docsIn().map(x => x[0]); picked = new Set(n === l.length ? [] : l); renderGrid(); } }, 'Tout'), h('div', { class: 'sp' }),
    ...(bin ? [b('undo', 'Restaurer', () => end(() => apply(ks(), d => delete d.bin))), b('trash', 'Supprimer', () => confirmDel('Supprimer définitivement', `${n} document(s) seront effacés de tous tes appareils.`, 'Supprimer', async () => { for (const k of ks()) await delDoc(k); picked = null; renderLib(); }), 'red')]
      : [b('folder', 'Déplacer', a => moveMenu(a, ks())), b('tag', 'Étiqueter', () => tagDlg(ks())), b('star', 'Favoris', () => end(() => { const all = ks().every(k => DB.docs.get(k).fav); apply(ks(), d => d.fav = !all); })), b('archive', view0 === 'arc' ? 'Désarchiver' : 'Archiver', () => end(() => apply(ks(), d => view0 === 'arc' ? delete d.ar : d.ar = 1))), b('download', 'Sauvegarder', () => exportSafe(() => backup(ks()))), b('trash', 'Corbeille', () => end(() => { apply(ks(), d => d.bin = Date.now()); toast('Déplacé dans la corbeille'); }), 'red')]), h('button', { class: 'b t', onclick: () => { picked = null; renderLib(); } }, 'Terminé')));
}
function moveMenu(a, ks) { const to = k => () => { apply(ks, d => d.fo = k); picked = null; renderLib(); }, tree = (p, lv) => subs(p).flatMap(([k, f]) => { const m = mi('folder', f.t, to(k), ks.every(x => DB.docs.get(x).fo === k) ? 'on' : ''); m.style.paddingLeft = 12 + lv * 18 + 'px'; return [m, ...tree(k, lv + 1)]; }); menu(a, [['home', 'Aucun dossier', to('')], ...tree('', 0), '-', ['folderp', 'Nouveau dossier…', () => newFolder(inFolder(), k => to(k)())]]); }
function tagDlg(ks) {
  const i = h('input', { class: 'in', id: 'tgi', placeholder: 'Nouvelle étiquette', 'aria-label': 'Nouvelle étiquette' }), box0 = h('div', { class: 'chips', style: 'padding:14px 0 0;max-width:none' }), all = new Set(tagsAll()), on = new Set([...all].filter(t => ks.every(k => DB.docs.get(k).tg?.includes(t)))), was = new Set(on);
  const dr = () => box0.replaceChildren(...[...all].map(t => h('button', { class: on.has(t) ? 'on' : '', 'aria-pressed': on.has(t), onclick: () => { on.has(t) ? on.delete(t) : on.add(t); dr(); } }, t))), add = () => { const t = i.value.trim().slice(0, 30); if (t) { all.add(t); on.add(t); i.value = ''; dr(); } }; dr(); i.addEventListener('keydown', e => { if (e.key === 'Enter') add(); });
  dialog('Étiquettes', h('div', {}, h('div', { class: 'ln' }, i, h('button', { class: 'btn g', onclick: add }, 'Ajouter')), box0), [['Annuler', null, 'g'], ['Enregistrer', () => { add(); apply(ks, d => { d.tg = [...new Set([...(d.tg || []).filter(t => !was.has(t)), ...on])]; if (!d.tg.length) delete d.tg; }); picked = null; renderLib(); }]]);
}

// ---- dossiers ----
function newFolder(p = inFolder(), then) { askText(p && fold(p) ? `Nouveau dossier dans « ${fold(p).t} »` : 'Nouveau dossier', '', v => { if (!v) return; const k = 'd_' + uid(); putMeta(k, { t: v, c: COV[DB.folders.size % 9], p: p || '' }); if (then) return then(k); view0 = k; renderLib(); }, 'Créer'); }
function folderMenu(a, k) {
  const f = fold(k), up = () => { putMeta(k, f); renderLib(); }, no = new Set(under(k)), tree = (p, lv) => subs(p).filter(([q]) => !no.has(q)).flatMap(([q, x]) => { const m = mi('folder', x.t, () => { f.p = q; up(); }, f.p === q ? 'on' : ''); m.style.paddingLeft = 12 + lv * 18 + 'px'; return [m, ...tree(q, lv + 1)]; });
  menu(a, [['folderp', 'Nouveau sous-dossier', () => newFolder(k)], ['rename', 'Renommer', () => askText('Renommer le dossier', f.t, v => { if (v) { f.t = v; up(); } })], ['palette', 'Apparence', () => pop(a, h('h3', {}, 'Couleur'), swatches(COV, f.c, c => { f.c = c; closePop(); up(); }), h('h3', {}, 'Symbole'), h('div', { class: 'syms' }, ['', '📐', '🧪', '📖', '🌍', '🎨', '🎵', '💻', '⚖️', '🏥', '💼', '🏠', '✈️', '⚽', '💶', '🧠'].map(c => h('button', { 'aria-label': c || 'Sans symbole', onclick: () => { f.e = c; closePop(); up(); } }, c || ic('folder')))))], ['folder', 'Déplacer…', () => menu(a, [['home', 'À la racine', () => { f.p = ''; up(); }], ...tree('', 0)])],
    ['trash', 'Supprimer le dossier', () => confirmDel('Supprimer le dossier', 'Son contenu remonte d’un niveau : aucun document n’est supprimé.', 'Supprimer', () => { const p = parentOf(k); for (const [n, d] of alive()) if (d.fo === k) { d.fo = p; putMeta(n, d); } for (const [n, x] of subs(k)) { x.p = p; putMeta(n, x); } putMeta(k, { del: 1 }); view0 = p || 'all'; renderLib(); }), 'red']]);
}

// ---- document ----
function docMenu(a, k) {
  const d = DB.docs.get(k), up = () => { putMeta(k, d); renderLib(); }; if (d.bin) return menu(a, [['undo', 'Restaurer', () => { delete d.bin; up(); }], ['trash', 'Supprimer définitivement', () => confirmDel('Supprimer définitivement', `« ${d.title} » sera effacé de tous tes appareils.`, 'Supprimer', async () => { await delDoc(k); renderLib(); }), 'red']]);
  menu(a, [['rename', 'Renommer', () => askText('Renommer', d.title, v => { if (v) { d.title = v; up(); } })], ['star', d.fav ? 'Retirer des favoris' : 'Ajouter aux favoris', () => { d.fav = !d.fav; up(); }], ['tag', 'Étiquettes…', () => tagDlg([k])], ['folder', 'Déplacer…', () => moveMenu(a, [k])], ['image', 'Couverture…', () => coverDlg(k)], d.kind === 'cahier' && !d.pv ? ['palette', 'Personnaliser le cahier', () => bookDlg(k)] : null, ['dup', 'Dupliquer', () => dupDoc(k)], ['hist', 'Versions…', () => versionsDlg(k)], [d.lock ? 'unlock' : 'lock', d.lock ? 'Retirer le code…' : 'Protéger par un code…', () => lockDlg(k)], ['download', 'Copie de sauvegarde', () => exportSafe(() => backup([k]))], '-', ['archive', d.ar ? 'Désarchiver' : 'Archiver', () => { d.ar ? delete d.ar : d.ar = 1; up(); toast(d.ar ? 'Archivé' : 'De retour dans la bibliothèque'); }], ['trash', 'Mettre à la corbeille', () => { d.bin = Date.now(); up(); toast('Déplacé dans la corbeille'); }, 'red']].filter(Boolean));
}
function coverDlg(k) {   // couleur, motif ou image
  const d = DB.docs.get(k); let ci = d.ci || '', cov = d.cov; const pv = h('div', { class: 'cvp' }), cs = h('div', {}), mk = f => { const c = document.createElement('canvas'); c.width = 300; c.height = 400; f(c.getContext('2d')); return c.toDataURL('image/jpeg', .72); };
  const dark = c => mix(c, '#000000', .22), light = c => mix(c, '#ffffff', .3), MOT = { Rayures: x => { x.fillStyle = light(cov); for (let i = -400; i < 700; i += 44) { x.beginPath(); x.moveTo(i, 0); x.lineTo(i + 22, 0); x.lineTo(i + 422, 400); x.lineTo(i + 400, 400); x.fill(); } }, Pois: x => { x.fillStyle = light(cov); for (let j = 0; j < 12; j++) for (let i = 0; i < 9; i++) { x.beginPath(); x.arc(i * 38 + (j % 2) * 19, j * 36 + 10, 7, 0, 7); x.fill(); } }, Vagues: x => { for (let j = 0; j < 7; j++) { x.fillStyle = j % 2 ? light(cov) : dark(cov); x.beginPath(); x.moveTo(0, 60 * j + 40); for (let i = 0; i <= 300; i += 6) x.lineTo(i, 60 * j + 40 + Math.sin(i / 38 + j) * 14); x.lineTo(300, 400); x.lineTo(0, 400); x.fill(); } }, Quadrillage: x => { x.strokeStyle = light(cov); x.lineWidth = 2; for (let i = 0; i < 420; i += 25) { x.beginPath(); x.moveTo(i, 0); x.lineTo(i, 400); x.moveTo(0, i); x.lineTo(300, i); x.stroke(); } } };
  const lab = x => { x.fillStyle = '#fffffff0'; x.beginPath(); x.roundRect(40, 80, 210, 86, 6); x.fill(); x.fillStyle = '#111'; x.font = '600 24px -apple-system,sans-serif'; const w = d.title.split(' '), l = ['']; for (const t of w) x.measureText(l.at(-1) + ' ' + t).width > 180 && l.at(-1) ? l.push(t) : l[l.length - 1] += (l.at(-1) ? ' ' : '') + t; l.slice(0, 2).forEach((t, i) => x.fillText(t, 54, 116 + i * 30, 184)); };
  const dr = () => { const [i, c, cl] = coverOf({ ...d, ci, cov, lock: 0 }); pv.replaceChildren(h('div', { class: 'cov ' + cl, style: { background: c } }, i)); cs.replaceChildren(swatches(COV, cov, v => { cov = v; ci = ''; dr(); })); }; dr();
  dialog('Couverture', h('div', {}, pv, h('h3', {}, 'Couleur'), cs, h('h3', {}, 'Motif'), h('div', { class: 'chips', style: 'padding:0;max-width:none' }, Object.keys(MOT).map(m => h('button', { onclick: () => { ci = mk(x => { x.fillStyle = cov; x.fillRect(0, 0, 300, 400); MOT[m](x); lab(x); }); dr(); } }, m)), h('button', { onclick: () => pickFile('image/*', async f => { const i = await createImageBitmap(await shrink(f[0], 900)); ci = mk(x => { const s = Math.max(300 / i.width, 400 / i.height); x.drawImage(i, 150 - i.width * s / 2, 200 - i.height * s / 2, i.width * s, i.height * s); }); dr(); }) }, 'Ma photo…'), h('button', { onclick: () => { ci = ''; dr(); } }, 'D’origine'))), [['Annuler', null, 'g'], ['Enregistrer', () => { d.cov = cov; if (ci) d.ci = ci; else delete d.ci; putMeta(k, d); renderLib(); }]]);
}
