extends RefCounted
## 敵の、手ごわい動き(段階に関係なく、全部の敵に使う)。体力と攻撃力は変えない。
## 数値は data/config/action.json の moves。覚えておく値は e.trk に置く。
## ・構えの間、ねらい直しながら寄ってくる。途中で向きが決まり、そこからは動かない(予告の形は、いつも当たる場所と同じ)
## ・構えの長さが毎回少し違い、続けて攻撃してくる  ・斬られると、跳びのいて、すぐ飛び込んでくる
## ・班長は、大きく跳んで落ちてくる。号令で、まわりの敵が時間をずらして攻撃する

const ACT := preload("res://scripts/systems/action.gd")
const NO_TURN := ["sway", "flee", "radial"]


static func ramp(e: Node2D) -> float:
	return clampf(float(e.enemy_level - 1) / maxf(1.0, ACT.num("moves/ramp_lv", 7.0)), 0.0, 1.0)


static func lvl(e: Node2D, path: String, d0: float, d1: float) -> float:
	return lerpf(ACT.at(path, 0, d0), ACT.at(path, 1, d1), ramp(e))


## 構えの長さ。毎回少し変えて、同じ間合いでかわし続けられないようにする
static func windup_len(e: Node2D) -> float:
	if e.is_big():
		return e.windup_duration
	return maxf(ACT.num("moves/windup_floor_sec", 0.36), e.windup_duration * randf_range(ACT.at("moves/vary", 0, 1.0), ACT.at("moves/vary", 1, 1.0)))


## 構えの間。戻り値は、寄っていく速さ
static func aim(e: Node2D, prog: float) -> Vector2:
	if e.is_big() or e.player_ref == null or not is_instance_valid(e.player_ref) or prog >= ACT.num("moves/lock_at", 0.6) or e.trk.has("fixed_aim"):
		return Vector2.ZERO
	var style := String(e.mv.get("style", ""))
	if style in ["sway", "flee"] or e.enemy_id == "seabed_02":
		return Vector2.ZERO
	var to: Vector2 = e.player_ref.global_position - e.global_position
	if style in ["drop", "underline", "cast"]:
		e.attack_point = e.attack_point.move_toward(e.player_ref.global_position, ACT.num("moves/point_speed", 260.0) * e.get_physics_process_delta_time() * e._foe_time())
	if style != "radial" and style != "drop":
		e.attack_dir = Vector2.from_angle(rotate_toward(e.attack_dir.angle(), to.angle(), ACT.num("moves/turn_speed", 4.0) * e.get_physics_process_delta_time() * e._foe_time()))
		e.facing = e.attack_dir
	if e.move_speed <= 0.0 or style in ["drop", "underline", "cast", "shoot", "charge"] or to.length() < maxf(58.0, e.attack_range * 0.75):
		return Vector2.ZERO
	return to.normalized() * ACT.num("moves/creep_speed", 120.0)


## 攻撃が終わった時。続けて攻撃するなら true(合図は、毎回出す)
static func combo(e: Node2D) -> bool:
	if e.is_big() or e.move_speed <= 0.0 or String(e.mv.get("style", "")) in ["flee", "cast", "shoot", "drop", "underline"] or e.player_ref == null or not is_instance_valid(e.player_ref):
		return false
	var n := int(e.trk.get("combo", 0))
	var most := int(round(lvl(e, "moves/combo_max", 1, 2))) + (1 if e.is_chief() else 0)
	var to: Vector2 = e.player_ref.global_position - e.global_position
	if n >= most or to.length() > e.attack_range + ACT.num("moves/combo_px", 130.0) or bool(e.player_ref.get("is_dead")) or bool(e.player_ref.get("in_safe_zone")) or randf() * 100.0 >= lvl(e, "moves/combo_pct", 30, 65):
		e.trk.erase("combo")
		return false
	e.trk["combo"] = n + 1
	e.begin_followup(to.normalized())
	return true


## 斬られた時。時々、横や後ろへ跳びのき、すぐに飛び込み直す
static func on_hurt(e: Node2D, from: Vector2) -> void:
	e.trk["taken"] = int(e.trk.get("taken", 0)) + 1
	if angry(e):
		e._cooldown_timer = 0.0
	if e.is_big() or e.is_chief() or e.move_speed <= 0.0 or e.state != e.State.CHASE or e._stun_timer > 0.0 or e._air_t > 0.0 or float(e.trk.get("slip_at", 0.0)) > Time.get_ticks_msec():
		return
	if String(e.mv.get("style", "")) == "flee" or bool(e.last_hit.get("heavy", false)) or randf() * 100.0 >= lvl(e, "moves/slip_pct", 14, 32):
		return
	e.trk["slip_at"] = Time.get_ticks_msec() + int(ACT.num("moves/slip_every_sec", 2.5) * 1000.0)
	var back: Vector2 = (e.global_position - from).normalized()
	e.slip(back.rotated(e._orbit * randf_range(0.5, 1.1)), ACT.num("moves/slip_sec", 0.18))


