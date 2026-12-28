// Посредник Rcft: игроки соединяются с ним по WebSocket, он передаёт пакеты между хостом и гостями.
// Самой игры здесь нет: правила и счёт ведёт хост. Личных данных не храним, только ник комнаты, пока она открыта.
//
// GET /rooms?ver=X      список открытых игр той же версии
// WS  /host?ver=X       новая комната, код придёт в hello
// WS  /host?ver=X&wait=1 то же, но хоста, пропавшего посреди матча, ждём (игра с 0.27.0); в hello придёт key
// WS  /host?ver=X&code=123456&key=K   хост вернулся в свою комнату; в hello придут peers — кто его дождался
// WS  /join?ver=X&code=123456
// GET /j/123456         страница приглашения: открыть игру или скачать её (page.js)
// GET /.well-known/assetlinks.json   подтверждение для Android: ссылку /j/… открывает сразу игра
//
// Текстовые сообщения (JSON, поле t): hello, err, join, leave, bye — от сервера; meta, kick — от хоста;
// away — хост сворачивает игру; wait {left} — гостю: хоста нет, ждём ещё left секунд; back — гостю: хост вернулся;
// woke {s} — хосту: вас ждали s секунд; here — просто голос, чтобы не сочли пропавшим (в ответ тоже here);
// sig — от любого, пересылается адресату (для прямого соединения игроков).
// Двоичные: подряд записи [int32 кому/от кого][uint8 способ доставки][uint32 длина][данные], little-endian.
// Кому: 0 — всем, больше 0 — одному, меньше 0 — всем, кроме одного.
import { DurableObject } from "cloudflare:workers";
import { invitePage, assetLinks } from "./page.js";

const HEAD = 9;
const MAX_GUESTS = 7;
const MAX_FRAME = 512 * 1024;
const MAX_RATE = 150; // сообщений в секунду с одного соединения, долго
const MAX_BURST = 3000; // и столько разом
const SILENT_MS = 12000; // игра шлёт пинг дважды в секунду; молчит дольше — связь пропала
const AWAY_MS = 300000; // до начала матча ждём дольше: игрок ушёл в мессенджер отправить код, телефон усыпил игру
const AWAY_AFTER_MS = 5000; // хост молчит столько — гостям показываем, что его ждём
const LOST_MS = 180000; // соединение хоста оборвалось: столько держим комнату, чтобы он вернулся
const REFRESH_MS = 60000;
const STALE_MS = 150000;

