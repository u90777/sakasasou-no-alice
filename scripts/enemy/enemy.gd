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

const SEND_SEC := 0.62        # 倒した物が、逆さになって上へ返るまで
const VISUAL_SCRIPT := preload("res://scripts/enemy/enemy_visual.gd")
const C := preload("res://scripts/systems/content.gd")
const ACT := preload("res://scripts/systems/action.gd")
const TR := preload("res://scripts/enemy/enemy_tricks.gd")
const MOV := preload("res://scripts/enemy/enemy_moves.gd")
const ART := preload("res://scripts/enemy/enemy_arts.gd")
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

# 段階4〜6の敵(data/config/enemy_moves.json)
var mv: Dictionary = {}
var group: Array = []                 # 同じ群れの仲間
var is_leader: bool = false
var attack_point: Vector2 = Vector2.ZERO
var hits_taken: int = 0
var called_back: bool = false         # 呼び戻した敵は素材を落とさない
var event_tag: String = ""            # 点呼などの出来事で出た敵
var enraged: bool = false
var _around_t: float = 0.0           # 置き物に引っかかった時、横へ回り込む残り時間
var _around_len: float = 1.0
var _around_at: int = -10000
var _around_side: float = 1.0
var hold_attack: float = 0.0          # 放送などで攻撃しない時間
var slow_timer: float = 0.0
var life_left: float = -1.0           # 0になると消える(金色の馬脚電話)
var _taunt_timer: float = 0.0
var _main_player: Node2D = null
var _side: float = 1.0
var _turn_timer: float = 0.0
var _flee_dir: Vector2 = Vector2.RIGHT
var _hit_since_song: bool = false
var _next_flee_dir: Vector2 = Vector2.UP
var _dying_from_windup: bool = false
var outlined: bool = false             # 余白の「輪郭」。元の敵の線だけの姿
var trk: Dictionary = {}               # 段階7以降の敵が覚えておく値
var last_hit: Dictionary = {}         # 今受けた攻撃の種類

# 動きのキレ(data/config/action.json)
var _air_t: float = 0.0                # 浮かされている残り
var _air_len: float = 1.0
var _air_h: float = 0.0
var _flinch_t: float = 0.0
var _hop_t: float = 0.0
var _fly: Vector2 = Vector2.ZERO
var _pounce_t: float = 0.0             # 飛びかかっている残り
var _pounce_wait: float = 1.0
var _wind_len: float = 0.8             # 今の構えの長さ(毎回少し違う)
var _slip_t: float = 0.0               # 跳びのいている残り
var _slip_v: Vector2 = Vector2.ZERO
var _calm_t: float = 0.0               # 追うのをやめた後、気にしない残り秒
var hunting: bool = false              # 戦いの音を聞いて、遠くから集まってきた
var _chain: int = 0                    # 主が、続けて攻撃した回数
var _hop_wait: float = 2.0
var _hop_dir: Vector2 = Vector2.ZERO
var _apart: Vector2 = Vector2.ZERO
var _orbit: float = 1.0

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
	enemy_level = maxi(1, p_level)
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
	max_hp = maxi(1, int(round(float(max_hp) * lerpf(1.0, ACT.num("enemy/hp_k", 1.0), clampf(float(enemy_level - 1) / ACT.num("enemy/hp_ramp_lv", 6.0), 0.0, 1.0)))))
	current_hp = max_hp
	attack_power = maxi(1, int(round(base_atk * (1.0 + atk_pct * lv_steps))))
	move_speed = float(p_data.get("speed", type_defaults.get("speed", 80)))
	attack_range = float(p_data.get("range_px", 90))
	windup_duration = float(p_data.get("windup_s", 0.8))
	attack_interval = float(p_data.get("interval_s", 1.5))

	# 合図と間隔を短くして、敵からも仕掛けてくるようにする
	windup_duration = maxf(minf(windup_duration, ACT.num("enemy/windup_min_sec", 0.42)), windup_duration * ACT.num("enemy/windup_k", 1.0))
	attack_interval *= ACT.num("enemy/interval_k", 1.0)

	global_position = spawn_pos
	home_pos = spawn_pos
	player_ref = p_player
	spawner_ref = p_spawner
	combat_provider = p_combat

	state = State.WANDER
	_state_timer = randf_range(0.8, 2.2)
	_cooldown_timer = randf_range(0.2, 0.8) * ACT.num("enemy/first_wait_k", 1.0)
	_air_t = 0.0
	_flinch_t = 0.0
	_hop_t = 0.0
	_hop_wait = randf_range(0.6, 2.4)
	_apart = Vector2.ZERO
	_orbit = 1.0 if randf() < 0.5 else -1.0
	_stun_timer = 0.0
	_wander_dir = Vector2.from_angle(randf() * TAU)
	_knockback_vel = Vector2.ZERO
	_has_attack_slot = false
	_attack_hit_applied = false
	_speech_text = ""
	_snap_sfx_step = 0

	outlined = bool(p_data.get("outline", false))
	mv = C.move(enemy_id)
	attack_range = float(mv.get("range", attack_range))   # 図鑑の間合いは落ちる物の大きさで、投げ始める距離とは別
	TR.begin(self)
	last_hit = {}
	scale = Vector2.ONE
	modulate = Color.WHITE
	group = []
	is_leader = false
	hits_taken = 0
	called_back = false
	event_tag = ""
	enraged = false
	hold_attack = 0.0
	_around_t = 0.0
	_pounce_t = 0.0
	_pounce_wait = randf_range(0.3, 1.5)
	_wind_len = windup_duration
	_slip_t = 0.0
	hunting = false
	_calm_t = 0.0
	_fly = Vector2.ZERO
	_chain = 0
	_around_side = 1.0 if randf() < 0.5 else -1.0
	slow_timer = 0.0
	life_left = -1.0
	_taunt_timer = 0.0
	_main_player = p_player
	_side = 1.0 if randf() < 0.5 else -1.0
	_turn_timer = 0.0
	_flee_dir = Vector2.from_angle(randf() * TAU)

	visible = true
	set_physics_process(true)
	if visual != null:
		visual.setup_enemy(enemy_id, attack_range, enemy_level)
		visual.set_outlined(outlined)


