// د ښوونځي پوست‌بکس — د کمپیوټر او د تلیفونونو ترمنځ.
//
// ښوونځی تړلي پاکټونه دلته پرېږدي، د والدینو تلیفونونه يې له هر ځایه اخلي.
// پوست‌بکس کلي نه لري: د ماشوم نوم، نمره، یا پیغام نه شي لوستلی.
//
// همدا یو فایل په دوو ځایونو کې کار کوي: Cloudflare Worker (worker.js، D1)
// او هر کمپیوټر چې Node لري (server.mjs، SQLite). هېڅ بهرنی کتابتون نشته.
//
// `db` باید دوه شیان ولري:
//   all(sql, params)            → [کرښه…]
//   batch([[sql, params], …])   → ټول یا هېڅ

import { landing } from './pages.js';

export const LINK = 1;

const LIMIT = {
  body: 1_500_000, // د ښوونځي یو پاکټ (د ډیسکټاپ خوا تر ۳۰۰ KB لېږي)
  phoneBody: 64_000,
  command: 24_000,
  waitingPerPhone: 60,
  page: 400_000, // تر دومره یو ځل تلیفون ته
  schoolBytes: 80_000_000,
  phonesPerWake: 40, // د Cloudflare وړیا پلان: تر ۵۰ بهرنیو غوښتنو په یوه ځل
};

const DAY = 86_400_000;

