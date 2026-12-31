extends Node2D
## 主人公と同じ大きさの、戦う相手1人。柱の背比べの相手と、献立会議の3人組で使う。
## 当たる範囲は、必ず先に線や円で見せる。くり返し止められ続けないよう、一度止まると、しばらく止まらない。

signal down(who: Node2D)

const C := preload("res://scripts/systems/content.gd")
const JOB := preload("res://scripts/systems/job.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")

var hub: Node2D
var main: Node
var enemy_id: String = "rival"
var field_id: String = ""
var enemy_level: int = 20
var who: String = ""              # 住人の id。空なら、名前だけの人
var label: String = ""
var look: Dictionary = {}
var base: String = "swordsman"
var adv: String = ""
var hp: int = 100
var max_hp: int = 100
var attack: int = 10
var every: float = 1.2
var windup: float = 0.7
var area: Rect2 = Rect2()
var focus: Vector2 = Vector2.INF     # 主人公より先に向かう所(卓)
var alive: bool = true
var acts: int = 0
var hits_taken: int = 0
var sash: Color = Color.TRANSPARENT
var flash: float = 0.0
var _t: float = 0.0
var _next: float = 1.4
var _wind: float = 0.0
var _rest: float = 0.0
var _stop: float = 0.0
var _firm: float = 0.0
var _face: float = 1.0
var _kb: Vector2 = Vector2.ZERO
var _side: float = 1.0
var _n: int = 0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	hp = max_hp
	_side = 1.0 if randf() < 0.5 else -1.0


func is_active() -> bool:
	return alive


func winding_up() -> bool:
	return _wind > 0.0


func is_stunned() -> bool:
	return _stop > 0.0


func apply_stun(sec: float) -> void:
	if _firm <= 0.0 and sec > 0.0:
		_stop = minf(sec, 1.5) * 0.6
		_firm = 4.0


## 攻撃の後の休みに当てると、弱点になる
func check_weakness(_from: Vector2, _mult: float, heavy: bool, _wide: bool, _dash: bool) -> bool:
	return _rest > 0.0 and heavy


func take_damage(amount: int, kb: Vector2 = Vector2.ZERO, weak: bool = false, crit: bool = false) -> void:
	if not alive:
		return
	hits_taken += 1
	hp = maxi(0, hp - amount)
	flash = 0.1
	_kb = kb * 0.35
	main.spawn_damage_number(global_position + Vector2(randf_range(-20, 20), -96), amount, "weakness" if weak else ("crit" if crit else "normal"))
	AudioManager.play_sfx("hit_critical" if weak or crit else "hit", 0.08)
	if hp <= 0:
		alive = false
		down.emit(self)


func step(delta: float) -> void:
	_t += delta
	flash = maxf(0.0, flash - delta)
	_firm = maxf(0.0, _firm - delta)
	queue_redraw()
	if not alive:
		return
	position += _kb * delta
	_kb = _kb.move_toward(Vector2.ZERO, 1400.0 * delta)
	if _stop > 0.0:
		_stop -= delta
	elif _wind > 0.0:
		_wind -= delta
		if _wind <= 0.0:
			_rest = 0.35
	elif _rest > 0.0:
		_rest -= delta
	else:
		_move(delta)
	if area.has_area():
		position = position.clamp(area.position, area.end)


func _move(delta: float) -> void:
	var me: Vector2 = main.get_player_world_pos()
	var to := me - position
	_face = signf(to.x) if absf(to.x) > 6.0 else _face
	var goal := me
	if focus != Vector2.INF and to.length() > 230.0:
		goal = focus
	var d := goal - position
	var near := 86.0 if base == "swordsman" else 250.0
	if goal == focus and goal != me:
		near = 84.0
	var v := Vector2.ZERO
	if d.length() > near + 20.0:
		v = d.normalized()
	elif base != "swordsman" and d.length() < near - 60.0:
		v = -d.normalized() * 0.8
	v += d.orthogonal().normalized() * _side * 0.45
	if randf() < delta * 0.5:
		_side = -_side
	position += v.limit_length(1.0) * float(C.dict("config/stage10.json").get("arena", {}).get("speed", 150)) * delta
	_next -= delta
	if _next <= 0.0 and to.length() < 520.0 and not main.player.is_dead and (base != "swordsman" or to.length() < 150.0):
		_act(me, to)