func deactivate() -> void:
	ART.cancel(self)
	_release_slot()
	state = State.POOLED
	visible = false
	set_physics_process(false)
	velocity = Vector2.ZERO
	_stun_timer = 0.0
	_speech_text = ""


## 図鑑や依頼に数える時の名前
func record_id() -> String:
	return "special_03" if outlined else enemy_id


## 仲間(カド)が敵を引き付ける。時間が過ぎると主人公へ戻る。
func taunt(target: Node2D, sec: float) -> void:
	if not is_active() or String(mv.get("style", "")) == "flee":
		return
	player_ref = target
	_taunt_timer = sec


func scale_hp(k: float) -> void:
	max_hp = maxi(1, int(round(float(max_hp) * k)))
	current_hp = max_hp


func apply_stun(duration: float) -> void:
	if not is_active() or duration <= 0.0:
		return
	if String(trk.get("big_kind", "")) == "boss":
		duration *= 0.5   # 主は、止まる時間が半分
	MOV.cancel(self)
	ART.cancel(self)
	_stun_timer = maxf(_stun_timer, duration)
	if state == State.WINDUP or state == State.ATTACK:
		_release_slot()
		state = State.CHASE


## 群れの「班長」。体が大きく、手ごわく、軽い攻撃ではひるまない。順番を待たずに攻撃する
func make_chief() -> void:
	trk["chief"] = true
	max_hp = maxi(1, int(round(float(max_hp) * ACT.num("chief/hp_k", 5.0))))
	current_hp = max_hp
	attack_power = maxi(1, int(round(float(attack_power) * ACT.num("chief/attack_k", 1.25))))
	if visual != null:
		visual.size_k = ACT.num("chief/size", 1.35)


func is_chief() -> bool:
	return trk.has("chief")


## 剣で弾かれた。攻撃をやめ、少しの間よろける(主は、よろけるだけで倒れない)
func clashed(back: Vector2) -> void:
	_release_slot()
	state = State.RECOVER
	_attack_hit_applied = true
	_state_timer = ACT.num("clash/foe_down_sec", 0.8) * (0.6 if is_big() else 1.0)
	_cooldown_timer = attack_interval
	if not is_big():
		_knockback_vel = -back * 330.0
	if visual != null:
		visual.trigger_hit_flash()


func is_big() -> bool:
	return String(trk.get("big_kind", "")) != ""


## 浮かせる。主と珍しい敵は、重くて浮かない
func pop(height: float, sec: float) -> void:
	if not is_active() or is_big() or trk.has("locked"):
		return
	if height < 100.0:
		# 普通の攻撃では、構えた敵は浮かない。一度浮いた敵も、しばらくは浮かない
		if is_chief() or state == State.WINDUP or state == State.ATTACK or float(trk.get("heavy_until", 0.0)) > Engine.get_physics_frames():
			return
		trk["heavy_until"] = Engine.get_physics_frames() + ACT.num("pop/again_sec", 4.0) * 60.0
		_cooldown_timer = 0.0
	MOV.cancel(self)
	ART.cancel(self)
	_air_t = sec
	_air_len = maxf(sec, 0.05)
	_air_h = height
	_release_slot()
	if state == State.WINDUP or state == State.ATTACK:
		state = State.CHASE


## 攻撃の合図の途中に重い一撃を受けると、体勢がくずれて、攻撃をやめる
func try_break() -> bool:
	if state != State.WINDUP or is_big() or float(trk.get("firm_until", 0.0)) > Engine.get_physics_frames():
		return false
	trk["firm_until"] = Engine.get_physics_frames() + ACT.num("break/again_sec", 8.0) * 60.0
	trk.erase("combo")
	_release_slot()
	state = State.RECOVER
	_state_timer = ACT.num("break/sec", 1.1)
	_cooldown_timer = 0.0   # 立ち直ると、すぐに攻撃し返す
	if combat_provider != null and combat_provider.has_method("spawn_word"):
		combat_provider.spawn_word(global_position + Vector2(0, -104), "くずし!", Color("#ffd34d"))
	return true


## 攻撃の合図を出している間
func winding_up() -> bool:
	return state == State.WINDUP


## 攻撃の合図の間は、普通の攻撃を受け止める。技、突き抜け斬り、弱点は、そのまま効く
func guards_plain() -> bool:
	return (state == State.WINDUP or state == State.ATTACK) and not is_big() and _stun_timer <= 0.0


func show_guard() -> void:
	ART.on_guard(self)
	trk["guard_ms"] = Time.get_ticks_msec()
	if Time.get_ticks_msec() - _guard_sfx_ms > 120:
		_guard_sfx_ms = Time.get_ticks_msec()
		AudioManager.play_sfx("clash", 0.12, -10.0)
	# 効く攻め方を、遊び始めてから3回だけ教える
	if _guard_told < 3 and Time.get_ticks_msec() - _guard_told_ms > 6000 and combat_provider != null and combat_provider.has_method("spawn_word"):
		_guard_told += 1
		_guard_told_ms = Time.get_ticks_msec()
		combat_provider.spawn_word(global_position + Vector2(0, -104), "技か、回避斬りで!", Color("#dfefff"))


## 街の範囲から押し出す。街の下の縁では、体の絵が街に重ならない分だけ、広めに離す
func keep_out(rects: Array, origin: Vector2) -> void:
	var p := global_position + origin
	for r in rects:
		var a: Rect2 = r.grow_individual(OUT_PX, OUT_PX, OUT_PX, OUT_PX + 70.0)
		if not a.has_point(p):
			continue
		var l := p.x - a.position.x
		var rr := a.end.x - p.x
		var u := p.y - a.position.y
		var d := a.end.y - p.y
		var m := minf(minf(l, rr), minf(u, d))
		var q := p
		if m == l:
			q.x = a.position.x
		elif m == rr:
			q.x = a.end.x
		elif m == u:
			q.y = a.position.y
		else:
			q.y = a.end.y
		global_position = q - origin
		_pounce_t = 0.0
		if a.has_point(home_pos + origin) or state == State.RETURN:
			home_pos = global_position + (q - r.get_center()).normalized() * 60.0   # 街をまたいで帰らず、ここを新しい居場所にする
		if state == State.WANDER:
			_wander_dir = (q - r.get_center()).normalized()
		return


