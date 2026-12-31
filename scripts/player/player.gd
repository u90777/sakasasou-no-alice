extends CharacterBody2D
## 主人公（剣士のアリス）の移動・自動狙い攻撃・4つの技・復活・装備ステータス・伝説6効果・技の枝8通りを管理する。

signal hp_changed(current_hp: int, max_hp: int)
signal skill_cooldown_changed(skill_id: String, remaining: float, total: float)
signal player_died
signal player_respawned(world_pos: Vector2)
signal attack_performed(hit_count: int)
# 段階4以降: 依頼、身ぶり、寝台、耳の森などが聞く知らせ
signal acted(kind: String)                 # attack / skill / hurt / move
signal kit_swapped(set_no: int)             # 技の型を切り替えた
signal skill_used(skill_id: String)
signal hit_landed(weak: bool)
signal multi_hit(count: int)
signal gauge_changed(value: float)
signal rolled(perfect: bool)
signal finished(target: Node2D)            # 3回目の攻撃を当てた(仲間が追い打ちする)

const ACT := preload("res://scripts/systems/action.gd")

const VISUAL_SCRIPT := preload("res://scripts/player/player_visual.gd")
const LEGENDARY_FX_SCRIPT := preload("res://scripts/systems/legendary_effects.gd")
const CRAFT := preload("res://scripts/systems/craft_system.gd")
const JOB := preload("res://scripts/systems/job.gd")
const KIT := preload("res://scripts/systems/kit.gd")
const KIT_LAYER := preload("res://scripts/player/kit_layer.gd")
const SKILL_TREE_SYS := preload("res://scripts/systems/skill_tree_system.gd")

var max_hp: int = 100
var current_hp: int = 100
var attack_power: float = 10.0
var move_speed: float = 180.0
var attack_interval: float = 0.4
var attack_range: float = 90.0
var heal_skill_hp: int = 30
var crit_chance: float = 0.05
var crit_multiplier: float = 1.5
var skill_damage_mult: float = 1.0
var cooldown_mult: float = 1.0
var damage_reduce: float = 0.0
var heal_on_kill: int = 0
var pickup_range_mult: float = 1.0
var material_bonus_pct: float = 0.0
var exp_k: float = 1.0                     # 番号札の強化(段階10)
var button_pct: float = 0.0
var heals_left: int = -1                    # 回復の技の残り回数(背比べの間だけ。-1は上限なし)
var spar: Callable = Callable()             # 背比べの間、体力がなくなった時に呼ぶ(倒れたことにはしない)
var respawn_seconds: float = 2.0

var facing: Vector2 = Vector2.RIGHT
var is_dead: bool = false
var is_on_night_ground: bool = false
var in_safe_zone: bool = false             # 街の中。敵は追ってこない
var body_scale: float = 1.0                # 縮尺の切符。見た目と当たる範囲を同じ倍率で変える
var speed_mults: Dictionary = {}           # 出どころ -> 倍率(寝台、追い風など)
var damage_taken_mult: float = 1.0         # 難しさの設定
var input_locked: bool = false             # 座る、寝転ぶ、演奏の間
var _slow_timer: float = 0.0
var _shove: Vector2 = Vector2.ZERO        # 押された分の動き
var _shove_t: float = 0.0
var steady: bool = false                   # 押されない、足が遅くならない(手すりの一節)

# 外部入力（仮想スティック・攻撃ボタン）
var touch_move_vec: Vector2 = Vector2.ZERO
var touch_attack_held: bool = false

# クールダウン・段階3技枝・伝説タイマー
var skill_cooldowns: Dictionary = {}
var kit: Node2D                            # 入れ替えた技の動き(kit_layer.gd)
var kit_cds: Dictionary = {}               # しまってある型の、技の待ち時間
var _swap_cd: float = 0.0
var _swap_t: float = 0.0                   # 型を切り替えた直後
var skill_totals: Dictionary = {}
var _attack_timer: float = 0.0
var _respawn_timer: float = 0.0
var _invuln_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _dash_speed: float = 1080.0
var _dash_hit_ids: Dictionary = {}
var _post_dash_bonus_timer: float = 0.0
var _milk_shield_timer: float = 0.0
var _spin_encore_timer: float = 0.0
var _spin_encore_mult: float = 0.0
var _dash_chain_remaining: int = 0
var _dash_chain_window: float = 0.0

var tree_mods: Dictionary = {}
var legendary_fx: RefCounted = null
var visual: Node2D
var combat_provider: Node = null  # main.gd を参照
var player_state: RefCounted = null
var adv: RefCounted = preload("res://scripts/player/advanced.gd").new()   # 上級職
var fx: RefCounted = preload("res://scripts/systems/gear_fx.gd").new()   # そろえた装備の効果
var last_foe: String = ""                  # 最後に狙ってきた敵
var last_foe_pos: Vector2 = Vector2.INF
var sure_crits: int = 0                    # 必ず会心になる残り回数(拍手の瓶)
var _skill_k: float = 1.0
var _cold_t: float = 0.0                   # 冷たい牛乳で速く歩ける残り
var _dash_from: Vector2 = Vector2.ZERO

# 続けて出す攻撃、踏み込み、回避、大技
var combo_step: int = 0
var _chain_t: float = 0.0
var _step_t: float = 0.0
var _step_vel: Vector2 = Vector2.ZERO
var _strike: Callable = Callable()         # 踏み込んだ先で当てる
var _roll_t: float = 0.0
var _roll_safe: float = 0.0
var _roll_cd: float = 0.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _roll_perfect: bool = false
var _queued: String = ""
var _queue_t: float = 0.0
var _fight: bool = false
var _fight_t: float = 0.0
var _tap_t: float = 0.0                      # 押した攻撃を、少しだけ覚えておく
var _since_tap: float = 9.0
var _calm: bool = true
var _swing_t: float = 0.0                    # 振り始めの、敵の攻撃を弾ける間
var _clash_cd: float = 0.0
var _after_roll: float = 0.0                 # 回避のすぐ後。攻撃すると突き抜ける
var _pierce_t: float = 0.0
var _pierce_vel: Vector2 = Vector2.ZERO
var _pierce_from: Vector2 = Vector2.ZERO
var pierces_done: int = 0
var clashes_done: int = 0
var gauge_k: float = 1.0                     # 大技のたまる早さ(アリスの帳面で上がる)
var gauge: float = 0.0:                    # 100で大技が使える
	set(v):
		gauge = clampf(gauge + (v - gauge) * (gauge_k if v > gauge else 1.0), 0.0, 100.0)
		gauge_changed.emit(gauge)
var _ult_t: float = 0.0
var _ult_list: Array = []
var target: Node2D = null                  # 今狙っている敵。足元に印が出る


func _ready() -> void:
	collision_layer = 1
	collision_mask = 4  # 障害物レイヤーのみと衝突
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

	adv.pl = self
	legendary_fx = LEGENDARY_FX_SCRIPT.new()
	tree_mods = SKILL_TREE_SYS.evaluate_modifiers(null)
	reload_stats()
	GameData.data_reloaded.connect(reload_stats)


func bind_player_state(state: RefCounted) -> void:
	player_state = state
	if player_state != null:
		if not player_state.equipment_changed.is_connected(_on_state_stats_changed):
			player_state.equipment_changed.connect(_on_state_stats_changed)
		if not player_state.leveled_up.is_connected(_on_leveled_up):
			player_state.leveled_up.connect(_on_leveled_up)
	reload_stats()


func _on_state_stats_changed(_slot: String) -> void:
	reload_stats()


func _on_leveled_up(_new_level: int, _gained: int) -> void:
	reload_stats(true)


