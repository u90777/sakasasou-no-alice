extends "res://tests/live_base.gd"
## 段階6の完了条件: 裁判長まで通す、放送15種類、出来事4種類、縫われた海と満員の砂漠、通信と権限、前の記録


func run() -> Variant:
	# 「-- 放送」のように名前を付けると、その部分だけを確かめる(同時に動かして、早く終わらせるため)
	var only := OS.get_cmdline_user_args()
	var parts := {"放送": _broadcasts, "出来事": _events, "裁判": _story_to_verdict, "配る準備": _fields}
	for k in parts.keys():
		if only.is_empty() or only.has(k):
			var ok: Variant = await parts[k].call()
			check(ok == true, "「%s」を最後まで確かめた" % k)
	return true


# ---------------- 放送
func _broadcasts() -> Variant:
	print("[1] 放送15種類")
	await start("new")
	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(5)
	var ev: Node2D = h.events
	ev.enabled = true
	pl.damage_taken_mult = 0.0
	ev.broadcast("cast_01")
	await seconds(9.0)
	var early: int = main.spawner.get_active_count() + main.spawner.extra_groups.size()
	await seconds(2.5)
	check(early == 0 and main.spawner.get_active_count() >= 6, "01 10秒後に群れが2つ出る (%d体)" % main.spawner.get_active_count())
	main.spawner.clear_all()

	ev.broadcast("cast_02")
	var st := _temp("stairs")
	check(not st.is_empty() and is_equal_approx(_life(st), 180.0), "02 宝箱のある階段が3分間出る")
	var b0: int = _drops()
	h.interact(st)
	await frames(3)
	check(_drops() > b0, "02 階段を登ると、装備が出る")

	var w: int = h.ws.d["weather"]
	ev.broadcast("cast_03")
	check(int(h.ws.d["weather"]) == (w + 1) % 5, "03 天気が1つ進む")

	# 椅子の敵。落下椅子と、ふつうの敵を並べて、30秒見る
	main.teleport_to_world_pos(sphere_of("ceiling") + Vector2(900, 900))
	await frames(5)
	var chair := ""
	for e in GD.enemies_by_id.values():
		if bool(C.move(String(e["id"])).get("chair", false)):
			chair = String(e["id"])
	for e in await spawn(chair, 4, 120.0):
		e.max_hp = 1000000     # この野では家具が降って敵にも当たるので、見ている間に倒れないようにする
		e.current_hp = 1000000
	ev.broadcast("cast_04")
	var attacks := 0
	for i in range(29 * 60):
		await process_frame
		for e in main.spawner.get_active_enemies():
			if e.state == e.State.WINDUP or e.state == e.State.ATTACK:
				attacks += 1
	var later := 0
	for i in range(12 * 60):
		await process_frame
		for e in main.spawner.get_active_enemies():
			if e.state == e.State.WINDUP or e.state == e.State.ATTACK:
				later += 1
	check(attacks == 0 and later > 0, "04 30秒間、椅子の敵(%s)が攻撃せず(%d)、その後は攻撃する(%d)" % [GD.enemies_by_id[chair]["name"], attacks, later])
	main.spawner.clear_all()

	var part: int = h.ws.d["part"]
	ev.broadcast("cast_05")
	check(int(h.ws.d["part"]) == (part + 1) % 4, "05 時間帯が1つ進む")

	var sp: float = pl.move_speed
	ev.broadcast("cast_06")
	check(is_equal_approx(pl.move_speed / sp, 1.2), "06 歩く速さが20%%上がる (%.0f → %.0f)" % [sp, pl.move_speed])
	var cr: float = pl.crit_chance
	ev.broadcast("cast_07")
	var up: float = pl.crit_chance - cr
	check(is_equal_approx(up, 0.10) or is_equal_approx(up, 10.0), "07 会心の出やすさが10%上がる")

	ev.broadcast("cast_08")
	var door := _temp("cast_door")
	check(not door.is_empty() and is_equal_approx(_life(door), 120.0), "08 扉が2分間出る")

	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(3)
	await spawn("parlor_01", 1, 300.0)
	var n0: float = main.get_enemy_speed_mult()
	ev.broadcast("cast_09")
	check(n0 == 1.0 and main.get_enemy_speed_mult() == 0.5, "09 敵の動きがゆっくりになる")
	main.spawner.clear_all()

	ev.slow_left = 0.0
	var snap := _snapshot()
	ev.broadcast("cast_10")
	await frames(2)
	check(_snapshot() == snap, "10 何も起きない")

	pl.skill_cooldowns["skill_04"] = 9.0
	ev.broadcast("cast_11")
	check(float(pl.skill_cooldowns["skill_04"]) == 0.0, "11 回復の技の待ち時間がなくなる")
	ev.broadcast("cast_12")
	check(ev.VIS.shadow_boost, "12 敵の影が濃くなる")
	ev.broadcast("cast_13")
	var win := _temp("stray_window")
	var carry: int = h.ws.d["lost_carry"].size()
	h.interact(win)
	await frames(2)
	check(not win.is_empty() and h.ws.d["lost_carry"].size() == carry + 1, "13 窓から、お忘れ物を受け取れる")
	ev.broadcast("cast_14")
	check(ev.quiet_left == 30.0 and h.objects.glow == 30.0, "14 音楽が止まり、触れられる物が光る")
	ev.broadcast("cast_15")
	await seconds(1.0)
	check(ev.golden != null and String(ev.golden.enemy_id) == "special_01", "15 金色の馬脚電話が出る")
	await seconds(21.0)
	check(not ev.golden.is_active(), "15 金色の馬脚電話は、20秒でいなくなる")
	await seconds(39.0)
	check(is_equal_approx(pl.crit_chance, cr) and not ev.VIS.shadow_boost and main.get_enemy_speed_mult() == 1.0 and ev.quiet_left <= 0.0, "1分の効果が、切れて元に戻る")
	check(pl.move_speed > sp * 1.1, "2分の効果は、まだ続いている")
	await seconds(60.0)
	check(is_equal_approx(pl.move_speed, sp), "2分の効果も、切れて元に戻る")
	check(ev.casts_done.size() == 15, "15種類すべてを放送した")
	return true


