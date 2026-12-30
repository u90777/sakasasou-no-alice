extends CharacterBody2D
## 敵キャラクターの行動・攻撃・弱点判定・オブジェクトプール再利用を管理する。
## 数値は data/enemies.json、動きの型は data/enemy_types.json から読む。

signal defeated(enemy: Node, enemy_id: String, world_pos: Vector2)

enum State {
	POOLED,
	WANDER,
	CHASE,
	WINDUP,
	ATTACK,
	RECOVER,
	RETURN,
	DYING
}

const VISUAL_SCRIPT := preload("res://scripts/enemy/enemy_visual.gd")
const CHASE_DETECT_RANGE := 380.0
const LEASH_DISTANCE := 680.0

var enemy_data: Dictionary = {}
var enemy_id: String = ""
var enemy_name: String = ""
var field_id: String = "parlor"
var enemy_level: int = 1
var weakness_tag: String = ""
var move_archetype: String = "近づく"

var max_hp: int = 15
var current_hp: int = 15
var attack_power: int = 5
var move_speed: float = 60.0
var attack_range: float = 90.0
var windup_duration: float = 0.8
var attack_interval: float = 1.5

var state: State = State.POOLED
var home_pos: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.LEFT
var attack_dir: Vector2 = Vector2.LEFT
var is_on_night_ground: bool = false

var _state_timer: float = 0.0
var _cooldown_timer: float = 0.0
var _stun_timer: float = 0.0
var _wander_dir: Vector2 = Vector2.ZERO
var _knockback_vel: Vector2 = Vector2.ZERO
var _has_attack_slot: bool = false
var _attack_hit_applied: bool = false
var _speech_text: String = ""
var _snap_sfx_step: int = 0

var player_ref: Node2D = null
var spawner_ref: Node = null
var combat_provider: Node = null
var visual: Node2D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 4  # 障害物とのみ衝突（敵同士や主人公で詰まらない）
	if not has_node("CollisionShape2D"):
		var col := CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var shape := CircleShape2D.new()
		shape.radius = 18.0
		col.shape = shape
		add_child(col)

	visual = VISUAL_SCRIPT.new()
	visual.name = "Visual"
	add_child(visual)
	deactivate()


func activate(
	p_data: Dictionary,
	spawn_pos: Vector2,
	p_player: Node2D,
	p_spawner: Node,
	p_combat: Node,
	p_level: int = 1,
	p_field_id: String = ""
) -> void:
	enemy_data = p_data
	enemy_id = String(p_data.get("id", "parlor_01"))
	enemy_name = String(p_data.get("name", "敵"))
	field_id = p_field_id if p_field_id != "" else String(p_data.get("field", "parlor"))
	enemy_level = clampi(p_level, 1, int(GameData.get_exp_setting("max_level", 20)))
	weakness_tag = String(p_data.get("weakness", ""))
	var types_arr: Array = p_data.get("types", ["近づく"])
	move_archetype = String(types_arr[0]) if types_arr.size() > 0 else "近づく"
	var type_defaults: Dictionary = GameData.enemy_types.get(move_archetype, {})

	# 敵のHP・攻撃力はレベル1ごとに元値へ加算（複利にしない：balance.json enemy_growth）
	var base_hp: float = float(p_data.get("hp", type_defaults.get("hp", 20)))
	var base_atk: float = float(p_data.get("attack", type_defaults.get("attack", 5)))
	var hp_pct: float = float(GameData.get_enemy_growth_setting("hp_pct_per_level", 18.0)) / 100.0
	var atk_pct: float = float(GameData.get_enemy_growth_setting("attack_pct_per_level", 10.0)) / 100.0
	var lv_steps: float = float(enemy_level - 1)

	max_hp = maxi(1, int(round(base_hp * (1.0 + hp_pct * lv_steps))))
	current_hp = max_hp
	attack_power = maxi(1, int(round(base_atk * (1.0 + atk_pct * lv_steps))))
	move_speed = float(p_data.get("speed", type_defaults.get("speed", 80)))
	attack_range = float(p_data.get("range_px", 90))
	windup_duration = float(p_data.get("windup_s", 0.8))
	attack_interval = float(p_data.get("interval_s", 1.5))

	global_position = spawn_pos
	home_pos = spawn_pos
	player_ref = p_player
	spawner_ref = p_spawner
	combat_provider = p_combat

	state = State.WANDER
	_state_timer = randf_range(0.8, 2.2)
	_cooldown_timer = randf_range(0.2, 0.8)
	_stun_timer = 0.0
	_wander_dir = Vector2.from_angle(randf() * TAU)
	_knockback_vel = Vector2.ZERO
	_has_attack_slot = false
	_attack_hit_applied = false
	_speech_text = ""
	_snap_sfx_step = 0

	visible = true
	set_physics_process(true)
	if visual != null:
		visual.setup_enemy(enemy_id, attack_range, enemy_level)


