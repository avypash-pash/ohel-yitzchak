/* שומר את הלוח לעבודה בלי אינטרנט, ומגיש את הקבצים שהועלו (/f/…) מתוך מסד הנתונים */
importScripts('/config.js');
const V = 'v-1798464532', FILES = 'files-1';
const SHELL = ['/', '/1/', '/2/', '/3/', '/config.js', '/4/', '/m.js', '/board.js', '/art.js'];
self.addEventListener('install', e => { self.skipWaiting(); e.waitUntil(caches.open(V).then(c => Promise.allSettled(SHELL.map(u => c.add(u))))); });
self.addEventListener('activate', e => e.waitUntil((async () => { for (const k of await caches.keys()) if (k !== V && k !== FILES && k !== 'a-1') await caches.delete(k); await clients.claim(); })()));
const API = () => `https://firestore.googleapis.com/v1/projects/${self.FB.projectId}/databases/(default)/documents/files/`;
const un64 = s => { const b = atob(s.replace(/-/g, '+').replace(/_/g, '/')), z = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) z[i] = b.charCodeAt(i); return z; };
const busy = {};
const load = id => busy[id] ??= (async () => {
  try {
    const c = await caches.open(FILES), u = '/f/' + id, h = await c.match(u); if (h) return h.blob();
    const g = p => fetch(API() + p + '?key=' + self.FB.apiKey).then(r => { if (!r.ok) throw 0; return r.json(); });
    const m = (await g(id)).fields, n = +m.n.integerValue, L = [];
    for (let i = 0; i < n; i++) L.push(un64((await g(id + '/c/' + i)).fields.b.bytesValue));
    const b = new Blob(L, { type: /^(image|video)\//.test(m.t.stringValue) && !/svg/.test(m.t.stringValue) ? m.t.stringValue : 'application/octet-stream' });
    await c.put(u, new Response(b, { headers: { 'content-type': b.type } })); return b;
  } finally { delete busy[id]; }
})();
const file = async (q, id) => {
  let b; try { b = await load(id); } catch { return new Response('', { status: 404 }); }
  const r = /^bytes=(\d+)-(\d*)$/.exec(q.headers.get('range') || '');
  if (!r) return new Response(b, { headers: { 'content-type': b.type, 'accept-ranges': 'bytes' } });
  const s = +r[1], e = r[2] ? Math.min(+r[2], b.size - 1) : b.size - 1;
  return new Response(b.slice(s, e + 1, b.type), { status: 206, headers: { 'content-type': b.type, 'accept-ranges': 'bytes', 'content-range': `bytes ${s}-${e}/${b.size}`, 'content-length': String(e - s + 1) } });
};
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url); if (u.origin !== location.origin || e.request.method !== 'GET') return;
  const f = /^\/f\/([\w-]+)$/.exec(u.pathname); if (f) return e.respondWith(file(e.request, f[1]));
  if (u.pathname.startsWith('/a/')) return e.respondWith(caches.open('a-1').then(async c => await c.match(u.pathname) || fetch(e.request).then(r => { if (r.ok) c.put(u.pathname, r.clone()); return r; })));
  const k = u.pathname.replace(/index\.html$/, '');
  e.respondWith((async () => { const c = await caches.open(V); try { const r = await fetch(e.request, { cache: 'no-cache', signal: AbortSignal.timeout(8000) }); if (r.ok) c.put(k, r.clone()); return r; } catch { return await c.match(k) || Response.error(); } })());
});
