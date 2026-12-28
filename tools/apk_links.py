#!/usr/bin/env python3
"""Учит APK открываться по ссылкам приглашений: вписывает intent-filter в AndroidManifest.xml (двоичный AXML).

Godot без Gradle своих фильтров добавить не умеет, поэтому правим готовый файл; после этого APK подписывают заново.
Фильтры получает com.godot.game.GodotAppLauncher:
  https://HOST/j/…  (autoVerify: Android сверяет HOST/.well-known/assetlinks.json и открывает игру сразу)
  rcft://join/…     (кнопка «Открыть игру» на странице)
Запуск: apk_links.py вход.apk выход.apk HOST
"""
import struct
import sys
import zipfile

ANDROID = "http://schemas.android.com/apk/res/android"
ATTR = {"name": 0x01010003, "scheme": 0x01010027, "host": 0x01010028, "pathPrefix": 0x0101002B, "autoVerify": 0x010104EE}
STRING, BOOL = 0x03, 0x12
NONE = 0xFFFFFFFF


def read_pool(b, at):
    _, head, size, count, styles, flags, start, _ = struct.unpack_from("<HHIIIIII", b, at)
    assert styles == 0, "стили в манифесте не ожидались"
    utf8 = bool(flags & 0x100)
    out = []
    for i in range(count):
        p = at + start + struct.unpack_from("<I", b, at + head + 4 * i)[0]
        if utf8:
            p += 2 if b[p] & 0x80 else 1        # длина в знаках
            n = b[p]
            p += 1
            if n & 0x80:
                n = (n & 0x7F) << 8 | b[p]
                p += 1
            out.append(b[p:p + n].decode("utf-8"))
        else:
            n = struct.unpack_from("<H", b, p)[0]
            p += 2
            assert not n & 0x8000
            out.append(b[p:p + 2 * n].decode("utf-16-le"))
    return out, size


def write_pool(strings):
    data, offsets = b"", []
    for s in strings:
        offsets.append(len(data))
        u = s.encode("utf-16-le")
        data += struct.pack("<H", len(u) // 2) + u + b"\0\0"
    data += b"\0" * (-len(data) % 4)
    start = 28 + 4 * len(offsets)
    return struct.pack("<HHIIIIII", 1, 28, start + len(data), len(strings), 0, 0, start, 0) + struct.pack("<%dI" % len(offsets), *offsets) + data


def patch(xml, host):
    kind, head, _ = struct.unpack_from("<HHI", xml)
    assert kind == 3
    strings, size = read_pool(xml, head)
    at = head + size
    kind, _, size = struct.unpack_from("<HHI", xml, at)
    assert kind == 0x180, "нет таблицы имён атрибутов"
    ids = list(struct.unpack_from("<%dI" % ((size - 8) // 4), xml, at + 8))
    body = xml[at + size:]

    def text(s):
        if s not in strings:
            strings.append(s)
        return strings.index(s)

    def attr_name(name):
        for i, r in enumerate(ids):
            if r == ATTR[name]:
                return i
        strings.append(name)                    # имя атрибута узнают по номеру ресурса на том же месте
        ids.extend([0] * (len(strings) - len(ids)))
        ids[-1] = ATTR[name]
        return len(strings) - 1

    def start(tag, attrs=()):
        rows = b""
        for name, kind, value in sorted(attrs, key=lambda a: ATTR[a[0]]):   # Android ищет атрибуты по возрастанию номеров
            v = text(value) if kind == STRING else (NONE if value else 0)
            rows += struct.pack("<IIIHBBI", text(ANDROID), attr_name(name), v if kind == STRING else NONE, 8, 0, kind, v)
        return struct.pack("<HHIIIIIHHHHHH", 0x102, 16, 36 + len(rows), 0, NONE, NONE, text(tag), 20, 20, len(attrs), 0, 0, 0) + rows

    def end(tag):
        return struct.pack("<HHIIIII", 0x103, 16, 24, 0, NONE, NONE, text(tag))

    def leaf(tag, *attrs):
        return start(tag, attrs) + end(tag)

    def view(verify, *data):
        f = start("intent-filter", [("autoVerify", BOOL, True)] if verify else [])
        f += leaf("action", ("name", STRING, "android.intent.action.VIEW"))
        for c in ("DEFAULT", "BROWSABLE"):
            f += leaf("category", ("name", STRING, "android.intent.category." + c))
        return f + leaf("data", *data) + end("intent-filter")

    assert host not in strings, "фильтры уже вписаны"
    new = view(True, ("scheme", STRING, "https"), ("host", STRING, host), ("pathPrefix", STRING, "/j/"))
    new += view(False, ("scheme", STRING, "rcft"), ("host", STRING, "join"))

    # место вставки: перед закрывающим тегом activity-alias
    p, place = 0, -1
    while p < len(body):
        kind, _, size = struct.unpack_from("<HHI", body, p)
        if kind == 0x103 and strings[struct.unpack_from("<I", body, p + 20)[0]] == "activity-alias":
            assert place < 0, "activity-alias не один"
            place = p
        p += size
    assert place >= 0, "нет activity-alias"
    body = body[:place] + new + body[place:]
    pool = write_pool(strings)
    table = struct.pack("<HHI", 0x180, 8, 8 + 4 * len(ids)) + struct.pack("<%dI" % len(ids), *ids)
    return struct.pack("<HHI", 3, 8, 8 + len(pool) + len(table) + len(body)) + pool + table + body


def main(src, dst, host):
    with zipfile.ZipFile(src) as a, zipfile.ZipFile(dst, "w") as b:
        for i in a.infolist():
            if i.filename.startswith("META-INF/") and i.filename.rsplit(".", 1)[-1] in ("SF", "RSA", "MF"):
                continue                        # прежняя подпись
            d = a.read(i)
            if i.filename == "AndroidManifest.xml":
                d = patch(d, host)
            z = zipfile.ZipInfo(i.filename, i.date_time)
            z.compress_type, z.external_attr = i.compress_type, i.external_attr
            if i.compress_type == zipfile.ZIP_STORED:
                # несжатое Android читает прямо из файла: данные по границе 4 байт, библиотеки — 16 КБ
                step = 16384 if i.filename.endswith(".so") else 4
                at = b.fp.tell() + 30 + len(i.filename.encode()) + 4
                pad = -at % step
                z.extra = struct.pack("<HH", 0xD935, pad) + b"\0" * pad
            b.writestr(z, d)


main(*sys.argv[1:])
