extends Node2D
## ゲーム本編の統括シーン。
## 前半は画面3つ分ほどの応接間の野で戦闘・技・演出・表示を動かし、
## 後半で ChunkManager / WorldLayout の広い世界へ差し替える。

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const SPAWNER_SCRIPT := preload("res://scripts/world/enemy_spawner.gd")
const DMG_NUM_SCRIPT := preload("res://scripts/effects/damage_number.gd")

const DMG_POOL_SIZE := 32
const PART1_ARENA_HALF := 1800.0  # 画面3つ分ほど（約3600px四方）

var player: CharacterBody2D
var camera: Camera2D
var spawner: Node2D
var hud: CanvasLayer
var pause_menu: CanvasLayer
var world_layer: Node2D
var effects_layer: Node2D

var kill_count: int = 0
var combo_count: int = 0
var _combo_timer: float = 0.0
var _combo_window: float = 3.0
var _fifty_announced: bool = false
var _last_landmark_world_pos: Vector2 = Vector2.ZERO
var _dmg_pool: Array[Node2D] = []

var _tex_day: Texture2D
var _tex_night: Texture2D


func _ready() -> void:
	_combo_window = float(GameData.get_spawn_setting("combo_seconds", 3.0))
	_tex_day = GameData.load_texture("res://assets/placeholder/ground_parlor_day.png")
	_tex_night = GameData.load_texture("res://assets/placeholder/ground_parlor_night.png")

	world_layer = Node2D.new()
	world_layer.name = "WorldLayer"
	world_layer.z_index = -20
	add_child(world_layer)

	var ground_node := Node2D.new()
	ground_node.name = "Part1ParlorGround"
	ground_node.draw.connect(_draw_part1_ground.bind(ground_node))
	world_layer.add_child(ground_node)
	ground_node.queue_redraw()
	_populate_part1_props()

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

	spawner.setup(player, self, self)
	spawner.set_field_override("parlor")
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
	hud.update_field_name(GameData.get_field_name("parlor"))
	AudioManager.play_ambient("ambient_parlor_loop")
	AudioManager.start_story_phone()


func _notification(what: int) -> void:
	# Androidの戻るボタン・アプリ切替（電話着信など）では終了せず一時停止を出す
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


func _process(delta: float) -> void:
	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo_count = 0
			hud.update_kills(kill_count, combo_count)

	# 画面3つ分の範囲内に収める（前半限定）
	player.global_position.x = clampf(player.global_position.x, -PART1_ARENA_HALF, PART1_ARENA_HALF)
	player.global_position.y = clampf(player.global_position.y, -PART1_ARENA_HALF, PART1_ARENA_HALF)
	player.is_on_night_ground = is_local_pos_night(player.global_position)


func _draw_part1_ground(node: Node2D) -> void:
	var tile := 512.0
	for gx in range(-4, 4):
		for gy in range(-4, 4):
			var rect := Rect2(gx * tile, gy * tile, tile, tile)
			var night := (gx >= 0 and gy < 0) or (gx < -1 and gy >= 1)
			var tex := _tex_night if night else _tex_day
			if tex != null:
				node.draw_texture_rect(tex, rect, false)
			else:
				node.draw_rect(rect, Color("#354057") if night else Color("#8fae72"), true)


func _populate_part1_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameData.get_world_setting("seed", 600600))
	var prop_paths := [
		"res://assets/placeholder/sofa.png",
		"res://assets/placeholder/clock.png",
		"res://assets/placeholder/door.png",
	]
	for i in range(28):
		var px := rng.randf_range(-PART1_ARENA_HALF + 200.0, PART1_ARENA_HALF - 200.0)
		var py := rng.randf_range(-PART1_ARENA_HALF + 200.0, PART1_ARENA_HALF - 200.0)
		if Vector2(px, py).length() < 260.0:
			continue
		var sp := Sprite2D.new()
		sp.texture = GameData.load_texture(prop_paths[i % prop_paths.size()])
		sp.position = Vector2(px, py)
		sp.scale = Vector2(0.45, 0.45)
		world_layer.add_child(sp)


func is_local_pos_night(local_pos: Vector2) -> bool:
	var gx := int(floor(local_pos.x / 512.0))
	var gy := int(floor(local_pos.y / 512.0))
	return (gx >= 0 and gy < 0) or (gx < -1 and gy >= 1)


func sample_field_at_local_pos(_local_pos: Vector2) -> Dictionary:
	return {"primary": "parlor", "secondary": "", "blend": 0.0}


func clamp_local_pos_inside_world(local_pos: Vector2, margin: float = 120.0) -> Vector2:
	var lim := PART1_ARENA_HALF - margin
	return Vector2(clampf(local_pos.x, -lim, lim), clampf(local_pos.y, -lim, lim))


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
	player.global_position = respawn_world
	hud.show_banner("お明かりを交換いたしました", 2.0)
