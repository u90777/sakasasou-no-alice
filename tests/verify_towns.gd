extends "res://tests/live_base.gd"
## 遠くの街8つ、街ごとの依頼、サイドストーリー、番号札の判の確認。
## godot --headless --fixed-fps 60 -s tests/verify_towns.gd

const NG_WORDS := ["見て見ぬふり", "罪と向き合う", "生命の樹", "セフィ", "カバラ", "死ん", "死ぬ", "亡く", "葬式", "あなたのせい", "殺"]


## 会話を最後まで進める。選択肢では want の文字があればそれを、なければ最後のものを選ぶ。
func play(want: String = "") -> int:
	var n := 0
	while h.dialogue.is_open() and n < 80:
		n += 1
		h.dialogue._step_at = -100000
		if h.dialogue._waiting:
			var cs: Array = h.dialogue._choices.get_children().map(func(b: Button) -> String: return b.text)
			h.dialogue._choose(cs.find(want) if cs.has(want) else cs.size() - 1)
		else:
			h.dialogue.advance()
		await process_frame
	return n


func go_to(p: Vector2) -> void:
	h.warp(p)
	await frames(3)
	h._refresh_action(main.get_player_world_pos())


## その人の隣へ行き、下のボタンと同じ操作で話す
func meet(who: String, want: String = "") -> bool:
	var local: bool = not h.folk.person(who).is_empty()
	var p: Dictionary = h.folk.person(who) if local else h.residents.person(who)
	await go_to(Vector2(p["pos"]) + Vector2(0, 30))
	var a := {"kind": "folk" if local else "talk", "who": who, "key": "x"}
	for again in range(4):             # 過去の話(verify_story.gd)が先に始まった時は、もう一度話しかける
		var was := "%s/%s" % [h.tales.on_id(), h.tales.state()["step"]]
		h.interact(a)
		await play(want)
		if was == "%s/%s" % [h.tales.on_id(), h.tales.state()["step"]]:
			break
	return true


func do_task(s: Dictionary) -> void:
	var t: Dictionary = h.book.episode(s)["task"]
	match String(t["type"]):
		"kill":
			for i in range(int(t["count"])):
				h.quests.on_event("kill", String(t["target"]))
		"mat":
			ps.add_material(String(t["target"]), int(t["count"]))
		"spot":
			var p: Vector2 = h.BOOK.spot_pos(t)
			await go_to(p + Vector2(0, 40))
			var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
			check(String(o.get("kind", "")) == "story_spot", "「%s」の探す場所に着くと、触れるボタンが出る" % s["title"])
			h.interact(o)
			await play()
		"visit":
			for id in t["targets"]:
				await go_to(h.TOWN.spawn_point(id))
				await frames(3)
		"talk":
			await meet(String(t["target"]))
		"gesture":
			var local: bool = not h.folk.person(String(t["target"])).is_empty()
			var who: Dictionary = h.folk.person(String(t["target"])) if local else h.residents.person(String(t["target"]))
			await go_to(Vector2(who["pos"]) + Vector2(0, 50))
			h.do_gesture(String(t["gesture"]))
			h.cancel_gesture()
		"path", "maze", "word", "cards":
			for i in range(int(t["count"])):
				h.quests.on_event(String(t["type"]), "path_01" if String(t["type"]) == "path" else String(t["target"]))
		"part":
			for i in range(4):
				if h.part_name() == String(t["target"]):
					break
				h.advance_part()
			var home := String(s["town"]) if String(s["town"]) != "" else String(h.TOWN.MAIN_ID)
			await go_to(h.TOWN.spawn_point(home))
			await seconds(1.2)


