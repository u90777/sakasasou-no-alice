extends Node2D
## ゲーム本編の統括シーン（段階1〜3：円形世界・レベル成長・装備＆素材・分解強化・仮縫い・伝説6効果・技の樹・手ごたえ調整・ステレオBGM）。
## フローティング原点（原点シフト）により、世界の端(半径524,288px)でも描画や動きが一切震えない。

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const INVENTORY_SCENE := preload("res://scenes/ui/inventory_ui.tscn")
const SKILL_TREE_SCENE := preload("res://scenes/ui/skill_tree_ui.tscn")
const WORLD_LAYOUT_SCRIPT := preload("res://scripts/world/world_layout.gd")
const CHUNK_MANAGER_SCRIPT := preload("res://scripts/world/chunk_manager.gd")
const SPAWNER_SCRIPT := preload("res://scripts/world/enemy_spawner.gd")
const DMG_NUM_SCRIPT := preload("res://scripts/effects/damage_number.gd")
const HIT_SPARKS_SCRIPT := preload("res://scripts/effects/hit_sparks.gd")
const STAGE3_FX_SCRIPT := preload("res://scripts/effects/stage3_combat_effects.gd")
const ATMOSPHERE_SCRIPT := preload("res://scripts/world/atmosphere_layer.gd")
const FINISH_SCRIPT := preload("res://scripts/world/finish_layer.gd")
const LOOT_DROP_SCRIPT := preload("res://scripts/world/loot_drop.gd")
const PLAYER_STATE_SCRIPT := preload("res://scripts/systems/player_state.gd")
const REBIRTH_SCRIPT := preload("res://scripts/systems/rebirth.gd")
const LOOT_ROLLER_SCRIPT := preload("res://scripts/systems/loot_roller.gd")
const CRAFT_SYS_SCRIPT := preload("res://scripts/systems/craft_system.gd")
const SKILL_TREE_SYS_SCRIPT := preload("res://scripts/systems/skill_tree_system.gd")
const FEATURE_HUB := preload("res://scripts/features/feature_hub.gd")
const DEBUG_OVERLAY_SCRIPT := preload("res://scripts/ui/debug_overlay.gd")

const PLAYER_ACT := preload("res://scripts/systems/action.gd")
const DMG_POOL_SIZE := 32
const LOOT_POOL_SIZE := 48
const ORIGIN_SHIFT_THRESHOLD := 4096.0

var layout: RefCounted
var player_state: RefCounted
var chunk_manager: Node2D
var loot_layer: Node2D
var stage3_fx: Node2D
var player: CharacterBody2D
var camera: Camera2D
var spawner: Node2D
var hud: CanvasLayer
var pause_menu: CanvasLayer
var inventory_ui: CanvasLayer
var skill_tree_ui: CanvasLayer
var debug_overlay: CanvasLayer
var atmosphere_layer: CanvasLayer
var finish_layer: CanvasLayer
var effects_layer: Node2D
var hit_sparks: Node2D

var features: Node2D                 # 段階4〜6の遊び(街、仲間、出来事、裁判、保存)
var hazards: Node2D                  # 敵の弾や落ちてくる物の層
var shake_scale: float = 1.0         # 設定の「画面の揺れ」

var world_origin: Vector2 = Vector2.ZERO
var kill_count: int = 0
var combo_count: int = 0
var _combo_timer: float = 0.0
var _combo_window: float = 3.0
var _fifty_announced: bool = false
var _last_landmark_world_pos: Vector2 = Vector2.ZERO
var _current_field_id: String = ""
var _compass_timer: float = 0.0
var _step_dust_timer: float = 0.0
var _shake_timer: float = 0.0
var _slow_t: float = 0.0                # 敵の時間がゆっくりになっている残り
var _tilt_t: float = 0.0
var _zoom: float = 1.0
var _kick: float = 0.0
var _word_last: String = ""
var _word_ms: int = 0
var _shake_strength: float = 0.0
var _hitstop_timer: float = 0.0
var _dmg_pool: Array[Node2D] = []
var _loot_pool: Array[Node2D] = []


