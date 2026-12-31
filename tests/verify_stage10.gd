extends "res://tests/live_base.gd"
## 段階10の完了条件: ボタン、番号札の取り直し、昇格、柱の背比べ、献立会議、実績5個、前の記録
## 一部だけ動かす: godot --headless --fixed-fps 60 -s tests/verify_stage10.gd -- 背比べ

var B: GDScript
var R: GDScript
var JOB: GDScript
var A: Node2D


func run() -> Variant:
	B = load("res://scripts/systems/buttons.gd")
	R = load("res://scripts/systems/rebirth.gd")
	JOB = load("res://scripts/systems/job.gd")
	var only := OS.get_cmdline_user_args()
	var parts := {"飾りボタン": _buttons, "取り直し": _rebirth, "昇格": _advanced, "強さ": _balance, "闘技場": _arena, "会議": _council, "画面": _pages, "記録": _old}
	for k in parts.keys():
		if only.is_empty() or only.has(k) or (String(only[0]).begins_with("-") and not only.has("-" + k)):
			await start("new")
			A = h.again
			pl.damage_taken_mult = 0.0
			var ok: Variant = await parts[k].call()
			check(ok == true, "「%s」を最後まで確かめた" % k)
	return true


func go(wp: Vector2, n: int = 4) -> void:
	main.teleport_to_world_pos(wp)
	await frames(n)


func wear(rar: String, lv: int = 20) -> void:
	for s in ps.SLOTS:
		var it: Dictionary = h.QUESTS.LOOT.create_gear_item(lv, "parlor", ps, GD, null, rar, s)
		it["affixes"] = []
		it["uid"] = ps.allocate_uid()
		it["storage_location"] = "equipped"
		ps.equipment[s] = it
	pl.reload_stats(true)


# ----------------
func _buttons() -> Variant:
	print("[1] 飾りボタン")
	check(B.list().size() == 12, "12種類ある")
	var stats := {}
	for b in B.list():
		stats[b["stat"]] = true
		check(C.tex(String(b["id"])) != null, "絵がある %s" % b["name"]) if C.tex(String(b["id"])) == null else null
	check(stats.size() == 12, "追加性能12種類と、1つずつ対応する")
	wear("希少")
	var w: Dictionary = ps.equipment["武器"]
	check(B.holes(w) == 2 and B.holes({"rarity": "普通"}) == 1 and B.holes({"rarity": "上質"}) == 1 and B.holes({"rarity": "伝説"}) == 2, "穴は、普通と上質が1、希少と伝説が2")
	var a0: float = ps.compute_stats(GD)["attack"]
	B.give(ps, "button_01", 1, 5)
	B.give(ps, "button_01", 2, 1)
	B.give(ps, "button_06", 1, 1)
	check(not B.sew(ps, w, "button_06", 1), "飾りの飾りボタンは、武器に付かない")
	check(B.sew(ps, w, "button_01", 2) and not B.sew(ps, w, "button_01", 1), "同じ飾りボタンは、1つの装備に1個まで")
	check(is_equal_approx(ps.compute_stats(GD)["attack"], a0 * 1.04) or absf(ps.compute_stats(GD)["attack"] - a0 * 1.04) < 0.2, "性能=等級1の値×等級 (%.1f→%.1f)" % [a0, ps.compute_stats(GD)["attack"]])
	check(B.unsew(ps, w, 0) and B.count(ps, "button_01", 2) == 1 and B.sewn(w).is_empty(), "いつでも外せて、なくならない")
	B.sew(ps, w, "button_01", 2)
	# まとめる
	check(B.merge(ps, ["button_01:1", "button_01:1", "button_06:1"], "button_05") and B.count(ps, "button_05", 2) == 1 and B.count(ps, "button_01", 1) == 3, "混ざった3個で、好きな種類の1つ上ができる")
	check(not B.merge(ps, ["button_01:1", "button_01:1", "button_05:2"], "button_01") and B.count(ps, "button_01", 1) == 3, "等級が違うと、まとめられず、減らない")
	check(not B.merge(ps, ["button_01:1", "button_01:1", "button_01:1", "button_01:1"], "button_01"), "4個では、まとまらない")
	for g in range(1, 6):
		B.give(ps, "button_02", g, 3)
		check(B.merge(ps, B.pick_three(ps, g, "button_03"), "button_03"), "等級%dから%dへ" % [g, g + 1])
	B.give(ps, "button_02", 6, 3)
	check(not B.merge(ps, ["button_02:6", "button_02:6", "button_02:6"], "button_02") and int(ps.button_best) == 6, "等級6が、いちばん上")
	check(B.dust_of(1) == 2 and B.dust_of(2) == 6 and B.dust_of(6) == 486, "ほどくと、等級1が2、1つ上がるごとに3倍")
	# 分解と売る時は、先に外れる
	B.give(ps, "button_01", 1, 3)
	var it := gear("希少", 20)
	ps.add_gear(it)
	var mine: Dictionary = ps.inventory[-1]
	mine["slot"] = "武器"
	B.sew(ps, mine, "button_01", 1)
	var n1: int = B.count(ps, "button_01", 1)
	load("res://scripts/systems/craft_system.gd").disassemble_item(int(mine["uid"]), ps, GD)
	check(B.count(ps, "button_01", 1) == n1 + 1, "分解する前に、飾りボタンが外れて残る")
	ps.add_gear(gear("希少", 20))
	mine = ps.inventory[-1]
	mine["slot"] = "武器"
	B.sew(ps, mine, "button_01", 1)
	h.deep.pages.sell_gear(int(mine["uid"]))
	check(B.count(ps, "button_01", 1) == n1 + 1, "売る前にも、飾りボタンが外れて残る")
	ps.add_gear(gear("希少", 20))
	mine = ps.inventory[-1]
	mine["slot"] = "武器"
	B.sew(ps, mine, "button_01", 1)
	load("res://scripts/systems/craft_system.gd").execute_bulk_disassemble("希少", ps, GD)
	check(B.count(ps, "button_01", 1) == n1 + 1, "まとめて分解しても、残る")
	# 落ちる数
	var got := [0, 0, 0]
	for i in range(20000):
		var r: Array = B.roll([0, 7, 12][i % 3], 0.0)
		if not r.is_empty():
			got[i % 3] += 1
			if (i % 3 == 0 and r[1] != 1) or (i % 3 == 2 and r[1] != 2) or r[1] > 2:
				check(false, "落ちる等級が違う %s" % [r])
	var pct := float(got[0] + got[1] + got[2]) / 200.0
	check(absf(pct - 4.0) < 0.6, "敵が4%%で落とす (%.2f%%)" % pct)
	check(B.roll(0, 0.0, "boss")[1] == 3 and B.roll(0, 0.0, "rare")[1] == 2, "主は等級3、珍しい敵は等級2を必ず落とす")
	var s: Dictionary = ps.compute_stats(GD)
	check(s["sources"].any(func(x: Array) -> bool: return x[0] == "武器の飾りボタン"), "強さの内訳に、飾りボタンが出る")
	return true


