extends Node2D
## 浴室の法廷と、卵の裁判長。郵便の湿地と縫われた海の間の道にある。何度でも挑め、負けても何も失わない。

signal finished(won: bool)

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const POS := Vector2(43200, 122040)
const VERDICTS := [
	["あなたは火曜日です。有罪。", "火曜日の方は、札の所へ"],
	["あなたの靴は、左から履かれています。有罪。", "左から履いた方は、札の所へ"],
	["あなたは卵を、二度見ました。有罪。", "二度見た方は、札の所へ"],
]


## 裁判長の体。主人公と仲間の攻撃が、敵と同じように当たる。
class Judge extends Node2D:
	var court: Node2D
	var enemy_id: String = "special_02"
	var field_id: String = ""
	var enemy_level: int = 20
	var flash: float = 0.0

	func take_damage(amount: int, _kb: Vector2 = Vector2.ZERO, weak: bool = false, crit: bool = false) -> void:
		court.hurt(amount, weak, crit)

	func check_weakness(_from: Vector2, _mult: float, heavy: bool, _wide: bool, _dash: bool) -> bool:
		return heavy

	func apply_stun(_sec: float) -> void:
		pass


var hub: Node2D
var main: Node
var judge: Judge = null
var running: bool = false
var hp: int = 0
var max_hp: int = 30000
var attack: int = 40
var phase: int = 0
var elapsed: float = 0.0
var sign_pos: Vector2 = Vector2.ZERO
var sign_left: float = 0.0
var applause_left: float = 0.0
var _gavel_t: float = 2.0
var _swing: float = 0.0
var _verdict_t: float = 3.0
var _guard_t: float = 5.0
var _furn_t: float = 1.5
var _verdict_i: int = 0
var _t: float = 0.0
var _font: Font


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	_font = ThemeDB.fallback_font


func rect() -> Rect2:
	var a: Array = C.cfg("judge/arena_half_px", [620, 400])
	var h := Vector2(float(a[0]), float(a[1]))
	return Rect2(POS - h, h * 2.0)


static func gate_pos() -> Vector2:
	return POS + Vector2(0, 560)


func nearest(wp: Vector2) -> Dictionary:
	if running:
		return {"key": "court_out", "kind": "court_out", "pos": wp, "label": "退廷する"} if wp.distance_to(POS + Vector2(0, 380)) < 110.0 else {}
	if wp.distance_to(gate_pos()) < 130.0:
		return {"key": "court_in", "kind": "court_in", "pos": gate_pos(), "label": "入廷する"}
	return {}


func start() -> void:
	var b: Dictionary = GameData.balance.get("boss_judge", {})
	# レベル20を超えた人には、同じ手ごわさになるまで強くなる
	var lv := int(main.player_state.level)
	max_hp = int(round(float(b.get("hp", 30000)) * main.get_enemy_hp_mult() * DEPTH.grown_hp(lv)))
	attack = int(round(float(b.get("attack", 40)) * DEPTH.grown_attack(lv)))
	hp = max_hp
	phase = 1
	elapsed = 0.0
	running = true
	_gavel_t = 2.0
	_verdict_t = 3.0
	_guard_t = 4.0
	_furn_t = 1.5
	sign_left = 0.0
	judge = Judge.new()
	judge.court = self
	judge.position = POS + Vector2(0, -130)
	add_child(judge)
	hub.hazards.clear()
	main.spawner.clear_all()
	main.spawner.paused = true
	main.player.global_position = hub.to_global(POS + Vector2(0, 130))
	main.camera.zoom = Vector2.ONE * C.num("judge/camera_zoom", 0.85)
	main.camera.position.y = C.num("judge/camera_up_px", -110)
	for c in hub.companions:
		c.recall()
	AudioManager.play_sfx("gavel", 0.0)
	main.hud.show_banner("開廷", 3.0)


func stop(won: bool) -> void:
	if not running:
		return
	running = false
	main.camera.zoom = Vector2.ONE
	main.camera.position.y = 0.0
	sign_left = 0.0
	if judge != null:
		judge.queue_free()
		judge = null
	hub.hazards.clear()
	main.spawner.clear_all()
	main.spawner.paused = false
	if won:
		applause_left = 14.0
	finished.emit(won)
	queue_redraw()


func leave() -> void:
	stop(false)
	main.player.global_position = hub.to_global(gate_pos() + Vector2(0, 60))
	main.hud.show_toast("退廷しました。いつでも、また入れます", Color("#e7d2a8"), 3.0)