func _ready() -> void:
	_combo_window = float(GameData.get_spawn_setting("combo_seconds", 3.0))

	layout = WORLD_LAYOUT_SCRIPT.new()
	layout.refresh_from_data(GameData)
	GameData.data_reloaded.connect(_on_data_reloaded)

	player_state = PLAYER_STATE_SCRIPT.new()
	player_state.reset(GameData)

	features = FEATURE_HUB.new()
	features.name = "Features"
	features.prepare(self)

	chunk_manager = CHUNK_MANAGER_SCRIPT.new()
	chunk_manager.name = "ChunkManager"
	add_child(chunk_manager)
	chunk_manager.setup(layout)
	chunk_manager.landmark_discovered.connect(_on_landmark_discovered)
	add_child(features)

	loot_layer = Node2D.new()
	loot_layer.name = "LootLayer"
	loot_layer.y_sort_enabled = true
	add_child(loot_layer)
	for i in range(LOOT_POOL_SIZE):
		var ld := LOOT_DROP_SCRIPT.new()
		ld.name = "LootDrop_%02d" % i
		loot_layer.add_child(ld)
		ld.picked_up.connect(_on_loot_picked_up)
		ld.inventory_full_touched.connect(_on_loot_inventory_full)
		_loot_pool.append(ld)

	spawner = SPAWNER_SCRIPT.new()
	spawner.name = "EnemySpawner"
	spawner.y_sort_enabled = true
	add_child(spawner)

	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	player.combat_provider = self
	add_child(player)
	player.bind_player_state(player_state)

	stage3_fx = STAGE3_FX_SCRIPT.new()
	stage3_fx.name = "Stage3CombatEffects"
	add_child(stage3_fx)
	stage3_fx.setup(player, self)

	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.enabled = true
	camera.position_smoothing_enabled = false
	player.add_child(camera)

	effects_layer = Node2D.new()
	effects_layer.name = "EffectsLayer"
	add_child(effects_layer)

	hit_sparks = HIT_SPARKS_SCRIPT.new()
	hit_sparks.name = "HitSparks"
	effects_layer.add_child(hit_sparks)

	for i in range(DMG_POOL_SIZE):
		var dn := DMG_NUM_SCRIPT.new()
		dn.name = "DmgNum_%02d" % i
		effects_layer.add_child(dn)
		_dmg_pool.append(dn)

	atmosphere_layer = ATMOSPHERE_SCRIPT.new()
	atmosphere_layer.name = "AtmosphereLayer"
	add_child(atmosphere_layer)
	finish_layer = FINISH_SCRIPT.new()
	finish_layer.name = "FinishLayer"
	add_child(finish_layer)

	hud = HUD_SCENE.instantiate()
	hud.name = "HUD"
	add_child(hud)

	inventory_ui = INVENTORY_SCENE.instantiate()
	inventory_ui.name = "InventoryUI"
	add_child(inventory_ui)
	inventory_ui.bind_state(player_state)
	inventory_ui.closed.connect(func() -> void:
		hud.reset_inputs()
	)

	skill_tree_ui = SKILL_TREE_SCENE.instantiate()
	skill_tree_ui.name = "SkillTreeUI"
	add_child(skill_tree_ui)
	skill_tree_ui.bind_state(player_state)
	skill_tree_ui.closed.connect(func() -> void:
		hud.reset_inputs()
	)

	pause_menu = PAUSE_SCENE.instantiate()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)

	# 確認用オーバーレイ（不要になったら下の3行を外すだけで綺麗に消せる）
	debug_overlay = DEBUG_OVERLAY_SCRIPT.new()
	debug_overlay.name = "DebugOverlay"
	add_child(debug_overlay)
	debug_overlay.teleport_requested.connect(teleport_to_world_pos)

	spawner.setup(player, self, self)
	spawner.enemy_defeated_detail.connect(_on_enemy_defeated_detail)

	player.hp_changed.connect(hud.update_hp)
	player.skill_cooldown_changed.connect(hud.update_skill_cooldown)
	player.gauge_changed.connect(hud.update_gauge)
	player.rolled.connect(func(_p: bool) -> void: hud.update_roll(PLAYER_ACT.num("roll/cooldown_sec", 0.75) if not _p else 0.0))
	player.player_died.connect(_on_player_died)
	player.player_respawned.connect(_on_player_respawned)
	player.hit_landed.connect(func(_w: bool) -> void: spawner.note_fight())
	# 敵がいなくても、攻撃を押していれば、次の敵が集まってくる
	player.acted.connect(func(kind: String) -> void:
		if kind in ["attack", "skill"]:
			spawner.note_fight())

	player_state.leveled_up.connect(_on_player_leveled_up)
	player_state.state_changed.connect(_sync_hud_from_state)

	hud.move_vector_changed.connect(func(v: Vector2) -> void:
		player.touch_move_vec = v
	)
	hud.attack_held_changed.connect(func(h: bool) -> void:
		player.touch_attack_held = h
		if h:
			player.tap_attack()
	)
	hud.skill_pressed.connect(func(sid: String) -> void:
		player.use_skill(sid)
	)
	hud.roll_pressed.connect(func() -> void: player.roll())
	hud.ult_pressed.connect(func() -> void: player.use_ult())
	hud.kit_pressed.connect(func() -> void: player.swap_kit())
	player.kit_swapped.connect(func(_n: int) -> void: hud.kit_changed(player_state))
	hud.pause_requested.connect(_open_pause)
	hud.inventory_requested.connect(_open_inventory)
	hud.skill_tree_requested.connect(_open_skill_tree)
	pause_menu.resumed.connect(func() -> void:
		hud.reset_inputs()
	)
	pause_menu.menu_requested.connect(func() -> void: features.pages.menu())
	pause_menu.settings_requested.connect(func() -> void: features.pages.settings())
	pause_menu.quit_app.connect(func() -> void:
		features.save("quit")
		get_tree().quit()
	)
	pause_menu.return_to_title.connect(func() -> void:
		features.save("title")
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/title.tscn")
	)

	hud.update_hp(player.current_hp, player.max_hp)
	hud.update_kills(0, 0)
	_sync_hud_from_state()

	chunk_manager.update_around(Vector2.ZERO, world_origin, true)
	_update_field_and_compass(true)
	AudioManager.start_story_phone()
	features.start()
	hazards = features.hazards


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _sync_hud_from_state() -> void:
	if hud == null or player_state == null:
		return
	hud.update_level_exp(
		player_state.level,
		player_state.exp,
		player_state.get_exp_to_next(),
		player_state.max_level
	)
	hud.update_bag_count(player_state.inventory.size(), player_state.INVENTORY_CAPACITY)
	for ld in _loot_pool:
		ld.set_pickup_range_multiplier(player.pickup_range_mult)


