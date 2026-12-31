extends Node2D
## 街の8人。時間帯で居場所が変わり、少し歩き回り、通りがかりに一言話す。
## 野でも、ときどき他のプレイヤー役として戦っている(見た目だけで、敵も戦利品も取らない)。

const C := preload("res://scripts/systems/content.gd")
const SOFT := preload("res://scripts/systems/soft.gd")
static var _bubble: StyleBoxFlat
const HEAR_KILLS := 12                 # 敵をこの数だけ倒すたびに、物語2章の話を1人分聞ける

var hub: Node2D
var main: Node
var ws: RefCounted
var people: Array[Dictionary] = []
var adventurer: Dictionary = {}
var away: Dictionary = {}              # 街にいない人(並んで歩いている間)
static var nameless: bool = false       # 「名前」を売っている間、名札が変わる
var _adv_timer: float = 50.0
var _t: float = 0.0
var _remark_cd: float = 4.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	people.clear()
	for r in C.array("residents.json"):
		var id := String(r["id"])
		var home := spot(id, int(ws.d["part"]))
		people.append({"id": id, "name": String(r["name"]), "pos": home, "home": home, "target": home, "wait": randf() * 4.0, "face": 1.0, "say": "", "say_t": 0.0, "quiet": 0.0, "row": r})


static func spot(id: String, part: int) -> Vector2:
	var sch: Array = C.dict("config/town_people.json").get("schedule", {}).get(id, [[0, 200]])
	var a: Array = sch[part % sch.size()]
	return Vector2(float(a[0]), float(a[1]))


func person(id: String) -> Dictionary:
	for p in people:
		if String(p["id"]) == id:
			return p
	return {}


func on_part_changed() -> void:
	for p in people:
		p["home"] = spot(String(p["id"]), int(ws.d["part"]))
		p["target"] = p["home"]


func in_party(id: String) -> bool:
	return ws.d["party"].has(id) or away.has(id)


func say(p: Dictionary, text: String, sec: float = 4.0) -> void:
	p["say"] = text
	p["say_t"] = sec


func tick(delta: float) -> void:
	_t += delta
	var wp: Vector2 = main.get_player_world_pos()
	_tick_adventurer(delta, wp)
	visible = wp.length() < 2600.0 or not adventurer.is_empty()
	if not visible:
		return
	_remark_cd -= delta
	var gather: bool = hub.is_performing() and wp.length() < 1200.0
	for p in people:
		p["say_t"] = maxf(0.0, float(p["say_t"]) - delta)
		p["quiet"] = maxf(0.0, float(p["quiet"]) - delta)
		var pos: Vector2 = p["pos"]
		var tgt: Vector2 = p["target"]
		if gather and pos.distance_to(wp) < 760.0:
			# 演奏を聞きに集まる
			var i := people.find(p)
			tgt = wp + Vector2.from_angle(TAU * float(i) / 8.0) * 130.0
			if pos.distance_to(tgt) < 14.0 and float(p["quiet"]) <= 0.0:
				p["quiet"] = 12.0
				var ls: Array = C.dict("config/town_people.json").get("listen", ["…"])
				say(p, String(ls[randi() % ls.size()]), 3.0)
		if pos.distance_to(tgt) > 6.0:
			var v := (tgt - pos).normalized() * (95.0 if String(p["id"]) != "beginner" else 80.0)
			p["pos"] = pos + v * delta
			if absf(v.x) > 4.0:
				p["face"] = signf(v.x)
		else:
			p["wait"] = float(p["wait"]) - delta
			if float(p["wait"]) <= 0.0:
				p["wait"] = randf_range(2.5, 6.0)
				p["target"] = Vector2(p["home"]) + Vector2(randf_range(-70, 70), randf_range(-26, 26))
		if _remark_cd <= 0.0 and float(p["quiet"]) <= 0.0 and not in_party(String(p["id"])) and pos.distance_to(wp) < 150.0 and not gather:
			_remark_cd = 6.0
			p["quiet"] = 25.0
			say(p, next_line(String(p["id"])), 4.5)
	queue_redraw()


func _lines_of(id: String) -> Dictionary:
	var out := {}
	for l in C.by_id("residents.json", id).get("lines", []):
		out[String(l["when"])] = String(l["text"])
	return out


## ふだんの一言。同じ文は続けて出さない。
func next_line(id: String) -> String:
	var ls := _lines_of(id)
	var pool: Array[String] = [ls.get("ふだん1", ""), ls.get("ふだん2", "")]
	var extra: Dictionary = C.dict("config/town_people.json").get("bond", {}).get(id, {})
	for k in extra.keys():
		if ws.bond_level(id) >= int(k):
			pool.append(String(extra[k]))
	if ls.has("絆5か、物語4章の終わり") and ((ws.bond_level(id) >= 5 and ws.d["bond_seen"].has(id + "_5")) or ws.d["heard4"].size() >= 8):
		pool.append(ls["絆5か、物語4章の終わり"])
	if hub.fin != null and hub.fin.circle.fest_on():
		pool.append_array(C.dict("config/stage9.json")["fest"]["remark"])
	var last := String(ws.d["last_line"].get(id, ""))
	pool = pool.filter(func(x: String) -> bool: return x != "" and x != last)
	var pick: String = pool[randi() % pool.size()] if pool.size() > 0 else last
	ws.d["last_line"][id] = pick
	return pick


