extends Node2D
## 街。最初の「受付の街」は、街全体が1本の長い受付台。遠くの場所の真ん中にも、小さな街が1つずつある(data/towns.json)。
## どの街でも、敵は入らず、体力が戻り、依頼を受けられる。

const SOFT := preload("res://scripts/systems/soft.gd")
const C := preload("res://scripts/systems/content.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const VIEW_PX := 2600.0
const MAIN_ID := "town_main"

const STATIONS := [
	{"id": "reception", "pos": [0, -84], "label": "受付に話す", "tex": "", "size": 0, "name": "受付"},
	{"id": "storage", "pos": [-330, -84], "label": "装備を預ける", "tex": "", "size": 0, "name": "引き出しの間借り"},
	{"id": "lost", "pos": [330, -84], "label": "お忘れ物の窓口", "tex": "lost_window", "size": 110, "name": "お忘れ物"},
	{"id": "weather", "pos": [-600, -84], "label": "天気を飲む", "tex": "weather_glasses", "size": 110, "name": "本日の天気"},
	{"id": "mirror", "pos": [600, -70], "label": "鏡の前に立つ", "tex": "town_mirror", "size": 140, "name": "鏡"},
	{"id": "daily", "pos": [-470, 190], "label": "本日のご用件", "tex": "quest_board", "size": 130, "name": "本日のご用件"},
	{"id": "bed", "pos": [470, 190], "label": "休む", "tex": "running_bed_1", "size": 140, "name": "休憩"},
	{"id": "market", "pos": [-800, 40], "label": "百貨店の昇降機に乗る", "tex": "lift_panel", "size": 150, "name": "市場のない百貨店", "stage": 8},
	{"id": "home", "pos": [800, 40], "label": "玄関に入る", "tex": "front_door", "size": 150, "name": "自分の家", "stage": 8},
	{"id": "maze", "pos": [-480, 420], "label": "引き出しをのぞく", "tex": "maze_drawer", "size": 140, "name": "引き出しの迷宮", "stage": 8},
	{"id": "flowers", "pos": [-770, 330], "label": "逆さの花畑を見る", "tex": "", "size": 0, "name": "逆さの花畑"},
	{"id": "job", "pos": [470, 370], "label": "職業を選ぶ", "tex": "job_rack", "size": 140, "name": "職業の棚", "stage": 8},
	{"id": "guild", "pos": [-250, 180], "label": "会の旗を見る", "tex": "guild_flag", "size": 150, "name": "会の旗", "stage": 9},
	{"id": "festival", "pos": [250, 190], "label": "祭りの札を見る", "tex": "fest_board", "size": 130, "name": "祭りの札", "stage": 9},
	{"id": "council", "pos": [-240, 420], "label": "献立会議をのぞく", "tex": "council_table", "size": 140, "name": "献立会議", "stage": 10},
	{"id": "arena", "pos": [240, 420], "label": "背比べの柱を見る", "tex": "arena_pillar", "size": 180, "name": "背比べの柱", "stage": 10},
	{"id": "door", "pos": [0, 500], "label": "扉を開ける", "tex": "door", "size": 140, "name": "扉"},
]
# 遠くの街の設備。4つ目は街ごとに違う(天気、鏡、お忘れ物)
const SMALL := {"reception": [0, -84], "storage": [-250, -84], "extra": [250, -70], "daily": [-540, 40], "bed": [540, 40]}
const DOOR_OFFSET := Vector2(0, 290)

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
	_add_counter(Vector2(0, -170), Vector2(1500, 70))
	for tw in list():
		_add_counter(center(tw) + Vector2(0, -170), Vector2(700, 70))


func _add_counter(at: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = size
	cs.shape = sh
	cs.position = at
	body.add_child(cs)
	add_child(body)


# ================ 場所の決まり
static func half() -> Vector2:
	var a: Array = C.cfg("town/half_size_px", [980, 520])
	return Vector2(float(a[0]), float(a[1]))


## 遠くの街(できているものだけ)
static func list() -> Array:
	return C.array("towns.json").filter(func(t: Dictionary) -> bool: return int(t.get("stage", 99)) <= C.stage())


static func center(tw: Dictionary) -> Vector2:
	var a: Array = tw.get("center", [0, 0])
	return Vector2(float(a[0]), float(a[1]))


static func small_half(tw: Dictionary) -> Vector2:
	var a: Array = tw.get("half", [760, 430])
	return Vector2(float(a[0]), float(a[1]))


static func by_id(id: String) -> Dictionary:
	return C.by_id("towns.json", id)


static func name_of(id: String) -> String:
	return "受付の街" if id == MAIN_ID else String(by_id(id).get("name", ""))


static func of_field(fid: String) -> Dictionary:
	for tw in list():
		if String(tw["field"]) == fid:
			return tw
	return {}


## その場所の街のid。街の外なら空
static func at(wp: Vector2, margin: float = 0.0) -> String:
	var h := half() + Vector2(margin, margin)
	if absf(wp.x) < h.x and absf(wp.y) < h.y:
		return MAIN_ID
	for tw in list():
		var d := wp - center(tw)
		var sh := small_half(tw) + Vector2(margin, margin)
		if absf(d.x) < sh.x and absf(d.y) < sh.y:
			return String(tw["id"])
	return ""


static func contains(wp: Vector2) -> bool:
	return at(wp) != ""


## 街に入った時や、倒れた後に立つ所
static func spawn_point(id: String) -> Vector2:
	return Vector2(0, 60) if id == MAIN_ID else center(by_id(id)) + Vector2(0, 90)


static func rects() -> Array[Rect2]:
	var out: Array[Rect2] = [Rect2(-half(), half() * 2.0)]
	for tw in list():
		out.append(Rect2(center(tw) - small_half(tw), small_half(tw) * 2.0))
	return out


static func stations_of(id: String) -> Array:
	if id == MAIN_ID:
		return STATIONS.filter(func(s: Dictionary) -> bool: return int(s.get("stage", 0)) <= C.stage())
	var tw := by_id(id)
	var out: Array = []
	for k in SMALL.keys():
		var sid: String = String(tw.get("extra", "weather")) if k == "extra" else k
		for s in STATIONS:
			if String(s["id"]) == sid:
				var c: Dictionary = s.duplicate()
				var p := center(tw) + Vector2(float(SMALL[k][0]), float(SMALL[k][1]))
				c["pos"] = [p.x, p.y]
				if sid == "reception":
					c["label"] = "%sに話す" % tw["keeper"]["name"]
					c["name"] = "窓口"
				out.append(c)
	return out


func nearest(wp: Vector2) -> Dictionary:
	var id := at(wp, 112.0)   # 端の設備には、街のすぐ外からも触れられる
	var best: Dictionary = {}
	if id == "":
		return best
	var bd := 112.0
	for s in stations_of(id):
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
	var wp: Vector2 = main.get_player_world_pos()
	visible = wp.length() < VIEW_PX or not _near(wp).is_empty()
	if visible:
		queue_redraw()


static func _near(wp: Vector2) -> Dictionary:
	for tw in list():
		if wp.distance_to(center(tw)) < VIEW_PX:
			return tw
	return {}


# ================ 絵
func _draw() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	if wp.length() < VIEW_PX:
		_draw_main()
	else:
		var tw := _near(wp)
		if not tw.is_empty():
			_draw_small(tw)


## 街の床: 石畳に街の色を掛け、金の線の敷物で縁を取る
func _floor(r: Rect2, col: Color, edge: Color) -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	draw_texture_rect(SOFT.ui("paving"), r, true, Color(col.lightened(0.12), 0.94))
	# 明かりの落ちた所と、奥の陰
	SOFT.blob(self, r.get_center() + Vector2(0, -60), r.size.x * 0.52, Color(1.0, 0.92, 0.70, 0.26), 0.62)
	draw_polygon(PackedVector2Array([r.position + Vector2(0, 190), r.position + Vector2(r.size.x, 190), r.position + Vector2(r.size.x, 330), r.position + Vector2(0, 330)]), PackedColorArray([Color(0.08, 0.06, 0.16, 0.34), Color(0.08, 0.06, 0.16, 0.34), Color(0.08, 0.06, 0.16, 0), Color(0.08, 0.06, 0.16, 0)]))
	var rug := SOFT.shared("rug")
	rug.modulate_color = edge.lightened(0.25)
	draw_style_box(rug, r)


## 受付台: 彫りのある木
func _counter(r: Rect2, col: Color) -> void:
	SOFT.blob(self, r.get_center() + Vector2(10, r.size.y * 0.62), r.size.x * 0.56, Color(0.07, 0.06, 0.16, 0.5), 0.10)
	var n := int(ceil(r.size.x / 400.0))
	for i in n:
		var w := minf(400.0, r.size.x - 400.0 * float(i))
		draw_texture_rect_region(SOFT.ui("counter"), Rect2(r.position + Vector2(400.0 * float(i), 0), Vector2(w, r.size.y)), Rect2(0, 0, w, 96), col.lightened(0.22))
	draw_rect(r, Color("#2a1c1c"), false, 3.0)


func _draw_small(tw: Dictionary) -> void:
	var ink := Color("#1d1a26")
	var c := center(tw)
	var h := small_half(tw)
	var edge := Color(String(tw["edge"]))
	var wall := Color(String(tw["wall"]))
	_floor(Rect2(c - h, h * 2.0), Color(String(tw["floor"])), edge)
	# 家並み。大きさと向きを少しずつ変える
	var shut: bool = hub.deep != null and hub.deep.words.sold("word_12")   # 「窓」を売ると、窓が壁になる
	var house := C.tex(String(tw["house"]) + ("_wall" if shut else ""))
	if house != null:
		for i in range(6):
			var x := -620.0 + float(i) * 248.0
			var s := 176.0 + float((i * 37) % 3) * 16.0
			var flip := -1.0 if i % 2 == 1 else 1.0
			draw_set_transform(c + Vector2(x, -238), 0.0, Vector2(flip, 1))
			draw_texture_rect(house, Rect2(-s * 0.5, -s * 0.92, s, s), false)
			if shut and int(_t / 3.0) % 6 == i:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				draw_string(_font, c + Vector2(x - 38, -300), "(話し声)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var keep := C.tex("npc_" + String(tw["keeper"]["id"]))
	if keep != null:
		draw_texture_rect(keep, Rect2(c + Vector2(-60, -296 + sin(_t * 1.4) * 1.5), Vector2(120, 120)), false)
	_counter(Rect2(c + Vector2(-350, -206), Vector2(700, 80)), wall)
	# 街の名前の看板
	var nm := String(tw["name"])
	var w := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 44.0
	draw_line(c + Vector2(-w * 0.4, 392), c + Vector2(-w * 0.4, 430), ink, 6.0)
	draw_line(c + Vector2(w * 0.4, 392), c + Vector2(w * 0.4, 430), ink, 6.0)
	SOFT.plate(self, c + Vector2(0, 373), nm, 24)
	_draw_stations(stations_of(String(tw["id"])))


func _draw_stations(sts: Array) -> void:
	var ink := Color("#1d1a26")
	for s in sts:
		var p := Vector2(float(s["pos"][0]), float(s["pos"][1]))
		var sz := float(s["size"])
		var tx := C.tex(String(s["tex"])) if String(s["tex"]) != "" else null
		if tx != null:
			var y := -sz * 0.93
			if String(s["id"]) in ["lost", "weather"]:
				y -= 70.0
			SOFT.blob(self, p + Vector2(sz * 0.05, y + sz * 0.90), sz * 0.60, Color(0.07, 0.06, 0.16, 0.5), 0.30)
			draw_texture_rect(tx, Rect2(p + Vector2(-sz * 0.5, y), Vector2(sz, sz)), false)
		var nm := String(s["name"])
		SOFT.plate(self, p + Vector2(0, 17), nm, 17)


func _draw_main() -> void:
	var ink := Color("#1d1a26")
	var h := half()
	# 床: 街の範囲を、縁取りのある敷物で示す
	_floor(Rect2(-h, h * 2.0), Color("#d9c8a2"), Color("#a5524c"))
	# 引き出しの壁
	var wall := C.tex("drawer_wall")
	if wall != null:
		for i in range(10):
			draw_texture_rect(wall, Rect2(Vector2(-750 + i * 150, -375), Vector2(150, 150)), false)
	# 倒れた前の自分が、受付台の後ろで働いている
	var ps: Array = ws.d["past_selves"]
	for i in range(ps.size()):
		var at_pos := past_self_pos(i) + Vector2(0, sin(_t * 1.3 + float(i)) * 2.0)
		LOOK.draw(self, at_pos, ps[i].get("look", {}), "idle", i % 2 == 1, 0.34, Color(0.92, 0.9, 0.95))
	var rec := C.tex("receptionist")
	if rec != null:
		draw_texture_rect(rec, Rect2(Vector2(-60, -290), Vector2(120, 120)), false)
	# 1本の長い受付台
	_counter(Rect2(-750, -206, 1500, 80), Color("#b57a50"))
	if hub.alice != null:
		hub.alice.draw_bed(self, Vector2(-770, 306), _t)
	_draw_stations(stations_of(MAIN_ID))
	if hub.fin != null:
		hub.fin.draw_town(self)
	if hub.again != null:
		hub.again.draw_town(self)
	# 録音した演奏を流している間の印
	if hub.playing_record():
		draw_string(_font, Vector2(-40, -310 - absf(sin(_t * 3.0)) * 8.0), "♪ ♪", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#a8434b"))