# ----------------
func _rebirth() -> Variant:
	print("[2] 転生")
	ps.level = 20
	h.ws.d["depth_open"] = 2
	check(R.need_depth(ps) == 3 and not R.ready(ps, h.ws), "1回目は、難易度3が要る")
	h.ws.d["depth_open"] = 3
	ps.level = 19
	check(not R.ready(ps, h.ws), "レベル20でないとできない")
	ps.level = 20
	wear("伝説")
	ps.bonus_points = 1
	ps.add_material("mat_parlor_01", 7)
	h.ws.d["coins"] = 55
	h.ws.d["bonds"]["nemu"] = 900
	h.ws.d["fish"]["fish_01"] = 1
	h.deep.home.h["savings"] = 12
	# 技の樹: 決まった順で、20点を入れる
	var order := []
	for pass_n in range(4):
		for id in range(1, 11):
			if order.size() < 20 and load("res://scripts/systems/skill_tree_system.gd").invest(id, ps, GD, 1):
				order.append(id)
	check(order.size() == 20, "20点を入れた (%d)" % order.size())
	var ranks: Dictionary = ps.skill_ranks.duplicate()
	h.deep.set_depth(3)
	var was: Dictionary = ps.to_dict()
	var world: Dictionary = h.ws.to_dict()
	check(A.rebirth(), "取り直せる")
	check(int(ps.level) == 1 and int(ps.exp) == 0 and int(ps.rebirths) == 1 and R.points(ps) == 3, "レベル1に戻り、3点もらえる")
	check(int(ps.bonus_points) == 1 and load("res://scripts/systems/skill_tree_system.gd").get_total_points_for_level(1) == 0, "裏返しの街の1点は残り、レベルの点は戻る")
	check(ps.skill_ranks == {order[0]: 1} and ps.tree_order == [order[0]], "残った1点は、同じ順の最初に入る")
	var now: Dictionary = ps.to_dict()
	var kept := true
	for k in ["equipment", "inventory", "materials", "dust", "job", "adv", "storage", "buttons", "respecs"]:
		if same_form(now[k]) != same_form(was[k]):
			kept = false
			print("    変わった物: ", k)
	check(kept, "装備、素材、銀貨、職業、飾りボタンは残る")
	var w2: Dictionary = h.ws.to_dict()
	var kept2 := true
	for k in world.keys():
		if k in ["pos", "respawn", "play_seconds", "session_seconds", "part_time", "weather_t", "cells", "spheres", "landmarks", "walked", "council", "ach"]:
			continue
		if same_form(w2[k]) != same_form(world[k]):
			kept2 = false
			print("    変わった物: ", k)
	check(kept2, "金貨、絆、図鑑、家、着いた難易度は残る")
	check(int(ps.depth) == 0 and int(h.ws.d["depth_open"]) == 3, "難易度は、レベル20に戻るまで選べない")
	check(h.phone_level() > 0.0, "電話の音は、最初の大きさに戻る")
	check(FileAccess.file_exists(SAVE.dir + "/slot_before_rebirth.json"), "取り直す前の控えが、別に1つ残る")
	# 途中で終わっても、前か後のどちらか
	var r: Dictionary = SAVE.read()
	check(int(r["data"]["player"]["level"]) == 1 and int(r["data"]["player"]["rebirths"]) == 1, "書いた後の記録は、取り直した後")
	var broken := FileAccess.open(SAVE.main_path(), FileAccess.WRITE)
	broken.store_string("{\"こわれた")
	broken.close()
	var r2: Dictionary = SAVE.read()
	check(int(r2["data"]["player"]["level"]) == 20 and int(r2["data"]["player"]["rebirths"]) == 0, "書き込みの途中で終わると、取り直す前に戻る")
	h.save("fix")
	# 上がるたびに、同じ順で入る
	while int(ps.level) < 20:
		ps.add_exp(ps.get_exp_to_next())
	check(ps.skill_ranks == ranks and ps.tree_order == order, "レベル20で、前と同じ振り方に戻る")
	var sum := 0
	for v in ps.skill_ranks.values():
		sum += int(v)
	check(sum <= 20 and ps.plans.is_empty(), "技の点は、合わせて20を超えない (%d)" % sum)
	check(int(h.deep.DEPTH.current(h.ws, ps)) == 3, "レベル20に戻ると、難易度をまた選べる")
	# 強化
	var a0: float = ps.compute_stats(GD)["attack"]
	check(R.put(ps, "core_01", 3) and not R.put(ps, "core_02", 1), "3点まで振れる")
	check(ps.compute_stats(GD)["attack"] > a0 * 1.03, "太い芯で、攻撃力が上がる")
	check(R.put(ps, "core_01", -3) and is_equal_approx(ps.compute_stats(GD)["attack"], a0) and R.left(ps) == 3, "無料で振り直せる")
	R.put(ps, "core_04", 1)
	R.put(ps, "core_03", 2)
	pl.reload_stats()
	check(is_equal_approx(pl.exp_k, 1.05), "急ぎ足で、経験値が増える")
	var CR := load("res://scripts/systems/craft_system.gd")
	check(is_equal_approx(CR.dust_k, 1.1) and CR.get_disassemble_dust({"rarity": "伝説"}, GD) > 0, "燃えかすで、銀貨が増える (×%.2f)" % CR.dust_k)
	ps.rebirths = 20
	R.put(ps, "core_05", 10)
	check(int(ps.cores["core_05"]) == 10 and not R.put(ps, "core_05", 1), "上限のある強化は、上限まで")
	check(R.need_depth(ps) == 15, "要る難易度は、15が上限")
	h.save("t")
	await start("continue")
	check(int(ps.rebirths) == 20 and int(ps.cores["core_05"]) == 10 and ps.tree_order == order, "続きからでも残る")
	# 順の記録がない、古い振り方
	ps.tree_order = []
	var p: Array = R.plan_of(ps.skill_ranks, ps.skill_branches, [])
	check(p.size() == sum and int(p[0][0]) == 1, "順の記録がなくても、つながる順に入れ直せる (%d)" % p.size())
	return true