func reload_stats(heal_to_full: bool = false) -> void:
	var prev_ratio := float(current_hp) / float(max(max_hp, 1))
	if player_state != null:
		var st: Dictionary = player_state.compute_stats(GameData)
		max_hp = int(st["max_hp"])
		attack_power = float(st["attack"])
		move_speed = float(st["move_speed"])
		attack_interval = float(st["attack_interval"])
		attack_range = float(st["attack_range"])
		heal_skill_hp = int(st["heal_skill_hp"])
		crit_chance = float(st["crit_chance"])
		crit_multiplier = float(st["crit_multiplier"])
		skill_damage_mult = float(st["skill_damage_mult"])
		cooldown_mult = float(st["cooldown_mult"])
		damage_reduce = float(st["damage_reduce"])
		heal_on_kill = int(st["heal_on_kill"])
		pickup_range_mult = float(st["pickup_range_mult"])
		material_bonus_pct = float(st["material_pct"])
		respawn_seconds = float(st["respawn_seconds"])
		tree_mods = st.get("tree", SKILL_TREE_SYS.evaluate_modifiers(player_state))
		fx.refresh(self, player_state.equipment)
		CRAFT.dust_k = 1.0 + float(st["dust_pct"]) / 100.0
		exp_k = 1.0 + float(st["exp_pct"]) / 100.0
		button_pct = float(st["button_drop_pct"])
	else:
		max_hp = int(GameData.get_player_stat("hp", 100))
		attack_power = float(GameData.get_player_stat("attack", 10))
		move_speed = float(GameData.get_player_stat("speed", 180))
		attack_interval = float(GameData.get_player_stat("attack_interval", 0.4))
		attack_range = float(GameData.get_player_stat("attack_range", 90))
		heal_skill_hp = int(GameData.get_player_stat("heal_skill_hp", 30))
		crit_chance = float(GameData.get_player_stat("crit_chance_pct", 5)) / 100.0
		crit_multiplier = float(GameData.get_player_stat("crit_multiplier", 1.5))
		skill_damage_mult = 1.0
		cooldown_mult = 1.0
		damage_reduce = 0.0
		heal_on_kill = 0
		pickup_range_mult = 1.0
		material_bonus_pct = 0.0
		respawn_seconds = float(GameData.get_player_stat("respawn_seconds", 2.0))
		tree_mods = SKILL_TREE_SYS.evaluate_modifiers(null)

	if heal_to_full and not is_dead:
		current_hp = max_hp
	elif current_hp <= 0 and not is_dead:
		current_hp = max_hp
	else:
		current_hp = clampi(int(round(prev_ratio * max_hp)), 1 if not is_dead else 0, max_hp)

	for s in GameData.skills:
		var sid := String(s["id"])
		var cd: float = _base_cooldown(sid) * cooldown_mult
		skill_totals[sid] = cd
		if not skill_cooldowns.has(sid):
			skill_cooldowns[sid] = 0.0
	hp_changed.emit(current_hp, max_hp)


## 敵に席を押し付けられた時など。短い間、歩く速さが半分になる。
func apply_slow(sec: float) -> void:
	if not steady:
		_slow_timer = maxf(_slow_timer, sec)


## 短い間、押されて動く(障害物は通り抜けない)
func shove(vel: Vector2, sec: float) -> void:
	if not steady:
		_shove = vel
		_shove_t = sec


func set_body_scale(k: float) -> void:
	body_scale = k
	var col: CollisionShape2D = get_node_or_null("CollisionShape2D")
	if col != null and col.shape is CircleShape2D:
		col.shape = col.shape.duplicate()
		col.shape.radius = 18.0 * k
	if visual != null:
		visual.scale = Vector2(k, k)


func ext_speed_mult() -> float:
	var k := 0.5 if _slow_timer > 0.0 else 1.0
	for v in speed_mults.values():
		k *= float(v)
	return k


func on_enemy_killed() -> void:
	if is_dead:
		return
	# 伝説 leg_02「通話中の受話器」: 敵を倒すと突進の待ち時間がなくなる
	if legendary_fx != null:
		legendary_fx.on_enemy_killed(player_state, self)

	gauge += ACT.num("gauge/kill", 2.5)
	if heal_on_kill > 0 and current_hp < max_hp:
		apply_external_heal(heal_on_kill)


func apply_external_heal(amount: int) -> int:
	if is_dead or amount <= 0:
		return 0
	var before := current_hp
	current_hp = mini(max_hp, current_hp + amount)
	var healed := current_hp - before
	if healed > 0:
		fx.on_heal()
		hp_changed.emit(current_hp, max_hp)
		if combat_provider != null and combat_provider.has_method("spawn_damage_number"):
			combat_provider.spawn_damage_number(global_position + Vector2(0, -64), healed, "heal")
	return healed


func reset_full_hp() -> void:
	is_dead = false
	current_hp = max_hp
	_invuln_timer = 0.5
	if legendary_fx != null:
		legendary_fx.reset_combat_state()
	hp_changed.emit(current_hp, max_hp)


func _physics_process(delta: float) -> void:
	_tick_cooldowns(delta)
	fx.tick(delta)
	adv.tick(delta)
	if legendary_fx != null:
		legendary_fx.tick(delta)

	if is_dead:
		_respawn_timer -= delta
		velocity = Vector2.ZERO
		if _respawn_timer <= 0.0:
			_finish_respawn()
		visual.update_state(delta, false, facing, 0.0, is_on_night_ground)
		return

	_tick_action(delta)
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _slow_timer > 0.0:
		_slow_timer -= delta
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
	if _post_dash_bonus_timer > 0.0:
		_post_dash_bonus_timer = maxf(0.0, _post_dash_bonus_timer - delta)
	if _milk_shield_timer > 0.0:
		_milk_shield_timer = maxf(0.0, _milk_shield_timer - delta)

	# 曲がり角（突進連続使用）の受付窓切れで待機時間に入る
	if _dash_chain_window > 0.0:
		_dash_chain_window -= delta
		if _dash_chain_window <= 0.0 and _dash_chain_remaining > 0:
			_dash_chain_remaining = 0
			_start_skill_cooldown("skill_03")

	# おかわり（回転斬り1秒後の追撃回転）
	if _spin_encore_timer > 0.0:
		_spin_encore_timer -= delta
		if _spin_encore_timer <= 0.0:
			if job() == JOB.SWORD:
				_execute_spin_strike(_spin_encore_mult, true)
			else:
				_job_burst(_spin_encore_mult, true)
	if _cold_t > 0.0:
		_cold_t -= delta
		if _cold_t <= 0.0:
			speed_mults.erase("cold_milk")

	# 突進中
	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_dir * _dash_speed
		move_and_slide()
		_check_dash_hits()
		if _dash_timer <= 0.0:
			fx.dash_trail(_dash_from, global_position)
		visual.update_state(delta, true, _dash_dir, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground)
		return

	# 突き抜け斬りの間
	if _pierce_t > 0.0:
		_pierce_t -= delta
		velocity = _pierce_vel
		move_and_slide()
		if _pierce_t <= 0.0:
			_pierce_end()
		visual.update_state(delta, true, facing, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground)
		return

	# 回避と踏み込みの間
	if _roll_t > 0.0:
		_roll_t -= delta
		velocity = _roll_dir * ACT.num("roll/speed", 900.0)
		move_and_slide()
		if _roll_t <= 0.0:
			_roll_safe = ACT.num("roll/safe_after_sec", 0.06)
			_after_roll = ACT.num("pierce/after_sec", 0.18)
		visual.update_state(delta, true, _roll_dir, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground)
		return
	if _step_t > 0.0:
		_step_t -= delta
		velocity = _step_vel
		move_and_slide()
		if _step_t <= 0.0:
			_step_end()
		visual.update_state(delta, true, facing, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground)
		return

	var input_vec := _get_move_vector()
	if input_vec.length_squared() > 0.001:
		facing = input_vec.normalized()
	if input_vec.length_squared() > 0.04 and input_locked:
		acted.emit("move")
	var effective_speed := move_speed * GameData.debug_speed_multiplier * ext_speed_mult() * (ACT.num("move/fight_speed", 1.25) if _fight and not speed_mults.has("mount") else 1.0)
	velocity = input_vec * effective_speed
	if _shove_t > 0.0:
		_shove_t -= delta
		velocity += _shove
	move_and_slide()

	# 攻撃ボタン長押しまたはキーボードでの連続攻撃
	var want_attack := touch_attack_held or _tap_t > 0.0 or Input.is_key_pressed(KEY_J) or Input.is_key_pressed(KEY_SPACE)
	if want_attack and _after_roll > 0.0 and pierce():
		_tap_t = 0.0
	elif want_attack and _attack_timer <= 0.0:
		var tapped := _tap_t > 0.0
		_tap_t = 0.0
		perform_basic_attack()
		if not tapped:
			_swing_t = 0.0   # 弾けるのは、自分で押した時だけ。押しっぱなしでは弾かない

	visual.update_state(
		delta,
		input_vec.length() > 0.05,
		facing,
		float(current_hp) / float(max(max_hp, 1)),
		is_on_night_ground
	)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				use_skill("skill_01")
			KEY_2:
				use_skill("skill_02")
			KEY_3:
				use_skill("skill_03")
			KEY_4:
				use_skill("skill_04")
			KEY_L, KEY_SHIFT:
				roll()
			KEY_R:
				use_ult()
			KEY_Q:
				swap_kit()