func run() -> Variant:
	print("\n--- 街の場所")
	await start("new")
	h.ws.d["main"]["ch"] = 99     # 本編の12話は verify_story.gd で確かめる
	var towns: Array = h.TOWN.list()
	check(towns.size() == 8, "遠くの街が8つある")
	var ok_field := true
	var ok_door := true
	var ok_props := true
	for tw in towns:
		var c: Vector2 = h.TOWN.center(tw)
		ok_field = ok_field and h.objects.field_at(c) == String(tw["field"])
		var n := int(C.field_of(String(tw["field"]))["sphere"])
		var d: Dictionary = h.ws.d["doors"].get("door_s%d" % n, {})
		ok_door = ok_door and String(d.get("name", "")) == String(tw["name"]) and h.TOWN.at(Vector2(d["pos"][0], d["pos"][1])) == String(tw["id"])
		await go_to(Vector2(d["pos"][0], d["pos"][1]) + Vector2(0, 60))
		for x in [Vector2.ZERO, Vector2(700, 400), Vector2(-700, -400)]:
			ok_props = ok_props and h.is_reserved_world(c + x)
		ok_props = ok_props and h.town_id == String(tw["id"])
	check(ok_field, "それぞれの街が、その場所の中にある")
	check(ok_door, "ワープの行き先が、街の名前になり、街の中の扉に着く")
	check(ok_props, "着くと街の中で、敵も障害物も出ない場所になっている")

	print("\n--- 街でできること")
	var tw0: Dictionary = towns[0]
	await go_to(h.TOWN.spawn_point(String(tw0["id"])))
	check(main.get_respawn_world_pos().distance_to(h.TOWN.spawn_point(String(tw0["id"]))) < 1.0, "倒れた時に、その街へ戻る")
	var opened := 0
	for s in h.TOWN.stations_of(String(tw0["id"])):
		await go_to(Vector2(s["pos"][0], s["pos"][1]) + Vector2(0, 50))
		if String(h.action.get("station", "")) == String(s["id"]):
			h.interact(h.action)
			await play()
			if String(s["id"]) == "reception":
				h.interact(h.action)
			if h.panel.visible:
				opened += 1
				h.panel.close()
		await frames(2)
	check(opened == 5, "窓口、倉庫、天気、ご用件、休憩が、指のボタンで開く(%d/5)" % opened)
	check(h.book.stamp_count() == 1, "窓口の最初の話で、番号札に判がつく")
	check(ps.dust >= 15, "判のごほうびが入る")
	var qrows: Array = C.array("quests.json").filter(func(q: Dictionary) -> bool: return String(q.get("town", "")) == String(tw0["id"]))
	check(qrows.size() == 3 and h.quests.accept(String(qrows[0]["id"])), "その街だけの依頼を受けられる")
	h.quests.abandon(String(qrows[0]["id"]))
	var bad := ""
	for q in C.array("quests.json"):
		if String(q["type"]) == "討伐" and not GD.enemies.any(func(e: Dictionary) -> bool: return e["name"] == q["target"]):
			bad += String(q["name"])
		if String(q["type"]) == "素材" and C.material_by_name(String(q["target"])).is_empty():
			bad += String(q["name"])
	check(bad == "", "全部の依頼の相手と素材が、実際にある %s" % bad)

	print("\n--- 判と、受付係の話")
	for tw in towns:
		await go_to(h.TOWN.spawn_point(String(tw["id"])))
		h.talk_keeper()
		await play()
		h.panel.close()
	check(h.book.stamp_count() == 8, "8つの街で判がそろう")
	h.ws.d["story"]["chapter2"] = true
	await go_to(Vector2(0, 0))
	for i in range(3):
		h._station("reception")
		await play()
	check(h.ws.d["scenes"].size() == 3, "判が2つ、5つ、8つの話を、受付係から順に聞ける")
	h._station("reception")
	check(h.panel.visible, "聞き終わると、いつもの受付が開く")
	h.panel.close()

	print("\n--- サイドストーリー")
	for r in C.array("residents.json"):
		h.ws.d["met"][String(r["id"])] = true
	ps.level = 20
	var eps := 0
	for s in h.book.stories():
		var id := String(s["id"])
		for i in range(s["episodes"].size()):
			ps.inventory.clear()
			var before := int(h.book.state(id)["ep"])
			await meet(String(s["giver"]), "話を聞く")
			if not h.book.is_on(s):
				check(false, "「%s」第%d話を受けられる" % [s["title"], i + 1])
				break
			if i == 0:
				var had: String = h.book.mark_for(String(s["giver"]))
				if had != "wait":
					check(false, "受けている印が出る(%s: %s)" % [s["title"], had])
			if String(h.book.episode(s)["task"]["type"]) != "part" and h.book.ready(s):
				check(false, "「%s」第%d話が、何もせずに終わらない" % [s["title"], i + 1])
			await do_task(s)
			if not h.book.ready(s):
				check(false, "「%s」第%d話の頼みごとを終えられる" % [s["title"], i + 1])
				break
			await meet(String(s["giver"]))
			if int(h.book.state(id)["ep"]) != before + 1:
				check(false, "「%s」第%d話を報告できる" % [s["title"], i + 1])
				break
			eps += 1
	check(eps == 80, "24本、80話を、最初から最後まで通して遊べる(%d話)" % eps)
	check(h.book.finished_count() == 24, "全部の話が「終わり」になる")

	print("\n--- 狩りに誘っている間")
	h.ws.d["side"].erase("side_r_nemu")
	await go_to(Vector2(0, 60))
	h.set_party("nemu", true)
	await seconds(1.5)
	var np: Vector2 = h.residents.where(h.residents.person("nemu"))
	pl.global_position = h.to_global(np + Vector2(0, 20))
	await frames(2)
	check(String(h.residents.nearest(np + Vector2(0, 20)).get("who", "")) == "nemu", "狩りに誘っている仲間にも、街で話しかけられる")
	h.talk("nemu")
	await play("話を聞く")
	check(h.book.is_on(h.book.story_of("nemu")), "誘っている仲間の話も受けられる")
	h.set_party("nemu", false)
	h.ws.d["side"]["side_r_nemu"] = {"ep": 3, "on": false, "got": 0, "seen": []}

	print("\n--- 文と、方角")
	var all := FileAccess.get_file_as_string("res://data/side_stories.json") + FileAccess.get_file_as_string("res://data/story_extra.json") + FileAccess.get_file_as_string("res://data/towns.json")
	check(not NG_WORDS.any(func(w: String) -> bool: return all.contains(w)), "使わないと決めた言葉が入っていない")
	var bad_dir := ""
	for s in h.book.stories():
		for e in s["episodes"]:
			var t: Dictionary = e["task"]
			for l in e["intro"] + e["done"] + t.get("lines", []):
				if l is String and l.begins_with("@") and not l.begins_with("@- ") and h.FOLK.display_name(l.substr(1, l.find(" ") - 1)) == "":
					bad_dir += "話す人なし "
			if String(t["type"]) == "spot":
				var hour: int = main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(Vector2(t["offset"][0], t["offset"][1]))
				if not String(t["text"]).contains("%d時" % hour) or h.objects.field_at(h.BOOK.spot_pos(t)) != String(t["field"]) or C.tex(String(t["tex"])) == null:
					bad_dir += "%s(%d時,%s) " % [s["title"], hour, h.objects.field_at(h.BOOK.spot_pos(t))]
			if String(t["type"]) == "mat" and GD.materials_by_id.get(String(t["target"]), {}).is_empty():
				bad_dir += String(t["target"])
			if String(t["type"]) in ["mat", "kill"] and not String(t["text"]).contains("%d" % int(t["count"])):
				bad_dir += "数が違う:%s " % e["title"]
			if String(t["type"]) == "mat" and not String(t["text"]).contains(String(GD.materials_by_id[String(t["target"])]["name"])):
				bad_dir += "素材名:%s " % e["title"]
			if String(t["type"]) == "kill" and not String(t["text"]).contains(String(GD.enemies_by_id[String(t["target"])]["name"])):
				bad_dir += "敵の名前:%s " % e["title"]
	check(bad_dir == "", "文に書いた方角、数、名前が、実際と同じ %s" % bad_dir)
	for tw in towns:
		for k in ["house"]:
			if C.tex(String(tw[k])) == null or C.tex("npc_" + String(tw["keeper"]["id"])) == null:
				check(false, "絵がある: %s" % tw["name"])
		for f in tw["folks"]:
			if C.tex("npc_" + String(f["id"])) == null:
				check(false, "絵がある: %s" % f["name"])

	print("\n--- 画面と保存")
	for i in range(5):
		h.pages.records(i)
		await frames(1)
	h.panel.close()
	h.pages._side_reread(h.book.stories()[0])
	check(h.panel.visible, "終わった話を読み返せる")
	h.panel.close()
	check(h.save("test"), "保存できる")
	await start("continue")
	check(h.book.finished_count() == 24 and h.book.stamp_count() == 8 and h.ws.d["scenes"].size() == 3, "閉じて開き直しても、物語の進みが残る")
	# 前の版の記録(物語の項目がない)でも始められる
	var r: Dictionary = SAVE.read()["data"]
	for k in ["side", "stamps", "scenes", "main"]:
		r["world"].erase(k)
	SAVE.write(r)
	await start("continue")
	check(h.book.finished_count() == 0 and int(ps.level) == 20, "前の版の記録から続けると、強さは残り、話は最初から始まる")
	return true
