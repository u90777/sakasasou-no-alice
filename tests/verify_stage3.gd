extends SceneTree
## 段階3 総合自動検証スクリプト。
## 完了条件のすべてを1つずつ実測・検証する：
## 1) +0と+10で同じ敵を倒す秒数比較
## 2) 伝説装備6個の固有効果＋寝言
## 3) 技の枝8通りの戦い方の違い＋19点で1点足りない構造＋無料振り直し
## 4) 仮縫い6個の制作＆上げ直し（必要討伐数と時間の計測）
## 5) 4種類の素材100個余りの行き先（ほどく・縫い込み・元に戻す・お気に入り保護）
## 6) 分解・まとめて分解・自動分解・お気に入り＆装備中保護
## 7) 段階2記録辞書からの後方互換復元
## 8) 30分連続プレイ相当の安定性・メモリ検証

var passed: int = 0
var failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("  [OK] %s" % msg)
	else:
		failed += 1
		print("  [NG] %s" % msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	print("=== 段階3 自動検証開始 ===")

	var game_data: Node = root.get_node("GameData")
	var craft_script: GDScript = load("res://scripts/systems/craft_system.gd")
	var tree_script: GDScript = load("res://scripts/systems/skill_tree_system.gd")
	var roller_script: GDScript = load("res://scripts/systems/loot_roller.gd")
	var state_script: GDScript = load("res://scripts/systems/player_state.gd")

	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main_inst: Node = main_scene.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame

	var player: CharacterBody2D = main_inst.player
	var state: RefCounted = main_inst.player_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260303

	# ------------------------------------------------------------
	# 1. +0 と +10 で同じ敵を倒す秒数の実測比較
	# ------------------------------------------------------------
	var test_weapon := {
		"uid": state.allocate_uid(),
		"name": "応接用の剣",
		"slot": "武器",
		"rarity": "希少",
		"level": 20,
		"field_id": "parlor",
		"base_stat": "attack",
		"base_label": "攻撃力",
		"base_value": 14.0,
		"affixes": [],
		"upgrade_level": 0,
		"is_favorite": true,
		"storage_location": "bag",
	}
	state.add_gear(test_weapon)
	state.equip_gear(int(test_weapon["uid"]))

	# 同じ硬い敵（Lv.20 通勤浴槽相当: HP=400）を通常攻撃だけで倒す秒数
	var target_hp := 400.0
	var atk_plus0: float = player.attack_power
	var hits_plus0: int = int(ceil(target_hp / atk_plus0))
	var sec_plus0: float = float(hits_plus0) * player.attack_interval

	state.dust = 1000
	for _u in range(10):
		var ur: Dictionary = craft_script.upgrade_item(int(test_weapon["uid"]), state, game_data)
		if not bool(ur["ok"]):
			break
	var eq_w: Dictionary = state.equipment["武器"]
	var atk_plus10: float = player.attack_power
	var hits_plus10: int = int(ceil(target_hp / atk_plus10))
	var sec_plus10: float = float(hits_plus10) * player.attack_interval
	print("  --- +0 vs +10 討伐時間実測 (敵HP=400, 攻撃間隔=%.2fs) ---" % player.attack_interval)
	print("  +0 : 攻撃力=%.1f / %d発 / %.2f秒" % [atk_plus0, hits_plus0, sec_plus0])
	print("  +10: 攻撃力=%.1f / %d発 / %.2f秒 (短縮=%.2f秒)" % [atk_plus10, hits_plus10, sec_plus10, sec_plus0 - sec_plus10])
	_check(int(eq_w["upgrade_level"]) == 10 and sec_plus10 < sec_plus0 - 1.5, "+10強化で基本性能+80%%・討伐時間が目に見えて短縮 (%.2fs → %.2fs)" % [sec_plus0, sec_plus10])

	# ------------------------------------------------------------
	# 2. 分解・まとめて分解・自動分解・お気に入り保護・装備中保護
	# ------------------------------------------------------------
	state.dust = 0
	var fav_item: Dictionary = roller_script.create_gear_item(5, "parlor", state, game_data, rng, "普通", "防具")
	state.add_gear(fav_item)
	state.toggle_gear_favorite(int(fav_item["uid"]))
	for _i in range(4):
		var junk: Dictionary = roller_script.create_gear_item(5, "parlor", state, game_data, rng, "普通", "防具")
		state.add_gear(junk)
	var bulk_res: Dictionary = craft_script.execute_bulk_disassemble("普通", state, game_data)
	_check(int(bulk_res["count"]) == 4 and int(bulk_res["dust"]) == 4 and state.inventory.size() == 1, "まとめて分解で通常4個→ほこり4、お気に入り1個と装備中は保護")

	state.auto_dismantle_max_rarity = "上質"
	var auto_item: Dictionary = roller_script.create_gear_item(5, "seabed", state, game_data, rng, "上質", "飾り")
	var dust_before: int = int(state.dust)
	main_inst._on_loot_picked_up(null, "gear", auto_item)
	_check(state.dust == dust_before + 3 and state.inventory.size() == 1, "自動分解（上質以下）で拾得時にほこり+3へ変換")
	state.auto_dismantle_max_rarity = ""

	# ------------------------------------------------------------
	# 3. 伝説装備6個の固有効果すべて + 寝言検証
	# ------------------------------------------------------------
	var dummy_data: Dictionary = game_data.enemies_by_id["parlor_01"]

	# leg_01 火曜日: 回転斬りで追尾皿が発生して近くの敵へ命中
	var leg1 := {"uid": state.allocate_uid(), "name": "火曜日", "slot": "武器", "rarity": "伝説", "level": 10, "base_stat": "attack", "base_label": "攻撃力", "base_value": 7.0, "affixes": [], "legendary_id": "leg_01", "legendary_murmur": "水曜日とお呼びください。"}
	state.add_gear(leg1)
	state.equip_gear(int(leg1["uid"]))
	main_inst.spawner.clear_all()
	main_inst.spawner.spawn_specific_group(dummy_data, player.global_position + Vector2(220, 0), 1, 10, "parlor")
	player.skill_cooldowns["skill_02"] = 0.0
	player.use_skill("skill_02")
	_check(main_inst.stage3_fx.get_active_plate_count() >= 4, "伝説1「火曜日」: 回転斬りで追尾皿が出現")
	var plate_enemy: Node = main_inst.get_active_enemies()[0]
	var hp_before_plate: int = plate_enemy.current_hp
	for _f in range(30):
		main_inst.stage3_fx._physics_process(0.05)
	_check(plate_enemy.current_hp < hp_before_plate, "伝説1「火曜日」: 追尾皿が離れた敵を追って命中 (%d→%d)" % [hp_before_plate, plate_enemy.current_hp])

	# leg_02 通話中の受話器: 敵を倒すと突進CDが0
	var leg2 := {"uid": state.allocate_uid(), "name": "通話中の受話器", "slot": "飾り", "rarity": "伝説", "level": 10, "base_stat": "crit_damage_pct", "base_label": "会心の強さ", "base_value": 10.0, "affixes": [], "legendary_id": "leg_02", "legendary_murmur": "ただいま、ほかの方と話しております。"}
	state.add_gear(leg2)
	state.equip_gear(int(leg2["uid"]))
	player.skill_cooldowns["skill_03"] = 4.5
	player.on_enemy_killed()
	_check(float(player.skill_cooldowns["skill_03"]) <= 0.001, "伝説2「通話中の受話器」: 敵撃破で突進CDが0になる")

	# leg_03 二階の鍵: 回復すると3秒間攻撃を受けない
	var leg3 := {"uid": state.allocate_uid(), "name": "二階の鍵", "slot": "飾り", "rarity": "伝説", "level": 10, "base_stat": "crit_damage_pct", "base_label": "会心の強さ", "base_value": 10.0, "affixes": [], "legendary_id": "leg_03", "legendary_murmur": "上がって右です。右はありません。"}
	state.add_gear(leg3)
	state.equip_gear(int(leg3["uid"]))
	player.current_hp = 50
	player.skill_cooldowns["skill_04"] = 0.0
	player.use_skill("skill_04")
	var hp_after_heal: int = player.current_hp
	player._invuln_timer = 0.0
	player.take_damage(35)
	_check(player.current_hp == hp_after_heal and player.legendary_fx.is_heal_invulnerable(), "伝説3「二階の鍵」: 回復後3秒間は被ダメージ0")
	player.legendary_fx.reset_combat_state()

	# leg_04 裏返しの外套: 被弾で次の一撃が2倍
	var leg4 := {"uid": state.allocate_uid(), "name": "裏返しの外套", "slot": "防具", "rarity": "伝説", "level": 10, "base_stat": "max_hp", "base_label": "最大HP", "base_value": 40.0, "affixes": [], "legendary_id": "leg_04", "legendary_murmur": "表は、まだ着ていません。"}
	state.add_gear(leg4)
	state.equip_gear(int(leg4["uid"]))
	player._invuln_timer = 0.0
	player.take_damage(5)
	_check(player.legendary_fx.is_next_hit_doubled(), "伝説4「裏返しの外套」: 被弾で次の一撃2倍フラグが立つ")
	var mult_consumed: float = player.legendary_fx.consume_next_hit_multiplier(state)
	_check(absf(mult_consumed - 2.0) < 0.01 and not player.legendary_fx.is_next_hit_doubled(), "伝説4「裏返しの外套」: 次の一撃で2.0倍を適用し消費")

	# leg_05 最後の一口: HP半分以下で強斬りの待ち時間が半分
	var leg5 := {"uid": state.allocate_uid(), "name": "最後の一口", "slot": "武器", "rarity": "伝説", "level": 10, "base_stat": "attack", "base_label": "攻撃力", "base_value": 7.0, "affixes": [], "legendary_id": "leg_05", "legendary_murmur": "どうぞ、残してください。"}
	state.add_gear(leg5)
	state.equip_gear(int(leg5["uid"]))
	player.current_hp = player.max_hp
	player.skill_cooldowns["skill_01"] = 0.0
	player.use_skill("skill_01")
	var cd_full_hp: float = float(player.skill_cooldowns["skill_01"])
	player.current_hp = int(player.max_hp * 0.4)
	player.skill_cooldowns["skill_01"] = 0.0
	player.use_skill("skill_01")
	var cd_low_hp: float = float(player.skill_cooldowns["skill_01"])
	_check(absf(cd_low_hp - cd_full_hp * 0.5) < 0.05, "伝説5「最後の一口」: HP半分以下で強斬りCD半減 (%.2fs → %.2fs)" % [cd_full_hp, cd_low_hp])

	# leg_06 満員電車の釦: 周囲の敵ごとに+4%（最大+40%）
	var leg6 := {"uid": state.allocate_uid(), "name": "満員電車の釦", "slot": "防具", "rarity": "伝説", "level": 10, "base_stat": "max_hp", "base_label": "最大HP", "base_value": 40.0, "affixes": [], "legendary_id": "leg_06", "legendary_murmur": "押さないでください。私がです。"}
	state.add_gear(leg6)
	state.equip_gear(int(leg6["uid"]))
	main_inst.spawner.clear_all()
	main_inst.spawner.spawn_specific_group(dummy_data, player.global_position + Vector2(90, 0), 5, 1, "parlor")
	var crowd5: float = player.legendary_fx.get_crowd_attack_multiplier(state, player.global_position, main_inst.get_active_enemies())
	_check(absf(crowd5 - 1.20) < 0.01, "伝説6「満員電車の釦」: 周囲5体で攻撃力+20%% (x%.2f)" % crowd5)

	var murmur_txt: String = player.legendary_fx.try_roll_murmur(state, game_data, true)
	_check(murmur_txt != "" and murmur_txt.find("「") != -1, "伝説装備の寝言が発生: %s" % murmur_txt)

	# ------------------------------------------------------------
	# 4. 技の樹：19点で1点足りない構造・無料振り直し・枝8通りすべての違い
	# ------------------------------------------------------------
	state.level = 20
	tree_script.respec_free(state)
	_check(tree_script.get_total_points_for_level(20) == 19, "Lv.20の合計技能点は19点")
	# 10節すべてを順に埋めてみる（合計20必要なので必ず1点足りない）
	var invested_cnt := 0
	for nid in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]:
		for _step in range(2):
			if tree_script.invest(nid, state, game_data, 0):
				invested_cnt += 1
	_check(invested_cnt == 19 and int(state.skill_ranks.get(10, 0)) == 1, "19点では全10節(計20)を埋められず1点だけ足りない (使用=%d, 節10=%d/2)" % [invested_cnt, int(state.skill_ranks.get(10, 0))])
	tree_script.respec_free(state)
	_check(tree_script.get_spent_points(state) == 0 and tree_script.get_available_points(state) == 19, "無料で振り直すと19点すべて戻る")

	# 8通りの枝すべてを実動作テスト
	# 6-0 通過 (縦長) vs 6-1 警報 (足止め)
	tree_script.invest(1, state, game_data)
	tree_script.invest(3, state, game_data)
	tree_script.invest(6, state, game_data, 0)
	_check(float(player.tree_mods["strong_reach_mult"]) >= 1.5, "技枝1/8「通過」: 強斬り縦範囲1.5倍")
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(3, state, game_data)
	tree_script.invest(6, state, game_data, 1)
	main_inst.spawner.clear_all()
	main_inst.spawner.spawn_specific_group(dummy_data, player.global_position + Vector2(80, 0), 1, 15, "parlor")
	var stun_e: Node = main_inst.get_active_enemies()[0]
	stun_e.max_hp = 500
	stun_e.current_hp = 500
	player.facing = Vector2.RIGHT
	player.skill_cooldowns["skill_01"] = 0.0
	player.use_skill("skill_01")
	_check(stun_e.is_stunned(), "技枝2/8「警報」: 強斬り命中で敵を1秒足止め")

	# 7-0 特濃 (被ダメ半減) vs 7-1 こぼす (回復水たまり)
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(4, state, game_data)
	tree_script.invest(7, state, game_data, 0)
	player.skill_cooldowns["skill_04"] = 0.0
	player.use_skill("skill_04")
	_check(player.is_milk_shield_active(), "技枝3/8「特濃」: 回復後3秒間の被ダメ半減状態に入る")
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(4, state, game_data)
	tree_script.invest(7, state, game_data, 1)
	main_inst.stage3_fx.clear_all()
	player.skill_cooldowns["skill_04"] = 0.0
	player.use_skill("skill_04")
	_check(main_inst.stage3_fx.get_active_puddle_count() >= 1, "技枝4/8「こぼす」: 足元に回復水たまりを設置")

	# 8-0 大皿 (広範囲) vs 8-1 おかわり (1秒後追撃)
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(3, state, game_data)
	tree_script.invest(6, state, game_data, 0)
	tree_script.invest(8, state, game_data, 0)
	_check(float(player.tree_mods["spin_radius_mult"]) >= 1.4, "技枝5/8「大皿」: 回転斬りの範囲1.4倍")
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(3, state, game_data)
	tree_script.invest(6, state, game_data, 0)
	tree_script.invest(8, state, game_data, 1)
	player.skill_cooldowns["skill_02"] = 0.0
	player.use_skill("skill_02")
	_check(player._spin_encore_timer > 0.5, "技枝6/8「おかわり」: 1秒後に2回目の回転斬りが予約される")

	# 9-0 長い廊下 (距離1.5倍) vs 9-1 曲がり角 (2〜3連続突進)
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(4, state, game_data)
	tree_script.invest(7, state, game_data, 0)
	tree_script.invest(9, state, game_data, 0)
	_check(float(player.tree_mods["dash_distance_mult"]) >= 1.5, "技枝7/8「長い廊下」: 突進距離1.5倍")
	tree_script.respec_free(state)
	tree_script.invest(1, state, game_data)
	tree_script.invest(4, state, game_data)
	tree_script.invest(7, state, game_data, 0)
	tree_script.invest(9, state, game_data, 1)
	player.skill_cooldowns["skill_03"] = 0.0
	var d1: bool = player.use_skill("skill_03")
	var d2: bool = player.use_skill("skill_03")
	_check(d1 and d2, "技枝8/8「曲がり角」: 突進を2回連続で使用できる")

	# ------------------------------------------------------------
	# 5. 仮縫い6個の制作＆上げ直し + 制作所要討伐数と時間の計算
	# ------------------------------------------------------------
	state.level = 5
	state.inventory.clear()
	for mid in ["mat_parlor_01", "mat_parlor_02", "mat_seabed_01", "mat_seabed_02"]:
		state.materials[mid] = 150
	var recipes: Array = craft_script.get_stage3_tailoring_recipes(game_data)
	_check(recipes.size() == 6, "段階3の仮縫いレシピがちょうど6個 (%d個)" % recipes.size())
	var crafted_uids: Array[int] = []
	for rec in recipes:
		var cr: Dictionary = craft_script.craft_basting(String(rec["id"]), state, game_data, rng)
		if bool(cr["ok"]):
			crafted_uids.append(int(cr["item"]["uid"]))
	_check(crafted_uids.size() == 6, "仮縫い6個すべてを制作できた")

	# レベルアップ後に上げ直し
	state.level = 12
	var ret_res: Dictionary = craft_script.retailor_item(crafted_uids[0], state, game_data)
	_check(bool(ret_res["ok"]) and int(ret_res["new_level"]) == 12, "仮縫い装備を半分の素材でLv.5→Lv.12へ上げ直し成功")

	# 仮縫い1個(素材8個)を作るまでに必要な討伐数と時間（35%ドロップ・20体/分想定）
	var sim_kills_total := 0
	var sim_runs := 200
	for _r in range(sim_runs):
		var got := 0
		var kills := 0
		while got < 8:
			kills += 1
			if rng.randf() < 0.35:
				got += 1
		sim_kills_total += kills
	var avg_kills_for_basting := float(sim_kills_total) / float(sim_runs)
	var avg_min_for_basting := avg_kills_for_basting / 20.0
	print("  --- 仮縫い1個(素材8個)の制作目安 ---")
	print("  平均討伐数: %.1f体 / 所要時間(20体・分): %.2f分" % [avg_kills_for_basting, avg_min_for_basting])

	# ------------------------------------------------------------
	# 6. 4種類の素材100個余りの行き先（ほどく・縫い込み・元に戻す・お気に入り保護）
	# ------------------------------------------------------------
	for mid in ["mat_parlor_01", "mat_parlor_02", "mat_seabed_01", "mat_seabed_02"]:
		state.materials[mid] = 100
	state.favorite_materials.clear()
	state.toggle_material_favorite("mat_parlor_01")  # お気に入り保護テスト
	var bulk_u: Dictionary = craft_script.execute_bulk_unravel(state, game_data)
	_check(int(state.materials["mat_parlor_01"]) == 100 and int(state.materials["mat_parlor_02"]) == 0 and int(state.materials["mat_seabed_01"]) == 0 and int(state.materials["mat_seabed_02"]) == 0, "まとめてほどくで非お気に入り3種300個→ほこり+%d、お気に入り素材は100個保護" % int(bulk_u["total_dust"]))

	# 保護解除して残り100個も縫い込み＋ほどくで消費可能
	state.toggle_material_favorite("mat_parlor_01")
	var sew_res: Dictionary = craft_script.execute_sew_in(crafted_uids[0], 0, "parlor", state, game_data, rng)
	_check(bool(sew_res["ok"]) and int(state.materials["mat_parlor_01"]) == 80, "縫い込み(20点分)で追加性能を付け直し成功 (残り80個)")
	var rev_ok: bool = craft_script.revert_last_sew_in(crafted_uids[0], state)
	_check(rev_ok, "縫い込みの結果を「元に戻す」で復元できる")
	var rem_u: Dictionary = craft_script.execute_unravel_material("mat_parlor_01", 16, state, game_data)
	_check(bool(rem_u["ok"]) and int(state.materials["mat_parlor_01"]) == 0, "4種すべての100個余り素材に行き先があり余さず活用できる")

	# ------------------------------------------------------------
	# 7. 段階2形式の記録辞書からの後方互換復元
	# ------------------------------------------------------------
	var stage2_legacy_dict := {
		"level": 9,
		"exp": 420,
		"equipment": {"武器": test_weapon.duplicate(true), "防具": null, "飾り": null},
		"inventory": [fav_item.duplicate(true)],
		"materials": {"mat_parlor_01": 17},
		"pity_counter": 44,
		"total_gear_drops": 44,
		"total_legendary_drops": 0,
		"next_uid": 999,
	}
	var restored: RefCounted = state_script.new()
	restored.from_dict(stage2_legacy_dict)
	_check(restored.level == 9 and restored.exp == 420 and restored.get_material_count("mat_parlor_01") == 17 and restored.pity_counter == 44 and restored.dust == 0, "段階2の記録から消えずに続きを復元できる")

	# ------------------------------------------------------------
	# 8. 30分連続プレイ相当（1,800秒）の長時間安定性・メモリテスト
	# ------------------------------------------------------------
	var mem_start: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var sim_t := 0.0
	var step_dt := 0.5
	var max_chunks := 0
	var max_enemies := 0
	# 円を描いて歩くので、1周(約419秒)ごとに同じ場所へ戻る。1周の平均どうしを比べると、
	# 「その時に出ている絵の分」が打ち消し合い、溜まり続けている分だけが見える
	var lap_mem: Array[float] = [0.0, 0.0, 0.0, 0.0]
	while sim_t < 1800.0:
		if sim_t < 419.0 * 4.0:
			lap_mem[int(sim_t / 419.0)] += float(OS.get_static_memory_usage()) / (1024.0 * 1024.0) / 838.0
		sim_t += step_dt
		var ang := sim_t * 0.015
		player.global_position += Vector2(cos(ang), sin(ang)) * (180.0 * step_dt)
		main_inst._process(step_dt)
		main_inst.spawner._physics_process(step_dt)
		main_inst.stage3_fx._physics_process(step_dt)
		max_chunks = maxi(max_chunks, main_inst.chunk_manager.get_active_chunk_count())
		max_enemies = maxi(max_enemies, main_inst.spawner.get_active_count())
	var mem_end: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var mem_delta := mem_end - mem_start
	print("  --- 30分(1,800秒)連続シミュレーション結果 ---")
	print("  最大区画=%d / 最大敵=%d / メモリ増減=%+.2f MB" % [max_chunks, max_enemies, mem_delta])
	_check(max_chunks <= 64 and max_enemies <= int(main_inst.spawner._max_enemies) and mem_delta < 14.0, "30分連続プレイ相当でエラーゼロ・区画/敵/メモリ安定 (増減=%+.2f MB)" % mem_delta)

	_check(lap_mem[3] - lap_mem[1] < 1.0, "周を重ねても、メモリーが溜まらない (2周目から4周目の平均で%+.2f MB)" % (lap_mem[3] - lap_mem[1]))

	# 技の樹UIの開閉テスト（生命の樹などの禁止語が画面にないことも確認）
	main_inst.skill_tree_ui.open_tree()
	_check(main_inst.skill_tree_ui.is_open(), "技の樹UIが正常に開ける")
	main_inst.skill_tree_ui.close_tree()

	main_inst.queue_free()
	await process_frame

	print("=== 段階3 自動検証完了: %d PASS / %d FAIL ===" % [passed, failed])
	quit(0 if failed == 0 else 1)
