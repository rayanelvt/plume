// Enregistrement : d'abord sur l'appareil (IndexedDB), puis dans l'espace privé du compte.
const mem = { rec: new Map(), blob: new Map() };
let idb = null;
const idbReady = new Promise(ok => {
  try {
    const q = indexedDB.open('plume-carnet', 1);
    q.onupgradeneeded = () => { q.result.createObjectStore('rec'); q.result.createObjectStore('blob'); };
    q.onsuccess = () => { idb = q.result; ok(); }; q.onerror = q.onblocked = () => ok();
    setTimeout(ok, 3000);
  } catch { ok(); }
});
const tx = (st, mode, f) => new Promise((ok, no) => { const t = idb.transaction(st, mode), r = f(t.objectStore(st)); t.oncomplete = () => ok(r && r.result); t.onerror = t.onabort = () => no(t.error); });
let localFail = false;
async function put(st, k, v) { if (!idb) { mem[st].set(k, v); return; } try { await tx(st, 'readwrite', s => s.put(v, k)); } catch { mem[st].set(k, v); if (!localFail) { localFail = true; toast("L'espace de l'iPad est plein : la copie locale n'est plus garantie", 6000); } } }
async function get(st, k) { if (mem[st].has(k)) return mem[st].get(k); if (idb) try { return await tx(st, 'readonly', s => s.get(k)); } catch { } }
async function rm(st, k) { mem[st].delete(k); if (idb) try { await tx(st, 'readwrite', s => s.delete(k)); } catch { } }

const DB = { docs: new Map(), folders: new Map(), elems: new Map() };   // n_, d_, e_
const DEF = { u: 0, bar: 'auto', dkp: true, tmode: 'page', finger: false, predict: true, scribErase: false, hold: true, tool: 'pen', stab: .25, press: .6,
  pen: { t: 'f', cols: ['#111111', '#0068d6', '#d70015'], c: 0, w: 1, ws: [1.6, 2.4, 3.8] }, hl: { cols: ['#ffe600', '#8ff06a', '#6fd8ff'], c: 0, w: 1, ws: [12, 18, 28], straight: false },
  er: { mode: 'stroke', w: 1, only: false, auto: false }, shape: { k: 'auto', c: 0, cols: ['#111111', '#0068d6', '#d70015'], w: 1, ws: [1.6, 2.6, 5], fill: '', dash: false }, tape: { c: '#ff9f0a', w: 1, ws: [18, 28, 42] }, side: false, sort: 'u' };
let S = structuredClone(DEF);
const pidsOf = d => [...d.pages.map(p => p.id), 'body', 'aud'];   // tout ce qu'un document enregistre à part
const mapOf = k => ({ n: DB.docs, d: DB.folders, e: DB.elems })[k[0]];

