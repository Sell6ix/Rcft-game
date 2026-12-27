extends Node
## `--look-test` — детали танка: картинки есть во всех стилях, раскраски ложатся на каждый корпус,
## чужие данные чистятся, комплекты не теряются, названия переведены. Профиль на диске не меняется.

const Look := preload("res://scripts/look.gd")
var game: Node
var fails := 0


func ok(what: String, cond: bool, extra := "") -> void:
	if not cond:
		fails += 1
	print("[look] %s %s %s" % ["OK  " if cond else "FAIL", what, extra])


func run() -> void:
	Profile.persist = false
	var parts: Array = []
	for pre in [["body", "hull_b_"], ["tower", "turret_b_"], ["muz", "muz_"], ["decal", "decal_"], ["deco", "deco_"], ["rear", "rear_"]]:
		for e in Look.SLOTS[pre[0]]:
			if e[0] not in ["std", "none", "pennant", "balloon"]:
				parts.append(pre[1] + e[0])
	for st in Art.manifest:
		Art.set_style(st)
		var missing: Array = parts.filter(func(p): return Art.tex(p) == null)
		ok("%s: все детали нарисованы" % st, missing.is_empty(), str(missing))
		var bad: Array = []
		var t0 := Time.get_ticks_msec()
		var n := 0
		for hull in ["hull", "hull_ram", "hull_phantom", "turret"] + parts.filter(func(p): return p.begins_with("hull_") or p.begins_with("turret_")):
			for s in Profile.SKINS:
				if s["id"] == "plain":
					continue
				n += 1
				var t: Texture2D = Art.skin_tex(hull, s["id"], 0)
				if t == null or t.get_image().is_invisible() or t.get_size() != Art.tex(hull, "paint").get_size():
					bad.append("%s/%s" % [hull, s["id"]])
		var ms := float(Time.get_ticks_msec() - t0) / n
		ok("%s: раскраски видны на каждом корпусе" % st, bad.is_empty(), "%s; %.1f мс на раскраску" % [bad, ms])
	Art.set_style(Profile.gfx_style)
	# чужие данные
	var c: Dictionary = Look.clean({"accent": "zzz", "accent2": "ff0000", "body": "../x", "deco": 5, "num": 12345, "emblem": ["a"], "junk": "x".repeat(9999)})
	ok("мусор в данных заменён", c["accent"] == "" and c["accent2"] == "ff0000" and c["body"] == "std" and c["deco"] == "none" and c["num"] == 99 and c["emblem"] == "none" and not c.has("junk"))
	ok("не словарь — вид по умолчанию", Look.clean(null) == Look.clean({}))
	for i in 200:
		var r: Dictionary = Look.random_look()
		if Look.clean(r["cos"]) != r["cos"]:
			ok("случайный вид состоит из известных деталей", false, str(r))
			break
	# комплекты
	var before := {"color": Profile.color, "skin": Profile.skin, "cos": Profile.cos.duplicate()}
	var slot := Profile.look_slot
	Profile.set_look({"color": "ff5ad1", "skin": "camo", "cos": {"deco": "duck"}})
	Profile.use_look((slot + 1) % Profile.LOOK_SLOTS)
	Profile.set_look({"color": "3dd6ff", "skin": "web", "cos": {"deco": "horns"}})
	Profile.use_look(slot)
	ok("комплект вернулся", Profile.color == "ff5ad1" and Profile.skin == "camo" and Profile.cos["deco"] == "duck")
	Profile.use_look((slot + 1) % Profile.LOOK_SLOTS)
	ok("второй комплект не потерян", Profile.skin == "web" and Profile.cos["deco"] == "horns")
	Profile.use_look(slot)
	Profile.set_look(before)
	# перевод
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	var names: Array = []
	for slot_id in Look.SLOTS:
		names += Look.SLOTS[slot_id].map(func(e): return e[1])
	names += Profile.EMBLEMS.map(func(e): return e[1]) + Profile.EXHAUSTS.map(func(e): return e[1]) + Profile.SKINS.map(func(s): return s["name"])
	for t in game.GarageScript.TABS:
		names.append(t[0])
		names += t[1].map(func(s): return s[0])
	var untr: Array = names.filter(func(x): return not en.has(x))
	ok("всё переведено на английский", untr.is_empty(), str(untr))
	print("[look] DONE fails=%d" % fails)
	get_tree().quit()
