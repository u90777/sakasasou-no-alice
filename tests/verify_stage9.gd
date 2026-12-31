extends "res://tests/live_base.gd"
## 段階9の完了条件: 余白、正しい台所の結末(合図0、1、12個)、話を聞く道、眠っている階段、会、競争、転職、祭り、実績、
## 段階1の記録から最後まで、図鑑100/60/60、素材99種類の使い道。一部だけ動かす: … -s tests/verify_stage9.gd -- 台所

var F: Node2D


func run() -> Variant:
	var only := OS.get_cmdline_user_args()
	var parts := {"余白": _blank, "台所": _kitchen, "聞く道": _walk, "階段": _stairs, "会": _guild, "競争と転職": _race, "祭りと言葉": _fest, "ヨル": _yoru, "実績": _achieve, "図鑑": _books, "通し": _through, "記録": _old_save, "指": _touch}
	for k in parts.keys():
		if only.is_empty() or only.has(k):
			await start("new")
			F = h.fin
			pl.damage_taken_mult = 0.0
			var ok: Variant = await parts[k].call()
			check(ok == true, "「%s」を最後まで確かめた" % k)
	return true


func go(wp: Vector2, n: int = 4) -> void:
	main.teleport_to_world_pos(wp)
	await frames(n)


## 会話を、画面と同じ順に進める。picks は、選択肢で選ぶ番号(足りなければ最後のもの)。読んだ文を返す
func talk_through(picks: Array = []) -> Array:
	var seen := []
	for i in range(300):
		if not h.dialogue.is_open():
			return seen
		var l: Variant = h.dialogue._lines[h.dialogue._i]
		h.dialogue._step_at = -100000
		if l is Dictionary and l.has("choices"):
			var n: int = l["choices"].size()
			var p: Variant = picks.pop_front() if picks.size() > 0 else n - 1
			var v: int = l["choices"].find(p) if p is String else int(p)
			seen.append("[" + String(l["choices"][v]) + "]")
			h.dialogue._choose(v)
		else:
			seen.append(String(l["text"]) if l is Dictionary else String(l))
			h.dialogue.advance()
		await process_frame
	return seen


func ringing() -> bool:
	return F.kitchen.ringing()   # 画面なしでは音が鳴らないので、鳴らす指示で確かめる


func AudioManager_() -> Node:
	return root.get_node("AudioManager")


