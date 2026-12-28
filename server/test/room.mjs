// Проверка посредника: сначала `npx wrangler dev --port 8787`, затем `node test/room.mjs [ws://127.0.0.1:8787] [--long]`.
// --long ждёт три минуты: комната закрывается, если хост так и не вернулся.
const base = process.argv.slice(2).find((a) => a.startsWith("ws")) ?? "ws://127.0.0.1:8787";
const sleep = (s) => new Promise((r) => setTimeout(r, s * 1000));
let bad = 0;
const ok = (name, yes, extra = "") => {
  if (!yes) bad++;
  console.log(yes ? "OK  " : "FAIL", name, yes ? "" : JSON.stringify(extra));
};

/** Соединение, которое помнит всё, что пришло. */
function peer(path, talk = true) {
  const p = { got: [], bin: 0, closed: null, ws: new WebSocket(base + path) };
  p.ws.binaryType = "arraybuffer";
  p.ws.onmessage = (e) => (typeof e.data === "string" ? p.got.push(JSON.parse(e.data)) : p.bin++);
  p.ws.onclose = (e) => (p.closed = e);
  p.say = (d) => p.ws.readyState === 1 && p.ws.send(JSON.stringify(d));
  p.has = (t) => p.got.filter((m) => m.t === t).at(-1);
  p.wait = async (t, s = 3) => {
    for (let i = 0; i < s * 20 && !p.has(t); i++) await sleep(0.05);
    return p.has(t);
  };
  p.talk = talk;
  const h = setInterval(() => (p.closed ? clearInterval(h) : p.talk && p.say({ t: "here" })), 1500);
  return p;
}
const meta = (open) => ({ t: "meta", name: "t", mode: "t", n: 1, max: 3, pub: false, open });
async function room(guests, wait = true, open = false) {
  const h = peer(`/host?ver=t${wait ? "&wait=1" : ""}`);
  const { code, key } = await h.wait("hello");
  h.say(meta(open));
  const g = [];
  for (let i = 0; i < guests; i++) {
    g.push(peer(`/join?ver=t&code=${code}`));
    await g[i].wait("hello");
  }
  return { h, g, code, key, id: (i) => g[i].has("hello").id };
}
const back = (r) => peer(`/host?ver=t&code=${r.code}&key=${r.key}`);

