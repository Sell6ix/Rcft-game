#!/usr/bin/env python3
"""Собирает мелкие спрайты боя (танки, вагоны, ящики, снаряды, энергия) в один лист на стиль: art/atlas/<стиль>.png + .json.

Видеокарта рисует подряд идущие картинки из одного листа одним вызовом — для телефона это главное.
Запускать после любой правки art/sprites (потом godot --headless --import). Что лист не устарел, проверяет --look-test:
у каждой картинки в .json записан md5 исходника, игра сверяет его только в проверке. Картинки, которой в листе нет, берутся из файла.
"""
import glob, hashlib, json, os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")
TAKE = ("hull", "turret", "wagon", "crate", "barrel", "bullet", "shell", "orb", "muz", "deco", "decal", "rear", "pal", "mover")
PAD = 2
WIDTH = 4096   # больше не умеют старые телефоны

for style in ("cartoon", "pixel", "neon", "pop", "comic", "table"):
    items = []
    for f in sorted(glob.glob(f"{ROOT}/sprites/{style}/*.png")):
        name = os.path.basename(f)
        if name.split("_")[0].split(".")[0].rstrip("0123456789") in TAKE + (("env", "wall", "glow", "fx", "coin") if style in ("pop", "comic", "table") else ()):
            items.append((name, Image.open(f).convert("RGBA"), hashlib.md5(open(f, "rb").read()).hexdigest()))
    items.sort(key=lambda i: (-i[1].height, i[0]))
    x = y = row = 0
    regions = {}
    for name, im, md5 in items:
        if x + im.width + PAD > WIDTH:
            x, y, row = 0, y + row, 0
        regions[name] = [x, y, im.width, im.height, md5]
        x += im.width + PAD
        row = max(row, im.height + PAD)
    height = y + row
    sheet = Image.new("RGBA", (WIDTH, height))
    for name, im, _ in items:
        sheet.paste(im, tuple(regions[name][:2]))
    os.makedirs(f"{ROOT}/atlas", exist_ok=True)
    sheet.save(f"{ROOT}/atlas/{style}.png")
    json.dump(regions, open(f"{ROOT}/atlas/{style}.json", "w"), indent=0, sort_keys=True)
    print(style, len(items), sheet.size, os.path.getsize(f"{ROOT}/atlas/{style}.png") // 1024, "КБ")