# ----------------
func _advanced() -> Variant:
	print("[3] 昇格")
	ps.level = 20
	h.ws.d["depth_open"] = 5
	wear("希少")
	await go(sphere_of("valley") + Vector2(3000, 2300))
	check(not A.set_advanced("adv_01"), "提出するまで選べない")
	h.deep.set_depth(0)
	await spawn("valley_01", 3)
	for e in main.spawner.get_active_enemies():
		e.take_damage(9999999, Vector2.ZERO, false, false)
	await frames(60)
	check(A.quest_count() == 0, "難易度0の敵は数えない")
	h.deep.set_depth(1)
	await spawn("valley_01", 5)
	for e in main.spawner.get_active_enemies():
		e.take_damage(9999999, Vector2.ZERO, false, false)
	await frames(60)
	check(A.quest_count() == 5, "難易度1以上の敵を数える (%d)" % A.quest_count())
	for j in JOB.IDS:
		h.deep.change_job(j)
		ps.adv["count"][j] = 200
		check(A.submit(), "%sの「職務経歴」を出せる" % JOB.data(j)["name"])
		var l: Array = JOB.advanced_list(j)
		check(l.size() == 2, "上級職が2つ")
		for a in l:
			check(A.set_advanced(String(a["id"])), "「%s」になれる" % a["name"])
			pl.skill_cooldowns.clear()
			for sid in ["skill_01", "skill_02"]:
				main.spawner.clear_all()
				await frames(2)
				await spawn("valley_02", 4, 130.0)
				var hp0 := 0
				for e in main.spawner.get_active_enemies():
					e.max_hp = 9000000
					e.current_hp = 9000000
					e.attack_power = 0
					hp0 += e.current_hp
				check(String(main.hud.skill_names[sid]) == String(JOB.skill(ps, sid)["name"]), "飾りボタンの名前が替わる") if String(main.hud.skill_names[sid]) != String(JOB.skill(ps, sid)["name"]) else null
				check(pl.use_skill(sid), "「%s」が出る" % JOB.skill(ps, sid)["name"])
				check(absf(float(pl.skill_totals[sid]) - float(JOB.skill(ps, sid)["cooldown"])) < 0.2, "待ち時間が%s秒" % JOB.skill(ps, sid)["cooldown"])
				await seconds(6.6 if String(JOB.skill(ps, sid)["name"]) == "長雨" else 3.2)
				var hp1 := 0
				for e in main.spawner.get_active_enemies():
					hp1 += e.current_hp
				check(hp1 < hp0, "「%s」が当たる (%d)" % [JOB.skill(ps, sid)["name"], hp0 - hp1])
			main.spawner.clear_all()
			await frames(2)
	check(ps.adv["tried"].size() == 6, "6つ全部を試した")
	# 特性
	h.deep.change_job("swordsman")
	A.set_advanced("adv_01")
	await spawn("valley_01", 1, 60.0)
	var e: Node2D = main.spawner.get_active_enemies()[0]
	e.state = e.State.WINDUP
	check(is_equal_approx(pl.adv.mult_for(e), 1.6), "踏切番: 合図の間は+60%")
	A.set_advanced("adv_02")
	e.max_hp = 9000000
	e.current_hp = 9000000
	pl.adv.on_hit(e)
	for i in range(60 * 5):
		pl.adv._since = 0.0
		pl.adv.tick(DT)
	check(absf(1.0 / pl.adv.pace() - 1.3) < 0.02, "皿回し: 5秒で+30%% (%.2f)" % (1.0 / pl.adv.pace()))
	pl.adv._since = 3.1
	pl.adv.tick(DT)
	check(is_equal_approx(pl.adv.pace(), 1.0), "3秒当てないと戻る")
	h.deep.change_job("mage")
	A.set_advanced("adv_03")
	e.apply_stun(2.0)
	check(is_equal_approx(pl.adv.mult_for(e), 1.5), "停電技師: 止まった敵へ+50%")
	A.set_advanced("adv_04")
	h.set_weather(1)
	check(is_equal_approx(pl.adv.mult_for(e), 1.15), "梅雨前線: 雨の中で+15%")
	h.set_weather(0)
	check(is_equal_approx(pl.adv.mult_for(e), 1.0), "晴れなら、そのまま")
	h.deep.change_job("archer")
	A.set_advanced("adv_05")
	for i in range(10):
		pl.adv.on_hit(e)
	check(absf(1.0 / pl.adv.pace() - 1.28) < 0.01, "秒針係: 同じ敵に当て続けて+28%")
	A.set_advanced("adv_06")
	e.global_position = pl.global_position + Vector2(300, 0)
	check(is_equal_approx(pl.adv.mult_for(e), 1.2), "長針係: 遠い敵へ+20%")
	check(h.deep.change_job("swordsman") and String(ps.advanced) == "adv_02" and h.deep.change_job("archer") and String(ps.advanced) == "adv_06", "職業を変えても、選んだ上級職を覚えている")
	check(A.set_advanced("") and ps.skill_swaps.is_empty(), "元の職業に戻せる")
	A.set_advanced("adv_05")
	h.save("t")
	await start("continue")
	check(String(ps.advanced) == "adv_05" and String(JOB.skill(ps, "skill_01")["name"]) == "早い針", "続きからでも残る")
	return true