# ----------------
func _blank() -> Variant:
	print("[1] 余白")
	var L: RefCounted = main.layout
	check(L.sample_field(Vector2(431000, 0))["primary"] != "blank" and L.sample_field(Vector2(433000, 0))["primary"] == "blank", "40分の所から先が余白")
	check(L.path_at(Vector2(0, 440000)).is_empty(), "余白に道はない")
	var kinds := {}
	var cup := {}
	for x in range(-24, 24):
		var lm: Dictionary = L.get_landmark_in_supercell(int(450000.0 / 1024.0 / float(L.landmark_every_chunks)) + absi(x) % 6, x)
		if not lm.is_empty():
			kinds[lm["kind"]] = true
			if lm["kind"] == "right_cup" and cup.is_empty():
				cup = lm
	check(kinds.size() >= 3 and not cup.is_empty() and kinds.keys().all(func(k: String) -> bool: return k.begins_with("right_")), "普通の物だけが、離れて置いてある %s" % [kinds.keys()])
	await go(Vector2(cup["world_pos"]) + Vector2(0, 60), 8)
	check(h.field_id == "blank" and h.ws.d["marks9"].has("blank"), "余白に入った")
	check(h.objects.items.all(func(o: Dictionary) -> bool: return String(o["kind"]) in ["fish", "right_thing"]), "余白に、扉や採集物はない")
	var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
	check(String(o.get("kind", "")) == "fish" and String(o["tex"]) == "right_cup", "コップで釣れる")
	var got := {}
	for i in range(400):
		var x: Dictionary = h.life.col.pick_fish("blank", h.part_name(), "晴れ", {}, "")
		got[x.get("id", "")] = true
	check(got.size() == 2 and not got.has("fish_blank_03"), "余白の魚は2種類。3つ目は、ほかの59種類の後 %s" % [got.keys()])
	h.interact(o)
	await frames(2)
	check(h.life.fishing.visible, "釣りの画面が開く")
	h.life.fishing.visible = false
	paused = false
	# 敵
	var ids := {}
	for part in [0, 1, 2, 3]:
		h.ws.d["part"] = part
		for i in range(260):
			var e: Dictionary = main.spawner._pick_enemy_for_local_pos(pl.global_position)
			check(bool(e.get("outline", false)), "余白に輪郭以外がいる") if not bool(e.get("outline", false)) else null
			ids[e["id"]] = true
	check(ids.size() == 24, "輪郭は、主な敵24種類の姿 (%d)" % ids.size())
	h.ws.d["part"] = 1
	main.spawner.clear_all()
	var d: Dictionary = GD.enemies_by_id["parlor_01"].duplicate()
	d["outline"] = true
	main.spawner.spawn_specific_group(d, pl.global_position + Vector2(120, 0), 5, 20, "parlor")
	await seconds(1.5)
	var far := 1e9
	var acts := 0
	for e in main.spawner.get_active_enemies():
		far = minf(far, h.to_local(e.global_position).distance_to(cup["world_pos"]))
		acts += 1 if e.outlined else 0
	check(acts == 5 and far > 240.0, "輪郭は、コップの周りに入れない (%d体, いちばん近くて%d)" % [acts, int(far)])
	var n0 := int(ps.get_material_count("mat_special_03"))
	for i in range(40):
		main.spawner.clear_all()
		main.spawner.spawn_specific_group(d, pl.global_position + Vector2(500, 0), 5, 20, "parlor")
		for e in main.spawner.get_active_enemies():
			e.take_damage(99999999, Vector2.ZERO, false, false)
		await frames(2)
	check(int(h.ws.d["kills"].get("special_03", 0)) >= 200 and not h.ws.d["kills"].has("parlor_01"), "倒すと「輪郭」として図鑑に数える (%s)" % h.ws.d["kills"].get("special_03", 0))
	await seconds(1.0)
	for l in main._loot_pool:
		if l.is_active_drop:
			pl.global_position = l.global_position
			await frames(3)
	check(ps.get_material_count("mat_special_03") > n0 + 10, "「これから入る中身」を落とす (%d個)" % ps.get_material_count("mat_special_03"))
	# 取り替え
	ps.materials["mat_special_03"] = 100
	check(F.tradable().size() == 0 and not F.trade("mat_parlor_01"), "会っていない敵の素材は、選べない")
	h.ws.d["kills"]["parlor_01"] = 1
	h.ws.d["kills"]["parlor_08"] = 1
	var big: String = GD.materials_by_enemy["parlor_08"]["id"]
	var small: String = GD.materials_by_enemy["parlor_01"]["id"]
	check(F.trade(small) and ps.get_material_count("mat_special_03") == 90 and F.trade(big) and ps.get_material_count("mat_special_03") == 60, "10個で1個、主の素材は30個で1個")
	h.pages.reception(4)
	await frames(2)
	h.panel.close()
	await go(Vector2(0, -float(main.layout.radius_px) + 500.0), 40)
	check(h.ws.d["marks9"].has("edge"), "世界の端の霧に着いた")
	return true


# ----------------
func see_signs(n: int) -> void:
	h.ws.d["lost_carry"] = []
	h.ws.d["lost_done"] = {}
	for x in C.array("lost_items.json"):
		if bool(x.get("sign", false)) and n > 0:
			h.ws.d["lost_carry"].append(x["id"])
			n -= 1


