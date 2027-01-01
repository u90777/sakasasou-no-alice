extends "res://tests/verify_touch.gd"
## 戦いの動き(連続攻撃、回避、くずし、大技、追い打ち、班長)、画面のボタン、題名の意味、お知らせの整理を確かめる。



func run() -> Variant:
	await start("new")
	await _town_ui()
	await _alice()
	await _notes()
	main.teleport_to_world_pos(Vector2(9000, 3000))
	await frames(20)
	await _combo()
	await _roll_and_break()
	await _flow()
	await _ult()
	await _foes()
	await _tough()
	await _dense()
	await _hold_only()
	await _town_edge()
	return true


func foes(n: int, dist: float, hp: int = 100000) -> Array:
	main.spawner.clear_all()
	await frames(2)
	var es: Array = await spawn("parlor_01", n, dist)
	for e in es:
		e.max_hp = hp
		e.current_hp = hp
	return es


func ready_player() -> void:
	pl.current_hp = pl.max_hp
	pl._attack_timer = 0.0
	pl._roll_cd = 0.0
	pl._roll_t = 0.0
	pl._invuln_timer = 0.0
	pl.combo_step = 0


func _town_ui() -> void:
	print("[1] 画面")
	main.teleport_to_world_pos(Vector2(0, -20))
	await frames(20)
	check(main.hud.context == "調べる", "受付の前では、攻撃のボタンが「調べる」になる")
	await touch(main.hud._attack_center, true)
	await frames(3)
	check(h.panel.is_open() or h.dialogue.is_open(), "「調べる」を指で押すと、受付の画面が開く")
	await touch(main.hud._attack_center, false)
	h.panel.close()
	h.dialogue.close()
	await frames(3)
	await tap(mid(main.hud._pause_btn))
	await frames(3)
	var tiles: Array = h.panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.has_meta("tile"))
	var vis := root.get_visible_rect()
	check(tiles.size() >= 20 and tiles.all(func(b: Button) -> bool: return vis.encloses(b.get_global_rect())), "メニューの絵のボタン%d個が、全部画面の中に収まる" % tiles.size())
	check(tiles.all(func(b: Button) -> bool: return b.size.x >= 80.0 and b.size.y >= 80.0), "メニューのボタンは、指で押せる大きさがある")
	h.panel.close()
	var weak := gear("普通", 1)
	var good := gear("希少", 12)
	for g in [weak, good]:
		g["slot"] = "武器"
		g["base_stat"] = "attack"
	weak["base_value"] = 1
	good["base_value"] = 60
	ps.add_gear(weak)
	ps.add_gear(good)
	check(h.BEST.has_better(ps), "持ち物に、今より強い装備があるとわかる")
	h.BEST.wear_best(ps)
	check(int(ps.equipment["武器"].get("uid", -1)) == int(good["uid"]) and not h.BEST.has_better(ps), "「おすすめ」で、いちばん強い武器を着ける")


func _alice() -> void:
	print("[2] 逆さ葬とアリス")
	var A: RefCounted = h.alice
	h.ws.d["story"].erase("prologue")
	A.prologue()
	check(A.ui.is_open() and paused, "始まりの場面が開き、ゲームが止まる")
	var all := ""
	for s in A.ui.slides():
		all += String(s["text"])
	check("アリス" in all and "逆さ葬" in all and "葬る" in all, "アリスがだれか、逆さ葬が何かを、始まりの場面で言う")
	await rest()
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(A.ui._i == 1, "端末の「戻る」でも進む")
	await tap(mid(A.ui._skip_btn))
	check(not A.ui.is_open() and not paused and not A.needs_prologue(), "「飛ばす」で終わり、次からは出ない")
	check(A.returned() == 0 and is_equal_approx(pl.gauge_k, 1.0), "まだ、花は咲いていない")
	for i in 15:
		h.ws.d["kills"][A._list[i]] = 1
	A.refresh()
	check(A.returned() == 15 and A.unread() == 2 and is_equal_approx(pl.gauge_k, 1.1), "15種類を返すと、花が15咲き、話が2つ読め、大技のたまる早さが10%上がる")
	A.book()
	await frames(3)
	check(h.panel.is_open(), "帳面が開く")
	h.panel.close()
	h.ws.d["kills"].clear()
	A.refresh()
	check(h.TOWN.STATIONS.any(func(s: Dictionary) -> bool: return String(s["id"]) == "flowers"), "受付の街に、花畑がある")