func _get_move_vector() -> Vector2:
	if touch_move_vec.length() > 0.05:
		return touch_move_vec.limit_length(1.0)
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v.length_squared() > 0.001:
		v = v.normalized()
	return v


func _tick_cooldowns(delta: float) -> void:
	for sid in skill_cooldowns.keys():
		var cur: float = float(skill_cooldowns[sid])
		if cur > 0.0:
			var next_v := maxf(0.0, cur - delta)
			skill_cooldowns[sid] = next_v
			skill_cooldown_changed.emit(String(sid), next_v, float(skill_totals.get(sid, 1.0)))
	for k in kit_cds.keys():
		kit_cds[k] = float(kit_cds[k]) - delta
		if float(kit_cds[k]) <= 0.0:
			kit_cds.erase(k)
	_swap_cd = maxf(0.0, _swap_cd - delta)
	_swap_t = maxf(0.0, _swap_t - delta)


## 今の技の待ち時間を、技の名前でしまう / 出す。同じ技を2つの型に入れても、待ち時間は消えない
func stow_kit() -> void:
	for i in range(1, 5):
		var left := float(skill_cooldowns.get("skill_0%d" % i, 0.0))
		if left > 0.0:
			kit_cds[KIT.cd_key(player_state, KIT.on(player_state), i)] = left


func draw_kit() -> void:
	for i in range(1, 5):
		var sid := "skill_0%d" % i
		var key: String = KIT.cd_key(player_state, KIT.on(player_state), i)
		var left := float(kit_cds.get(key, 0.0))
		kit_cds.erase(key)
		var full := _base_cooldown(sid) * cooldown_mult
		skill_cooldowns[sid] = left
		skill_totals[sid] = maxf(full, left)
		skill_cooldown_changed.emit(sid, left, maxf(full, left))
	_queued = ""
	_dash_chain_remaining = 0


## 技の型を切り替える。直後の1つ目の技は強くなる
func swap_kit() -> bool:
	if is_dead or _swap_cd > 0.0 or not KIT.has_two(player_state):
		return false
	stow_kit()
	var d: Dictionary = KIT.data(player_state)
	d["on"] = 1 - int(d["on"])
	draw_kit()
	var c: Dictionary = KIT.cfg().get("swap", {})
	_swap_cd = float(c.get("every_sec", 1.2))
	_swap_t = float(c.get("bonus_sec", 2.5))
	AudioManager.play_sfx("clash", 0.1, -8.0)
	kit_swapped.emit(int(d["on"]))
	return true


## ほかの技の待ち時間を縮める(2つの型とも)
func cut_cooldowns(sec: float, but: String) -> void:
	for sid in skill_cooldowns.keys():
		if sid != but and float(skill_cooldowns[sid]) > 0.0:
			skill_cooldowns[sid] = maxf(0.02, float(skill_cooldowns[sid]) - sec)
	var own: String = KIT.cd_key(player_state, KIT.on(player_state), KIT.slot_no(but))
	for k in kit_cds.keys():
		if k != own:
			kit_cds[k] = float(kit_cds[k]) - sec


func kit_layer() -> Node2D:
	if (kit == null or not is_instance_valid(kit)) and combat_provider != null and combat_provider.get("hazards") != null:
		kit = KIT_LAYER.new()
		kit.pl = self
		combat_provider.hazards.add_child(kit)
		combat_provider.hazards.kit = kit
	return kit


## 移動の技の威力の節は、攻撃のない職業では、待ち時間を短くする
func _base_cooldown(sid: String) -> float:
	var s: Dictionary = JOB.skill(player_state, sid)
	var cd := float(s.get("cooldown", 4.0))
	return cd / float(tree_mods.get("skill_03_mult", 1.0)) if sid == "skill_03" and float(s.get("mult", 0)) <= 0.0 else cd


func _start_skill_cooldown(skill_id: String) -> void:
	var leg_mod: float = legendary_fx.get_skill_cooldown_modifier(player_state, skill_id, current_hp, max_hp) if legendary_fx != null else 1.0
	var cd: float = _base_cooldown(skill_id) * cooldown_mult * leg_mod * fx.cooldown(skill_id)
	skill_cooldowns[skill_id] = cd
	skill_totals[skill_id] = cd
	skill_cooldown_changed.emit(skill_id, cd, cd)


## 続けて押すと3回で1組。3回目は、広くて重い一撃になる。
## 少し離れた敵には、踏み込んでから当てる(その時は 0 を返し、当てるのは踏み込んだ先)。
func perform_basic_attack() -> int:
	if is_dead or _roll_t > 0.0 or _step_t > 0.0 or _pierce_t > 0.0:
		return 0
	acted.emit("attack")
	var step := combo_step
	combo_step = (combo_step + 1) % 3
	_attack_timer = attack_interval * ACT.at("attack/pace", step, 1.0) * adv.pace()
	_chain_t = _attack_timer + ACT.num("attack/chain_reset_sec", 0.9)

	var enemies := _get_active_enemies()
	var sword := job() == JOB.SWORD
	var reach := (attack_range + 40.0) * body_scale
	var nearest := _pick_target(enemies, reach + (ACT.num("attack/step_reach_px", 96.0) if sword else 0.0))
	var dist := 0.0
	if nearest != null:
		var to_target: Vector2 = nearest.global_position - global_position
		dist = to_target.length()
		if dist > 0.03:
			facing = to_target.normalized()
	target = nearest

	visual.play_attack_anim(facing, step)
	_swing_t = ACT.num("clash/window_sec", 0.1)
	AudioManager.play_sfx("slash_%d" % (step + 1), 0.06, 1.0 if step == 2 else -2.0)
	if not sword:
		return _shoot(nearest, enemies, step)
	# 離れる向きへ動いている時は、引き寄せない
	var away := touch_move_vec.length() > 0.2 and touch_move_vec.normalized().dot(facing) < -0.2
	if nearest != null and not away and dist > (attack_range + 20.0) * body_scale:
		_begin_step(dist - 62.0 * body_scale)
		_strike = _slash.bind(step)
		return 0
	if nearest != null and not away and dist > 70.0 * body_scale:
		_begin_step(minf(24.0, dist - 62.0 * body_scale))
	return _slash(step)


