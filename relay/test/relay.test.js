import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { after, afterEach, before, beforeEach, describe, test } from 'node:test';

import { createFcm, pushConfig } from '../fcm.js';
import { readFileSync } from 'node:fs';
import { landingHtml } from '../pages.js';
import { serve, sqlite } from '../server.mjs';

const id = () => randomBytes(16).toString('hex');
const sha = (s) => createHash('sha256').update(s).digest('hex');

let db, server, base, clock, pushes, answers;

async function start(options = {}) {
  db = sqlite(':memory:');
  clock = 1_800_000_000_000;
  pushes = [];
  answers = new Map();
  server = await serve({
    db, port: 0, perMinute: 100_000, now: () => clock,
    push: async (t, s) => (pushes.push([t, s]), answers.get(t) ?? 'ok'),
    ...options,
  });
  base = `http://127.0.0.1:${server.address().port}`;
}
const stop = () => new Promise((r) => (server.closeAllConnections(), server.close(() => (db.close(), r()))));

async function call(method, path, { token, body, raw } = {}) {
  const r = await fetch(base + path, {
    method,
    headers: { ...(token && { authorization: `Bearer ${token}` }), 'content-type': 'application/json' },
    body: raw ?? (body === undefined ? undefined : JSON.stringify(body)),
  });
  return { status: r.status, ...(await r.json()) };
}

class School {
  constructor() {
    this.id = id();
    this.secret = randomBytes(32).toString('base64url');
    this.instance = id();
    this.top = 0;
  }
  register(more) {
    return call('POST', '/v1/schools', {
      body: { id: this.id, secret: sha(this.secret), instance: this.instance, ...more },
    });
  }
  async sync(more = {}) {
    const r = await call('POST', '/v1/sync', {
      token: `${this.id}.${this.secret}`,
      body: { instance: this.instance, from: this.top, ...more },
    });
    if (r.status === 200) this.top = r.top;
    return r;
  }
  put(box, part, d) {
    const v = this.top + 1;
    return this.sync({ top: v, puts: [{ b: box, p: part, v, d }] });
  }
}

class Phone {
  constructor() {
    this.token = randomBytes(32).toString('base64url');
    this.v = 0;
  }
  claim(invite) {
    return call('POST', '/v1/claim', { body: { id: invite, token: sha(this.token), n: 'sealed-name', os: 'android' } });
  }
  async box(more = '') {
    const r = await call('GET', `/v1/box?since=${this.v}${more}`, { token: this.token });
    if (r.status === 200) this.v = r.v;
    return r;
  }
  send(...items) {
    return call('POST', '/v1/commands', { token: this.token, body: { items } });
  }
}

const invite = (box, more) => ({ id: id(), b: box, d: 'sealed-invite', ttl: 86_400_000, max: 2, ...more });