func _temp(kind: String) -> Dictionary:
	for o in h.objects.temporary:
		if String(o["kind"]) == kind:
			return o
	return {}


func _life(o: Dictionary) -> float:
	return float(o.get("life", o.get("left", 0.0)))


func _drops() -> int:
	var n := 0
	for d in main._loot_pool:
		if d.is_active_drop:
			n += 1
	return n


func _snapshot() -> String:
	return str([h.ws.d["weather"], h.ws.d["part"], pl.move_speed, pl.crit_chance, pl.attack_power, pl.current_hp, main.spawner.get_active_count(), h.objects.temporary.size(), main.get_enemy_speed_mult(), ps.dust, pl.skill_cooldowns.get("skill_01", 0.0)])


# ---------------- 出来事
func _events() -> Variant:
	print("[2] 出来事4種類")
	await start("new")
	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(5)
	h.events.enabled = true
	pl.damage_taken_mult = 0.0
	for id in ["event_01", "event_02", "event_03", "event_04"]:
		pl.max_hp = 100
		h.events.start_event(id)
		var nm := String(h.events.active["name"])
		var used := 0.0
		var dust: int = ps.dust
		var mats := _mat_total()
		var drops := _drops()
		while not h.events.active.is_empty() and used < 200.0:
			await process_frame
			used += DT
			# 遊ぶ人の代わり: 近くの的か敵へ行って攻撃する
			var goal := Vector2.INF
			for t in h.events.targets:
				if is_instance_valid(t) and t.alive and (goal == Vector2.INF or t.global_position.distance_to(pl.global_position) < goal.distance_to(pl.global_position)):
					goal = t.global_position
			for e in main.spawner.get_active_enemies():
				if goal == Vector2.INF or e.global_position.distance_to(pl.global_position) < goal.distance_to(pl.global_position):
					goal = e.global_position
			for o in h.objects.temporary:
				if String(o["kind"]) == "parcel":
					goal = h.to_global(o["pos"])
			_drive(goal, 60.0)
		pl.touch_move_vec = Vector2.ZERO
		await frames(3)
		var got := {"event_01": ps.dust - dust >= 20, "event_02": _drops() > drops or ps.inventory.size() > 0, "event_03": _drops() > drops or ps.inventory.size() > 0, "event_04": _mat_total() - mats >= 20}
		check(got[id] and h.events.last_won, "%s: 最後まで進み、書いてある報酬が出た (%d秒)" % [nm, int(used)])
		main.spawner.clear_all()
	h.events.start_event("event_01")
	h.events.active["left"] = 0.01
	var lv: int = ps.level
	await frames(4)
	check(h.events.active.is_empty() and ps.level == lv, "間に合わなくても、何も失わない")
	return true


