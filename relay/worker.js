// پوست‌بکس پر Cloudflare — وړیا پلان د یوه لوی ښوونځي لپاره بس دی.
// لارښود: docs/MOBILE-CLOUD.md («پوست‌بکس چالانول»).
import { createRelay } from './core.js';
import { createFcm, pushConfig } from './fcm.js';

const d1 = (db) => ({
  async all(sql, params = []) {
    return (await db.prepare(sql).bind(...params).all()).results;
  },
  async batch(list) {
    await db.batch(list.map(([sql, params]) => db.prepare(sql).bind(...params)));
  },
});

let handle;

export default {
  fetch(request, env) {
    handle ??= createRelay(d1(env.DB), {
      apkUrl: env.APK_URL,
      registerKey: env.REGISTER_KEY,
      push: env.FCM_ACCOUNT ? createFcm(JSON.parse(env.FCM_ACCOUNT)) : undefined,
      pushConfig: pushConfig(env.FCM_APP),
    });
    return handle(request);
  },
};
