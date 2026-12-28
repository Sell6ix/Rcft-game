// Посредник Rcft: игроки соединяются с ним по WebSocket, он передаёт пакеты между хостом и гостями.
// Самой игры здесь нет: правила и счёт ведёт хост. Личных данных не храним, только ник комнаты, пока она открыта.
//
// GET /rooms?ver=X      список открытых игр той же версии
// WS  /host?ver=X       новая комната, код придёт в hello
// WS  /join?ver=X&code=123456
//
// Текстовые сообщения (JSON, поле t): hello, err, join, leave, bye — от сервера; meta, kick — от хоста;
// sig — от любого, пересылается адресату (для прямого соединения игроков).
// Двоичные: подряд записи [int32 кому/от кого][uint8 способ доставки][uint32 длина][данные], little-endian.
// Кому: 0 — всем, больше 0 — одному, меньше 0 — всем, кроме одного.
import { DurableObject } from "cloudflare:workers";

const HEAD = 9;
const MAX_GUESTS = 7;
const MAX_FRAME = 512 * 1024;
const MAX_RATE = 150; // сообщений в секунду с одного соединения
const SILENT_MS = 12000; // игра шлёт пинг дважды в секунду; молчит дольше — связь пропала
const AWAY_MS = 300000; // до начала матча ждём дольше: игрок ушёл в мессенджер отправить код, телефон усыпил игру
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
    if (req.headers.get("upgrade") !== "websocket") return new Response("not found", { status: 404 });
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
    for (const ws of ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a) this.byId.set(a.id, ws);
    }
    this.meta = null;
    ctx.blockConcurrencyWhile(async () => {
      this.meta = (await ctx.storage.get("meta")) ?? null;
    });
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
    if (url.pathname === "/host") {
      if (this.byId.has(1)) return new Response("taken", { status: 409 });
      const code = url.searchParams.get("code");
      this.meta = { code, ver, name: "", mode: "", n: 1, max: 4, pub: false, open: true, quick: false };
      await this.ctx.storage.put("meta", this.meta);
      this.enter(ws, 1);
      ws.send(JSON.stringify({ t: "hello", id: 1, code }));
      await this.ctx.storage.setAlarm(Date.now() + REFRESH_MS);
      return reply();
    }
    this.sweep(Date.now());
    if (!this.byId.has(1) || !this.meta) return refuse("no_room");
    if (this.meta.ver !== ver) return refuse("version", { ver: this.meta.ver });
    if (this.byId.size > MAX_GUESTS) return refuse("full");
    let id = 0;
    while (id < 2 || this.byId.has(id)) id = crypto.getRandomValues(new Uint32Array(1))[0] & 0x7fffffff;
    this.enter(ws, id);
    ws.send(JSON.stringify({ t: "hello", id, code: this.meta.code }));
    this.tell(1, { t: "join", id });
    return reply();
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
    const sec = Math.floor(now / 1000);
    if (s.s !== sec) {
      s.s = sec;
      s.n = 0;
    }
    if (++s.n > MAX_RATE || (msg.byteLength ?? msg.length) > MAX_FRAME) return this.drop(id, "limit");
    this.sweep(now);
    // хост отошёл и молчит: гость слышит посредника и ждёт, а не решает, что связь пропала
    if (id !== 1 && now - (this.seen.get(1)?.t ?? now) > 3000 && now - (s.w ?? 0) > 2000) {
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
    if (d?.t === "sig" && this.byId.has(d.to) && (id === 1 || d.to === 1)) this.tell(d.to, { t: "sig", from: id, d: d.d });
    if (id !== 1 || !this.meta) return;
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
    // хост ушёл — комнаты больше нет
    for (const [g, s] of [...this.byId]) {
      this.byId.delete(g);
      this.bye(s, 4002, "host_left");
    }
    const code = this.meta?.code;
    this.meta = null;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    if (code) await lobbyOf(this.env).remove(code);
  }

  sweep(now) {
    if (now - this.checked < 3000) return;
    this.checked = now;
    for (const id of [...this.byId.keys()]) {
      const s = this.seen.get(id);
      if (!s) this.seen.set(id, { t: now, n: 0, s: 0 }); // объект просыпался заново
      else if (now - s.t > (this.meta?.open ? AWAY_MS : SILENT_MS)) this.drop(id, "silent");
    }
  }

  async webSocketClose(ws) {
    await this.gone(ws.deserializeAttachment()?.id, ws);
  }

  async webSocketError(ws) {
    await this.gone(ws.deserializeAttachment()?.id, ws);
  }

  async alarm() {
    this.sweep(Date.now());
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
