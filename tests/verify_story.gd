extends "res://tests/live_base.gd"
## 本編の18話と、住人の過去の話17話: 最初から最後まで、戦わずに進められる。案内の場所、選んだことの記録、並べ替え、思い出、見直し、台所の会話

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


## 次の選択肢まで進めて、i番目を選ぶ
func answer(i: int) -> void:
	var d: CanvasLayer = h.dialogue
	for k in range(80):
		d._step_at = -100000
		if d._waiting:
			break
		d.advance()
	check(d._waiting, "返事を選ぶ所がある") if not d._waiting else null
	d._choose(i)
	for k in range(80):
		# 返事を読み終えて、次の問いか、終わりの文まで
		d._step_at = -100000
		if not d.is_open() or d._waiting or d._i == 0:
			break
		d.advance()


func go(p: Vector2) -> void:
	main.teleport_to_world_pos(p)
	h.sync_origin()
	h.objects.rebuild()
	await frames(4)


func talk_first(who: String, pick: int) -> void:
	await go(h.guide._who_pos(who) + Vector2(0, 40))
	if who == "receptionist":
		h._station("reception")
	else:
		h.talk(who)
	await talk_all(pick)


## 1つの話を、最後まで進める
func whole(pick: int) -> int:
	var c: Dictionary = S.chapter()
	var was_at: int = S.at()
	var n := 0
	while S.at() == was_at and n < 14:
		var was := int(S.state()["step"])
		n += 1
		if not await do_step(pick):
			return -1
		if S.at() == was_at and int(S.state()["step"]) == was:
			check(false, "進まない: %s %s" % [c["title"], S.step()["goal"]])
			return -1
	return n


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
		"pick":
			var n: int = s["points"].size()
			for i in range(n):
				var o2: Dictionary = {}
				var want: int = (int(s["right"]) + 1 + i) % n      # 違う物から先に調べる
				await go(S.spot(s["points"][want]["at"]))
				o2 = h.objects.nearest(main.get_player_world_pos())
				if String(o2.get("kind", "")) != "main_story" or int(o2["i"]) != want:
					check(false, "そこに、くらべる物がある: %s %s" % [s["goal"], o2])
					return false
				h.interact(o2)
				await talk_all(pick)
				if i < n - 1 and (S.kind() != "pick" or S.got().size() != i + 1):
					check(false, "違う物を選んでも、進まず、やり直せる: %s" % s["goal"])
		"listen":
			await go(g["pos"])
			var o3: Dictionary = h.objects.nearest(main.get_player_world_pos())
			if String(o3.get("kind", "")) != "main_story":
				check(false, "そこに、話す相手がいる: %s %s" % [s["goal"], o3])
				return false
			h.interact(o3)
			var step_was := int(S.state()["step"])
			var ch_was: int = S.at()
			for q in s["rounds"]:
				var bad: int = (int(q["ok"]) + 1) % q["opts"].size()
				await answer(bad)
				if S.at() != ch_was or int(S.state()["step"]) != step_was or not h.dialogue.is_open():
					check(false, "合わない返事でも、終わらず、もう一度選べる: %s" % s["goal"])
				await answer(int(q["ok"]))
			await talk_all(pick)
		"follow":
			await go(S.spot(s["from"]))
			h.interact(h.objects.nearest(main.get_player_world_pos()))
			for i in range(4000):
				if S.walking.is_empty():
					break
				if i % 10 == 0:
					main.teleport_to_world_pos(Vector2(S.walking["pos"]) + Vector2(-60, 20))
				await frames(1)
			await talk_all(pick)
		"trail":
			for q in s["points"]:
				await go(S.spot(q))
				await frames(6)
			await talk_all(pick)
		"wait":
			await go(S.spot(s["at"]))
			check(main.spawner.paused, "耳をすます間は、敵が出ない") if S == h.story and S.at() == 4 else null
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
			check(not main.spawner.paused and not h.residents.gone("beginner"), "送った後は、元どおり") if S == h.story and S.at() == 1 else null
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
	check(S.called() and h.life.signs_found() == 12, "落とし物が、12個そろう (%d)" % h.life.signs_found())
	check(h.ws.d["main"]["flags"].size() == 3, "選んだことが残る %s" % h.ws.d["main"]["flags"])
	check(bool(h.ws.d["hidden_open"]), "裏返しの街への道が、物語で開く")
	print("    倒した敵 %d体" % (main.kill_count - kills))
	print("[1b] 住人の過去の話 17話")
	var T: Node2D = h.tales
	for p in h.residents.people:
		h.ws.d["heard"][String(p["id"])] = true
		h.ws.d["met"][String(p["id"])] = true
	st["listen"] = true
	check(T.mark("nemu", "") == "story", "始められる人に、印が出る")
	# 途中で別の人の話を始めても、元の話の続きへ戻れる
	await talk_first("nemu", 0)
	check(T.on_id() == "nemu_1" and h.guide.chosen() == "tale:nemu_1" and h.guide.current()["key"] == "tale:nemu_1", "話しかけると始まり、案内が替わる")
	await talk_first("milk", 0)
	check(T.on_id() == "milk_1" and int(T.state_of("nemu_1")["step"]) == 1, "別の話へ替えても、途中が残る")
	h.guide.choose("tale:nemu_1")
	check(T.on_id() == "nemu_1" and T.kind() == "find" and h.guide.current()["what"] == T.step()["goal"], "一覧の「案内する」で、続きへ戻る")
	h.guide.choose("tale:milk_1")
	S = T
	check(await whole(1) > 0 and T.done("milk_1"), "2つめの話を、先に終えられる")
	for round in range(3):
		for c in T.all():
			var id := String(c["id"])
			if T.done(id) or String(T.next_of(String(c["who"])).get("id", "")) != id:
				continue
			if T.on_id() != id:
				if T.started(id):
					h.guide.choose("tale:" + id)
				else:
					for again in range(5):      # 受付係は、先に話すことがある
						if T.on_id() != id:
							await talk_first(String(c["who"]), round % 2)
							h.panel.close() if h.panel.visible else null
			var k := await whole(round % 2)
			check(k > 0 and T.done(id), "「%s」が終わる" % c["title"])
			if k < 0:
				return false
	check(T.at() == T.all().size() and h.story.flags().has("done_album"), "全部の話が終わる (%d)" % T.at())
	check(T.open_list().is_empty() and h.guide.current().get("key", "main") == "main", "終わると、案内は本編へ戻る")
	S = h.story
	h.guide.choose("main")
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
	print("[2b] 第2部 6話")
	check(S.chapter().is_empty(), "受付係と話すまで、第2部は始まらない")
	st["after"] = true
	for i in range(12, 18):
		var c2: Dictionary = S.chapter()
		var k2 := await whole(i % 2)
		check(k2 == c2["steps"].size(), "%d話「%s」が、%d段で終わる" % [i + 1, c2["title"], k2])
		if k2 < 0:
			return false
	check(S.finished() and S.reread_list().size() == 18 and h.life.signs_found() == 12, "18話の全部が終わる")
	check(S.react("nemu") != "" and S.react("nemu") == "", "話の後、街の人の一言が1度だけ変わる")
	for t in [S, T]:
		for c3 in t.reread_list():
			if t.reread(c3).size() < 10:
				check(false, "読み返せる: %s" % c3["title"])
	h.pages.records(0)
	await frames(3)
	check(h.panel.visible, "全部終わった後も、物語の画面が開く")
	h.panel.close()
	h.pages.quest_list()
	await frames(3)
	h.panel.close()
	print("    倒した敵 %d体" % (main.kill_count - kills))
	print("[3] 続きから")
	h.ws.d["main"] = {"ch": 3, "step": 2, "got": [], "flags": {"cup": 1}}
	h.save("test")
	await start("continue")
	S = h.story
	check(S.at() == 3 and S.kind() == "order" and int(S.ws.d["main"]["flags"]["cup"]) == 1, "話の途中から、続けられる")
	return true