func is_stunned() -> bool:
	return _stun_timer > 0.0


func is_active() -> bool:
	return state != State.POOLED and state != State.DYING


func shift_origin(offset: Vector2) -> void:
	global_position += offset
	home_pos += offset


func check_weakness(attacker_pos: Vector2, skill_mult: float, is_heavy: bool, is_wide: bool, is_dash_hit: bool) -> bool:
	last_hit = {"heavy": is_heavy or skill_mult >= 1.8, "wide": is_wide, "dash": is_dash_hit}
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
	hits_taken += 1
	if trk.has("locked"):
		# 役目の交換: 鍵をかけて閉じこもっている。強い一撃で開く
		if bool(last_hit.get("heavy", false)):
			trk.erase("locked")
			_speech_text = ""
			if combat_provider != null and combat_provider.get("features") != null:
				combat_provider.features.life.on_unlocked(self)
		else:
			amount = maxi(1, amount / 4)
	if not trk.has("from_f"):
		trk["from_f"] = Engine.get_physics_frames()
	trk["big"] = maxi(int(trk.get("big", 0)), amount)
	_hit_since_song = true
	if not mv.is_empty():
		amount = _modify_damage(amount, knockback)
		if amount <= 0:
			return
	current_hp = maxi(0, current_hp - amount)
	_knockback_vel = knockback * (0.12 if String(trk.get("big_kind", "")) == "boss" else (0.3 if is_chief() else 1.0))
	if state == State.WINDUP or state == State.ATTACK:
		_knockback_vel *= ACT.num("moves/brace_k", 0.2)   # 構えた敵は踏みとどまる。殴り続けても、攻撃は止まらない
	if current_hp > 0 and player_ref != null and is_instance_valid(player_ref):
		MOV.on_hurt(self, player_ref.global_position)
	wake()
	if state != State.ATTACK and not is_big() and not is_chief():
		_flinch_t = ACT.num("enemy/flinch_sec", 0.1)
	_add_poise()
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


## 主は、攻撃を重ねると体勢がくずれ、しばらく動けなくなる
func _add_poise() -> void:
	if String(trk.get("big_kind", "")) != "boss" or _stun_timer > 0.0:
		return
	var need := float(trk.get("poise_max", ACT.num("boss/poise", 45.0)))
	trk["poise_max"] = need
	trk["poise"] = float(trk.get("poise", 0.0)) + (ACT.num("boss/heavy", 4.0) if bool(last_hit.get("heavy", false)) else 1.0)
	if float(trk["poise"]) >= need:
		trk["poise"] = 0.0
		trk["poise_max"] = need * ACT.num("boss/poise_grow", 1.2)
		apply_stun(ACT.num("boss/down_sec", 6.0))
		if combat_provider != null and combat_provider.has_method("spawn_word"):
			combat_provider.spawn_word(global_position + Vector2(0, -170), "体勢がくずれた!", Color("#ffd34d"))


func _begin_death() -> void:
	_dying_from_windup = state == State.WINDUP
	MOV.cancel(self)
	ART.cancel(self)
	_fly = Vector2.ZERO if is_big() or move_speed <= 0.0 else _knockback_vel.limit_length(1.0) * ACT.num("enemy/die_fly", 420.0)
	_release_slot()
	state = State.DYING
	_state_timer = SEND_SEC
	_stun_timer = 0.0
	_speech_text = ""
	var vol_db: float = float(GameData.combat_feel.get("kill_sfx_volume_db", 1.5))
	var jitter: float = float(GameData.combat_feel.get("kill_sfx_pitch_jitter", 0.06))
	match enemy_id:
		"parlor_01":
			AudioManager.play_sfx("bathtub_drain", jitter, vol_db)
		"parlor_02":
			AudioManager.play_sfx("phone_defeated", jitter, vol_db)
	if not mv.is_empty():
		_on_death_special()
	defeated.emit(self, record_id(), global_position)


