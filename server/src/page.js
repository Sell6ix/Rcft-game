// Страница приглашения /j/123456. На Android ссылку обычно открывает сама игра (assetLinks), а сюда попадают те,
// у кого игры нет, стоит старая версия или мессенджер показал ссылку в своём окне.
const PACKAGE = "io.github.sell6ix.rcft";
const APK = "https://github.com/Sell6ix/Rcft-game/raw/claude/project-thread-37o6dt/Rcft.apk";
const ZIP = "https://github.com/Sell6ix/Rcft-game/raw/claude/project-thread-bh5zi4/rcft_windows.zip";
// Отпечаток сертификата, которым подписан APK (не секрет): по нему Android верит, что сайт и игра — одно целое.
const CERT = "F6:7C:62:E5:53:14:FE:E5:7B:03:84:C3:95:62:1C:A1:00:70:44:50:84:E4:1A:E6:CD:F7:7E:C9:22:43:BA:7C";

export const assetLinks = [
  { relation: ["delegate_permission/common.handle_all_urls"], target: { namespace: "android_app", package_name: PACKAGE, sha256_cert_fingerprints: [CERT] } },
];

const T = {
  ru: {
    title: "Вас зовут в Rcft",
    desc: (c) => `Танковые бои с друзьями. Код комнаты: ${c}`,
    code: "Код комнаты",
    in: (m) => `${m.name ? m.name + " · " : ""}игроков: ${m.n} из ${m.max}`,
    started: "Матч уже идёт. Войти можно, когда он закончится.",
    closed: "Эта комната уже закрыта. Попросите друга прислать новую ссылку.",
    open: "Открыть игру",
    copy: "Скопировать код",
    copied: "Скопировано",
    noApp: "Игра не открылась? Значит, её ещё нет на этом устройстве или стоит старая версия.",
    apk: "Скачать для Android",
    zip: "Скачать для Windows",
    apkHelp: "Откройте скачанный файл и разрешите установку. Потом вернитесь сюда и нажмите «Открыть игру».",
    zipHelp: "Распакуйте архив и запустите Rcft.exe. В игре нажмите «Играть онлайн» и введите код.",
    ver: (v) => `У друга версия ${v}. Нужна такая же.`,
    other: "Rcft работает на Android и Windows. Откройте эту ссылку там.",
  },
  en: {
    title: "You're invited to Rcft",
    desc: (c) => `Tank battles with friends. Room code: ${c}`,
    code: "Room code",
    in: (m) => `${m.name ? m.name + " · " : ""}players: ${m.n} of ${m.max}`,
    started: "The match is already on. You can join when it ends.",
    closed: "This room is closed. Ask your friend for a new link.",
    open: "Open the game",
    copy: "Copy the code",
    copied: "Copied",
    noApp: "Nothing opened? Then the game isn't on this device yet, or it's an old version.",
    apk: "Download for Android",
    zip: "Download for Windows",
    apkHelp: "Open the downloaded file and allow the install. Then come back here and tap “Open the game”.",
    zipHelp: "Unzip the archive and run Rcft.exe. In the game press “Play online” and enter the code.",
    ver: (v) => `Your friend has version ${v}. You need the same one.`,
    other: "Rcft runs on Android and Windows. Open this link there.",
  },
};

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

export function invitePage(req, code, room) {
  const lang = /^\s*(ru|uk|be|kk)/i.test(req.headers.get("accept-language") ?? "ru") ? "ru" : "en";
  const t = T[lang];
  const ua = req.headers.get("user-agent") ?? "";
  const os = /android/i.test(ua) ? "android" : /windows/i.test(ua) ? "windows" : /iphone|ipad|mac os/i.test(ua) ? "apple" : "";
  const nice = code.slice(0, 3) + " " + code.slice(3);
  const self = new URL(req.url).origin + "/j/" + code;
  // intent: понимает Chrome и большинство встроенных окон; нет игры — остаёмся на этой же странице
  const link = os === "android" ? `intent://join/${code}#Intent;scheme=rcft;package=${PACKAGE};S.browser_fallback_url=${encodeURIComponent(self + "#get")};end` : `rcft://join/${code}`;
  const state = !room ? t.closed : room.open ? t.in(room) : t.started;
  const get = [];
  if (os !== "windows" && os !== "apple") get.push(`<a class="b" href="${APK}">${t.apk}</a><p>${t.apkHelp}</p>`);
  if (os !== "android" && os !== "apple") get.push(`<a class="b" href="${ZIP}">${t.zip}</a><p>${t.zipHelp}</p>`);
  const html = `<!doctype html>
<html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>${t.title}</title>
<meta property="og:title" content="${t.title}"><meta property="og:description" content="${esc(t.desc(nice))}">
<style>
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;padding:20px;background:#1f3a24;color:#fff;font:17px/1.45 system-ui,sans-serif}
main{width:100%;max-width:420px;padding:26px 22px;border-radius:20px;background:#141a26;text-align:center}
h1{margin:0 0 14px;font-size:25px;line-height:1.2}
.c{font-size:44px;font-weight:800;letter-spacing:3px;color:#ffc24a;font-variant-numeric:tabular-nums}
.s,p{color:#b9c2d0}
p{margin:10px 0 18px;font-size:15px}
.b{display:block;width:100%;padding:15px;border:0;border-radius:13px;background:#2c3648;color:#fff;font:700 18px system-ui,sans-serif;text-decoration:none;cursor:pointer}
.go{margin:18px 0 10px;background:#2e8b49}
.b:focus-visible{outline:3px solid #ffc24a;outline-offset:2px}
hr{border:0;border-top:1px solid #2c3648;margin:22px 0 14px}
</style></head><body><main>
<h1>${t.title}</h1>
<div class="s">${t.code}</div><div class="c">${nice}</div>
<div class="s">${esc(state)}</div>
${os === "apple" ? `<p>${t.other}</p>` : `<a class="b go" href="${link}">${t.open}</a>
<button class="b" id="copy">${t.copy}</button>
<hr><p id="get">${t.noApp}${room ? " " + esc(t.ver(room.ver)) : ""}</p>${get.join("")}`}
</main><script>
const b=document.getElementById("copy");
if(b)b.onclick=()=>navigator.clipboard.writeText("${code}").then(()=>{b.textContent="${t.copied}"},()=>{});
</script></body></html>`;
  return new Response(html, {
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
      "referrer-policy": "no-referrer",
      "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'",
    },
  });
}