func _notes() -> void:
	print("[3] お知らせ")
	SETTINGS.store("notes", 0)
	main.hud._toast_panel.visible = false
	main.hud._banner_panel.visible = false
	h.events.broadcast("cast_10")
	main.hud.whisper("試し")
	check(not main.hud._toast_panel.visible and not main.hud._banner_panel.visible, "館内放送などのお知らせは、出ない")
	SETTINGS.store("notes", 1)
	main.hud.whisper("試し")
	check(main.hud._toast_panel.visible, "設定で「全部出す」にすると、出る")
	SETTINGS.store("notes", 0)
	main.hud.show_banner("長いお知らせの文です。長いお知らせの文です。長いお知らせの文です。\n二行目です", 1.0)
	await frames(3)
	check(main.hud._banner_panel.size.y < 130.0, "お知らせの枠が、画面をふさがない (高さ%.0f)" % main.hud._banner_panel.size.y)


func _combo() -> void:
	print("[4] 連続攻撃")
	var es := await foes(1, 150.0)
	ready_player()
	var x0: float = pl.global_position.x
	pl.touch_attack_held = true
	var hp: int = es[0].current_hp
	var hits := []
	for i in 150:
		await physics_frame
		if es[0].current_hp < hp:
			hits.append(hp - es[0].current_hp)
			hp = es[0].current_hp
	pl.touch_attack_held = false
	check(pl.global_position.x > x0 + 20.0, "少し離れた敵には、踏み込んで斬る (%.0f)" % (pl.global_position.x - x0))
	check(hits.size() >= 5 and hits.max() >= hits.min() * 1.4, "3回目の一撃が重い %s" % [hits])


func _roll_and_break() -> void:
	print("[5] 回避とくずし")
	var es := await foes(1, 90.0)
	es[0].hold_attack = 99.0
	ready_player()
	pl.gauge = 0.0
	var p0: Vector2 = pl.global_position
	await tap(main.hud._roll_center)
	var hp: int = pl.current_hp
	pl.take_damage(20)
	check(pl.current_hp == hp, "回避のボタンでかわしている間は、当たらない")
	check(main.foe_time() < 0.5 and pl.gauge >= 19.0, "ぎりぎりでかわすと、敵がゆっくりになり、大技がたまる (%.0f%%)" % pl.gauge)
	await frames(20)
	check(pl.global_position.distance_to(p0) > 80.0, "回避で、すばやく動く (%.0f)" % pl.global_position.distance_to(p0))
	await seconds(1.6)
	check(is_equal_approx(main.foe_time(), 1.0), "敵の速さが、元に戻る")
	ready_player()
	pl.take_damage(5)
	check(pl.current_hp < pl.max_hp, "かわしていない時は、当たる")
	es = await foes(1, 70.0)
	es[0].state = es[0].State.WINDUP
	es[0]._state_timer = 5.0
	check(es[0].try_break() and es[0].state == es[0].State.RECOVER, "攻撃の構えをくずすと、敵がよろける")
	check(not es[0].try_break(), "構えていない敵は、くずれない")