func _physics_process(delta: float) -> void:
	if state == State.POOLED:
		return
	# 主人公がぎりぎりで回避した後は、敵の時間だけがゆっくりになる
	delta *= _foe_time()

	if state == State.DYING:
		_state_timer -= delta
		# とどめの勢いで飛んでから、上へ返る
		global_position += _fly * delta
		_fly *= exp(-delta * 7.0)
		if visual != null:
			visual.update_visual(
				delta, false, facing, 0.0, is_on_night_ground,
				false, 0.0, false, attack_dir, "", true, 1.0 - maxf(0.0, _state_timer / SEND_SEC)
			)
		if _state_timer <= 0.0:
			deactivate()
		return

	if hold_attack > 0.0:
		hold_attack -= delta
	if slow_timer > 0.0:
		slow_timer -= delta
	if _taunt_timer > 0.0:
		_taunt_timer -= delta
		if _taunt_timer <= 0.0 or player_ref == null or not is_instance_valid(player_ref) or bool(player_ref.get("is_dead")):
			_taunt_timer = 0.0
			player_ref = _main_player
	if life_left > 0.0:
		life_left -= delta
		if life_left <= 0.0:
			deactivate()
			return

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	# ノックバック減衰
	if _knockback_vel.length_squared() > 4.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 950.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	_flinch_t = maxf(0.0, _flinch_t - delta)
	_calm_t = maxf(0.0, _calm_t - delta)
	# 浮かされている間。上で逆さになり、落ちてくる
	if visual != null:
		visual.lift = 0.0
	if _air_t > 0.0:
		_air_t = maxf(0.0, _air_t - delta)
		var k := 1.0 - _air_t / _air_len
		velocity = _knockback_vel
		move_and_slide()
		if visual != null:
			visual.lift = _air_h * sin(PI * (pow(k, 0.7) if _air_h > 100.0 else k))
			visual.spin = PI * smoothstep(0.0, 0.5, k) if _air_h > 100.0 else 0.0
			visual.update_visual(delta, false, facing, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground, false, 0.0, false, attack_dir, "", false, 0.0)
			if _air_t <= 0.0:
				visual.lift = 0.0
				visual.spin = 0.0
				visual.land()
		return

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

	if trk.has("locked"):
		_speech_text = "(鍵がかかっている)"
		if visual != null:
			TR._show(self, delta, false)
		return

	if MOV.tick(self, delta) or ART.tick(self, delta):
		return

	if _slip_t > 0.0:
		_slip_t -= delta
		velocity = _slip_v
		move_and_slide()
		if visual != null:
			visual.lift = 22.0 * sin(PI * clampf(_slip_t / 0.18, 0.0, 1.0))
			visual.update_visual(delta, true, facing, float(current_hp) / float(max(max_hp, 1)), is_on_night_ground, false, 0.0, false, attack_dir, _speech_text, false, 0.0)
		return

	if not mv.is_empty() and TR.tick(self, delta):
		if bool(trk.has("bow_out")) and visual != null:
			TR._show(self, delta, false)
		return

	var move_vel := Vector2.ZERO
	var player_valid: bool = player_ref != null and is_instance_valid(player_ref) and not bool(player_ref.get("is_dead"))
	var dist_to_player := global_position.distance_to(player_ref.global_position) if player_valid else 99999.0
	var dist_from_home := global_position.distance_to(home_pos)
	# 街の中と、寝転んでいない安全な場所では、敵は主人公を追わない
	if player_valid and bool(player_ref.get("in_safe_zone")):
		player_valid = false
		if state == State.CHASE or state == State.WINDUP:
			_release_slot()
			state = State.RETURN
	if String(mv.get("style", "")) == "flee":
		_process_flee(delta, player_valid)
		return

	match state:
		State.WANDER:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state_timer = randf_range(1.0, 2.6)
				_wander_dir = Vector2.from_angle(randf() * TAU) if randf() < 0.7 else Vector2.ZERO
			if _wander_dir != Vector2.ZERO and combat_provider != null and combat_provider.has_method("is_spawn_blocked") and combat_provider.is_spawn_blocked(global_position + _wander_dir * 30.0):
				# 歩き回っていて、街や部屋へ入りそうなら、元の所へ引き返す
				_wander_dir = (home_pos - global_position).normalized()
			move_vel = _filter_movement(_wander_dir * (move_speed * 0.45))
			if player_valid and dist_to_player <= _notice_px() and (_calm_t <= 0.0 or _fight_on() or dist_to_player < ACT.num("notice/touch_px", 90.0)):
				state = State.CHASE

		State.CHASE:
			if not player_valid or (event_tag == "" and not hunting and not _fight_on() and (dist_from_home > LEASH_DISTANCE or (player_ref == _main_player and dist_to_player > ACT.num("notice/give_up_px", 250.0) * (1.6 if is_big() else 1.0)))):
				# 主人公に戦う気がなく、離れていくなら、追うのをやめて、少しの間は気にしない
				_release_slot()
				_pounce_t = 0.0
				_calm_t = ACT.num("notice/calm_sec", 4.0)
				home_pos = global_position if dist_from_home > 200.0 and not is_big() else home_pos
				state = State.RETURN
			else:
				var to_p := (player_ref.global_position - global_position)
				var dir := to_p.normalized()
				facing = dir
				if hold_attack <= 0.0 and _cooldown_timer <= 0.0 and (_can_start_attack(to_p) or ART.can(self, to_p)) and _try_claim_slot():
					trk.erase("called")
					if not MOV.chief_turn(self) and not ART.turn(self):
						if _can_start_attack(to_p):
							_start_windup(dir)
						else:
							_release_slot()   # 芸が込み合っていた。いつもの間合いまで寄る
				else:
					move_vel = _action_move(to_p, delta)
					if _around_t > 0.0:
						_around_t -= delta
						move_vel = move_vel.rotated(_around_side * 1.35)

		State.WINDUP:
			_state_timer -= delta
			var prog := 1.0 - clampf(_state_timer / maxf(_wind_len, 0.05), 0.0, 1.0)
			move_vel = MOV.aim(self, prog)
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
			elif player_valid and _fight_on() and dist_to_player <= _notice_px():
				state = State.CHASE   # 主人公が攻撃を再開したら、引き返して向かってくる
			else:
				move_vel = _filter_movement(to_home.normalized() * move_speed)

	if _flinch_t > 0.0 and state != State.ATTACK:
		move_vel = Vector2.ZERO
	elif state == State.CHASE or state == State.WANDER or state == State.RECOVER or (state == State.WINDUP and _state_timer > _wind_len * 0.4):
		move_vel += _keep_apart()
	velocity = move_vel * _speed_mult() + _knockback_vel
	if move_vel.length_squared() > 4.0 and state != State.CHASE and state != State.WINDUP and state != State.ATTACK:
		facing = move_vel.normalized()

	var want := velocity.length()
	var from_pos := global_position
	var collided := move_and_slide()
	# 置き物の真裏で止まったら、横へ回り込む。行った先でも止まったら、反対側へ
	if collided and state == State.CHASE and want > 20.0 and (global_position - from_pos).length() < want * delta * 0.3 and (_around_t <= 0.0 or _around_t < _around_len - 0.12):   # 角にはまると速さは残るので、本当に進んだ長さで見る
		if _around_t > 0.0:
			_around_side = -_around_side
		# 回り切れずに戻ってしまったら、次はもっと長く回る
		var now := Engine.get_physics_frames()
		_around_len = minf(_around_len + 0.6, 2.8) if now - _around_at < 240 else 1.0
		_around_at = now
		_around_t = _around_len
		_hop_wait = 2.2   # 回り込みの途中で、横へ跳んで戻らない
	# 溺れ傘：突進中に岩や障害物に当たると開いて1.5秒動けなくなる
	if collided and state == State.ATTACK and String(mv.get("style", "")) == "charge":
		TR.on_wall(self)
	if collided and state == State.ATTACK and enemy_id == "seabed_01":
		_release_slot()
		state = State.RECOVER
		_state_timer = 1.5
		_cooldown_timer = attack_interval

	if visual != null:
		visual.attack_point_local = attack_point - global_position
		var wp := 0.0
		if state == State.WINDUP:
			wp = 1.0 - clampf(_state_timer / maxf(_wind_len, 0.05), 0.0, 1.0)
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