## 物語2章の話を、いま聞けるか。時間帯が変わるか、敵を決まった数だけ倒すたびに1人ずつ。先に倒した分もたまる
func can_hear() -> bool:
	return int(ws.d["chapter2_part"]) != hub.part_serial() or hear_left() <= 0


func hear_left() -> int:
	return maxi(0, int(ws.d["heard_kills"]) + HEAR_KILLS - int(main.kill_count))


## 話しかけた時の言葉。初対面 → 絆の新しい会話 → 物語2章 → ふだん
func talk_lines(id: String) -> Array:
	var ls := _lines_of(id)
	if not ws.d["met"].has(id):
		ws.d["met"][id] = true
		return [ls.get("初めて会う", "")]
	var extra: Dictionary = C.dict("config/town_people.json").get("bond", {}).get(id, {})
	for lv in range(2, ws.bond_level(id) + 1):
		var key := "%s_%d" % [id, lv]
		if ws.d["bond_seen"].has(key):
			continue
		var t := String(ls.get("絆5か、物語4章の終わり", "")) if lv == 5 else String(extra.get(str(lv), ""))
		if t != "":
			ws.d["bond_seen"][key] = true
			return [t]
	if ws.d["story"].has("chapter1") and not ws.d["heard"].has(id) and can_hear():
		ws.d["heard"][id] = true
		if int(ws.d["chapter2_part"]) == hub.part_serial():
			ws.d["heard_kills"] = int(ws.d["heard_kills"]) + HEAR_KILLS
		ws.d["chapter2_part"] = hub.part_serial()
		return [ls.get("物語2章", "")]
	# 物語4章の後と、電話に出た後に、1度ずつ話す
	if ws.d["story"].has("chapter4") and not ws.d["heard4"].has(id) and ls.has("物語4章"):
		ws.d["heard4"][id] = true
		return [ls["物語4章"]]
	var after: Dictionary = C.dict("config/stage9.json").get("after_lines", {})
	if bool(ws.d["answered"]) and after.has(id) and not ws.d["heard9"].has(id):
		ws.d["heard9"][id] = true
		return [String(after[id])]
	return [next_line(id)]


func nearest(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := 96.0
	if wp.length() < 2600.0:
		for p in people:
			var at := where(p)
			var dd := wp.distance_to(at) + (40.0 if in_party(String(p["id"])) else 0.0)
			if dd < bd:
				bd = dd
				best = {"key": "talk_" + String(p["id"]), "kind": "talk", "who": p["id"], "pos": at, "label": "%sと話す" % p["name"]}
	return best


## 今いる所。狩りに誘っている間は、仲間としている所
func where(p: Dictionary) -> Vector2:
	for c in hub.companions:
		if c.who == String(p["id"]):
			return c.position
	return p["pos"]


func react_to_gesture(gid: String, wp: Vector2) -> void:
	var tp := C.dict("config/town_people.json")
	var part: String = hub.part_name()
	for p in people:
		if where(p).distance_to(wp) > 230.0:
			continue
		if in_party(String(p["id"])):
			hub.quests.on_event("gesture", "%s:%s" % [p["id"], gid])
			continue
		var rs: Array = tp.get("gesture_reply", {}).get(part, ["手を振り返しました"])
		say(p, "(%s)" % rs[(people.find(p) + randi()) % rs.size()], 3.4)
		p["quiet"] = 8.0
		p["face"] = signf(wp.x - Vector2(p["pos"]).x + 0.01)
		hub.quests.on_event("gesture", "%s:%s" % [p["id"], gid])


# ---------------- 野で戦う他のプレイヤー役
func _tick_adventurer(delta: float, wp: Vector2) -> void:
	if adventurer.is_empty():
		_adv_timer -= delta
		if _adv_timer <= 0.0:
			_adv_timer = randf_range(110.0, 190.0)
			if not hub.in_town and not hub.is_busy():
				start_adventurer(wp)
		return
	adventurer["life"] = float(adventurer["life"]) - delta
	adventurer["swing"] = fposmod(float(adventurer["swing"]) + delta, 0.9)
	var p: Vector2 = adventurer["pos"]
	if not adventurer["said"] and p.distance_to(wp) < 260.0:
		adventurer["said"] = true
		var ls: Array = C.dict("config/town_people.json").get("adventurer", ["…"])
		adventurer["say"] = String(ls[randi() % ls.size()])
		adventurer["say_t"] = 5.0
		adventurer["life"] = minf(float(adventurer["life"]), 9.0)
	adventurer["say_t"] = maxf(0.0, float(adventurer.get("say_t", 0.0)) - delta)
	if float(adventurer["life"]) <= 0.0 or p.distance_to(wp) > 1700.0:
		adventurer = {}


func start_adventurer(wp: Vector2) -> void:
	var list := people.filter(func(p: Dictionary) -> bool: return not in_party(String(p["id"])) and String(p["id"]) != "beginner")
	if list.is_empty():
		return
	var who: Dictionary = list[randi() % list.size()]
	var fid: String = hub.objects.field_at(wp)
	var es: Array = GameData.enemies_by_field.get(fid, [])
	var tx := "bathtub"
	if es.size() > 0:
		tx = String(C.move(String(es[0]["id"])).get("texture", {"parlor": "bathtub", "seabed": "umbrella"}.get(fid, "bathtub")))
	var vp := wp + Vector2.from_angle(randf() * TAU) * 520.0
	adventurer = {"id": who["id"], "name": who["name"], "pos": vp, "life": 40.0, "swing": 0.0, "said": false, "say": "", "say_t": 0.0, "enemy": tx}


func _draw() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	if wp.length() < 2600.0:
		var sorted := people.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)
		for p in sorted:
			if not in_party(String(p["id"])):
				draw_person(self, String(p["id"]), p["pos"], float(p["face"]), _t, ws.bond_level(String(p["id"])))
		for p in sorted:
			if not in_party(String(p["id"])):
				if ws.d["met"].has(String(p["id"])):
					hub.FOLK.draw_mark(self, p["pos"], hub.book.mark_for(String(p["id"])), _t)
				_name_and_bubble(p)
	if not adventurer.is_empty():
		var a: Vector2 = adventurer["pos"]
		var sw: float = float(adventurer["swing"])
		var et := C.tex(String(adventurer["enemy"]))
		if et != null:
			var kick := 14.0 if sw < 0.15 else 0.0
			draw_texture_rect(et, Rect2(a + Vector2(38 + kick, -84), Vector2(92, 92)), false, Color(1, 1, 1, 0.8))
		draw_person(self, String(adventurer["id"]), a + Vector2(10.0 if sw < 0.15 else 0.0, 0), 1.0, _t, 1)
		if sw < 0.18:
			draw_arc(a + Vector2(30, -34), 44.0, -0.9, 0.9, 12, Color("#fff4d8"), 6.0)
		_name_and_bubble(adventurer)


