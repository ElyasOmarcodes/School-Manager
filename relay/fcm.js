// د اندروید چټکه خبرتیا (Firebase Cloud Messaging، HTTP v1) — اختیاري.
//
// پیغام تش دی: «راشه، نوي پاکټونه شته». تلیفون يې پخپله اخلي، پخپله يې
// پرانیزي، او خبرتیا پخپله لیکي. نو نه ګوګل او نه موږ پوهېږو چې څه پکې دي.

const b64url = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const text = (s) => new TextEncoder().encode(s);

function der(pem) {
  const b = atob(pem.replace(/-----[^-]+-----/g, '').replace(/\s/g, ''));
  return Uint8Array.from(b, (c) => c.charCodeAt(0));
}

/// `account` = د Firebase د service account JSON.
export function createFcm(account, { fetch: go = fetch, api = 'https://fcm.googleapis.com' } = {}) {
  let access; // { token, until }

  async function token() {
    const now = Math.floor(Date.now() / 1000);
    if (access && access.until > now + 60) return access.token;
    const head = b64url(text(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
    const body = b64url(text(JSON.stringify({
      iss: account.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: account.token_uri,
      iat: now,
      exp: now + 3600,
    })));
    const key = await crypto.subtle.importKey(
      'pkcs8', der(account.private_key),
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'],
    );
    const sign = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, text(`${head}.${body}`));
    const r = await go(account.token_uri, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: `${head}.${body}.${b64url(sign)}`,
      }),
    });
    if (!r.ok) throw new Error(`FCM token: ${r.status}`);
    const j = await r.json();
    access = { token: j.access_token, until: now + j.expires_in };
    return access.token;
  }

  /// `ok` | `gone` (اپ لرې شوی) | `error`
  return async function push(device, school) {
    const r = await go(`${api}/v1/projects/${account.project_id}/messages:send`, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${await token()}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token: device,
          data: { t: 'sync', s: school },
          // HIGH: تلیفون که ویده هم وي، راویښېږي. یوه ورځ انتظار کوي.
          android: { priority: 'HIGH', ttl: '86400s', collapse_key: 'sync' },
        },
      }),
    });
    if (r.ok) return 'ok';
    if (r.status === 404) return 'gone';
    if (r.status === 400) {
      const e = await r.text();
      return e.includes('INVALID_ARGUMENT') && e.includes('token') ? 'gone' : 'error';
    }
    return 'error';
  };
}

/// هغه عامې شمېرې چې د تلیفون اپ يې Firebase ته د نښلولو لپاره غواړي.
export function pushConfig(text) {
  if (!text) return undefined;
  const c = JSON.parse(text);
  for (const k of ['apiKey', 'appId', 'messagingSenderId', 'projectId']) {
    if (!c[k]) throw new Error(`FCM_APP: «${k}» نشته`);
  }
  return c;
}
