extends Node2D
## 段階9「余白と、正しい台所」をまとめる所。余白、台所、眠っている階段、会、競争、転職、祭り、実績。
## 数値と文は data/config/stage9.json。

const C := preload("res://scripts/systems/content.gd")
const ACHIEVE := preload("res://scripts/systems/achieve.gd")
const KITCHEN := preload("res://scripts/features/kitchen.gd")
const STAIRS := preload("res://scripts/features/sleep_stairs.gd")
const CIRCLE := preload("res://scripts/features/circle.gd")
const PAGES := preload("res://scripts/features/last_pages.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const CHUNK := preload("res://scripts/world/world_chunk.gd")

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var achieve: RefCounted
var kitchen: RefCounted
var stairs: Node2D
var circle: RefCounted
var pages: RefCounted
var _slow: float = 0.0
var _t: float = 0.0
var _last_pos: Vector2 = Vector2.INF
var _was_blank: bool = false
var _was_kitchen: bool = false
var _near_phone: float = 0.0
var _hp: int = 0
var _clean: bool = true
var _dust: int = -1
var _worker_say: Dictionary = {}      # { id, text, t }


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	achieve = ACHIEVE.new(hub)
	kitchen = KITCHEN.new(self)
	circle = CIRCLE.new(self)
	pages = PAGES.new(self)
	stairs = STAIRS.new()
	hub.add_child(stairs)
	stairs.setup(self)
	CHUNK.clear_rects = [hub.LIFE.ROOMS.area(), Rect2(KITCHEN.door_pos() - Vector2(320, 260), Vector2(640, 620))]
	if bool(ws.d["leaf"]):
		ps.set_meta("leaf", true)
	circle.refresh_perks()


## 音は、画面がそろってから止める
func after_start() -> void:
	if bool(ws.d["answered"]):
		kitchen.ring(false)


func tick(delta: float, blocked: bool) -> void:
	_t += delta
	if C.stage() < 9:
		return
	var wp: Vector2 = main.get_player_world_pos()
	kitchen.tick(delta)
	stairs.tick(delta)
	circle.tick(delta)
	_tick_walked(wp)
	_tick_court()
	_tick_dust()
	if not _worker_say.is_empty():
		_worker_say["t"] = float(_worker_say["t"]) - delta
		if float(_worker_say["t"]) <= 0.0:
			_worker_say = {}
	var bl: bool = main.layout.in_blank(wp)
	if bl != _was_blank:
		_was_blank = bl
		if bl:
			ws.d["marks9"]["blank"] = true
			main.hud.whisper(String(CIRCLE.cfg("blank")["enter"]), Color("#e7d2a8"), 4.5)
	if bl and not blocked:
		_keep_cups(wp)
	var kn: bool = kitchen.active()
	if _was_kitchen and not kn:
		AudioManager.play_ambient(String(GameData.get_field_def(hub.field_id).get("ambient_sound", "ambient_parlor_loop")))
	_was_kitchen = kn
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		_half_second(wp)
	queue_redraw()


func _half_second(wp: Vector2) -> void:
	if wp.length() > float(main.layout.radius_px) - 2400.0:
		ws.d["marks9"]["edge"] = true
	ws.d["marks9"]["depth"] = maxi(int(ws.d["marks9"].get("depth", 0)), int(ps.depth))
	if hub.life.signs_found() >= 12 and not ws.d["kills"].has("special_04"):
		ws.d["kills"]["special_04"] = 1
		hub.life.say_later("敵の図鑑に「見なかったもの」が載りました")
	circle.refresh_perks()
	# 台所に近いほど、電話の音も近い
	var k := 1.0 if kitchen.active() else clampf(1.0 - wp.distance_to(KITCHEN.door_pos()) / 9000.0, 0.0, 1.0) * 0.7
	if absf(k - _near_phone) > 0.02:
		_near_phone = k
		hub._apply_phone()
	for x in achieve.due():
		AudioManager.play_sfx("quest_done", 0.0, -4.0)
		hub.life.say_later("実績「%s」\n会の印が1つ増えました" % x["name"])


func _tick_walked(wp: Vector2) -> void:
	if _last_pos != Vector2.INF:
		var d := wp.distance_to(_last_pos)
		if d < 90.0:
			ws.d["walked"] = float(ws.d["walked"]) + d
	_last_pos = wp


## 「体力を減らさずに裁判長を倒す」
func _tick_court() -> void:
	var now := int(main.player.current_hp)
	if not hub.court.running:
		_clean = true
	elif now < _hp:
		_clean = false
	_hp = now


func on_court_won() -> void:
	if _clean:
		ws.d["marks9"]["clean_judge"] = true


## 「余り」を売っている間、ほこりは10ずつ受け取る。端数は取ってあり、次の10か、買い戻した時に受け取る
func _tick_dust() -> void:
	var sold: bool = hub.deep.words.sold("word_11")
	var now := int(ps.dust)
	if _dust >= 0 and sold and now > _dust:
		var got := now - _dust + int(ws.d["dust_hold"])
		ws.d["dust_hold"] = got % 10
		now = _dust + got - got % 10
		if now != int(ps.dust):
			ps.dust = now
			ps.state_changed.emit()
	elif not sold and int(ws.d["dust_hold"]) > 0:
		now += int(ws.d["dust_hold"])
		ws.d["dust_hold"] = 0
		ps.dust = now
		ps.state_changed.emit()
	_dust = now


# ---------------- 余白
func cups_near(wp: Vector2) -> Array:
	return hub.objects.items.filter(func(o: Dictionary) -> bool: return String(o.get("id", "")) == "right_cup" and Vector2(o["pos"]).distance_to(wp) < 1600.0)


## 「輪郭」は、普通のコップの周りに入れない。主人公がコップのそばにいる間は、手も出さない
func _keep_cups(wp: Vector2) -> void:
	var cups := cups_near(wp)
	if cups.is_empty():
		return
	var r := float(CIRCLE.cfg("blank")["cup_px"])
	for e in main.spawner.get_active_enemies():
		if not e.outlined:
			continue
		var p: Vector2 = hub.to_local(e.global_position)
		for o in cups:
			var c: Vector2 = o["pos"]
			if wp.distance_to(c) < r:
				e.apply_stun(0.25)
			if p.distance_to(c) < r:
				e.global_position = hub.to_global(c + (p - c + Vector2(0.01, 0)).normalized() * r)


## 取り替えられる素材。まだ会っていない敵の素材は出さない
func tradable() -> Array:
	return GameData.materials.filter(func(m: Dictionary) -> bool:
		return String(m["id"]) != "mat_special_03" and int(m.get("stage", 1)) <= C.stage() and int(ws.d["kills"].get(String(m.get("enemy", "")), 0)) > 0)


func trade_need(m: Dictionary) -> int:
	return int(CIRCLE.cfg("blank")["trade_need_big" if String(m["class"]) in ["rare", "boss", "special"] else "trade_need"])


func trade(id: String) -> bool:
	var m: Dictionary = GameData.materials_by_id.get(id, {})
	if m.is_empty() or not tradable().has(m) or not ps.consume_material("mat_special_03", trade_need(m)):
		return false
	ps.add_material(id, 1)
	ws.d["trades"] = int(ws.d["trades"]) + 1
	hub.save("trade")
	return true


# ---------------- 野に置く物、触れた時
func fixed_objects(wp: Vector2) -> Array:
	var out := []
	if C.stage() < 9:
		return out
	if KITCHEN.door_pos().distance_to(wp) < 5000.0:
		out.append({"key": "kitchen_door", "kind": "kitchen_door", "pos": KITCHEN.door_pos(), "tex": "right_door", "label": "扉を開ける", "size": 230.0})
	if stairs.pos().distance_to(wp) < 5000.0:
		out.append({"key": "big_stairs", "kind": "big_stairs", "pos": stairs.pos(), "tex": "big_stairs", "label": "眠っている階段", "size": 330.0})
	return out


## 余白の区画に置いてある、普通の物
func right_object(lm: Dictionary) -> Dictionary:
	var x: Dictionary = lm["right"]
	var o := {"key": "right_%s" % lm["key"], "id": x["id"], "pos": lm["world_pos"], "tex": x["id"], "label": x["label"], "size": float(x["size"])}
	if String(x["id"]) == "right_cup":
		o["kind"] = "fish"
		o["field"] = "blank"
	else:
		o["kind"] = "right_thing"
		o["look"] = x["look"]
	return o


func interact(o: Dictionary) -> bool:
	match String(o["kind"]):
		"right_thing":
			hub.dialogue.open("", "", o["look"])
		"big_stairs":
			stairs.ask()
		"st_out":
			stairs.leave()
		"resume":
			circle.read_resume(o)
		"worker":
			var l: Array = CIRCLE.cfg("hire")["greet"]
			_worker_say = {"id": o["id"], "text": String(l[randi() % l.size()]), "t": 3.6}
		"stall":
			circle.stall(String(o["id"]))
		_:
			return kitchen.interact(o)
	return true


func station(id: String) -> bool:
	match id:
		"guild":
			pages.guild()
		"festival":
			pages.fest()
		_:
			return false
	return true


func nearest(wp: Vector2) -> Dictionary:
	if C.stage() < 9:
		return {}
	if stairs.active():
		return stairs.nearest(wp)
	var best := {}
	if hub.town_id != hub.TOWN.MAIN_ID:
		return best
	var bd := 100.0
	for x in circle.workers():
		if wp.distance_to(x[1]) < bd:
			bd = wp.distance_to(x[1])
			best = {"key": "work_" + String(x[0]), "kind": "worker", "id": x[0], "pos": x[1], "label": "声をかける"}
	if circle.fest_on():
		for s in CIRCLE.cfg("fest")["stalls"]:
			var p := Vector2(float(s["pos"][0]), float(s["pos"][1]))
			if wp.distance_to(p) < bd:
				bd = wp.distance_to(p)
				best = {"key": "stall_" + String(s["id"]), "kind": "stall", "id": s["id"], "pos": p, "label": s["label"]}
	return best


# ---------------- 会話に足す選択肢
## 話しかけた時に、ここで引き受けたら true
func talk_first(id: String) -> bool:
	if C.stage() >= 9 and id == "beginner" and bool(ws.d["answered"]) and ws.d["met"].has("beginner") and int(ws.d["walks"]) == 0:
		circle.ask_walk(true)
		return true
	return false


func talk_options(id: String) -> Array:
	if C.stage() >= 9:
		if id == "beginner" and int(ws.d["walks"]) > 0:
			return [String(CIRCLE.cfg("walk")["again"])]
		if id == "thirteen" and ws.d["met"].has(id):
			return ["競争する"]
	return []


func talk_pick(what: String) -> bool:
	if what == "競争する":
		pages.race()
	elif what == String(CIRCLE.cfg("walk").get("again", "")):
		circle.begin_walk()
	else:
		return false
	return true


# ---------------- hub からの知らせ
func on_enemy_defeated() -> void:
	circle.on_kill()
	circle.on_race_kill()


func on_teleported() -> void:
	_last_pos = Vector2.INF
	circle.cancel()


func on_died() -> void:
	circle.cancel()


func targets() -> Array:
	return stairs.targets()


func busy() -> bool:
	return stairs.active() or circle.busy()


func music_k() -> float:
	return 0.0 if kitchen.active() else 1.0


## 電話の音の近さ(0〜1)
func phone_near() -> float:
	return _near_phone


func hint() -> String:
	var st: Dictionary = ws.d["story"]
	if C.stage() < 9:
		return ""
	if bool(ws.d["answered"]) and not st.has("after"):
		return "受付の街の、受付係に話す"
	if bool(ws.d["answered"]) and not st.has("listen"):
		return "受付の街の、初心者に話す"
	return ""


## ほかに進む所がない時の案内
func last_hint() -> String:
	return "アイロンの雪原の、真ん中にある扉を開ける(6時のほうの、いちばん遠く)" if C.stage() >= 9 and not ws.d["story"].has("kitchen") else ""


func tracker_lines() -> Array:
	return stairs.tracker() + circle.tracker()


# ---------------- 絵
func _draw() -> void:
	if C.stage() < 9:
		return
	var wp: Vector2 = main.get_player_world_pos()
	var ink := Color("#1d1a26")
	if not circle.walk.is_empty():
		var w: Dictionary = circle.walk
		PEOPLE.draw_person(self, "beginner", w["pos"], float(w["face"]), _t, 1)
		if float(w["say_t"]) > 0.0:
			PEOPLE.draw_label(self, Vector2(w["pos"]) + Vector2(0, -112), String(w["say"]), 18, ink, Color("#fbf7ea", 0.96), true)
	if not circle.race.is_empty():
		var r: Dictionary = circle.race
		if String(r["kind"]) == "run":
			var g: Vector2 = r["goal"]
			draw_line(g + Vector2(-150, 0), g + Vector2(230, 0), Color("#fbf7ea"), 10.0)
			draw_line(g + Vector2(-150, 0), g + Vector2(-150, -150), ink, 7.0)
			draw_colored_polygon(PackedVector2Array([g + Vector2(-150, -150), g + Vector2(-66, -122), g + Vector2(-150, -94)]), Color("#d6b25e"))
		PEOPLE.draw_person(self, "thirteen", r["pos"], 1.0, _t, 1)
		PEOPLE.draw_label(self, Vector2(r["pos"]) + Vector2(0, 24), "十三番 Lv.%d" % circle.rival_level(), 14, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.7))
	for q in circle.helpers:
		var face := signf(Vector2(q["to"]).x - Vector2(q["pos"]).x + 0.01) if float(q["hit"]) > 0.0 else 1.0
		PEOPLE.draw_person(self, String(q["id"]), q["pos"], face, _t, 1, 0.38)
		if float(q["hit"]) > 0.0:
			draw_arc(Vector2(q["pos"]) + Vector2(face * 26.0, -34), 40.0, -0.9 if face > 0 else PI - 0.9, 0.9 if face > 0 else PI + 0.9, 12, circle.color().lightened(0.4), 6.0)
	if wp.length() < 2600.0:
		_draw_workers()


