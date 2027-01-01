extends CharacterBody2D
## 一緒に戦う仲間(ねむ、カド、ヨル)。自分で敵を選び、技を使う。倒れても少しすると起きる。失うものはない。

const C := preload("res://scripts/systems/content.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")

var who: String = "nemu"
var hub: Node2D
var main: Node
var hp: int = 100
var max_hp: int = 100
var is_dead: bool = false
var in_safe_zone: bool = false
var body_scale: float = 1.0
var heals_done: int = 0
var taunts_done: int = 0
var hits_done: int = 0
var damage_done: int = 0
var pins_done: int = 0
var _trail: Array[Vector2] = []        # ヨルの体は、影の三歩あとを来る
var _pin_at: Vector2 = Vector2.ZERO
var _pin_t: float = 0.0

var _down: float = 0.0
var _attack_t: float = 0.0
var _skill_t: float = 2.0
var _stuck_t: float = 0.0
var _last_pos: Vector2 = Vector2.ZERO
var _face: float = 1.0
var _flash: float = 0.0
var _swing: float = 0.0
var _puffs: Array[Dictionary] = []
var _t: float = 0.0
var _target: Node2D = null
var _dash_t: float = 0.0
var _dash_v: Vector2 = Vector2.ZERO
var _follow_t: float = 0.0              # 次の追い打ちまで
var _after: Callable = Callable()
var follows_done: int = 0
const ACT := preload("res://scripts/systems/action.gd")


func setup(p_hub: Node2D, id: String) -> void:
	hub = p_hub
	main = hub.main
	who = id
	collision_layer = 0
	collision_mask = 4
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 14.0
	cs.shape = sh
	add_child(cs)
	recall()
	refresh_stats()
	hp = max_hp
	main.player.finished.connect(_follow_up)


func cfg(key: String, def: float = 0.0) -> float:
	return C.num("companion/%s/%s" % [who, key], float(C.dict("config/stage11.json").get("ties", {}).get("companion", {}).get(key, def)) if not who in ["nemu", "kado", "yoru"] else def)


func refresh_stats() -> void:
	var m := int(float(main.player.max_hp) * cfg("hp_ratio", 1.2))
	if m != max_hp:
		hp = int(float(hp) / float(maxi(max_hp, 1)) * float(m))
		max_hp = m


func attack_power() -> float:
	return main.player.attack_power * float(GameData.balance.get("party", {}).get("attack_pct_of_player", 40)) / 100.0


func recall() -> void:
	global_position = main.player.global_position + (Vector2(0, 70) if who == "yoru" else Vector2(-60 if who == "kado" else 60, 40))
	_trail.clear()
	_stuck_t = 0.0


func take_damage(amount: int) -> void:
	if is_dead or hub.days.guarding():
		return
	hp -= maxi(1, int(round(amount * hub.days.hurt_mult())))
	_flash = 0.18
	if hp <= 0:
		is_dead = true
		_down = C.num("companion/down_sec", 10)
		main.hud.whisper("%sが休んでいます。%d秒で起きます" % [display_name(), int(_down)], Color("#d8ccb4"), 2.4)


func display_name() -> String:
	return String(C.by_id("residents.json", who).get("name", who))


func _physics_process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta)
	_swing = maxf(0.0, _swing - delta)
	_pin_t = maxf(0.0, _pin_t - delta)
	if who == "yoru":
		var gp: Vector2 = hub.to_local(global_position)
		if _trail.is_empty() or _trail[-1].distance_to(gp) > 6.0:
			_trail.append(gp)
		while _trail.size() > 12:
			_trail.pop_front()
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["t"] = float(_puffs[i]["t"]) + delta * 3.4
		if float(_puffs[i]["t"]) >= 1.0:
			_puffs.remove_at(i)
	queue_redraw()
	var pl: CharacterBody2D = main.player
	in_safe_zone = pl.in_safe_zone
	refresh_stats()
	if is_dead:
		_down -= delta
		if _down <= 0.0:
			is_dead = false
			hp = max_hp
		return
	if pl.is_dead:
		return
	_attack_t -= delta
	_skill_t -= delta
	_follow_t -= delta
	if _dash_t > 0.0:
		_dash_t -= delta
		velocity = _dash_v
		move_and_slide()
		if _dash_t <= 0.0 and _after.is_valid():
			var c := _after
			_after = Callable()
			c.call()
		return
	_use_skill(pl)
	_target = _choose_target(pl)
	var speed: float = pl.move_speed * pl.ext_speed_mult() * C.num("companion/speed_mult", 1.12) * (ACT.num("friend/speed_k", 1.0) if _target != null else 1.0)
	var want := Vector2.ZERO
	var keep := cfg("keep_px", 100)
	if _target != null:
		var to := _target.global_position - global_position
		var reach := cfg("reach_px", 90)
		if to.length() > reach * 0.85:
			want = to.normalized()
		elif who != "kado" and to.length() < (150.0 if who == "yoru" else 90.0):
			want = -to.normalized() * 0.7
		if to.length() <= reach and _attack_t <= 0.0:
			_attack(_target)
		elif who == "kado" and _attack_t <= 0.0 and to.length() <= reach + ACT.num("friend/dash_px", 150.0):
			_leap(_target, _attack.bind(_target))   # 一気に踏み込む
		if absf(to.x) > 6.0:
			_face = signf(to.x)
	else:
		var home := pl.global_position + Vector2(-keep if who == "kado" else keep, 30)
		if global_position.distance_to(home) > 26.0:
			want = (home - global_position).normalized() * clampf(global_position.distance_to(home) / 90.0, 0.3, 1.0)
	velocity = want * speed
	move_and_slide()
	if _target == null and absf(velocity.x) > 8.0:
		_face = signf(velocity.x)
	# 離れすぎた時と、引っかかった時は、主人公の近くへ戻る
	var d := global_position.distance_to(pl.global_position)
	if want.length() > 0.3 and global_position.distance_to(_last_pos) < speed * delta * 0.2 and d > keep * 1.6:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_pos = global_position
	if d > C.num("companion/recall_px", 620) or _stuck_t > C.num("companion/stuck_sec", 1.6):
		recall()


