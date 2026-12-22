"""Берёт карту из issue (код RCFT1:…), проверяет и добавляет в maps/catalog.json."""
import base64, datetime, gzip, json, math, os, re, sys

ev = json.load(open(sys.argv[1], encoding="utf-8"))
issue = ev["issue"]
title = issue.get("title", "")
body = issue.get("body") or ""
author = issue["user"]["login"]


def out(**kw):
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
        for k, v in kw.items():
            v = str(v).replace("\r", "")
            f.write(f"{k}<<EOF_RCFT\n{v}\nEOF_RCFT\n")


def fail(msg):
    out(ok="false", msg="Не получилось добавить карту: " + msg + "\n\nПроверьте, что в тексте есть код, который начинается с `RCFT1:` (кнопка «В каталог» в игре вставляет его сама).", name_safe="")
    sys.exit(0)


m = re.search(r"RCFT1:([A-Za-z0-9+/=\s]+)", body)
if not m:
    fail("код карты не найден.")
code_b64 = re.sub(r"\s", "", m.group(1))
if len(code_b64) > 20000:
    fail("код слишком длинный.")
try:
    raw = gzip.decompress(base64.b64decode(code_b64))
    if len(raw) > 200000:
        raise ValueError("big")
    data = json.loads(raw.decode("utf-8"))
except Exception:
    fail("код повреждён.")
if not isinstance(data, dict):
    fail("код повреждён.")


def nums(a, n):
    return isinstance(a, list) and len(a) >= n and all(type(x) in (int, float) and math.isfinite(x) for x in a[:n])


walls = [w[:4] for w in data.get("walls", []) if nums(w, 4)][:200]
boxes = [b[:2] for b in data.get("boxes", []) if nums(b, 2)][:100]
barrels = [b[:2] for b in data.get("barrels", []) if nums(b, 2)][:100]
spawns = [s[:2] for s in data.get("spawns", []) if nums(s, 2)][:2]
if len(spawns) < 2:
    fail("на карте должны быть обе точки старта.")


def inside(x, y, w=0, h=0):
    return x >= 20 and y >= 20 and w >= 0 and h >= 0 and x + w <= 1260 and y + h <= 700


# Порталы, ленты, движущиеся стены: формат, лимиты и границы как в scripts/live_map.gd.
# Остальные правила (например, стена на пути) игра проверяет сама, когда читает код.
live = {
    "gates": [g for g in data.get("gates", []) if nums(g, 4) and len(g) == 4
              and inside(*g[:2]) and inside(*g[2:])][:4],
    "belts": [b for b in data.get("belts", []) if nums(b, 5) and len(b) == 5
              and inside(*b[:4]) and b[4] in (0, 1, 2, 3)][:12],
    "movers": [m for m in data.get("movers", []) if nums(m, 6) and len(m) == 6
               and inside(*m[:4]) and inside(m[0] + m[4], m[1] + m[5], m[2], m[3])][:6],
}
live = {k: v for k, v in live.items() if v}
if not walls and not boxes and not barrels and not live:
    fail("карта пустая.")

name = re.sub(r'[\\/:*?"<>|]', "", title.replace("[Карта]", "", 1)).strip()[:32] or "карта"
desc = ""
dm = re.search(r"Описание:\s*(.+)", body)
if dm and "пара слов" not in dm.group(1):
    desc = dm.group(1).strip()[:80]
clean = {"name": name, "walls": walls, "boxes": boxes, "barrels": barrels, "spawns": spawns, **live}
code = "RCFT1:" + base64.b64encode(gzip.compress(json.dumps(clean, ensure_ascii=False, separators=(",", ":")).encode())).decode()

path = "maps/catalog.json"
os.makedirs("maps", exist_ok=True)
try:
    cat = json.load(open(path, encoding="utf-8"))
except Exception:
    cat = {"version": 1, "maps": []}
cat["maps"] = [e for e in cat["maps"] if not (e.get("name") == name and e.get("author") == author)]
cat["maps"].append({"name": name, "desc": desc or "карта игрока", "author": author,
                    "added": datetime.date.today().isoformat(), "code": code})
with open(path, "w", encoding="utf-8") as f:
    json.dump(cat, f, ensure_ascii=False, indent=1)
out(ok="true", name_safe=re.sub(r"[^\w\- ]", "", name),
    msg=f"Карта «{name}» добавлена в «Рынок карт» (стен: {len(walls)}). В игре: «Рынок карт» → «Обновить» (может занять до 5 минут).")
