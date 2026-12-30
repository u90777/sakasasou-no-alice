extends Node2D
## 大きな場所どうしをつなぐ22本の道(段階8)。道の上では15%速く歩け、敵は1.5倍出る。
## 道ごとに違う決まりは data/config/stage8.json の paths にある。場所は world_layout.path_at が決める。

const C := preload("res://scripts/systems/content.gd")
const INK := Color("#1d1a26")

var hub: Node2D
var main: Node
var here: Dictionary = {}          # 今いる道。道の外なら空
var cfg: Dictionary = {}           # 今いる道の決まり
var hush: bool = false             # 音楽が小さくなる所(つり革に耳)
var _t: float = 0.0
var _look_t: float = 0.0
var _near: Dictionary = {}         # 近くにある道(絵を描く)
var _near_cfg: Dictionary = {}
var _step: float = 0.0
var _say_t: float = 0.0
var _say_i: int = 0
var _last: Vector2 = Vector2.INF
var _letter_u: float = -1.0
var _letter_from: float = 0.0
var _house: float = -1.0           # 踏切を通る一軒家。0〜1
var _house_i: int = 0
var _house_t: float = 9.0
var _font: Font


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	z_index = -4
	_font = ThemeDB.fallback_font


static func all_cfg() -> Dictionary:
	return C.dict("config/stage8.json").get("paths", {})


static func conf(id: String) -> Dictionary:
	return all_cfg().get(id, {})


func name_of_path() -> String:
	return "" if here.is_empty() else "%sと%sの間の道" % [_field_name(here["from"]), _field_name(here["to"])]


func _field_name(n: int) -> String:
	for s in main.layout.get_spheres():
		if int(s["sphere"]) == n:
			return GameData.get_field_name(String(s["canonical_field"]))
	return ""


func tick(delta: float, blocked: bool) -> void:
	_t += delta
	var wp: Vector2 = main.get_player_world_pos()
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.25
		_locate(wp)
	var pl: CharacterBody2D = main.player
	var k := 1.0
	if not here.is_empty():
		k = 1.0 + float(GameData.world_tree.get("path_speed_bonus_pct", 15)) / 100.0
		if String(cfg.get("act", "")) == "thread" and pl.velocity.normalized().dot(here["dir"]) > 0.35:
			k *= float(cfg.get("speed", 1.3))
	if k != 1.0:
		pl.speed_mults["path"] = k
	else:
		pl.speed_mults.erase("path")
	_tick_steps(wp)
	if not here.is_empty() and not blocked:
		_tick_act(delta, wp)
	elif hush:
		hush = false
	visible = not _near.is_empty() and not hub.life.rooms.active()
	if visible:
		queue_redraw()
	_last = wp


func _locate(wp: Vector2) -> void:
	var was := String(here.get("id", ""))
	here = {} if hub.in_town or hub.life.rooms.active() or hub.court.running else main.layout.path_at(wp)
	cfg = conf(String(here.get("id", "")))
	_near = here
	if _near.is_empty():
		for o in [Vector2(700, 0), Vector2(-700, 0), Vector2(0, 460), Vector2(0, -460)]:
			_near = main.layout.path_at(wp + o)
			if not _near.is_empty():
				break
	_near_cfg = conf(String(_near.get("id", "")))
	if String(here.get("id", "")) != was:
		_letter_u = -1.0
		_say_t = 2.5
		_say_i = 0
		if not here.is_empty():
			hub.ws.d["paths"][here["id"]] = true
			main.hud.show_toast(String(cfg.get("text", "")), Color("#cfe6f2"), 3.6)
			hub.quests.on_event("path", String(here["id"]))


## 足音。白い布の上では、半分の大きさになる
func _tick_steps(wp: Vector2) -> void:
	if _last == Vector2.INF or main.player.is_dead or hub.mounted or wp.distance_to(_last) > 200.0:
		return
	_step += wp.distance_to(_last)
	if _step >= 74.0:
		_step = 0.0
		var v := -21.0
		if String(cfg.get("act", "")) == "hush_steps":
			v -= 6.0
		if hub.deep.words.sold("word_04"):
			v += 9.0
		AudioManager.play_sfx("step", 0.12, v)


func _pos(u: float, side: float, p: Dictionary = here) -> Vector2:
	var d: Vector2 = p["dir"]
	return Vector2(p["a"]) + d * u + d.orthogonal() * -side