func _flow() -> void:
	print("[5b] 流れるように動く")
	# 早めにちょんと押しても、次に斬れる時に出る
	var es := await foes(1, 80.0)
	es[0].hold_attack = 99.0
	ready_player()
	pl._attack_timer = 0.15
	var hp: int = es[0].current_hp
	await tap(main.hud._attack_center)
	await frames(14)
	check(es[0].current_hp < hp, "早めに押した攻撃も、消えずに出る")
	# 回避の戻り
	ready_player()
	pl._roll_cd = 0.45
	pl.skill_cooldowns["skill_01"] = 3.0
	pl.perform_basic_attack()
	await frames(6)
	check(pl._roll_cd <= 0.1 and pl.skill_cooldowns["skill_01"] < 2.8, "当てると、回避がすぐ使え、技の待ち時間も縮む")
	# 突き抜け斬り
	es = await foes(1, 170.0)
	es[0].hold_attack = 99.0
	ready_player()
	await frames(2)
	var side: float = signf(es[0].global_position.x - pl.global_position.x)
	hp = es[0].current_hp
	var n0: int = pl.pierces_done
	pl._after_roll = 0.15
	pl.tap_attack()
	await frames(14)
	check(pl.pierces_done == n0 + 1 and es[0].current_hp < hp, "回避のすぐ後の攻撃で、突き抜けて斬る")
	check(signf(es[0].global_position.x - pl.global_position.x) == -side, "敵の反対側へ抜ける")
	# 弾き
	es = await foes(1, 70.0)
	ready_player()
	pl.facing = (es[0].global_position - pl.global_position).normalized()
	es[0].state = es[0].State.ATTACK
	es[0]._state_timer = 0.3
	pl._swing_t = 0.08
	pl._clash_cd = 0.0
	hp = pl.current_hp
	pl.take_damage(30)
	check(pl.current_hp == hp and es[0].state == es[0].State.RECOVER, "敵の攻撃に剣を合わせると、弾いて、相手がよろける")
	pl._invuln_timer = 0.0
	es[0].state = es[0].State.ATTACK
	pl._swing_t = 0.08
	pl.take_damage(30)
	check(pl.current_hp < hp, "弾きは、続けては出ない")
	pl.take_damage(30)
	var after: int = pl.current_hp
	await seconds(0.5)
	pl.take_damage(30)
	check(pl.current_hp == after, "攻撃を受けた後は、しばらく続けて受けない")
	# 飛びかかり
	main.spawner.note_fight()
	es = await foes(1, 250.0)
	es[0].state = es[0].State.CHASE
	es[0]._pounce_wait = 0.0
	es[0]._cooldown_timer = 0.0
	var d0: float = es[0].global_position.distance_to(pl.global_position)
	await frames(18)
	check(d0 - es[0].global_position.distance_to(pl.global_position) > 70.0, "敵が、一気に飛び込んでくる (%.0f)" % (d0 - es[0].global_position.distance_to(pl.global_position)))


