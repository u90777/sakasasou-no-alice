extends SceneTree
## 段階2 総合自動検証スクリプト。
## 1) 10万回のドロップ＆珍しさ確率検証（表出力）
## 2) 120個連続非伝説→121個目確定天井検証
## 3) 20体/分でレベル20到達時間の計算検証（110分目安との比較）
## 4) 敵レベル帯（球1〜10・樹の外上限20）と非複利成長検証
## 5) 武器付け替えによる討伐回数短縮検証
## 6) 60個持ち物満杯時の地面残留・案内文・UI性能検証
## 7) 素材自動拾得・上限なし・全用途表示検証
## 8) BGM 3曲の読み込み検証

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
	print("=== 段階2 自動検証開始 ===")

	var game_data: Node = root.get_node("GameData")
	var audio_mgr: Node = root.get_node("AudioManager")
	var state_script: GDScript = load("res://scripts/systems/player_state.gd")
	var roller_script: GDScript = load("res://scripts/systems/loot_roller.gd")
	var layout_script: GDScript = load("res://scripts/world/world_layout.gd")

	# 1. データ読み込み & BGM 3曲
	_check(game_data.affixes.size() == 12, "追加効果12種類を読み込み (%d)" % game_data.affixes.size())
	_check(game_data.legendaries.size() == 6, "伝説装備6種類を読み込み (%d)" % game_data.legendaries.size())
	_check(game_data.materials.size() >= 4, "素材定義を読み込み (%d種)" % game_data.materials.size())
	for track in ["bgm_title", "bgm_parlor", "bgm_seabed"]:
		var st: AudioStream = audio_mgr._get_music_stream(track)
		_check(st != null, "ステレオBGM読み込み可能: %s.ogg" % track)

	# 2. 10万回のドロップ＆珍しさ分布検証
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260202
	var trials := 100000
	var gear_drops := 0
	var mat_drops := 0
	var rarity_counts := {"普通": 0, "上質": 0, "希少": 0, "伝説": 0}
	var sim_state: RefCounted = state_script.new()
	sim_state.reset(game_data)
	var dup_affix_errors := 0
	var affix_range_errors := 0
	var leg_name_ok := true

	for _i in range(trials):
		# 純粋な基本確率の測定（天井なし状態で10万回ロール、天井は別途検証）
		sim_state.pity_counter = 0
		var item: Dictionary = roller_script.roll_gear_drop(5, "parlor", sim_state, game_data, rng)
		if not item.is_empty():
			gear_drops += 1
			var r: String = String(item["rarity"])
			rarity_counts[r] = int(rarity_counts[r]) + 1
			var affs: Array = item["affixes"]
			var seen_ids := {}
			for af in affs:
				var aid: String = String(af["id"])
				if seen_ids.has(aid):
					dup_affix_errors += 1
				seen_ids[aid] = true
			if r == "普通" and affs.size() != 0:
				affix_range_errors += 1
			elif r == "上質" and affs.size() != 1:
				affix_range_errors += 1
			elif r == "希少" and (affs.size() < 2 or affs.size() > 3):
				affix_range_errors += 1
			elif r == "伝説":
				if affs.size() != 3:
					affix_range_errors += 1
				if String(item.get("legendary_id", "")) == "":
					leg_name_ok = false
		var mdrop: Dictionary = roller_script.roll_material_drop("parlor_01", 0.0, game_data, rng)
		if not mdrop.is_empty():
			mat_drops += 1

	var drop_rate_pct := float(gear_drops) / float(trials) * 100.0
	var mat_rate_pct := float(mat_drops) / float(trials) * 100.0
	var p_common := float(rarity_counts["普通"]) / float(max(gear_drops, 1)) * 100.0
	var p_uncommon := float(rarity_counts["上質"]) / float(max(gear_drops, 1)) * 100.0
	var p_rare := float(rarity_counts["希少"]) / float(max(gear_drops, 1)) * 100.0
	var p_leg := float(rarity_counts["伝説"]) / float(max(gear_drops, 1)) * 100.0

	print("  --- 10万回抽選結果 ---")
	print("  装備ドロップ: %d / %d (%.2f%%, 設計 12.0%%)" % [gear_drops, trials, drop_rate_pct])
	print("  素材ドロップ: %d / %d (%.2f%%, 設計 35.0%%)" % [mat_drops, trials, mat_rate_pct])
	print("  珍しさ内訳: 普通=%.2f%% (60%%) / 上質=%.2f%% (30%%) / 希少=%.2f%% (9.5%%) / 伝説=%.2f%% (0.5%%)" % [p_common, p_uncommon, p_rare, p_leg])

	_check(absf(drop_rate_pct - 12.0) <= 0.5, "装備ドロップ率が12%%付近 (%.2f%%)" % drop_rate_pct)
	_check(absf(mat_rate_pct - 35.0) <= 0.8, "素材ドロップ率が35%%付近 (%.2f%%)" % mat_rate_pct)
	_check(absf(p_common - 60.0) <= 1.5, "普通割合が60%%付近 (%.2f%%)" % p_common)
	_check(absf(p_uncommon - 30.0) <= 1.5, "上質割合が30%%付近 (%.2f%%)" % p_uncommon)
	_check(absf(p_rare - 9.5) <= 1.0, "希少割合が9.5%%付近 (%.2f%%)" % p_rare)
	_check(absf(p_leg - 0.5) <= 0.25, "伝説割合が0.5%%付近 (%.2f%%)" % p_leg)
	_check(dup_affix_errors == 0, "追加効果の重複ゼロ")
	_check(affix_range_errors == 0, "珍しさ別追加効果個数が設計どおり")
	_check(leg_name_ok, "伝説装備はlegendaries.jsonの名前を持つ")

	# 3. 天井テスト（120個連続非伝説→121個目で確定伝説）
	var pity_state: RefCounted = state_script.new()
	pity_state.reset(game_data)
	pity_state.pity_counter = 119
	var drop_120: Dictionary = roller_script.create_gear_item(5, "parlor", pity_state, game_data, rng, "普通")
	_check(String(drop_120["rarity"]) == "普通" and pity_state.pity_counter == 120, "120個目の非伝説でカウンタ=120")
	var drop_121: Dictionary = roller_script.create_gear_item(5, "parlor", pity_state, game_data, rng)
	_check(String(drop_121["rarity"]) == "伝説" and bool(drop_121["was_pity"]) and pity_state.pity_counter == 0, "121個目で天井確定「伝説」・カウンタ0へリセット")

	# 4. レベル1→20到達時間の計算（1分に20体、自分のレベルと同等の敵を倒す想定）
	var total_exp_needed := 0
	var total_kills_needed := 0.0
	for lv in range(1, 20):
		var need: int = state_script.calc_exp_to_next(lv, 20)
		var per_kill: int = state_script.calc_kill_exp(lv)
		total_exp_needed += need
		total_kills_needed += float(need) / float(per_kill)
	var minutes_at_20_kpm := total_kills_needed / 20.0
	print("  --- レベル1→20計算 ---")
	print("  累計必要EXP: %d / 累計討伐(同Lv帯): %.0f体 / 20体・分での所要時間: %.1f分 (目安 110分)" % [total_exp_needed, total_kills_needed, minutes_at_20_kpm])
	_check(absf(minutes_at_20_kpm - 110.0) <= 10.0, "Lv1→20所要時間が110分目安に近い (%.1f分)" % minutes_at_20_kpm)

	# レベルアップ成長検証
	var lv_state: RefCounted = state_script.new()
	lv_state.reset(game_data)
	var st1: Dictionary = lv_state.compute_stats(game_data)
	lv_state.add_exp(250)
	var st2: Dictionary = lv_state.compute_stats(game_data)
	_check(lv_state.level == 2, "EXP 250でLv.2へ上昇")
	_check(int(st2["max_hp"]) == int(st1["max_hp"]) + 8 and absf(float(st2["attack"]) - (float(st1["attack"]) + 1.0)) < 0.01, "Lvアップで最大HP+8・攻撃+1")

	# 5. 場所ごとの敵レベル帯と樹の外ルール検証
	var layout: RefCounted = layout_script.new()
	layout.refresh_from_data(game_data)
	var r_origin: Vector2i = layout.get_enemy_level_range_at(Vector2(200, 200))
	var r_s2: Vector2i = layout.get_enemy_level_range_at(Vector2(0, 32400))
	var r_far: Vector2i = layout.get_enemy_level_range_at(Vector2(250000, 0))
	_check(r_origin == Vector2i(1, 4), "出発点付近の敵レベル帯は1〜4 (%s)" % str(r_origin))
	_check(r_s2 == Vector2i(5, 8), "球2付近の敵レベル帯は5〜8 (%s)" % str(r_s2))
	_check(r_far.x == 20 and r_far.y == 20, "樹の外の遠方は上限Lv.20 (%s)" % str(r_far))

	# 6. 本編シーン起動・武器付け替えによる撃破回数短縮・60個満杯残留・素材自動拾得
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main_inst: Node = main_scene.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame

	# 武器なし vs Lv10武器装備で同じLv4敵(通勤浴槽 HP=15*(1+0.18*3)=23)への必要攻撃回数を比較
	var parlor_enemy_data: Dictionary = game_data.enemies_by_id["parlor_01"]
	var base_atk: float = main_inst.player.attack_power
	var enemy_lv4_hp: int = int(round(15.0 * (1.0 + 0.18 * 3.0)))  # 23
	var hits_before: int = int(ceil(float(enemy_lv4_hp) / maxf(base_atk, 1.0)))
	var strong_weapon: Dictionary = roller_script.create_gear_item(15, "parlor", main_inst.player_state, game_data, rng, "伝説", "武器")
	main_inst.player_state.add_gear(strong_weapon)
	main_inst.player_state.equip_gear(int(strong_weapon["uid"]))
	var boosted_atk: float = main_inst.player.attack_power
	var hits_after: int = int(ceil(float(enemy_lv4_hp) / maxf(boosted_atk, 1.0)))
	_check(boosted_atk > base_atk and hits_after < hits_before, "武器付け替えで攻撃力上昇(%.1f→%.1f)・討伐回数短縮(%d回→%d回)" % [base_atk, boosted_atk, hits_before, hits_after])

	# 60個満杯テスト＋持ち物UI応答時間測定
	while not main_inst.player_state.is_inventory_full():
		var g: Dictionary = roller_script.create_gear_item(3, "seabed", main_inst.player_state, game_data, rng)
		main_inst.player_state.add_gear(g)
	_check(main_inst.player_state.inventory.size() == 60 and main_inst.player_state.is_inventory_full(), "持ち物が60/60で満杯になる")

	var extra_item: Dictionary = roller_script.create_gear_item(4, "parlor", main_inst.player_state, game_data, rng, "希少")
	var drop_node: Node2D = main_inst.spawn_gear_drop_at(extra_item, main_inst.player.global_position)
	drop_node._age = 0.5
	drop_node._process(0.05)
	_check(drop_node.is_active_drop, "持ち物満杯時は装備が消えず地面に残る")
	_check(main_inst.hud._banner_label.text.find("お持ち物がいっぱい") != -1, "満杯時にsystem_textの案内文が表示される")

	# 60個表示時の持ち物UI生成速度
	var t0: int = Time.get_ticks_usec()
	main_inst.inventory_ui.open_inventory("gear")
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(elapsed_ms < 250.0, "60個表示時の持ち物UIオープンが滑らか (%.1f ms)" % elapsed_ms)

	# 素材の自動拾得・上限なし・用途表示検証
	main_inst.inventory_ui.close_inventory()
	var mat_drop := {"id": "mat_parlor_01", "name": "抜けた栓", "count": 1}
	var mat_node: Node2D = main_inst.spawn_material_drop_at(mat_drop, main_inst.player.global_position)
	mat_node._age = 0.3
	mat_node._process(0.05)
	_check(not mat_node.is_active_drop and main_inst.player_state.get_material_count("mat_parlor_01") == 1, "満杯(60/60)でも素材は自動拾得され持ち物枠を使わない")
	main_inst.player_state.add_material("mat_parlor_01", 120)
	_check(main_inst.player_state.get_material_count("mat_parlor_01") == 121, "素材は100個を超えて上限なく持てる")

	main_inst.inventory_ui.open_inventory("materials")
	var mat_cards: int = main_inst.inventory_ui._materials_vbox.get_child_count()
	_check(mat_cards >= 4, "素材タブに段階1素材と全用途が表示される (%d枚)" % mat_cards)
	main_inst.inventory_ui.close_inventory()

	main_inst.queue_free()
	await process_frame

	print("=== 段階2 自動検証完了: %d PASS / %d FAIL ===" % [passed, failed])
	quit(0 if failed == 0 else 1)
