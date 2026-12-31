extends "res://tests/live_base.gd"
## 本編の12話: 最初から最後まで、戦わずに進められる。案内の場所、選んだことの記録、並べ替え、思い出、見直し、台所の会話

var S: Node2D


## 会話を終わりまで進める。選択肢は pick 番目
func talk_all(pick: int = 0) -> void:
	var d: CanvasLayer = h.dialogue
	var n := 0
	while d.is_open() and n < 200:
		n += 1
		d._step_at = -100000
		if d._waiting:
			d._choose(mini(pick, d._choices.get_child_count() - 1))
		else:
			d.advance()
	await frames(2)


func go(p: Vector2) -> void:
	main.teleport_to_world_pos(p)
	h.sync_origin()
	h.objects.rebuild()
	await frames(4)


func do_step(pick: int) -> bool:
	var s: Dictionary = S.step()
	var g: Dictionary = S.goal()
	if g["what"] == "" or (g["pos"] == Vector2.INF and not String(s["do"]) in ["order", "memory"]):
		check(false, "案内に、場所がある: %s" % g)
	match String(s["do"]):
		"talk":
			await go(g["pos"] + Vector2(0, 40))
			if String(s["who"]) == "receptionist":
				h._station("reception")
			else:
				h.talk(String(s["who"]))
			await talk_all(pick)
		"look", "find":
			for i in range(1 if String(s["do"]) == "look" else s["points"].size()):
				await go(S.goal()["pos"])
				var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
				if String(o.get("kind", "")) != "main_story" or h.is_reserved_world(o["pos"], 0.0):
					check(false, "そこに、調べる物がある: %s %s" % [s["goal"], o])
					return false
				h.interact(o)
				await talk_all(pick)
		"trail":
			for q in s["points"]:
				await go(S.spot(q))
				await frames(6)
			await talk_all(pick)
		"wait":
			await go(S.spot(s["at"]))
			check(main.spawner.paused, "耳をすます間は、敵が出ない") if S.at() == 4 else null
			for i in range(int(s["sec"]) * 60 + 40):
				if h.dialogue.is_open():
					break
				await frames(1)
			await talk_all(pick)
		"walk":
			await go(S.spot(s["from"]))
			h.interact(h.objects.nearest(main.get_player_world_pos()))
			var a: Vector2 = S.spot(s["from"])
			var b: Vector2 = S.spot(s["at"])
			for i in range(180):
				if S.walking.is_empty():
					break
				main.teleport_to_world_pos(a.lerp(b, float(i) / 179.0))
				await frames(3)
			await seconds(1.5)
			await talk_all(pick)
			check(not main.spawner.paused and not h.residents.away.has("beginner"), "送った後は、元どおり") if S.at() == 1 else null
		"order":
			await seconds(1.0)
			check(h.panel.visible, "並べ替えの画面が開く")
			for i in range(s["pieces"].size() - 1, -1, -1):
				S._pick(i)
			check(S.kind() == "order" and S._picked.is_empty(), "順番が違う時は、やり直せる")
			for i in range(s["pieces"].size()):
				S._pick(i)
			await talk_all(pick)
		"memory":
			await seconds(0.8)
			check(S.memory.is_open() and C.tex("mem_" + String(s["pic"])) != null, "思い出の絵が出る: %s" % s["pic"])
			S.memory.skip()
			await frames(2)
	return true


func run() -> Variant:
	await start("new")
	S = h.story
	h.ws.d["part"] = 1
	pl.damage_taken_mult = 0.0
	var st: Dictionary = h.ws.d["story"]
	check(st.has("chapter1") or S.goal().is_empty(), "受付係と話す前は、出ない")
	st["chapter1"] = true
	var kills: int = main.kill_count
	print("[1] 12話を、続けて進める")
	for i in range(12):
		if S.chapter().is_empty():
			check(String(S.chapters()[i]["need"]) != "", "%d話の前に、本編の区切りがある" % (i + 1))
			st["chapter2"] = true
			if String(S.chapters()[i]["need"]) == "chapter3":
				st["chapter3"] = true
		var c: Dictionary = S.chapter()
		var n := 0
		while S.at() == i and n < 12:
			var was := int(h.ws.d["main"]["step"])
			n += 1
			if not await do_step(i % 2):
				return false
			if S.at() == i and int(h.ws.d["main"]["step"]) == was:
				check(false, "進まない: %d話 %s" % [i + 1, S.step()["goal"]])
				return false
		check(S.at() == i + 1 and n == c["steps"].size(), "%d話「%s」が、%d段で終わる" % [i + 1, c["title"], n])
	check(S.finished() and h.life.signs_found() == 12, "落とし物が、12個そろう (%d)" % h.life.signs_found())
	check(h.ws.d["main"]["flags"].size() == 3, "選んだことが残る %s" % h.ws.d["main"]["flags"])
	check(bool(h.ws.d["hidden_open"]), "裏返しの街への道が、物語で開く")
	print("    倒した敵 %d体" % (main.kill_count - kills))
	print("[2] 見直しと、台所")
	check(S.reread_list().size() == 12 and S.reread(S.chapters()[0]).size() > 20, "終わった話を、読み返せる")
	h.pages.records(0)
	await frames(3)
	check(h.panel.visible, "物語の画面が開く")
	h.panel.close()
	h.ws.d["answered"] = false
	h.fin.kitchen.answer()
	await frames(2)
	check(h.dialogue._name.text == "" , "受話器を取る")
	await talk_all(0)
	for i in range(14):
		if h.dialogue.is_open():
			await talk_all(0)
	check(bool(h.ws.d["answered"]) and h.ws.d["said"].size() == 12, "12の思い出を、全部話せる (%d)" % h.ws.d["said"].size())
	print("[3] 続きから")
	h.ws.d["main"] = {"ch": 3, "step": 2, "got": [], "flags": {"cup": 1}}
	h.save("test")
	await start("continue")
	S = h.story
	check(S.at() == 3 and S.kind() == "order" and int(S.ws.d["main"]["flags"]["cup"]) == 1, "話の途中から、続けられる")
	return true
