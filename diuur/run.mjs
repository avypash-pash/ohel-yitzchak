// שולח את המיילים של בית הכנסת. רץ ב-GitHub Actions בערך כל 10 דקות.
// המאגר ציבורי, לכן לא מדפיסים כאן שמות, כתובות או מפתחות.
import fs from 'node:fs';
import vm from 'node:vm';
import { Worker, MessageChannel, receiveMessageOnPort } from 'node:worker_threads';
const E = process.env, KEY = (E.MAIL_KEY || '').trim(), USER = (E.GMAIL_USER || '').trim(), PASS = (E.GMAIL_APP_PASSWORD || '').replace(/\s+/g, ''), MODE = E.MODE || 'tick';
const BASE = E.BASE || 'https://firestore.googleapis.com/v1/projects/ohel-yitzchak/databases/(default)/documents/';
const miss = [!USER && 'GMAIL_USER', !PASS && 'GMAIL_APP_PASSWORD', !KEY && 'MAIL_KEY'].filter(Boolean);
if (miss.length) { console.log('הדיוור עוד לא הופעל. חסר בהגדרות הסודיות: ' + miss.join(', ')); process.exit(MODE === 'tick' ? 0 : 1); }
if (!/^[a-z0-9]{40}$/.test(KEY)) { console.log('MAIL_KEY לא תקין. מעתיקים אותו שוב מהלוח: הגדרות, מיילים, חיבור Gmail, העתק מפתח.'); process.exit(1); }

const flag = new SharedArrayBuffer(4), fl = new Int32Array(flag), { port1, port2 } = new MessageChannel();
const smtp = E.SMTP_TEST ? { host: '127.0.0.1', port: +E.SMTP_TEST, secure: false, ignoreTLS: true } : { host: 'smtp.gmail.com', port: 465, secure: true, auth: { user: USER, pass: PASS } };
const wk = new Worker(new URL('./worker.mjs', import.meta.url), { workerData: { port: port2, flag, smtp }, transferList: [port2] });
const call = (op, a) => { Atomics.store(fl, 0, 0); port1.postMessage({ op, a }); if (Atomics.wait(fl, 0, 0, 90000) === 'timed-out') throw new Error('אין תשובה מהרשת'); const r = receiveMessageOnPort(port1).message; if (r.err) throw new Error(r.err); return r; };

const state = BASE + 'mstate/' + KEY;
const g = call('fetch', { url: state });
if (g.code !== 200 && g.code !== 404) { console.log('אין גישה למסד הנתונים: ' + g.code); process.exit(1); }
let P = {}; if (g.code === 200) P = JSON.parse(JSON.parse(g.text).fields?.j?.stringValue || '{}');
// נשמר אחרי כל נמען, כדי שמי שקיבל לא יקבל שוב גם אם הריצה נקטעת
const keep = () => { const r = call('fetch', { url: state, method: 'PATCH', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ fields: { j: { stringValue: JSON.stringify(P) } } }) }); if (r.code !== 200) throw new Error('השמירה נכשלה: ' + r.code); };

const TZ = 'Asia/Jerusalem', pt = ms => Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: TZ, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: '2-digit' }).formatToParts(ms).map(p => [p.type, p.value]));
const p2 = x => String(x).padStart(2, '0');
let sent = 0;
class Clock extends Date { constructor(...a) { a.length ? super(...a) : super(Clock.now()); } static now() { return E.NOW ? +E.NOW : Date.now(); } }
const cx = {
  console, Date: Clock,
  Utilities: {
    formatDate: (d, _, f) => { const p = pt(+d), m = { yyyy: p.year, M: p.month, d: p.day, HH: p2(p.hour), H: p.hour, mm: p2(p.minute) }; return f.replace(/yyyy|HH|mm|M|d|H/g, k => m[k]); },
    parseDate: s => { const [a, b] = s.split(' '), [y, m, d] = a.split('-').map(Number), [h, n] = b.split(':').map(Number), l = Date.UTC(y, m - 1, d, h, n), off = t => { const p = pt(t); return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - t; }; return new Date(l - off(l - off(l))); }
  },
  UrlFetchApp: { fetch: (url, o = {}) => { const r = call('fetch', { url, method: o.headers?.['X-HTTP-Method-Override'] || (o.method || 'get').toUpperCase(), headers: o.contentType ? { 'content-type': o.contentType } : {}, body: o.payload }); return { getResponseCode: () => r.code, getContentText: () => r.text }; } },
  MailApp: {
    getRemainingDailyQuota: () => 450,
    sendEmail: (o, subject, body) => { const m = typeof o === 'string' ? { to: o, subject, text: body } : { to: o.to, subject: o.subject, text: o.body, html: o.htmlBody }; call('mail', { ...m, from: { name: cx.CFG_?.shul || 'בית הכנסת', address: USER } }); sent++; }
  },
  Session: { getEffectiveUser: () => ({ getEmail: () => USER }) },
  SpreadsheetApp: { getActive: () => ({ getSheetByName: n => n === 'config' ? { getRange: r => ({ getValue: () => r === 'B1' ? KEY : '' }) } : n === 'מתפללים' ? { getDataRange: () => ({ getValues: () => [['']] }) } : null }) },
  PropertiesService: { getScriptProperties: () => ({ getProperty: k => P[k] ?? null, setProperty: (k, v) => { P[k] = v; keep(); }, deleteProperty: k => { delete P[k]; keep(); } }) },
  LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock() { } }) }
};
vm.createContext(cx);
vm.runInContext(fs.readFileSync(new URL('./kod.js', import.meta.url), 'utf8') + ';CFG.base=' + JSON.stringify(BASE) + ';globalThis.CFG_=CFG;globalThis.go={tick,test(){conf_();const b=next_();sendTo_([me_()],build_(b[0],b[1]))},sum(){conf_();sendTo_([me_()],sum_(today_()))}}', cx);
let bad = 0;
try {
  if (!P.since) { P.since = String(Clock.now()); keep(); }
  const e0 = P.err; cx.go[MODE](); if (P.err !== e0) { bad = 1; console.log('הייתה תקלה. הפרטים נשלחו במייל לבית הכנסת.'); }
  if (MODE !== 'tick') vm.runInContext('ping_()', cx);
} catch (e) { bad = 1; const t = String(e.message || e); console.log(/535|534|Invalid login|Username and Password/i.test(t) ? 'Gmail דחה את הכניסה. בודקים את GMAIL_APP_PASSWORD.' : 'תקלה: ' + t.replace(/\S+@\S+/g, '***').replaceAll(KEY, '***').slice(0, 160)); }
console.log('נשלחו ' + sent + ' מיילים');
// בריצה אוטומטית: הודעת כישלון אחת ביום, ולא כל 10 דקות
if (bad && MODE === 'tick') { const d = new Date(Clock.now()).toISOString().slice(0, 10); if (P.fday === d) bad = 0; else try { P.fday = d; keep(); } catch { } }
try { call('end'); } catch { }
await wk.terminate(); process.exit(bad);