func _draw_workers() -> void:
	for x in circle.workers():
		var tx := C.tex(hub.LIFE.PAGES.enemy_tex(String(x[0])))
		var p: Vector2 = x[1]
		if tx != null:
			draw_texture_rect(tx, Rect2(p + Vector2(-34, -66 + sin(_t * 1.6 + p.y) * 2.0), Vector2(68, 68)), false)
		PEOPLE.draw_label(self, p + Vector2(0, 8), CIRCLE.job_of(String(x[0])), 12, Color("#1d1a26"), Color("#fbf7ea", 0.92))
		if String(_worker_say.get("id", "")) == String(x[0]):
			PEOPLE.draw_label(self, p + Vector2(0, -78), String(_worker_say["text"]), 16, Color("#1d1a26"), Color("#fbf7ea", 0.96), true)


## 会の印
static func draw_crest(ci: CanvasItem, at: Vector2, size: float, col: Color, crest: String) -> void:
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.5, -0.5) * size, at + Vector2(0.5, -0.5) * size, at + Vector2(0.5, 0.35) * size, at + Vector2(0, 0.6) * size, at + Vector2(-0.5, 0.35) * size]), col)
	ci.draw_polyline(PackedVector2Array([at + Vector2(-0.5, -0.5) * size, at + Vector2(0.5, -0.5) * size, at + Vector2(0.5, 0.35) * size, at + Vector2(0, 0.6) * size, at + Vector2(-0.5, 0.35) * size, at + Vector2(-0.5, -0.5) * size]), Color("#1d1a26"), maxf(2.0, size * 0.05))
	var tx := C.tex(crest)
	if tx != null:
		ci.draw_texture_rect(tx, Rect2(at + Vector2(-0.38, -0.42) * size, Vector2(size, size) * 0.76), false)