func _mat_total() -> int:
	var n := 0
	for v in ps.materials.values():
		n += int(v)
	return n


func _drive(goal: Vector2, reach: float) -> void:
	if goal == Vector2.INF:
		pl.touch_move_vec = Vector2.ZERO
		return
	var to := goal - pl.global_position
	pl.touch_move_vec = to.normalized() if to.length() > reach else to.normalized() * 0.1
	if to.length() < reach + 50.0 and pl._attack_timer <= 0.0:
		pl.perform_basic_attack()


# ---------------- フィールド
func _fields() -> Variant:
	print("[3] 縫われた海と、満員の砂漠")
	await start("new")
	for fid in ["sewn", "desert"]:
		main.teleport_to_world_pos(sphere_of(fid) + Vector2(900, 700))
		await frames(8)
		check(h.field_id == fid and GD.get_stage1_enemies_for_field(fid).size() == 2, "%s に入れて、主な敵が2種類いる" % GD.get_field_name(fid))
	check(GD.get_active_field_ids().size() == 10, "行けるフィールドは10か所")
	_shipping()
	return true


# ---------------- 新しい記録から、裁判長まで
func _story_to_verdict() -> Variant:
	print("[4] 裁判長")
	await start("new")
	# レベル18、希少の装備3個(武器、防具、飾り)、強化+5(満員の砂漠と縫われた海を一通り歩いた頃)
	while ps.level < 18:
		ps.add_exp(2000)
	var CRAFT: GDScript = load("res://scripts/systems/craft_system.gd")
	var worn := {}
	while worn.size() < 3:
		var g: Dictionary = h.QUESTS.make_gear("希少", ps, "sewn", 16)
		if worn.has(g["slot"]) or String(g["rarity"]) != "希少":
			continue
		worn[g["slot"]] = true
		ps.dust = 99999
		ps.add_gear(g)
		ps.equip_gear(int(g["uid"]))
		for i in range(5):
			CRAFT.upgrade_item(int(g["uid"]), ps, GD)
	pl.reload_stats()
	pl.current_hp = pl.max_hp
	h.set_party("nemu", true)
	h.set_party("kado", true)
	main.teleport_to_world_pos(h.court.gate_pos() + Vector2(0, 60))
	await frames(20)
	check(String(h.action.get("kind", "")) == "court_in", "浴室の門で「入廷する」が出る")

	# 負けても失わない
	h.interact(h.action)
	await frames(3)
	await skip_talk()
	check(h.court.running, "開廷した")
	var gear_n: int = ps.inventory.size()
	var ex: int = ps.exp
	pl._invuln_timer = 0.0
	pl.damage_taken_mult = 1.0
	pl.take_damage(999999)
	await seconds(6.0)
	check(not pl.is_dead and not h.court.running and ps.inventory.size() == gear_n and ps.exp == ex, "負けても、何も失わない")
	check(main.get_player_world_pos().distance_to(h.court.gate_pos()) < 260.0, "門の前から、すぐやり直せる")

	# 勝つまで(合図の赤い場所を避けるだけの、簡単な自動操作)
	var wins := false
	var tries := 0
	var sec := 0.0
	var hits := 0
	while not wins and tries < 3:
		tries += 1
		h.enter_court()
		await frames(3)
		await skip_talk()
		var last: int = pl.current_hp
		while h.court.running and h.court.elapsed < 420.0:
			_fight()
			sec = h.court.elapsed
			wins = h.court.hp <= 0
			await process_frame
			if h.court.hp <= 0:
				wins = true
			if pl.current_hp < last:
				hits += 1
			last = pl.current_hp
		pl.touch_move_vec = Vector2.ZERO
		if not wins:
			await seconds(7.0)
	check(wins, "裁判長に勝てる (%d回目、%d分%02d秒、受けた攻撃%d回、攻撃力%.0f、体力%d)" % [tries, int(sec) / 60, int(sec) % 60, hits, pl.attack_power, pl.max_hp])
	check(sec > 60.0 and sec < 420.0, "かかる時間が、ねらいの3分前後に収まる")
	var ls: Array = h.dialogue._lines
	var said := ""
	for l in ls:
		said += str(l)
	check(said.contains("あなたは、何もしていません。よって、無罪。"), "最後の判決の文が出る")
	await skip_talk()
	await frames(5)
	check(h.ws.d["story"].has("chapter3") and int(h.ws.d["judge_wins"]) == 1, "第3章の終わりを記録した")
	await start("continue")
	check(h.ws.d["story"].has("chapter3") and float(h.ws.d["judge_best"]) > 0.0, "開き直しても、記録が残っている")
	return true