static var _guard_sfx_ms: int = 0
static var _guard_told: int = 0
static var _guard_told_ms: int = -9999
const OUT_PX := 34.0


func _filter_movement(v: Vector2) -> Vector2:
	if enemy_id == "seabed_02":
		# 洗濯ばさみ蟹は横にだけ速く歩く（上下はほぼ動かない）
		return Vector2(v.x, v.y * 0.12)
	return v


func _foe_time() -> float:
	return float(combat_provider.foe_time()) if combat_provider != null and combat_provider.has_method("foe_time") else 1.0


## 追いかけ方。遠い時は一気に詰め、順番を待つ間はまわりを回り、時々横へ跳ぶ
func _action_move(to_p: Vector2, delta: float) -> Vector2:
	var base := _compute_chase_velocity(to_p)
	if is_big():
		return MOV.boss_move(self, base, to_p, delta)
	if move_speed <= 0.0:
		return base
	var d := to_p.length()
	# 戦う気のない主人公は、歩いて引き離せる。飛びかかりもしない
	if not _fight_on() and event_tag == "" and player_ref == _main_player:
		_pounce_t = 0.0
		_hop_t = 0.0
		var walk := float(_main_player.move_speed) * ACT.num("notice/walk_chase_k", 0.55) if _main_player.get("move_speed") != null else 140.0
		if d > ACT.num("enemy/chase_near_px", 150.0):
			return base.limit_length(walk)
	if hunting and d > ACT.num("moves/hunt_run_px", 330.0):
		return to_p.normalized() * maxf(base.length(), ACT.num("moves/hunt_speed", 330.0))
	if enemy_id == "seabed_02":   # 横にだけ歩く。集まってくる間だけは、まっすぐ走る
		return base
	var dir := to_p.normalized()
	if _hop_t > 0.0:
		_hop_t -= delta
		return _hop_dir * ACT.num("enemy/hop_speed", 330.0)
	_hop_wait -= delta
	if _hop_wait <= 0.0:
		_hop_wait = randf_range(ACT.at("enemy/hop_every_sec", 0, 1.6), ACT.at("enemy/hop_every_sec", 1, 3.4))
		var kinds: Array = ACT.fetch("enemy/hop_types", [])
		if kinds.has(move_archetype) and d < ACT.num("enemy/hop_px", 210.0) and _around_t <= 0.0:
			_hop_t = ACT.num("enemy/hop_sec", 0.2)
			_orbit = -_orbit
			_hop_dir = dir.orthogonal() * _orbit
			return _hop_dir * ACT.num("enemy/hop_speed", 330.0)
	# 攻撃できる時は、一気に飛び込んでくる。止まって合図を出してから攻撃する
	if _pounce_t > 0.0:
		_pounce_t -= delta
		if visual != null and _air_t <= 0.0:
			visual.lift = 26.0 * sin(PI * clampf(_pounce_t / ACT.num("enemy/pounce_sec", 0.42), 0.0, 1.0)) if _pounce_t > 0.0 else 0.0
		return dir * ACT.num("enemy/pounce_speed", 430.0)
	_pounce_wait -= delta
	if _pounce_wait <= 0.0 and _cooldown_timer <= 0.0 and _around_t <= 0.0 and float(mv.get("keep_px", 0.0)) <= 0.0 and attack_range < 200.0 and d > attack_range + 40.0 and d < ACT.num("enemy/pounce_px", 290.0):
		_pounce_wait = randf_range(ACT.at("enemy/pounce_every_sec", 0, 1.4), ACT.at("enemy/pounce_every_sec", 1, 3.0))
		_pounce_t = ACT.num("enemy/pounce_sec", 0.42)
	var ring := ACT.num("enemy/circle_px", 118.0)
	if float(mv.get("keep_px", 0.0)) <= 0.0 and not mv.has("surround") and d < ring + 30.0 and attack_range < 200.0:
		# 攻撃の順番や間隔を待つ間は、重ならずに、まわりを回る
		var out := clampf((ring - d) / 40.0, -1.0, 1.0)
		var sp := maxf(move_speed, ACT.num("enemy/chase_min", 105.0) * 0.8) * ACT.num("enemy/circle_k", 0.8)
		if _cooldown_timer > 0.25 or d < ring * 0.5:
			# 半分の敵は、主人公の背中の側へ回り込む
			if get_index() % 2 == 0 and player_ref.get("facing") != null:
				var fc: Vector2 = player_ref.facing
				if (-dir).dot(fc) > -0.5 and absf(fc.cross(-dir)) > 0.12:
					_orbit = signf((-dir).cross(-fc))
			return (dir.orthogonal() * _orbit - dir * out).normalized() * sp
	if base.length_squared() < 1.0:
		return base
	var far := d > ACT.num("enemy/chase_near_px", 150.0)
	var v := maxf(base.length() * ACT.num("enemy/chase_k" if far else "enemy/chase_near_k", 1.3), ACT.num("enemy/chase_min", 105.0))
	return base.normalized() * v


## 敵どうしが重ならないように、少しだけ離れる
func _keep_apart() -> Vector2:
	if (Engine.get_physics_frames() + get_index()) % 5 == 0 and spawner_ref != null and spawner_ref.has_method("get_active_enemies") and move_speed > 0.0 and not bool(mv.get("group_rage", false)):
		var r := ACT.num("enemy/apart_px", 40.0)
		_apart = Vector2.ZERO
		for o in spawner_ref.near_list():
			if o != self and is_instance_valid(o) and o.is_active():
				var d: Vector2 = global_position - o.global_position
				if absf(d.x) < r and absf(d.y) < r and d.length() < r:
					_apart += d.normalized() * (1.0 - d.length() / r) if d.length() > 0.5 else Vector2.from_angle(float(get_index()))
		_apart = _apart.limit_length(1.0) * ACT.num("enemy/apart_speed", 70.0)
	return _apart