func _kitchen() -> Variant:
	print("[2] 正しい台所。合図0、1、12個")
	var kp: Vector2 = F.KITCHEN.door_pos()
	check(h.objects.field_at(kp) == "iron" and ringing(), "台所は、アイロンの雪原にある。電話は鳴っている")
	await go(kp + Vector2(0, 70), 8)
	await seconds(0.8)
	var near_db: float = AudioManager_()._phone_player.volume_db
	h._refresh_action(main.get_player_world_pos())
	check(String(h.action.get("kind", "")) == "kitchen_door", "扉がある")
	h.interact(h.action)
	await frames(4)
	check(F.kitchen.active() and AudioManager_()._phone_player.volume_db > near_db, "台所に入ると、音が目の前になる")
	for o in h.life.rooms.spec["items"]:
		if String(o["kind"]) == "kt_look":
			h.interact(o)
			var said: Array = await talk_through()
			check(said.size() > 0, "台所の物の文がない " + String(o["id"])) if said.is_empty() else null
	var phone: Dictionary = h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return String(o["kind"]) == "kt_phone")[0]
	# 後にする
	h.interact(phone)
	var a: Array = await talk_through([1])
	check(a.has("[後にする]") and a.any(func(s: String) -> bool: return s.contains("わかりました")) and int(h.ws.d["laters"]) == 1 and ringing() and not bool(h.ws.d["answered"]), "「後にする」と、電話はそのまま")
	# 0、1、12個で出る
	var lines: Dictionary = C.dict("story.json")["answer_lines"]
	for n in [0, 1, 12]:
		see_signs(n)
		h.ws.d["said"] = {}
		h.interact(phone)
		var picks := [0]
		for i in range(n):
			picks.append(0)
		var t: Array = await talk_through(picks)
		var said := t.filter(func(s: String) -> bool: return lines.values().has(s)).size()
		check(said == n and h.ws.d["said"].size() == n and t.has("…もしもし。") == (n == 0) and t.has("「うん」"), "合図%d個: 言える文が%d個で、「うん」で終わる" % [n, said])
		check(bool(h.ws.d["answered"]) and not ringing() and bool(h.ws.d["leaf"]), "電話の音が止まり、葉が一枚出る")
		check(h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return String(o["key"]) == "kt_leaf").size() == 1, "葉は一枚だけ")
		# もう一度鳴らす
		h.interact(phone)
		await talk_through([1])
		check(bool(h.ws.d["answered"]) and not ringing(), "このままにする、も選べる")
		h.interact(phone)
		await talk_through([0])
		check(ringing() and not bool(h.ws.d["answered"]), "もう一度鳴らして、選び直せる")
	# 言わずに待つ、ほかのこと
	see_signs(12)
	h.ws.d["said"] = {}
	h.interact(phone)
	var w: Array = await talk_through([0, 4, 4, 5])
	check(h.ws.d["said"].is_empty() and w.has("「うん」") and w.count("[ほかのこと]") == 2, "何も言わずに待っても、同じように終わる")
	var all := " ".join(PackedStringArray(w))
	check(not all.contains("ごめん") and not all.contains("罪"), "責める文がない")
	# 続き。遊びは全部できる
	h.life.rooms.leave()
	await frames(4)
	check(h.pages.main_hint().contains("受付係"), "電話の後の案内が出る")
	await go(Vector2(0, 60), 6)
	h.ws.d["heard"] = {}
	h._station("reception")
	var af: Array = await talk_through()
	check(not af.is_empty() and String(af[0]).contains("お帰りなさいませ") and h.ws.d["story"].has("after"), "受付係の、後の言葉")
	check(h.pages.main_hint().contains("初心者"), "次は、初心者")
	h.pages.records(0)
	await frames(2)
	h.panel.close()
	h.save("t")
	await start("continue")
	F = h.fin
	check(bool(h.ws.d["answered"]) and not ringing(), "続きからでも、電話は止まっている")
	h.life.rooms.leave()
	h.warp(Vector2(0, 900))
	await frames(4)
	var es: Array = await spawn("parlor_01", 5)
	check(es.size() == 5, "結末の後も、狩りができる")
	return true


# ----------------
func _walk() -> Variant:
	print("[3] 少し、聞いてもらえますか")
	h.ws.d["answered"] = true
	h.talk("beginner")
	await talk_through()
	check(int(h.ws.d["walks"]) == 0, "まず、初めの挨拶")
	h.talk("beginner")
	var t: Array = await talk_through([0])
	check(t.has("[うん]") and not F.circle.walk.is_empty() and h.residents.in_party("beginner"), "引き受けると、並んで歩き始める")
	var start_d: float = main.get_player_world_pos().length()
	check(start_d / 180.0 > 30.0 and start_d / 180.0 < 90.0, "歩く長さ %d秒" % int(start_d / 180.0))
	check(main.spawner.paused, "戦いはない")
	# 途中で離れても待つ
	var said := {}
	var worst := 0.0
	for i in range(60 * 90):
		var wp: Vector2 = main.get_player_world_pos()
		pl.global_position += -wp.normalized() * 180.0 / 60.0
		await process_frame
		if F.circle.walk.is_empty():
			break
		said[F.circle.walk["say"]] = true
		worst = maxf(worst, Vector2(F.circle.walk["pos"]).distance_to(wp))
	check(worst < 260.0, "となりを歩く(離れて%d)" % int(worst))
	check(h.dialogue.is_open(), "街に着くと、最後の言葉")
	var e: Array = await talk_through([0])
	for s in e:
		said[s] = true
	var ls: Array = C.dict("story.json")["listen_quest"]["lines"]
	check(ls.all(func(l: String) -> bool: return said.has(l)), "6つの言葉を、全部聞いた")
	check(e.has("[うん]") and int(h.ws.d["walks"]) == 1 and h.ws.d["story"].has("listen") and not main.spawner.paused, "終わった。戦利品はない")
	check(F.talk_options("beginner") == ["少し、歩く"], "あとからも、一緒に歩ける")
	F.circle.begin_walk()
	await frames(10)
	h.warp(Vector2(0, 60))
	await frames(4)
	check(F.circle.walk.is_empty() and not h.residents.in_party("beginner") and not main.spawner.paused, "途中でワープしても、何も減らない")
	return true


