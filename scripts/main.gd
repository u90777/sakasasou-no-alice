extends Node2D
## ゲーム本編の統括シーン（段階1・後半：広い円形世界＋応接間の野＋乾いた海底＋境目＋目印）。
## フローティング原点（原点シフト）により、世界の端(半径524,288px)でも描画や動きが一切震えない。

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const WORLD_LAYOUT_SCRIPT := preload("res://scripts/world/world_layout.gd")
const CHUNK_MANAGER_SCRIPT := preload("res://scripts/world/chunk_manager.gd")
const SPAWNER_SCRIPT := preload("res://scripts/world/enemy_spawner.gd")
const DMG_NUM_SCRIPT := preload("res://scripts/effects/damage_number.gd")
const DEBUG_OVERLAY_SCRIPT := preload("res://scripts/ui/debug_overlay.gd")

const DMG_POOL_SIZE := 32
const ORIGIN_SHIFT_THRESHOLD := 4096.0  # これを超えたら原点シフトし、GPU座標を常に±4096以内に保つ

var layout: RefCounted
var chunk_manager: Node2D
var player: CharacterBody2D
var camera: Camera2D
var spawner: Node2D
var hud: CanvasLayer
var pause_menu: CanvasLayer
var debug_overlay: CanvasLayer
var effects_layer: Node2D

var world_origin: Vector2 = Vector2.ZERO
var kill_count: int = 0
var combo_count: int = 0
var _combo_timer: float = 0.0
var _combo_window: float = 3.0
var _fifty_announced: bool = false
var _last_landmark_world_pos: Vector2 = Vector2.ZERO
var _current_field_id: String = ""
var _compass_timer: float = 0.0
var _dmg_pool: Array[Node2D] = []


func _ready() -> void:
	_combo_window = float(GameData.get_spawn_setting("combo_seconds", 3.0))

	layout = WORLD_LAYOUT_SCRIPT.new()
	layout.refresh_from_data(GameData)
	GameData.data_reloaded.connect(_on_data_reloaded)

	chunk_manager = CHUNK_MANAGER_SCRIPT.new()
	chunk_manager.name = "ChunkManager"
	add_child(chunk_manager)
	chunk_manager.setup(layout)
	chunk_manager.landmark_discovered.connect(_on_landmark_discovered)

	spawner = SPAWNER_SCRIPT.new()
	spawner.name = "EnemySpawner"
	spawner.y_sort_enabled = true
	add_child(spawner)

	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	player.combat_provider = self
	add_child(player)

	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.enabled = true
	camera.position_smoothing_enabled = false
	player.add_child(camera)

	effects_layer = Node2D.new()
	effects_layer.name = "EffectsLayer"
	add_child(effects_layer)
	for i in range(DMG_POOL_SIZE):
		var dn := DMG_NUM_SCRIPT.new()
		dn.name = "DmgNum_%02d" % i
		effects_layer.add_child(dn)
		_dmg_pool.append(dn)

	hud = HUD_SCENE.instantiate()
	hud.name = "HUD"
	add_child(hud)

	pause_menu = PAUSE_SCENE.instantiate()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)

	# 確認用オーバーレイ（不要になったら下の3行を外すだけで綺麗に消せる）
	debug_overlay = DEBUG_OVERLAY_SCRIPT.new()
	debug_overlay.name = "DebugOverlay"
	add_child(debug_overlay)
	debug_overlay.teleport_requested.connect(teleport_to_world_pos)

	spawner.setup(player, self, self)
	spawner.enemy_defeated.connect(_on_enemy_defeated)

	player.hp_changed.connect(hud.update_hp)
	player.skill_cooldown_changed.connect(hud.update_skill_cooldown)
	player.player_died.connect(_on_player_died)
	player.player_respawned.connect(_on_player_respawned)

	hud.move_vector_changed.connect(func(v: Vector2) -> void:
		player.touch_move_vec = v
	)
	hud.attack_held_changed.connect(func(h: bool) -> void:
		player.touch_attack_held = h
	)
	hud.skill_pressed.connect(func(sid: String) -> void:
		player.use_skill(sid)
	)
	hud.pause_requested.connect(_open_pause)
	pause_menu.resumed.connect(func() -> void:
		hud.reset_inputs()
	)
	pause_menu.return_to_title.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/title.tscn")
	)

	hud.update_hp(player.current_hp, player.max_hp)
	hud.update_kills(0, 0)

	chunk_manager.update_around(Vector2.ZERO, world_origin, true)
	_update_field_and_compass(true)
	AudioManager.start_story_phone()


func _on_data_reloaded() -> void:
	_combo_window = float(GameData.get_spawn_setting("combo_seconds", 3.0))
	if layout != null:
		layout.refresh_from_data()
		if chunk_manager != null and player != null:
			chunk_manager.force_rebuild_all(get_player_world_pos(), world_origin)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not get_tree().paused and pause_menu != null:
			_open_pause()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if get_tree().paused:
			pause_menu.close_pause()
		else:
			_open_pause()


func _open_pause() -> void:
	if hud != null:
		hud.reset_inputs()
	if pause_menu != null:
		pause_menu.open_pause()


func get_player_world_pos() -> Vector2:
	return world_origin + player.global_position