func deactivate() -> void:
	_release_slot()
	state = State.POOLED
	visible = false
	set_physics_process(false)
	velocity = Vector2.ZERO
	_stun_timer = 0.0
	_speech_text = ""


func apply_stun(duration: float) -> void:
	if not is_active() or duration <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)
	if state == State.WINDUP or state == State.ATTACK:
		_release_slot()
		state = State.CHASE


func is_stunned() -> bool:
	return _stun_timer > 0.0


func is_active() -> bool:
	return state != State.POOLED and state != State.DYING


func shift_origin(offset: Vector2) -> void:
	global_position += offset
	home_pos += offset


func check_weakness(attacker_pos: Vector2, skill_mult: float, is_heavy: bool, is_wide: bool, is_dash_hit: bool) -> bool:
	match weakness_tag:
		"隙":
			return state == State.RECOVER or _stun_timer > 0.0
		"重い一撃":
			return is_heavy or skill_mult >= 1.8
		"広い攻撃":
			return is_wide
		"ぶつかる":
			return is_dash_hit
		"後ろから":
			var to_attacker := (attacker_pos - global_position).normalized()
			return to_attacker.dot(facing) < -0.2
		_:
			return false


func take_damage(amount: int, knockback: Vector2, is_weakness: bool, is_crit: bool) -> void:
	if not is_active():
		return
	current_hp = maxi(0, current_hp - amount)
	_knockback_vel = knockback
	if visual != null:
		visual.trigger_hit_flash()

	if is_weakness or is_crit:
		AudioManager.play_sfx("hit_critical", 0.05)
	else:
		AudioManager.play_sfx("hit", 0.08)

	if combat_provider != null and combat_provider.has_method("spawn_damage_number"):
		var kind := "weakness" if is_weakness else ("crit" if is_crit else "normal")
		combat_provider.spawn_damage_number(global_position + Vector2(0, -56), amount, kind)

	if current_hp <= 0:
		_begin_death()


func _begin_death() -> void:
	_release_slot()
	state = State.DYING
	_state_timer = 0.45
	_stun_timer = 0.0
	_speech_text = ""
	var vol_db: float = float(GameData.combat_feel.get("kill_sfx_volume_db", 1.5))
	var jitter: float = float(GameData.combat_feel.get("kill_sfx_pitch_jitter", 0.06))
	match enemy_id:
		"parlor_01":
			AudioManager.play_sfx("bathtub_drain", jitter, vol_db)
		"parlor_02":
			AudioManager.play_sfx("phone_defeated", jitter, vol_db)
	defeated.emit(self, enemy_id, global_position)