func _begin_step(px: float) -> void:
	var sec := ACT.num("attack/step_sec", 0.08)
	_step_t = sec
	_step_vel = facing * maxf(0.0, px) / sec


func _step_end() -> void:
	_step_t = 0.0
	if _strike.is_valid():
		var c := _strike
		_strike = Callable()
		c.call()


func _slash(step: int) -> int:
	var last := step == 2
	var enemies := _get_active_enemies()
	var targets: Array = []
	var reach := (attack_range + 28.0 + (ACT.num("attack/finish_reach_px", 26.0) if last else 0.0)) * body_scale
	for e in enemies:
		var diff: Vector2 = e.global_position - global_position
		var dist := diff.length()
		if dist <= reach:
			if dist <= 46.0 or diff.normalized().dot(facing) >= (-0.25 if last else 0.15):
				targets.append(e)

	var is_wide := targets.size() >= 3
	var is_dash_bonus := _post_dash_bonus_timer > 0.0
	for e in targets:
		_apply_damage_to_enemy(e, ACT.at("attack/mult", step, 1.0), false, last, is_wide, is_dash_bonus, ACT.at("attack/knock", step, 150.0))

	attack_performed.emit(targets.size())
	_landed(targets.size())
	if targets.size() > 0 and _get_move_vector().length() < 0.2 and _step_t <= 0.0:
		_shove = -facing * ACT.num("attack/recoil_px", 80.0)   # 斬った手ごたえで、少しだけ下がる
		_shove_t = 0.05
	if targets.size() >= 2:
		multi_hit.emit(targets.size())
	if last and targets.size() > 0:
		_on_finisher(targets[0])
	return targets.size()


## 攻撃が当たった。回避がすぐ使えるようになり、技の待ち時間も縮む。攻めるほど動ける
func _landed(n: int) -> void:
	if n <= 0:
		return
	_roll_cd = minf(_roll_cd, ACT.num("roll/after_hit_sec", 0.08))
	var cut := ACT.num("attack/hit_cooldown_cut_sec", 0.25)
	for sid in ["skill_01", "skill_02", "skill_03"]:
		if float(skill_cooldowns.get(sid, 0.0)) > 0.0:
			skill_cooldowns[sid] = maxf(0.02, float(skill_cooldowns[sid]) - cut)


## 攻撃のボタンを押した。早めに押しても、次に斬れる時に必ず出る
func tap_attack() -> void:
	# 連打の途中では弾けない。敵の動きを見て、間をあけて押した時だけ弾ける
	_calm = _since_tap >= ACT.num("clash/calm_sec", 0.3)
	_since_tap = 0.0
	_tap_t = ACT.num("attack/tap_buffer_sec", 0.25)


## 回避のすぐ後の攻撃。向いた先の敵を突き抜けて斬り、反対側へ出る(剣士だけ)
func pierce() -> bool:
	if is_dead or job() != JOB.SWORD or _pierce_t > 0.0:
		return false
	var mvv := _get_move_vector()
	var best: Node2D = null
	var bs := 1e9
	for e in _get_active_enemies():
		var d: Vector2 = e.global_position - global_position
		if d.length() > ACT.num("pierce/find_px", 250.0) or (mvv.length() > 0.2 and d.normalized().dot(mvv.normalized()) < -0.1):
			continue
		if d.length() < bs:
			bs = d.length()
			best = e
	if best == null:
		return false
	acted.emit("attack")
	_after_roll = 0.0
	var dv: Vector2 = best.global_position - global_position
	facing = dv.normalized() if dv.length() > 1.0 else facing
	target = best
	var sec := ACT.num("pierce/sec", 0.11)
	_pierce_from = global_position
	_pierce_vel = facing * (dv.length() + ACT.num("pierce/past_px", 95.0)) / sec
	_pierce_t = sec
	_shove_t = 0.0
	_attack_timer = attack_interval * 0.5
	combo_step = 1
	_chain_t = _attack_timer + ACT.num("attack/chain_reset_sec", 0.9)
	visual.play_roll(facing, sec)
	AudioManager.play_sfx("pierce", 0.05, 1.0)
	return true


func _pierce_end() -> void:
	_pierce_t = 0.0
	_roll_safe = maxf(_roll_safe, 0.12)
	pierces_done += 1
	var hits: Array = []
	for e in _get_active_enemies():
		var q := Geometry2D.get_closest_point_to_segment(e.global_position, _pierce_from, global_position)
		if q.distance_to(e.global_position) <= ACT.num("pierce/width_px", 58.0) * body_scale:
			hits.append(e)
	visual.play_pierce(_pierce_from - global_position)
	for e in hits:
		_apply_damage_to_enemy(e, ACT.num("pierce/mult", 1.8), false, true, hits.size() >= 3, true, ACT.num("pierce/knock", 260.0))
	_landed(hits.size())
	attack_performed.emit(hits.size())
	if hits.size() > 0:
		_on_finisher(hits[0])
	if hits.size() >= 2:
		multi_hit.emit(hits.size())


## 振り始めに、敵の攻撃が重なったら弾く。相手は体勢をくずす
func _try_clash() -> bool:
	if _swing_t <= 0.0 or _clash_cd > 0.0 or job() != JOB.SWORD:
		return false
	for e in _get_active_enemies():
		var d: Vector2 = e.global_position - global_position
		if e.get("state") != null and e.state == e.State.ATTACK and e.has_method("clashed") and d.length() <= ACT.num("clash/reach_px", 190.0) and (d.length() < 40.0 or d.normalized().dot(facing) > 0.1):
			_clash_cd = ACT.num("clash/every_sec", 0.9)
			_invuln_timer = maxf(_invuln_timer, 0.25)
			_roll_cd = 0.0
			clashes_done += 1
			gauge += ACT.num("clash/gauge", 10.0)
			e.clashed(-d.normalized())
			AudioManager.play_sfx("clash", 0.04, 2.0)
			if combat_provider != null and combat_provider.has_method("on_clash"):
				combat_provider.on_clash(global_position + d * 0.5)
			return true
	return false


func _on_finisher(e: Node2D) -> void:
	finished.emit(e)
	if combat_provider != null and combat_provider.has_method("trigger_hitstop"):
		combat_provider.trigger_hitstop(ACT.num("feel/heavy_stop_sec", 0.05))


## 狙う敵。スティックを倒している時は、その向きにいる敵を優先する
func _pick_target(enemies: Array, max_dist: float) -> Node2D:
	if touch_move_vec.length() < 0.25:
		return _find_nearest_enemy(enemies, max_dist)
	var d0 := touch_move_vec.normalized()
	var best: Node2D = null
	var bs := 1e9
	for e in enemies:
		var d: Vector2 = e.global_position - global_position
		if d.length() > max_dist:
			continue
		var sc := d.length() - d.normalized().dot(d0) * ACT.num("attack/aim_weight_px", 80.0)
		if sc < bs:
			bs = sc
			best = e
	return best