func _act(me: Vector2, to: Vector2) -> void:
	_n += 1
	acts += 1
	_next = maxf(0.15, every - windup)
	_wind = windup
	var hz: Node2D = hub.hazards
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT
	var cf: Dictionary = C.dict("config/stage10.json").get("arena", {})
	var sp: bool = _n % int(cf.get("special_every", 4)) == 0
	var big := maxi(1, int(round(float(attack) * float(cf.get("special_k", 1.4)))))
	if not sp:
		match base:
			"swordsman":
				hz.add_drop(position + dir * 66.0, 84.0, windup, attack, 0, "")
			"mage":
				hz.add_drop(me, 82.0, windup, attack, 0, "")
			_:
				hz.add_line(position, position + dir * 620.0, 44.0, windup, attack)
		return
	match adv if adv != "" else base:
		"swordsman", "adv_01":
			for i in [-1.0, 0.0, 1.0]:
				hz.add_line(position + dir.orthogonal() * 78.0 * i, position + dir.orthogonal() * 78.0 * i + dir * 380.0, 46.0, windup, big)
		"adv_02":
			_wind = windup * 1.2
			hz.add_drop(position, 190.0, windup * 1.2, big, 0, "")
			hub.events.later(windup * 1.2, func() -> void: hz.add_wave(position, 360.0, 260.0, attack))
		"mage", "adv_03":
			for i in range(4):
				hz.add_drop(me + (Vector2.from_angle(TAU * float(i) / 3.0 + _t) * 150.0 if i > 0 else Vector2.ZERO), 80.0, windup + 0.15 * float(i), big, 0, "")
		"adv_04":
			_wind = windup * 1.4
			hz.add_drop(me, 165.0, windup * 1.4, big, 0, "")
		"adv_06":
			_wind = windup * 1.5
			hz.add_line(position, position + dir * 760.0, 100.0, windup * 1.5, big)
		_:
			for i in range(5):
				hz.add_line(position, position + dir.rotated((float(i) - 2.0) * 0.26) * 620.0, 34.0, windup, big)


func _draw() -> void:
	if not alive:
		return
	var m := Color(1, 0.68, 0.68) if flash > 0.0 else (Color(0.8, 0.82, 1.0) if _stop > 0.0 else Color.WHITE)
	if who != "":
		PEOPLE.draw_person(self, who, Vector2.ZERO, _face, _t, 1, 0.42, m)
	else:
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1, 0.4))
		draw_circle(Vector2.ZERO, 22.0, Color(0.1, 0.09, 0.14, 0.28))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		LOOK.draw(self, Vector2(0, sin(_t * 5.0) * 1.5), look, "attack" if _wind > 0.0 else "idle", _face < 0.0, 0.4, m)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if sash.a > 0.0:
		draw_line(Vector2(-19, -34), Vector2(19, -56), Color("#1d1a26"), 13.0)
		draw_line(Vector2(-18, -35), Vector2(18, -55), sash, 8.0)
	if _wind > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(-8, -122), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#ffd34d"))
	elif _rest > 0.0:
		draw_arc(Vector2(0, -40), 40.0, 0.0, TAU, 24, Color("#8fd6a8", 0.8), 3.0)
	var w := 92.0
	draw_rect(Rect2(-w * 0.5, 12, w, 10), Color("#241f30"))
	draw_rect(Rect2(-w * 0.5 + 1.5, 13.5, (w - 3.0) * float(hp) / float(maxi(1, max_hp)), 7), Color("#c9545c"))
	PEOPLE.draw_label(self, Vector2(0, 32), label, 14, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.75))