func _on_data_reloaded() -> void:
	_combo_window = float(GameData.get_spawn_setting("combo_seconds", 3.0))
	if layout != null:
		layout.refresh_from_data()
		if chunk_manager != null and player != null:
			chunk_manager.force_rebuild_all(get_player_world_pos(), world_origin)
	if player != null:
		player.reload_stats()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if features != null and features.quests != null:
			features.save("background")
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _close_feature_ui(what == NOTIFICATION_WM_GO_BACK_REQUEST):
			return
		if skill_tree_ui != null and skill_tree_ui.is_open():
			skill_tree_ui.close_tree()
			return
		if inventory_ui != null and inventory_ui.is_open():
			inventory_ui.close_inventory()
			return
		if not get_tree().paused and pause_menu != null:
			_open_pause()


## 段階4〜6の画面が開いているとき、戻る操作で閉じる。何か開いていたら true。
func _close_feature_ui(back: bool) -> bool:
	if features == null or features.panel == null:
		return false
	if features.alice != null and features.alice.ui.is_open():
		if back:
			features.alice.ui.advance()
		return true
	if features.dialogue.is_open():
		if back:
			features.dialogue.back()
		return true
	if features.panel.is_open():
		if back:
			features.panel.back()
		return true
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _close_feature_ui(true):
				pass
			elif skill_tree_ui != null and skill_tree_ui.is_open():
				skill_tree_ui.close_tree()
			elif inventory_ui != null and inventory_ui.is_open():
				inventory_ui.close_inventory()
			elif get_tree().paused:
				pause_menu.close_pause()
			else:
				_open_pause()
		elif event.keycode == KEY_E and not get_tree().paused:
			features.interact(features.action)
		elif event.keycode == KEY_I or event.keycode == KEY_TAB:
			if inventory_ui != null:
				if inventory_ui.is_open():
					inventory_ui.close_inventory()
				elif not get_tree().paused:
					_open_inventory("gear")
		elif event.keycode == KEY_K:
			if skill_tree_ui != null:
				if skill_tree_ui.is_open():
					skill_tree_ui.close_tree()
				elif not get_tree().paused:
					_open_skill_tree()


func _open_pause() -> void:
	Engine.time_scale = 1.0
	if hud != null:
		hud.reset_inputs()
	if pause_menu != null:
		pause_menu.open_pause()


func _open_inventory(initial_tab: String = "gear") -> void:
	Engine.time_scale = 1.0
	if hud != null:
		hud.reset_inputs()
	if inventory_ui != null:
		inventory_ui.open_inventory(initial_tab)


func _open_skill_tree() -> void:
	Engine.time_scale = 1.0
	if hud != null:
		hud.reset_inputs()
	if skill_tree_ui != null:
		skill_tree_ui.open_tree()


func get_player_world_pos() -> Vector2:
	return world_origin + player.global_position