func _compute_chase_velocity(to_player: Vector2) -> Vector2:
	if enemy_id == "seabed_02":
		# 横にだけ速く移動して挟みに行く
		var vx := signf(to_player.x) * move_speed if absf(to_player.x) > 18.0 else 0.0
		var vy := signf(to_player.y) * (move_speed * 0.25) if absf(to_player.y) > 26.0 else 0.0
		return Vector2(vx, vy)
	var ring: Variant = TR.surround(self, to_player) if mv.has("surround") else null
	if ring != null:
		return ring
	var keep := float(mv.get("keep_px", 0.0))
	if keep > 0.0 and to_player.length() < keep:
		return -to_player.normalized() * move_speed
	if keep > 0.0 and to_player.length() < attack_range * 0.9:
		return Vector2.ZERO
	if enraged:
		return to_player.normalized() * move_speed * 1.25
	return to_player.normalized() * move_speed


func _can_start_attack(to_player: Vector2) -> bool:
	var dist := to_player.length()
	if not mv.is_empty() and not TR.can_attack(self):
		return false
	if enemy_id == "seabed_02":
		# 正面か後ろに立つと当たらない（横位置が近いときだけ挟める）
		return absf(to_player.x) <= attack_range and absf(to_player.y) <= 34.0
	if String(mv.get("style", "")) == "drop":
		return dist <= 230.0
	if String(mv.get("style", "")) == "underline":
		return dist <= 190.0
	# 続けて斬られた敵は、少し遠くても構えて、寄りながら攻撃し返す
	return dist <= attack_range + _target_extra() + (ACT.num("moves/anger_px", 60.0) if MOV.angry(self) and String(mv.get("style", "melee")) in ["melee", "lunge", "charge", "radial"] else 0.0)


func _start_windup(dir: Vector2) -> void:
	trk["taken"] = 0
	_pounce_t = 0.0
	if visual != null and _air_t <= 0.0:
		visual.lift = 0.0
	state = State.WINDUP
	_wind_len = MOV.windup_len(self)
	_state_timer = _wind_len
	if player_ref == _main_player and player_ref != null:
		player_ref.last_foe = record_id()
		player_ref.last_foe_pos = global_position
	_attack_hit_applied = false
	_speech_text = ""
	_snap_sfx_step = 0
	if enemy_id == "seabed_02":
		attack_dir = Vector2(1.0 if dir.x >= 0.0 else -1.0, 0.0)
	else:
		attack_dir = dir.normalized()
	facing = attack_dir
	if not mv.is_empty():
		attack_point = player_ref.global_position if player_ref != null else global_position
		_hit_since_song = false
		if String(mv["style"]) == "sway":
			_side = -_side
			attack_dir = Vector2(_side, 0.0)
		if bool(mv.get("group_rage", false)):
			# 全員がそろって止まり、いっせいに体当たりする
			for g in group:
				if g != self and is_instance_valid(g) and g.is_active() and g.group == group and g.state == State.CHASE and g.global_position.distance_to(attack_point) < 260.0:
					g.state = State.WINDUP
					g._wind_len = _wind_len
					g._state_timer = _wind_len
					g._attack_hit_applied = false
					g.attack_point = attack_point
					g.attack_dir = (attack_point - g.global_position).normalized()
		TR.on_windup(self)
		if not bool(mv.get("silent", false)):
			AudioManager.play_sfx(String(mv.get("sound", "sig_" + enemy_id)), 0.03)

	match enemy_id:
		"parlor_02":
			AudioManager.play_sfx("phone_signal", 0.04)
		"seabed_01":
			AudioManager.play_sfx("umbrella_signal", 0.04)
		"seabed_02":
			AudioManager.play_sfx("crab_signal", 0.04)


func _start_attack() -> void:
	state = State.ATTACK
	if not mv.is_empty():
		_start_special_attack()
		return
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
	if not mv.is_empty():
		return _process_special_attack()
	match enemy_id:
		"parlor_01":
			# 熱い湯を前へかける
			if not _attack_hit_applied and player_ref != null:
				var diff := player_ref.global_position - global_position
				if diff.length() <= attack_range + 16.0 + _target_extra() and diff.normalized().dot(attack_dir) >= 0.35:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"parlor_02":
			# 跳びかかり
			vel = attack_dir * (move_speed * 2.8)
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= 44.0 + _target_extra():
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"seabed_01":
			# 回りながらまっすぐ突っ込む
			vel = attack_dir * (move_speed * 3.2)
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= 42.0 + _target_extra():
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		"seabed_02":
			# 横から挟む（正面・後ろには当たらない）
			if not _attack_hit_applied and player_ref != null:
				var diff := player_ref.global_position - global_position
				if absf(diff.y) <= 34.0 + _target_extra() and diff.x * attack_dir.x > 0.0 and absf(diff.x) <= attack_range + 12.0:
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
		_:
			if not _attack_hit_applied and player_ref != null:
				if global_position.distance_to(player_ref.global_position) <= attack_range + _target_extra():
					_attack_hit_applied = true
					player_ref.take_damage(attack_power)
	return vel


## 続けて攻撃する時の、短い構え
func begin_followup(dir: Vector2) -> void:
	_start_windup(dir)
	_wind_len = maxf(ACT.num("moves/combo_windup_min", 0.32), windup_duration * ACT.num("moves/combo_windup_k", 0.6))
	_state_timer = _wind_len


## 跳びのく。終わると、すぐ飛び込める
func slip(dir: Vector2, sec: float) -> void:
	_slip_t = sec
	_slip_v = dir * ACT.num("moves/slip_speed", 620.0)
	_flinch_t = 0.0
	_cooldown_timer = 0.0
	_pounce_wait = 0.12