export const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS schools(
     id TEXT PRIMARY KEY, secret TEXT NOT NULL, instance TEXT NOT NULL,
     top INTEGER NOT NULL DEFAULT 0, bytes INTEGER NOT NULL DEFAULT 0,
     created INTEGER NOT NULL, seen INTEGER NOT NULL, swept INTEGER NOT NULL DEFAULT 0
   ) WITHOUT ROWID`,
  `CREATE TABLE IF NOT EXISTS items(
     school TEXT NOT NULL, box TEXT NOT NULL, part TEXT NOT NULL,
     v INTEGER NOT NULL, d TEXT, PRIMARY KEY(school, box, part)
   ) WITHOUT ROWID`,
  `CREATE TABLE IF NOT EXISTS invites(
     id TEXT PRIMARY KEY, school TEXT NOT NULL, box TEXT NOT NULL, d TEXT NOT NULL,
     exp INTEGER NOT NULL, max INTEGER NOT NULL, uses INTEGER NOT NULL DEFAULT 0
   ) WITHOUT ROWID`,
  `CREATE TABLE IF NOT EXISTS phones(
     token TEXT PRIMARY KEY, school TEXT NOT NULL, box TEXT NOT NULL, invite TEXT,
     n TEXT, os TEXT, push TEXT, created INTEGER NOT NULL, seen INTEGER NOT NULL,
     off INTEGER NOT NULL DEFAULT 0, told INTEGER NOT NULL DEFAULT 1
   ) WITHOUT ROWID`,
  `CREATE INDEX IF NOT EXISTS phones_box ON phones(school, box)`,
  `CREATE TABLE IF NOT EXISTS commands(
     school TEXT NOT NULL, id TEXT NOT NULL, token TEXT NOT NULL, box TEXT NOT NULL,
     d TEXT NOT NULL, at INTEGER NOT NULL, reply TEXT, done INTEGER NOT NULL DEFAULT 0,
     PRIMARY KEY(school, id)
   ) WITHOUT ROWID`,
  `CREATE INDEX IF NOT EXISTS commands_token ON commands(token, done)`,
];

const json = (body, status = 200) =>
  new Response(JSON.stringify({ link: LINK, ...body }), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
const fail = (status, error, more) => json({ error, ...more }, status);

const isId = (s) => typeof s === 'string' && /^[0-9a-f]{32}$/.test(s);
const isHash = (s) => typeof s === 'string' && /^[0-9a-f]{64}$/.test(s);
const isInt = (n) => Number.isSafeInteger(n) && n >= 0;
const isText = (s, max) => typeof s === 'string' && s.length > 0 && s.length <= max;

async function sha256(text) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
}

function same(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

async function readJson(request, max) {
  const size = Number(request.headers.get('content-length') ?? 0);
  if (size > max) return null;
  const text = await request.text();
  if (text.length > max) return null;
  try {
    const v = JSON.parse(text);
    return v && typeof v === 'object' && !Array.isArray(v) ? v : null;
  } catch {
    return null;
  }
}

const bearer = (request) => {
  const h = request.headers.get('authorization') ?? '';
  return h.startsWith('Bearer ') ? h.slice(7).trim() : '';
};

/// options: { registerKey, apkUrl, push, pushConfig, now }
export function createRelay(db, options = {}) {
  const now = options.now ?? (() => Date.now());
  let ready;
  const prepare = () =>
    (ready ??= db.batch(SCHEMA.map((s) => [s, []])).catch((e) => {
      ready = undefined;
      throw e;
    }));

  // ── ښوونځی ────────────────────────────────────────────────

  async function register(request) {
    const b = await readJson(request, 4000);
    if (!b || !isId(b.id) || !isHash(b.secret) || !isId(b.instance)) return fail(400, 'bad');
    if (options.registerKey && b.key !== options.registerKey) return fail(403, 'key');
    const [old] = await db.all('SELECT secret FROM schools WHERE id = ?', [b.id]);
    if (old && !same(old.secret, b.secret)) return fail(409, 'taken');
    if (!old) {
      const t = now();
      await db.batch([
        ['INSERT OR IGNORE INTO schools(id, secret, instance, created, seen) VALUES(?, ?, ?, ?, ?)',
          [b.id, b.secret, b.instance, t, t]],
      ]);
    }
    return json({ ok: true });
  }

  async function school(request) {
    const [id, secret] = bearer(request).split('.');
    if (!isId(id) || !secret) return null;
    const [row] = await db.all('SELECT * FROM schools WHERE id = ?', [id]);
    return row && same(row.secret, await sha256(secret)) ? row : null;
  }

  /// د ښوونځي یوازینۍ غوښتنه: نوي پاکټونه پرېږده، غوښتنې واخله.
  async function sync(request) {
    const s = await school(request);
    if (!s) return fail(401, 'school');
    const b = await readJson(request, LIMIT.body);
    if (!b || !isId(b.instance) || !isInt(b.from)) return fail(400, 'bad');

    // د ډیټابیس کاپي پر دوو کمپیوټرونو؟ یوازې یو يې رسمي دی.
    if (s.instance !== b.instance && b.takeover !== true) {
      return fail(409, 'instance', { seen: s.seen });
    }
    // دواړه خواوې باید پر دې یوه خوله وي چې تر اوسه څه رسېدلي.
    if (s.top !== b.from) return fail(409, 'top', { top: s.top });

    const puts = Array.isArray(b.puts) ? b.puts : [];
    const top = b.top ?? b.from;
    if (!isInt(top) || top < b.from) return fail(400, 'top');
    for (const p of puts) {
      if (!isId(p.b) || !isText(p.p, 80) || !isInt(p.v) || p.v > top) return fail(400, 'put');
      if (p.d != null && typeof p.d !== 'string') return fail(400, 'put');
    }
    for (const i of Array.isArray(b.invites) ? b.invites : []) {
      if (!isId(i.id) || !isId(i.b) || !isText(i.d, 8000)) return fail(400, 'invite');
      if (!Number.isSafeInteger(i.ttl) || !isInt(i.max)) return fail(400, 'invite');
    }
    if (puts.length && s.bytes > LIMIT.schoolBytes) return fail(413, 'full');

    const t = now();
    const id = s.id;
    const work = [];
    if (puts.length) {
      work.push([
        `INSERT INTO items(school, box, part, v, d)
         SELECT ?1, json_extract(value, '$.b'), json_extract(value, '$.p'),
                json_extract(value, '$.v'), json_extract(value, '$.d')
         FROM json_each(?2) WHERE 1
         ON CONFLICT(school, box, part) DO UPDATE SET v = excluded.v, d = excluded.d`,
        [id, JSON.stringify(puts)],
      ]);
    }
    if (b.invites?.length) {
      work.push([
        `INSERT INTO invites(id, school, box, d, exp, max)
         SELECT json_extract(value, '$.id'), ?1, json_extract(value, '$.b'),
                json_extract(value, '$.d'), ?3 + json_extract(value, '$.ttl'), json_extract(value, '$.max')
         FROM json_each(?2) WHERE 1
         ON CONFLICT(id) DO UPDATE SET d = excluded.d, exp = excluded.exp, max = excluded.max
         WHERE school = excluded.school`,
        // د پای وخت د **پوست‌بکس** په ساعت: د ښوونځي کمپیوټر ساعت ډېر
        // وخت غلط وي (زړه بېټرۍ)، او بلنه به له جوړېدو سره «زړه» وه.
        [id, JSON.stringify(b.invites), t],
      ]);
    }
    if (b.phones?.length) {
      // هغه تلیفونونه چې په ښوونځي کې نښتي، یا لرې شوي.
      work.push([
        `INSERT INTO phones(token, school, box, os, created, seen, off)
         SELECT json_extract(value, '$.t'), ?1, json_extract(value, '$.b'),
                json_extract(value, '$.os'), ?3, ?3, json_extract(value, '$.off')
         FROM json_each(?2) WHERE 1
         ON CONFLICT(token) DO UPDATE SET off = MAX(off, excluded.off),
           push = CASE WHEN excluded.off THEN NULL ELSE push END
         WHERE school = excluded.school`,
        [id, JSON.stringify(b.phones), t],
      ]);
    }
    // ډیټابیس له زوړ بیک‌اپه راغی: ټول تلیفونونه بیا ورښیو، چې هغه هم
    // وپېژني چې وروسته نښتي وو.
    if (b.resync === true) {
      work.push(['UPDATE phones SET told = 0 WHERE school = ? AND off = 0', [id]]);
    }
    if (b.told?.length) {
      work.push([
        `UPDATE phones SET told = 1
         WHERE school = ?1 AND token IN (SELECT value FROM json_each(?2))`,
        [id, JSON.stringify(b.told)],
      ]);
    }
    if (b.replies?.length) {
      work.push([
        `INSERT INTO commands(school, id, token, box, d, at, reply, done)
         SELECT ?1, json_extract(value, '$.id'), '', '', '', ?3, json_extract(value, '$.d'), 1
         FROM json_each(?2) WHERE 1
         ON CONFLICT(school, id) DO UPDATE SET reply = excluded.reply, done = 1, d = ''`,
        [id, JSON.stringify(b.replies), t],
      ]);
    }
    // د ورځې یو ځل پاکول، او د ځای حساب.
    const sweep = t - s.swept > DAY;
    if (sweep) {
      work.push(['DELETE FROM invites WHERE school = ? AND exp < ?', [id, t - 7 * DAY]]);
      work.push(['DELETE FROM commands WHERE school = ? AND at < ?', [id, t - 45 * DAY]]);
      work.push(['DELETE FROM phones WHERE school = ? AND off = 1 AND seen < ?', [id, t - 90 * DAY]]);
    }
    work.push([
      `UPDATE schools SET top = ?2, seen = ?3, instance = ?4
         ${sweep ? ", swept = ?3, bytes = (SELECT COALESCE(SUM(LENGTH(d)), 0) FROM items WHERE school = ?1)" : ''}
       WHERE id = ?1`,
      [id, top, t, b.instance],
    ]);
    await db.batch(work);

    let woken;
    if (Array.isArray(b.wake) && b.wake.length) woken = await wake(id, b.wake);

    const [commands, claims, seen] = await Promise.all([
      db.all(
        'SELECT id, token AS t, box AS b, d, at FROM commands WHERE school = ? AND done = 0 ORDER BY at LIMIT 100',
        [id],
      ),
      db.all(
        `SELECT token AS t, box AS b, invite AS i, n, os, created AS at FROM phones
         WHERE school = ? AND told = 0 AND off = 0 LIMIT 200`,
        [id],
      ),
      isInt(b.seenSince)
        ? db.all(
            `SELECT token AS t, seen AS at, off FROM phones
             WHERE school = ? AND seen > ? ORDER BY seen LIMIT 500`,
            [id, b.seenSince],
          )
        : [],
    ]);
    return json({ ok: true, top, now: t, commands, claims, seen, wake: woken });
  }

  /// د تلیفونونو راویښول. پکې هېڅ متن نشته — یوازې «راشه، نوي پاکټونه شته».
  async function wake(school, boxes) {
    if (!options.push) return { sent: 0, rest: [] };
    const rows = await db.all(
      `SELECT token, box, push FROM phones
       WHERE school = ?1 AND off = 0 AND push IS NOT NULL
         AND box IN (SELECT value FROM json_each(?2)) ORDER BY box`,
      [school, JSON.stringify(boxes)],
    );
    const go = rows.slice(0, LIMIT.phonesPerWake);
    const rest = [...new Set(rows.slice(LIMIT.phonesPerWake).map((r) => r.box))];
    const result = await Promise.all(
      go.map((r) => options.push(r.push, school).catch(() => 'error')),
    );
    const gone = go.filter((_, i) => result[i] === 'gone').map((r) => r.token);
    if (gone.length) {
      await db.batch([
        ['UPDATE phones SET push = NULL WHERE token IN (SELECT value FROM json_each(?))',
          [JSON.stringify(gone)]],
      ]);
    }
    return { sent: result.filter((r) => r === 'ok').length, rest };
  }

  // ── تلیفون ────────────────────────────────────────────────

  async function claim(request) {
    const b = await readJson(request, 4000);
    if (!b || !isId(b.id) || !isHash(b.token)) return fail(400, 'bad');
    if (b.n != null && !isText(b.n, 600)) return fail(400, 'bad');
    const [i] = await db.all('SELECT * FROM invites WHERE id = ?', [b.id]);
    if (!i) return fail(404, 'unknown');
    // هماغه تلیفون بیا؟ (ځواب په لار کې ورک شوی و.) بیا يې ورکړه.
    const [mine] = await db.all('SELECT invite, off FROM phones WHERE token = ?', [b.token]);
    if (mine) return mine.invite === b.id && !mine.off ? json({ d: i.d }) : fail(409, 'token');
    const t = now();
    if (i.exp < t || i.uses >= i.max) return fail(410, 'used');
    await db.batch([
      ['UPDATE invites SET uses = uses + 1 WHERE id = ?', [b.id]],
      [
        `INSERT INTO phones(token, school, box, invite, n, os, created, seen, told)
         VALUES(?, ?, ?, ?, ?, ?, ?, ?, 0)`,
        [b.token, i.school, i.box, b.id, b.n ?? null, isText(b.os, 20) ? b.os : null, t, t],
      ],
    ]);
    return json({ d: i.d });
  }

  /// `[تلیفون, null]` یا `[null, ځواب]`.
  async function phone(request) {
    const token = bearer(request);
    if (!token) return [null, fail(401, 'token')];
    const [p] = await db.all('SELECT * FROM phones WHERE token = ?', [await sha256(token)]);
    if (!p) return [null, fail(401, 'token')];
    if (p.off) return [null, fail(410, 'off')];
    return [p, null];
  }

  async function box(request, url) {
    const [p, no] = await phone(request);
    if (no) return no;
    const since = Number(url.searchParams.get('since') ?? 0);
    if (!isInt(since)) return fail(400, 'since');
    const wait = (url.searchParams.get('r') ?? '').split(',').filter(isId).slice(0, 60);
    const t = now();
    const [items, replies, [s]] = await Promise.all([
      db.all(
        `SELECT part AS p, v, d FROM items
         WHERE school = ? AND box = ? AND v > ? AND (d IS NOT NULL OR ? > 0) ORDER BY v`,
        [p.school, p.box, since, since],
      ),
      wait.length
        ? db.all(
            `SELECT id, reply AS d FROM commands WHERE school = ?1 AND done = 1
             AND id IN (SELECT value FROM json_each(?2))`,
            [p.school, JSON.stringify(wait)],
          )
        : [],
      db.all('SELECT seen FROM schools WHERE id = ?', [p.school]),
      // د هر ځل لیکل ګران دي؛ د ساعت یو ځل بس دي.
      t - p.seen > 3_600_000
        ? db.batch([['UPDATE phones SET seen = ? WHERE token = ?', [t, p.token]]])
        : null,
    ]);
    let bytes = 0;
    let n = 0;
    while (n < items.length && (n === 0 || bytes < LIMIT.page)) bytes += items[n++].d?.length ?? 0;
    const page = items.slice(0, n);
    return json({
      v: page.length ? page[page.length - 1].v : since,
      items: page,
      more: n < items.length,
      replies: replies.filter((r) => r.d != null),
      seen: s?.seen,
      push: options.pushConfig,
    });
  }

  async function commands(request) {
    const [p, no] = await phone(request);
    if (no) return no;
    const b = await readJson(request, LIMIT.phoneBody);
    const items = b?.items;
    if (!Array.isArray(items) || items.length > 50) return fail(400, 'bad');
    for (const c of items) {
      if (!isId(c.id) || !isText(c.d, LIMIT.command)) return fail(400, 'bad');
    }
    const [{ n }] = await db.all(
      'SELECT COUNT(*) AS n FROM commands WHERE token = ? AND done = 0',
      [p.token],
    );
    if (n + items.length > LIMIT.waitingPerPhone) return fail(429, 'waiting');
    const t = now();
    await db.batch(
      items.map((c) => [
        // هماغه غوښتنه دوه ځله راغله؟ یو ځل يې ساته.
        `INSERT INTO commands(school, id, token, box, d, at) VALUES(?, ?, ?, ?, ?, ?)
         ON CONFLICT(school, id) DO NOTHING`,
        [p.school, c.id, p.token, p.box, c.d, t],
      ]),
    );
    return json({ ok: true });
  }

  async function setPush(request) {
    const [p, no] = await phone(request);
    if (no) return no;
    const b = await readJson(request, 8000);
    if (!b || (b.token != null && !isText(b.token, 4096))) return fail(400, 'bad');
    await db.batch([['UPDATE phones SET push = ? WHERE token = ?', [b.token ?? null, p.token]]]);
    return json({ ok: true });
  }

  async function unlink(request) {
    const [p, no] = await phone(request);
    if (no) return no;
    await db.batch([
      ['UPDATE phones SET off = 1, push = NULL, seen = ? WHERE token = ?', [now(), p.token]],
    ]);
    return json({ ok: true });
  }

  const routes = {
    'GET /v1/ping': () => json({ ok: true, relay: true }),
    'POST /v1/schools': register,
    'POST /v1/sync': sync,
    'POST /v1/claim': claim,
    'GET /v1/box': box,
    'POST /v1/commands': commands,
    'POST /v1/push': setPush,
    'POST /v1/unlink': unlink,
  };

  return async function handle(request) {
    const url = new URL(request.url);
    try {
      if (request.method === 'GET' && !url.pathname.startsWith('/v1/')) {
        return landing(url, options);
      }
      const route = routes[`${request.method} ${url.pathname}`];
      if (!route) return fail(404, 'path');
      await prepare();
      return await route(request, url);
    } catch (e) {
      // د تېروتنې متن یوازې د خاوند په log کې — نه د غوښتونکي مخې ته.
      console.error(url.pathname, e?.stack ?? e);
      return fail(503, 'busy');
    }
  };
}
