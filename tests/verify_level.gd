extends "res://tests/live_base.gd"
## レベル100まで: かかる時間、敵の強さの伸び、難易度と裁判長と闘技場、強化の点、転生の後の追いつき、前の記録

var STATE: GDScript
var R: GDScript


func wear(lv: int) -> void:
	for s in ps.SLOTS:
		var it: Dictionary = h.QUESTS.LOOT.create_gear_item(lv, "parlor", ps, GD, null, "希少", s)
		it["affixes"] = []
		it["uid"] = ps.allocate_uid()
		it["storage_location"] = "equipped"
		ps.equipment[s] = it
	pl.reload_stats(true)


func foe(at: Vector2) -> Node2D:
	main.spawner.clear_all()
	main.spawner.spawn_specific_group(GD.enemies_by_id["valley_01"], at, 1, main.get_enemy_level_at_local_pos(at), "valley")
	return main.spawner.get_active_enemies()[0]


func run() -> Variant:
	STATE = load("res://scripts/systems/player_state.gd")
	R = load("res://scripts/systems/rebirth.gd")
	await start("new")
	print("[1] レベルの上がり方")
	check(int(ps.max_level) == 100, "上限は100")
	# 1分に20体、同じレベルの敵、体力の多い敵の経験値1.5倍で計算
	var k: float = load("res://scripts/systems/action.gd").num("enemy/exp_k", 1.0)
	var mins := [0.0, 0.0]
	var last := 0
	for lv in range(1, 100):
		var need: int = STATE.calc_exp_to_next(lv)
		if need <= last:
			check(false, "必要な経験値が、増えていく Lv.%d" % lv)
		last = need
		mins[0 if lv < 20 else 1] += float(need) / (float(STATE.calc_kill_exp(lv)) * k * 20.0)
	print("    Lv.1→20 %.0f分、Lv.20→100 %.1f時間(1分20体)" % [mins[0], mins[1] / 60.0])
	check(mins[1] / 60.0 > 30.0 and mins[1] / 60.0 < 60.0, "100まで、数十時間")
	ps.level = 98
	ps.add_exp(int(ps.get_exp_to_next()) + STATE.calc_exp_to_next(99) + 5)
	check(int(ps.level) == 100 and int(ps.exp) == 0 and ps.add_exp(100) == 0, "100で止まる")
	print("[2] 敵の強さ")
	var c: Vector2 = Vector2.ZERO
	var a: Array = C.field_of("valley")["center_px"]
	c = Vector2(float(a[0]) + 3000.0, float(a[1]) + 2300.0)
	main.teleport_to_world_pos(c)
	await frames(3)
	var at: Vector2 = pl.global_position + Vector2(400, 0)
	var ratio := []
	for lv in [8, 20, 40, 60, 80, 100]:
		ps.level = lv
		wear(lv)
		var e := foe(at)
		var base: int = 0 if lv <= 20 else lv - 20
		if e.enemy_level < 4 + base or e.enemy_level > 8 + base:
			check(false, "谷の敵は、元の4〜8に、超えた分を足したレベル (%d の時 %d)" % [lv, e.enemy_level])
		main.spawner.clear_all()
		main.spawner.spawn_specific_group(GD.enemies_by_id["valley_01"], at, 1, lv, "valley")
		e = main.spawner.get_active_enemies()[0]
		ratio.append([float(e.max_hp) / float(pl.attack_power), float(pl.max_hp) / float(e.attack_power)])
		print("    Lv.%d  主人公 HP%d 攻撃%.0f / 敵 HP%d 攻撃%d" % [lv, pl.max_hp, pl.attack_power, e.max_hp, e.attack_power])
	var hits: Array = ratio.slice(1).map(func(x: Array) -> float: return x[0])
	var lives: Array = ratio.slice(1).map(func(x: Array) -> float: return x[1])
	check(hits.max() / hits.min() < 1.25, "20から100まで、同じレベルの敵を倒すのに要る回数が、ほぼ同じ %s" % [hits.map(func(x: float) -> String: return "%.1f" % x)])
	check(lives.max() / lives.min() < 1.25, "20から100まで、耐えられる回数が、ほぼ同じ %s" % [lives.map(func(x: float) -> String: return "%.1f" % x)])
	var r100: Vector2i = main.layout.get_enemy_level_range_at(Vector2(200, 200))
	check(r100 == Vector2i(81, 84), "レベル100の時も、場所の強さの順は残る %s" % r100)
	print("[3] 難易度、裁判長、闘技場")
	h.ws.d["depth_open"] = 3
	ps.level = 60
	h.deep.set_depth(2)
	check(foe(at).enemy_level == 60, "難易度を上げると、敵は主人公と同じレベル")
	h.deep.set_depth(0)
	ps.level = 20
	var hp20: int = h.again.arena.hp_of(90)
	ps.level = 100
	check(h.again.arena.hp_of(90) > hp20 * 4, "闘技場の相手も強くなる (%d→%d)" % [hp20, h.again.arena.hp_of(90)])
	h.court.start()
	check(h.court.max_hp > 120000 and h.court.attack > 100, "裁判長も強くなる (HP%d 攻撃%d)" % [h.court.max_hp, h.court.attack])
	h.court.stop(false)
	await start("new")
	print("[4] 強化の点と、転生")
	ps.level = 19
	ps.add_exp(ps.get_exp_to_next())
	var TREE := load("res://scripts/systems/skill_tree_system.gd")
	check(R.points(ps) == 0 and TREE.get_total_points_for_level(20) == 19 and TREE.get_total_points_for_level(60) == 19, "技の樹の点は、レベル20でそろう")
	while int(ps.level) < 60:
		ps.add_exp(ps.get_exp_to_next())
	check(R.points(ps) == 10 and R.put(ps, "core_01", 10), "20を超えると、4レベルごとに強化の点 (%d)" % R.points(ps))
	h.ws.d["depth_open"] = 3
	check(h.again.rebirth() and int(ps.level) == 1 and R.points(ps) == 13 and int(ps.cores["core_01"]) == 10, "転生しても、強化の点は減らない")
	ps.add_exp(10)
	check(int(ps.exp) == 30, "前のレベルまでは、経験値3倍")
	h.save("t")
	await start("continue")
	check(int(ps.best_level) == 60 and R.points(ps) == 13, "続きからでも残る")
	ps.level = 60
	ps.exp = 0
	ps.add_exp(10)
	check(int(ps.exp) == 10, "追いついたら、元の倍率")
	var old: Dictionary = ps.to_dict()
	old.erase("best_level")
	old["level"] = 20
	old["rebirths"] = 0
	old["exp"] = 0
	ps.from_dict(old)
	check(int(ps.best_level) == 20 and int(ps.max_level) == 100 and ps.add_exp(50) == 0 and int(ps.exp) == 50, "レベル20で止まっていた記録も、続きから上がる")
	return true