func teleport_to_world_pos(target_world: Vector2) -> void:
	# 落ちている物は、移動の前に拾っておく(持ち物がいっぱいの装備だけは残せない)
	for ld in _loot_pool:
		if ld.is_active_drop and (ld.drop_kind == "material" or not player_state.is_inventory_full()):
			_on_loot_picked_up(ld, ld.drop_kind, ld.payload)
	var max_r: float = float(layout.radius_px) - 64.0
	if target_world.length() > max_r:
		target_world = target_world.normalized() * max_r

	var cpx: float = float(layout.chunk_px)
	var snap_x: float = floorf(target_world.x / cpx) * cpx
	var snap_y: float = floorf(target_world.y / cpx) * cpx
	world_origin = Vector2(snap_x, snap_y)
	player.global_position = target_world - world_origin
	spawner.clear_all()
	if stage3_fx != null:
		stage3_fx.clear_all()
	for ld in _loot_pool:
		ld.deactivate()
	chunk_manager.force_rebuild_all(target_world, world_origin)
	_update_field_and_compass(true)
	if features != null and features.objects != null:
		features.on_teleported()


func set_respawn_world(p: Vector2) -> void:
	_last_landmark_world_pos = p


func trigger_camera_shake(strength: float = 4.0, duration: float = 0.14) -> void:
	_shake_strength = maxf(_shake_strength, strength * shake_scale)
	_shake_timer = maxf(_shake_timer, duration)


func trigger_hitstop(duration: float) -> void:
	if duration <= 0.0 or DisplayServer.get_name() == "headless":
		return
	_hitstop_timer = maxf(_hitstop_timer, duration)
	Engine.time_scale = 0.18


# ---------------- 戦いのキレ(回避、大技、文字)
func slow_foes(sec: float) -> void:
	_slow_t = maxf(_slow_t, sec)


## 敵と、敵の弾の時間の進み方
func foe_time() -> float:
	return PLAYER_ACT.num("perfect/slow_k", 0.25) if _slow_t > 0.0 else 1.0


func spawn_word(pos: Vector2, text: String, col: Color) -> void:
	# 同じ言葉が重なって読めなくならないように、少し間をあける
	if text == _word_last and Time.get_ticks_msec() - _word_ms < 260:
		return
	_word_last = text
	_word_ms = Time.get_ticks_msec()
	for dn in _dmg_pool:
		if not dn.is_active():
			dn.show_word(pos, text, col)
			return


## 大技の間、画面をゆっくり少しだけ傾けて戻す(「画面の揺れ」の設定に従う)
func on_ult(sec: float) -> void:
	_tilt_t = sec
	spawn_word(player.global_position + Vector2(0, -120), "逆さ葬", Color("#ffe08a"))


## 剣で弾いた
func on_clash(pos: Vector2) -> void:
	spawn_word(pos + Vector2(0, -70), "弾き!", Color("#ffffff"))
	if hit_sparks != null:
		hit_sparks.spawn_clash(pos + Vector2(0, -24))
	trigger_hitstop(0.09)
	trigger_camera_shake(7.0, 0.16)


## 戦いの間は少し寄る。主との戦いは、全体が見えるように寄らない
func _tick_zoom(delta: float) -> void:
	finish_layer.set_air(Color(String(atmosphere_layer._air.get("ray", "#ffeab8"))), atmosphere_layer._blend_night)
	_kick = maxf(0.0, _kick - delta * 0.35)
	var want := 1.0
	if player.in_fight() and not player.is_dead and shake_scale > 0.0:
		want = PLAYER_ACT.num("feel/zoom", 1.14)
		for e in spawner.get_active_enemies():
			if e.is_big():
				want = 1.0
				break
	_zoom = lerpf(_zoom, want, 1.0 - exp(-delta * 3.0))
	camera.zoom = Vector2.ONE * (_zoom + _kick)


func on_hit_impact(local_pos: Vector2, is_heavy: bool, dir: Vector2 = Vector2.ZERO) -> void:
	if is_heavy:
		_kick = PLAYER_ACT.num("feel/zoom_heavy", 0.035) * shake_scale
	if hit_sparks != null:
		if dir != Vector2.ZERO:
			hit_sparks.spawn_cut(local_pos + Vector2(0, -26), dir, is_heavy)
		hit_sparks.spawn_hit_sparks(local_pos, is_heavy)
	if is_heavy:
		var s: float = float(GameData.combat_feel.get("hit_shake_strength", 3.4))
		var d: float = float(GameData.combat_feel.get("hit_shake_duration", 0.09))
		trigger_camera_shake(s, d)


func spawn_homing_plates(local_pos: Vector2, damage: int, count: int = 4) -> void:
	if stage3_fx != null:
		stage3_fx.spawn_homing_plates(local_pos, damage, count)