# ---------------- 回避、大技
func _tick_action(delta: float) -> void:
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_roll_safe = maxf(0.0, _roll_safe - delta)
	_tap_t = maxf(0.0, _tap_t - delta)
	_since_tap += delta
	_swing_t = maxf(0.0, _swing_t - delta)
	_clash_cd = maxf(0.0, _clash_cd - delta)
	_after_roll = maxf(0.0, _after_roll - delta)
	if _chain_t > 0.0:
		_chain_t -= delta
		if _chain_t <= 0.0:
			combo_step = 0
	if _queued != "":
		_queue_t -= delta
		var id := _queued
		if _queue_t <= 0.0:
			_queued = ""
		elif id == "roll" and _roll_cd <= 0.0:
			_queued = ""
			roll()
		elif id != "roll" and float(skill_cooldowns.get(id, 0.0)) <= 0.0:
			_queued = ""
			use_skill(id)
	if _ult_t > 0.0:
		_ult_t -= delta
		if _ult_t <= 0.0:
			_ult_land()
	_fight_t -= delta
	if _fight_t <= 0.0:
		_fight_t = 0.15
		var r := ACT.num("move/fight_range_px", 460.0)
		_fight = false
		for e in _get_active_enemies():
			if e.global_position.distance_to(global_position) <= r and (e.get("state") == null or e.state in [2, 3, 4, 5]):
				_fight = true
				break
		if target != null and (not is_instance_valid(target) or (target.has_method("is_active") and not target.is_active()) or target.global_position.distance_to(global_position) > 320.0):
			target = null


func in_fight() -> bool:
	return _fight


## 回避。スティックの向きへ、すばやくかわす。かわしている間は当たらない。
func roll() -> bool:
	if is_dead or _dash_timer > 0.0 or _roll_t > 0.0 or _pierce_t > 0.0:
		return false
	if _roll_cd > 0.0:
		_queue("roll", _roll_cd)
		return false
	acted.emit("roll")
	var v := _get_move_vector()
	if v.length() > 0.2:
		_roll_dir = v.normalized()
	else:
		var n := _find_nearest_enemy(_get_active_enemies(), ACT.num("roll/auto_away_px", 260.0))
		_roll_dir = (global_position - n.global_position).normalized() if n != null else facing
		if _roll_dir.length_squared() < 0.5:
			_roll_dir = facing
	_step_t = 0.0
	_strike = Callable()
	_roll_t = ACT.num("roll/sec", 0.2)
	_roll_cd = ACT.num("roll/cooldown_sec", 0.75)
	_roll_perfect = false
	_shove_t = 0.0
	visual.play_roll(_roll_dir, _roll_t)
	AudioManager.play_sfx("skill_dash", 0.12, -7.0)
	rolled.emit(false)
	return true


## 当たるはずの攻撃を、ぎりぎりでかわした
func _perfect() -> void:
	if _roll_perfect:
		return
	_roll_perfect = true
	_roll_cd = 0.0
	gauge += ACT.num("perfect/gauge", 20.0)
	sure_crits = maxi(sure_crits, int(ACT.num("perfect/sure_crits", 2.0)))
	AudioManager.play_sfx("bell_call", 0.02, -4.0)
	rolled.emit(true)
	if combat_provider != null and combat_provider.has_method("slow_foes"):
		combat_provider.slow_foes(ACT.num("perfect/slow_sec", 1.4))
		combat_provider.spawn_word(global_position + Vector2(0, -78), "ひらり", Color("#bfe6ff"))


func _queue(id: String, left: float) -> void:
	if left <= ACT.num("attack/buffer_sec", 0.3):
		_queued = id
		_queue_t = left + 0.1


## 大技「逆さ葬」。まわりの敵を天井へ向けて浮かせ、いっせいに落とす。
func use_ult() -> bool:
	if is_dead or in_safe_zone or gauge < 100.0 or _ult_t > 0.0:
		return false
	acted.emit("skill")
	gauge = 0.0
	var air := ACT.num("ult/air_sec", 0.75)
	_ult_t = air
	_invuln_timer = maxf(_invuln_timer, ACT.num("ult/safe_sec", 1.3))
	_ult_list = _get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(global_position) <= ACT.num("ult/range_px", 460.0))
	for e in _ult_list:
		if e.has_method("pop"):
			e.pop(ACT.num("ult/height_px", 190.0), air)
	visual.play_job_fx("flip", Vector2.ZERO, ACT.num("ult/range_px", 460.0))
	AudioManager.play_sfx("level_up", 0.0)
	if combat_provider != null and combat_provider.has_method("on_ult"):
		combat_provider.on_ult(air)
	return true


func _ult_land() -> void:
	var n := 0
	for e in _ult_list:
		if not is_instance_valid(e) or (e.has_method("is_active") and not e.is_active()):
			continue
		n += 1
		_apply_damage_to_enemy(e, ACT.num("ult/mult", 6.0), true, true, true, true, 60.0, false)
		if is_instance_valid(e) and e.has_method("apply_stun"):
			e.apply_stun(ACT.num("ult/stun_sec", 1.0))
	_ult_list = []
	if n > 0:
		multi_hit.emit(n)
	AudioManager.play_sfx("skill_strong", 0.0, 3.0)
	if combat_provider != null and combat_provider.has_method("trigger_camera_shake"):
		combat_provider.trigger_camera_shake(9.0, 0.3)
		combat_provider.trigger_hitstop(0.08)


