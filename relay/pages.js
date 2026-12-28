// هغه پاڼه چې د بلنې لینک يې په براوزر کې پرانیزي: `/j#کوډ`.
//
// کوډ له `#` وروسته دی، نو براوزر يې سرور ته نه لېږي — یوازې همدا پاڼه،
// د کارن په تلیفون کې، يې لولي. هېڅ بهرنی فایل، فونټ یا شمېرونکی نشته.

const html = (body, status = 200) =>
  new Response(body, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'referrer-policy': 'no-referrer',
      'x-content-type-options': 'nosniff',
      'content-security-policy':
        "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    },
  });

export function landing(url, options) {
  if (url.pathname === '/app' || url.pathname === '/app.apk') {
    return options.apkUrl
      ? Response.redirect(options.apkUrl, 302)
      : html(landingHtml(options, 'noapp'), 404);
  }
  if (url.pathname === '/robots.txt') return new Response('User-agent: *\nDisallow: /\n');
  if (url.pathname.endsWith('/j')) return html(landingHtml(options, 'join'));
  if (url.pathname === '/') return html(landingHtml(options, 'home'));
  return html(landingHtml(options, 'lost'), 404);
}

const TEXT = {
  ps: {
    dir: 'rtl', name: 'پښتو',
    title: 'د ښوونځي اپ', join: 'ښوونځي تاسو ته بلنه درکړې ده',
    s1: 'اپ نصب کړئ', s1b: 'یو ځل، وړیا.', get: 'اپ ډاونلوډ کړئ',
    s2: 'اپ پرانیزئ', s2b: 'دا تڼۍ ووهئ — نور هر څه پخپله کېږي.', open: 'په اپ کې يې پرانیزئ',
    code: 'یا په اپ کې دا کوډ ولیکئ', copy: 'کاپي', copied: 'کاپي شو',
    bad: 'دا لینک نیمګړی دی. له ښوونځي بل وغواړئ، یا د پاڼې QR بیا سکین کړئ.',
    ask: 'د اپ فایل له ښوونځي وغواړئ.',
    home: 'دا د ښوونځي پوست‌بکس دی. د ښوونځي کمپیوټر دلته تړلي پیغامونه پرېږدي او د والدینو تلیفونونه يې اخلي. دلته هېڅ نوم یا نمره نه لوستل کېږي.',
    lost: 'دا پاڼه نشته.',
  },
  fa: {
    dir: 'rtl', name: 'دری',
    title: 'اپ مکتب', join: 'مکتب شما را دعوت کرده است',
    s1: 'اپ را نصب کنید', s1b: 'یک بار، رایگان.', get: 'دانلود اپ',
    s2: 'اپ را باز کنید', s2b: 'این دکمه را بزنید — باقی کارها خودکار است.', open: 'در اپ باز کنید',
    code: 'یا این کود را در اپ بنویسید', copy: 'کاپی', copied: 'کاپی شد',
    bad: 'این لینک ناقص است. از مکتب لینک دیگر بخواهید، یا QR ورق را دوباره سکن کنید.',
    ask: 'فایل اپ را از مکتب بخواهید.',
    home: 'این صندوق پستی مکتب است. کمپیوتر مکتب پاکت‌های بسته را اینجا می‌گذارد و تلفون والدین آن را می‌گیرد. هیچ نام یا نمره‌ای اینجا خوانده نمی‌شود.',
    lost: 'این صفحه وجود ندارد.',
  },
  en: {
    dir: 'ltr', name: 'English',
    title: 'School app', join: 'Your school has invited you',
    s1: 'Install the app', s1b: 'Once, free of charge.', get: 'Download the app',
    s2: 'Open the app', s2b: 'Press this button — the rest happens by itself.', open: 'Open in the app',
    code: 'Or type this code in the app', copy: 'Copy', copied: 'Copied',
    bad: 'This link is incomplete. Ask the school for a new one, or scan the QR on the sheet again.',
    ask: 'Ask the school for the app file.',
    home: 'This is the school post box. The school computer leaves sealed packets here and parents’ phones collect them. No name or mark can be read here.',
    lost: 'This page does not exist.',
  },
  ar: {
    dir: 'rtl', name: 'العربية',
    title: 'تطبيق المدرسة', join: 'دعتك المدرسة',
    s1: 'ثبّت التطبيق', s1b: 'مرة واحدة، مجانًا.', get: 'تنزيل التطبيق',
    s2: 'افتح التطبيق', s2b: 'اضغط هذا الزر — والباقي يتم تلقائيًا.', open: 'افتح في التطبيق',
    code: 'أو اكتب هذا الرمز في التطبيق', copy: 'نسخ', copied: 'تم النسخ',
    bad: 'هذا الرابط ناقص. اطلب رابطًا آخر من المدرسة، أو امسح رمز QR من الورقة مرة أخرى.',
    ask: 'اطلب ملف التطبيق من المدرسة.',
    home: 'هذا صندوق بريد المدرسة. يضع حاسوب المدرسة هنا مغلفات مغلقة وتأخذها هواتف أولياء الأمور. لا يُقرأ هنا أي اسم أو درجة.',
    lost: 'هذه الصفحة غير موجودة.',
  },
};