func spawn_milk_puddle(local_pos: Vector2, duration: float, heal_per_tick: int) -> void:
	if stage3_fx != null:
		stage3_fx.spawn_milk_puddle(local_pos, duration, heal_per_tick)


func _process(delta: float) -> void:
	if player == null:
		return

	# 撃破時の短い間（ヒットストップ：combat_feel.jsonで調整可能）
	if _hitstop_timer > 0.0:
		var real_dt: float = delta / maxf(Engine.time_scale, 0.05)
		_hitstop_timer -= real_dt
		if _hitstop_timer <= 0.0:
			_hitstop_timer = 0.0
			Engine.time_scale = 1.0

	_tick_zoom(delta)
	_slow_t = maxf(0.0, _slow_t - delta)
	hud.set_slow(_slow_t > 0.0)
	if _tilt_t > 0.0:
		_tilt_t = maxf(0.0, _tilt_t - delta)
		var tk := sin(PI * clampf(_tilt_t / PLAYER_ACT.num("ult/air_sec", 0.75), 0.0, 1.0)) if _tilt_t > 0.0 else 0.0
		camera.ignore_rotation = false
		camera.rotation = 0.09 * tk * shake_scale

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = _shake_strength * (_shake_timer / 0.18)
		camera.offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
		if _shake_timer <= 0.0:
			camera.offset = Vector2.ZERO
			_shake_strength = 0.0

	if player.velocity.length() > 35.0 and not player.is_dead:
		_step_dust_timer -= delta
		if _step_dust_timer <= 0.0:
			_step_dust_timer = 0.18
			if hit_sparks != null:
				hit_sparks.spawn_step_dust(player.global_position, _current_field_id == "seabed")

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo_count = 0
			hud.update_kills(kill_count, combo_count)

	var world_pos := get_player_world_pos()
	var max_r: float = float(layout.radius_px) - 64.0
	if world_pos.length() > max_r:
		var clamped: Vector2 = world_pos.normalized() * max_r
		player.global_position = clamped - world_origin
		world_pos = clamped

	if absf(player.global_position.x) > ORIGIN_SHIFT_THRESHOLD or absf(player.global_position.y) > ORIGIN_SHIFT_THRESHOLD:
		var cpx: float = float(layout.chunk_px)
		var shift_x: float = floorf(player.global_position.x / cpx) * cpx
		var shift_y: float = floorf(player.global_position.y / cpx) * cpx
		var shift := Vector2(shift_x, shift_y)
		if shift.length_squared() > 0.0:
			world_origin += shift
			player.global_position -= shift
			player.adv.shift(-shift)
			chunk_manager.shift_origin(-shift, world_origin)
			spawner.shift_origin(-shift)
			features.sync_origin()
			if stage3_fx != null:
				stage3_fx.shift_origin(-shift)
			for ld in _loot_pool:
				if ld.is_active_drop:
					ld.shift_origin(-shift)
			if hit_sparks != null:
				hit_sparks.shift_origin(-shift)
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
	var is_night: bool = bool(sample.get("is_night", false))
	# 夜の側の地面か、時間帯が夜なら、頭の明かりがまわりを照らす
	player.is_on_night_ground = is_night or is_world_dark()
	if atmosphere_layer != null:
		atmosphere_layer.set_environment(fid, is_night)

	layout.level_add = maxi(0, int(player_state.level) - int(player_state.GROWN))
	var lv_range: Vector2i = layout.get_enemy_level_range_at(wpos)
	if features != null and features.deep != null and features.deep.enemy_level_floor() > 0:
		lv_range = Vector2i.ONE * int(features.deep.enemy_level_floor())
	if fid == "hole":
		lv_range = Vector2i.ZERO
	var lv_str := "Lv.%d〜%d" % [lv_range.x, lv_range.y] if lv_range.x != lv_range.y else "Lv.%d" % lv_range.x
	var display_name := "%s（%s）" % [GameData.get_field_name(fid), lv_str]
	if fid == "hole":
		display_name = "……"
	if bool(sample.get("is_border", false)) and String(sample.get("secondary", "")) != "":
		display_name = "%s ／ %s（境目・%s）" % [
			GameData.get_field_name(fid),
			GameData.get_field_name(String(sample["secondary"])),
			lv_str,
		]
	var in_room: bool = features != null and features.life != null and features.life.rooms.active()
	if in_room:
		display_name = String(features.life.rooms.spec.get("title", ""))
	hud.update_field_name(display_name)

	if force_field_update or fid != _current_field_id:
		_current_field_id = fid
		var fdef := GameData.get_field_def(fid)
		var amb := String(fdef.get("ambient_sound", "ambient_parlor_loop"))
		if features == null or features.music == null:
			AudioManager.play_field_music(fid)
		AudioManager.play_ambient(amb)

	var nearest_lm: Dictionary = layout.find_nearest_unvisited_landmark(wpos, chunk_manager.visited_landmarks)
	if not nearest_lm.is_empty() and not in_room:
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