func _fight() -> void:
	var j: Node2D = h.court.judge
	if j == null:
		return
	var me: Vector2 = main.get_player_world_pos()
	var goal: Vector2 = j.position + Vector2(0, 74)
	for e in main.spawner.get_active_enemies():
		if e.global_position.distance_to(pl.global_position) < 130.0:
			goal = h.to_local(e.global_position)
	var flee := Vector2.ZERO
	if h.court.sign_left > 0.0:
		goal = h.court.sign_pos
	for d in h.hazards.drops:
		var v: Vector2 = me - Vector2(d["p"])
		if v.length() < float(d["r"]) + 40.0:
			flee += v.normalized() if v.length() > 1.0 else Vector2.RIGHT
	var to := goal - me
	if flee != Vector2.ZERO:
		pl.touch_move_vec = flee.normalized()
	elif to.length() > (12.0 if h.court.sign_left > 0.0 else 30.0):
		pl.touch_move_vec = to.normalized()
	else:
		pl.touch_move_vec = (j.position - me).normalized() * 0.1
	if me.distance_to(j.position) < 130.0 or main.spawner.get_active_count() > 0:
		if pl._attack_timer <= 0.0:
			pl.perform_basic_attack()
		for s in ["skill_01", "skill_02"]:
			if float(pl.skill_cooldowns.get(s, 0.0)) <= 0.0 and h.court.sign_left <= 0.0 and flee == Vector2.ZERO:
				pl.use_skill(s)
	if pl.current_hp < pl.max_hp * 0.6 and float(pl.skill_cooldowns.get("skill_04", 0.0)) <= 0.0:
		pl.use_skill("skill_04")


# ---------------- 配る準備
func _shipping() -> void:
	print("[5] 通信、権限、読み込み")
	var net: Array = []
	for f in _all_scripts("res://scripts"):
		var t := FileAccess.get_file_as_string(f)
		if (t.contains("HTTPRequest") or t.contains("HTTPClient") or t.contains("OS.shell_open")) and not f.ends_with("ota_updater.gd"):
			net.append(f)
	check(net.is_empty(), "通信するのは、更新の確認だけ %s" % [net])
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	var on: Array = []
	for l in cfg.split("\n"):
		if l.begins_with("permissions/") and l.strip_edges().ends_with("=true"):
			on.append(l.get_slice("=", 0).trim_prefix("permissions/"))
	check(on == ["internet"], "アプリが求める権限は、更新の確認に使う通信だけ %s" % [on])


func _all_scripts(d: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gd"):
			out.append(d + "/" + f)
	for s in DirAccess.get_directories_at(d):
		out += _all_scripts(d + "/" + s)
	return out