func _physics_process(delta: float) -> void:
	if state == State.POOLED:
		return

	if state == State.DYING:
		_state_timer -= delta
		if visual != null:
			visual.update_visual(
				delta, false, facing, 0.0, is_on_night_ground,
				false, 0.0, false, attack_dir, "", true, 1.0 - maxf(0.0, _state_timer / 0.45)
			)
		if _state_timer <= 0.0:
			deactivate()
		return

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	# ノックバック減衰
	if _knockback_vel.length_squared() > 4.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 950.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	# 足止め中（警報・長い廊下など）
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		velocity = _knockback_vel
		move_and_slide()
		if visual != null:
			visual.update_visual(
				delta, false, facing, float(current_hp) / float(max(max_hp, 1)),
				is_on_night_ground, false, 0.0, true, attack_dir, "！", false, 0.0
			)
		return

	var move_vel := Vector2.ZERO
	var player_valid: bool = player_ref != null and is_instance_valid(player_ref) and not bool(player_ref.get("is_dead"))
	var dist_to_player := global_position.distance_to(player_ref.global_position) if player_valid else 99999.0
	var dist_from_home := global_position.distance_to(home_pos)

	match state:
		State.WANDER:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state_timer = randf_range(1.0, 2.6)
				_wander_dir = Vector2.from_angle(randf() * TAU) if randf() < 0.7 else Vector2.ZERO
			move_vel = _filter_movement(_wander_dir * (move_speed * 0.45))
			if player_valid and dist_to_player <= CHASE_DETECT_RANGE:
				state = State.CHASE

		State.CHASE:
			if not player_valid or dist_from_home > LEASH_DISTANCE:
				_release_slot()
				state = State.RETURN
			else:
				var to_p := (player_ref.global_position - global_position)
				var dir := to_p.normalized()
				facing = dir
				if _can_start_attack(to_p) and _cooldown_timer <= 0.0 and _try_claim_slot():
					_start_windup(dir)
				else:
					move_vel = _compute_chase_velocity(to_p)

		State.WINDUP:
			_state_timer -= delta
			var prog := 1.0 - clampf(_state_timer / maxf(windup_duration, 0.05), 0.0, 1.0)
			if enemy_id == "seabed_02":
				# はさみを3回鳴らす
				var step := int(floor(prog * 3.0))
				if step > _snap_sfx_step and step < 3:
					_snap_sfx_step = step
					AudioManager.play_sfx("crab_signal", 0.05)
			if _state_timer <= 0.0:
				_start_attack()

		State.ATTACK:
			_state_timer -= delta
			move_vel = _process_attack(delta)
			if _state_timer <= 0.0:
				_finish_attack()

		State.RECOVER:
			_state_timer -= delta
			if enemy_id == "parlor_01" and player_valid:
				# 通勤浴槽：空になって遅くなる（半分速さでうろつく）
				move_vel = (player_ref.global_position - global_position).normalized() * (move_speed * 0.35)
			if _state_timer <= 0.0:
				_speech_text = ""
				state = State.CHASE if player_valid else State.WANDER

		State.RETURN:
			var to_home := home_pos - global_position
			if to_home.length() <= 36.0:
				state = State.WANDER
				_state_timer = 1.0
			else:
				move_vel = _filter_movement(to_home.normalized() * move_speed)

	velocity = move_vel + _knockback_vel
	if move_vel.length_squared() > 4.0 and state != State.WINDUP and state != State.ATTACK:
		facing = move_vel.normalized()

	var collided := move_and_slide()
	# 溺れ傘：突進中に岩や障害物に当たると開いて1.5秒動けなくなる
	if collided and state == State.ATTACK and enemy_id == "seabed_01":
		_release_slot()
		state = State.RECOVER
		_state_timer = 1.5
		_cooldown_timer = attack_interval

	if visual != null:
		var wp := 0.0
		if state == State.WINDUP:
			wp = 1.0 - clampf(_state_timer / maxf(windup_duration, 0.05), 0.0, 1.0)
		visual.update_visual(
			delta,
			move_vel.length() > 5.0,
			facing,
			float(current_hp) / float(max(max_hp, 1)),
			is_on_night_ground,
			state == State.WINDUP,
			wp,
			state == State.RECOVER,
			attack_dir,
			_speech_text,
			false,
			0.0
		)


func _filter_movement(v: Vector2) -> Vector2:
	if enemy_id == "seabed_02":
		# 洗濯ばさみ蟹は横にだけ速く歩く（上下はほぼ動かない）
		return Vector2(v.x, v.y * 0.12)
	return v