const json = (d, status = 200) => new Response(JSON.stringify(d), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
const text = (v, n) => String(v ?? "").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, "").trim().slice(0, n);
const lobbyOf = (env) => env.LOBBY.get(env.LOBBY.idFromName("lobby"));

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const ver = text(url.searchParams.get("ver"), 16);
    if (url.pathname === "/") return new Response("Rcft online: работает");
    if (url.pathname === "/rooms") return json(await lobbyOf(env).list(ver));
    if (url.pathname === "/.well-known/assetlinks.json") return json(assetLinks);
    const invite = /^\/j\/(\d{6})\/?$/.exec(url.pathname);
    if (invite) {
      const room = await env.ROOM.get(env.ROOM.idFromName(invite[1])).info();
      return invitePage(req, invite[1], room);
    }
    if (req.headers.get("upgrade") !== "websocket") return new Response("not found", { status: 404 });
    if (url.pathname === "/host" && url.searchParams.has("key")) {
      const code = text(url.searchParams.get("code"), 6);
      if (!/^\d{6}$/.test(code)) return new Response("bad code", { status: 400 });
      return env.ROOM.get(env.ROOM.idFromName(code)).fetch(req);
    }
    if (url.pathname === "/host") {
      for (let i = 0; i < 6; i++) {
        const code = String(100000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 900000));
        url.searchParams.set("code", code);
        const res = await env.ROOM.get(env.ROOM.idFromName(code)).fetch(new Request(url, req));
        if (res.status !== 409) return res;
      }
      return new Response("busy", { status: 503 });
    }
    if (url.pathname === "/join") {
      const code = text(url.searchParams.get("code"), 6);
      if (!/^\d{6}$/.test(code)) return new Response("bad code", { status: 400 });
      return env.ROOM.get(env.ROOM.idFromName(code)).fetch(req);
    }
    return new Response("not found", { status: 404 });
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.byId = new Map(); // id → соединение
    this.seen = new Map(); // id → {t: последнее сообщение, n: сообщений за секунду, s: секунда}
    this.checked = 0;
    this.away = 0; // с какого времени хоста нет (0 — он здесь)
    for (const ws of ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a) this.byId.set(a.id, ws);
    }
    this.meta = null;
    ctx.blockConcurrencyWhile(async () => {
      this.meta = (await ctx.storage.get("meta")) ?? null;
    });
  }

  /** Для страницы приглашения: есть ли комната и что в ней. */
  info() {
    const m = this.meta;
    return m && (this.byId.has(1) || m.lost) ? { ver: m.ver, name: m.name, mode: m.mode, n: m.n, max: m.max, open: m.open } : null;
  }

  async fetch(req) {
    const url = new URL(req.url);
    const ver = text(url.searchParams.get("ver"), 16);
    const [client, ws] = Object.values(new WebSocketPair());
    const reply = () => new Response(null, { status: 101, webSocket: client });
    const refuse = (why, extra = {}) => {
      ws.accept();
      ws.send(JSON.stringify({ t: "err", why, ...extra }));
      ws.close(4000, extra.ver ? why + ":" + extra.ver : why); // Godot после закрытия сообщения не отдаёт, только причину
      return reply();
    };
    if (url.pathname === "/host" && url.searchParams.has("key")) {
      if (!this.meta?.key || this.meta.key !== url.searchParams.get("key")) return refuse("no_room");
      const old = this.byId.get(1); // старое соединение могло повиснуть и ещё числиться живым
      if (old) {
        this.byId.delete(1);
        try {
          old.close(4003, "replaced");
        } catch {}
      }
      this.away ||= this.meta.lost || this.seen.get(1)?.t || Date.now();
      this.meta.lost = 0;
      await this.ctx.storage.put("meta", this.meta);
      this.enter(ws, 1);
      ws.send(JSON.stringify({ t: "hello", id: 1, code: this.meta.code, peers: [...this.byId.keys()].filter((i) => i !== 1) }));
      this.hostBack(Date.now());
      await this.publish();
      return reply();
    }
    if (url.pathname === "/host") {
      if (this.byId.has(1) || this.meta?.lost) return new Response("taken", { status: 409 });
      const code = url.searchParams.get("code");
      this.meta = { code, ver, name: "", mode: "", n: 1, max: 4, pub: false, open: true, quick: false, lost: 0 };
      if (url.searchParams.get("wait") === "1") this.meta.key = crypto.randomUUID();
      this.away = 0;
      await this.ctx.storage.put("meta", this.meta);
      this.enter(ws, 1);
      ws.send(JSON.stringify({ t: "hello", id: 1, code, key: this.meta.key }));
      await this.ctx.storage.setAlarm(Date.now() + REFRESH_MS);
      return reply();
    }
    this.sweep(Date.now());
    if (!this.meta || !(this.byId.has(1) || this.meta.lost)) return refuse("no_room");
    if (this.meta.ver !== ver) return refuse("version", { ver: this.meta.ver });
    if (this.byId.size > MAX_GUESTS) return refuse("full");
    let id = 0;
    while (id < 2 || this.byId.has(id)) id = crypto.getRandomValues(new Uint32Array(1))[0] & 0x7fffffff;
    this.enter(ws, id);
    ws.send(JSON.stringify({ t: "hello", id, code: this.meta.code }));
    this.tell(1, { t: "join", id });
    if (this.away || this.meta.lost) this.sayWait(id, Date.now());
    return reply();
  }

  // ---------- хост отошёл: свернул игру или потерял связь ----------

  sayWait(id, now) {
    const s = this.seen.get(id);
    if (s) s.w = now;
    const left = this.meta.lost ? this.meta.lost + LOST_MS - now : (this.away || now) + AWAY_MS - now;
    this.tell(id, { t: "wait", left: Math.max(1, Math.ceil(left / 1000)) });
  }

  hostAway(since, now) {
    if (!this.away) this.away = since;
    for (const id of this.byId.keys()) if (id !== 1) this.sayWait(id, now);
  }

  hostBack(now) {
    if (!this.away) return;
    const s = Math.round((now - this.away) / 1000);
    this.away = 0;
    for (const id of this.byId.keys()) if (id !== 1) this.tell(id, { t: "back" });
    this.tell(1, { t: "woke", s });
  }

  enter(ws, id) {
    this.ctx.acceptWebSocket(ws);
    ws.serializeAttachment({ id });
    this.byId.set(id, ws);
    this.seen.set(id, { t: Date.now(), n: 0, s: 0 });
  }

  tell(id, msg) {
    this.push(id, JSON.stringify(msg));
  }

  push(id, data) {
    try {
      this.byId.get(id)?.send(data);
    } catch {
      // соединение уже закрывается: придёт webSocketClose
    }
  }

  async webSocketMessage(ws, msg) {
    const id = ws.deserializeAttachment()?.id;
    if (!id || this.byId.get(id) !== ws) return;
    const now = Date.now();
    const s = this.seen.get(id) ?? { t: now, n: 0, s: 0 };
    this.seen.set(id, s);
    s.t = now;
    // запас на всплеск: после заминки связи телефон разом досылает всё, что накопилось
    s.n = Math.max(0, (s.n ?? 0) - ((now - (s.s || now)) / 1000) * MAX_RATE);
    s.s = now;
    if (++s.n > MAX_BURST || (msg.byteLength ?? msg.length) > MAX_FRAME) return this.drop(id, "limit");
    this.sweep(now);
    if (id === 1) {
      if (this.away && msg !== '{"t":"away"}') this.hostBack(now);
    } else if (this.meta?.key) {
      const quiet = this.seen.get(1)?.t ?? now;
      if (!this.away && !this.meta.lost && now - quiet > AWAY_AFTER_MS) this.hostAway(quiet, now);
      else if ((this.away || this.meta.lost) && now - (s.w ?? 0) > 2000) this.sayWait(id, now);
    } else if (now - (this.seen.get(1)?.t ?? now) > 3000 && now - (s.w ?? 0) > 2000) {
      // 0.26.0: гость слышит посредника и ждёт, а не решает, что связь пропала
      s.w = now;
      this.tell(id, { t: "wait" });
    }
    if (typeof msg === "string") return this.control(id, msg);
    if (id === 1) this.fromHost(msg);
    else this.fromGuest(id, msg);
  }

  // Гость говорит только с хостом: в записях меняем адресата на отправителя и отдаём одним куском.
  fromGuest(id, buf) {
    const v = new DataView(buf);
    let p = 0;
    while (p + HEAD <= buf.byteLength) {
      v.setInt32(p, id, true);
      p += HEAD + v.getUint32(p + 5, true);
    }
    if (p === buf.byteLength) this.push(1, buf);
  }

  fromHost(buf) {
    const v = new DataView(buf);
    const recs = [];
    let same = true; // все записи всем — частый случай, копий не нужно
    let p = 0;
    while (p + HEAD <= buf.byteLength) {
      const to = v.getInt32(p, true);
      const end = p + HEAD + v.getUint32(p + 5, true);
      if (end > buf.byteLength) return;
      if (to !== 0) same = false;
      recs.push([to, p, end]);
      v.setInt32(p, 1, true);
      p = end;
    }
    if (p !== buf.byteLength) return;
    for (const id of this.byId.keys()) {
      if (id === 1) continue;
      if (same) {
        this.push(id, buf);
        continue;
      }
      const mine = recs.filter(([to]) => to === 0 || to === id || (to < 0 && to !== -id));
      if (!mine.length) continue;
      const out = new Uint8Array(mine.reduce((a, [, b, e]) => a + e - b, 0));
      let q = 0;
      for (const [, b, e] of mine) {
        out.set(new Uint8Array(buf, b, e - b), q);
        q += e - b;
      }
      this.push(id, out);
    }
  }

  async control(id, msg) {
    let d;
    try {
      d = JSON.parse(msg);
    } catch {
      return;
    }
    if (d?.t === "here" && this.meta?.key) return this.tell(id, { t: "here" });
    if (d?.t === "sig" && this.byId.has(d.to) && (id === 1 || d.to === 1)) this.tell(d.to, { t: "sig", from: id, d: d.d });
    if (id !== 1 || !this.meta) return;
    if (d.t === "away" && this.meta.key) this.hostAway(Date.now(), Date.now());
    if (d.t === "kick" && d.id !== 1) this.drop(d.id, "kick");
    if (d.t === "meta") {
      Object.assign(this.meta, {
        name: text(d.name, 20), mode: text(d.mode, 24), n: Math.max(1, Math.min(8, d.n | 0)), max: Math.max(1, Math.min(8, d.max | 0)),
        pub: !!d.pub, open: !!d.open, quick: !!d.quick,
      });
      await this.ctx.storage.put("meta", this.meta);
      await this.publish();
    }
  }

  async publish() {
    const m = this.meta;
    if (m && m.pub && this.byId.has(1)) await lobbyOf(this.env).put(m);
    else if (m) await lobbyOf(this.env).remove(m.code);
  }

  // Хост пропал не по своей воле: комнату держим, он может вернуться с ключом.
  async hostLost(ws) {
    const now = Date.now();
    this.byId.delete(1);
    this.seen.delete(1);
    this.meta.lost = now;
    this.hostAway(now, now);
    try {
      ws.close(4003, "lost");
    } catch {}
    await this.ctx.storage.put("meta", this.meta);
    await this.ctx.storage.setAlarm(now + LOST_MS + 1000);
    await lobbyOf(this.env).remove(this.meta.code);
  }

  drop(id, why) {
    const ws = this.byId.get(id);
    if (!ws) return;
    this.bye(ws, 4001, why);
    return this.gone(id, ws);
  }

  // Причину шлём и сообщением: рукопожатие закрытия на плохой связи доходит не сразу.
  bye(ws, code, why) {
    try {
      ws.send(JSON.stringify({ t: "bye", why }));
      ws.close(code, why);
    } catch {}
  }

  async gone(id, ws) {
    if (this.byId.get(id) !== ws) return;
    this.byId.delete(id);
    this.seen.delete(id);
    if (id !== 1) return this.tell(1, { t: "leave", id });
    await this.end();
  }

  // хост ушёл — комнаты больше нет
  async end() {
    for (const [g, s] of [...this.byId]) {
      this.byId.delete(g);
      this.bye(s, 4002, "host_left");
    }
    const code = this.meta?.code;
    this.meta = null;
    this.away = 0;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    if (code) await lobbyOf(this.env).remove(code);
  }

  sweep(now) {
    if (now - this.checked < 3000) return;
    this.checked = now;
    if (this.meta?.lost && now - this.meta.lost > LOST_MS) return this.end();
    for (const id of [...this.byId.keys()]) {
      const s = this.seen.get(id);
      if (!s) this.seen.set(id, { t: now, n: 0, s: 0 }); // объект просыпался заново
      else if (now - s.t > (this.meta?.open || (id === 1 && this.meta?.key) ? AWAY_MS : SILENT_MS)) this.drop(id, "silent");
    }
  }

  async webSocketClose(ws, code, reason) {
    await this.closed(ws, code === 1000 && reason === "bye");
  }

  async webSocketError(ws) {
    await this.closed(ws, false);
  }

  closed(ws, meant) {
    const id = ws.deserializeAttachment()?.id;
    if (id === 1 && !meant && this.meta?.key && this.byId.get(1) === ws) return this.hostLost(ws);
    return this.gone(id, ws);
  }

  async alarm() {
    await this.sweep(Date.now());
    if (this.meta?.lost) return this.ctx.storage.setAlarm(this.meta.lost + LOST_MS + 1000);
    if (!this.byId.has(1)) return;
    await this.publish();
    await this.ctx.storage.setAlarm(Date.now() + REFRESH_MS);
  }
}

// Список открытых игр. Один на всех.
export class Lobby extends DurableObject {
  async put(m) {
    await this.ctx.storage.put("r" + m.code, { ...m, at: Date.now() });
  }

  async remove(code) {
    await this.ctx.storage.delete("r" + code);
  }

  async list(ver) {
    const all = await this.ctx.storage.list({ prefix: "r", limit: 500 });
    const old = Date.now() - STALE_MS;
    const out = [];
    for (const [k, r] of all) {
      if (r.at < old) await this.ctx.storage.delete(k);
      else if (r.ver === ver && r.open && r.n < r.max && out.length < 40) out.push({ code: r.code, name: r.name, mode: r.mode, n: r.n, max: r.max, quick: r.quick });
    }
    return out;
  }
}