func _tough() -> void:
	print("[8] 手ごわい動き")
	# 殴り続けても、敵の攻撃は止まらない
	h.set_party("kado", false)
	await frames(3)
	var es := await foes(1, 90.0)
	ready_player()
	var got := {"hurt": 0, "attack": 0, "broke": 0}
	var cb := func(k: String) -> void:
		if k == "hurt":
			got["hurt"] += 1
	pl.acted.connect(cb)
	pl.touch_attack_held = true
	var was := -1
	for i in 60 * 16:   # 弾きの運で揺れるので、長めに見る
		await process_frame
		pl.current_hp = pl.max_hp
		if es[0].state != was:
			was = es[0].state
			got["attack"] += 1 if was == es[0].State.ATTACK else 0
	pl.touch_attack_held = false
	pl.acted.disconnect(cb)
	check(got["attack"] >= 6 and got["hurt"] >= 4, "殴り続けても、敵は攻撃し返してくる (16秒で攻撃%d回、当たり%d回)" % [got["attack"], got["hurt"]])
	es = await foes(1, 70.0)
	es[0].state = es[0].State.WINDUP
	es[0]._state_timer = 5.0
	pl._apply_damage_to_enemy(es[0], 1.5, false, true, true, false, 430.0)
	es[0].pop(46.0, 0.34)
	check(es[0].state == es[0].State.WINDUP and es[0]._air_t <= 0.0, "3回目の攻撃では、構えはくずれず、浮きもしない")
	pl._apply_damage_to_enemy(es[0], 2.5, true, true, false, false, 240.0)
	check(es[0].state == es[0].State.RECOVER, "強い技なら、くずせる")
	es[0].state = es[0].State.WINDUP
	check(not es[0].try_break(), "一度くずした敵は、しばらくは、くずれない")
	pl._since_tap = 9.0
	pl.tap_attack()
	var calm: bool = pl._calm
	pl.tap_attack()
	check(calm and not pl._calm, "連打では弾けない。間をあけて押した時だけ弾ける")
	es = await foes(3, 200.0)
	es[0].make_chief()
	es[0].state = es[0].State.CHASE
	main.hazards.clear()
	es[0].MOV.leap(es[0])
	check(main.hazards.drops.size() == 1 and is_equal_approx(main.hazards.drops[0]["r"], 92.0), "班長が跳ぶと、落ちる場所が先に見える")
	await seconds(0.4)
	check(es[0].visual.lift > 60.0, "班長が、高く跳ぶ (%.0f)" % es[0].visual.lift)
	await seconds(0.6)
	check(es[0].state == es[0].State.RECOVER and main.hazards.waves.size() + main.hazards.drops.size() >= 1, "落ちた所から、輪が広がる")
	main.hazards.clear()
	es[0].MOV.leap(es[0])
	es[0].take_damage(99999999, Vector2.ZERO, false, false)
	check(main.hazards.drops.is_empty(), "跳んでいる途中で倒すと、落ちる予告も消える")


func _dense() -> void:
	print("[9] 途切れない戦い")
	main.teleport_to_world_pos(Vector2(9000, 3000))
	main.spawner.clear_all()
	main.spawner.auto_thin = false
	main.spawner._fight_t = 0.0
	main.spawner.natural = true
	await seconds(4.0)
	var n: int = main.spawner.get_active_count()
	check(n >= 12 and n <= 20, "まわりの敵は、20体まで (%d体)" % n)
	check(not main.spawner._pool.any(func(e: Node2D) -> bool: return e.hunting), "戦っていない時は、集まってこない")
	pl._invuln_timer = 99.0
	main.spawner.note_fight()
	await seconds(3.0)
	var near: int = main.get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(pl.global_position) < 520.0).size()
	check(near >= 3, "戦い始めると、次の敵が走って集まってくる (%d体)" % near)
	main.spawner._fight_t = 0.0
	await seconds(0.7)
	check(not main.spawner._pool.any(func(e: Node2D) -> bool: return e.hunting), "戦うのをやめると、集まらなくなる")
	main.spawner.natural = false
	main.spawner.clear_all()
	# 戦いたくない時は、歩いて離れられる
	var e: Node2D = (await foes(1, 300.0))[0]
	main.spawner._fight_t = 0.0
	main.spawner._after_t = 0.0
	e.state = e.State.WANDER
	await seconds(0.5)
	check(e.state == e.State.WANDER, "攻撃していない時は、300px先の敵は気づかない")
	pl.acted.emit("attack")
	await seconds(0.3)
	check(e.state != e.State.WANDER, "攻撃を始めると、同じ敵が向かってくる")
	main.spawner._fight_t = 0.0
	e.global_position = pl.global_position + Vector2(150, 0)
	e.state = e.State.CHASE
	var out := 0.0
	pl.touch_move_vec = (pl.global_position - e.global_position).normalized()
	while out < 8.0 and not (e.state in [e.State.RETURN, e.State.WANDER]):
		await process_frame
		out += 1.0 / 60.0
	check(out < 4.0, "攻撃をやめて歩いて離れると、追うのをやめる (%.1f秒)" % out)
	pl.acted.emit("attack")
	await seconds(0.3)
	check(not (e.state in [e.State.RETURN, e.State.WANDER]), "攻撃を再開すると、離れた敵もすぐ戻ってくる")
	e.state = e.State.RETURN
	e.take_damage(1, Vector2.ZERO, false, false)
	check(not (e.state in [e.State.RETURN, e.State.WANDER]), "離れた敵も、攻撃されたら向かってくる")
	pl.touch_move_vec = Vector2.ZERO
	main.spawner.clear_all()