# ----------------
func _stairs() -> Variant:
	print("[4] 眠っている階段")
	var st: Node2D = F.stairs
	await go(st.pos() + Vector2(0, 60), 8)
	check(h.objects.field_at(st.pos()) == "sleep", "寝息の丘にある")
	h._refresh_action(main.get_player_world_pos())
	h.interact(h.action)
	await talk_through([0])
	check(st.mode == "climb" and st.crew.size() == 10, "10人の仲間がいる (%d)" % st.crew.size())
	# そっと上る: いびきの間だけ、鳴る段をよけて歩く
	var sec := 0.0
	for i in range(60 * 240):
		if st.mode != "climb":
			break
		sec += DT
		var wp: Vector2 = main.get_player_world_pos()
		var row := int(floorf((wp.y + 34.0 - st._top()) / 110.0))
		var tx: float = h.LIFE.ROOMS.POS.x + (-150.0 * float(st.creaks[row]) if st.creaks.has(row) else 0.0)
		if st.creaks.has(row) and absf(wp.x - tx) > 60.0:
			pl.velocity = Vector2(signf(tx - wp.x), 0) * 100.0
		elif st.snoring() and st.breath_left() > 0.3:
			pl.velocity = Vector2(0, 178.0)
		else:
			pl.velocity = Vector2.ZERO
		pl.global_position += pl.velocity * DT
		st.tick(0.0)
		await process_frame
	check(int(h.ws.d["stairs"]["quiet"]) == 1, "いびきに合わせれば、起こさずに上り切れる (%d秒, 寝返り%d回)" % [int(sec), st.turns])
	await talk_through()
	check(not h.life.rooms.active() and h.objects.field_at(main.get_player_world_pos()) == "sleep", "元の丘に戻る")
	# 起こす
	st.begin()
	await frames(4)
	for i in range(3):
		st.noise = 100.0
		await frames(3)
	check(st.mode == "fight" and st.body != null and main.get_active_enemies().has(st.body), "3度目の寝返りで起きる")
	for i in range(5):
		var it: Dictionary = gear("上質", 15)
	ps.level = 15
	pl.reload_stats(true)
	st.hp = st.max_hp
	var t := 0.0
	while st.mode == "fight" and t < 240.0:
		st.hurt(int(pl.attack_power), false, false)
		await seconds(maxf(0.4, float(pl.attack_interval)))
		t += maxf(0.4, float(pl.attack_interval))
	check(int(h.ws.d["stairs"]["fought"]) == 1, "寝かしつけられる(ふつうの攻撃だけで %d秒)" % int(t))
	check(t > 25.0 and t < 150.0, "長すぎず、短すぎない")
	await talk_through()
	# 途中でやめる、倒れる
	st.begin()
	await frames(4)
	st.leave()
	await frames(4)
	check(not st.active() and not h.life.rooms.active() and not main.spawner.paused, "途中で降りられる")
	st.begin()
	await frames(4)
	for i in range(3):
		st.noise = 100.0
		await frames(3)
	pl.damage_taken_mult = 1.0
	var dust: int = ps.dust
	pl.take_damage(999999)
	await seconds(4.0)
	check(not st.active() and not pl.is_dead and ps.dust == dust and not h.life.rooms.active(), "倒れても、何も減らない")
	return true