func hurt(amount: int, weak: bool, crit: bool) -> void:
	if not running:
		return
	hp = maxi(0, hp - amount)
	judge.flash = 0.1
	main.spawn_damage_number(judge.global_position + Vector2(randf_range(-30, 30), -120), amount, "weakness" if weak else ("crit" if crit else "normal"))
	AudioManager.play_sfx("hit_critical" if weak or crit else "hit", 0.08)
	var pct := float(hp) / float(max_hp) * 100.0
	var np := 1
	if pct <= C.num("judge/phase3_pct", 30):
		np = 3
	elif pct <= C.num("judge/phase2_pct", 60):
		np = 2
	if np != phase:
		phase = np
		hub.hazards.clear()
		sign_left = 0.0
		AudioManager.play_sfx("gavel", 0.0)
		main.hud.show_banner("判決を申し渡します" if np == 2 else "休廷。かつらが脱げました", 3.4)
		if np == 3:
			judge.position = POS + Vector2(0, -60)
	if hp <= 0:
		stop(true)


func dmg(key: String) -> int:
	return maxi(1, int(round(float(attack) * C.num("judge/" + key, 100) / 100.0)))


func tick(delta: float) -> void:
	_t += delta
	var wp: Vector2 = main.get_player_world_pos()
	visible = wp.distance_to(POS) < 2600.0
	applause_left = maxf(0.0, applause_left - delta)
	if visible:
		queue_redraw()
	if not running:
		return
	elapsed += delta
	judge.flash = maxf(0.0, judge.flash - delta)
	# 法廷の外へは出られない(出るときは「退廷する」)
	var r := rect().grow(-24.0)
	var clamped := wp.clamp(r.position, r.end)
	if clamped != wp:
		main.player.global_position = hub.to_global(clamped)
	if main.player.is_dead:
		return
	_swing = maxf(0.0, _swing - delta)
	sign_left = maxf(0.0, sign_left - delta)
	if phase == 1:
		_gavel_t -= delta
		if _gavel_t <= 0.0:
			_gavel_t = C.num("judge/gavel_every_sec", 2.4)
			_swing = C.num("judge/gavel_windup_sec", 1.2)
			var from := judge.position + Vector2(0, -20)
			var aim := (wp - from).angle()
			for i in range(3):
				var v := Vector2.from_angle(aim + (float(i) - 1.0) * 0.42) * C.num("judge/egg_speed", 330)
				hub.hazards.add_bounce(from, v, dmg("egg_damage_pct"), 22.0, 2, rect().grow(-10.0), _swing, "egg")
			hub.events.later(_swing, func() -> void: AudioManager.play_sfx("gavel", 0.05))
	elif phase == 2:
		_guard_t -= delta
		if _guard_t <= 0.0:
			_guard_t = C.num("judge/guards_every_sec", 26)
			var g: Dictionary = GameData.enemies_by_id.get("sewn_01", {})
			main.spawner.spawn_specific_group(g, hub.to_global(POS + Vector2(-420 if randf() < 0.5 else 420, -40)), int(C.num("judge/guards", 5)), 14, "sewn")
			for e in main.spawner.get_active_enemies():
				e.event_tag = "court"
		_verdict_t -= delta
		if _verdict_t <= 0.0:
			_verdict_t = 5.2
			_pass_verdict(wp)
	else:
		_furn_t -= delta
		if _furn_t <= 0.0:
			_furn_t = 1.7
			var tx: String = ["sofa", "clock", "drop_wardrobe", "court_desk"][randi() % 4]
			hub.hazards.add_drop(wp + Vector2(randf_range(-60, 60), randf_range(-50, 50)), 128.0, C.num("judge/furniture_warn_sec", 1.4), dmg("furniture_damage_pct"), 0, tx)
			if randf() < 0.6:
				var rr := rect().grow(-120.0)
				hub.hazards.add_drop(Vector2(randf_range(rr.position.x, rr.end.x), randf_range(rr.position.y, rr.end.y)), 128.0, C.num("judge/furniture_warn_sec", 1.4), dmg("furniture_damage_pct"), 0, tx)


## 判決: 縫い目の線が出る。札の立った所には、線が通らない。
func _pass_verdict(wp: Vector2) -> void:
	var v: Array = VERDICTS[_verdict_i % VERDICTS.size()]
	_verdict_i += 1
	var warn := C.num("judge/stitch_warn_sec", 1.5)
	var r := rect().grow(-90.0)
	# 歩いて間に合う所に札を立てる
	sign_pos = (wp + Vector2.from_angle(randf() * TAU) * randf_range(60.0, 170.0)).clamp(r.position + Vector2(0, 90), r.end)
	sign_left = warn + 0.6
	main.hud.show_banner("「%s」 %s" % [v[0], v[1]], 3.0)
	AudioManager.play_sfx("stitch", 0.04)
	var full := rect()
	var gap := 92.0
	var y := sign_pos.y
	for i in range(1, 8):
		for s in [-1.0, 1.0]:
			var yy: float = y + s * (gap * 0.5 + float(i) * 104.0 - 30.0)
			if yy > full.position.y and yy < full.end.y:
				hub.hazards.add_line(Vector2(full.position.x, yy), Vector2(full.end.x, yy), 56.0, warn, dmg("stitch_damage_pct"))