func get_enemy_level_at_local_pos(local_pos: Vector2) -> int:
	layout.level_add = maxi(0, int(player_state.level) - int(player_state.GROWN))
	if features != null and features.deep != null and features.deep.enemy_level_floor() > 0:
		return features.deep.enemy_level_floor()
	return layout.get_enemy_level_at(world_origin + local_pos)


func clamp_local_pos_inside_world(local_pos: Vector2, margin: float = 180.0) -> Vector2:
	var w := world_origin + local_pos
	var lim: float = float(layout.radius_px) - margin
	if w.length() > lim:
		w = w.normalized() * lim
	return w - world_origin


func get_active_enemies() -> Array:
	var out: Array = spawner.get_active_enemies() if spawner != null else []
	if features != null and features.events != null:
		for t in features.events.targets:
			if is_instance_valid(t) and t.alive:
				out.append(t)
		if features.court.running and features.court.judge != null:
			out.append(features.court.judge)
		if features.fin != null:
			out.append_array(features.fin.targets())
		if features.again != null:
			out.append_array(features.again.targets())
	return out


# ---------------- 段階4以降: 敵の部品からの問い合わせ
func is_world_dark() -> bool:
	return features != null and features.ws != null and features.part_name() == "夜"


## 応接間の野は、地面の昼と夜が先。ほかは時間帯のとおり。朝は、元の割合のままにする。
func get_day_part_at(local_pos: Vector2, field_id: String) -> String:
	var part: String = features.part_name()
	if part == "朝":
		return ""
	if field_id == "parlor" and is_local_pos_night(local_pos):
		return "夜"
	return part


## 今の天気の名前(ほかの敵、魚、採集物の出る条件)
func get_weather_name() -> String:
	return features.weather_name() if features != null and features.ws != null else "晴れ"


## 倒さずに手に入る素材(おじぎをして帰る敵など)
func drop_material_of(eid: String, local_pos: Vector2) -> void:
	var m: Dictionary = GameData.materials_by_enemy.get(eid, {})
	if not m.is_empty():
		spawn_material_drop_at({"id": String(m["id"]), "name": String(m["name"]), "count": 1}, local_pos)


func is_spawn_blocked(local_pos: Vector2, margin: float = 60.0) -> bool:
	return features != null and features.court != null and features.is_reserved_world(world_origin + local_pos, margin)


## 主人公の近くにある街の範囲。敵を入れないために使う
func town_rects_near() -> Array:
	var wp := get_player_world_pos()
	return FEATURE_HUB.CHUNK.town_rects.filter(func(r: Rect2) -> bool: return r.grow(2000.0).has_point(wp))


func get_enemy_hp_mult() -> float:
	return features.enemy_hp_mult()


func get_enemy_speed_mult() -> float:
	if features.events == null:
		return 1.0
	return features.events.enemy_speed_mult() * (0.85 if features.life.flag("slow_foes") else 1.0)


func notice_mult() -> float:
	return 0.5 if features.life != null and features.life.flag("unseen") else 1.0


func hurt_mult() -> float:
	return (features.life.hurt_mult() if features.life != null else 1.0) * (features.days.hurt_mult() if features.days != null else 1.0)


func guarded() -> bool:
	return features.days != null and features.days.guarding()


func try_revive() -> bool:
	return features.life != null and features.life.try_revive()


func get_damage_mult_for(enemy: Node) -> float:
	return features.damage_mult_for(enemy)


func get_respawn_world_pos() -> Vector2:
	return _last_landmark_world_pos


func spawn_damage_number(pos: Vector2, amount: int, kind: String) -> void:
	for dn in _dmg_pool:
		if not dn.is_active():
			dn.show_number(pos, amount, kind)
			return
	if _dmg_pool.size() > 0:
		_dmg_pool[0].show_number(pos, amount, kind)


func spawn_gear_drop_at(item: Dictionary, local_pos: Vector2) -> Node2D:
	var ld := _acquire_loot_drop()
	if ld == null:
		return null
	ld.set_pickup_range_multiplier(player.pickup_range_mult)
	ld.activate_gear(item, local_pos, player, player_state)
	var rarity: String = String(item.get("rarity", "普通"))
	AudioManager.play_sfx(LOOT_ROLLER_SCRIPT.get_rarity_sound(rarity), 0.03)
	if rarity == "伝説":
		trigger_camera_shake(6.5, 0.28)
		hud.show_banner("伝説の装備が落ちました：%s" % String(item.get("name", "")), 4.2)
	return ld


