extends SceneTree
## 段階1（前半）の自動検証スクリプト。
## 起動・主人公・4技・回転斬りで通勤浴槽の群れ一掃・同時攻撃3体上限・弱点1.5倍・50体討伐・復活を確かめる。

var _errors: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[OK] ", msg)
	else:
		_errors.append(msg)
		push_error("[FAIL] " + msg)


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var game_data := root.get_node("GameData")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_check(main_scene != null, "main.tscn を読み込める")
	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame

	var player = main.player
	var spawner = main.spawner
	_check(player != null and spawner != null, "主人公と敵スポーナーが生成される")
	_check(game_data.app_title == "逆さ葬のアリス", "題名を balance.json から読み込んでいる")

	# 1. 回転斬り1回でレベル1の通勤浴槽の群れ(6体)をまとめて倒せる
	spawner.clear_all()
	var bathtub_data: Dictionary = game_data.enemies_by_id["parlor_01"]
	var spawned: int = spawner.spawn_specific_group(bathtub_data, player.global_position + Vector2(60, 0), 6)
	_check(spawned == 6, "通勤浴槽の群れ6体を配置できた")
	await physics_frame
	var used: bool = player.use_skill("skill_02")
	_check(used, "回転斬り(skill_02)を発動できた")
	_check(main.kill_count == 6, "回転斬り1回で通勤浴槽6体をまとめて倒せた (実測=%d)" % main.kill_count)

	# 2. 他の技（強斬り・突進・回復）が発動しクールダウンに入る
	player.take_damage(40)
	var hp_after_hit: int = player.current_hp
	_check(hp_after_hit == 60, "被弾でHPが正しく減る (%d)" % hp_after_hit)
	_check(player.use_skill("skill_04"), "回復(skill_04)を発動できた")
	_check(player.current_hp == 90, "回復でHP+30になる (%d)" % player.current_hp)
	_check(player.use_skill("skill_01"), "強斬り(skill_01)を発動できた")
	_check(player.use_skill("skill_03"), "突進(skill_03)を発動できた")
	_check(not player.use_skill("skill_02"), "再使用待ち中は技を連続発動できない")

	# 3. 同時攻撃上限が3体を超えない
	spawner.clear_all()
	spawner.spawn_specific_group(bathtub_data, player.global_position + Vector2(40, 0), 8)
	var enemies: Array = spawner.get_active_enemies()
	var claimed := 0
	for e in enemies:
		if spawner.try_claim_attack_slot(e):
			claimed += 1
	_check(claimed == int(game_data.balance["spawn"]["max_attackers"]), "同時攻撃枠は、決めた数まで (実測=%d)" % claimed)

	# 4. 弱点（「隙」状態の敵に攻撃）でダメージが1.5倍になる
	spawner.clear_all()
	var phone_data: Dictionary = game_data.enemies_by_id["parlor_02"]
	spawner.spawn_specific_group(phone_data, player.global_position + Vector2(40, 0), 1)
	var phone = spawner.get_active_enemies()[0]
	phone.state = phone.State.RECOVER
	var hp_before: int = phone.current_hp
	player.crit_chance = 0.0
	player.perform_basic_attack()
	var dmg_dealt: int = hp_before - phone.current_hp
	_check(dmg_dealt == 15, "弱点「隙」で1.5倍ダメージになる (10 * 1.5 = 15, 実測=%d)" % dmg_dealt)

	# 5. 50体討伐メッセージと続行
	for _i in range(44):
		main._on_enemy_defeated("parlor_01", Vector2.ZERO)
	_check(main.kill_count == 50 and main._fifty_announced, "50体討伐で「お手入れが完了いたしました」が発動し続行できる")

	# 6. 倒れても2秒後に全回復して復活（失うものなし）
	var kills_before_death: int = main.kill_count
	player._invuln_timer = 0.0
	player.take_damage(999)
	_check(player.is_dead, "HP0で死亡状態になる")
	player._respawn_timer = 0.01
	await physics_frame
	_check(not player.is_dead and player.current_hp == player.max_hp, "復活時に全回復する")
	_check(main.kill_count == kills_before_death, "倒れても討伐数など何も失われない")

	main.queue_free()
	await process_frame

	if _errors.is_empty():
		print("=== PART 1 VERIFICATION PASSED ===")
		quit(0)
	else:
		print("=== PART 1 VERIFICATION FAILED: %d errors ===" % _errors.size())
		quit(1)