func _ult() -> void:
	print("[6] 大技「逆さ葬」")
	var es := await foes(5, 120.0)
	ready_player()
	pl.gauge = 50.0
	check(not pl.use_ult(), "たまるまでは、使えない")
	pl.gauge = 100.0
	await tap(main.hud._ult_center)
	check(pl.gauge < 5.0, "ボタンを押すと、大技が出る")
	await frames(10)
	check(es.all(func(e: Node2D) -> bool: return e.visual.lift > 20.0), "まわりの敵が、全部浮く")
	await seconds(1.0)
	check(es.all(func(e: Node2D) -> bool: return e.current_hp < e.max_hp), "落ちた時に、全部に当たる")


func _foes() -> void:
	print("[7] 敵と仲間")
	var es := await foes(5, 300.0)
	var before: int = es[0].max_hp
	es[0].make_chief()
	check(es[0].is_chief() and es[0].max_hp > before * 4 and es[0].visual.size_k > 1.2, "班長は、体が大きく、手ごわい")
	es[1].trk["big_kind"] = "boss"
	for i in 100:
		es[1].take_damage(1, Vector2.ZERO, false, false)
	check(es[1].is_stunned(), "主は、攻撃を続けると体勢をくずす")
	es = await foes(1, 90.0)
	es[0].take_damage(9999999, Vector2.ZERO, false, false)
	await frames(20)
	check(es[0].state == es[0].State.DYING and absf(es[0].visual._sprite.rotation) > 2.5, "倒した物は、逆さになって上へ返る")
	await seconds(1.0)
	h.set_party("kado", true)
	await frames(5)
	es = await foes(1, 90.0)
	ready_player()
	pl.touch_attack_held = true
	await seconds(3.0)
	pl.touch_attack_held = false
	check(h.companions[0].follows_done > 0, "3回目の攻撃に、仲間が追い打ちする (%d回)" % h.companions[0].follows_done)


## 長押しだけでは勝てない。技や突き抜け斬りなら、構えた敵にもそのまま効く
func _hold_only() -> void:
	print("[10] 長押しだけでは勝てない")
	var es := await foes(2, 70.0)
	ready_player()
	pl.crit_chance = 0.0
	pl.sure_crits = 0
	pl.target = es[0]
	for e in es:
		e.hold_attack = 99.0
	var hit := func(e: Node2D, skill: bool, dash: bool) -> int:
		var hp: int = e.current_hp
		pl._apply_damage_to_enemy(e, 1.0, skill, false, false, dash, 0.0)
		return hp - e.current_hp
	es[0].weakness_tag = ""
	es[1].weakness_tag = ""
	es[0].state = es[0].State.CHASE
	var base: int = hit.call(es[0], false, false)
	var side: int = hit.call(es[1], false, false)
	es[0].state = es[0].State.WINDUP
	es[0]._state_timer = 5.0
	var guard: int = hit.call(es[0], false, false)
	var skill: int = hit.call(es[0], true, false)
	var dash: int = hit.call(es[0], false, true)
	check(side < base and guard < base * 0.4, "まわりの敵と、構えた敵には、普通の攻撃が効きにくい (狙った敵%d、まわり%d、構えた敵%d)" % [base, side, guard])
	check(skill >= base * 0.9 and dash >= base * 0.9, "技と突き抜け斬りは、構えた敵にもそのまま効く (%d、%d)" % [skill, dash])
	pl.reload_stats(true)
	# 同じ75秒を、長押しだけと、回避と技ありで比べる
	var a: Array = await _bout(false)
	var b: Array = await _bout(true)
	for i in 4:
		var x: Array = await _bout(i % 2 == 1)
		for j in 2:
			(b if i % 2 == 1 else a)[j] += x[j]
	check(int(a[1]) >= int(b[1]) * 3 + 3, "長押しだけだと、たくさん攻撃を受ける (受けた割合 %d%% と %d%%)" % [a[1], b[1]])
	main.spawner.clear_all()
	main.spawner.spawn_specific_group(GD.enemies_by_id["parlor_01"], pl.global_position + Vector2(70, 0), 1, 8)
	var tub: Node2D = main.get_active_enemies()[0]
	check(tub.max_hp >= 130, "レベル8の通勤浴槽の体力 %d(前は49)" % tub.max_hp)
	check(int(b[0]) >= int(a[0]) * 1.4, "回避と技を使うと、ずっと早く倒せる (%d体と%d体)" % [b[0], a[0]])