## 同じ装備で、上級職6つの倒す速さを比べる
func _balance() -> Variant:
	print("[4] 上級職の強さ")
	ps.level = 20
	h.ws.d["depth_open"] = 31
	for j in JOB.IDS:
		ps.adv["got"][j] = true
	await go(sphere_of("valley") + Vector2(3000, 2300))
	h.deep.set_depth(2)
	wear("希少")
	for s in ps.SLOTS:
		ps.equipment[s]["upgrade_level"] = 5
	pl.reload_stats(true)
	var tm := {}
	var ids: Array = ["adv_01", "adv_02", "adv_03", "adv_04", "adv_05", "adv_06"]
	# 回ごとの揺れが大きいので、9回測り、上下1回ずつを除いて平均する
	for lap in range(9):
		for id in ids:
			seed(900 + lap)
			tm[id] = tm.get(id, []) + [await hunt(id, 40)]
	var avg := {}
	for id in ids:
		tm[id].sort()
		var mid: Array = tm[id].slice(1, -1)
		avg[id] = mid.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / mid.size()
		print("    %s 40体 %.1f秒 %s" % [JOB.advanced(id)["name"], avg[id], tm[id]])
	var r: float = avg.values().max() / avg.values().min()
	check(r <= 1.2, "同じ難易度の倒す時間の差が、2割以内 (%.0f%%)" % (r * 100.0 - 100.0))
	return true