func _len(p: Dictionary) -> float:
	return Vector2(p["a"]).distance_to(p["b"])


func _tick_act(delta: float, wp: Vector2) -> void:
	var u := float(here["t"]) * _len(here)
	match String(cfg.get("act", "")):
		"say":
			_say_t -= delta
			if _say_t <= 0.0:
				_say_t = float(cfg.get("every", 9))
				var ls: Array = cfg["lines"]
				main.hud.show_toast(String(ls[_say_i % ls.size()]), Color("#e7d2a8"), 3.4)
				_say_i += 1
		"ears_hush":
			hush = fposmod(u, float(cfg["every"])) < 520.0
		"tune":
			_say_t -= delta
			if _say_t <= 0.0:
				var ns: Array = cfg["notes"]
				_say_t = 0.42
				var n := int(ns[_say_i % ns.size()])
				if n >= 0:
					hub.emote.play_note(n, 0, false)
				_say_i += 1
		"letter":
			if _letter_u < 0.0:
				_letter_u = u
				_letter_from = u
			var want := u + 150.0 * (1.0 if main.player.velocity.dot(here["dir"]) >= 0.0 else -1.0)
			_letter_u = move_toward(_letter_u, want, 340.0 * delta)
			if absf(u - _letter_from) > _len(here) * 0.6 and not hub.objects.used("letter_" + String(here["id"])):
				hub.objects.mark_used("letter_" + String(here["id"]))
				AudioManager.play_sfx("pickup", 0.0)
				main.player_state.add_material("mat_mail_01", 3)
				main.hud.show_banner("手紙が、先に着きました。お礼に「%s」を3個もらいました" % GameData.materials_by_id["mat_mail_01"]["name"], 4.0)
		"sleepers":
			_say_t -= delta
			if hub.mounted and _say_t <= 0.0 and fposmod(u, float(cfg["every"])) < 200.0:
				_say_t = 14.0
				main.hud.show_toast("家具が1つ、起きました", Color("#ffb3a8"), 2.4)
				main.spawner.queue_group(GameData.enemies_by_id["ceiling_01"], 1, Callable(), 320.0)
		"crossing":
			_tick_crossing(delta, wp, u)


func _tick_crossing(delta: float, wp: Vector2, u: float) -> void:
	var every := float(cfg["every"])
	var i := int(round(u / every))
	_house_t -= delta
	if _house < 0.0:
		if _house_t <= 0.0:
			_house_t = 12.0
			_house = 0.0
			_house_i = i
			if absf(u - float(i) * every) < 700.0:
				AudioManager.play_sfx("bell_call", 0.0, -4.0)
		return
	# 0〜0.4 は遮断機が下りる合図。そのあと、家が通る
	_house += delta / 5.0
	if _house >= 1.0:
		_house = -1.0
		return
	if _house > 0.4:
		var hp := _pos(float(_house_i) * every, lerpf(-1500.0, 1500.0, (_house - 0.4) / 0.6))
		if hp.distance_to(wp) < 90.0:
			main.player.shove(Vector2(here["dir"]) * signf(u - float(_house_i) * every + 0.01) * 520.0, 0.3)


# ---------------- 道にある、触れられる物
func objects(wp: Vector2) -> Array:
	var out := []
	var p: Dictionary = main.layout.path_at(wp)
	if p.is_empty():
		p = _near
	if p.is_empty():
		return out
	var cf := conf(String(p["id"]))
	if not cf.has("item"):
		return out
	var it: Dictionary = cf["item"]
	var ev := float(it["every"])
	var u := (wp - Vector2(p["a"])).dot(p["dir"])
	for i in range(maxi(1, int((u - 3600.0) / ev)), int((u + 3600.0) / ev) + 1):
		if float(i) * ev > _len(p) - 200.0:
			break
		var side := (620.0 if i % 2 == 0 else -620.0)
		var key := "%s_%d_%d_%d" % [p["id"], int(p["a"].x / 1000.0), int(p["a"].y / 1000.0), i]
		out.append({"key": key, "kind": "path_item", "pos": _pos(float(i) * ev, side, p), "tex": it["tex"], "label": it["label"], "size": float(it["size"]), "path": p["id"], "n": i})
	return out