func use_skill(skill_id: String) -> bool:
	if is_dead or not GameData.skills_by_id.has(skill_id):
		return false
	if float(skill_cooldowns.get(skill_id, 0.0)) > 0.0:
		_queue(skill_id, float(skill_cooldowns[skill_id]))
		return false
	var ks: Dictionary = KIT.current(player_state, skill_id)
	var heals: bool = skill_id == "skill_04" and (ks.is_empty() or bool(ks.get("heal", false)))
	if heals and fx.odd.has("odd_01"):
		if combat_provider != null and combat_provider.get("hud") != null:
			combat_provider.hud.show_toast("「断れない剣」を持っている間、回復の技は使えません", Color("#ffb3a8"), 2.2)
		return false

	if heals and heals_left == 0:
		if combat_provider != null and combat_provider.get("hud") != null:
			combat_provider.hud.show_toast("闘技場で回復の技を使えるのは、1回につき3度までです", Color("#ffb3a8"), 2.2)
		return false
	if heals and heals_left > 0:
		heals_left -= 1

	var s: Dictionary = JOB.skill(player_state, skill_id)
	var mult := float(s.get("mult", 1.0))
	var enemies := _get_active_enemies()

	_skill_k = fx.use_skill(skill_id)
	if _swap_t > 0.0:
		_swap_t = 0.0
		_skill_k *= float(KIT.cfg().get("swap", {}).get("bonus", 1.0))
	acted.emit("skill")
	skill_used.emit(skill_id)
	if not ks.is_empty() and kit_layer() != null:
		_start_skill_cooldown(skill_id)
		kit_layer().use(ks, skill_id)
		return true
	if skill_id in ["skill_01", "skill_02"] and adv.use(skill_id, s, enemies):
		return true
	if job() != JOB.SWORD and skill_id != "skill_04":
		_job_skill(skill_id, mult, enemies)
		return true
	match skill_id:
		"skill_01":
			# 強斬り：節2威力、節6枝（通過=縦長範囲 / 警報=1秒〜1.5秒足止め）、伝説leg_05半減CD
			_start_skill_cooldown(skill_id)
			var reach_mult: float = float(tree_mods.get("strong_reach_mult", 1.0))
			var stun_sec: float = float(tree_mods.get("strong_stun_sec", 0.0))
			var tree_mult: float = float(tree_mods.get("skill_01_mult", 1.0))
			var max_forward: float = 185.0 * reach_mult * body_scale
			var nearest := _find_nearest_enemy(enemies, max_forward + 30.0)
			if nearest != null:
				facing = (nearest.global_position - global_position).normalized()
			visual.play_skill_fx("skill_01", facing)
			AudioManager.play_sfx("skill_strong", 0.05)
			var hits: Array = []
			for e in enemies:
				var diff: Vector2 = e.global_position - global_position
				var forward := diff.dot(facing)
				var side := absf(diff.cross(facing))
				if forward >= -20.0 and forward <= max_forward and side <= 62.0 * body_scale:
					hits.append(e)
			multi_hit.emit(hits.size())
			for e in hits:
				_apply_damage_to_enemy(e, mult * tree_mult, true, true, hits.size() >= 3, _post_dash_bonus_timer > 0.0, 240.0)
				if stun_sec > 0.0 and e.has_method("apply_stun"):
					e.apply_stun(stun_sec)
				elif is_instance_valid(e) and e.has_method("pop"):
					e.pop(ACT.num("pop/height_px", 46.0), ACT.num("pop/sec", 0.34))
			if hits.size() > 0:
				_on_finisher(hits[0])

		"skill_02":
			# 回転斬り：節3威力、節8枝（大皿=1.4〜1.6倍範囲 / おかわり=1秒後追撃）、伝説leg_01追尾皿
			_start_skill_cooldown(skill_id)
			var tree_mult: float = float(tree_mods.get("skill_02_mult", 1.0))
			_execute_spin_strike(mult * tree_mult, false)
			var encore: float = float(tree_mods.get("spin_encore_mult", 0.0))
			if encore > 0.0:
				_spin_encore_timer = 1.0
				_spin_encore_mult = mult * tree_mult * encore

		"skill_03":
			# 突進：節4威力、節9枝（長い廊下=距離1.5倍+0.5秒止め / 曲がり角=2〜3回連続使用）
			var max_charges: int = int(tree_mods.get("dash_max_charges", 1))
			if max_charges > 1:
				if _dash_chain_remaining <= 0:
					_dash_chain_remaining = max_charges - 1
					_dash_chain_window = 2.0
				else:
					_dash_chain_remaining -= 1
					if _dash_chain_remaining <= 0:
						_dash_chain_window = 0.0
						_start_skill_cooldown(skill_id)
					else:
						_dash_chain_window = 2.0
			else:
				_start_skill_cooldown(skill_id)

			var dist_mult: float = float(tree_mods.get("dash_distance_mult", 1.0))
			var nearest := _find_nearest_enemy(enemies, 280.0 * dist_mult)
			if touch_move_vec.length() > 0.2:
				_dash_dir = touch_move_vec.normalized()
			elif nearest != null:
				_dash_dir = (nearest.global_position - global_position).normalized()
			else:
				_dash_dir = facing
			facing = _dash_dir
			_dash_timer = 0.24 * dist_mult
			_post_dash_bonus_timer = 1.0
			_dash_hit_ids.clear()
			_dash_from = global_position
			visual.play_skill_fx("skill_03", _dash_dir)
			AudioManager.play_sfx("skill_dash", 0.05)
			_check_dash_hits()

		"skill_04":
			# 回復：節5回復量、節7枝（特濃=3〜4.5秒被ダメ半減 / こぼす=5〜7.5秒回復水たまり）、伝説leg_03=3秒無敵
			_start_skill_cooldown(skill_id)
			visual.play_skill_fx("skill_04", facing)
			AudioManager.play_sfx("skill_milk", 0.03)
			var before := current_hp
			current_hp = mini(max_hp, current_hp + heal_skill_hp)
			hp_changed.emit(current_hp, max_hp)
			if combat_provider != null and combat_provider.has_method("spawn_damage_number"):
				combat_provider.spawn_damage_number(global_position + Vector2(0, -68), current_hp - before, "heal")

			fx.on_heal()
			if legendary_fx != null:
				legendary_fx.on_player_healed(player_state)
			if job() == "archer":
				speed_mults["cold_milk"] = 1.3
				_cold_t = 3.0
			elif job() == "mage" and combat_provider != null and combat_provider.has_method("heal_party"):
				combat_provider.heal_party(0.25 * float(tree_mods.get("skill_04_heal_mult", 1.0)))

			var shield_sec: float = float(tree_mods.get("milk_shield_sec", 0.0))
			if shield_sec > 0.0:
				_milk_shield_timer = maxf(_milk_shield_timer, shield_sec)

			var puddle_sec: float = float(tree_mods.get("milk_puddle_sec", 0.0))
			if puddle_sec > 0.0 and combat_provider != null and combat_provider.has_method("spawn_milk_puddle"):
				combat_provider.spawn_milk_puddle(global_position, puddle_sec, maxi(4, int(round(float(heal_skill_hp) * 0.25))))

	return true


func job() -> String:
	return String(player_state.job) if player_state != null else JOB.SWORD


# ---------------- 魔法使いと弓使い
## 普通の攻撃。魔法使いは狙った敵とそのすぐ周り、弓使いは一直線に貫く
func _shoot(nearest: Node, enemies: Array, step: int = 0) -> int:
	var last := step == 2
	var cf: Dictionary = JOB.cfg(job())
	var hits: Array = []
	var end := global_position + facing * attack_range * body_scale
	if job() == "mage":
		if nearest != null:
			end = nearest.global_position
			for e in enemies:
				if e.global_position.distance_to(end) <= float(cf.get("basic_splash", 80)) * (1.35 if last else 1.0):
					hits.append(e)
	else:
		hits = _in_line(enemies, facing, (attack_range + 28.0) * body_scale, float(cf.get("basic_width", 30)))
		hits = hits.slice(0, int(cf.get("basic_pierce", 3)) + (3 if last else 0))
		if hits.size() > 0:
			end = global_position + facing * maxf(120.0, (hits[-1].global_position - global_position).dot(facing) + 30.0)
	visual.play_shot(job(), end - global_position)
	for e in hits:
		_apply_damage_to_enemy(e, float(cf.get("basic_mult", 1.0)) * ACT.at("attack/mult", step, 1.0), false, last, hits.size() >= 3, _post_dash_bonus_timer > 0.0, 240.0 if last else 90.0)
	attack_performed.emit(hits.size())
	if hits.size() >= 2:
		multi_hit.emit(hits.size())
	_landed(hits.size())
	if last and hits.size() > 0:
		_on_finisher(hits[0])
	return hits.size()


## 自分から伸びる線の上の敵。近い順
func _in_line(enemies: Array, dir: Vector2, length: float, half_width: float) -> Array:
	var out: Array = []
	for e in enemies:
		var d: Vector2 = e.global_position - global_position
		var f := d.dot(dir)
		if f >= -12.0 and f <= length and absf(d.cross(dir)) <= half_width + 14.0:
			out.append(e)
	out.sort_custom(func(a: Node2D, b: Node2D) -> bool: return (a.global_position - global_position).dot(dir) < (b.global_position - global_position).dot(dir))
	return out