func hunt(id: String, kills: int) -> float:
	h.deep.change_job(String(JOB.advanced(id)["base"]))
	A.set_advanced(id)
	pl.reload_stats(true)
	pl.skill_cooldowns.clear()
	var t := 0
	var n0: int = main.kill_count
	var gi := 0
	pl.touch_attack_held = true
	while t < 60 * 120:
		var es: Array = main.spawner.get_active_enemies()
		if es.size() < 6:
			var e: Dictionary = GD.enemies_by_id[["valley_01", "valley_02"][gi % 2]]
			gi += 1
			main.spawner.spawn_specific_group(e, pl.global_position + Vector2.from_angle(float(gi) * 2.4) * 400.0, 5, 20, "valley")
		var near: Node2D = pl._find_nearest_enemy(es, 9999.0)
		if near != null:
			var d: Vector2 = near.global_position - pl.global_position
			pl.touch_move_vec = steer(d.normalized() if d.length() > pl.attack_range * 0.8 else Vector2.ZERO)
			if d.length() < maxf(pl.attack_range + 30.0, 170.0):
				for s in ["skill_02", "skill_01"]:
					if float(pl.skill_cooldowns.get(s, 0.0)) <= 0.0:
						pl.use_skill(s)
						break
		pl.current_hp = pl.max_hp   # 倒す速さだけを比べる(倒れると、街へ戻って比べられない)
		await process_frame
		t += 1
		if main.kill_count - n0 >= kills:
			break
	pl.touch_attack_held = false
	pl.touch_move_vec = Vector2.ZERO
	main.spawner.clear_all()
	await frames(3)
	return float(t) / 60.0


