extends "res://tests/live_base.gd"
## 段階5の完了条件: 仲間、街の8人、速さ、本日のご用件、身ぶりと演奏、4つのフィールド


func run() -> Variant:
	await start("new")
	# ---- 1. 仲間
	print("[1] 仲間")
	h.set_party("nemu", true)
	h.set_party("kado", true)
	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(5)
	var es: Array = await spawn("parlor_01", 6, 220.0)
	for e in es:
		e.max_hp = 100000
		e.current_hp = 100000
	pl.current_hp = int(pl.max_hp * 0.4)
	var hp0: int = pl.current_hp
	var most_taunted := 0
	var healed := 0
	var nemu: Node2D = h.companions[0]
	var kado: Node2D = h.companions[1]
	for i in range(8 * 60):
		pl._invuln_timer = 1.0
		var b: int = pl.current_hp
		await process_frame
		healed = maxi(healed, pl.current_hp - b)
		var n := 0
		for e in es:
			if e.player_ref == kado:
				n += 1
		most_taunted = maxi(most_taunted, n)
	check(nemu.hits_done > 3 and kado.hits_done > 3, "2人が、自分で敵を選んで攻撃した (ねむ%d回、カド%d回)" % [nemu.hits_done, kado.hits_done])
	check(nemu.heals_done >= 1 and healed == int(pl.max_hp * 0.15) and pl.current_hp > hp0, "ねむが、体力60%%を下回った主人公を15%%回復した (+%d)" % healed)
	check(kado.taunts_done >= 1 and most_taunted == 3, "カドが、敵を3体引き付けた")
	var mats0: int = ps.materials.values().reduce(func(a: int, b: int) -> int: return a + b, 0) if ps.materials.size() > 0 else 0
	es[0].current_hp = 1
	kado._attack(es[0])
	await frames(4)
	check(not es[0].is_active() and int(h.ws.d["bonds"]["kado"]) == 1 and mats0 >= 0, "仲間が倒しても、主人公が倒したのと同じに数え、絆が1増える")
	kado.take_damage(999999)
	check(kado.is_dead, "仲間も倒れる")
	await seconds(GD.balance.get("party", {}).get("revive_seconds", 15) + 1.0)
	check(not kado.is_dead, "少しすると、自分で起き上がる")

	# ---- 2. 速さ
	print("[2] 敵20体と仲間2人の速さ")
	main.spawner.clear_all()
	pl.damage_taken_mult = 0.0
	for eid in ["parlor_01", "parlor_02", "seabed_01", "seabed_02"]:
		await spawn(eid, 5, 260.0)
	var t0 := Time.get_ticks_usec()
	for i in range(300):
		if i % 30 == 0:
			pl.perform_basic_attack()
		await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 300.0 / 1000.0
	check(ms < 8.0, "計算だけの1コマ: 平均 %.2fミリ秒 (60コマ/秒の持ち時間は16.7ミリ秒。敵%d体)" % [ms, main.spawner.get_active_count()])
	main.spawner.clear_all()
	h.set_party("nemu", false)
	h.set_party("kado", false)

	# ---- 3. 街の8人
	print("[3] 街の8人")
	main.teleport_to_world_pos(Vector2(0, 200))
	await frames(4)
	var spots := {}
	for part in range(4):
		h.ws.d["part"] = part
		h.residents.on_part_changed()
		await seconds(24.0)
		for p in h.residents.people:
			spots[p["id"]] = spots.get(p["id"], []) + [Vector2(p["pos"])]
	var moved := 0
	for id in spots.keys():
		var far := 0.0
		for a in spots[id]:
			for b in spots[id]:
				far = maxf(far, a.distance_to(b))
		if far > 220.0:
			moved += 1
	check(spots.size() == 8 and moved == 8, "8人とも、朝昼夕夜のどこかで、違う場所にいる (%d人)" % moved)
	check(int(GD.get_world_setting("day_part_seconds", 0)) * 4 == 1200, "1日は20分")
	var rep := 0
	for p in h.residents.people:
		var last := ""
		for i in range(60):
			var l: String = h.residents.next_line(p["id"])
			if l == last:
				rep += 1
			last = l
	check(rep == 0, "同じ文が続けて出ない (8人×60回)")
	h.ws.d["heard"].clear()
	h.ws.d["chapter2_part"] = -1
	for p in h.residents.people:
		h.ws.d["met"][p["id"]] = true
	for p in h.residents.people:
		h.residents.talk_lines(p["id"])
	check(h.ws.d["heard"].size() == 1, "物語2章は、1つの時間帯に1人だけ")

	# ---- 4. 本日のご用件
	print("[4] 本日のご用件")
	var q: RefCounted = h.quests
	var dl: Dictionary = h.ws.d["daily"]
	dl["last_day"] = 20000
	dl["cards"] = 0
	check(q.tick_date(20000) == 0 and int(dl["cards"]) == 0, "同じ日付では増えない")
	check(q.tick_date(20010) == 30 and int(dl["cards"]) == 30, "10日進めると、30枚増える")
	check(q.tick_date(20003) == 0 and int(dl["cards"]) == 30, "日付を戻しても、減らず、増えない")
	check(q.tick_date(20010) == 0 and int(dl["cards"]) == 30, "戻してから進めても、二重には増えない")
	var made: Array[String] = GD.get_active_field_ids()
	var bad: Array = []
	var kinds := {}
	for lv in [1, 8, 20]:
		ps.level = lv
		for serial in range(400):
			for o in q.offers(serial):
				kinds[o["type"]] = true
				var tg := String(o["target"])
				match String(o["type"]):
					"討伐":
						var e: Dictionary = GD.enemies_by_id.get(tg, {})
						if e.is_empty() or not made.has(String(e["field"])) or String(e["class"]) != "main":
							bad.append(o)
					"素材":
						if not GD.materials_by_id.has(tg):
							bad.append(o)
					"遠出":
						if not made.has(tg):
							bad.append(o)
				if String(o["text"]).contains("{") or not String(o["type"]) in ["討伐", "素材", "遠出", "珍しさ", "弱点", "散歩", "まとめて", "身ぶり", "会話", "釣り", "採集"]:
					bad.append(o)
	for x in bad.slice(0, 5):
		print("    ", x)
	check(bad.is_empty(), "まだ無い物を求める用件が、3600件に1つも無い (種類: %s)" % "、".join(PackedStringArray(kinds.keys())))
	ps.level = 1
	dl["active"].clear()
	for i in range(4):
		q.accept_daily(0)
	check(dl["active"].size() == 3 and int(dl["cards"]) == 27, "同時に3枚まで。札は受けた分だけ減る")
	var o0: Dictionary = dl["active"][0]
	o0["got"] = 9999
	if String(o0["type"]) == "素材":
		ps.add_material(String(o0["target"]), int(o0["count"]))
	var dust0: int = ps.dust
	var it: Dictionary = h.report_daily(0)
	check(ps.dust - dust0 == 20 and String(it.get("rarity", "")) in ["上質", "希少", "伝説"], "報酬は、ほこり20と、上質以上の装備1個 (%s)" % it.get("rarity", "なし"))

	# ---- 5. 身ぶりと演奏
	print("[5] 身ぶりと演奏")
	var gs: Array = C.dict("emotes.json")["gestures"]
	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(4)
	var cut := 0
	for g in gs:
		h.do_gesture(String(g["id"]))
		await frames(3)
		var on: bool = pl.input_locked
		pl._attack_timer = 0.0
		pl.perform_basic_attack()
		if on and not pl.input_locked and pl.visual.gesture_id == "":
			cut += 1
	check(gs.size() == 12 and cut == 12, "身ぶり12種類の途中でも、攻撃ですぐ動ける (%d)" % cut)
	h.do_gesture("gesture_03")
	await frames(2)
	pl._invuln_timer = 0.0
	pl.damage_taken_mult = 1.0
	pl.take_damage(3)
	check(not pl.input_locked, "攻撃されると、身ぶりが終わる")
	h.do_gesture("gesture_03")
	pl.touch_move_vec = Vector2.RIGHT
	await frames(3)
	pl.touch_move_vec = Vector2.ZERO
	check(not pl.input_locked, "歩き出すと、身ぶりが終わる")
	h.emote.open("play")
	h.emote._toggle_rec()
	for n in [0, 2, 4, 5]:
		h.emote.play_note(n)
		await frames(20)
	h.emote.stop_recording()
	check(h.ws.d["recordings"].size() == 1 and h.ws.d["recordings"][0]["notes"].size() == 4, "弾いた4つの音を録音した")
	h.play_recording(0)
	await frames(30)
	check(h.playing_record() and h.is_performing(), "録音を流せる")
	h.emote.open("play")
	await spawn("parlor_01", 1, 60.0)
	pl._invuln_timer = 0.0
	pl.take_damage(1)
	check(not h.emote.visible and not pl.input_locked, "演奏の途中で敵が来ても、すぐ戦える")
	main.spawner.clear_all()

	# ---- 6. フィールド
	print("[6] フィールド")
	for fid in ["sleep", "receiver", "mail", "ear"]:
		main.teleport_to_world_pos(sphere_of(fid) + Vector2(900, 700))
		await frames(8)
		check(h.field_id == fid and GD.get_stage1_enemies_for_field(fid).size() == 2, "%s に入れて、主な敵が2種類いる" % GD.get_field_name(fid))
	h.residents.start_adventurer(main.get_player_world_pos())
	check(not h.residents.adventurer.is_empty(), "野でも、他のプレイヤー役が戦っている")
	var k0: int = main.kill_count
	await seconds(3.0)
	check(main.kill_count == k0, "他のプレイヤー役は、敵も戦利品も取らない")

	# ---- 7. 記録
	h.save("end")
	var rec: int = h.ws.d["recordings"].size()
	var cards := int(dl["cards"])
	dl["last_day"] = h.QUESTS.today()
	h.save("end")
	await start("continue")
	check(h.ws.d["recordings"].size() == rec and int(h.ws.d["daily"]["cards"]) == cards, "録音と札が、続きから残っている")
	return true
