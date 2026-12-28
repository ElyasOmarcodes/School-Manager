// د بلنې پاڼه د ډیسکټاپ پروګرام ته هم ځي — په Wi‑Fi کې هماغه کمپیوټر يې
// ورکوي. د pages.js له بدلولو وروسته: `node export-pages.mjs`
import { mkdirSync, writeFileSync } from 'node:fs';
import { landingHtml } from './pages.js';

const dir = new URL('../desktop/assets/link/', import.meta.url);
mkdirSync(dir, { recursive: true });
export const files = {
  'join.html': landingHtml({ apkUrl: '/app' }, 'join'),
  'join-noapp.html': landingHtml({}, 'join'),
  'home.html': landingHtml({}, 'home'),
};
for (const [name, body] of Object.entries(files)) writeFileSync(new URL(name, dir), body);