# ----------------
func _arena() -> Variant:
	print("[5] 闘技場")
	var a: Node2D = A.arena
	check(a.rank() == 100 and a.name_of(a.who_at(99)) == "十三番" and a.name_of(a.who_at(60)) == "ミルク先輩" and a.name_of(a.who_at(5)) == "ヨル", "100位から始まり、名前のある人が決まった順位にいる")
	var names := {}
	for r in range(1, 101):
		names[a.name_of(a.who_at(r))] = true
	check(names.size() == 100, "100人とも、名前が違う (%d)" % names.size())
	check(not a.can_challenge(89) and a.can_challenge(90) and not a.can_challenge(100), "10人上まで挑める")
	check(a.hp_of(100) == 6000 and a.attack_of(100) == 25 and a.depth_of(1) == 9 and a.hp_of(90) == int(round(6000.0 * 1.18)), "相手の強さは、順位から決まる")
	ps.level = 20
	wear("伝説")
	for s in ps.SLOTS:   # くじで「二階の鍵」(回復の後3秒は無敵)が出ると、負けられないので外す
		ps.equipment[s]["legendary_id"] = ""
	pl.damage_taken_mult = 1.0
	h.set_party("nemu", true)
	h.life.pet.set_pet("pet_01")
	await go(Vector2(240, 480))
	# 負ける
	check(a.start(95) and a.running and main.get_active_enemies().size() == 1, "始まり、相手だけが出る")
	check(h.is_busy(), "その間は、出来事が起きない")
	check(h.companions[0].process_mode == Node.PROCESS_MODE_DISABLED, "仲間は見学する")
	for i in range(3):
		pl.skill_cooldowns["skill_04"] = 0.0
		check(pl.use_skill("skill_04"), "回復 %d回目" % (i + 1))
	pl.skill_cooldowns["skill_04"] = 0.0
	check(not pl.use_skill("skill_04"), "回復は3度まで")
	pl._invuln_timer = 0.0
	pl.take_damage(999999)
	await frames(3)
	check(not a.running and a.rank() == 100 and not pl.is_dead and h.ws.d["past_selves"].is_empty() and h.in_town, "負けても順位は下がらず、倒れたことにもならない")
	check(h.companions[0].process_mode != Node.PROCESS_MODE_DISABLED and int(pl.heals_left) == -1, "終わると、元どおり")
	h.panel.close()
	paused = false
	# 本当に戦う
	pl.damage_taken_mult = 0.3
	check(a.start(95), "すぐに、また挑める")
	var t := 0
	var acts := 0
	pl.touch_attack_held = true
	while a.running and t < 60 * 95:
		var d: Vector2 = a.foe.global_position - pl.global_position
		acts = a.foe.acts
		pl.touch_move_vec = d.normalized() if d.length() > 70.0 else Vector2.ZERO
		for s in ["skill_01", "skill_02", "skill_03"]:
			if d.length() < 150.0:
				pl.use_skill(s)
		await process_frame
		t += 1
	pl.touch_attack_held = false
	pl.touch_move_vec = Vector2.ZERO
	check(bool(a.last["won"]) and a.rank() == 95 and acts >= 2, "伝説の装備で、95位に勝てる (%.0f秒、相手の攻撃%d回)" % [t / 60.0, acts])
	check(a.name_of(a.who_at(94)) == "十三番", "十三番は、また1つ上")
	h.panel.close()
	paused = false
	# 時間切れ
	a.start(94)
	a.left = 0.05
	pl.current_hp = pl.max_hp
	a.foe.hp = int(a.foe.max_hp * 0.5)
	await frames(8)
	check(a.rank() == 94, "時間が来たら、残り体力の割合が多いほうの勝ち")
	h.panel.close()
	paused = false
	a.start(93)
	a.left = 0.05
	pl.current_hp = 1
	await frames(8)
	check(a.rank() == 94, "少なければ、負け")
	h.panel.close()
	paused = false
	a.start(93)
	h.warp(Vector2(0, 60)) if h.has_method("warp") else null
	await frames(8)
	check(not a.running and pl.heals_left == -1 and a.rank() == 94, "途中で外へ出ても、何も変わらない")
	# 1位まで
	var before: int = B.count_grade(ps, 2)
	var ok := true
	while not bool(a.st()["first"]):
		var r: int = a.rank()
		var to := maxi(1, r - 10)
		a.win(to)
		if not bool(a.st()["first"]):
			ok = ok and a.rank() == to and (to == 1 or a.name_of(a.who_at(to - 1)) == "十三番")
			var set_ := {}
			for q in range(1, 101):
				set_[a.who_at(q)] = true
			ok = ok and set_.size() == 100
	check(ok, "勝つたびに入れ替わり、100人のまま、十三番が1つ上にいる")
	check(B.count_grade(ps, 2) == before + 2 and B.count_grade(ps, 3) == 3 and B.count_grade(ps, 4) == 3, "順位のごほうびを全部もらえる")
	check(int(a.st()["pillars"]) == 2 and a.rank() == 100 and a.depth_of(100) == 10, "2本目の柱が、100位から始まる")
	h.ws.d["title"] = "title_pillar"
	check(h.life.title_name() == "柱の先" and h.ws.d["titles"].is_empty(), "肩書き「柱の先」は、集める数に入らない")
	a.win(91)
	h.save("t")
	await start("continue")
	check(h.again.arena.rank() == 91 and h.again.arena.name_of(h.again.arena.who_at(90)) == "十三番", "続きからでも、順位が残る")
	return true