func _choose_target(pl: Node2D) -> Node2D:
	if pl.in_safe_zone:
		return null
	var best: Node2D = null
	var bs := 1e9
	var aim: Variant = pl.get("target")
	for e in main.get_active_enemies():
		var dp: float = e.global_position.distance_to(pl.global_position)
		if dp > 420.0 or (e.has_method("fair_game") and not e.fair_game()):
			continue
		# 主人公に近い敵と、自分に近い敵を優先する
		var s: float = e.global_position.distance_to(global_position) + dp * 0.5
		if e == _target:
			s -= 60.0
		if is_same(e, aim):
			s -= 90.0   # 主人公と同じ敵を狙う
		if s < bs:
			bs = s
			best = e
	return best


func _leap(e: Node2D, then: Callable) -> void:
	var to := e.global_position - global_position
	_dash_t = ACT.num("friend/dash_sec", 0.12)
	_dash_v = to.normalized() * maxf(0.0, to.length() - 54.0) / _dash_t
	_after = then
	if absf(to.x) > 6.0:
		_face = signf(to.x)


## 主人公が3回目の攻撃を当てたら、仲間が同じ敵へ追い打ちする
func _follow_up(e: Node2D) -> void:
	if is_dead or in_safe_zone or _follow_t > 0.0 or not is_instance_valid(e) or (e.has_method("is_active") and not e.is_active()):
		return
	if e.global_position.distance_to(global_position) > ACT.num("friend/follow_px", 460.0):
		return
	_follow_t = ACT.num("friend/follow_every_sec", 1.2)
	follows_done += 1
	if who == "kado":
		_leap(e, _attack.bind(e, ACT.num("friend/follow_mult", 1.6)))
	else:
		_attack(e, ACT.num("friend/follow_mult", 1.6))


func _attack(v: Variant, k: float = 1.0) -> void:
	if not is_instance_valid(v):   # 踏み込む間に、相手が消えていることがある
		return
	var e: Node2D = v
	if (e.has_method("is_active") and not e.is_active()):
		return
	_attack_t = cfg("attack_every_sec", 1.0) * ACT.num("friend/every_k", 1.0)
	_swing = 0.2
	var dmg := maxi(1, int(round(attack_power() * k)))
	var weak: bool = e.has_method("check_weakness") and e.check_weakness(global_position, 1.0, false, false, false)
	if weak:
		dmg = int(round(float(dmg) * GameData.get_weakness_multiplier()))
	if who != "kado":
		_puffs.append({"a": to_local(global_position) + Vector2(0, -60), "b": e.global_position, "t": 0.0})
	e.take_damage(dmg, (e.global_position - global_position).normalized() * 70.0 * k, weak, false)
	hits_done += 1
	damage_done += dmg


