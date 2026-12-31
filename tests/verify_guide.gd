extends "res://tests/live_base.gd"
## 道案内: 本編、サイドストーリー、街の依頼、本日のご用件の、全部で「何をするか」と「どこか」が出て、矢印が正しい方角を指す

var G: Node2D


func run() -> Variant:
	await start("new")
	G = h.guide
	pl.damage_taken_mult = 0.0
	var HX: Control = h.hud_extra
	# ---- 本編
	print("[1] 本編")
	var st: Dictionary = h.ws.d["story"]
	st.erase("chapter1")
	check(G.main_goal()["what"].contains("受付係") and G.main_goal()["pos"] == Vector2(0, -84), "最初は、受付係")
	st["chapter1"] = true
	await frames(30)
	check(HX.guide_btn.visible and HX.guide_tag.text.begins_with("本編") and HX.guide_what.text == G.main_goal()["what"], "何も選ばなくても、右上に本編が出る: %s" % HX.guide_what.text)
	var order := []
	for i in range(8):
		var g: Dictionary = G.main_goal()
		var who: String = G._next_person()
		order.append(who)
		if g["pos"] != h.residents.where(h.residents.person(who)) or not g["what"].contains(h.FOLK.display_name(who)):
			order.append("ずれ")
		h.residents.talk_lines(who)
		h.residents.talk_lines(who)
		if h.ws.d["heard"].size() < 8:
			check(G.main_goal()["what"].contains("あと12体"), "%d人目の後は、敵を倒すと進むと案内する" % (i + 1))
			var was: int = h.ws.d["heard"].size()
			h.residents.talk_lines(String(h.residents.people[(i + 3) % 8]["id"]))
			check(h.ws.d["heard"].size() == was, "倒していなければ、次の人の話はまだ聞けない")
		if i % 2 == 0:
			h.advance_part()
		else:
			main.kill_count += 12
	check(order.size() == 8 and h.ws.d["heard"].size() == 8, "8人を、1人ずつ案内する %s" % [order])
	check(G.main_goal()["pos"] == Vector2(0, -84), "8人の後は、受付係")
	st["chapter2"] = true
	ps.level = 3
	var towns := {}
	for i in range(20):
		var g2: Dictionary = G.main_goal()
		if not h.book.stamp_scene().is_empty():
			check(g2["pos"] == Vector2(0, -84), "判の数の話は、受付係 (%d個)" % h.book.stamp_count())
			h.ws.d["scenes"][String(h.book.stamp_scene()["id"])] = true
			continue
		var t: String = h.TOWN.at(g2["pos"])
		if t == "" or t == "town_main":
			break
		towns[t] = true
		h.book.take_stamp(h.TOWN.by_id(t))
	check(towns.size() == 8, "レベルが低い間は、8つの街を先に案内する (%d)" % towns.size())
	check(G.main_goal()["pos"] == h.COURT.gate_pos(), "次は、浴室の法廷")
	h.ws.d["stamps"].clear()
	h.ws.d["scenes"].clear()
	ps.level = 20
	check(G.main_goal()["pos"] == h.COURT.gate_pos(), "レベルが上がっていたら、街より先に法廷")
	st["chapter3"] = true
	for tw in h.TOWN.list():
		h.ws.d["stamps"][String(tw["id"])] = true
	for x in C.dict("story_extra.json")["stamps"]:
		h.ws.d["scenes"][String(x["id"])] = true
	check(G.main_goal()["pos"] == h.fin.KITCHEN.door_pos(), "その次は、最後の扉")
	st["kitchen"] = true
	check(G.main_goal().is_empty(), "扉へ行った後は、急かさない")
	await frames(30)
	check(not HX.guide_btn.visible, "行く所がなければ、右上も空く")
	# ---- 寄り道
	var sg: Dictionary = G.signs_goal()
	check(sg["prog"] == "0/12" and G._foes_at(sg["pos"]) != "", "置いていかれた物の寄り道が、場所つきで出る: %s" % sg["what"])
	# ---- サイドストーリー
	print("[2] サイドストーリー")
	var bad := []
	var n := 0
	var kinds := {}
	for s in h.book.stories():
		var id := String(s["id"])
		h.ws.d["side"].erase(id)
		for ep in range(s["episodes"].size()):
			h.ws.d["side"][id] = {"ep": ep, "on": false, "got": 0, "seen": []}
			var a: Dictionary = G.side_goal(s)
			if a["pos"] != G._who_pos(String(s["giver"])) or a["pos"] == Vector2.INF:
				bad.append([id, ep, "話す人"])
			h.book.accept(s)
			var t2: Dictionary = s["episodes"][ep]["task"]
			var b: Dictionary = G.side_goal(s)
			n += 1
			kinds[t2["type"]] = true
			if b["what"] == "" or b["how"] == "" or b["pos"] == Vector2.INF:
				bad.append([id, ep, t2["type"], b])
			if String(t2["type"]) in ["kill", "mat"]:
				var e: Dictionary = GD.enemies_by_id[t2["target"]] if t2["type"] == "kill" else G._dropper(String(t2["target"]))
				if String(e["class"]) != "boss" and G._foes_at(b["pos"]) != String(e["field"]):
					bad.append([id, ep, "敵の場所", G._foes_at(b["pos"]), e["field"]])
		h.ws.d["side"].erase(id)
	check(bad.is_empty() and n >= 80, "%d話の全部に、すること、助言、場所がある %s" % [n, bad.slice(0, 3)])
	print("    種類: ", kinds.keys())
	# ---- 依頼
	print("[3] 依頼と、本日のご用件")
	bad.clear()
	for q in C.array("quests.json"):
		h.ws.d["quests"] = {String(q["id"]): 0}
		var g3: Dictionary = G.quest_goal(q)
		if g3["how"] == "" or g3["pos"] == Vector2.INF or not g3["what"].contains(String(q["target"])):
			bad.append(q["id"])
	check(bad.is_empty(), "依頼34件の全部に、場所がある %s" % [bad])
	h.ws.d["quests"] = {}
	var types := {}
	for serial in range(400):
		for o in h.quests.offers(serial):
			var g4: Dictionary = G.daily_goal(o)
			types[o["type"]] = true
			if g4["what"] == "" or g4["what"].contains("{") or (g4["how"] == "" and g4["pos"] == Vector2.INF):
				bad.append([o["type"], g4])
			if types.size() >= 11 and serial > 60:
				break
	check(bad.is_empty() and types.size() == 11, "用件11種類の全部に、することが出る (%d) %s" % [types.size(), bad.slice(0, 2)])
	# ---- 矢印と、画面
	print("[4] 矢印と画面")
	bad.clear()
	var s0: Dictionary = h.book.stories()[0]
	h.book.accept(s0)
	var key := "side:" + String(s0["id"])
	G.choose(key)
	for p in [Vector2(9000, 3000), Vector2(-14000, 30000), Vector2(3000, -9000), Vector2(20000, 90000)]:
		main.teleport_to_world_pos(p)
		await frames(40)
		var g5: Dictionary = G.goal
		if String(g5["key"]) != key:
			bad.append("選んだ物でない")
		if not g5["here"]:
			var hr: int = main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(Vector2(g5["pos"]) - main.get_player_world_pos())
			if not HX.guide_way.text.begins_with("%d時" % hr) or G._foes_at(g5["pos"]) != "sleep":
				bad.append([p, HX.guide_way.text, hr])
	check(bad.is_empty(), "どこにいても、方角と行き先が正しい %s" % [bad])
	main.teleport_to_world_pos(Vector2(h.TOWN.center(h.TOWN.by_id("town_sleep"))) + Vector2(0, 2600))
	await frames(40)
	check(HX.guide_way.text == "この辺りにいます" and not G.has_arrow(), "着いたら「この辺りにいます」")
	HX.set_guide({"key": "x", "tag": "話", "title": "「とても長い名前の話がここに入る」 第10話", "what": "とても長い説明の文が、二行になっても、はみ出さずに、ほかのボタンと重ならないことを確かめるための文です。まだまだ続きます", "how": "", "pos": Vector2(0, -90000), "area": false, "here": false, "prog": "10/10", "ready": false})
	var over := []
	var rects: Array = [HX.guide_btn, HX.map_area, main.hud._banner_panel].map(func(c: Control) -> Rect2: return c.get_global_rect())
	for x in main.hud._safe_container.get_node("TopRight").find_children("*", "Button", true, false):
		rects.append(x.get_global_rect())
	for i in range(rects.size()):
		for j in range(i):
			if rects[i].intersects(rects[j]):
				over.append([i, j])
		for sk in main.hud._skill_centers.values():
			if rects[i].grow(30.0).has_point(sk):
				over.append([i, "技"])
	check(over.is_empty() and rects.size() >= 7, "長い文でも、ほかのボタンと重ならない(%d個) %s" % [rects.size(), over])
	# ---- 一覧から選ぶ、終わったら本編へ戻る、記録に残る
	print("[5] 一覧")
	st.erase("kitchen")
	h.quests.accept("quest_01")
	h.quests.accept_daily(0)
	for i in range(3):
		h.pages.quest_list(i)
		await frames(2)
		check(h.panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text in ["案内する", "窓口を開く"]).size() >= [3, 10, 8][i], "一覧の%dページ目に「案内する」が並ぶ" % (i + 1))
		h.panel.close()
	h.pages.quest_list(0)
	await frames(2)
	for b in h.panel.find_children("*", "Button", true, false):
		if b.text == "案内をやめる":
			b.pressed.emit()
			break
	h.panel.close()
	await frames(30)
	check(G.chosen() == "off" and not HX.guide_btn.visible, "「案内をやめる」で消える")
	G.choose(key)
	var copy: RefCounted = h.WS.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(h.ws.d)))
	check(String(copy.d["guide"]) == key, "選んだ案内は、記録に残る")
	h.ws.d["side"][String(s0["id"])] = {"ep": s0["episodes"].size(), "on": false, "got": 0, "seen": []}
	await frames(30)
	check(G.chosen() == "main" and HX.guide_tag.text.begins_with("本編"), "話が終わったら、本編の案内に戻る")
	# ---- 近くへワープ
	main.teleport_to_world_pos(Vector2(9000, 3000))
	await frames(4)
	var to: Dictionary = G.shortcut(G.main_goal())
	h.pages._go_near(to)
	await frames(4)
	check(main.get_player_world_pos().distance_to(G.main_goal()["pos"]) < float(to["d"]) + 300.0, "「近くへワープ」で、行き先の近くへ着く (%s)" % to["name"])
	return true