func spawn_material_drop_at(mat_drop: Dictionary, local_pos: Vector2) -> Node2D:
	var ld := _acquire_loot_drop()
	if ld == null:
		return null
	ld.set_pickup_range_multiplier(player.pickup_range_mult)
	ld.activate_material(mat_drop, local_pos, player, player_state)
	return ld


func _acquire_loot_drop() -> Node2D:
	for ld in _loot_pool:
		if not ld.is_active_drop:
			return ld
	return _loot_pool[0] if _loot_pool.size() > 0 else null


func _on_loot_picked_up(_drop_node: Node2D, kind: String, payload: Dictionary) -> void:
	AudioManager.play_sfx("pickup", 0.04)
	take_loot(kind, payload)


## 段階8: 道の上では敵が1.5倍
func spawn_mult() -> float:
	return float(GameData.world_tree.get("path_enemy_multiplier", 1.5)) if features != null and features.deep != null and not features.deep.paths.here.is_empty() else 1.0


## 仲間も回復する(魔法使いの温かい牛乳)
func heal_party(pct: float) -> void:
	for c in features.companions:
		if not c.is_dead:
			c.hp = mini(c.max_hp, c.hp + int(float(c.max_hp) * pct))


func take_loot(kind: String, payload: Dictionary, direct: bool = false) -> void:
	if not direct and features.deep != null and features.deep.maze.active():
		features.deep.maze.put(kind, payload)
		hud.whisper("包みに入れました: %s" % String(payload.get("name", "")), Color("#d8ccb4"), 1.6)
		return
	if kind == "material":
		var mid: String = String(payload.get("id", ""))
		var cnt: int = int(payload.get("count", 1))
		cnt += player.fx.on_pick(true)
		var total: int = player_state.add_material(mid, cnt)
		hud.whisper("素材 +%d：%s（計 %d）" % [cnt, String(payload.get("name", "")), total], Color("#e7d2a8"), 2.0)
	elif kind == "gear":
		player.fx.on_pick(false)
		features.log_gear(payload)
		# 段階3：自動分解設定に合致した装備はそのままほこりへ変換
		if CRAFT_SYS_SCRIPT.should_auto_dismantle(payload, player_state):
			var d_gain: int = CRAFT_SYS_SCRIPT.get_disassemble_dust(payload, GameData)
			player_state.dust += d_gain
			player_state.state_changed.emit()
			hud.whisper("自動分解：%s → 銀貨 +%d（計 %d）" % [String(payload.get("name", "")), d_gain, player_state.dust], Color("#d8ccb4"), 2.1)
			return
		if player_state.add_gear(payload):
			var rar: String = String(payload.get("rarity", "普通"))
			hud.whisper(
				"拾いました：【%s】%s (Lv.%d)" % [rar, String(payload.get("name", "")), int(payload.get("level", 1))],
				LOOT_ROLLER_SCRIPT.get_rarity_color(rar),
				2.4
			)


func _on_loot_inventory_full(_drop_node: Node2D, _payload: Dictionary) -> void:
	hud.show_banner(
		GameData.get_text("inventory_full", "お持ち物がいっぱいです。分解すると空きができます"),
		2.8
	)


func _on_landmark_discovered(landmark_name: String, world_pos: Vector2) -> void:
	_last_landmark_world_pos = world_pos
	features.on_landmark()
	hud.whisper("目印を確認いたしました：%s" % landmark_name, Color("#e7d2a8"), 3.6)