## 街の絵の上に足す物(town から呼ばれる)
func draw_town(ci: Node2D) -> void:
	if C.stage() < 9:
		return
	var ink := Color("#1d1a26")
	if circle.founded():
		draw_crest(ci, Vector2(-243, 78), 58.0, circle.color(), String(circle.guild()["crest"]))
		PEOPLE.draw_label(ci, Vector2(-250, 218), String(circle.guild()["name"]), 14, ink, Color("#ffe7a8", 0.95))
		if circle.guild()["gifts"].size() > 0:
			ci.draw_circle(Vector2(-200, 60), 13.0, Color("#ffe7a8"))
			ci.draw_arc(Vector2(-200, 60), 13.0, 0.0, TAU, 18, ink, 2.5)
			ci.draw_string(ThemeDB.fallback_font, Vector2(-205, 67), str(circle.guild()["gifts"].size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	if not circle.fest_on():
		return
	var cols: Array = circle.theme()[1]
	var lamp := C.tex("fest_lantern")
	var n := clampi(int(ws.d["fest"]["lamps"]) + 6, 6, 40)
	for row in range(2):
		var y := -60.0 if row == 0 else 330.0
		var last := Vector2(-940, y)
		for i in range(1, 13):
			var q := Vector2(-940.0 + 156.7 * float(i), y + 34.0 * sin(PI * float(i % 4) / 4.0))
			ci.draw_line(last, q, ink, 2.5)
			last = q
	for i in range(n):
		var row := i % 2
		var x := -900.0 + 1800.0 * (float(i / 2) + 0.5) / float(maxi(1, (n + 1) / 2))
		var u := fposmod((x + 940.0) / 156.7, 4.0)
		var at := Vector2(x, (-60.0 if row == 0 else 330.0) + 34.0 * sin(PI * u / 4.0) + 4.0)
		var c := Color(String(cols[i % cols.size()]))
		if lamp != null:
			ci.draw_set_transform(at, sin(_t * 1.3 + x) * 0.07, Vector2.ONE)
			ci.draw_texture_rect(lamp, Rect2(-21, 0, 42, 42), false, c)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for s in CIRCLE.cfg("fest")["stalls"]:
		var p := Vector2(float(s["pos"][0]), float(s["pos"][1]))
		var tx := C.tex(String(s["tex"]))
		if tx != null:
			ci.draw_texture_rect(tx, Rect2(p + Vector2(-75, -140), Vector2(150, 150)), false)
		PEOPLE.draw_label(ci, p + Vector2(0, 16), String(s["name"]), 14, ink, Color("#fbf7ea", 0.95))
	PEOPLE.draw_label(ci, Vector2(0, -330), String(circle.theme()[0]), 24, ink, Color("#ffe7a8", 0.95))
