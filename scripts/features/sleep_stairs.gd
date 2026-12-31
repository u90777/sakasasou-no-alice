extends Node2D
## 眠っている階段。他のプレイヤー役10人と、起こさずに上り切る。3度目の寝返りで起きたら、みんなで寝かしつける。
## 上り(6時)のほうへ進む。どちらで終わっても戦利品があり、途中でやめても、倒れても、減る物はない。

const C := preload("res://scripts/systems/content.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const JUDGE := preload("res://scripts/features/court.gd")

var fin: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var mode: String = ""             # "" / "climb" / "fight"
var flight: int = 0
var noise: float = 0.0
var turns: int = 0
var breath: float = 0.0
var creaks: Dictionary = {}       # 段の番号 -> 鳴る所の左右の範囲
var crew: Array = []
var body: Node2D = null
var hp: int = 0
var max_hp: int = 1
var _on_step: int = -1
var _trip: float = 9.0
var _word: float = 3.0
var _atk: float = 2.0
var _crew_hit: float = 1.0
var _move: int = 0
var _roll: float = 0.0
var _t: float = 0.0
var _boost: float = 0.0


static func cfg() -> Dictionary:
	return C.dict("config/stage9.json").get("stairs", {})


func setup(p_fin: Node2D) -> void:
	fin = p_fin
	hub = fin.hub
	main = hub.main
	ws = hub.ws
	z_index = -4
	visible = false


func pos() -> Vector2:
	return hub.deep.place("sleep", Vector2(float(cfg()["off"][0]), float(cfg()["off"][1])))


func active() -> bool:
	return mode != ""


func snoring() -> bool:
	return fmod(breath, float(cfg()["in_sec"]) + float(cfg()["out_sec"])) >= float(cfg()["in_sec"])


## いびきが、あと何秒で終わる(始まる)か
func breath_left() -> float:
	var a := float(cfg()["in_sec"])
	var b := float(cfg()["out_sec"])
	var k := fmod(breath, a + b)
	return a + b - k if k >= a else a - k


func ask() -> void:
	var pick := {"v": 1}
	hub.dialogue.open("眠っている階段", "big_stairs", cfg()["ask"], func() -> void:
		if int(pick["v"]) == 0:
			begin(), func(i: int) -> void: pick["v"] = i)


func begin() -> void:
	hub.dismount()
	mode = "climb"
	flight = 0
	turns = 0
	noise = 0.0
	breath = 0.0
	crew.clear()
	var i := 0
	for id in cfg()["fellows"]:
		if not ws.d["party"].has(id):
			crew.append({"id": id, "x": -300.0 + 66.0 * float(i), "p": 0.0, "v": randf_range(62.0, 84.0), "say": "", "say_t": 0.0, "ph": randf() * 6.0})
		i += 1
	_start_flight()


func _height() -> float:
	return float(cfg()["steps"]) * float(cfg()["step_px"])


func _top() -> float:
	return hub.LIFE.ROOMS.POS.y - _height() * 0.5


func _start_flight() -> void:
	var p: Vector2 = hub.LIFE.ROOMS.POS
	hub.life.rooms.enter({"title": "眠っている階段  %d/%d" % [flight + 1, int(cfg()["flights"])], "size": Vector2(float(cfg()["width"]) + 160.0, _height() + 60.0), "floor": "ground_sleep_1", "wall": "#6f6796", "props": [], "items": [], "no_exit": true, "stairs": true})
	creaks.clear()
	var n := int(cfg()["creaks"][flight])
	while creaks.size() < n:
		var s := randi_range(2, int(cfg()["steps"]) - 3)
		if creaks.has(s) or creaks.has(s - 1) or creaks.has(s + 1):
			continue
		# 段の右か左の半分だけが鳴る。もう半分を通れば、鳴らない
		creaks[s] = -1 if randf() < 0.5 else 1
	main.player.global_position = hub.to_global(p + Vector2(0, -_height() * 0.5 + 70.0))
	for c in crew:
		c["p"] = randf_range(-40.0, 50.0)
	_on_step = 0
	_trip = randf_range(float(cfg()["trip_sec"][0]), float(cfg()["trip_sec"][1]))
	visible = true
	queue_redraw()


func leave() -> void:
	stop()
	hub.life.rooms.leave()
	main.hud.show_toast("階段から降りました。いつでも、また加われます", Color("#e7d2a8"), 3.0)


func stop() -> void:
	mode = ""
	visible = false
	noise = 0.0
	if body != null:
		body.queue_free()
		body = null
	crew.clear()
	main.camera.zoom = Vector2.ONE
	main.camera.position.y = 0.0


func add_noise(v: float) -> void:
	noise = clampf(noise + v * (float(cfg()["cover"]) if snoring() and v > 0.0 else 1.0), 0.0, 100.0)


func on_acted(kind: String) -> void:
	if mode == "climb" and kind == "attack":
		add_noise(float(cfg()["attack"]))


func on_skill(_id: String) -> void:
	if mode == "climb":
		add_noise(float(cfg()["skill"]))


func nearest(wp: Vector2) -> Dictionary:
	if mode == "climb" and wp.y < _top() + 100.0:
		return {"key": "st_out", "kind": "st_out", "pos": wp, "label": "そっと降りる"}
	return {}


func tick(delta: float) -> void:
	if mode == "":
		return
	if not hub.life.rooms.active() or not bool(hub.life.rooms.spec.get("stairs", false)):
		stop()       # ワープや、倒れて外へ出た
		return
	_t += delta
	breath += delta
	_roll = maxf(0.0, _roll - delta)
	for c in crew:
		c["say_t"] = maxf(0.0, float(c["say_t"]) - delta)
	if main.player.is_dead:
		return
	if mode == "climb":
		_climb(delta)
	else:
		_fight(delta)
	queue_redraw()


func _climb(delta: float) -> void:
	if noise >= 100.0:
		_turn_over()
		return
	var pl: CharacterBody2D = main.player
	var wp: Vector2 = main.get_player_world_pos()
	var k := pl.velocity.length() / maxf(1.0, float(pl.move_speed))
	if k > float(cfg()["fast"]):
		add_noise(float(cfg()["noise_fast"]) * delta)
	elif k > 0.06:
		add_noise(float(cfg()["noise_slow"]) * delta)
	else:
		add_noise(float(cfg()["noise_still"]) * delta)
	var st := int(floorf((wp.y - _top()) / float(cfg()["step_px"])))
	if st != _on_step:
		_on_step = st
		if creaks.has(st) and signf(wp.x - hub.LIFE.ROOMS.POS.x) == signf(float(creaks[st])):
			add_noise(float(cfg()["creak"]))
			AudioManager.play_sfx("creak", 0.04, -6.0)
			main.hud.show_toast("ここは、鳴る段です", Color("#ffb3a8"), 1.4)
	# 仲間は、いびきの間だけ進む。ときどき、だれかが音を立てる
	for c in crew:
		if snoring() and float(c["p"]) < _height() - 60.0 and float(c["p"]) < wp.y - _top() + 160.0:
			c["p"] = float(c["p"]) + float(c["v"]) * delta
	_trip -= delta
	if _trip <= 0.0 and crew.size() > 0:
		_trip = randf_range(float(cfg()["trip_sec"][0]), float(cfg()["trip_sec"][1]))
		add_noise(float(cfg()["trip"]))
		_say(crew[randi() % crew.size()], cfg()["sorry"])
	_word -= delta
	if _word <= 0.0 and crew.size() > 0:
		_word = 7.0
		_say(crew[randi() % crew.size()], cfg()["words"])
	if wp.y > _top() + _height() - 90.0:
		flight += 1
		if flight >= int(cfg()["flights"]):
			_done(true)
		else:
			AudioManager.play_sfx("page_turn", 0.0)
			_start_flight()


func _say(c: Dictionary, l: Array) -> void:
	c["say"] = String(l[randi() % l.size()])
	c["say_t"] = 2.6


func _turn_over() -> void:
	turns += 1
	noise = 35.0
	_roll = 1.0
	AudioManager.play_sfx("bed_creak", 0.0, -4.0)
	main.trigger_camera_shake(3.0, 0.3)
	var left := int(cfg()["turns"]) - turns
	if left <= 0:
		_wake()
		return
	main.hud.show_banner("寝返りを打ちました。2段、戻されました\nあと%d回で起きます" % left, 3.6)
	var wp: Vector2 = main.get_player_world_pos()
	main.player.global_position = hub.to_global(Vector2(wp.x, maxf(_top() + 60.0, wp.y - 2.0 * float(cfg()["step_px"]))))
	for c in crew:
		c["p"] = maxf(0.0, float(c["p"]) - 180.0)


# ---------------- 起きた時
func _wake() -> void:
	mode = "fight"
	var p: Vector2 = hub.LIFE.ROOMS.POS
	hub.life.rooms.enter({"title": "起きた階段", "size": Vector2(1260, 820), "floor": "ground_sleep_1", "wall": "#6f6796", "props": [], "items": [], "stairs": true})
	max_hp = maxi(60, int(round(main.player.attack_power * float(cfg()["hp_mult"]) * main.get_enemy_hp_mult())))
	hp = max_hp
	body = JUDGE.Judge.new()
	body.court = self
	body.enemy_id = ""
	body.enemy_level = int(main.player_state.level)
	body.position = p + Vector2(0, -90)
	add_child(body)
	main.player.global_position = hub.to_global(p + Vector2(0, 190))
	main.camera.zoom = Vector2.ONE * 0.85
	main.camera.position.y = -120.0
	for i in range(crew.size()):
		var a := PI * (0.12 + 0.76 * float(i) / maxf(1.0, float(crew.size() - 1)))
		crew[i]["at"] = p + Vector2(0, -80) + Vector2.from_angle(a) * Vector2(350, 200)
	_atk = 2.4
	_crew_hit = 1.0
	main.hud.show_banner(String(cfg()["wake"]), 3.4)


func targets() -> Array:
	return [body] if mode == "fight" and body != null else []


func hurt(amount: int, weak: bool, crit: bool) -> void:
	if mode != "fight":
		return
	hp = maxi(0, hp - amount)
	body.flash = 0.1
	main.spawn_damage_number(body.global_position + Vector2(randf_range(-60, 60), -120), amount, "weakness" if weak else ("crit" if crit else "normal"))
	AudioManager.play_sfx("hit_critical" if weak or crit else "hit", 0.08)
	if hp <= 0:
		_done(false)


func _fight(delta: float) -> void:
	body.flash = maxf(0.0, body.flash - delta)
	var wp: Vector2 = main.get_player_world_pos()
	_crew_hit -= delta
	if _crew_hit <= 0.0:
		_crew_hit = 1.0
		var dps: float = main.player.attack_power / maxf(0.1, float(main.player.attack_interval)) * float(cfg()["fellow_dps_pct"]) / 100.0
		hp = maxi(1, hp - int(dps))      # 最後の一押しは、必ず主人公がする
	_atk -= delta
	if _atk > 0.0:
		return
	_atk = float(cfg()["every_sec"]) * (0.8 if float(hp) < float(max_hp) * 0.4 else 1.0)
	var dmg := maxi(1, int(round(float(main.player.max_hp) * float(cfg()["hit_pct"]) / 100.0)))
	var r: Rect2 = hub.life.rooms.rect().grow(-20.0)
	_move = (_move + 1) % 3
	match _move:
		0:      # 段が、横1列ずつ持ち上がる
			for i in range(3):
				var y := clampf(wp.y + (float(i) - 1.0) * 150.0, r.position.y + 70.0, r.end.y - 20.0)
				hub.hazards.add_line(Vector2(r.position.x, y), Vector2(r.end.x, y), 54.0, 1.15 + 0.22 * float(i), dmg)
		1:      # 段が、上から落ちてくる
			for i in range(5):
				var q := wp if i == 0 else Vector2(randf_range(r.position.x + 80.0, r.end.x - 80.0), randf_range(r.position.y + 190.0, r.end.y - 50.0))
				hub.hazards.add_drop(q, 74.0, 1.3 + 0.12 * float(i), dmg, 0, "stair_step")
		2:      # あくびの輪
			hub.hazards.add_wave(body.position + Vector2(0, 40), 900.0, 260.0, dmg)
			_boost = 0.6


# ---------------- 終わり
func _done(quiet: bool) -> void:
	var c := crew.size()
	stop()
	hub.hazards.clear()
	hub.life.rooms.leave()
	var ps: RefCounted = main.player_state
	var got := ""
	if quiet:
		ws.d["stairs"]["quiet"] = int(ws.d["stairs"]["quiet"]) + 1
		hub.drop_gear("希少")
		hub.drop_gear("希少")
		ws.d["tickets"] = int(ws.d["tickets"]) + 1
		got = "希少以上の装備2個、縮尺の切符1枚、お釣り+40"
	else:
		ws.d["stairs"]["fought"] = int(ws.d["stairs"]["fought"]) + 1
		hub.drop_gear("希少")
		ps.add_material("mat_sleep_01", 8)
		ps.add_material("mat_sleep_02", 8)
		got = "希少以上の装備1個、寝息の丘の素材16個、お釣り+40"
	hub.deep.add_coins(40)
	hub.deep.maybe_key("maze")
	AudioManager.play_sfx("quest_done", 0.0)
	hub.dialogue.open("", "", cfg()["quiet"] if quiet else cfg()["asleep"], func() -> void:
		main.hud.show_banner("%s\n%d人で分けても、減りません。%s" % ["起こさずに、上り切りました" if quiet else "寝かしつけました", c + 1, got], 6.0)
		hub.save("stairs"))


func tracker() -> Array:
	if mode == "climb":
		return ["階段 %d/%d  足音 %d%%  寝返り %d/%d" % [flight + 1, int(cfg()["flights"]), int(noise), turns, int(cfg()["turns"])], "いびきの間は、足音が隠れます" if snoring() else "息を吸っています。止まるか、そっと"]
	if mode == "fight":
		return ["起きた階段 %d%%" % int(ceil(100.0 * float(hp) / float(max_hp)))]
	return []


# ---------------- 絵
func _draw() -> void:
	if mode == "climb":
		_draw_climb()
	elif mode == "fight":
		_draw_fight()


func _draw_climb() -> void:
	var ink := Color("#1d1a26")
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var w := float(cfg()["width"])
	var sp := float(cfg()["step_px"])
	var top := _top()
	var up := sin(_t * TAU / (float(cfg()["in_sec"]) + float(cfg()["out_sec"]))) * 3.0
	for i in range(int(cfg()["steps"])):
		var r := Rect2(p.x - w * 0.5, top + sp * float(i) + up, w, sp)
		draw_rect(r, Color("#c9b0d8") if i % 2 == 0 else Color("#b79fca"))
		draw_rect(Rect2(r.position, Vector2(w, 18)), Color("#8f7aa8"))
		draw_line(r.position, r.position + Vector2(w, 0), ink, 5.0)
		if creaks.has(i):
			# 鳴る所: ひびの形と、「ぎ」の字
			var x0 := p.x + (-w * 0.25 if int(creaks[i]) < 0 else w * 0.25)
			for q in range(4):
				var a := Vector2(x0 - 130.0 + 78.0 * float(q), r.position.y + 34.0)
				draw_polyline(PackedVector2Array([a, a + Vector2(20, 18), a + Vector2(6, 34), a + Vector2(28, 54)]), ink, 4.0)
			draw_string(ThemeDB.fallback_font, Vector2(x0 - 12, r.position.y + 76), "ぎ", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ink)
	draw_rect(Rect2(p.x - w * 0.5, top, w, _height()), ink, false, 7.0)
	# 毛布の端
	for s in [-1.0, 1.0]:
		var x: float = p.x + s * (w * 0.5 + 34.0)
		draw_rect(Rect2(x - 34, top, 68, _height()), Color("#6f8fb8"))
		for i in range(int(_height() / 56.0)):
			draw_circle(Vector2(x, top + 28.0 + 56.0 * float(i)), 13.0, Color("#8fb0d4"))
		draw_line(Vector2(x - 34 * s, top), Vector2(x - 34 * s, top + _height()), ink, 5.0)
	var f := ThemeDB.fallback_font
	for c in crew:
		var at := Vector2(p.x + float(c["x"]), top + 40.0 + float(c["p"]))
		PEOPLE.draw_person(self, String(c["id"]), at, 1.0, _t + float(c["ph"]), 1, 0.32)
		if float(c["say_t"]) > 0.0:
			PEOPLE.draw_label(self, at + Vector2(0, -88), String(c["say"]), 16, ink, Color("#fbf7ea", 0.96), true)
	# 寝息: 「すう」は細く小さく、「ごー」は太く大きい
	var wp: Vector2 = main.get_player_world_pos()
	var word := "ごー" if snoring() else "すう"
	var k := clampf(breath_left() / 1.0, 0.35, 1.0)
	var fs := int((52.0 if snoring() else 30.0) * k)
	var bx := Vector2(p.x + w * 0.5 - 120.0, wp.y - 170.0)
	draw_string_outline(f, bx, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color("#fbf7ea"))
	draw_string(f, bx, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	# 足音の量
	var g := Rect2(wp + Vector2(-46, -112), Vector2(92, 12))
	draw_rect(g.grow(3.0), ink)
	draw_rect(Rect2(g.position, Vector2(92.0 * noise / 100.0, 12)), Color("#e4a24a") if noise < 70.0 else Color("#e4484d"))
	if noise >= 70.0:
		draw_string_outline(f, wp + Vector2(-9, -120), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 6, Color("#fbf7ea"))
		draw_string(f, wp + Vector2(-9, -120), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink)


func _draw_fight() -> void:
	var tx := C.tex("big_stairs_awake")
	var b: Vector2 = body.position
	if tx != null:
		var s := 360.0 + sin(_t * 2.2) * 8.0
		draw_texture_rect(tx, Rect2(b + Vector2(-s * 0.5, -s * 0.72), Vector2(s, s)), false, Color(1.6, 1.6, 1.6) if body.flash > 0.0 else Color.WHITE)
	for c in crew:
		var hit := sin(_t * 5.0 + float(c["ph"])) > 0.86
		var at: Vector2 = c["at"]
		PEOPLE.draw_person(self, String(c["id"]), at + ((b - at).normalized() * 14.0 if hit else Vector2.ZERO), signf(b.x - at.x + 0.01), _t + float(c["ph"]), 1, 0.32)
		if hit:
			draw_arc(at + (b - at).normalized() * 50.0 + Vector2(0, -26), 26.0, 0.0, TAU, 14, Color("#fff4d8"), 4.0)
	var r := Rect2(b + Vector2(-220, 112), Vector2(440, 20))
	draw_rect(r.grow(4.0), Color("#1d1a26"))
	draw_rect(Rect2(r.position, Vector2(440.0 * float(hp) / float(max_hp), 20)), Color("#d9574a"))