func interact(o: Dictionary) -> void:
	var key := String(o["key"])
	var it: Dictionary = conf(String(o["path"]))["item"]
	if hub.objects.used(key):
		main.hud.show_toast(String(it.get("used", "さっき、見ました")), Color("#d8ccb4"), 2.2)
		return
	hub.objects.mark_used(key)
	var h: int = absi(hash(key))
	match String(it["act"]):
		"read":
			var ls: Array = it["lines"]
			hub.dialogue.open(String(it.get("name", "")), String(o["tex"]), ls[h % ls.size()] if ls[0] is Array else [ls[h % ls.size()]])
		"heal":
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			main.hud.show_toast(String(it["text"]), Color("#ffe7a8"), 2.8)
		"luck":
			if (h + hub.part_serial()) % 2 == 0:
				hub.objects.add_chest(Vector2(o["pos"]) + Vector2(0, 70))
				main.hud.show_toast(String(it["good"]), Color("#ffe7a8"), 2.8)
			else:
				hub.summon_groups(1, String(it["field"]))
				main.hud.show_toast(String(it["bad"]), Color("#ffb3a8"), 2.8)


# ================ 絵
func _draw() -> void:
	if _near.is_empty():
		return
	var p := _near
	var cf := _near_cfg
	var wp: Vector2 = main.get_player_world_pos()
	var d: Vector2 = p["dir"]
	var ln := _len(p)
	var u0 := (wp - Vector2(p["a"])).dot(d)
	var half := float(GameData.world_tree.get("path_width_px", 3240)) * 0.5
	var a := maxf(0.0, u0 - 1500.0)
	var b := minf(ln, u0 + 1500.0)
	if b <= a:
		return
	# 敷いてある色。10区切りで、少しずつ変えられる
	var c0 := Color(String(cf.get("color", "#fbf7ea")))
	var c1 := Color(String(cf.get("color2", cf.get("color", "#fbf7ea"))))
	var al := float(cf.get("alpha", 0.26))
	var n := 10
	for i in range(n):
		var x0 := lerpf(a, b, float(i) / float(n))
		var x1 := lerpf(a, b, float(i + 1) / float(n))
		var c := c0.lerp(c1, (x0 + x1) * 0.5 / ln)
		draw_colored_polygon(PackedVector2Array([_pos(x0, -half, p), _pos(x1, -half, p), _pos(x1, half, p), _pos(x0, half, p)]), Color(c, al))
	# 両端に、丸い石を並べる
	for i in range(int(ceil(a / 110.0)), int(b / 110.0) + 1):
		for s in [-half, half]:
			var q := _pos(float(i) * 110.0, s, p)
			if q.distance_to(wp) < 1000.0:
				draw_circle(q, 15.0, INK)
				draw_circle(q, 11.0, c0.lightened(0.2))
	for i in range(int(ceil(a / 70.0)), int(b / 70.0) + 1):
		for s in [-170.0, 170.0]:
			var q := _pos(float(i) * 70.0, s, p)
			if q.distance_to(wp) < 900.0:
				draw_circle(q, 6.0, Color(INK, 0.55))
				draw_circle(q, 4.0, c0.lightened(0.3))
	var act := String(cf.get("act", ""))
	if act == "thread":
		for i in range(int(ceil(a / 90.0)), int(b / 90.0)):
			draw_line(_pos(float(i) * 90.0, 0, p), _pos(float(i) * 90.0 + 52.0, 0, p), Color("#a8434b"), 9.0)
	_draw_props(p, cf, wp, a, b, half)
	if act == "letter" and _letter_u >= 0.0 and not here.is_empty():
		var tx := C.tex("walking_letter")
		if tx != null:
			var q := _pos(_letter_u, 60.0, p) + Vector2(0, absf(sin(_t * 9.0)) * -6.0)
			draw_texture_rect(tx, Rect2(q + Vector2(-34, -64), Vector2(68, 68)), false)
	if act == "crossing":
		_draw_crossing(p, cf, wp, u0)