# ----------------
func _council() -> Variant:
	print("[6] 陣取り")
	var k: Node2D = A.council
	h.ws.d["cells"] = {"0_0": "parlor", "5_5": "seabed", "9_9": "valley", "8_8": "hole"}
	check(k.fields() == ["parlor", "seabed", "valley"], "見つけたフィールドだけ。裏返しの街は出さない (%s)" % [k.fields()])
	k.join(0)
	check(k.counts() == [6, 6, 6], "同じ数ずつ分ける")
	# 3時間を早送り
	var lo := 99
	for i in range(18):
		k.st()["t"] = 599.9
		k.tick(0.2)
		var c: Array = k.counts()
		lo = mini(lo, c.min())
		if c[0] + c[1] + c[2] != 18:
			check(false, "数が合わない %s" % [c])
	check(lo >= 1, "3時間で、どの会も0にならず、数が合う (%s)" % [k.counts()])
	for f in k.plots().keys():
		k.st()["plots"][f] = [0, 0, 0, 0, 1, 0]
	k.move_once()
	check(k.counts()[2] == 1, "土地のない会があれば、その会が動く")
	# 新しく見つけたら足す
	h.ws.d["cells"]["7_7"] = "sleep"
	check(k.plots().size() == 4 and k.total() == 24, "見つけるたびに、区画が増える")
	# 取る
	h.ws.d["council"]["plots"]["sleep"] = [1, 1, 1, 1, 1, 1]
	ps.level = 20
	wear("伝説")
	pl.damage_taken_mult = 0.0
	await go(sphere_of("sleep") + Vector2(1500, 900), 40)
	check(h.field_id == "sleep" and k.owner_of("sleep", k.plot_at(main.get_player_world_pos())) == 1, "ほかの会の区画にいる")
	for i in range(30):
		k.on_kill()
	check(not k.table.is_empty() and h.is_busy(), "30体倒すと、卓が出る")
	# 卓は、近くの空いた場所に出る。守る人は、卓のそばに立つ(離れて立っていると、3人組に片付けられる)
	main.teleport_to_world_pos(Vector2(k.table["pos"]) + Vector2(0, 60))
	var t := 0
	var most := 0
	var trio := 0
	while not k.table.is_empty() and t < 60 * 120:
		for e in main.spawner.get_active_enemies():
			if randf() < 0.02:
				e.take_damage(9999999, Vector2.ZERO, false, false)
		# 弾き飛ばされたら、卓のそばへ歩いて戻る
		var back: Vector2 = Vector2(k.table["pos"]) + Vector2(0, 60) - main.get_player_world_pos()
		pl.touch_move_vec = steer(back.normalized() if back.length() > 30.0 else Vector2.ZERO)
		most = maxi(most, main.spawner.get_active_enemies().size())
		trio = maxi(trio, k.trio.size())
		for r in k.trio.duplicate():
			if t > 60 * 40 and randf() < 0.01 and is_instance_valid(r):
				r.take_damage(int(r.max_hp / 4), Vector2.ZERO)
		await process_frame
		t += 1
	pl.touch_move_vec = Vector2.ZERO
	check(trio == 3 and most > 0, "敵と、相手の会の3人組が来る (敵%d)" % most)
	check(t >= 60 * 58 and k.owner_of("sleep", k.plot_at(main.get_player_world_pos())) == 0, "60秒守ると、布が替わる (%d秒)" % (t / 60))
	await seconds(0.6)
	check(k.bonus_here() == 10.0, "自分の会の土地では、素材+10%")
	check(main.spawner.natural, "終わると、敵の出方が元に戻る")
	# 失敗
	h.ws.d["council"]["plots"]["sleep"] = [2, 2, 2, 2, 2, 2]
	for i in range(30):
		k.on_kill()
	var n0: int = ps.inventory.size()
	k.table["hp"] = 0.0
	await frames(3)
	check(k.table.is_empty() and int(k.st()["kills"].values()[0]) == 20 and ps.inventory.size() == n0, "守れなくても、何も失わず、あと10体でまた出る")
	# 3分の2
	for f in k.plots().keys():
		k.st()["plots"][f] = [0, 0, 0, 0, 1, 2]
	k.st()["goal"] = false   # 前の確認の間に、たまたま届いていることがある
	var g4: int = B.count_grade(ps, 4)
	check(k.check_goal() and B.count_grade(ps, 4) == g4 + 1 and bool(k.st()["wares"]["0"]), "3分の2で「献立決定」。等級4の飾りボタンと食器")
	check(not k.check_goal(), "2回はもらえない")
	k.share_again()
	check(k.counts() == [8, 8, 8] and bool(k.st()["wares"]["0"]), "分け直せて、もらった物は残る")
	k.join(-1)
	check(k.side() == -1 and k.bonus_here() == 0.0, "いつでも抜けられる")
	# 閉じている間は動かない
	k.join(2)
	var p0 := same_form(k.st()["plots"])
	h.save("t")
	await start("continue")
	check(same_form(h.again.council.st()["plots"]) == p0 and h.again.council.side() == 2, "閉じている間は、動かない")
	return true


