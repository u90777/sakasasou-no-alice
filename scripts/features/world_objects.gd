extends Node2D
## 野に置いてある、触れる物。扉、お忘れ物、貼り紙、照明のスイッチ、鳴っている電話、郵便受け、縫い目、座席、宝箱。
## 場所は世界の種から決まるので、同じ場所には同じ物がある。座標はすべて世界の座標。

const C := preload("res://scripts/systems/content.gd")
const VIEW := 3
const REACH := 118.0

var hub: Node2D
var main: Node
var ws: RefCounted
var items: Array[Dictionary] = []          # 近くにある物
var temporary: Array[Dictionary] = []      # 出来事で出た物 { ..., life }
var glow: float = 0.0                       # 放送14の間、物が光る
var _center: Vector2i = Vector2i(999999, 999999)
var _lost_spots: Dictionary = {}
var _bell: float = 0.0
var _t: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws


# ---------------- 場所の決まり
func every(kind: String) -> int:
	return maxi(1, int(C.num("objects_every_chunks/" + kind, 6)))


func _spot(cx: int, cy: int, salt: int) -> Vector2:
	var rng: RandomNumberGenerator = main.layout.make_chunk_rng(cx, cy, salt)
	return Vector2((float(cx) + rng.randf_range(0.2, 0.8)) * 1024.0, (float(cy) + rng.randf_range(0.2, 0.8)) * 1024.0)


func field_at(p: Vector2) -> String:
	return String(main.layout.sample_field(p)["primary"])


