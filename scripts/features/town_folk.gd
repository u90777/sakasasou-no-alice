extends Node2D
## 遠くの街に住む人たち。窓口の人は受付台の後ろにいるので、ここでは立ち話の相手だけを扱う。
## 話がある人の頭の上には、形の違う札を出す(色だけに頼らない)。座標は世界の座標。

const C := preload("res://scripts/systems/content.gd")
const TOWN := preload("res://scripts/features/town.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")

var hub: Node2D
var main: Node
var people: Array[Dictionary] = []
var _t: float = 0.0
var _remark_cd: float = 3.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	people.clear()
	for tw in TOWN.list():
		for f in tw["folks"]:
			var p := TOWN.center(tw) + Vector2(float(f["pos"][0]), float(f["pos"][1]))
			people.append({"id": String(f["id"]), "name": String(f["name"]), "town": String(tw["id"]), "pos": p, "home": p, "face": 1.0, "say": "", "say_t": 0.0, "quiet": 0.0, "lines": f["lines"], "i": 0})


func person(id: String) -> Dictionary:
	for p in people:
		if String(p["id"]) == id:
			return p
	return {}


## 街の8人、遠くの街の人、窓口の人の名前
static func display_name(id: String) -> String:
	var r := C.by_id("residents.json", id)
	if not r.is_empty():
		return String(r["name"])
	if id == "receptionist":
		return "受付係"
	for tw in C.array("towns.json"):
		if String(tw["keeper"]["id"]) == id:
			return String(tw["keeper"]["name"])
		for f in tw["folks"]:
			if String(f["id"]) == id:
				return String(f["name"])
	return ""


static func town_of(id: String) -> String:
	for tw in C.array("towns.json"):
		for f in tw["folks"]:
			if String(f["id"]) == id:
				return String(tw["id"])
	return TOWN.MAIN_ID


func next_line(p: Dictionary) -> String:
	var after: Dictionary = C.dict("config/stage9.json").get("after_lines", {})
	var id := String(p["id"])
	if hub != null and bool(hub.ws.d["answered"]) and after.has(id) and not hub.ws.d["heard9"].has(id):
		hub.ws.d["heard9"][id] = true
		return String(after[id])
	var now: String = hub.story.react(id) if hub != null else ""
	if now != "":
		return now
	var ls: Array = p["lines"]
	var s := String(ls[int(p["i"]) % ls.size()])
	p["i"] = int(p["i"]) + 1
	return s


func tick(delta: float) -> void:
	_t += delta
	var wp: Vector2 = main.get_player_world_pos()
	var near := false
	_remark_cd -= delta
	for p in people:
		var pos: Vector2 = p["pos"]
		if pos.distance_to(wp) > 1600.0:
			continue
		near = true
		p["say_t"] = maxf(0.0, float(p["say_t"]) - delta)
		p["quiet"] = maxf(0.0, float(p["quiet"]) - delta)
		p["pos"] = Vector2(p["home"]) + Vector2(sin(_t * 0.35 + float(hash(p["id"]) % 9)) * 26.0, 0)
		if absf(wp.x - pos.x) > 8.0 and pos.distance_to(wp) < 260.0:
			p["face"] = signf(wp.x - pos.x)
		if _remark_cd <= 0.0 and float(p["quiet"]) <= 0.0 and pos.distance_to(wp) < 170.0:
			_remark_cd = 6.0
			p["quiet"] = 25.0
			p["say"] = next_line(p)
			p["say_t"] = 4.5
	visible = near
	if near:
		queue_redraw()


func nearest(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := 100.0
	for p in people:
		var dd := wp.distance_to(p["pos"])
		if dd < bd:
			bd = dd
			best = {"key": "folk_" + String(p["id"]), "kind": "folk", "who": p["id"], "pos": p["pos"], "label": "%sと話す" % p["name"]}
	return best


func react_to_gesture(gid: String, wp: Vector2) -> void:
	for p in people:
		if Vector2(p["pos"]).distance_to(wp) > 230.0:
			continue
		p["say"] = "(同じ身ぶりを、少し遅れて返しました)"
		p["say_t"] = 3.4
		p["quiet"] = 8.0
		hub.quests.on_event("gesture", "%s:%s" % [p["id"], gid])


func _draw() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	for p in people:
		var pos: Vector2 = p["pos"]
		if pos.distance_to(wp) > 1600.0:
			continue
		PEOPLE.draw_person(self, String(p["id"]), pos, float(p["face"]), _t, 1)
		draw_mark(self, pos, hub.story.mark(String(p["id"]), hub.tales.mark(String(p["id"]), hub.book.mark_for(String(p["id"])))), _t)
		PEOPLE.draw_label(self, pos + Vector2(0, 24), "どなたか" if PEOPLE.nameless else String(p["name"]), 14, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.7))
		if float(p["say_t"]) > 0.0:
			PEOPLE.draw_label(self, pos + Vector2(0, -124), String(p["say"]), 17, Color("#1d1a26"), Color("#fbf7ea", 0.96), true)


## 話がある: 札に「話」 / 報告できる: 丸に「済」 / 頼まれている途中: 小さな「…」
static func draw_mark(ci: CanvasItem, pos: Vector2, mark: String, t: float) -> void:
	if mark == "":
		return
	var f := ThemeDB.fallback_font
	var ink := Color("#1d1a26")
	var c := pos + Vector2(0, -122 + sin(t * 2.4) * 3.0)
	match mark:
		"offer":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-17, -20), c + Vector2(17, -20), c + Vector2(17, 10), c + Vector2(0, 20), c + Vector2(-17, 10)]), Color("#fbf7ea"))
			ci.draw_polyline(PackedVector2Array([c + Vector2(-17, -20), c + Vector2(17, -20), c + Vector2(17, 10), c + Vector2(0, 20), c + Vector2(-17, 10), c + Vector2(-17, -20)]), ink, 3.0)
			ci.draw_string(f, c + Vector2(-10, 4), "話", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		"ready":
			ci.draw_circle(c, 20.0, Color("#ffe7a8"))
			ci.draw_arc(c, 20.0, 0.0, TAU, 24, ink, 3.0)
			ci.draw_string(f, c + Vector2(-10, 7), "済", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		"story":
			# 本編の相手。金の菱形に「!」
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -28), c + Vector2(22, -2), c + Vector2(0, 24), c + Vector2(-22, -2)]), Color("#ffd34d"))
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -28), c + Vector2(22, -2), c + Vector2(0, 24), c + Vector2(-22, -2), c + Vector2(0, -28)]), ink, 3.0)
			ci.draw_string(f, c + Vector2(-5, 9), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ink)
		"wait":
			for i in range(3):
				ci.draw_circle(c + Vector2(-10 + i * 10, 6), 4.0, Color("#fbf7ea"))
				ci.draw_arc(c + Vector2(-10 + i * 10, 6), 4.0, 0.0, TAU, 10, ink, 1.5)