# ----------------
func _guild() -> Variant:
	print("[5] 会")
	var c: RefCounted = F.circle
	check(not c.founded() and c.crests().size() == 4, "最初は、旗が立っていない")
	c.found("  うさぎの会のとても長い名前  ", "crest_b", 2)
	check(String(c.guild()["name"]).length() == 10, "名前は10文字まで")
	var ros: Array = c.roster()
	check(ros.size() >= 16, "入ってくれる人 %d人" % ros.size())
	h.ws.d["bonds"]["nemu"] = 60
	h.ws.d["bonds"]["kado"] = 60
	h.ws.d["bonds"]["yoru"] = 60
	for s in h.book.stories():
		h.ws.d["side"][String(s["id"])] = {"ep": s["episodes"].size(), "on": false, "n": 0}
	h.ws.d["walks"] = 1
	check(c.members().size() == ros.size(), "全員が入る道がある (%d/%d)" % [c.members().size(), ros.size()])
	var a0: float = pl.attack_power
	c.refresh_perks()
	check(pl.attack_power > a0 * 1.03, "人数の効果が付く")
	c.guild()["kills"] = 0
	for i in range(2000):
		c.on_kill()
	check(c.guild()["gifts"].size() == 8, "差し入れは8個まで")
	check(c.take_gifts().size() == 8 and c.guild()["gifts"].is_empty(), "差し入れを受け取る")
	h.warp(Vector2(0, 1500))
	await frames(4)
	check(c.call_help() and c.helpers.size() == 3 and not c.can_help(), "援軍は、時間帯に1回")
	await spawn("parlor_01", 5)
	var k0: int = main.kill_count
	await seconds(12.0)
	check(main.kill_count > k0, "援軍が、敵を倒す (%d体)" % (main.kill_count - k0))
	await seconds(30.0)
	check(c.helpers.is_empty(), "40秒で帰る")
	for t in range(4):
		F.pages.guild(t)
		await frames(2)
		h.panel.close()
	await go(Vector2(0, 60))
	await frames(5)
	return true


# ----------------
func _race() -> Variant:
	print("[6] 競争と、敵の転職")
	var c: RefCounted = F.circle
	h.talk("thirteen")
	await talk_through()
	h.talk("thirteen")
	await talk_through(["競争する"])
	check(h.panel.visible, "十三番に話すと、競える")
	h.panel.close()
	for mode in ["run", "hunt"]:
		for win in [true, false]:
			var n0 := int(h.ws.d["race"]["won"])
			var l0 := int(h.ws.d["race"]["lost"])
			var dust0: int = ps.dust
			c.start_race(mode)
			await seconds(3.2)
			check(not pl.input_locked, "始めの合図の後、動ける") if pl.input_locked else null
			for i in range(60 * 70):
				if c.race.is_empty():
					break
				if mode == "run" and win:
					pl.global_position.y += float(pl.move_speed) / 60.0
				elif mode == "hunt" and win and i % 60 == 0:
					c.on_race_kill()
				await process_frame
			await talk_through()
			check(int(h.ws.d["race"]["won"]) - n0 == (1 if win else 0) and int(h.ws.d["race"]["lost"]) - l0 == (0 if win else 1) and ps.dust >= dust0, "%sの競争で%s" % ["かけっこ" if mode == "run" else "片付け", "勝てる" if win else "負けても減らない"])
			check(not main.spawner.paused and not pl.input_locked, "競争の後、元に戻る") if main.spawner.paused or pl.input_locked else null
	# 転職
	h.warp(Vector2(0, 1500))
	await frames(4)
	var hired := 0
	for id in ["parlor_01", "seabed_02", "parlor_03", "iron_02"]:
		main.spawner.clear_all()
		var es: Array = await spawn(id, 1)
		var k0 := int(h.ws.d["kills"].get(id, 0))
		c.offer(es[0])
		await frames(3)
		check(int(h.ws.d["kills"].get(id, 0)) == k0 + 1 and main.spawner.get_active_enemies().is_empty(), "転職も、倒したのと同じに数える") if int(h.ws.d["kills"].get(id, 0)) != k0 + 1 else null
		var o: Dictionary = h.objects.temporary.filter(func(x: Dictionary) -> bool: return String(x["kind"]) == "resume")[0]
		h.interact(o)
		await talk_through([0])
		hired += 1
	check(h.ws.d["hired"].size() == hired, "採用した敵 %d人" % hired)
	await go(Vector2(860, 200), 8)
	check(F.nearest(Vector2(924, 150)).get("kind", "") == "worker", "街で働いていて、声をかけられる")
	h.interact(F.nearest(Vector2(924, 150)))
	var co := int(h.ws.d["coins"])
	for i in range(100):
		c.on_kill()
	check(int(h.ws.d["coins"]) == co + hired, "働き手から、金貨が届く")
	var got := 0
	h.warp(Vector2(0, 1500))
	for i in range(300):
		main.spawner.clear_all()
		h.objects.temporary.clear()
		for e in await spawn("parlor_02", 5):
			e.current_hp = 1
		c._look_for_resume()
		got += h.objects.temporary.size()
		if got > 0:
			break
	check(got > 0, "弱った敵が、ときどき図鑑の記録を出す")
	return true


