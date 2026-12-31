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
	for pre in [["body", "hull_b_"], ["tower", "turret_b_"], ["muz", "muz_"], ["decal", "decal_"], ["deco", "deco_"], ["rear", "rear_"], ["pal", "pal_"], ["pal", "spal_"], ["deco", "sdeco_"], ["rear", "srear_"], ["decal", "sdecal_"]]:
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
		for hull in ["hull", "hull_ram", "hull_phantom", "turret", "side_hull"] + parts.filter(func(p): return p.begins_with("hull_") or p.begins_with("turret_")):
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
	var good := Look.OWN_START
	var own_bad: Array = [good + "0", good.left(143), good.left(143) + "g", good.left(143) + "F", "", 7, ["a"], "0".repeat(100000)]
	ok("свой рисунок проходит, испорченный отброшен", Look.clean({"own": good})["own"] == good and own_bad.all(func(s): return Look.clean({"own": s})["own"] == ""))
	ok("рисунок попал в картинку", Look.own_tex(good).get_image().get_pixel(6 * 6, 0).is_equal_approx(Color(Look.OWN_COLORS[7])) and Look.own_tex(good).get_image().get_pixel(0, 0).a == 0.0)
	var c0 := Profile.cos.duplicate()
	Profile.cos.merge({"own": good, "emblem": "star"}, true)
	ok("неиспользуемый рисунок не отправляется", Profile.cosmetics()["own"] == "" and Profile.cos["own"] == good)
	Profile.cos = c0
	for i in 200:
		var r: Dictionary = Look.random_look()
		if Look.clean(r["cos"]) != r["cos"]:
			ok("случайный вид состоит из известных деталей", false, str(r))
			break
	# комплекты
	var before := {"color": Profile.color, "skin": Profile.skin, "cos": Profile.cos.duplicate()}
	var slot := Profile.look_slot
	Profile.granted = ["deco/duck", "skin/web"]
	Profile.set_look({"color": "ff5ad1", "skin": "camo", "cos": {"deco": "duck"}})
	Profile.use_look((slot + 1) % Profile.LOOK_SLOTS)
	Profile.set_look({"color": "3dd6ff", "skin": "web", "cos": {"deco": "horns"}})
	Profile.use_look(slot)
	ok("комплект вернулся", Profile.color == "ff5ad1" and Profile.skin == "camo" and Profile.cos["deco"] == "duck")
	Profile.use_look((slot + 1) % Profile.LOOK_SLOTS)
	ok("второй комплект не потерян", Profile.skin == "web" and Profile.cos["deco"] == "horns")
	Profile.use_look(slot)
	Profile.set_look(before)
	Profile.granted = []
	# холст: мазок мышью, зеркало, отмена, рисунок попал в профиль
	var keep: Dictionary = Profile.cos.duplicate()
	Profile.cos.merge({"own": "", "emblem": "none"}, true)
	game.garage.tab = game.GarageScript.TABS.map(func(t): return t[0]).find("Рисунок")
	game.garage.open()
	var cv: Control = game.garage._canvas
	cv.replace("0".repeat(144))
	for ev in [[true, Vector2(1, 1)], [null, Vector2(3, 1)], [false, Vector2(3, 1)]]:
		var e: InputEvent = InputEventMouseMotion.new() if ev[0] == null else InputEventMouseButton.new()
		if ev[0] != null:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = ev[0]
		e.position = (ev[1] + Vector2(0.5, 0.5)) * cv.CELL
		cv._gui_input(e)
	var line := "0".repeat(12) + "055500005550" + "0".repeat(120)
	ok("мазок красит линию и отражается", Profile.cos["own"] == line and Profile.cos["emblem"] == "own", str(Profile.cos["own"]).substr(12, 12))
	cv.step_back()
	ok("отмена возвращает прошлый рисунок", Profile.cos["own"] == "0".repeat(144))
	cv.get_child(0).pressed.emit()
	ok("клетка нажимается с геймпада", Profile.cos["own"].begins_with("500000000005"))
	Profile.cos = keep
	game.garage_panel.visible = false
	game.menu_panel.visible = true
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
	# общий лист картинок не отстал от самих картинок
	if FileAccess.file_exists("res://tools/atlas.py"):
		var stale: Array = []
		for st in ["cartoon", "pixel", "neon", "pop", "comic", "table"]:
			var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [Art.ATLAS, st]))
			for f in sheet:
				if FileAccess.get_md5("%s/%s/%s" % [Art.ROOT, st, f]) != sheet[f][4]:
					stale.append(st + "/" + f)
		ok("лист картинок свежий (иначе запустите tools/atlas.py)", stale.is_empty(), str(stale.slice(0, 5)))
	print("[look] DONE fails=%d" % fails)
	get_tree().quit()
