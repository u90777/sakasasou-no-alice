extends "res://tests/live_base.gd"
## 段階4の完了条件: 街、保存、依頼、移動、見た目、倉庫、難しさ、新しい2つのフィールド


func run() -> Variant:
	await start("new")
	# ---- 1. 保存と続きから
	print("[1] 強制終了しても続きから遊べる")
	main.teleport_to_world_pos(Vector2(5200, 3100))
	await frames(5)
	ps.dust = 77
	ps.add_exp(3000)
	var lv: int = ps.level
	for i in range(6):
		ps.add_gear(gear("希少"))
	h.ws.d["name"] = "ためし"
	h.ws.bump("kills", "parlor_01", 12)
	check(h.save("test"), "記録を書けた")
	var before := same_form(ps.to_dict()["inventory"])
	await start("continue")          # 終了の処理を通さずに開き直す
	check(ps.level == lv and ps.dust == 77, "強さとほこりが続きから (Lv.%d, ほこり%d)" % [ps.level, ps.dust])
	check(same_form(ps.to_dict()["inventory"]) == before, "持ち物6個の中身が、1字も変わらない")
	check(main.get_player_world_pos().distance_to(Vector2(5200, 3100)) < 60.0, "場所が続きから")
	check(h.ws.d["name"] == "ためし" and int(h.ws.d["kills"]["parlor_01"]) == 12, "名前と討伐の記録が続きから")

	# ---- 2. 壊れた記録
	print("[2] 記録を壊すと、1つ前の控えから始まる")
	ps.dust = 100
	h.save("a")
	ps.dust = 200
	h.save("b")
	var f := FileAccess.open(SAVE.main_path(), FileAccess.WRITE)
	f.store_string("こわれた記録{{{")
	f.close()
	await start("continue")
	check(ps.dust == 100, "1つ前の控えから始まる (ほこり%d)" % ps.dust)
	check(h.load_message != "", "画面で知らせる: 「%s」" % h.load_message)
	h.save("c")
	check(not SAVE.decode(FileAccess.get_file_as_string(SAVE.bak_path())).is_empty(), "壊れた記録で、控えを上書きしない")
	# 中身が1文字だけ変わった場合
	var t := FileAccess.get_file_as_string(SAVE.main_path())
	check(SAVE.decode(t.replace("dust", "dusk")).is_empty(), "1文字だけの変化も見つける")
	# 書いている途中で止まった場合(別名のファイルだけが半分)
	f = FileAccess.open(SAVE.tmp_path(), FileAccess.WRITE)
	f.store_string(t.substr(0, t.length() / 2))
	f.close()
	check(String(SAVE.read()["source"]) == "main", "書いている途中で止まっても、元の記録が残る")
	DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE.main_path()), ProjectSettings.globalize_path(SAVE.bak_path()))
	check(String(SAVE.read()["source"]) == "backup", "置き換える途中で止まっても、控えから読める")
	h.save("d")

	# ---- 3. 古い記録
	print("[3] 前の段階の記録")
	var old: Dictionary = ps.to_dict()
	for k in ["storage", "storage_slots"]:
		old.erase(k)
	check(SAVE.import_text(JSON.stringify(old)), "段階2〜3の、主人公だけの記録を読み込める")
	await start("continue")
	check(ps.level == lv and ps.inventory.size() == 6, "強さと装備が残っている")
	check(ps.storage.is_empty() and int(h.ws.d["tickets"]) >= 1, "無かった項目は、最初の値で補う")
	var ex: String = SAVE.export_text()
	check(not SAVE.import_text("ちがうファイル") and SAVE.export_text() == ex, "ちがうファイルを読み込んでも、今の記録は変わらない")

	# ---- 4. 依頼10件
	print("[4] 依頼10件")
	# 受付の街の依頼。遠くの街の依頼は verify_towns.gd で確かめる
	var qs: Array = C.array("quests.json").filter(func(q: Dictionary) -> bool: return not q.has("town"))
	var done := 0
	for q in qs:
		if not h.quests.accept(String(q["id"])):
			continue
		if String(q["type"]) == "素材":
			ps.add_material(String(C.material_by_name(String(q["target"]))["id"]), int(q["count"]))
		else:
			var eid := ""
			for e in GD.enemies_by_id.values():
				if String(e["name"]) == String(q["target"]):
					eid = String(e["id"])
			for i in range(int(q["count"])):
				h.quests.on_event("kill", eid)
		var d0: int = ps.dust
		h.report_quest(String(q["id"]))
		if ps.dust - d0 == int(q["reward_dust"]):
			done += 1
	check(qs.size() == 10 and done == 10, "10件を受けて、進めて、報告し、決まった報酬が出た (%d/10)" % done)
	for i in range(4):
		h.quests.accept(String(qs[i]["id"]))
	check(h.quests.active_count() == 3, "同時に受けられるのは3件まで")
	check(h.quests.accept(String(qs[0]["id"])) == false, "同じ依頼は重ねて受けられない")
	for q in qs:
		h.quests.abandon(String(q["id"]))
	# 本物の敵を倒しても進む
	h.quests.accept("quest_01")
	main.teleport_to_world_pos(Vector2(4000, 3000))
	await frames(3)
	var es: Array = await spawn("parlor_01", 3)
	for e in es:
		e.take_damage(99999, Vector2.ZERO, false, false)
	await frames(5)
	check(int(h.ws.d["quests"]["quest_01"]) == 3, "本当に倒した3体が、依頼に数えられる")

	# ---- 5. 寝台で5分
	print("[5] 寝台で5分")
	main.teleport_to_world_pos(Vector2(2000, 9000))
	h.toggle_bed()
	check(h.mounted and is_equal_approx(pl.ext_speed_mult(), 2.5), "寝台は、歩く速さの2.5倍")
	var from: Vector2 = main.get_player_world_pos()
	var worst := 0
	var prev := Time.get_ticks_usec()
	var stuck := 0
	for i in range(5 * 60 * 60):
		pl.touch_move_vec = Vector2(0.12, 1).normalized()
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - prev)
		prev = now
		if i % 600 == 599:
			var q: Vector2 = main.get_player_world_pos()
			if q.distance_to(from) < 200.0:
				stuck += 1
				main.teleport_to_world_pos(q + Vector2(260, 260))
				if not h.mounted:
					h.toggle_bed()
			from = q
	var far: Vector2 = main.get_player_world_pos()
	pl.touch_move_vec = Vector2.ZERO
	check(far.length() > 60000.0, "5分走り続けられた (出発点から %d万画素、1コマの最長 %.1fミリ秒、引っかかり %d回)" % [int(far.length() / 10000.0), worst / 1000.0, stuck])
	check(pl.global_position.length() < 20000.0, "遠くでも、位置の計算が粗くならない (手元の座標 %d)" % int(pl.global_position.length()))
	pl.perform_basic_attack()
	check(not h.mounted, "攻撃すると、寝台から起きる")

	# ---- 6. 見た目
	print("[6] 見た目")
	var LOOK: GDScript = load("res://scripts/player/hero_look.gd")
	var shape0 := _hit_sig()
	var same := true
	var combos := 0
	for key in LOOK.choices().keys():
		for v in LOOK.choices()[key]:
			var look: Dictionary = LOOK.default_look()
			look[key] = v
			h.set_look(look, "ためし")
			await process_frame
			combos += 1
			same = same and _hit_sig() == shape0
	check(same and combos > 25, "見た目%d通りで、当たる範囲、速さ、強さが同じ" % combos)

	# ---- 7. 倉庫
	print("[7] 引き出しの間借り")
	while ps.inventory.size() < 20:
		ps.add_gear(gear("上質"))
	var all0 := _all_gear()
	for i in range(9):
		check(ps.deposit_gear(int(ps.inventory[0]["uid"])), "預ける %d" % (i + 1)) if i == 0 else ps.deposit_gear(int(ps.inventory[0]["uid"]))
	h.save("storage")
	ps.deposit_gear(int(ps.inventory[0]["uid"]))      # 保存の前に落ちたことにする
	await start("continue")
	check(ps.storage.size() == 9 and _all_gear() == all0, "途中で落ちても、増えも消えもせず、性能も同じ (倉庫%d + 持ち物%d)" % [ps.storage.size(), ps.inventory.size()])
	while ps.storage.size() > 0:
		ps.withdraw_gear(int(ps.storage[0]["uid"]))
	check(_all_gear() == all0, "全部引き出しても、同じ数と性能")

	# ---- 8. 難しさ
	print("[8] 難しさと戦利品")
	var res: Array = []
	var ROLL: GDScript = load("res://scripts/systems/loot_roller.gd")
	for d in range(3):
		SETTINGS.store("difficulty", d)
		h.apply_settings()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		seed(5)
		var out := ""
		# 伝説が出やすくなる回数の数えも、同じ所から始める
		var st: RefCounted = load("res://scripts/systems/player_state.gd").new()
		st.from_dict(ps.to_dict())
		for i in range(400):
			var it: Dictionary = ROLL.roll_gear_drop(5, "parlor", st, GD, rng)
			it.erase("uid")
			out += JSON.stringify(it)
		res.append([out.sha256_text(), main.get_enemy_hp_mult(), pl.damage_taken_mult])
	check(res[0][0] == res[1][0] and res[1][0] == res[2][0], "同じくじを400回引くと、3段階とも戦利品が同じ")
	check(res[0][1] < res[1][1] and res[1][1] < res[2][1], "敵の体力は変わる (%s / %s / %s)" % [res[0][1], res[1][1], res[2][1]])
	var src := FileAccess.get_file_as_string("res://scripts/systems/loot_roller.gd")
	check(not src.contains("difficulty"), "戦利品の計算は、難しさを見ていない")
	SETTINGS.store("difficulty", 1)

	# ---- 9. 街
	print("[9] 街")
	h.events.enabled = false
	main.teleport_to_world_pos(Vector2(0, 200))
	await frames(4)
	main.spawner.natural = true
	pl.current_hp = 10
	await seconds(8.0)
	var inside := 0
	for e in main.spawner.get_active_enemies():
		if h.TOWN.contains(h.to_local(e.global_position)):
			inside += 1
	check(inside == 0 and h.in_town, "街の中には、敵が出ない")
	check(pl.current_hp == pl.max_hp, "街では、体力が戻る")
	var hp: int = pl.current_hp
	var missing: Array = []
	for st in h.town.STATIONS:
		var p: Vector2 = Vector2(st["pos"][0], st["pos"][1])
		if h.town.nearest(p + Vector2(0, 40)).is_empty():
			missing.append(st)
	check(missing.is_empty() and hp > 0, "街の窓口 %d か所に、全部触れられる" % h.town.STATIONS.size())

	# ---- 10. 新しいフィールド
	print("[10] 天井の草原と、読みかけの谷")
	main.spawner.natural = false
	for fid in ["ceiling", "valley"]:
		main.teleport_to_world_pos(sphere_of(fid) + Vector2(900, 700))
		await frames(8)
		check(h.field_id == fid and GD.get_stage1_enemies_for_field(fid).size() == 2, "%s に入れて、主な敵が2種類いる" % GD.get_field_name(fid))
	check(main.chunk_manager != null and h.events.casts_done.is_empty(), "確認の間、出来事は起きていない")
	return true


func _hit_sig() -> String:
	var cs: CollisionShape2D = null
	for c in pl.get_children():
		if c is CollisionShape2D:
			cs = c
	return "%s %s %s %s %s" % [cs.shape.get_rect(), cs.position, cs.scale, pl.move_speed, pl.attack_power]


func _all_gear() -> String:
	var a: Array = []
	for it in ps.inventory + ps.storage:
		var c: Dictionary = it.duplicate(true)
		c.erase("storage_location")
		a.append(same_form(c))
	a.sort()
	return "\n".join(PackedStringArray(a)).sha256_text() + str(a.size())