func _compute_chase_velocity(to_player: Vector2) -> Vector2:
	if enemy_id == "seabed_02":
		# 横にだけ速く移動して挟みに行く
		var vx := signf(to_player.x) * move_speed if absf(to_player.x) > 18.0 else 0.0
		var vy := signf(to_player.y) * (move_speed * 0.25) if absf(to_player.y) > 26.0 else 0.0
		return Vector2(vx, vy)
	return to_player.normalized() * move_speed


func _can_start_attack(to_player: Vector2) -> bool:
	var dist := to_player.length()
	if enemy_id == "seabed_02":
		# 正面か後ろに立つと当たらない（横位置が近いときだけ挟める）
		return absf(to_player.x) <= attack_range and absf(to_player.y) <= 34.0
	return dist <= attack_range


func _start_windup(dir: Vector2) -> void:
	state = State.WINDUP
	_state_timer = windup_duration
	_attack_hit_applied = false
	_speech_text = ""
	_snap_sfx_step = 0
	if enemy_id == "seabed_02":
		attack_dir = Vector2(1.0 if dir.x >= 0.0 else -1.0, 0.0)
	else:
		attack_dir = dir.normalized()
	facing = attack_dir

	match enemy_id:
		"parlor_02":
			AudioManager.play_sfx("phone_signal", 0.04)
		"seabed_01":
			AudioManager.play_sfx("umbrella_signal", 0.04)
		"seabed_02":
			AudioManager.play_sfx("crab_signal", 0.04)


func _start_attack() -> void:
	state = State.ATTACK
	match enemy_id:
		"parlor_01":
			_state_timer = 0.22
		"parlor_02":
			_state_timer = 0.28
		"seabed_01":
			_state_timer = 0.42
		"seabed_02":
			_state_timer = 0.18
		_:
			_state_timer = 0.24


func _process_attack(_delta: float) -> Vector2:
	var vel := Vector2.ZERO
	match enemy_id:
		"parlor_01":
			# 熱い湯を前へかける
			if not _attack_hit_applied and player_ref != null:
				var diff := player_ref.global_position - global_position
				if diff.length() <= attack_range + 16.0 and diff.normalized().dot(attack_dir) >= 0.35:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"parlor_02":
			# 跳びかかり
			vel = attack_dir * (move_speed * 2.8)
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= 44.0:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"seabed_01":
			# 回りながらまっすぐ突っ込む
			vel = attack_dir * (move_speed * 3.2)
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= 42.0:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"seabed_02":
			# 横から挟む（正面・後ろには当たらない）
			if not _attack_hit_applied and player_ref != null:
				var diff := player_ref.global_position - global_position
				if absf(diff.y) <= 34.0 and diff.x * attack_dir.x > 0.0 and absf(diff.x) <= attack_range + 12.0:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		_:
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= attack_range:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
	return vel


func _finish_attack() -> void:
	_release_slot()
	_cooldown_timer = attack_interval
	match enemy_id:
		"parlor_01":
			# 湯をかけた後、1秒だけ空になって遅くなる（隙）
			state = State.RECOVER
			_state_timer = 1.0
		"parlor_02":
			# 外すと「もしもし」と言って1秒止まる（隙）
			if not _attack_hit_applied:
				state = State.RECOVER
				_state_timer = 1.0
				_speech_text = "もしもし"
			else:
				state = State.CHASE
		"seabed_01":
			state = State.RECOVER
			_state_timer = 0.7
		_:
			state = State.CHASE


func _try_claim_slot() -> bool:
	if _has_attack_slot:
		return true
	if spawner_ref != null and spawner_ref.has_method("try_claim_attack_slot"):
		_has_attack_slot = spawner_ref.try_claim_attack_slot(self)
		return _has_attack_slot
	return true


func _release_slot() -> void:
	if _has_attack_slot and spawner_ref != null and spawner_ref.has_method("release_attack_slot"):
		spawner_ref.release_attack_slot(self)
	_has_attack_slot = false