export const landingHtml = (options, kind) => `<!doctype html>
<html lang="ps" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>${TEXT.ps.title}</title>
<style>
:root{--ink:#17163a;--mute:#6b6a85;--line:#e6e6f0;--bg:#f5f5fb;--card:#fff;--go:#4f46e5;--soft:#eeecfd}
@media(prefers-color-scheme:dark){:root{--ink:#f1f1f8;--mute:#a3a2bd;--line:#2f2e4a;--bg:#121126;--card:#1c1b36;--go:#7c73ff;--soft:#2a2850}}
*{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;background:var(--bg);color:var(--ink);font:16px/1.75 system-ui,"Segoe UI",Tahoma,"Noto Naskh Arabic",sans-serif}
main{width:100%;max-width:440px;padding:20px 18px 40px}
nav{display:flex;gap:6px;justify-content:center;padding:16px 0 4px;flex-wrap:wrap}
nav button{border:0;background:none;color:var(--mute);font:inherit;font-size:14px;padding:4px 12px;border-radius:9px}
nav button[aria-pressed=true]{background:var(--soft);color:var(--go);font-weight:600}
.mark{width:64px;height:64px;border-radius:18px;margin:18px auto 14px;display:grid;place-items:center;background:linear-gradient(135deg,#4f46e5,#8b5cf6)}
h1{font-size:23px;line-height:1.5;text-align:center;margin:0 0 20px}
section{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:18px;margin:0 0 12px}
.step{display:flex;gap:12px;align-items:flex-start}.step b{flex:none;width:30px;height:30px;border-radius:50%;background:var(--soft);color:var(--go);display:grid;place-items:center;font-size:15px}
.step h2{font-size:17px;margin:0}.step p{margin:0;color:var(--mute);font-size:14.5px}
.go{display:block;width:100%;margin-top:14px;padding:13px;border:0;border-radius:13px;background:var(--go);color:#fff;font:inherit;font-weight:600;text-align:center;text-decoration:none}
.go.two{background:var(--soft);color:var(--go)}
.code{direction:ltr;unicode-bidi:isolate;font-size:25px;font-weight:700;letter-spacing:1px;text-align:center;margin:8px 0 10px;font-variant-numeric:tabular-nums}
.small{color:var(--mute);font-size:14.5px;text-align:center;margin:0}
.bad{color:#b42318;text-align:center}@media(prefers-color-scheme:dark){.bad{color:#ff9b8f}}
[hidden]{display:none!important}
</style></head><body><main>
<nav id="langs"></nav>
<div class="mark"><svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 6.5C10 5 7 4.6 3.5 5v13c3.500-.4 6.500 0 8.500 1.500 2-1.500 5-1.900 8.500-1.500V5C17 4.600 14 5 12 6.500zM12 6.500V19"/></svg></div>
${
  kind === 'join'
    ? `<h1 data-t="join"></h1>
<div id="ok">
<section><div class="step"><b>1</b><div><h2 data-t="s1"></h2><p data-t="s1b"></p></div></div>${
        options.apkUrl
          ? '<a class="go two" href="/app" data-t="get"></a>'
          : '<p class="small" style="margin-top:10px" data-t="ask"></p>'
      }</section>
<section><div class="step"><b>2</b><div><h2 data-t="s2"></h2><p data-t="s2b"></p></div></div><a class="go" id="open" href="#" data-t="open"></a></section>
<section><p class="small" data-t="code"></p><div class="code" id="code"></div><button class="go two" id="copy" data-t="copy"></button></section>
</div><section id="bad" hidden><p class="bad" data-t="bad"></p></section>`
    : `<h1 data-t="title"></h1><section><p class="small" data-t="${
        kind === 'home' ? 'home' : kind === 'noapp' ? 'ask' : 'lost'
      }"></p></section>`
}
</main><script>
const T=${JSON.stringify(TEXT)};
const known=l=>T[l]?l:null;
let saved=null;try{saved=localStorage.lang}catch(e){}
const nav=(navigator.language||'').slice(0,2);
let lang=known(saved)||known(nav)||'ps';
const $=i=>document.getElementById(i);
function show(){const t=T[lang];document.documentElement.lang=lang;document.documentElement.dir=t.dir;document.title=t.title;
document.querySelectorAll('[data-t]').forEach(e=>e.textContent=t[e.dataset.t]);
$('langs').replaceChildren(...Object.keys(T).map(l=>{const b=document.createElement('button');b.textContent=T[l].name;b.lang=l;b.setAttribute('aria-pressed',l===lang);b.onclick=()=>{lang=l;try{localStorage.lang=l}catch(e){}show()};return b}))}
function code(){const c=(location.hash.match(/\\d/g)||[]).join('');if(c.length!==16)return null;let s=0;for(let i=0;i<16;i++){let x=+c[15-i];if(i%2){x*=2;if(x>9)x-=9}s+=x}return s%10?null:c}
function join(){if(!$('ok'))return;const c=code();$('ok').hidden=!c;$('bad').hidden=!!c;if(!c)return;
const base=location.origin+location.pathname.replace(/\\/j$/,'');
$('code').textContent=c.match(/.{4}/g).join(' ');
$('open').href='schoollink://join?c='+c+'&u='+encodeURIComponent(base);
$('copy').onclick=async()=>{const u=location.href;try{await navigator.clipboard.writeText(u)}catch(e){const a=document.createElement('textarea');a.value=u;document.body.append(a);a.select();document.execCommand('copy');a.remove()}$('copy').textContent=T[lang].copied;setTimeout(()=>$('copy').textContent=T[lang].copy,1600)}}
show();join();addEventListener('hashchange',join);
</script></body></html>`;