func teleport_to_world_pos(target_world: Vector2) -> void:
	var max_r: float = float(layout.radius_px) - 64.0
	if target_world.length() > max_r:
		target_world = target_world.normalized() * max_r

	# 原点を対象座標の1024倍数へ揃え、ローカル座標を常に小さく保つ
	var cpx: float = float(layout.chunk_px)
	var snap_x: float = floorf(target_world.x / cpx) * cpx
	var snap_y: float = floorf(target_world.y / cpx) * cpx
	world_origin = Vector2(snap_x, snap_y)
	player.global_position = target_world - world_origin
	spawner.clear_all()
	chunk_manager.force_rebuild_all(target_world, world_origin)
	_update_field_and_compass(true)


func _process(delta: float) -> void:
	if player == null:
		return

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo_count = 0
			hud.update_kills(kill_count, combo_count)

	# 円形世界の端（濃い霧）を超えられないように制限
	var world_pos := get_player_world_pos()
	var max_r: float = float(layout.radius_px) - 64.0
	if world_pos.length() > max_r:
		var clamped: Vector2 = world_pos.normalized() * max_r
		player.global_position = clamped - world_origin
		world_pos = clamped

	# フローティング原点シフト：ローカル座標が4096を超えたら全要素をシフト
	if absf(player.global_position.x) > ORIGIN_SHIFT_THRESHOLD or absf(player.global_position.y) > ORIGIN_SHIFT_THRESHOLD:
		var cpx: float = float(layout.chunk_px)
		var shift_x: float = floorf(player.global_position.x / cpx) * cpx
		var shift_y: float = floorf(player.global_position.y / cpx) * cpx
		var shift := Vector2(shift_x, shift_y)
		if shift.length_squared() > 0.0:
			world_origin += shift
			player.global_position -= shift
			chunk_manager.shift_origin(-shift, world_origin)
			spawner.shift_origin(-shift)
			for dn in _dmg_pool:
				if dn.is_active():
					dn.global_position -= shift

	chunk_manager.update_around(get_player_world_pos(), world_origin, false)

	_compass_timer -= delta
	if _compass_timer <= 0.0:
		_compass_timer = 0.2
		_update_field_and_compass(false)


func _update_field_and_compass(force_field_update: bool) -> void:
	var wpos := get_player_world_pos()
	var sample: Dictionary = layout.sample_field(wpos)
	var fid := String(sample["primary"])
	player.is_on_night_ground = bool(sample.get("is_night", false))

	var display_name := GameData.get_field_name(fid)
	if bool(sample.get("is_border", false)) and String(sample.get("secondary", "")) != "":
		display_name = "%s ／ %s（境目）" % [
			GameData.get_field_name(fid),
			GameData.get_field_name(String(sample["secondary"])),
		]
	hud.update_field_name(display_name)

	if force_field_update or fid != _current_field_id:
		_current_field_id = fid
		var fdef := GameData.get_field_def(fid)
		var amb := String(fdef.get("ambient_sound", "ambient_parlor_loop"))
		AudioManager.play_ambient(amb)

	var nearest_lm: Dictionary = layout.find_nearest_unvisited_landmark(wpos, chunk_manager.visited_landmarks)
	if not nearest_lm.is_empty():
		var to_lm: Vector2 = Vector2(nearest_lm["world_pos"]) - wpos
		var hour: int = WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(to_lm)
		hud.update_compass(true, hour, to_lm.angle(), to_lm.length())
	else:
		hud.update_compass(false, 12, 0.0, 0.0)

	if debug_overlay != null:
		debug_overlay.update_stats(
			wpos,
			display_name,
			chunk_manager.get_active_chunk_count(),
			spawner.get_active_count()
		)


func is_local_pos_night(local_pos: Vector2) -> bool:
	var sample: Dictionary = layout.sample_field(world_origin + local_pos)
	return bool(sample.get("is_night", false))


func sample_field_at_local_pos(local_pos: Vector2) -> Dictionary:
	return layout.sample_field(world_origin + local_pos)


func clamp_local_pos_inside_world(local_pos: Vector2, margin: float = 180.0) -> Vector2:
	var w := world_origin + local_pos
	var lim: float = float(layout.radius_px) - margin
	if w.length() > lim:
		w = w.normalized() * lim
	return w - world_origin


func get_active_enemies() -> Array:
	return spawner.get_active_enemies() if spawner != null else []


func get_respawn_world_pos() -> Vector2:
	return _last_landmark_world_pos


func spawn_damage_number(pos: Vector2, amount: int, kind: String) -> void:
	for dn in _dmg_pool:
		if not dn.is_active():
			dn.show_number(pos, amount, kind)
			return
	if _dmg_pool.size() > 0:
		_dmg_pool[0].show_number(pos, amount, kind)


func _on_landmark_discovered(landmark_name: String, world_pos: Vector2) -> void:
	_last_landmark_world_pos = world_pos
	hud.show_banner("目印を確認いたしました：%s" % landmark_name, 3.6)


func _on_enemy_defeated(_enemy_id: String, _world_pos: Vector2) -> void:
	kill_count += 1
	combo_count = (combo_count + 1) if _combo_timer > 0.0 else 1
	_combo_timer = _combo_window
	hud.update_kills(kill_count, combo_count)

	if kill_count == 50 and not _fifty_announced:
		_fifty_announced = true
		AudioManager.play_sfx("fifty_done", 0.0)
		hud.show_banner(GameData.get_text("kill50", "お手入れが完了いたしました"), 5.0)


func _on_player_died() -> void:
	hud.show_banner(GameData.get_text("defeated", "お明かりを交換しております"), 2.2)


func _on_player_respawned(respawn_world: Vector2) -> void:
	teleport_to_world_pos(respawn_world)
	hud.show_banner("お明かりを交換いたしました", 2.0)