func _draw() -> void:
	var r := rect()
	var ink := Color("#1d1a26")
	draw_rect(r, Color("#cfe3ea"))
	for i in range(0, int(r.size.x), 80):
		draw_line(r.position + Vector2(i, 0), r.position + Vector2(i, r.size.y), Color("#a9c8d4"), 2.0)
	for i in range(0, int(r.size.y), 80):
		draw_line(r.position + Vector2(0, i), r.position + Vector2(r.size.x, i), Color("#a9c8d4"), 2.0)
	draw_rect(r, ink, false, 8.0)
	draw_rect(r.grow(10), Color("#b98a5e"), false, 10.0)
	# 傍聴席。判決の後だけ、全員がこちらを向いて拍手をする
	var clap := applause_left > 0.0
	var tx := C.tex("audience_front" if clap else "back_figure")
	if tx != null:
		for side in [-1.0, 1.0]:
			for i in range(7):
				var p := POS + Vector2(side * (r.size.x * 0.5 + 70.0 + float(i % 2) * 56.0), -330.0 + float(i) * 104.0)
				var hop := absf(sin(_t * 7.0 + float(i))) * 8.0 if clap else 0.0
				draw_texture_rect(tx, Rect2(p + Vector2(-46, -88 - hop), Vector2(92, 92)), false)
		for i in range(10):
			var p2 := POS + Vector2(-540.0 + float(i) * 120.0, -r.size.y * 0.5 - 40.0)
			draw_texture_rect(tx, Rect2(p2 + Vector2(-46, -88), Vector2(92, 92)), false)
	var desk := C.tex("court_desk")
	if desk != null:
		draw_texture_rect(desk, Rect2(POS + Vector2(-150, -280), Vector2(300, 300)), false)
	var gate := C.tex("court_gate")
	if gate != null:
		draw_texture_rect(gate, Rect2(gate_pos() + Vector2(-120, -220), Vector2(240, 240)), false)
	if clap and hub.ws.d["story"].has("court"):
		var ss := C.tex("small_self")
		if ss != null:
			draw_texture_rect(ss, Rect2(POS + Vector2(-60, -250), Vector2(120, 120)), false)
	if sign_left > 0.0:
		var sg := C.tex("verdict_sign")
		draw_arc(sign_pos, 46.0, 0.0, TAU, 32, Color("#3f8f63"), 5.0)
		draw_circle(sign_pos, 46.0, Color(0.4, 0.8, 0.55, 0.22))
		if sg != null:
			draw_texture_rect(sg, Rect2(sign_pos + Vector2(-44, -92), Vector2(88, 88)), false)
	if running and judge != null:
		var jp := judge.position
		var mod := Color(1, 0.75, 0.75) if judge.flash > 0.0 else Color.WHITE
		if phase < 3:
			var wig := C.tex("judge_wig_signal" if _swing > 0.0 else "judge_wig")
			if wig != null:
				var sz := 260.0
				draw_texture_rect(wig, Rect2(jp + Vector2(-sz * 0.5, -sz * 0.8 - sin(_t * 2.0) * 6.0), Vector2(sz, sz)), false, mod)
		else:
			var egg := C.tex("judge_egg_signal" if _furn_t < 0.4 else "judge_egg")
			if egg != null:
				draw_texture_rect(egg, Rect2(jp + Vector2(-75, -130), Vector2(150, 150)), false, mod)
		var bw := 460.0
		var bp := POS + Vector2(-bw * 0.5, 24.0)
		draw_rect(Rect2(bp, Vector2(bw, 20)), Color("#241f30"))
		draw_rect(Rect2(bp + Vector2(2, 2), Vector2((bw - 4.0) * float(hp) / float(max_hp), 16)), Color("#c9545c"))
		for m in [0.3, 0.6]:
			draw_line(bp + Vector2(bw * m, 0), bp + Vector2(bw * m, 20), Color("#fff4d8"), 3.0)
		draw_string(_font, bp + Vector2(0, 40), "卵の裁判長  %d / %d" % [hp, max_hp], HORIZONTAL_ALIGNMENT_CENTER, bw, 18, ink)
