extends "res://tests/verify_touch.gd"
## 技の入れ替えと、2つの型の切り替えを確かめる。

var KIT: GDScript


func foes(n: int, dist: float) -> Array:
	h.hazards.clear()
	main.spawner.clear_all()
	await frames(2)
	var es: Array = await spawn("parlor_01", n, dist)
	for e in es:
		e.max_hp = 1000000
		e.current_hp = 1000000
		e.hold_attack = 999.0
	pl.current_hp = pl.max_hp
	pl.gauge = 0.0
	pl._invuln_timer = 0.0
	pl.skill_cooldowns.clear()
	pl.kit_cds.clear()
	pl._swap_t = 0.0
	pl._swap_cd = 0.0
	return es


func use(id: String) -> bool:
	var s: Dictionary = KIT.by_id(id)
	var sid := "skill_0%d" % int(s["slot"])
	KIT.put(ps, KIT.on(ps), int(s["slot"]), id)
	pl.skill_cooldowns.erase(sid)
	return pl.use_skill(sid)


func lost(es: Array) -> int:
	var n := 0
	for e in es:
		n += e.max_hp - e.current_hp
	return n


func hurt_n(es: Array) -> int:
	return es.filter(func(e: Node2D) -> bool: return e.current_hp < e.max_hp).size()