const tests = {
  async "хост предупредил и вернулся"() {
    const r = await room(1);
    r.h.talk = false;
    r.h.say({ t: "away" });
    const w = await r.g[0].wait("wait", 1);
    ok("гость ждёт сразу", w?.left > 290, w);
    await sleep(14);
    ok("молчание 14 с посреди матча комнату не закрыло", !r.h.closed && !r.g[0].closed);
    r.h.say({ t: "here" });
    ok("гостю сказали, что хост вернулся", await r.g[0].wait("back", 1));
    ok("хосту сказали, сколько его ждали", (await r.h.wait("woke", 1))?.s >= 13, r.h.got);
    r.h.ws.close(1000, "bye");
    await sleep(0.6);
    ok("хост вышел сам: комнаты нет сразу", r.g[0].has("bye")?.why === "host_left", r.g[0].got);
  },
  async "хост замолчал без предупреждения"() {
    const r = await room(1);
    r.h.talk = false;
    ok("гость узнал за 8 с", await r.g[0].wait("wait", 8));
    r.h.ws.close(1000, "bye");
  },
  async "связь хоста оборвалась"() {
    const r = await room(3);
    r.h.ws.close(); // без «bye» — как обрыв
    ok("гости ждут", (await r.g[0].wait("wait", 2))?.left > 170, r.g[0].got);
    const gone = r.id(1);
    r.g[1].ws.close(1000);
    const wrong = peer(`/host?ver=t&code=${r.code}&key=nope`);
    await sleep(0.6);
    ok("чужой ключ не подходит", wrong.closed?.code === 4000 && wrong.closed.reason === "no_room", wrong.closed?.reason);
    const late = peer(`/join?ver=t&code=${r.code}`);
    ok("вошедший без хоста тоже ждёт", (await late.wait("hello")) && (await late.wait("wait", 1)));
    const h2 = back(r);
    const hi = await h2.wait("hello");
    ok("хост видит, кто его дождался", hi?.id === 1 && hi.peers.length === 3 && !hi.peers.includes(gone) && hi.peers.includes(late.has("hello").id), hi);
    ok("гости снова играют", await r.g[2].wait("back", 1));
    ok("хосту — woke", await h2.wait("woke", 1));
    const rec = new Uint8Array(10);
    rec[5] = 1;
    h2.ws.send(rec);
    await sleep(0.4);
    ok("данные идут от нового соединения", r.g[0].bin === 1 && late.bin === 1, [r.g[0].bin, late.bin]);
    const h3 = back(r);
    ok("второе возвращение вытесняет повисшее соединение", (await h3.wait("hello"))?.peers.length === 3);
    await sleep(0.4);
    ok("комната при этом цела", !r.g[0].has("bye") && !h3.closed);
    h3.ws.close(1000, "bye");
  },
  async "накопившееся пришло разом"() {
    const r = await room(1);
    const rec = new Uint8Array(10);
    rec[5] = 1;
    for (let i = 0; i < 1000; i++) r.h.ws.send(rec);
    await sleep(1.5);
    ok("тысяча сообщений после заминки: комната цела", !r.h.closed && r.g[0].bin === 1000, r.g[0].bin);
    for (let i = 0; i < 6000; i++) r.h.ws.send(rec);
    await r.g[0].wait("bye", 15);
    ok("настоящий поток мусора отключаем", r.g[0].has("bye")?.why === "host_left" && r.g[0].bin < 6000, [r.h.closed?.code, r.g[0].bin]);
  },
  async "игра 0.26.0 работает как раньше"() {
    const r = await room(1, false);
    ok("ключа нет", r.key === undefined);
    r.h.talk = false;
    await sleep(8);
    ok("wait без времени", r.g[0].has("wait") && r.g[0].has("wait").left === undefined, r.g[0].got);
    r.h.ws.close();
    await sleep(0.6);
    ok("обрыв хоста закрывает комнату", r.g[0].has("bye")?.why === "host_left");
  },
  async "страница приглашения"() {
    const http = base.replace(/^ws/, "http");
    const r = await room(0, true, true);
    await sleep(0.3);
    const page = await (await fetch(`${http}/j/${r.code}`, { headers: { "user-agent": "Android", "accept-language": "ru" } })).text();
    ok("открытая комната", page.includes("игроков: 1 из 3") && page.includes(`intent://join/${r.code}#`));
    r.h.ws.close(1000, "bye");
    await sleep(0.5);
    const shut = await (await fetch(`${http}/j/${r.code}`, { headers: { "accept-language": "ru" } })).text();
    ok("закрытая комната", shut.includes("уже закрыта"));
    ok("не код — 404", (await fetch(`${http}/j/12345x`)).status === 404);
    ok("assetlinks", (await (await fetch(`${http}/.well-known/assetlinks.json`)).json())[0].target.package_name === "io.github.sell6ix.rcft");
  },
};
if (process.argv.includes("--long"))
  tests["хост не вернулся"] = async () => {
    const r = await room(1);
    r.h.ws.close();
    await sleep(175);
    ok("через 175 с ещё ждём", !r.g[0].has("bye"));
    await sleep(14);
    ok("через 189 с комната закрыта", r.g[0].has("bye")?.why === "host_left", r.g[0].got.at(-1));
    const h = back(r);
    await sleep(0.6);
    ok("возвращаться некуда", h.closed?.reason === "no_room", h.closed?.reason);
  };
await Promise.all(
  Object.entries(tests).map(async ([name, f]) => {
    try {
      await f();
    } catch (e) {
      ok(name, false, String(e));
    }
  }),
);
console.log(bad ? `ошибок: ${bad}` : "всё в порядке");
process.exit(bad ? 1 : 0);
