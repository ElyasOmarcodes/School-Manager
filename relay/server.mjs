// پوست‌بکس پر خپل کمپیوټر یا VPS: `node server.mjs`
//
//   PORT=8080            دروازه
//   HOST=127.0.0.1       تلوالې یوازې همدا کمپیوټر (مخې ته Caddy/nginx، HTTPS)
//   DB=./postbox.db      فایل
//   APK_URL=https://…    د اپ د ډاونلوډ لینک
//   REGISTER_KEY=…       که وي، یوازې هغه ښوونځي منل کېږي چې دا ولري
//   FCM_ACCOUNT=./x.json د Firebase service account (اختیاري)
//   FCM_APP={"apiKey":…} د اپ لپاره عام تنظیم (اختیاري)
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';

import { createRelay } from './core.js';
import { createFcm, pushConfig } from './fcm.js';

/// د node:sqlite لپاره هماغه دوه کارونه چې D1 يې لري.
export function sqlite(path) {
  const db = new DatabaseSync(path);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL; PRAGMA busy_timeout = 5000');
  const cache = new Map();
  const prepare = (sql) => {
    let s = cache.get(sql);
    if (!s) cache.set(sql, (s = db.prepare(sql)));
    return s;
  };
  return {
    raw: db,
    close: () => db.close(),
    async all(sql, params = []) {
      return prepare(sql).all(...params);
    },
    async batch(list) {
      db.exec('BEGIN IMMEDIATE');
      try {
        for (const [sql, params] of list) {
          if (params.length) prepare(sql).run(...params);
          else db.exec(sql);
        }
        db.exec('COMMIT');
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },
  };
}

/// د یوې پتې ډېرې غوښتنې ورو کوي: د دقیقې ۳۰۰.
function limiter(max = 300) {
  let seen = new Map();
  setInterval(() => (seen = new Map()), 60_000).unref();
  return (ip) => {
    const n = (seen.get(ip) ?? 0) + 1;
    seen.set(ip, n);
    return n > max;
  };
}

export function serve({ db, port = 8080, host = '127.0.0.1', perMinute, ...options }) {
  const handle = createRelay(db, options);
  const tooMany = limiter(perMinute);
  const server = createServer(async (req, res) => {
    try {
      const ip = req.headers['x-forwarded-for']?.split(',')[0].trim() ?? req.socket.remoteAddress;
      if (tooMany(ip)) {
        res.writeHead(429, { 'content-type': 'application/json' });
        res.end('{"link":1,"error":"slow"}');
        return;
      }
      const body = ['GET', 'HEAD'].includes(req.method) ? undefined : req;
      const proto = req.headers['x-forwarded-proto'] ?? 'http';
      const request = new Request(`${proto}://${req.headers.host ?? 'localhost'}${req.url}`, {
        method: req.method,
        headers: Object.entries(req.headers).filter(([k, v]) => typeof v === 'string' && !k.startsWith(':')),
        body,
        duplex: 'half',
      });
      const r = await handle(request);
      res.writeHead(r.status, Object.fromEntries(r.headers));
      res.end(Buffer.from(await r.arrayBuffer()));
    } catch (e) {
      console.error(e);
      if (!res.headersSent) res.writeHead(500);
      res.end();
    }
  });
  return new Promise((done) => server.listen(port, host, () => done(server)));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const env = process.env;
  const db = sqlite(env.DB ?? './postbox.db');
  const account = env.FCM_ACCOUNT ? JSON.parse(readFileSync(env.FCM_ACCOUNT, 'utf8')) : null;
  const server = await serve({
    db,
    port: Number(env.PORT ?? 8080),
    host: env.HOST ?? '127.0.0.1',
    apkUrl: env.APK_URL,
    registerKey: env.REGISTER_KEY,
    push: account ? createFcm(account) : undefined,
    pushConfig: pushConfig(env.FCM_APP),
  });
  console.log(`postbox ${server.address().address}:${server.address().port}`);
  for (const s of ['SIGINT', 'SIGTERM']) {
    process.on(s, () => server.close(() => (db.close(), process.exit(0))));
  }
}