func _finish_attack() -> void:
	if not bool(trk.get("second", false)) and MOV.combo(self):
		return
	_release_slot()
	_cooldown_timer = attack_interval
	# 主は、時々休まずに続けて攻撃する(合図は毎回出す)
	if String(trk.get("big_kind", "")) == "boss":
		if _chain < int(ACT.num("boss/chain_max", 2.0)) and randf() * 100.0 < ACT.num("boss/chain_pct", 50.0):
			_chain += 1
			_cooldown_timer = ACT.num("boss/chain_wait_sec", 0.25)
		else:
			_chain = 0
	if not mv.is_empty():
		_finish_special_attack()
		return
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
	if _has_attack_slot or bool(mv.get("ignore_slots", false)) or is_chief() or float(trk.get("called", 1.0)) <= 0.0 or MOV.angry(self):
		return true
	if spawner_ref != null and spawner_ref.has_method("try_claim_attack_slot"):
		_has_attack_slot = spawner_ref.try_claim_attack_slot(self)
		return _has_attack_slot
	return true


func _release_slot() -> void:
	if _has_attack_slot and spawner_ref != null and spawner_ref.has_method("release_attack_slot"):
		spawner_ref.release_attack_slot(self)
	_has_attack_slot = false


# =====================================================

# 段階4〜6の敵。型ごとに1つの処理で、敵ごとの違いは enemy_moves.json に書く。
# =====================================================

## 縮尺の切符で体が大きく(小さく)なった分、当たる範囲も同じだけ変える
func _target_extra() -> float:
	if player_ref == null:
		return 0.0
	var k: Variant = player_ref.get("body_scale")
	return 18.0 * (float(k) - 1.0) if k != null else 0.0


func _speed_mult() -> float:
	var k := (TR.speed(self) if not mv.is_empty() else 1.0) * _foe_time()
	if slow_timer > 0.0:
		k *= 0.45
	if combat_provider != null and combat_provider.has_method("get_enemy_speed_mult"):
		k *= float(combat_provider.get_enemy_speed_mult())
	if mv.has("lighten_every_hits"):
		k *= 1.0 + 0.2 * float(mini(3, hits_taken / int(mv["lighten_every_hits"])))
	return k


func _modify_damage(amount: int, knockback: Vector2) -> int:
	amount = TR.modify(self, amount, knockback)
	if amount <= 0:
		return 0
	if mv.has("front_guard") and not TR.guard_off(self) and knockback.length_squared() > 1.0 and (-knockback.normalized()).dot(facing) > 0.2:
		amount = maxi(1, int(round(float(amount) * float(mv["front_guard"]))))
	if state == State.WINDUP and mv.has("instant_kill_windup_after"):
		if 1.0 - _state_timer / maxf(_wind_len, 0.05) >= float(mv["instant_kill_windup_after"]):
			amount = maxi(amount, current_hp)
	if bool(mv.get("group_rage", false)):
		for g in group:
			if is_instance_valid(g) and g.is_active() and g.group == group:
				g.enraged = true
				if g.state == State.WANDER:
					g.state = State.CHASE
	if mv.has("lighten_every_hits") and hits_taken % int(mv["lighten_every_hits"]) == 0:
		var w: Array = mv.get("words", [])
		if w.size() > 0:
			_speech_text = String(w[(hits_taken / int(mv["lighten_every_hits"]) - 1) % w.size()])
	if mv.has("hit_text"):
		_speech_text = String(mv["hit_text"])
	return amount


func _start_special_attack() -> void:
	match String(mv["style"]):
		"drop":
			global_position = attack_point
			_state_timer = 0.14
		"charge":
			_state_timer = clampf(attack_range / maxf(move_speed * 5.0, 60.0), 0.35, 1.1)
			trk["from"] = global_position
			trk["bounced"] = 0
		"lunge":
			_state_timer = 0.26
		"underline":
			_state_timer = 0.24
		"shoot":
			_state_timer = 0.3
			if mv.has("shot"):
				TR.shoot(self)
			elif combat_provider != null and combat_provider.get("hazards") != null:
				for i in range(3):
					combat_provider.hazards.add_shot(global_position + Vector2(0, -20), attack_dir.rotated((float(i) - 1.0) * 0.24) * 230.0, attack_power, 13.0, 1.7, "note")
		"cast":
			_state_timer = 0.2
			_attack_hit_applied = true
			TR.cast(self)
		_:
			_state_timer = 0.2
			trk["second"] = bool(mv.get("double", false)) and not bool(trk.get("is_second", false))
			trk["is_second"] = false


func _process_special_attack() -> Vector2:
	var vel := Vector2.ZERO
	var tgt := player_ref
	if tgt == null or not is_instance_valid(tgt):
		return vel
	var diff := tgt.global_position - global_position
	var ext := _target_extra()
	var hit := false
	match String(mv["style"]):
		"drop":
			if String(mv.get("telegraph", "")) == "target_square":
				var q := tgt.global_position - attack_point
				hit = maxf(absf(q.x), absf(q.y)) <= attack_range + ext
			else:
				hit = tgt.global_position.distance_to(attack_point) <= attack_range + ext
		"radial":
			hit = diff.length() <= attack_range + ext
		"melee":
			hit = diff.length() <= attack_range + 14.0 + ext and diff.normalized().dot(attack_dir) >= 0.35
		"tongue":
			var fwd := diff.dot(attack_dir)
			hit = fwd >= -8.0 and fwd <= attack_range + ext and absf(diff.cross(attack_dir)) <= 26.0 + ext
		"lunge":
			vel = attack_dir * maxf(move_speed * 2.8, 330.0)
			hit = diff.length() <= 42.0 + ext
		"charge":
			var k := 1.0
			if bool(mv.get("slope", false)):
				k = 1.0 + 0.4 * attack_dir.y   # 下り坂では速く、上り坂では遅い
			vel = attack_dir * maxf(move_speed * 5.0, 60.0) * k
			hit = diff.length() <= 48.0 + ext
		"underline":
			var dd := tgt.global_position - attack_point
			vel = (attack_point - global_position) * 8.0
			hit = absf(dd.y) <= 24.0 + ext and absf(dd.x) <= 78.0 + ext
		"sway":
			vel = Vector2(_side * 260.0, 0.0)
			hit = diff.x * _side > 0.0 and absf(diff.x) <= attack_range + ext and absf(diff.y) <= 46.0 + ext
	if hit and tgt == _main_player and String(mv.get("style", "")) == "charge" and combat_provider != null and combat_provider.get("features") != null and combat_provider.features.life.flag("no_drop"):
		hit = false   # 高すぎる踏み台: 転がる攻撃が下を通る
	if hit and not _attack_hit_applied and not bool(tgt.get("is_dead")):
		_attack_hit_applied = true
		tgt.take_damage(attack_power)
		if mv.has("slow_player") and tgt.has_method("apply_slow"):
			tgt.apply_slow(float(mv["slow_player"]))
		TR.on_hit_player(self, tgt)
	return vel