func _use_skill(pl: Node2D) -> void:
	if _skill_t > 0.0:
		return
	var bal: Dictionary = GameData.balance.get("party", {})
	if who == "nemu":
		if float(pl.current_hp) < float(pl.max_hp) * float(bal.get("nemu_heal_at_hp_pct", 60)) / 100.0:
			pl.apply_external_heal(int(float(pl.max_hp) * float(bal.get("nemu_heal_pct", 15)) / 100.0))
			_skill_t = C.num("companion/bond4_nemu_cooldown", 6) if hub.ws.bond_level("nemu") >= 4 else float(bal.get("nemu_cooldown", 8))
			heals_done += 1
			AudioManager.play_sfx("skill_milk", 0.05, -6.0)
	elif who == "yoru":
		_pin(pl)
	elif who == "kado":
		var list: Array = []
		for e in main.spawner.get_active_enemies():
			if e.global_position.distance_to(global_position) <= cfg("taunt_px", 340) and e.has_method("taunt"):
				list.append(e)
		if list.is_empty() or pl.in_safe_zone:
			return
		list.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(pl.global_position) < b.global_position.distance_squared_to(pl.global_position))
		var sec := cfg("taunt_sec", 4) + (1.0 if hub.ws.bond_level("kado") >= 4 else 0.0)
		for e in list.slice(0, int(cfg("taunt_max", 3))):
			e.taunt(self, sec)
		_skill_t = cfg("taunt_every_sec", 10)
		taunts_done += 1
		AudioManager.play_sfx("bathtub_drain", 0.05, -8.0)
		hub.fx_ring(global_position, cfg("taunt_px", 340), Color("#9cc3d8"))


## いちばん遠くにいる敵の影を、少しの間だけ縫い止める
func _pin(pl: Node2D) -> void:
	if pl.in_safe_zone:
		return
	var far: Node2D = null
	for e in main.spawner.get_active_enemies():
		var d: float = e.global_position.distance_to(pl.global_position)
		if d <= cfg("pin_px", 360) and not e.is_stunned() and (far == null or d > far.global_position.distance_to(pl.global_position)):
			far = e
	if far == null:
		return
	far.apply_stun(cfg("pin_sec", 1.2))
	_pin_at = hub.to_local(far.global_position)
	_pin_t = cfg("pin_sec", 1.2)
	_skill_t = cfg("bond4_pin_every_sec", 6) if hub.ws.bond_level("yoru") >= 4 else cfg("pin_every_sec", 9)
	pins_done += 1
	AudioManager.play_sfx("stitch", 0.05, -8.0)


func _draw() -> void:
	var m := Color(1, 0.6, 0.6) if _flash > 0.0 else Color.WHITE
	if is_dead:
		draw_set_transform(Vector2(0, -8), 0.0, Vector2(1, 0.55))
		m = Color(0.75, 0.75, 0.82, 0.85)
	if who == "yoru" and not is_dead:
		# 影が先に着き、体はあとから来る
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1, 0.42))
		draw_circle(Vector2(0, 0), 27.0, Color(0.09, 0.08, 0.13, 0.75))
		draw_rect(Rect2(-13, -92, 26, 92), Color(0.09, 0.08, 0.13, 0.62))
		draw_circle(Vector2(0, -104), 21.0, Color(0.09, 0.08, 0.13, 0.62))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var at: Vector2 = to_local(hub.to_global(_trail[0])) if _trail.size() > 0 else Vector2.ZERO
		PEOPLE.draw_person(self, who, at, _face, _t, hub.ws.bond_level(who), 0.40, m)
		if _pin_t > 0.0:
			var q: Vector2 = to_local(hub.to_global(_pin_at)) + Vector2(0, 6)
			for i in range(5):
				draw_line(q + Vector2(-34 + i * 17, -7), q + Vector2(-26 + i * 17, 7), Color("#1d1a26"), 5.0)
			draw_line(q + Vector2(-40, 0), q + Vector2(44, 0), Color("#fbf7ea"), 2.5)
	else:
		PEOPLE.draw_person(self, who, Vector2.ZERO, _face, _t, hub.ws.bond_level(who), 0.40, m)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(-24, 10, 48, 6), Color("#241f30"))
	draw_rect(Rect2(-23, 11, 46.0 * clampf(float(hp) / float(max_hp), 0.0, 1.0), 4), Color("#8fd6a8"))
	if _swing > 0.0 and who == "kado":
		draw_arc(Vector2(_face * 20.0, -34), 50.0, -0.9 if _face > 0 else PI - 0.9, 0.9 if _face > 0 else PI + 0.9, 12, Color("#9cc3d8"), 7.0)
	for p in _puffs:
		var q: Vector2 = Vector2(p["a"]).lerp(to_local(p["b"]) + Vector2(0, -24), float(p["t"]))
		if who == "yoru":
			var v2 := (to_local(p["b"]) + Vector2(0, -24) - Vector2(p["a"])).normalized()
			draw_line(q - v2 * 20.0, q + v2 * 20.0, Color("#1d1a26"), 6.0)
			draw_line(q - v2 * 18.0, q + v2 * 18.0, Color("#8f86b8"), 2.5)
			continue
		draw_circle(q, 8.0, Color("#fbf7ea"))
		draw_arc(q, 8.0, 0.0, TAU, 12, Color("#1d1a26"), 2.0)