func object_in_chunk(cx: int, cy: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mid := Vector2((float(cx) + 0.5) * 1024.0, (float(cy) + 0.5) * 1024.0)
	if hub.is_reserved_world(mid, 200.0):
		return out
	var fid := field_at(mid)
	if fid == "blank":
		return out   # 余白には、普通の物だけ
	var h: int = main.layout.hash_coords(cx, cy, 6006)
	var by_field := {"receiver": ["phone", "phone_tree", "電話に出る", 150.0], "mail": ["mailbox", "great_mailbox", "郵便受けに入る", 170.0], "sewn": ["seam", "", "縫い目をほどく", 90.0], "desert": ["seat", "train_seat", "座る", 120.0], "parlor": ["switch", "lamp_switch", "照明を切り替える", 120.0]}
	if by_field.has(fid):
		var b: Array = by_field[fid]
		if h % every(b[0]) == 0:
			out.append({"key": "%s_%d_%d" % [b[0], cx, cy], "kind": b[0], "pos": _spot(cx, cy, 611), "tex": b[1], "label": b[2], "size": b[3]})
	if (h / 97) % every("notice") == 0 and fid != "":
		out.append({"key": "notice_%d_%d" % [cx, cy], "kind": "notice", "pos": _spot(cx, cy, 612), "tex": "notice_paper", "label": "貼り紙を読む", "size": 88.0})
	out.append_array(hub.life.objects_in_chunk(cx, cy, fid, mid))
	return out


## 扉: 目印の3つに1つと、大きな場所の中心にある
func door_for_landmark(lm: Dictionary) -> Dictionary:
	var c: Vector2i = lm["chunk"]
	if main.layout.hash_coords(c.x, c.y, 303) % maxi(1, int(C.num("door/every_landmarks", 3))) != 0:
		return {}
	return {"key": "door_%s" % lm["key"], "kind": "door", "pos": Vector2(lm["world_pos"]) + Vector2(170, 90), "tex": "door", "label": "扉を開ける", "size": 130.0, "name": String(lm["name"])}


func _sphere_doors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in main.layout.get_spheres():
		var n := int(s["sphere"])
		if n <= 1:
			continue
		var p := _door_spot(s)
		out.append({"key": "door_s%d" % n, "kind": "door", "pos": p, "tex": "door", "label": "扉を開ける", "size": 150.0, "name": _door_name(field_at(Vector2(s["center"])), s), "sphere": n})
	return out


## 遠くの場所の真ん中にある扉は、最初から開いている(歩いて探さなくても遠出できる)
func open_far_doors() -> void:
	if not bool(C.cfg("door/far_open_from_start", true)):
		return
	var active := GameData.get_active_field_ids()
	for s in main.layout.get_spheres():
		if int(s["sphere"]) <= 1 or not active.has(String(s["canonical_field"])):
			continue
		var p := _door_spot(s)
		ws.d["doors"]["door_s%d" % int(s["sphere"])] = {"name": _door_name(String(s["canonical_field"]), s), "pos": [p.x, p.y]}


## 街のある場所では、扉は街の中に立つ
func _door_spot(s: Dictionary) -> Vector2:
	var c := Vector2(s["center"])
	var id: String = hub.TOWN.at(c)
	return c + (hub.TOWN.DOOR_OFFSET if id != "" else Vector2(0, 150))


func _door_name(fid: String, s: Dictionary) -> String:
	var id: String = hub.TOWN.at(Vector2(s["center"]))
	return hub.TOWN.name_of(id) if id != "" else "%sの真ん中" % GameData.get_field_name(fid)


## お忘れ物の場所。1つにつき1か所、いつも同じ所にある。
func lost_spot(it: Dictionary) -> Vector2:
	var id := String(it["id"])
	if _lost_spots.has(id):
		return _lost_spots[id]
	var fid := String(it["field"])
	var f := C.field_of(fid)
	var c: Array = f.get("center_px", [0, 0])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("lost_" + id)
	var best := Vector2(float(c[0]), float(c[1]))
	for i in range(60):
		var p := Vector2(float(c[0]), float(c[1])) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(C.num("lost_item/min_px", 2600), C.num("lost_item/max_px", 11000))
		if field_at(p) == fid and not hub.is_reserved_world(p, 200.0):
			best = p
			break
	_lost_spots[id] = best
	return best


static func lost_list() -> Array:
	return C.array("lost_items.json").filter(func(x: Dictionary) -> bool: return int(x.get("stage", 99)) <= C.stage())


func lost_remaining() -> Array:
	return lost_list().filter(func(x: Dictionary) -> bool: return not bool(x.get("sign", false)) and not ws.d["lost_done"].has(x["id"]) and not ws.d["lost_carry"].has(x["id"]))


func rebuild() -> void:
	items.clear()
	var wp: Vector2 = main.get_player_world_pos()
	_center = Vector2i(int(floorf(wp.x / 1024.0)), int(floorf(wp.y / 1024.0)))
	for y in range(-VIEW, VIEW + 1):
		for x in range(-VIEW, VIEW + 1):
			var cx := _center.x + x
			var cy := _center.y + y
			items.append_array(object_in_chunk(cx, cy))
			var lm: Dictionary = main.layout.get_landmark_for_chunk(cx, cy)
			if lm.has("right"):
				items.append(hub.fin.right_object(lm))
			elif not lm.is_empty():
				var d := door_for_landmark(lm)
				if not d.is_empty() and not hub.is_reserved_world(d["pos"], 60.0):
					items.append(d)
	for d in _sphere_doors():
		if Vector2(d["pos"]).distance_to(wp) < 5000.0:
			items.append(d)
	for x in hub.book.spots():
		var t: Dictionary = x["task"]
		if Vector2(x["pos"]).distance_to(wp) < 5000.0:
			items.append({"key": "spot_" + String(x["story"]["id"]), "kind": "story_spot", "pos": x["pos"], "tex": String(t["tex"]), "label": String(t["label"]), "size": float(t["size"]), "story": x["story"]})
	if hub.story != null:
		items.append_array(hub.story.objects(wp))
		for o in hub.tales.objects(wp):
			o["tale"] = true
			o["key"] = "t" + String(o["key"])
			items.append(o)
	items.append_array(hub.life.fixed_objects(wp))
	if hub.deep != null:
		items.append_array(hub.deep.fixed_objects(wp))
		items.append_array(hub.deep.paths.objects(wp))
	if hub.fin != null:
		items.append_array(hub.fin.fixed_objects(wp))
	for it in lost_remaining():
		if bool(it.get("sign", false)):
			continue   # 背を向けた人のそばにだけ残る
		var p := lost_spot(it)
		if p.distance_to(wp) < 5000.0:
			items.append({"key": String(it["id"]), "kind": "lost", "pos": p, "tex": "lost_item", "label": "忘れ物を拾う", "size": 84.0, "item": it})
	queue_redraw()


func add_temporary(o: Dictionary, life: float) -> void:
	o["life"] = life
	temporary.append(o)


func remove_temporary(key: String) -> void:
	for i in range(temporary.size() - 1, -1, -1):
		if String(temporary[i]["key"]) == key:
			temporary.remove_at(i)
	queue_redraw()


func add_chest(p: Vector2, life: float = 60.0) -> void:
	add_temporary({"key": "chest_%d" % randi(), "kind": "chest", "pos": p, "tex": "treasure_chest", "label": "宝箱を開ける", "size": 100.0}, life)


func tick(delta: float) -> void:
	_t += delta
	glow = maxf(0.0, glow - delta)
	var wp: Vector2 = main.get_player_world_pos()
	var c := Vector2i(int(floorf(wp.x / 1024.0)), int(floorf(wp.y / 1024.0)))
	if c != _center:
		rebuild()
	for i in range(temporary.size() - 1, -1, -1):
		temporary[i]["life"] = float(temporary[i]["life"]) - delta
		if float(temporary[i]["life"]) <= 0.0:
			temporary.remove_at(i)
	# 扉は、近くを通るだけで見つけたことになる
	for o in items:
		if String(o["kind"]) == "door" and not ws.d["doors"].has(o["key"]) and wp.distance_to(o["pos"]) <= C.num("door/discover_px", 190):
			ws.d["doors"][o["key"]] = {"name": String(o["name"]), "pos": [o["pos"].x, o["pos"].y]}
			AudioManager.play_sfx("door_open", 0.02)
			main.hud.show_banner("扉を見つけました。受付や、ほかの扉から来られます", 3.6)
	_bell -= delta
	if _bell <= 0.0:
		_bell = C.num("lost_item/bell_every_sec", 4)
		var near := 1e9
		for o in items:
			if String(o["kind"]) == "lost":
				near = minf(near, wp.distance_to(o["pos"]))
		if near < C.num("lost_item/bell_px", 1700):
			AudioManager.play_sfx("bell_call", 0.02, lerpf(-6.0, -24.0, near / C.num("lost_item/bell_px", 1700)))
	queue_redraw()


const SOUGHT := ["talk_door", "keyhole", "main_story"]     # 道案内や鍵で探しに来た扉。草や石が重なっていても、扉を先に選ぶ


## 主人公のそばにある、いちばん近い物
func nearest(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := REACH
	for list in [temporary, items]:
		for o in list:
			var dd := wp.distance_to(o["pos"])
			if dd < REACH and o["kind"] in SOUGHT:
				dd -= 80.0
			if dd < bd:
				bd = dd
				best = o
	return best


func used(key: String) -> bool:
	return int(ws.d["used_spots"].get(key, -1)) == hub.part_serial()


func mark_used(key: String) -> void:
	ws.d["used_spots"][key] = hub.part_serial()
	# 古い印は残さない(記録が増え続けないように)
	for k in ws.d["used_spots"].keys():
		if int(ws.d["used_spots"][k]) != hub.part_serial():
			ws.d["used_spots"].erase(k)


## 近くの別の郵便受け
func other_mailbox(from: Dictionary) -> Dictionary:
	var p: Vector2 = from["pos"]
	var cx := int(floorf(p.x / 1024.0))
	var cy := int(floorf(p.y / 1024.0))
	var r := int(C.num("field_rules/mail_search_chunks", 7))
	var list: Array[Dictionary] = []
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			for o in object_in_chunk(cx + x, cy + y):
				if String(o["kind"]) == "mailbox" and String(o["key"]) != String(from["key"]) and p.distance_to(o["pos"]) > 1200.0:
					list.append(o)
	return list[randi() % list.size()] if list.size() > 0 else {}


func _draw() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	var ink := Color("#1d1a26")
	for list in [items, temporary]:
		for o in list:
			var p: Vector2 = o["pos"]
			if absf(p.x - wp.x) > 1100.0 or absf(p.y - wp.y) > 800.0:
				continue
			var sz := float(o["size"])
			var kind := String(o["kind"])
			if kind == "fish" and String(o["tex"]) == "":
				_draw_hole(p, String(o["field"]))
				if hub.life.wanted(o):
					draw_arc(p, 62.0, 0.0, TAU, 30, Color(1.0, 0.92, 0.6, 0.5 + 0.4 * sin(_t * 3.0)), 3.0)
				continue
			if kind == "gather" and hub.life.flag("glow"):
				draw_circle(p + Vector2(0, -sz * 0.35), sz * 0.8, Color(1.0, 0.9, 0.55, 0.4))
			if glow > 0.0 and kind in ["notice", "lost", "chest", "gather"]:
				draw_circle(p + Vector2(0, -sz * 0.35), sz * 0.75, Color(1.0, 0.9, 0.55, 0.35 * minf(1.0, glow)))
			draw_set_transform(p + Vector2(0, 2), 0.0, Vector2(1, 0.4))
			draw_circle(Vector2.ZERO, sz * 0.32, Color(0.1, 0.09, 0.14, 0.26))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if kind == "seam":
				draw_line(p + Vector2(-70, 0), p + Vector2(70, 0), Color("#7a3b46"), 5.0)
				for i in range(7):
					var x := -60.0 + float(i) * 20.0
					draw_line(p + Vector2(x - 6, -10), p + Vector2(x + 6, 10), Color("#fff4d8") if not used(o["key"]) else Color("#8a7a5c"), 4.0)
				continue
			if kind == "stairs":
				for i in range(5):
					draw_rect(Rect2(p + Vector2(-50 + i * 14, -20 - i * 18), Vector2(100 - i * 14, 20)), Color("#c69c6d"))
					draw_rect(Rect2(p + Vector2(-50 + i * 14, -20 - i * 18), Vector2(100 - i * 14, 20)), ink, false, 3.0)
				var ct := C.tex("treasure_chest")
				if ct != null:
					draw_texture_rect(ct, Rect2(p + Vector2(4, -152), Vector2(60, 60)), false)
				continue
			var tx := C.tex(String(o["tex"]))
			if tx != null:
				var m := Color.WHITE
				if kind in ["phone", "question", "hidden_wall", "whisper"] and used(o["key"]):
					m = Color(0.75, 0.75, 0.8)
				var sway := 0.0
				if kind == "phone" and not used(o["key"]):
					sway = sin(_t * 9.0) * 2.0
				draw_texture_rect(tx, Rect2(p + Vector2(-sz * 0.5 + sway, -sz * 0.93), Vector2(sz, sz)), false, m)
			else:
				draw_rect(Rect2(p + Vector2(-20, -50), Vector2(40, 50)), Color("#d6b25e"))
			if kind in ["lost", "story_spot", "main_story", "last_point"] or hub.life.wanted(o):
				var a := 0.5 + 0.4 * sin(_t * 3.0)
				draw_arc(p + Vector2(0, -sz * 0.4), sz * 0.55, 0.0, TAU, 28, Color(1.0, 0.92, 0.6, a), 3.0)


## 釣りのできる穴。形は同じで、色だけ場所に合わせる
func _draw_hole(p: Vector2, fid: String) -> void:
	var cols := {"parlor": "#4d7a8c", "seabed": "#3f7f9c", "ceiling": "#7d8fa8", "valley": "#2f3a55", "receiver": "#3a5f56", "ear": "#a86a74", "sleep": "#7a68a4", "mail": "#7f93a6", "sewn": "#3a62a4", "desert": "#7a5c34", "inside_out": "#5b8fa8", "iron": "#9fb8cc"}
	draw_set_transform(p, 0.0, Vector2(1, 0.48))
	draw_circle(Vector2.ZERO, 58.0, Color("#1d1a26"))
	draw_circle(Vector2.ZERO, 52.0, Color(String(cols.get(fid, "#4d7a8c"))))
	for i in range(2):
		draw_arc(Vector2.ZERO, fposmod(_t * 16.0 + float(i) * 26.0, 52.0), 0.0, TAU, 26, Color(1, 1, 1, 0.3), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var fl := C.tex("fishing_float")
	if fl != null:
		draw_texture_rect(fl, Rect2(p + Vector2(-16, -30 + sin(_t * 2.0) * 3.0), Vector2(32, 32)), false)