const dirty = new Set();       // clés à envoyer : « n_x », « s_main », « n_x/p1 »
const saveDirty = () => put('rec', '_dirty', [...dirty]);
let cloud = null, cloudState = 'local', onLib = () => { }, onPageRemote = () => { };
function setCloud(s) { cloudState = s; const e = $('sync'); if (e) paintSync(e); }
function paintSync(e) {
  const m = { local: ['cloudoff', 'Sur cet appareil'], wait: ['cloudup', 'Synchronisation…'], ok: ['cloud', 'Synchronisé'], err: ['cloudoff', 'Pas synchronisé'] }[cloudState];
  e.replaceChildren(ic(m[0]), h('span', {}, m[1])); e.title = m[1];
}
let setT; const saveS = () => { clearTimeout(setT); setT = setTimeout(() => putMeta('s_main', S), 400); };
async function putMeta(k, v, keepU) {
  if (!keepU) v.u = Date.now();
  if (v.demo) { delete v.demo; for (const p of pidsOf(v)) if (await get('rec', k + '/' + p)) { v.v[p] ||= 1; dirty.add(k + '/' + p); } }
  if (mapOf(k)) mapOf(k).set(k, v);
  dirty.add(k); await put('rec', k, structuredClone(v)); saveDirty(); kick();
}
async function putPage(dk, pid, rec) {
  const d = DB.docs.get(dk), key = KEYS.get(dk); rec.u = Date.now(); (d.v ||= {})[pid] = rec.u;
  const r = await encRec(key, d.lock, rec); dirty.add(dk + '/' + pid); await put('rec', dk + '/' + pid, r);
  await putMeta(dk, d);
}
async function getPage(dk, pid) {
  const k = dk + '/' + pid, d = DB.docs.get(dk), loc = await decRec(dk, await get('rec', k)), want = d?.v?.[pid] || 0;
  if (!cloud || !want || (loc && loc.u >= want)) return loc;
  let r; try { r = await decRec(dk, await pull(k)); } catch { return loc; }
  if (!r) return loc;
  if (loc && !r.x && !loc.x && dirty.has(k)) {
    if (pid === 'body') await keepCopy(d, loc); else if (pid === 'aud') { const ids = new Set(r.au.map(x => x.id)); r.au = r.au.concat(loc.au.filter(x => !ids.has(x.id))); }
    else { const seen = new Set(r.s); r.s = r.s.concat(loc.s.filter(x => !seen.has(x))); const ids = new Set(r.o.map(o => o.id)); r.o = r.o.concat(loc.o.filter(o => !ids.has(o.id))); }
  }
  await put('rec', k, d.lock && !r.x ? await encRec(KEYS.get(dk), d.lock, r) : r); return r;
}
async function keepCopy(d, body) {
  const id = 'n_' + uid(), pid = uid(); const c = { ...structuredClone(d), title: d.title + ' (copie en conflit)', pages: [{ id: pid }], v: {}, th: null };
  DB.docs.set(id, c); for (const [k, x] of DB.docs) if (x === d && KEYS.has(k)) KEYS.set(id, KEYS.get(k)); await putPage(id, 'body', { html: body.html });
}
async function delDoc(k) {
  const d = DB.docs.get(k); if (!d) return;
  const pids = pidsOf(d); await verDrop(k); KEYS.delete(k);
  for (const p of pids) { dirty.delete(k + '/' + p); await rm('rec', k + '/' + p); }
  for (const a in d.as || {}) if (![...DB.docs].some(([o, x]) => o !== k && x.as && a in x.as) && ![...DB.elems.values()].some(x => x.as && a in x.as)) { await rm('blob', a); const c = d.as[a]; if (c && cloud?.assets) cloud.assets.delete(c).catch(() => { }); }
  if (cloud) for (const p of pids) cloud.doc(k + '/' + p).delete().catch(() => { });
  await putMeta(k, { del: 1 });
}

// ---- images ----
const urls = new Map();
async function addAsset(blob, owner) { const k = 'a_' + uid(); await put('blob', k, blob); (owner.as ||= {})[k] = ''; upload(k, blob, owner); return k; }
async function upload(k, blob, owner) {
  if (!cloud?.assets || blob.type.startsWith('audio')) return;
  try { const r = await cloud.assets.upload(blob); owner.as[k] = r.id; for (const m of [DB.docs, DB.elems]) for (const [dk, d] of m) if (d === owner) putMeta(dk, d); } catch (e) { console.warn('envoi image', e); }
}
async function assetURL(k, owner) {
  if (urls.has(k)) return urls.get(k);
  let b = await get('blob', k); const cid = owner?.as?.[k];
  if (!b && cid) { try { const r = await fetch('/_blob/' + cid); if (r.ok) { b = await r.blob(); put('blob', k, b); } } catch { } if (!b) return '/_blob/' + cid; }
  if (!b) return ''; const u = URL.createObjectURL(b); urls.set(k, u); return u;
}
const imgs = new Map();
function assetImg(k, owner) { if (!imgs.has(k)) { const p = assetURL(k, owner).then(u => new Promise(ok => { if (!u) return ok(null); const i = new Image(); i.onload = () => ok(i); i.onerror = () => ok(null); i.src = u; })); imgs.set(k, p); p.then(i => { if (!i) imgs.delete(k); }); if (imgs.size > 30) imgs.delete(imgs.keys().next().value); } return imgs.get(k); }