func _job_skill(sid: String, mult: float, enemies: Array) -> void:
	var near := _find_nearest_enemy(enemies, attack_range + 60.0)
	match sid:
		"skill_01":
			_start_skill_cooldown(sid)
			AudioManager.play_sfx("skill_strong", 0.05)
			if near != null:
				facing = (near.global_position - global_position).normalized()
			var m := mult * float(tree_mods.get("skill_01_mult", 1.0))
			var hits: Array = []
			if job() == "mage":
				var r := 120.0 * (1.0 + (float(tree_mods.get("strong_reach_mult", 1.0)) - 1.0) * 0.5) * body_scale
				var at: Vector2 = _best_center(enemies, r) if near != null else global_position + facing * 200.0
				hits = enemies.filter(func(e: Node2D) -> bool: return e.global_position.distance_to(at) <= r)
				visual.play_job_fx("rain", at - global_position, r)
			else:
				var ln := 480.0 * float(tree_mods.get("strong_reach_mult", 1.0)) * body_scale
				facing = _best_line(enemies, ln) if near != null else facing
				hits = _in_line(enemies, facing, ln, 40.0)
				visual.play_job_fx("needle", facing * ln, 40.0)
			multi_hit.emit(hits.size())
			for e in hits:
				_apply_damage_to_enemy(e, m, true, true, hits.size() >= 3, _post_dash_bonus_timer > 0.0, 120.0)
				if float(tree_mods.get("strong_stun_sec", 0.0)) > 0.0:
					if e.has_method("apply_stun"):
						e.apply_stun(float(tree_mods["strong_stun_sec"]))
		"skill_02":
			_start_skill_cooldown(sid)
			var m := mult * float(tree_mods.get("skill_02_mult", 1.0))
			_job_burst(m, false)
			var encore := float(tree_mods.get("spin_encore_mult", 0.0))
			if encore > 0.0:
				_spin_encore_timer = 1.0
				_spin_encore_mult = m * encore
		"skill_03":
			_use_dash_charge(sid)
			var dist := (260.0 if job() == "mage" else 210.0) * float(tree_mods.get("dash_distance_mult", 1.0))
			var dir := facing
			if touch_move_vec.length() > 0.2 and job() == "mage":
				dir = touch_move_vec.normalized()
			elif near != null:
				dir = (global_position - near.global_position).normalized()   # 敵から離れる向き
			elif job() == "archer":
				dir = -facing
			var from := global_position
			AudioManager.play_sfx("skill_dash", 0.05)
			if job() == "archer" and combat_provider != null and combat_provider.get("hazards") != null:
				var h: Node2D = combat_provider.hazards
				h.add_patch(h.to_local(from), 95.0, 4.0, "carpet", false, true)
			global_position = _free_spot(from, dir, dist)
			_invuln_timer = maxf(_invuln_timer, 0.4)
			_post_dash_bonus_timer = 1.0
			visual.play_job_fx("drawer" if job() == "mage" else "hop", from - global_position, 40.0)
			fx.dash_trail(from, global_position)
			if float(tree_mods.get("dash_stun_sec", 0.0)) > 0.0:
				var c := global_position if job() == "mage" else from
				for e in enemies:
					if e.global_position.distance_to(c) < 130.0 and e.has_method("apply_stun"):
						e.apply_stun(float(tree_mods["dash_stun_sec"]))


## 停電 / 十二時
func _job_burst(m: float, is_encore: bool) -> void:
	var k := float(tree_mods.get("spin_radius_mult", 1.0)) * body_scale
	var enemies := _get_active_enemies()
	var hits: Array = []
	AudioManager.play_sfx("skill_spin", 0.05)
	if job() == "mage":
		var r := 230.0 * k
		hits = enemies.filter(func(e: Node2D) -> bool: return e.global_position.distance_to(global_position) <= r)
		visual.play_job_fx("blackout", Vector2.ZERO, r)
	else:
		var r := 330.0 * k
		for e in enemies:
			var d: Vector2 = e.global_position - global_position
			# 12本の針。どれかの線の上にいる敵に当たる
			var a := d.angle()
			var near_a := roundf(a / (TAU / 12.0)) * (TAU / 12.0)
			if d.length() <= r and absf(sin(a - near_a)) * d.length() <= 34.0:
				hits.append(e)
		visual.play_job_fx("twelve", Vector2.ZERO, r)
	multi_hit.emit(hits.size())
	for e in hits:
		_apply_damage_to_enemy(e, m, true, false, true, _post_dash_bonus_timer > 0.0, 60.0 if job() == "mage" else 200.0)
		if job() == "mage" and e.has_method("apply_stun"):
			e.apply_stun(2.0)
	if not is_encore and legendary_fx != null and legendary_fx.should_spawn_homing_plates(player_state) and combat_provider != null:
		combat_provider.spawn_homing_plates(global_position, maxi(1, int(round(attack_power * 0.65 * skill_damage_mult))), 4)


## いちばん多く巻き込める所
func _best_center(enemies: Array, r: float) -> Vector2:
	var best := global_position
	var bn := -1
	for e in enemies:
		if e.global_position.distance_to(global_position) > attack_range + 60.0:
			continue
		var n := 0
		for o in enemies:
			if o.global_position.distance_to(e.global_position) <= r:
				n += 1
		if n > bn:
			bn = n
			best = e.global_position
	return best


func _best_line(enemies: Array, ln: float) -> Vector2:
	var best := facing
	var bn := -1
	for e in enemies:
		var d: Vector2 = e.global_position - global_position
		if d.length() > attack_range + 60.0 or d.length() < 1.0:
			continue
		var n := _in_line(enemies, d.normalized(), ln, 40.0).size()
		if n > bn:
			bn = n
			best = d.normalized()
	return best


## 障害物にも、街の外にもはみ出さない、いちばん遠い所
func _free_spot(from: Vector2, dir: Vector2, dist: float) -> Vector2:
	var col := move_and_collide(dir * dist, true)
	if col == null:
		return from + dir * dist
	# 間に低い物があっても、その先が空いていれば越えられる
	var tr2 := global_transform
	for k in [1.0, 0.85, 0.7]:
		tr2.origin = from + dir * dist * float(k)
		if not test_move(tr2, Vector2(0.1, 0.0)):
			return tr2.origin
	return from + col.get_travel()


## 続けて使える回数(枝)の管理。剣士の突進と同じ決まり
func _use_dash_charge(sid: String) -> void:
	var n := int(tree_mods.get("dash_max_charges", 1))
	if n <= 1:
		_start_skill_cooldown(sid)
		return
	if _dash_chain_remaining <= 0:
		_dash_chain_remaining = n - 1
		_dash_chain_window = 2.0
		return
	_dash_chain_remaining -= 1
	_dash_chain_window = 2.0 if _dash_chain_remaining > 0 else 0.0
	if _dash_chain_remaining <= 0:
		_start_skill_cooldown(sid)


func _execute_spin_strike(effective_mult: float, is_encore: bool) -> void:
	var radius: float = 185.0 * float(tree_mods.get("spin_radius_mult", 1.0)) * body_scale
	visual.play_skill_fx("skill_02", facing)
	AudioManager.play_sfx("skill_spin", 0.05)
	var enemies := _get_active_enemies()
	var hits: Array = []
	for e in enemies:
		if e.global_position.distance_to(global_position) <= radius:
			hits.append(e)
	multi_hit.emit(hits.size())
	for e in hits:
		_apply_damage_to_enemy(e, effective_mult, true, false, true, _post_dash_bonus_timer > 0.0, 210.0)

	# 伝説 leg_01「火曜日」: 回転斬りで飛び散る皿が近くの敵を3秒間追いかける
	if not is_encore and legendary_fx != null and legendary_fx.should_spawn_homing_plates(player_state):
		if combat_provider != null and combat_provider.has_method("spawn_homing_plates"):
			var plate_dmg: int = maxi(1, int(round(attack_power * 0.65 * skill_damage_mult)))
			combat_provider.spawn_homing_plates(global_position, plate_dmg, 4)


func _check_dash_hits() -> void:
	var s: Dictionary = GameData.skills_by_id.get("skill_03", {})
	var mult := float(s.get("mult", 1.2)) * float(tree_mods.get("skill_03_mult", 1.0))
	var stun_sec: float = float(tree_mods.get("dash_stun_sec", 0.0))
	for e in _get_active_enemies():
		var eid: int = e.get_instance_id()
		if _dash_hit_ids.has(eid):
			continue
		if e.global_position.distance_to(global_position) <= 68.0 * body_scale:
			_dash_hit_ids[eid] = true
			_apply_damage_to_enemy(e, mult, true, false, false, true, 190.0)
			if stun_sec > 0.0 and e.has_method("apply_stun"):
				e.apply_stun(stun_sec)


