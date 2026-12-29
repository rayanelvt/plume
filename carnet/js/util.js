// Petits outils : DOM, menus, fenêtres, couleurs.
const $ = id => document.getElementById(id);
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
function h(tag, at, ...kids) {
  const e = document.createElement(tag);
  for (const k in at || {}) {
    const v = at[k];
    if (v == null || v === false) continue;
    if (k.startsWith('on') && typeof v === 'function') e.addEventListener(k.slice(2), v);
    else if (k === 'style' && typeof v === 'object') for (const p in v) p.startsWith('--') ? e.style.setProperty(p, v[p]) : (e.style[p] = v[p]);
    else if (k === 'value' || k === 'checked') e[k] = v;
    else e.setAttribute(k, v === true ? '' : v);
  }
  e.append(...kids.flat(9).filter(k => k != null && k !== false));
  return e;
}
function ic(n) { const t = document.createElement('template'); t.innerHTML = `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${ICONS[n] || ''}</svg>`; return t.content.firstChild; }
const btn = (icon, label, fn, cls = '') => h('button', { class: 'b ' + cls, 'aria-label': label, title: label, onclick: fn }, ic(icon));

let toastT;
function toast(m, ms = 2600) { const t = $('toast'); t.textContent = m; t.classList.add('on'); clearTimeout(toastT); toastT = setTimeout(() => t.classList.remove('on'), ms); }

// ---- menus attachés à un bouton ----
let curPop = null;
function closePop() { if (curPop) { curPop.veil.remove(); curPop.el.remove(); const f = curPop.done; curPop = null; f && f(); } }
function pop(anchor, ...kids) {
  closePop();
  const r = anchor.getBoundingClientRect ? anchor.getBoundingClientRect() : anchor;
  const el = h('div', { class: 'pop', role: 'dialog' }, kids);
  const veil = h('div', { class: 'veil', onpointerdown: e => { e.preventDefault(); closePop(); } });
  document.body.append(veil, el);
  const w = el.offsetWidth, hh = el.offsetHeight;
  el.style.left = clamp(r.left + r.width / 2 - w / 2, 8, innerWidth - w - 8) + 'px';
  const under = r.bottom + 6;
  el.style.top = (under + hh > innerHeight - 8 ? Math.max(8, r.top - hh - 6 > 8 ? r.top - hh - 6 : innerHeight - hh - 8) : under) + 'px';
  curPop = { el, veil };
  return el;
}
const mi = (icon, label, fn, cls = '') => h('button', { class: 'mi ' + cls, onclick: () => { closePop(); fn(); } }, icon ? ic(icon) : null, h('span', {}, label));
const menu = (a, items) => pop(a, items.map(i => i === '-' ? h('hr') : i && (i.nodeType ? i : mi(...i))));

// ---- fenêtres ----
function dialog(title, body, acts = []) {
  closePop();
  const v = h('div', { class: 'veil dim' });
  const close = () => { v.remove(); removeEventListener('keydown', key); };
  const key = e => { if (e.key === 'Escape') close(); };
  addEventListener('keydown', key);
  v.append(h('div', { class: 'dlg', role: 'dialog', 'aria-modal': 'true', 'aria-label': title },
    h('header', {}, h('h2', {}, title), h('button', { class: 'b', 'aria-label': 'Fermer', onclick: close }, ic('close'))),
    body, acts.length ? h('div', { class: 'acts' }, acts.map(([l, f, c]) => h('button', { class: 'btn ' + (c || ''), onclick: async () => { if ((await f?.()) !== false) close(); } }, l))) : null));
  v.addEventListener('pointerdown', e => { if (e.target === v) close(); });
  document.body.append(v);
  return close;
}
function askText(title, val, ok, label = 'Enregistrer') {
  const i = h('input', { class: 'in', id: 'asktext', value: val || '', 'aria-label': title });
  const c = dialog(title, i, [['Annuler', null, 'g'], [label, () => ok(i.value.trim())]]);
  i.addEventListener('keydown', e => { if (e.key === 'Enter') { ok(i.value.trim()); c(); } });
  setTimeout(() => { i.focus(); i.select(); }, 60);
}
const confirmDel = (title, msg, label, fn) => dialog(title, h('p', {}, msg), [['Annuler', null, 'g'], [label, fn, 'r']]);
const seg = (opts, val, fn) => { const s = h('div', { class: 'seg' }); opts.forEach(([v, l]) => s.append(h('button', { class: v === val ? 'on' : '', onclick: e => { s.querySelectorAll('button').forEach(b => b.classList.toggle('on', b === e.currentTarget)); fn(v); } }, l))); return s; };
const sw = (label, val, fn, id) => h('label', { class: 'ln' }, label, h('input', { type: 'checkbox', class: 'sww', id: 'sw-' + (id || label.replace(/\W+/g, '')), checked: !!val, onchange: e => fn(e.target.checked) }));
function range(label, v, min, max, step, fn, fmt = x => x) { const o = h('output', {}, fmt(v)); return h('div', {}, h('div', { class: 'ln' }, label, o), h('input', { type: 'range', id: 'r-' + label.replace(/\W+/g, ''), 'aria-label': label, min, max, step, value: v, oninput: e => { o.textContent = fmt(+e.target.value); fn(+e.target.value); } })); }

// ---- couleurs ----
const PAL = ['#111111', '#6e6e73', '#ffffff', '#d70015', '#ff6b00', '#ffcc00', '#248a3d', '#00c7be', '#0068d6', '#1d2f6f', '#5856d6', '#af52de', '#e3246d', '#8b5e3c'];
const HLP = ['#ffe600', '#ffb340', '#8ff06a', '#6fd8ff', '#ff8fc4', '#c9a2ff', '#ff7a6b'];
function lum(c) { const n = parseInt(c.slice(1, 7), 16); return [16, 8, 0].map(s => { const v = ((n >> s) & 255) / 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }).reduce((a, v, i) => a + v * [.2126, .7152, .0722][i], 0); }
const onColor = c => lum(c) > .179 ? '#000000' : '#ffffff';
function swatches(list, val, fn, none) {
  const g = h('div', { class: 'sw' });
  const mk = c => h('button', { class: (c || '') === (val || '') ? 'on' : '', 'aria-label': c ? 'Couleur ' + c : none, onclick: () => { if (c && !list.includes(c)) colorSeen(c); fn(c); } }, h('i', { style: { background: c || 'var(--panel)' } }, c ? null : ic('close')));
  if (none) g.append(mk('')); list.forEach(c => g.append(mk(c))); const rec = (S.hist || []).filter(c => !list.includes(c)).slice(0, 7);
  return h('div', {}, g, rec.length ? h('div', { class: 'sw rec', 'aria-label': 'Couleurs récentes' }, rec.map(mk)) : null, h('label', { class: 'ln', style: 'padding:0 12px' }, 'Autre couleur', h('input', { type: 'color', id: 'colorfree', value: /^#[0-9a-f]{6}$/i.test(val) ? val : '#0068d6', onchange: e => { colorSeen(e.target.value); fn(e.target.value); } })));
}
function colorSeen(c) { S.hist = [c, ...(S.hist || []).filter(x => x !== c)].slice(0, 14); saveS(); }   // historique des couleurs libres
const loaded = {};
const lib = src => loaded[src] ||= new Promise((ok, no) => { const s = h('script', { src: 'lib/' + src }); s.onload = ok; s.onerror = () => { delete loaded[src]; no(Error('Chargement impossible, vérifie la connexion')); }; document.head.append(s); });
const fmtDate = t => new Date(t).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short', year: 'numeric' });