# ----------------
func _fest() -> Variant:
	print("[7] 理由のない祭りと、売った言葉")
	var c: RefCounted = F.circle
	check(not c.fest_on() and F.nearest(Vector2(740, 470)).is_empty(), "ふだんは、屋台がない")
	for i in range(6):
		c.set_fest(true, i)
		await frames(3)
	check(int(h.ws.d["fest"]["n"]) == 1, "いつでも始められる")
	await go(Vector2(-740, 480), 4)
	for id in ["eat", "lamp", "dance"]:
		c.stall(id)
		await frames(3)
	h.cancel_gesture()
	F.pages.fest()
	await frames(2)
	h.panel.close()
	c.set_fest(false)
	check(not c.fest_on(), "いつでも片付けられる")
	h.ws.d["coins"] = 100000
	for w in ["word_05", "word_06", "word_07", "word_09", "word_11", "word_12"]:
		h.deep.words.sell(w)
	h.deep.apply_words()
	check(h.PEOPLE.nameless and h.deep.CHUNK.no_slant and h.deep.CHUNK.no_slope, "名前、斜め、階段が消える")
	check(h.deep.words.text("月曜日") == "日曜日", "月曜日が、日曜日になる")
	await frames(2)
	var d0: int = ps.dust
	for i in range(7):
		ps.dust += 3
		await frames(1)
	check(ps.dust == d0 + 20 and int(h.ws.d["dust_hold"]) == 1, "銀貨は10ずつ届き、端数は取ってある (%d, %d)" % [ps.dust - d0, h.ws.d["dust_hold"]])
	h.deep.words.buy_back("word_11")
	await frames(2)
	check(ps.dust == d0 + 21, "買い戻すと、端数も届く")
	await go(Vector2(0, 32400) + Vector2(0, 90), 6)
	check(C.tex("house_sleep_wall") != null, "窓のない家の絵がある")
	h.deep.words.buy_back("word_05")
	h.deep.apply_words()
	check(not h.PEOPLE.nameless, "買い戻すと、名前が戻る")
	return true


func _yoru() -> Variant:
	print("[8] ヨル")
	h.ws.d["met"]["yoru"] = true
	h.talk("yoru")
	var t: Array = await talk_through(["誘う"])
	check(h.ws.d["party"].has("yoru") and t.has("[誘う]"), "ヨルを誘える")
	h.set_party("nemu", true)
	h.set_party("kado", true)
	h.warp(Vector2(0, 1500))
	await frames(6)
	await spawn("parlor_01", 5, 260.0)
	var c: Node2D = h.companions.filter(func(x: Node2D) -> bool: return x.who == "yoru")[0]
	await seconds(8.0)
	check(c.hits_done > 0 and c.pins_done > 0, "弓で戦い、遠い敵を縫い止める (%d, %d)" % [c.hits_done, c.pins_done])
	await seconds(10.0)   # 敵の体力が増えたので、倒すまで長めに待つ
	check(int(h.ws.d["bonds"]["yoru"]) > 0, "絆が上がる")
	h.set_party("yoru", false)
	check(h.companions.size() == 2, "別れられる")
	h.pages.party()
	await frames(2)
	h.panel.close()
	return true