func _apply_damage_to_enemy(
	enemy: Node,
	skill_mult: float,
	is_skill: bool,
	is_heavy: bool,
	is_wide: bool,
	is_dash_hit: bool,
	knockback: float,
	fills: bool = true                       # 大技のゲージがたまるか
) -> void:
	var crowd_mult: float = 1.0
	var counter_mult: float = 1.0
	if legendary_fx != null:
		crowd_mult = legendary_fx.get_crowd_attack_multiplier(player_state, global_position, _get_active_enemies())
		counter_mult = legendary_fx.consume_next_hit_multiplier(player_state)

	var raw_dmg: float = attack_power * crowd_mult * counter_mult * skill_mult * (skill_damage_mult * _skill_k if is_skill else 1.0) * fx.power() * adv.mult_for(enemy) * (kit.power() if kit != null else 1.0)
	if combat_provider != null and combat_provider.has_method("get_damage_mult_for"):
		raw_dmg *= float(combat_provider.get_damage_mult_for(enemy))
	var hit_weakness := false
	if enemy.has_method("check_weakness"):
		hit_weakness = enemy.check_weakness(global_position, skill_mult, is_heavy, is_wide, is_dash_hit)

	var is_crit := false
	if hit_weakness:
		raw_dmg *= GameData.get_weakness_multiplier()
	elif sure_crits > 0 or (not fx.no_crit() and (fx.sure_crit(enemy) or randf() < crit_chance)):
		is_crit = true
		sure_crits = maxi(0, sure_crits - 1)
		raw_dmg *= crit_multiplier
		fx.on_crit(enemy)

	# くずし: 構えている敵に、強い技か、突き抜け斬りを当てる。普通の攻撃を続けるだけでは、くずれない
	var broke: bool = is_heavy and (is_skill or is_dash_hit) and enemy.has_method("try_break") and enemy.try_break()
	if broke:
		raw_dmg *= ACT.num("break/mult", 1.5)
		gauge += ACT.num("gauge/break", 8.0)
	if fills:
		gauge += ACT.num("gauge/hit", 1.5) + (ACT.num("gauge/weak", 1.5) if hit_weakness else 0.0)

	# 普通の攻撃は、狙った1体に強く、まわりには弱い。構えた敵は、普通の攻撃を受け止める
	var plain := not is_skill and not is_dash_hit
	if plain and target != null and enemy != target:
		raw_dmg *= ACT.num("plain/side_mult", 1.0)
	if plain and not hit_weakness and enemy.has_method("guards_plain") and enemy.guards_plain():
		raw_dmg *= ACT.num("plain/guard_mult", 1.0)
		enemy.show_guard()

	var final_dmg := maxi(1, int(round(raw_dmg)))
	var kb_dir: Vector2 = (enemy.global_position - global_position).normalized()
	if kb_dir.length_squared() < 0.001:
		kb_dir = facing
	enemy.take_damage(final_dmg, kb_dir * knockback, hit_weakness, is_crit)
	hit_landed.emit(hit_weakness)
	adv.on_hit(enemy)
	if is_crit and combat_provider != null and combat_provider.has_method("trigger_hitstop"):
		combat_provider.trigger_hitstop(ACT.num("feel/crit_stop_sec", 0.025))
	if combat_provider != null and combat_provider.has_method("on_hit_impact"):
		combat_provider.on_hit_impact(enemy.global_position, is_heavy or hit_weakness or is_crit or counter_mult > 1.5, kb_dir)


func is_milk_shield_active() -> bool:
	return _milk_shield_timer > 0.0


func take_damage(amount: int) -> void:
	if is_dead or in_safe_zone:   # 街の中には、攻撃も届かない
		return
	if _roll_t > 0.0 or _roll_safe > 0.0:
		_perfect()
		return
	if _invuln_timer > 0.0 or _pierce_t > 0.0:
		return
	if kit != null and kit.blocked():
		return
	if _try_clash():
		return
	if combat_provider != null and combat_provider.has_method("guarded") and combat_provider.guarded():   # 2人の技「同じ箱」
		return
	# 伝説 leg_03「二階の鍵」: 回復後3秒間は攻撃を受けない
	if legendary_fx != null and legendary_fx.is_heal_invulnerable():
		return

	acted.emit("hurt")
	var reduced: float = float(amount) * (1.0 - damage_reduce) * damage_taken_mult * fx.on_hurt()
	if combat_provider != null and combat_provider.has_method("hurt_mult"):
		reduced *= float(combat_provider.hurt_mult())
	# 技の枝「特濃」: 回復後3秒〜4.5秒は受けるダメージ半分
	if _milk_shield_timer > 0.0:
		reduced *= 0.5
	if kit != null:
		reduced *= kit.hurt()
	var dmg := maxi(1, int(round(reduced)))
	if kit != null:
		dmg = kit.soak(dmg)
	current_hp = maxi(0, current_hp - dmg)
	_invuln_timer = ACT.num("hurt/safe_sec", 0.9)
	var foe := _find_nearest_enemy(_get_active_enemies(), 260.0)
	if foe != null and _step_t <= 0.0:
		_shove = (global_position - foe.global_position).normalized() * ACT.num("hurt/shove", 300.0)
		_shove_t = 0.12
	if combat_provider != null and combat_provider.has_method("trigger_hitstop"):
		combat_provider.trigger_hitstop(ACT.num("hurt/stop_sec", 0.1))
	gauge += ACT.num("gauge/hurt", 4.0)
	visual.play_hurt_flash()
	AudioManager.play_sfx("player_hurt", 0.06)
	hp_changed.emit(current_hp, max_hp)

	# 伝説 leg_04「裏返しの外套」: 攻撃を受けると次の一撃の威力が2倍
	if legendary_fx != null:
		legendary_fx.on_player_damaged(player_state)

	if combat_provider != null and combat_provider.has_method("spawn_damage_number"):
		combat_provider.spawn_damage_number(global_position + Vector2(0, -64), dmg, "player_hurt")
	if combat_provider != null and combat_provider.has_method("trigger_camera_shake"):
		combat_provider.trigger_camera_shake(ACT.num("hurt/shake", 9.0), 0.2)

	if current_hp <= 0 and (fx.revive() or (combat_provider != null and combat_provider.has_method("try_revive") and combat_provider.try_revive())):
		current_hp = maxi(1, max_hp / 2)
		_invuln_timer = 2.0
		hp_changed.emit(current_hp, max_hp)
	if current_hp <= 0 and spar.is_valid():
		current_hp = 1
		hp_changed.emit(current_hp, max_hp)
		spar.call()
		return
	if current_hp <= 0:
		is_dead = true
		_respawn_timer = respawn_seconds
		player_died.emit()


func _finish_respawn() -> void:
	is_dead = false
	current_hp = max_hp
	_invuln_timer = 1.2
	_milk_shield_timer = 0.0
	_step_t = 0.0
	_pierce_t = 0.0
	_strike = Callable()
	_roll_t = 0.0
	_queued = ""
	_ult_t = 0.0
	_ult_list = []
	_spin_encore_timer = 0.0
	_dash_chain_remaining = 0
	if legendary_fx != null:
		legendary_fx.reset_combat_state()
	var respawn_world := Vector2.ZERO
	if combat_provider != null and combat_provider.has_method("get_respawn_world_pos"):
		respawn_world = combat_provider.get_respawn_world_pos()
	hp_changed.emit(current_hp, max_hp)
	player_respawned.emit(respawn_world)


func _get_active_enemies() -> Array:
	if combat_provider != null and combat_provider.has_method("get_active_enemies"):
		return combat_provider.get_active_enemies()
	return []


func _find_nearest_enemy(enemies: Array, max_dist: float) -> Node:
	var best: Node = null
	var best_d2 := max_dist * max_dist
	for e in enemies:
		var d2 := global_position.distance_squared_to(e.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = e
	return best