func _finish_special_attack() -> void:
	if bool(trk.get("second", false)):
		# 2回続けて攻撃する。2回目も、同じ形の予告を短く出す
		trk["second"] = false
		trk["is_second"] = true
		state = State.WINDUP
		_wind_len = windup_duration * 0.55
		_state_timer = _wind_len
		_attack_hit_applied = false
		if player_ref != null and is_instance_valid(player_ref):
			attack_dir = (player_ref.global_position - global_position).normalized()
		return
	state = State.RECOVER
	_state_timer = float(mv.get("recover", 0.4))
	_speech_text = String(mv.get("recover_text", ""))
	TR.on_finish(self)
	if mv.has("miss_recover") and not _attack_hit_applied:
		_state_timer = float(mv["miss_recover"])
		_speech_text = String(mv.get("miss_text", ""))
	if mv.has("bow") and not _hit_since_song:
		_state_timer = float(mv["bow"])
		_speech_text = "(おじぎ)"
	if mv.has("leave_date") and combat_provider != null and combat_provider.get("hazards") != null:
		combat_provider.hazards.add_date(attack_point, attack_range, float(mv["leave_date"]))


func _on_death_special() -> void:
	TR.on_death(self)
	AudioManager.play_sfx("hit_critical", 0.1)
	if bool(mv.get("burst_on_windup_death", false)) and _dying_from_windup:
		for e in combat_provider.get_active_enemies() if combat_provider != null else []:
			if e != self and e.global_position.distance_to(global_position) <= 240.0 and e.has_method("push_away"):
				e.push_away(global_position, 620.0)
	if is_leader and mv.has("leader_scatter"):
		for g in group:
			if is_instance_valid(g) and g != self and g.is_active() and g.group == group:
				g.apply_stun(float(mv["leader_scatter"]))
	if mv.has("end_stop") and group.size() > 1 and (group[0] == self or group[group.size() - 1] == self):
		for g in group:
			if is_instance_valid(g) and g != self and g.is_active() and g.group == group:
				g.apply_stun(float(mv["end_stop"]))


func push_away(from: Vector2, power: float) -> void:
	_knockback_vel = (global_position - from).normalized() * power


func _process_flee(delta: float, player_valid: bool) -> void:
	# 金色の馬脚電話: 曲がる前に、受話器が内側へ傾く
	_turn_timer -= delta
	var sig := C.num("golden_phone/turn_signal_sec", 0.45)
	if _turn_timer <= 0.0:
		_turn_timer = C.num("golden_phone/turn_every_sec", 2.2)
		_flee_dir = _next_flee_dir
		var away := (global_position - player_ref.global_position).normalized() if player_valid else _flee_dir
		_next_flee_dir = away.rotated(randf_range(-1.0, 1.0))
		AudioManager.play_sfx("phone_signal", 0.02, -4.0)
	velocity = _flee_dir * move_speed * _speed_mult() + _knockback_vel
	facing = _flee_dir
	if move_and_slide():
		_next_flee_dir = _flee_dir.rotated(PI * 0.6)
		_turn_timer = minf(_turn_timer, 0.1)
	if visual != null:
		visual.lean = signf(_flee_dir.cross(_next_flee_dir)) * 0.4 if _turn_timer < sig else 0.0
		visual.update_visual(delta, true, facing, float(current_hp) / float(maxi(max_hp, 1)), is_on_night_ground, false, 0.0, false, attack_dir, _speech_text, false, 0.0)


## 主人公に、戦う気があるか(攻撃を始めてから、しばらくの間)
func _fight_on() -> bool:
	return spawner_ref != null and spawner_ref.has_method("fighting") and spawner_ref.fighting()


## 主人公に気づく距離。戦っている間は広く、ただ歩いている間は狭い
func _notice_px() -> float:
	var px := ACT.num("notice/fight_px", 380.0) if _fight_on() or enraged or event_tag != "" else (ACT.num("notice/after_px", 110.0) if spawner_ref != null and spawner_ref.has_method("leaving") and spawner_ref.leaving() else ACT.num("notice/walk_px", 190.0))
	return px * (1.4 if trk.has("big_kind") else 1.0) * _notice_mult() * (1.6 if enraged or event_tag != "" else 1.0)


## 攻撃された敵は、遠くからでも気づく
func wake() -> void:
	_calm_t = 0.0
	if (state == State.WANDER or state == State.RETURN) and String(mv.get("style", "")) != "flee":
		state = State.CHASE


## 仲間が手を出してよい敵か。主人公に戦う気がない時は、向かってくる敵だけ
func fair_game() -> bool:
	return _fight_on() or event_tag != "" or (not (state in [State.WANDER, State.RETURN]) and player_ref != null and is_instance_valid(player_ref) and global_position.distance_to(player_ref.global_position) < ACT.num("notice/give_up_px", 250.0))


## 体温のない襟巻きの間は、気づかれる距離が半分になる
func _notice_mult() -> float:
	return float(combat_provider.notice_mult()) if combat_provider != null and combat_provider.has_method("notice_mult") else 1.0