func run() -> Variant:
	KIT = load("res://scripts/systems/kit.gd")
	await start("new")
	await skip_talk()
	print("[1] 覚える、選ぶ")
	check(ps.kit_got.is_empty() and main.hud.kit_on == -1, "最初は、元の技だけ。型のボタンは出ない")
	var before: Dictionary = load("res://scripts/systems/job.gd").skill(ps, "skill_01")
	var got := []
	while ps.level < 16:
		ps.add_exp(100000)
	await frames(2)
	check(KIT.all().size() == 16 and ps.kit_got.size() == 16, "レベル16で、16種類を全部覚える(%d)" % ps.kit_got.size())
	for i in range(1, 5):
		got.append(KIT.in_slot(i).size())
	check(got == [4, 4, 4, 4], "どの枠にも、4種類ずつある")
	check(load("res://scripts/systems/job.gd").skill(ps, "skill_01") == before, "覚えても、型1の元の技は変わらない")
	check(main.hud.kit_on == 0 and KIT.has_two(ps), "型2に、覚えた技が入り、切り替えのボタンが出る")
	check(not KIT.put(ps, 0, 1, "vacuum"), "違う枠の技は、入れられない")
	h.pages.menu()
	await frames(3)
	h.deep.pages.kit()
	await frames(3)
	h.deep.pages._pick_kit(2)
	await frames(3)
	check(h.panel.is_open(), "技を選ぶ画面が開く")
	h.panel.close()
	check(h.deep.put_kit(0, 2, "clap") and KIT.current(ps, "skill_02")["id"] == "clap", "型1の「まとめて」を替えられる")
	h.deep.put_kit(0, 2, "")
	print("[2] 型の切り替え")
	main.teleport_to_world_pos(Vector2(9000, 3000))
	await frames(20)
	var es: Array = await foes(1, 70.0)
	pl.use_skill("skill_01")
	await frames(20)
	var cd: float = pl.skill_cooldowns["skill_01"]
	await tap(main.hud._kit_center)
	await frames(2)
	check(KIT.on(ps) == 1 and main.hud.kit_on == 1, "「型」のボタンを指で押すと、型2になる")
	check(float(pl.skill_cooldowns.get("skill_01", 0.0)) <= 0.0, "型2の技は、すぐ使える")
	check(not pl.swap_kit(), "続けては切り替えられない")
	await seconds(1.4)
	check(pl.swap_kit() and absf(float(pl.skill_cooldowns["skill_01"]) - (cd - 1.4)) < 0.25, "しまっていた技の待ち時間も、進んでいる")
	es = await foes(1, 70.0)
	seed(5)
	pl._swap_t = 0.0
	use("opener")
	var plain := lost(es)
	es = await foes(1, 70.0)
	seed(5)
	pl._swap_t = 2.0
	use("opener")
	check(absf(float(lost(es)) / float(plain) - 1.25) < 0.08, "切り替えた直後の最初の技は、1.25倍(%.2f)" % (float(lost(es)) / float(plain)))
	check(pl._swap_t == 0.0, "強くなるのは、1つだけ")
	print("[3] 技の動き")
	es = await foes(3, 250.0)
	use("chair")
	await frames(30)
	check(hurt_n(es) >= 1, "投げ椅子: 離れた敵に当たる")
	es = await foes(1, 90.0)
	es[0]._start_windup(Vector2.LEFT)
	use("opener")
	check(es[0].state == es[0].State.RECOVER and lost(es) > plain * 1.8, "栓抜き: 合図の間は大きく効き、くずす")
	es = await foes(2, 120.0)
	use("stamp")
	await frames(60)
	var soon := lost(es)
	await frames(45)
	check(soon == 0 and lost(es) > 0, "消印: 1.5秒後に落ちる")
	es = await foes(1, 70.0)
	use("rapid")
	await frames(60)
	check(es[0].hits_taken == 8, "つるべ打ち: 8回当たる(%d)" % es[0].hits_taken)
	es = await foes(5, 240.0)
	var wide := 0.0
	for e in es:
		wide = maxf(wide, e.global_position.distance_to(es[0].global_position))
	use("vacuum")
	await frames(50)
	var tight := 0.0
	for e in es:
		tight = maxf(tight, e.global_position.distance_to(es[0].global_position))
	await frames(12)
	check(tight < wide * 0.6 and hurt_n(es) >= 3, "掃除機: 集めて打つ(広がり %d から %d、%d体)" % [wide, tight, hurt_n(es)])
	es = await foes(5, 200.0)
	use("clap")
	check(hurt_n(es) == 5, "雷の拍手: 5体に渡る")
	es = await foes(2, 200.0)
	use("trap")
	await frames(6)
	for i in range(240):
		await process_frame
		if hurt_n(es) > 0:
			break
	check(hurt_n(es) > 0 and pl.kit.things.is_empty(), "床の落とし穴: 敵が踏むと打つ")
	es = await foes(3, 90.0)
	use("umbrella")
	await frames(3)
	pl.take_damage(50)
	check(pl.current_hp == pl.max_hp and hurt_n(es) == 3, "傘を開く: 受け止めて、打ち返す")
	es = await foes(1, 330.0)
	var d0 := pl.global_position.distance_to(es[0].global_position)
	use("pendulum")
	await frames(14)
	check(pl.global_position.distance_to(es[0].global_position) < 130.0 and d0 > 200.0 and lost(es) > 0, "振り子: 敵の所まで飛ぶ")
	es = await foes(2, 130.0)
	pl.facing = (es[0].global_position - pl.global_position).normalized()
	use("slide")
	await frames(20)
	check(es.any(func(e: Node2D) -> bool: return e.is_stunned()), "滑り床: 上の敵が転ぶ")
	es = await foes(3, 120.0)
	use("decoy")
	await frames(3)
	var fooled: bool = es.all(func(e: Node2D) -> bool: return e.player_ref != pl)
	await frames(210)
	check(fooled and hurt_n(es) > 0 and es.all(func(e: Node2D) -> bool: return e.player_ref == pl), "身代わりの外套: 敵がねらい、最後にはじけ、元に戻る")
	es = await foes(3, 260.0)
	var from: Vector2 = pl.global_position
	use("swap")
	check(pl.global_position.distance_to(from) > 150.0 and es.any(func(e: Node2D) -> bool: return e.global_position.distance_to(from) < 40.0), "入れ替わり: 敵と場所が替わる")
	es = await foes(1, 70.0)
	use("light")
	check(absf(pl.kit.power() - 1.35) < 0.01 and absf(pl.kit.hurt() - 1.2) < 0.01, "借りた明かり: 与えるのも受けるのも増える")
	es = await foes(0, 70.0)
	pl.current_hp = pl.max_hp / 2
	use("stool")
	await seconds(4.0)
	var up := 100.0 * float(pl.current_hp - pl.max_hp / 2) / float(pl.max_hp)
	check(up > 13.0 and up < 26.0, "ひと休みの椅子: そばで回復する(4秒で%.1f%%)" % up)
	await foes(0, 70.0)
	pl.skill_cooldowns["skill_01"] = 9.0
	use("warm")
	check(float(pl.skill_cooldowns["skill_01"]) < 4.2 and pl.gauge >= 12.0, "温め直し: 待ち時間が5秒縮む")
	await foes(0, 70.0)
	use("abacus")
	pl._invuln_timer = 0.0
	pl.take_damage(10)
	check(pl.current_hp == pl.max_hp and pl.kit.shield < pl.kit.shield_max, "そろばん: 珠が代わりに受ける")
	print("[4] 記録")
	h.deep.put_kit(0, 1, "stamp")
	h.save("test")
	await start("continue")
	check(ps.kit_got.size() == 16 and KIT.data(ps)["sets"][0][0] == "stamp", "閉じて開いても、覚えた技と型が残る")
	check(KIT.clean({"swordsman": {"on": 7, "sets": [["vacuum", "x"], 3]}})["swordsman"]["sets"] == [["", "", "", ""], ["", "", "", ""]], "こわれた記録は、元の技に戻す")
	return true