## 攻撃できないまま続けて斬られた敵は、順番も間隔も待たずに攻撃し返す
static func angry(e: Node2D) -> bool:
	return not e.is_big() and int(e.trk.get("taken", 0)) >= int(round(lvl(e, "moves/anger_hits", 3, 2)))


# ---------------- 班長

## 班長の攻撃の番。true なら、いつもの攻撃の代わりをした
static func chief_turn(e: Node2D) -> bool:
	if not e.is_chief() or e.player_ref == null or e.combat_provider == null or e.combat_provider.get("hazards") == null:
		return false
	var n := int(e.trk.get("turn", 0))
	e.trk["turn"] = n + 1
	match n % 3:
		0:
			call_all(e)
			return false   # 号令をかけながら、自分も攻撃する
		1:
			leap(e)
			return true
	return false


static func call_all(e: Node2D) -> void:
	var list: Array = e.spawner_ref.get_active_enemies() if e.spawner_ref != null else []
	list = list.filter(func(o: Node2D) -> bool: return o != e and not o.is_chief() and not o.is_big() and o.state == o.State.CHASE and o.global_position.distance_to(e.player_ref.global_position) < ACT.num("moves/call_px", 420.0))
	list.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(e.player_ref.global_position) < b.global_position.distance_squared_to(e.player_ref.global_position))
	if list.size() < 2:
		return
	e._speech_text = "そろえて!"
	e.trk["say"] = 1.0
	for i in mini(list.size(), int(ACT.num("moves/call_max", 5.0))):
		list[i].trk["called"] = ACT.num("moves/call_gap_sec", 0.24) * float(i)
		list[i]._cooldown_timer = 0.0


static func leap(e: Node2D) -> void:
	var h: Node2D = e.combat_provider.hazards
	var sec := ACT.num("moves/leap_sec", 0.8)
	var r := ACT.num("moves/leap_radius", 92.0)
	var to: Vector2 = e.player_ref.global_position
	var at := h.to_local(to)
	var dmg: int = e.attack_power
	h.add_drop(at, r, sec, dmg, 0, "", func(p: Vector2) -> void: h.add_wave(p, ACT.num("moves/leap_wave_px", 210.0), ACT.num("moves/leap_wave_speed", 330.0), maxi(1, int(dmg * 0.6))))
	e.trk["leap"] = {"t": 0.0, "sec": sec, "from": h.to_local(e.global_position), "to": at, "drop": h.drops[-1]}
	AudioManager.play_sfx("sig_sleep_01", 0.05)


## 跳んでいる間。true なら、いつもの動きをしない
static func tick(e: Node2D, delta: float) -> bool:
	if e.trk.has("called"):
		e.trk["called"] = float(e.trk["called"]) - delta
		if float(e.trk["called"]) < -1.6:
			e.trk.erase("called")
	if not e.trk.has("leap"):
		return false
	var l: Dictionary = e.trk["leap"]
	l["t"] = float(l["t"]) + delta
	var k := clampf(float(l["t"]) / float(l["sec"]), 0.0, 1.0)
	e.global_position = e.combat_provider.hazards.to_global(Vector2(l["from"]).lerp(l["to"], smoothstep(0.15, 0.9, k)))
	if e.visual != null:
		e.visual.lift = 170.0 * sin(PI * pow(k, 0.8))
		e.visual.update_visual(delta, false, e.facing, float(e.current_hp) / float(maxi(e.max_hp, 1)), e.is_on_night_ground, false, 0.0, false, e.attack_dir, e._speech_text, false, 0.0)
	if k >= 1.0:
		e.trk.erase("leap")
		e.state = e.State.RECOVER
		e._state_timer = ACT.num("moves/leap_rest_sec", 0.7)
		e._cooldown_timer = e.attack_interval
		if e.visual != null:
			e.visual.lift = 0.0
			e.visual.land()
	return true


## 跳んでいる途中で倒れたり止められたりしたら、落ちる予告も消す
static func cancel(e: Node2D) -> void:
	if not e.trk.has("leap"):
		return
	var h: Variant = e.combat_provider.get("hazards") if e.combat_provider != null else null
	if h != null:
		for i in range(h.drops.size() - 1, -1, -1):
			if is_same(h.drops[i], e.trk["leap"]["drop"]):
				h.drops.remove_at(i)
	e.trk.erase("leap")
	if e.visual != null:
		e.visual.lift = 0.0


## 主: 遠い時は、一気に間合いを詰める
static func boss_move(e: Node2D, base: Vector2, to: Vector2, delta: float) -> Vector2:
	if String(e.trk.get("big_kind", "")) != "boss" or e.move_speed <= 0.0 or base.length_squared() < 1.0 or float(e.mv.get("keep_px", 0.0)) > 0.0:
		return base
	var t := float(e.trk.get("rush", ACT.num("moves/boss_rush_every_sec", 2.2))) - delta
	if t <= 0.0 and to.length() < e.attack_range + 90.0:
		t = 0.3
	if t <= -ACT.num("moves/boss_rush_sec", 0.45):
		t = ACT.num("moves/boss_rush_every_sec", 2.2)
	e.trk["rush"] = t
	return to.normalized() * ACT.num("moves/boss_rush_speed", 430.0) if t <= 0.0 else base