func _bout(smart: bool) -> Array:
	main.spawner.clear_all()
	main.teleport_to_world_pos(Vector2(9000, 3000))
	ps.level = 5   # 前の確認で上がったレベルに左右されないように、そろえる
	ps.exp = 0
	pl.reload_stats(true)
	ready_player()
	main.spawner.natural = true
	var k0: int = main.kill_count
	var lost := 0
	for i in 60 * 25:
		var n: Node2D = pl._find_nearest_enemy(main.get_active_enemies(), 3000.0)
		if n != null:
			var d: Vector2 = n.global_position - pl.global_position
			pl.touch_move_vec = steer(d.normalized() if d.length() > 70.0 else Vector2.ZERO)
			pl.touch_attack_held = d.length() < 150.0
			if smart:
				for s in ["skill_02", "skill_01", "skill_03"]:
					if d.length() < 130.0 and float(pl.skill_cooldowns[s]) <= 0.0:
						pl.use_skill(s)
						break
				for q in main.get_active_enemies():
					if q.state == q.State.WINDUP and q._state_timer < 0.12 and q.global_position.distance_to(pl.global_position) < float(q.attack_range) + 40.0:
						pl.roll()
						break
				if pl.gauge >= 100.0:
					pl.use_ult()
		await process_frame
		lost += pl.max_hp - pl.current_hp
		pl.current_hp = pl.max_hp
	pl.touch_move_vec = Vector2.ZERO
	pl.touch_attack_held = false
	main.spawner.natural = false
	main.spawner.clear_all()
	return [main.kill_count - k0, lost * 100 / pl.max_hp]


## 街の中には、敵も攻撃も入らない
func _town_edge() -> void:
	print("[11] 街の境目")
	var TOWN: GDScript = h.TOWN
	for r: Rect2 in [TOWN.rects()[0], TOWN.rects()[1]]:
		main.spawner.clear_all()
		main.teleport_to_world_pos(Vector2(r.end.x + 160.0, r.get_center().y))
		await frames(4)
		var es: Array = await spawn("parlor_01", 6, 260.0)
		for e in es:
			e.max_hp = 100000
			e.current_hp = 100000
			e.state = e.State.CHASE
			e.hunting = true
		pl._invuln_timer = 99.0
		var worst := 0
		# 街の外で追われてから、街を横切って反対側へ抜ける
		for i in 60 * 9:
			pl.touch_move_vec = Vector2(-1, 0) if i > 60 else Vector2.ZERO
			if i == 200:
				es[0].push_away(es[0].global_position + Vector2(200, 0), 1500.0)
			await physics_frame
			await process_frame
			for e in main.get_active_enemies():
				if TOWN.at(e.global_position + main.world_origin) != "":
					worst += 1
		pl.touch_move_vec = Vector2.ZERO
		check(worst == 0, "追いかけてきた敵も、飛ばされた敵も、街に入らない (入った回数%d)" % worst)
	main.teleport_to_world_pos(TOWN.spawn_point(TOWN.MAIN_ID))
	await frames(4)
	pl._invuln_timer = 0.0
	var hp: int = pl.current_hp
	pl.take_damage(50)
	check(pl.current_hp == hp, "街の中では、外からの攻撃も当たらない")
	main.spawner.clear_all()