// ---- nuage ----
const CH = 80000;
const refOf = k => k.includes('/') ? k.split('/') : null;
async function push(k) {
  const p = refOf(k);
  if (!p) { const v = k === 's_main' ? S : mapOf(k).get(k); if (v) await cloud.doc(k).set({ u: v.u, j: JSON.stringify(v) }); return; }
  const r = await get('rec', k); if (!r) return;
  const j = JSON.stringify(r), n = Math.ceil(j.length / CH);
  for (let i = 1; i < n; i++) await cloud.doc(k + '~' + i).set({ u: r.u, d: j.slice(i * CH, (i + 1) * CH) });
  await cloud.doc(k).set({ u: r.u, n, d: j.slice(0, CH) });
}
async function pull(k) {
  for (let t = 0; t < 3; t++) {
    const s = await cloud.doc(k).get(); if (!s.exists) return null;
    const m = s.data(); let j = m.d, ok = true;
    for (let i = 1; i < m.n && ok; i++) { const c = await cloud.doc(k + '~' + i).get(); if (c.exists && c.data().u === m.u) j += c.data().d; else ok = false; }
    if (ok) return JSON.parse(j);
    await new Promise(r => setTimeout(r, 1200));
  }
  throw Error('incomplet');
}
let kickT, busy = false, backoff = 0;
const isInking = () => typeof E !== 'undefined' && E.act;   // jamais de travail pendant un trait
function kick(ms = 2200) { if (!cloud) return; if (cloudState !== 'err') setCloud('wait'); clearTimeout(kickT); kickT = setTimeout(flush, ms); }
async function flush() {
  if (!cloud || busy) return; if (isInking()) return kick(1200);
  busy = true;
  try {
    // les pages avant leur sommaire
    for (const k of [...dirty].sort((a, b) => b.includes('/') - a.includes('/'))) {
      while (isInking()) await new Promise(r => setTimeout(r, 600));
      dirty.delete(k); try { await push(k); } catch (e) { dirty.add(k); throw e; }
    }
    backoff = 0; setCloud(dirty.size ? 'wait' : 'ok');
  } catch (e) {
    setCloud('err'); backoff = Math.min(backoff + 1, 6);
    if (e?.code === 'quota_exceeded') toast('Espace en ligne plein : supprime des cahiers ou fais une sauvegarde', 6000);
  }
  busy = false; saveDirty(); if (dirty.size) { clearTimeout(kickT); kickT = setTimeout(flush, 2500 * 2 ** backoff); }
}
let caps = {};
async function connect() {
  if (!window.claude?.use) return;
  const use = n => window.claude.use(n).catch(() => null);
  use('downloads').then(d => caps.dl = d); use('sample').then(s => { caps.ai0 = s; caps.ai = S.noai ? null : s; });
  const [db, user, assets] = await Promise.all([use('db'), use('user'), use('assets')]);
  const id = user && await user.id(); if (!db || !id) return;
  const base = 'data/users/' + id;
  const doc = k => { const p = refOf(k); return p ? db.doc(`${base}/${p[0]}/p/${p[1]}`) : db.doc(base + '/' + k); };
  let first = true;
  db.collection(base).onSnapshot(sn => {
    for (const c of sn.docChanges()) {
      const k = c.doc.id, r = c.doc.data(); if (!r?.j || c.type === 'removed') continue;
      const loc = k === 's_main' ? S : mapOf(k)?.get(k); if (loc && (loc.u || 0) >= r.u) continue;
      let v; try { v = JSON.parse(r.j); } catch { continue; }
      if (k === 's_main') { S = { ...structuredClone(DEF), ...v }; put('rec', k, v); applyLook(); applyBar(); continue; }
      const m = mapOf(k); if (!m) continue;
      const old = m.get(k); if (old && v.as) for (const a in old.as || {}) if (!v.as[a]) v.as[a] = old.as[a];
      m.set(k, v); put('rec', k, v); onPageRemote(k, old, v);
    }
    onLib();
    if (first && !sn.metadata.fromCache) {
      first = false; cloud = { doc, assets }; setCloud('ok');
      const have = new Set(sn.docs.map(d => d.id));
      if (sn.docs.some(d => d.id[0] === 'n')) for (const [k, d] of DB.docs) if (d.demo && E.k !== k) { DB.docs.delete(k); rm('rec', k); }
      onLib(); for (const [k, d] of DB.docs) { if (d.demo) continue; if (!have.has(k)) { dirty.add(k); if (!d.del) for (const p in d.v || {}) dirty.add(k + '/' + p); } for (const a in d.as || {}) if (!d.as[a]) get('blob', a).then(b => b && upload(a, b, d)); }
      if (dirty.size) kick(500);
    }
  }, () => { cloud = null; setCloud('err'); });
}
async function loadLocal() {
  await idbReady; if (!idb) return;
  try {
    const ks = (await tx('rec', 'readonly', s => s.getAllKeys())).filter(k => /^[ndes]_/.test(k) && !k.includes('/'));
    const vs = await Promise.all(ks.map(k => get('rec', k)));
    ks.forEach((k, i) => { if (k === 's_main') S = { ...S, ...vs[i] }; else mapOf(k)?.set(k, vs[i]); });
    for (const k of await get('rec', '_dirty') || []) dirty.add(k);
  } catch (e) { console.warn(e); }
}