# ----------------
func _achieve() -> Variant:
	print("[9] 実績24個")
	var A: RefCounted = F.achieve
	var mine: Array = A.list().filter(func(x: Dictionary) -> bool: return int(x["stage"]) <= 9)   # 段階10と11の分は、それぞれのテストで見る
	check(mine.size() == 24, "24個ある")
	check(A.due().is_empty(), "最初は、1つも付いていない")
	var w: Dictionary = h.ws.d
	main.kill_count = 10000
	w["walked"] = 480.0 * 10800.0
	w["marks9"] = {"edge": true, "blank": true, "clean_judge": true, "answered": true, "depth": 50}
	w["judge_wins"] = 10
	for e in GD.enemies:
		w["kills"][e["id"]] = 1
	for x in h.life.COL.all("fish"):
		w["fish"][x["id"]] = {"n": 1, "max": 1.0}
	for x in h.life.COL.all("gather"):
		w["gather"][x["id"]] = {"n": 1, "have": 1, "at": "parlor"}
	for x in C.array("lost_items.json"):
		w["lost_done"][x["id"]] = true
	for x in C.array("notices.json"):
		w["notices"][x["id"]] = true
	for x in C.array("keys.json"):
		w["keys_opened"][x["id"]] = true
	for i in range(60):
		h.life.col.new_head()
	w["stairs"]["quiet"] = 1
	w["laters"] = 1
	w["walks"] = 1
	ps.respecs = 10
	for i in range(20):
		w["past_selves"].append({"id": "past_01", "look": {}, "level": 1})
	var miss := []
	A.due()
	for x in mine:
		if not w["ach"].has(x["id"]):
			miss.append([x["name"], A.progress(x["id"])])
	check(miss.is_empty(), "24個とも、条件を満たすと付く %s" % [miss])
	check(F.circle.crests().size() == 28 and F.circle.crests().all(func(c: String) -> bool: return C.tex(c) != null), "会の印28種類の絵がある")
	h.save("t")
	await start("continue")
	check(mine.all(func(x: Dictionary) -> bool: return h.ws.d["ach"].has(x["id"])) and int(h.main.player_state.respecs) == 10, "続きからでも残る")
	return true


func _books() -> Variant:
	print("[10] 図鑑と、素材の使い道")
	check(h.life.COL.enemies().size() == 100 and h.life.COL.all("fish").size() == 60 and h.life.COL.all("gather").size() == 60, "敵100、魚60、採集物60")
	var no_tex := []
	for e in h.life.COL.enemies():
		if C.tex(h.LIFE.PAGES.enemy_tex(String(e["id"]))) == null or h.LIFE.PAGES.enemy_tex(String(e["id"])) == "lost_item":
			no_tex.append(e["id"])
	check(no_tex.is_empty(), "敵100種類とも絵がある %s" % [no_tex])
	# 出会えない敵がいない: それぞれの出る道
	var how := {}
	for e in GD.enemies:
		how[String(e["class"])] = int(how.get(String(e["class"]), 0)) + 1
	check(how.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == 100, "敵の内わけ %s" % [how])
	see_signs(12)
	await seconds(1.0)
	check(h.ws.d["kills"].has("special_04"), "合図12個で「見なかったもの」が載る")
	for t in range(3):
		h.life.pages.book(t)
		await frames(1)
		if t == 0:
			for id in ["special_03", "special_04"]:
				h.life.pages._pick = id
				h.panel.refresh()
				await frames(1)
		h.panel.close()
	# 素材99種類: 使い道の仕組みが、全部できている
	var sys := {}
	var none := []
	for m in GD.materials:
		if m["uses"].is_empty():
			none.append(m["id"])
		for u in m["uses"]:
			sys[u["system"]] = int(sys.get(u["system"], 0)) + 1
	check(GD.materials.size() == 99 and none.is_empty(), "素材99種類とも、使い道がある")
	print("    使い道の仕組み: ", sys)
	return true