func _draw_props(p: Dictionary, cf: Dictionary, wp: Vector2, a: float, b: float, half: float) -> void:
	if not cf.has("prop"):
		return
	var tx := C.tex(String(cf["prop"]))
	var ev := float(cf.get("prop_every", 340))
	var sz := float(cf.get("prop_size", 120))
	var act := String(cf.get("act", ""))
	var texts: Array = cf.get("signs", [])
	for i in range(int(ceil(a / ev)), int(b / ev) + 1):
		# 道の両端と、歩く人から見える真ん中寄りの、4列
		var edge := half - float(cf.get("inset", 190))
		for lane in ([-edge, -300.0, 300.0, edge] if edge > 420.0 else [-edge, edge]):
			var side := signf(lane)
			var q := _pos((float(i) + (0.5 if absf(lane) < 400.0 and edge > 420.0 else 0.0)) * ev, lane, p)
			if absf(q.x - wp.x) > 900.0 or absf(q.y - wp.y) > 620.0:
				continue
			if act == "shadows":
				draw_set_transform(q, 0.0, Vector2(1, 0.45))
				draw_rect(Rect2(-34, -20, 68, 60), Color(0.1, 0.09, 0.14, 0.34))
				draw_rect(Rect2(18, -96, 14, 80), Color(0.1, 0.09, 0.14, 0.34))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				continue
			if tx == null and texts.is_empty():
				continue
			var rot := 0.0
			var fl := 1.0
			var vy := 1.0
			if act == "ears":
				# 道の真ん中で鳴っている電話のほうを向く
				rot = clampf((_pos(_len(p) * 0.5, 0, p) - q).angle() * 0.4, -0.7, 0.7)
				fl = signf((_pos(_len(p) * 0.5, 0, p) - q).x + 0.01)
			elif act == "seats":
				fl = 1.0
			elif act == "ceiling_floor" and side > 0.0:
				vy = -1.0
			draw_set_transform(q + Vector2(0, 2), 0.0, Vector2(1, 0.4))
			draw_circle(Vector2.ZERO, sz * 0.32, Color(0.1, 0.09, 0.14, 0.24))
			draw_set_transform(q + Vector2(0, -sz * 0.42), rot, Vector2(fl, vy))
			if tx != null:
				draw_texture_rect(tx, Rect2(Vector2(-sz, -sz) * 0.5, Vector2(sz, sz)), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if texts.size() > 0:
				var pair: Array = texts[i % texts.size()]
				var t := String(pair[0 if side < 0.0 else 1])
				var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 26.0
				draw_line(q, q + Vector2(0, -70), INK, 9.0)
				draw_rect(Rect2(q + Vector2(-w * 0.5, -108), Vector2(w, 40)), Color("#fbf7ea"))
				draw_rect(Rect2(q + Vector2(-w * 0.5, -108), Vector2(w, 40)), INK, false, 4.0)
				draw_string(_font, q + Vector2(-w * 0.5 + 13, -80), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	if act in ["ears", "queue"]:
		var ph := C.tex("phone_tree")
		var m := _pos(_len(p) * 0.5, 0, p)
		if ph != null and m.distance_to(wp) < 1100.0:
			draw_texture_rect(ph, Rect2(m + Vector2(-90 + sin(_t * 9.0) * 2.0, -170), Vector2(180, 180)), false)


func _draw_crossing(p: Dictionary, cf: Dictionary, wp: Vector2, u0: float) -> void:
	var every := float(cf["every"])
	var bar := C.tex("crossing_bar")
	for i in range(maxi(1, int((u0 - 1300.0) / every)), int((u0 + 1300.0) / every) + 1):
		var on := _house >= 0.0 and _house_i == i
		var c := _pos(float(i) * every, 0, p)
		if c.distance_to(wp) > 1700.0:
			continue
		for k in range(-5, 6):
			var q := _pos(float(i) * every, float(k) * 150.0, p)
			draw_circle(q, 7.0, Color("#6d5b4a"))
		for s in [-1.0, 1.0]:
			var q := _pos(float(i) * every - 110.0, s * 260.0, p)
			if bar != null:
				draw_texture_rect(bar, Rect2(q + Vector2(-60, -118), Vector2(120, 120)), false)
			var ang := lerpf(-1.3, 0.0, clampf(_house * 5.0, 0.0, 1.0)) if on else -1.3
			draw_line(q + Vector2(0, -60), q + Vector2(0, -60) + Vector2.from_angle(ang if s < 0.0 else PI - ang) * 230.0, INK, 13.0)
			draw_dashed_line(q + Vector2(0, -60), q + Vector2(0, -60) + Vector2.from_angle(ang if s < 0.0 else PI - ang) * 230.0, Color("#f2c94c"), 8.0, 24.0)
		if on and _house > 0.4:
			var tx := C.tex("walking_house")
			var hp := _pos(float(i) * every, lerpf(-1500.0, 1500.0, (_house - 0.4) / 0.6), p)
			if tx != null:
				draw_texture_rect(tx, Rect2(hp + Vector2(-100, -180 + sin(_t * 16.0) * 4.0), Vector2(200, 200)), false)