describe('پوست‌بکس', () => {
  let s, box;
  beforeEach(async () => {
    await start();
    s = new School();
    box = id();
    assert.equal((await s.register()).status, 200);
  });
  // هره ازموینه خپل سرور لري.
  const it = (name, f) => test(name, async () => { try { await f(); } finally { await stop(); } });

  it('ثبت: هماغه ښوونځی بیا راتلی شي، بل څوک يې نوم نه شي اخیستی', async () => {
    assert.equal((await s.register()).status, 200);
    const thief = new School();
    thief.id = s.id;
    assert.equal((await thief.register()).status, 409);
    assert.equal((await thief.sync()).status, 401);
    assert.equal((await call('POST', '/v1/sync', { body: {} })).status, 401);
    assert.equal((await call('POST', '/v1/schools', { body: { id: 'x' } })).status, 400);
  });

  it('له لرې نښلول، لومړی ټول، بیا یوازې نوي پاکټونه', async () => {
    const i = invite(box);
    await s.sync({ top: 2, puts: [{ b: box, p: 'head', v: 1, d: 'H1' }, { b: box, p: 'att:7', v: 2, d: 'A1' }], invites: [i] });
    const p = new Phone();
    const c = await p.claim(i.id);
    assert.deepEqual([c.status, c.d], [200, 'sealed-invite']);

    let r = await p.box();
    assert.deepEqual(r.items, [{ p: 'head', v: 1, d: 'H1' }, { p: 'att:7', v: 2, d: 'A1' }]);
    assert.equal(r.seen, clock);
    assert.deepEqual((await p.box()).items, []);

    await s.put(box, 'att:7', 'A2');
    r = await p.box();
    assert.deepEqual(r.items, [{ p: 'att:7', v: 3, d: 'A2' }]);

    // لرې شوې برخه: زوړ تلیفون خبرېږي، نوی يې نه ویني.
    await s.put(box, 'att:7', null);
    assert.deepEqual((await p.box()).items, [{ p: 'att:7', v: 4, d: null }]);
    const q = new Phone();
    await q.claim(i.id);
    assert.deepEqual((await q.box()).items.map((x) => x.p), ['head']);
  });

  it('یو کور د بل پاکټونه نه ویني', async () => {
    const other = id();
    const i = invite(box);
    await s.sync({ top: 2, puts: [{ b: box, p: 'head', v: 1, d: 'mine' }, { b: other, p: 'head', v: 2, d: 'theirs' }], invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    assert.deepEqual((await p.box()).items.map((x) => x.d), ['mine']);

    // بل ښوونځی د همدې بکس په نوم پاکټ لېږي؟ دا ښوونځي ته نه رسېږي.
    const s2 = new School();
    await s2.register();
    await s2.put(box, 'head', 'fake');
    p.v = 0;
    assert.deepEqual((await p.box()).items.map((x) => x.d), ['mine']);
  });

  it('بلنه: ناپېژانده، تر حده، زړه، او هماغه تلیفون بیا', async () => {
    const i = invite(box);
    const old = invite(box, { ttl: -1 });
    await s.sync({ invites: [i, old] });
    assert.equal((await new Phone().claim(id())).status, 404);
    assert.equal((await new Phone().claim(old.id)).status, 410);
    const p = new Phone();
    assert.equal((await p.claim(i.id)).status, 200);
    // ځواب په لار کې ورک شو — هماغه تلیفون بیا هڅه کوي، حساب نه زیاتېږي.
    assert.equal((await p.claim(i.id)).status, 200);
    assert.equal((await new Phone().claim(i.id)).status, 200);
    assert.equal((await new Phone().claim(i.id)).status, 410, 'درېیم تلیفون: حد ۲ و');
  });

  it('نوی تلیفون ښوونځي ته یو ځل ویل کېږي', async () => {
    const i = invite(box);
    await s.sync({ invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    let r = await s.sync();
    assert.equal(r.claims.length, 1);
    assert.deepEqual([r.claims[0].t, r.claims[0].b, r.claims[0].i, r.claims[0].n], [sha(p.token), box, i.id, 'sealed-name']);
    r = await s.sync();
    assert.equal(r.claims.length, 1, 'تر هغو چې ښوونځی ووایي «واخیست»');
    r = await s.sync({ told: [sha(p.token)] });
    assert.equal(r.claims.length, 0);
  });

  it('غوښتنه ← ښوونځی ← ځواب؛ دوه ځله لېږل یو ځل ګڼل کېږي', async () => {
    const i = invite(box);
    await s.sync({ invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    const c = { id: id(), d: 'sealed-leave' };
    assert.equal((await p.send(c)).status, 200);
    assert.equal((await p.send(c)).status, 200);
    let r = await s.sync();
    assert.deepEqual(r.commands.map((x) => [x.id, x.b, x.d, x.t]), [[c.id, box, 'sealed-leave', sha(p.token)]]);
    assert.deepEqual((await p.box(`&r=${c.id}`)).replies, []);
    r = await s.sync({ replies: [{ id: c.id, d: 'sealed-ok' }] });
    assert.deepEqual(r.commands, []);
    assert.deepEqual((await p.box(`&r=${c.id}`)).replies, [{ id: c.id, d: 'sealed-ok' }]);
    // له ځوابه وروسته بیا ورسېده (ورک شوی تایید) — بیا نه اجرا کېږي.
    await p.send(c);
    assert.deepEqual((await s.sync()).commands, []);
  });

  it('لرې شوی تلیفون نور هېڅ نه ترلاسه کوي', async () => {
    const i = invite(box);
    await s.sync({ top: 1, puts: [{ b: box, p: 'head', v: 1, d: 'H' }], invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    await s.sync({ phones: [{ t: sha(p.token), b: box, off: 1 }] });
    assert.equal((await p.box()).status, 410);
    assert.equal((await p.send({ id: id(), d: 'x' })).status, 410);
    assert.equal((await p.claim(i.id)).status, 409, 'هماغه توکن بیا نه منل کېږي');
    assert.equal((await new Phone().box()).status, 401);
  });

  it('تلیفون پخپله بېلېږي — ښوونځی خبرېږي', async () => {
    const i = invite(box);
    await s.sync({ invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    const at = clock;
    clock += 5000;
    await call('POST', '/v1/unlink', { token: p.token, body: {} });
    const r = await s.sync({ seenSince: at });
    assert.deepEqual(r.seen.map((x) => [x.t, x.off]), [[sha(p.token), 1]]);
  });

  it('په ښوونځي کې (Wi‑Fi) نښتی تلیفون له کوره هم کار کوي', async () => {
    const p = new Phone();
    await s.sync({ top: 1, puts: [{ b: box, p: 'head', v: 1, d: 'H' }], phones: [{ t: sha(p.token), b: box, os: 'android', off: 0 }] });
    assert.deepEqual((await p.box()).items.map((x) => x.d), ['H']);
    assert.deepEqual((await s.sync()).claims, [], 'ښوونځی يې دمخه پېژني');
  });

  it('شمېره سره نه لګي → پوست‌بکس وایي تر کومه لري', async () => {
    await s.put(box, 'head', 'H1');
    s.top = 0; // د ډیټابیس زوړ بیک‌اپ بېرته راوړل شو
    const r = await s.sync({ top: 1, puts: [{ b: box, p: 'head', v: 1, d: 'old' }] });
    assert.deepEqual([r.status, r.error, r.top], [409, 'top', 1]);
  });

  it('د هماغه ډیټابیس دوه کمپیوټره: دویم نه منل کېږي، تر څو يې مدیر ونه ټاکي', async () => {
    const copy = Object.assign(new School(), { id: s.id, secret: s.secret, top: 0 });
    let r = await copy.sync();
    assert.deepEqual([r.status, r.error], [409, 'instance']);
    r = await copy.sync({ takeover: true });
    assert.equal(r.status, 200);
    assert.equal((await s.sync()).error, 'instance', 'اوس پخوانی کمپیوټر دویم دی');
  });

  it('راویښول: یوازې د هماغه کور تلیفونونه، ورک شوی اپ هېرېږي', async () => {
    const i = invite(box, { max: 5 });
    await s.sync({ invites: [i] });
    const [a, b, c] = [new Phone(), new Phone(), new Phone()];
    for (const p of [a, b, c]) await p.claim(i.id);
    await call('POST', '/v1/push', { token: a.token, body: { token: 'fcm-a' } });
    await call('POST', '/v1/push', { token: b.token, body: { token: 'fcm-b' } });
    answers.set('fcm-b', 'gone');
    let r = await s.sync({ wake: [box, id()] });
    assert.deepEqual(r.wake, { sent: 1, rest: [] });
    assert.deepEqual(pushes.map((x) => x[0]).sort(), ['fcm-a', 'fcm-b']);
    pushes.length = 0;
    r = await s.sync({ wake: [box] });
    assert.deepEqual(pushes, [['fcm-a', s.id]]);
  });

  it('ډېر تلیفونونه په ټولیو کې راویښېږي', async () => {
    const boxes = [];
    for (let n = 0; n < 60; n++) {
      const b = id();
      boxes.push(b);
      const p = new Phone();
      await s.sync({ phones: [{ t: sha(p.token), b, off: 0 }] });
      await call('POST', '/v1/push', { token: p.token, body: { token: `f${n}` } });
    }
    const r = await s.sync({ wake: boxes });
    assert.equal(r.wake.sent, 40);
    assert.equal(r.wake.rest.length, 20);
    const r2 = await s.sync({ wake: r.wake.rest });
    assert.deepEqual(r2.wake, { sent: 20, rest: [] });
    assert.equal(new Set(pushes.map((x) => x[0])).size, 60);
  });

  it('لوی بکس ټوټه ټوټه راځي، هېڅ نه ورکېږي', async () => {
    const p = new Phone();
    const big = 'x'.repeat(150_000);
    await s.sync({ phones: [{ t: sha(p.token), b: box, off: 0 }] });
    for (let n = 0; n < 7; n++) await s.put(box, `part${n}`, big);
    const got = [];
    let r;
    do { r = await p.box(); got.push(...r.items.map((x) => x.p)); } while (r.more);
    assert.deepEqual(got, [0, 1, 2, 3, 4, 5, 6].map((n) => `part${n}`));
  });

  it('خرابې غوښتنې سرور نه دروي', async () => {
    const p = new Phone();
    await s.sync({ phones: [{ t: sha(p.token), b: box, off: 0 }] });
    for (const raw of ['', '{', '[]', 'null', '{"items":5}', '{"items":[{"id":"x","d":"y"}]}']) {
      assert.equal((await call('POST', '/v1/commands', { token: p.token, raw })).status, 400, raw);
    }
    assert.equal((await call('GET', '/v1/box?since=-4', { token: p.token })).status, 400);
    assert.equal((await call('GET', '/v1/nope')).status, 404);
    assert.equal((await call('POST', '/v1/claim', { raw: `{"id":"${'a'.repeat(9000)}"}` })).status, 400);
    assert.equal((await s.sync({ top: 1, puts: [{ b: 'nope', p: 'x', v: 1 }] })).status, 400);
    assert.equal((await p.send({ id: id(), d: 'x'.repeat(30_000) })).status, 400);
    assert.equal((await p.box()).status, 200);
  });

  it('یو تلیفون پوست‌بکس نه شي ډکولی', async () => {
    const p = new Phone();
    await s.sync({ phones: [{ t: sha(p.token), b: box, off: 0 }] });
    const many = (n) => Array.from({ length: n }, () => ({ id: id(), d: 'x' }));
    assert.equal((await p.send(...many(50))).status, 200);
    assert.equal((await p.send(...many(20))).status, 429);
  });

  it('زاړه شیان پاکېږي', async () => {
    const i = invite(box);
    await s.sync({ invites: [i] });
    const p = new Phone();
    await p.claim(i.id);
    await p.send({ id: id(), d: 'x' });
    clock += 60 * 86_400_000;
    await s.sync();
    assert.equal((await db.all('SELECT COUNT(*) AS n FROM invites'))[0].n, 0);
    assert.equal((await db.all('SELECT COUNT(*) AS n FROM commands'))[0].n, 0);
    assert.equal((await p.box()).status, 200, 'خو تلیفون نښتی پاتې دی — تل');
  });
});

describe('پاڼې', () => {
  before(() => start({ apkUrl: 'https://example.com/a.apk' }));
  after(stop);
  test('د بلنې پاڼه په څلورو ژبو کې، بې بهرنیو فایلونو', async () => {
    const r = await fetch(`${base}/j`);
    const t = await r.text();
    assert.equal(r.status, 200);
    for (const w of ['بلنه', 'دعوت', 'invited', 'دعتك', 'schoollink://join']) assert.ok(t.includes(w), w);
    assert.ok(!/(src|href)="https?:/.test(t));
    assert.match(r.headers.get('content-security-policy'), /default-src 'none'/);
  });
  test('د اپ لینک، کور، ورکه پاڼه', async () => {
    const r = await fetch(`${base}/app`, { redirect: 'manual' });
    assert.equal(r.headers.get('location'), 'https://example.com/a.apk');
    assert.equal((await fetch(base)).status, 200);
    assert.equal((await fetch(`${base}/x`)).status, 404);
  });
});

test('بند پوست‌بکس: یوازې هغه ښوونځی چې کلي لري', async () => {
  await start({ registerKey: 'k1' });
  try {
    assert.equal((await new School().register()).status, 403);
    assert.equal((await new School().register({ key: 'k1' })).status, 200);
  } finally { await stop(); }
});

test('ډېرې غوښتنې له یوې پتې ورو کېږي', async () => {
  await start({ perMinute: 5 });
  try {
    const got = [];
    for (let n = 0; n < 7; n++) got.push((await call('GET', '/v1/ping')).status);
    assert.deepEqual(got, [200, 200, 200, 200, 200, 429, 429]);
  } finally { await stop(); }
});

test('FCM: رښتیا لاسلیک، یو ځل توکن، تش پیغام، ورک شوی اپ', async () => {
  const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const { createVerify } = await import('node:crypto');
  const asked = [];
  const fake = createServer((req, res) => {
    let b = '';
    req.on('data', (d) => (b += d)).on('end', () => {
      asked.push({ url: req.url, auth: req.headers.authorization, b });
      const to = req.url === '/token' ? null : JSON.parse(b).message.token;
      res.writeHead(to === 'dead' ? 404 : 200, { 'content-type': 'application/json' });
      res.end(JSON.stringify(req.url === '/token' ? { access_token: 'T', expires_in: 3600 } : {}));
    });
  });
  await new Promise((r) => fake.listen(0, r));
  const host = `http://127.0.0.1:${fake.address().port}`;
  const push = createFcm({
    client_email: 'x@y', project_id: 'proj', token_uri: `${host}/token`,
    private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
  }, { api: host });
  assert.equal(await push('live', 'S1'), 'ok');
  assert.equal(await push('dead', 'S1'), 'gone');
  assert.equal(asked.filter((a) => a.url === '/token').length, 1);
  const jwt = new URLSearchParams(asked[0].b).get('assertion').split('.');
  assert.ok(createVerify('RSA-SHA256').update(`${jwt[0]}.${jwt[1]}`).verify(publicKey, jwt[2], 'base64url'));
  const m = JSON.parse(asked[1].b).message;
  assert.equal(asked[1].url, '/v1/projects/proj/messages:send');
  assert.equal(asked[1].auth, 'Bearer T');
  assert.deepEqual(m.data, { t: 'sync', s: 'S1' });
  assert.equal(m.notification, undefined, 'ګوګل ته هېڅ متن نه ځي');
  fake.close();
  assert.throws(() => pushConfig('{"apiKey":"x"}'), /appId/);
});

describe('زوړ بیک‌اپ، او د Wi‑Fi تلیفونونه', () => {
  beforeEach(() => start());
  afterEach(stop);
  const link = async (max = 3) => {
    const s = new School();
    await s.register();
    const box = id(), invite = id();
    await s.sync({ top: 1, puts: [{ b: box, p: 'head', v: 1, d: 'x' }], invites: [{ id: invite, b: box, d: 'i', ttl: 3_600_000, max }] });
    return { s, box, invite };
  };

  test('له بیک‌اپ وروسته ښوونځی ټول تلیفونونه بیا پېژني', async () => {
    const { s, invite } = await link();
    const [a, b] = [new Phone(), new Phone()];
    await a.claim(invite);
    await b.claim(invite);
    let r = await s.sync();
    assert.equal(r.claims.length, 2);
    await s.sync({ told: [sha(a.token), sha(b.token)] });
    assert.equal((await s.sync()).claims.length, 0);
    r = await s.sync({ resync: true });
    assert.equal(r.claims.length, 2, 'دواړه بیا راغلل');
  });

  test('لرې شوی تلیفون له بیا ښودلو سره نه راژوندی کېږي', async () => {
    const { s, box, invite } = await link();
    const p = new Phone();
    await p.claim(invite);
    await s.sync({ phones: [{ t: sha(p.token), b: box, os: 'android', off: 1 }] });
    assert.equal((await p.box()).status, 410);
    // زوړ بیک‌اپ لا هغه «ژوندی» ګڼي.
    await s.sync({ resync: true, phones: [{ t: sha(p.token), b: box, os: 'android', off: 0 }] });
    assert.equal((await p.box()).status, 410);
    assert.equal((await s.sync()).claims.length, 0);
  });

  test('په Wi‑Fi کې نښتی تلیفون له کوره هم کار کوي', async () => {
    const { s, box } = await link();
    const p = new Phone();
    assert.equal((await p.box()).status, 401, 'لا نه پېژني — خو «لرې شوی» نه دی');
    await s.sync({ phones: [{ t: sha(p.token), b: box, os: 'android', off: 0 }] });
    assert.equal((await p.box()).items.length, 1);
    assert.equal((await s.sync()).claims.length, 0, 'ښوونځی يې لا دمخه پېژني');
  });
});

test('د ډیسکټاپ د بلنې پاڼې له pages.js سره یو شان دي (node export-pages.mjs)', () => {
  const at = (n) => readFileSync(new URL(`../../desktop/assets/link/${n}`, import.meta.url), 'utf8');
  assert.equal(at('join.html'), landingHtml({ apkUrl: '/app' }, 'join'));
  assert.equal(at('join-noapp.html'), landingHtml({}, 'join'));
  assert.equal(at('home.html'), landingHtml({}, 'home'));
});
