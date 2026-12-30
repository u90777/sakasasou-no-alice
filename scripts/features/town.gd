extends Node2D
## 受付の街。街全体が1本の長い受付台で、住人は引き出しに住む。敵は入らず、体力が戻る。

const C := preload("res://scripts/systems/content.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")

const STATIONS := [
	{"id": "reception", "pos": [0, -84], "label": "受付に話す", "tex": "", "size": 0, "name": "受付"},
	{"id": "storage", "pos": [-330, -84], "label": "装備を預ける", "tex": "", "size": 0, "name": "引き出しの間借り"},
	{"id": "lost", "pos": [330, -84], "label": "お忘れ物の窓口", "tex": "lost_window", "size": 110, "name": "お忘れ物"},
	{"id": "weather", "pos": [-600, -84], "label": "天気を飲む", "tex": "weather_glasses", "size": 110, "name": "本日の天気"},
	{"id": "mirror", "pos": [600, -70], "label": "鏡の前に立つ", "tex": "town_mirror", "size": 140, "name": "鏡"},
	{"id": "daily", "pos": [-470, 190], "label": "本日のご用件", "tex": "quest_board", "size": 130, "name": "本日のご用件"},
	{"id": "bed", "pos": [470, 190], "label": "休む", "tex": "running_bed_1", "size": 140, "name": "休憩"},
	{"id": "door", "pos": [0, 500], "label": "扉を開ける", "tex": "door", "size": 140, "name": "扉"},
]

var hub: Node2D
var main: Node
var ws: RefCounted
var _font: Font
var _t: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	_font = ThemeDB.fallback_font
	var body := StaticBody2D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(1500, 70)
	cs.shape = sh
	cs.position = Vector2(0, -170)
	body.add_child(cs)
	add_child(body)


static func half() -> Vector2:
	var a: Array = C.cfg("town/half_size_px", [980, 520])
	return Vector2(float(a[0]), float(a[1]))


static func contains(wp: Vector2) -> bool:
	var h := half()
	return absf(wp.x) < h.x and absf(wp.y) < h.y


func nearest(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := 112.0
	for s in STATIONS:
		var p := Vector2(float(s["pos"][0]), float(s["pos"][1]))
		var dd := wp.distance_to(p)
		if dd < bd:
			bd = dd
			best = {"key": "town_" + String(s["id"]), "kind": "town", "station": s["id"], "pos": p, "label": s["label"]}
	return best


func past_self_pos(i: int) -> Vector2:
	return Vector2(-690.0 + float(i % 10) * 152.0 + (0.0 if i < 10 else 76.0), -196.0)


func tick(delta: float) -> void:
	_t += delta
	visible = main.get_player_world_pos().length() < 2600.0
	if visible:
		queue_redraw()


func _draw() -> void:
	var ink := Color("#1d1a26")
	var h := half()
	# 床: 街の範囲を、縁取りのある敷物で示す
	draw_rect(Rect2(-h, h * 2.0), Color("#e9dcc0", 0.55))
	draw_rect(Rect2(-h, h * 2.0), Color("#8c5a4a"), false, 8.0)
	draw_rect(Rect2(-h + Vector2(16, 16), h * 2.0 - Vector2(32, 32)), Color("#d6b25e"), false, 3.0)
	# 引き出しの壁
	var wall := C.tex("drawer_wall")
	if wall != null:
		for i in range(10):
			draw_texture_rect(wall, Rect2(Vector2(-750 + i * 150, -375), Vector2(150, 150)), false)
	# 倒れた前の自分が、受付台の後ろで働いている
	var ps: Array = ws.d["past_selves"]
	for i in range(ps.size()):
		var at := past_self_pos(i) + Vector2(0, sin(_t * 1.3 + float(i)) * 2.0)
		LOOK.draw(self, at, ps[i].get("look", {}), "idle", i % 2 == 1, 0.34, Color(0.92, 0.9, 0.95))
	var rec := C.tex("receptionist")
	if rec != null:
		draw_texture_rect(rec, Rect2(Vector2(-60, -290), Vector2(120, 120)), false)
	# 1本の長い受付台
	draw_rect(Rect2(-750, -200, 1500, 74), Color("#8c5f45"))
	draw_rect(Rect2(-750, -206, 1500, 20), Color("#b98a5e"))
	draw_rect(Rect2(-750, -206, 1500, 80), ink, false, 4.0)
	for i in range(15):
		draw_line(Vector2(-700 + i * 100, -184), Vector2(-700 + i * 100, -128), Color("#6d4a3a"), 3.0)
	for s in STATIONS:
		var p := Vector2(float(s["pos"][0]), float(s["pos"][1]))
		var sz := float(s["size"])
		var tx := C.tex(String(s["tex"])) if String(s["tex"]) != "" else null
		if tx != null:
			var y := -sz * 0.93
			if String(s["id"]) in ["lost", "weather"]:
				y -= 70.0
			draw_texture_rect(tx, Rect2(p + Vector2(-sz * 0.5, y), Vector2(sz, sz)), false)
		var nm := String(s["name"])
		var w := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18.0
		var ly := p.y + 22.0
		draw_rect(Rect2(p.x - w * 0.5, ly - 18, w, 25), Color("#fbf7ea"))
		draw_rect(Rect2(p.x - w * 0.5, ly - 18, w, 25), ink, false, 2.0)
		draw_string(_font, Vector2(p.x - w * 0.5 + 9, ly), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	# 録音した演奏を流している間の印
	if hub.playing_record():
		draw_string(_font, Vector2(-40, -310 - absf(sin(_t * 3.0)) * 8.0), "♪ ♪", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#a8434b"))