func _on_enemy_defeated_detail(enemy: Node, enemy_id: String, local_pos: Vector2) -> void:
	if enemy != null and enemy.trk.has("minor"):
		return   # 主の手下は、数にも戦利品にも入らない
	kill_count += 1
	combo_count = (combo_count + 1) if _combo_timer > 0.0 else 1
	_combo_timer = _combo_window
	hud.update_kills(kill_count, combo_count)
	player.on_enemy_killed()
	if combo_count % int(PLAYER_ACT.num("gauge/chain_every", 10.0)) == 0:
		player.gauge += PLAYER_ACT.num("gauge/chain", 8.0)
	features.on_enemy_defeated(enemy, enemy_id, local_pos)

	# 段階3：設定ファイル(combat_feel.json)による撃破時の間と揺れ
	var hitstop_s: float = float(GameData.combat_feel.get("kill_hitstop_sec", 0.042))
	var k_shake: float = float(GameData.combat_feel.get("kill_shake_strength", 5.4))
	var k_dur: float = float(GameData.combat_feel.get("kill_shake_duration", 0.14))
	trigger_hitstop(hitstop_s)
	trigger_camera_shake(k_shake, k_dur)

	var enemy_lv: int = int(enemy.get("enemy_level")) if enemy != null else 1
	var enemy_field: String = String(enemy.get("field_id")) if enemy != null else _current_field_id
	# 体力の多い敵(レベル2から)は、倒すのに時間がかかる分、経験値も多い
	var exp_gain: int = int(round(float(player_state.calc_kill_exp(enemy_lv)) * (PLAYER_ACT.num("enemy/exp_k", 1.0) if enemy_lv > 1 else 1.0)))
	var chief: bool = enemy != null and enemy.has_method("is_chief") and enemy.is_chief()
	if chief:
		exp_gain *= int(PLAYER_ACT.num("chief/exp_k", 3.0))
		player.gauge += PLAYER_ACT.num("chief/gauge", 15.0)
		hud.whisper("班長を倒しました", Color("#ffd34d"), 2.0)
	player_state.add_exp(int(round(float(exp_gain) * player.exp_k)))

	# 装備ドロップ抽選（12% + 天井120個）
	var gear_item: Dictionary = LOOT_ROLLER_SCRIPT.roll_gear_drop(enemy_lv, enemy_field, player_state, GameData)
	if player.fx.odd.has("odd_05") and randf() < 0.5:   # 借りた手袋: 落ちる装備の数+50%
		var extra: Dictionary = LOOT_ROLLER_SCRIPT.roll_gear_drop(enemy_lv, enemy_field, player_state, GameData)
		if not extra.is_empty():
			features.deep.dress(extra, "drop")
			spawn_gear_drop_at(extra, local_pos + Vector2(26, 10))
	if not gear_item.is_empty():
		features.deep.dress(gear_item, "drop")
		spawn_gear_drop_at(gear_item, local_pos)

	# 素材ドロップ抽選（35%。班長は必ず）
	var mat_drop: Dictionary = {}
	if not bool(enemy.called_back):   # 呼び戻した敵は素材を落とさない
		mat_drop = LOOT_ROLLER_SCRIPT.roll_material_drop(enemy_id, player.material_bonus_pct + features.again.council.bonus_here(), GameData)
	if chief and mat_drop.is_empty() and not bool(enemy.called_back):
		drop_material_of(enemy_id, local_pos)
	if not mat_drop.is_empty():
		mat_drop["count"] = int(mat_drop["count"]) * int(features.days.material_mult())
		spawn_material_drop_at(mat_drop, local_pos)

	# 段階3：伝説装備の寝言（戦いの合間にまれに一言だけ）
	if player.legendary_fx != null:
		var murmur: String = player.legendary_fx.try_roll_murmur(player_state, GameData)
		murmur = features.deep.on_murmur(murmur)
		if murmur != "":
			hud.whisper(murmur, Color("#f5d68a"), 3.8)

	if kill_count == 50 and not _fifty_announced:
		_fifty_announced = true
		AudioManager.play_sfx("fifty_done", 0.0)
		hud.whisper(GameData.get_text("kill50", "お手入れが完了いたしました"), Color("#e7d2a8"), 5.0)


func _on_player_leveled_up(new_level: int, _gained: int) -> void:
	var gift := "技の樹 +1点"
	if new_level > int(player_state.GROWN):
		gift = "最大HPと攻撃力が上がりました"
		if REBIRTH_SCRIPT.level_points(player_state) > REBIRTH_SCRIPT.level_points_at(new_level - _gained) and new_level >= int(player_state.best_level):
			gift = "強化の点 +1。受付の「届け出」で使えます"
	if new_level == int(player_state.max_level):
		gift = "いちばん上のレベルです。おめでとうございます"
	AudioManager.play_sfx("level_up", 0.0)
	if hit_sparks != null:
		hit_sparks.spawn_levelup_burst(player.global_position)
	hud.show_banner(
		"Lv.%d  %s（%s）" % [new_level, GameData.get_text("levelup", "一段、上がりました。階段はございません"), gift],
		3.8
	)
	features.deep.learn_kit()


func _on_player_died() -> void:
	hud.show_banner(GameData.get_text("defeated", "お明かりを交換しております"), 2.2)
	features.on_player_died()


func _on_player_respawned(respawn_world: Vector2) -> void:
	teleport_to_world_pos(respawn_world)
	features.on_player_respawned()
	hud.whisper("お明かりを交換いたしました", Color("#e7d2a8"), 2.0)
