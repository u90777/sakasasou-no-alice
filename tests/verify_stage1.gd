extends SceneTree
## 段階1の全完了条件（ヘッドレス環境で検証可能な項目）＋OTAパック読込を自動検証する。

var _errors: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[OK] ", msg)
	else:
		_errors.append(msg)
		push_error("[FAIL] " + msg)


func _initialize() -> void:
	call_deferred("_run_all")


## 出た敵が全部、そのフィールドの敵か(段階7から、条件のある敵も混ざる)
func _all_of(seen: Dictionary) -> bool:
	var f := String(seen.keys()[0]).get_slice("_", 0)
	return seen.keys().all(func(k: String) -> bool: return k.begins_with(f + "_"))


func _run_all() -> void:
	var game_data := root.get_node("GameData")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var title_scene: PackedScene = load("res://scenes/title.tscn")
	var boot_scene: PackedScene = load("res://scenes/boot.tscn")
	_check(main_scene != null and title_scene != null and boot_scene != null, "boot / title / main シーンをすべて読み込める")

	# 0. OTA自動更新パック(code_patch.pck)がGodot 4.8で正常にマウントできるか検証
	if FileAccess.file_exists("res://code_patch.pck"):
		var pck_ok := ProjectSettings.load_resource_pack("res://code_patch.pck", false)
		_check(pck_ok, "OTA用 code_patch.pck を Godot 4.8 で正常に読み込める")

	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame

	var player = main.player
	var spawner = main.spawner
	var layout = main.layout
	var chunk_mgr = main.chunk_manager

	# 1. 出発点と応接間の野・乾いた海底・境目（ゆるやかな曲線）
	var s_origin: Dictionary = layout.sample_field(Vector2.ZERO)
	var s_near: Dictionary = layout.sample_field(Vector2(3000, 0))
	var s_border: Dictionary = layout.sample_field(Vector2(4300, 0))
	var s_seabed: Dictionary = layout.sample_field(Vector2(8000, 0))
	var s_west: Dictionary = layout.sample_field(Vector2(-8000, 0))
	_check(String(s_origin["primary"]) == "parlor", "中心(0,0)は応接間の野")
	_check(String(s_near["primary"]) == "parlor" and not bool(s_near["is_border"]), "出発点から20秒以内(3000px)は必ず応接間の野")
	_check(bool(s_border["is_border"]) and String(s_border["secondary"]) != "", "3時方向の境目で応接間の野と乾いた海底が混ざる")
	_check(String(s_seabed["primary"]) == "seabed" and not bool(s_seabed["is_border"]), "境目を越えると乾いた海底に入る")
	_check(String(s_west["primary"]) == "parlor", "9時方向は応接間の野が続く")

	# 境目がまっすぐでなく曲がっていることの確認
	var border_a: Dictionary = layout.sample_field(Vector2(4300, 0))
	var border_b: Dictionary = layout.sample_field(Vector2(4300, 3000))
	_check(absf(float(border_a["blend"]) - float(border_b["blend"])) > 0.05 or String(border_a["primary"]) != String(border_b["primary"]), "境目の線がまっすぐでなく曲がっている")

	# 昼と夜が応接間の野にくっきり分かれて存在することの確認
	var saw_day := false
	var saw_night := false
	for yy in range(-3000, 3500, 400):
		if layout.is_parlor_night(Vector2(-2000, yy)):
			saw_night = true
		else:
			saw_day = true
	_check(saw_day and saw_night, "応接間の野に昼の地面と夜の地面の両方が存在する")

	# 2. 方角の時計文字盤（12時=上, 3時=右, 6時=下, 9時=左）
	var wl_script: GDScript = load("res://scripts/world/world_layout.gd")
	_check(wl_script.vector_to_clock_hour(Vector2(0, -100)) == 12, "上方向は12時")
	_check(wl_script.vector_to_clock_hour(Vector2(100, 0)) == 3, "右方向は3時")
	_check(wl_script.vector_to_clock_hour(Vector2(0, 100)) == 6, "下方向は6時")
	_check(wl_script.vector_to_clock_hour(Vector2(-100, 0)) == 9, "左方向は9時")

	# 3. 4種類の敵がそれぞれのフィールドに出る
	var parlor_seen: Dictionary = {}
	for _i in range(40):
		var ed: Dictionary = spawner._pick_enemy_for_local_pos(Vector2(-1000, 0) - main.world_origin)
		parlor_seen[String(ed["id"])] = true
	_check(parlor_seen.has("parlor_01") and parlor_seen.has("parlor_02") and _all_of(parlor_seen), "応接間の野に通勤浴槽と馬脚電話が出る")

	main.teleport_to_world_pos(Vector2(9000, 0))
	var seabed_seen: Dictionary = {}
	for _i in range(40):
		var ed: Dictionary = spawner._pick_enemy_for_local_pos(Vector2(9000, 0) - main.world_origin)
		seabed_seen[String(ed["id"])] = true
	_check(seabed_seen.has("seabed_01") and seabed_seen.has("seabed_02") and _all_of(seabed_seen), "乾いた海底に溺れ傘と洗濯ばさみ蟹が出る")

	# 4. 回転斬り1回でレベル1の通勤浴槽の群れ(6体)をまとめて倒せる
	main.teleport_to_world_pos(Vector2(-2000, 0))   # 街には敵が入れないので、街の外で試す
	spawner.clear_all()
	var kills_before: int = main.kill_count
	spawner.spawn_specific_group(game_data.enemies_by_id["parlor_01"], player.global_position + Vector2(40, 0), 6)
	await physics_frame
	player.skill_cooldowns["skill_02"] = 0.0
	player.use_skill("skill_02")
	_check(main.kill_count - kills_before == 6, "回転斬り1回でレベル1の通勤浴槽6体をまとめて倒せた")

	# 5. 一度離れて戻ると同じ場所に同じ景色がある（決定論性の確認）
	var c0 = chunk_mgr.get_chunk(Vector2i(1, 0))
	_check(c0 != null and c0.is_configured, "区画(1,0)が生成されている")
	var snap_large_count: int = c0._large_items.size()
	var snap_first_pos: Vector2 = c0._large_items[0]["pos"] if snap_large_count > 0 else Vector2.ZERO
	var snap_tile_count: int = c0._tiles.size()
	main.teleport_to_world_pos(Vector2(25000, 25000))
	_check(chunk_mgr.get_chunk(Vector2i(1, 0)) == null, "遠くへ離れると区画(1,0)がプールへ回収される")
	main.teleport_to_world_pos(Vector2.ZERO)
	var c0_again = chunk_mgr.get_chunk(Vector2i(1, 0))
	_check(
		c0_again != null
		and c0_again._large_items.size() == snap_large_count
		and c0_again._tiles.size() == snap_tile_count
		and (snap_large_count == 0 or c0_again._large_items[0]["pos"].is_equal_approx(snap_first_pos)),
		"一度離れて戻ると、同じ区画にまったく同じ景色が再現される"
	)

	# 6. 世界の端の近くでもフローティング原点によりローカル座標が小さく保たれ震えない
	var edge_target := Vector2(layout.radius_px - 300.0, 0.0)
	main.teleport_to_world_pos(edge_target)
	_check(
		absf(player.global_position.x) < 2048.0 and absf(player.global_position.y) < 2048.0,
		"世界の端(x=%.0f)でもフローティング原点で描画座標が小さいまま (local=%s)" % [edge_target.x, str(player.global_position)]
	)
	# 円の端を超えようとしても押し戻される
	player.global_position += Vector2(2000.0, 0.0)
	main._process(0.016)
	_check(main.get_player_world_pos().length() <= layout.radius_px, "世界の円の外側には出られない")

	# 7. 同じ方向へ5分歩き続けても止まらず、メモリーが増え続けず、敵数も安定（1.0倍速 & 2.5倍速）
	main.teleport_to_world_pos(Vector2.ZERO)
	var mem_start := Performance.get_monitor(Performance.MEMORY_STATIC)
	var max_chunks_seen := 0
	var max_enemies_seen := 0
	var min_enemies_after_warmup := 999

	# 1.0倍速で300秒相当 + 2.5倍速で300秒相当を0.5秒刻みで連続歩行シミュレーション
	for phase in [1.0, 2.5]:
		game_data.debug_speed_multiplier = phase
		for step in range(600):
			var dt := 0.5
			var move_px: float = float(player.move_speed) * phase * dt
			player.global_position.x += move_px
			main._process(dt)
			spawner._physics_process(dt)
			var cc: int = chunk_mgr.get_active_chunk_count()
			var ec: int = spawner.get_active_count()
			max_chunks_seen = maxi(max_chunks_seen, cc)
			max_enemies_seen = maxi(max_enemies_seen, ec)
			if step > 10:
				min_enemies_after_warmup = mini(min_enemies_after_warmup, ec)
	game_data.debug_speed_multiplier = 1.0
	var mem_end := Performance.get_monitor(Performance.MEMORY_STATIC)
	var mem_growth_mb := (mem_end - mem_start) / (1024.0 * 1024.0)
	_check(max_chunks_seen <= chunk_mgr.get_pool_size(), "5分歩行(1倍+2.5倍速)で区画プール上限内を維持 (最大=%d / プール=%d)" % [max_chunks_seen, chunk_mgr.get_pool_size()])
	_check(max_enemies_seen <= spawner._max_enemies and min_enemies_after_warmup > 0, "5分歩行中、敵が増えすぎずいなくならない (最小=%d, 最大=%d)" % [min_enemies_after_warmup, max_enemies_seen])
	_check(mem_growth_mb < 16.0, "5分歩行(1倍+2.5倍速)でメモリーが増え続けない (増減=%.2f MB)" % mem_growth_mb)

	# 8. フィールドの設定ファイルを1つ足すだけで新しいフィールドが出る（確かめたら外す）
	var test_field_path := ProjectSettings.globalize_path("user://ota/data/field_defs/_temp_new_field.json")
	DirAccess.make_dir_recursive_absolute(test_field_path.get_base_dir())
	var tf := FileAccess.open(test_field_path, FileAccess.WRITE)
	tf.store_string('{"id":"iron","name":"試験用の第三の野","order":11,"stage":1,"sphere":10,"ambient_sound":"ambient_parlor_loop","colors":{"ground":"#efe9dc","prop":"#7da35c","accent":"#d6b25e"},"grounds":[{"id":"g1","is_night":false}],"large_props":[{"id":"p1","color":"#7da35c","display_height":110,"weight":1}],"small_props":[{"id":"s1","shape":"teacup","color":"#d6b25e","size":22}],"vignettes":[],"enemies":[{"id":"parlor_01","weight":1.0}]}')
	tf.close()
	game_data.reload_all()
	var s3: Dictionary = layout.sample_field(Vector2(0, 168480))  # 球10の中心(まだ作っていないアイロンの雪原)
	_check(String(s3["primary"]) == "iron" and String(game_data.field_defs["iron"].get("name", "")) == "試験用の第三の野", "フィールド設定ファイルを1つ足すだけで新しいフィールドが出現する (active=%s, s10=%s)" % [str(game_data.field_def_order), str(s3)])
	DirAccess.remove_absolute(test_field_path)
	game_data.reload_all()
	_check(String(game_data.field_defs.get("iron", {}).get("name", "")) != "試験用の第三の野", "確認後にテスト用フィールド設定ファイルをきれいに外せた")

	# 9. 設定ファイルの数値を変えるとゲームに反映される（user://ota/data/balance.json 経由で安全に検証）
	var ota_bal_path := ProjectSettings.globalize_path("user://ota/data/balance.json")
	DirAccess.make_dir_recursive_absolute(ota_bal_path.get_base_dir())
	var modified_bal: Dictionary = game_data.balance.duplicate(true)
	modified_bal["player"]["hp"] = 145
	var bf := FileAccess.open(ota_bal_path, FileAccess.WRITE)
	bf.store_string(JSON.stringify(modified_bal))
	bf.close()
	game_data.reload_all()
	_check(player.max_hp == 145, "設定ファイルの数値を変えるとゲーム内HPに即反映される (実測=%d)" % player.max_hp)
	DirAccess.remove_absolute(ota_bal_path)
	game_data.reload_all()
	_check(player.max_hp == 100, "設定を戻すと元の数値(100)に戻る (実測=%d)" % player.max_hp)

	main.queue_free()
	await process_frame

	if _errors.is_empty():
		print("=== STAGE 1 FULL VERIFICATION PASSED ===")
		quit(0)
	else:
		print("=== STAGE 1 VERIFICATION FAILED: %d errors ===" % _errors.size())
		quit(1)