# ----------------
func press_all(max_n: int = 40) -> int:
	var n := 0
	for b in h.panel._root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and not String(b.text) in ["閉じる", "戻る"] and n < max_n:
			n += 1
	return n


func _pages() -> Variant:
	print("[7] 画面と実績")
	ps.level = 20
	wear("希少")
	for i in range(1, 13):
		B.give(ps, "button_%02d" % i, 1 + i % 3, 3)
	h.ws.d["depth_open"] = 4
	ps.adv["got"]["swordsman"] = true
	h.ws.d["cells"]["5_5"] = "seabed"
	h.again.council.join(1)
	var pg: RefCounted = A.pages
	for f in [pg.buttons.bind(0), pg.buttons.bind(1), pg.buttons.bind(2), pg.breakdown, pg.rebirth, pg.advanced, pg.arena, pg.council, h.pages.reception.bind(7), h.pages.menu]:
		f.call()
		await frames(3)
		check(h.panel.is_open() and h.panel._box.get_child_count() > 1, "開ける: %s (押せる物%d)" % [h.panel._title.text, press_all()])
		h.panel.close()
	paused = false
	for s in ["arena", "council"]:
		check(h.town.stations_of("town_main").any(func(x: Dictionary) -> bool: return x["id"] == s), "街に設備がある %s" % s)
	main._open_inventory("gear")
	await frames(3)
	main.inventory_ui._selected_uid = int(ps.equipment["武器"]["uid"])
	main.inventory_ui.refresh_all()
	check(main.inventory_ui._hole_btn.visible and main.inventory_ui._detail_body.text.contains("飾りボタンの穴"), "持ち物に、穴と「飾りボタンを付ける」が出る")
	main.inventory_ui._hole_btn.pressed.emit()
	await frames(3)
	check(h.panel.is_open() and not main.inventory_ui.is_open(), "押すと、縫う画面が開く")
	h.panel.close()
	paused = false
	var ac: RefCounted = h.fin.achieve
	ps.rebirths = 1
	ps.button_best = 6
	for i in range(1, 7):
		ps.adv["tried"]["adv_%02d" % i] = true
	h.ws.d["arena"]["first"] = true
	h.ws.d["council"]["won"] = 1
	var due: Array = ac.due().map(func(x: Dictionary) -> String: return String(x["id"]))
	check(["ach_25", "ach_26", "ach_27", "ach_28", "ach_29"].all(func(x: String) -> bool: return due.has(x)), "実績25〜29が付く %s" % [due])
	for i in range(25, 30):
		check(C.tex("crest_%d" % i) != null, "会の印 %d" % i)
	return true


func _old() -> Variant:
	print("[8] 前の版の記録")
	ps.level = 20
	ps.add_gear(gear("伝説", 20))
	h.save("t")
	var r: Dictionary = SAVE.read()["data"]
	for k in ["buttons", "button_best", "rebirths", "cores", "tree_order", "plans", "advanced", "adv"]:
		r["player"].erase(k)
	r["player"]["inventory"][0].erase("sockets")
	for k in ["arena", "council"]:
		r["world"].erase(k)
	SAVE.write(r)
	await start("continue")
	check(int(ps.level) == 20 and ps.buttons.is_empty() and int(ps.rebirths) == 0, "段階9までの記録で始められる")
	check(B.holes(ps.inventory[0]) == 2, "前の装備にも、穴が付く")
	B.give(ps, "button_02", 1)
	ps.inventory[0]["slot"] = "武器"
	check(B.sew(ps, ps.inventory[0], "button_02", 1), "前の装備にも縫える")
	check(h.again.arena.rank() == 100, "闘技場は100位から")
	return true