static func draw_person(ci: CanvasItem, id: String, pos: Vector2, face: float, t: float, bond: int, k: float = 0.42, mod: Color = Color.WHITE) -> void:
	var tx := C.tex("npc_" + id)
	ci.draw_set_transform(pos + Vector2(0, 4), 0.0, Vector2(1, 0.4))
	ci.draw_circle(Vector2.ZERO, 24.0, Color(0.1, 0.09, 0.14, 0.28))
	ci.draw_set_transform(pos + Vector2(0, sin(t * 2.2 + float(hash(id) % 7)) * 1.5), 0.0, Vector2(k * face, k))
	if tx != null:
		ci.draw_texture(tx, Vector2(-128, -236), mod)
	if bond >= 3 and id in ["nemu", "kado", "yoru"]:
		# 絆3からは、おそろいの明かり色のひもを付ける
		ci.draw_line(Vector2(-34, -120), Vector2(34, -120), Color("#ffe7a8"), 14.0)
		ci.draw_line(Vector2(20, -120), Vector2(34, -76), Color("#ffe7a8"), 11.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _name_and_bubble(p: Dictionary) -> void:
	draw_label(self, Vector2(p["pos"]) + Vector2(0, 24), "どなたか" if nameless else String(p["name"]), 14, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.7))
	if float(p["say_t"]) > 0.0 and String(p["say"]) != "":
		draw_label(self, Vector2(p["pos"]) + Vector2(0, -112), String(p["say"]), 17, Color("#1d1a26"), Color("#fbf7ea", 0.96), true)


static func draw_label(ci: CanvasItem, at: Vector2, text: String, size: int, col: Color, bg: Color, border: bool = false) -> void:
	var f := ThemeDB.fallback_font
	var lines: Array[String] = []
	var rest := text
	while rest.length() > 22:
		lines.append(rest.substr(0, 22))
		rest = rest.substr(22)
	lines.append(rest)
	var w := 0.0
	for l in lines:
		w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var lh := float(size) * 1.35
	var h := lh * float(lines.size())
	var r := Rect2(at.x - w * 0.5 - 8, at.y - h - 4 if border else at.y - 4, w + 16, h + 8)
	if _bubble == null:
		# 話し言葉は、角の丸い紙。名前は、金の縁の札
		_bubble = StyleBoxFlat.new()
		_bubble.set_corner_radius_all(11)
		_bubble.set_border_width_all(2)
		_bubble.border_color = Color("#8a6a3c")
		_bubble.shadow_color = Color(0.05, 0.04, 0.1, 0.35)
		_bubble.shadow_size = 5
		_bubble.shadow_offset = Vector2(0, 3)
	if border:
		_bubble.bg_color = bg
		ci.draw_style_box(_bubble, r.grow_individual(3, 1, 3, 1))
	else:
		ci.draw_style_box(SOFT.shared("card"), r.grow_individual(2, -1, 2, -1))
	for i in range(lines.size()):
		ci.draw_string(f, Vector2(at.x - w * 0.5, r.position.y + 4 + lh * float(i) + float(size)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