# ----------------
## 段階1だけを遊んだ記録(レベル3)から、結末と、その後まで
func _through() -> Variant:
	print("[11] 段階1の記録から、最後まで")
	await close_main()
	SAVE.write({"player": {"level": 3, "exp": 5, "dust": 7, "inventory": [], "equipment": {}, "materials": {}}, "world": {}})
	await start("continue")
	F = h.fin
	pl.damage_taken_mult = 0.0
	check(int(ps.level) == 3 and int(ps.dust) == 7, "段階1の記録を読める")
	h.ws.d["main"]["ch"] = 99     # 本編の12話は verify_story.gd で確かめる
	var hints := []
	hints.append(h.pages.main_hint())
	for i in range(9):
		h.ws.d["part_count"] = int(h.ws.d["part_count"]) + 1
		for p in h.residents.people:
			h.talk(String(p["id"]))
			await talk_through()
	check(h.ws.d["heard"].size() == 8, "街の8人の話を聞いた")
	await go(Vector2(0, 60))
	h._station("reception")
	await talk_through()
	check(h.ws.d["story"].has("chapter2"), "第2章")
	hints.append(h.pages.main_hint())
	h.enter_court()
	await talk_through()
	await frames(5)
	h.court.hp = 1
	h.court.hurt(10, false, false)
	await seconds(0.2)
	await talk_through()
	check(h.ws.d["story"].has("chapter3"), "第3章")
	await start_after_court()
	see_signs(12)
	h._station("reception")
	await talk_through()
	check(h.ws.d["story"].has("chapter4"), "第4章")
	h.talk("nemu")
	var l: Array = await talk_through()
	check(l.any(func(s: String) -> bool: return s.contains("湯のみ")), "第4章の後の、住人の言葉")
	hints.append(h.pages.main_hint())
	# 遠くの街の判
	for tw in h.TOWN.list():
		await go(h.TOWN.center(tw) + Vector2(0, 30))
		h.talk_keeper()
		await talk_through()
		h.panel.close()
		await go(Vector2(0, 60))
		for i in range(4):
			if not h.book.stamp_scene().is_empty():
				h._station("reception")
				await talk_through()
				h.panel.close()
	hints.append(h.pages.main_hint())
	check(hints[-1].contains("アイロン"), "判を集めた後は、台所へ案内される")
	h.warp(F.KITCHEN.door_pos() + Vector2(0, 70))
	await frames(8)
	F.kitchen.enter()
	await frames(4)
	F.kitchen.phone()
	await talk_through([0, 0, 0, 0])
	check(bool(h.ws.d["answered"]), "第5章。電話に出た")
	h.life.rooms.leave()
	await go(Vector2(0, 60))
	h._station("reception")
	await talk_through()
	h.talk("beginner")
	await talk_through([0])
	await go_home()
	check(h.ws.d["story"].has("listen"), "初心者の話を聞いた")
	hints.append(h.pages.main_hint())
	check(hints[-1] == "", "本編は、終わり")
	for s in hints:
		print("    案内: ", s)
	var before := int(main.kill_count)
	h.warp(Vector2(0, 1500))
	for e in await spawn("parlor_01", 5):
		e.take_damage(99999999, Vector2.ZERO, false, false)
	await frames(3)
	check(main.kill_count == before + 5, "終わった後も、遊べる")
	return true


func start_after_court() -> void:
	if h.court.running:
		h.court.stop(false)
	await go(Vector2(0, 60), 6)


func go_home() -> void:
	for i in range(60 * 90):
		if F.circle.walk.is_empty():
			break
		pl.global_position += -main.get_player_world_pos().normalized() * 3.0
		await process_frame
	await talk_through()


func _old_save() -> Variant:
	print("[12] 段階8の記録")
	var old: Dictionary = h.ws.d.duplicate(true)
	old["bonds"].erase("yoru")
	for k in ["answered", "leaf", "laters", "said", "heard4", "heard9", "marks9", "walked", "ach", "walks", "guild", "hired", "hired_kills", "fest", "race", "stairs", "dust_hold", "trades"]:
		old.erase(k)
	old["pos"] = [0, 60]
	SAVE.write({"player": ps.to_dict(), "world": old})
	await start("continue")
	F = h.fin
	check(int(h.ws.d["bonds"]["yoru"]) == 0 and h.ws.d["guild"].has("help_part") and h.ws.d["race"].has("run"), "足りない記録は、初めの値になる")
	await seconds(1.0)
	h.set_party("yoru", true)
	await frames(5)
	h.set_party("yoru", false)
	return true


## 指で、選択肢の多い会話を選べる
func _touch() -> Variant:
	print("[13] 指の操作")
	see_signs(12)
	await go(F.KITCHEN.door_pos() + Vector2(0, 70), 8)
	F.kitchen.enter()
	await frames(4)
	F.kitchen.answer()
	for i in range(3):
		h.dialogue._step_at = -100000
		h.dialogue.advance()
		await frames(3)
	var vp: Rect2 = root.get_visible_rect()
	var bs: Array = h.dialogue._choices.get_children()
	check(bs.size() == 6 and bs.all(func(b: Button) -> bool: return vp.encloses(b.get_global_rect())), "選択肢6つが、画面に収まる")
	var i2 := 1
	h.dialogue._step_at = -100000
	var ev := InputEventScreenTouch.new()
	ev.pressed = true
	ev.position = root.get_final_transform() * bs[i2].get_global_rect().get_center()
	Input.parse_input_event(ev)
	await frames(3)
	check(h.ws.d["said"].size() == 1, "指で選べる")
	h.dialogue.close()
	return true
