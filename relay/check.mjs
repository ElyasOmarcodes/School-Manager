// له خپرولو وروسته: ایا پوست‌بکس په رښتیا کار کوي؟
//   node check.mjs https://ستاسو-پته [REGISTER_KEY]
// یو دروغین ښوونځی او یو دروغین تلیفون جوړوي، ټوله لار ځي، او پایله وایي.
import { createHash, randomBytes } from 'node:crypto';

const [base, key] = process.argv.slice(2);
if (!base) { console.error('node check.mjs https://…'); process.exit(2); }
const id = () => randomBytes(16).toString('hex');
const sha = (s) => createHash('sha256').update(s).digest('hex');
const call = async (method, path, token, body) => {
  const r = await fetch(base.replace(/\/$/, '') + path, {
    method,
    headers: { 'content-type': 'application/json', ...(token && { authorization: `Bearer ${token}` }) },
    body: body && JSON.stringify(body),
  });
  return { status: r.status, ...(await r.json()) };
};
let bad = 0;
const check = (name, ok, got) => { if (!ok) bad++; console.log(ok ? '✅' : '❌', name, ok ? '' : JSON.stringify(got)); };

const s = { id: id(), secret: randomBytes(32).toString('base64url'), instance: id() };
const auth = `${s.id}.${s.secret}`;
const phone = randomBytes(32).toString('base64url');
const [box, invite, cmd] = [id(), id(), id()];
const sync = (from, more) => call('POST', '/v1/sync', auth, { instance: s.instance, from, ...more });

let r = await call('GET', '/v1/ping');
check('پته سمه ده', r.link === 1 && r.relay, r);
r = await call('POST', '/v1/schools', null, { id: s.id, secret: sha(s.secret), instance: s.instance, key });
check('ښوونځی ثبتېږي', r.status === 200, r);
r = await sync(0, {
  top: 2,
  puts: [{ b: box, p: 'head', v: 1, d: 'سلام' }, { b: box, p: 'att:1', v: 2, d: 'x'.repeat(200_000) }],
  invites: [{ id: invite, b: box, d: 'بلنه', ttl: 3_600_000, max: 1 }],
});
check('تړلي پاکټونه منل کېږي', r.status === 200 && r.top === 2, r);
r = await call('POST', '/v1/claim', null, { id: invite, token: sha(phone), n: 'x', os: 'android' });
check('تلیفون له لرې نښلي', r.d === 'بلنه', r);
r = await call('GET', '/v1/box?since=0', phone);
check('تلیفون پاکټونه اخلي', r.items?.length === 2 && r.items[0].d === 'سلام', r.items?.length);
r = await call('POST', '/v1/commands', phone, { items: [{ id: cmd, d: 'غوښتنه' }] });
check('تلیفون غوښتنه لېږي', r.status === 200, r);
r = await sync(2, { told: [sha(phone)], seenSince: 0 });
check('ښوونځي ته رسېږي', r.commands?.[0]?.d === 'غوښتنه' && r.seen?.length === 1, r);
r = await sync(2, { replies: [{ id: cmd, d: 'ومنل شو' }] });
r = await call('GET', `/v1/box?since=2&r=${cmd}`, phone);
check('ځواب بېرته راځي', r.replies?.[0]?.d === 'ومنل شو', r);
r = await sync(0);
check('شمېره سره نه لګي ← خبروي', r.status === 409 && r.top === 2, r);
r = await sync(2, { puts: [{ b: box, p: 'att:1', v: 3, d: null }], top: 3, phones: [{ t: sha(phone), b: box, off: 1 }] });
r = await call('GET', '/v1/box?since=2', phone);
check('لرې شوی تلیفون بندېږي', r.status === 410, r);
console.log(bad ? `\n${bad} ناکام` : '\nپوست‌بکس سم کار کوي.');
process.exit(bad ? 1 : 0);
