extends RefCounted
## 宝の地図(段階11)。宝の周りの目印を3つ描いた絵。1つだけ大きさが違うが、向きと場所の名前は必ず正しい。
## 場所は、地図の番号と世界の種から決まる。記録は ws.d["maps"]。

const C := preload("res://scripts/systems/content.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const CHUNK := preload("res://scripts/world/world_chunk.gd")

var days: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var d: Dictionary
var near: Dictionary = {}          # いま、すぐそばに埋まっている地図
var _probe: Node2D = null
var _lit: bool = false


func _init(p_days: Node2D) -> void:
	days = p_days
	hub = days.hub
	main = hub.main
	ws = hub.ws
	d = ws.d["maps"]


static func cfg() -> Dictionary:
	return C.dict("config/stage11.json").get("maps", {})


func held() -> Array:
	return d["hold"]


func full() -> bool:
	return held().size() >= int(cfg()["max"])


static func pos_of(m: Dictionary) -> Vector2:
	return Vector2(float(m["pos"][0]), float(m["pos"][1]))


func give(src: String) -> Dictionary:
	if full():
		return {}
	d["serial"] = int(d["serial"]) + 1
	var m := make(int(d["serial"]), days.fields())
	if m.is_empty():
		return {}
	m["src"] = src
	held().append(m)
	return m


func on_kill() -> void:
	if full():
		return            # いっぱいの間は出ず、数えるのも止める
	d["miss"] = int(d["miss"]) + 1
	if int(d["miss"]) <= int(cfg()["pity"]) and randf() * 100.0 >= float(cfg()["drop_pct"]):
		return
	d["miss"] = 0
	_found(give("enemy"))


func on_fish() -> void:
	if not full() and randf() * 100.0 < float(cfg()["fish_pct"]):
		_found(give("fish"))


func _found(m: Dictionary) -> void:
	if m.is_empty():
		return
	AudioManager.play_sfx("page_turn", 0.0)
	days.tell("宝の地図を拾いました(%s)\n「メニュー」の「宝の地図」で見られます" % GameData.get_field_name(String(m["field"])))
	hub.save("map")


# ---------------- 場所を決める
func make(serial: int, flds: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("treasure_%d_%d" % [serial, main.layout.hash_coords(serial, 7, 411)])
	var by := {}
	for k in ws.d["cells"].keys():
		var f := String(ws.d["cells"][k])
		if flds.has(f):
			if not by.has(f):
				by[f] = []
			by[f].append(k)
	var ids := by.keys()
	ids.sort()
	var super_px := 1024.0 * float(GameData.balance.get("landmark_every_chunks", 6))
	for i in range(160):
		var fid := String(ids[rng.randi() % ids.size()]) if ids.size() > 0 and i < 120 else String(flds[rng.randi() % flds.size()])
		var c := Vector2.ZERO
		if by.has(fid) and i < 120:
			var ks: Array = by[fid]
			ks.sort()
			var a := String(ks[rng.randi() % ks.size()]).split("_")
			c = (Vector2(float(a[0]), float(a[1])) + Vector2(rng.randf(), rng.randf())) * C.num("map/cell_px", 4096)
		else:
			c = _center(fid) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 11000.0)
		var spread := 0 if i < 40 else 1
		var s := Vector2i(int(floorf(c.x / super_px)) + rng.randi_range(-spread, spread), int(floorf(c.y / super_px)) + rng.randi_range(-spread, spread))
		var lm: Dictionary = main.layout.get_landmark_in_supercell(s.x, s.y)
		if lm.is_empty() or lm.has("right") or hub.objects.field_at(lm["world_pos"]) != fid or hub.is_reserved_world(lm["world_pos"], 400.0):
			continue
		var m := _place(rng, lm, fid)
		if not m.is_empty():
			m["n"] = serial
			return m
	return {}


func _center(fid: String) -> Vector2:
	if fid == "inside_out":
		return main.layout.hidden_center
	var a: Array = C.field_of(fid).get("center_px", [0, 0])
	return Vector2(float(a[0]), float(a[1]))


## その区画に置いてある大きな物。谷の頁や出来事で変わらないよう、最初の頁で調べる
func props_around(p: Vector2) -> Array:
	if _probe == null or not is_instance_valid(_probe):
		_probe = CHUNK.new()
		days.add_child(_probe)
	var page: int = main.layout.valley_page
	main.layout.valley_page = 0
	var out := []
	var c := Vector2i(int(floorf(p.x / 1024.0)), int(floorf(p.y / 1024.0)))
	for y in range(-1, 2):
		for x in range(-1, 2):
			_probe.configure(c.x + x, c.y + y, main.layout, Vector2.ZERO, {})
			for l in _probe._large_items:
				out.append({"pos": Vector2(c.x + x, c.y + y) * 1024.0 + Vector2(l["pos"]), "tex": l["tex"], "h": float(l["height"]), "field": String(_probe.primary_field_id)})
			# 大きな名所の足元には埋めない(目印の絵には使わないので、絵は空)
			for pc in _probe._pieces:
				for dx in [-170.0, 0.0, 170.0]:
					out.append({"pos": Vector2(c.x + x, c.y + y) * 1024.0 + Vector2(pc["pos"]) + Vector2(dx, 0), "tex": null, "h": 0.0, "field": String(_probe.primary_field_id)})
	_probe.visible = false
	_probe.process_mode = Node.PROCESS_MODE_DISABLED
	for sb in _probe._colliders:
		sb.process_mode = Node.PROCESS_MODE_DISABLED
		sb.collision_layer = 0
	main.layout.valley_page = page
	return out


func diggable(p: Vector2, fid: String, props: Array) -> bool:
	if hub.objects.field_at(p) != fid or hub.is_reserved_world(p, 160.0) or not main.layout.path_at(p).is_empty():
		return false
	for o in props:
		if p.distance_to(o["pos"]) < 130.0:
			return false
	return true


func _place(rng: RandomNumberGenerator, lm: Dictionary, fid: String) -> Dictionary:
	var at: Vector2 = lm["world_pos"]
	var props := props_around(at)
	var nr: Array = cfg()["near"]
	for i in range(24):
		var p := (at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(float(nr[0]), float(nr[1]))).round()
		if not diggable(p, fid, props):
			continue
		var marks := [{"tex": String(lm["texture"]), "name": String(lm["name"]), "off": [at.x - p.x, at.y - p.y], "h": 320.0}]
		# 谷では、頁が変わると小さい物が入れ替わるので、動かない目印だけを描く
		if fid != "valley":
			var l := props.filter(func(o: Dictionary) -> bool: return o["tex"] != null)
			l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return p.distance_squared_to(a["pos"]) < p.distance_squared_to(b["pos"]))
			for o in l:
				var info := _prop_info(o["tex"])
				if marks.size() < 3 and not info.is_empty() and not marks.any(func(k: Dictionary) -> bool: return String(k["tex"]) == String(info["tex"]) or Vector2(float(k["off"][0]), float(k["off"][1])).distance_to(o["pos"] - p) < 150.0):
					marks.append({"tex": info["tex"], "name": info["name"], "off": [o["pos"].x - p.x, o["pos"].y - p.y], "h": o["h"]})
		var super_px := 1024.0 * float(GameData.balance.get("landmark_every_chunks", 6))
		var s := Vector2i(int(floorf(at.x / super_px)), int(floorf(at.y / super_px)))
		for q in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if marks.size() >= 3:
				break
			var o2: Dictionary = main.layout.get_landmark_in_supercell(s.x + q.x, s.y + q.y)
			if not o2.is_empty() and not o2.has("right"):
				var v: Vector2 = o2["world_pos"] - p
				marks.append({"tex": String(o2["texture"]), "name": String(o2["name"]), "off": [v.x, v.y], "h": 320.0})
		if marks.size() < 3:
			return {}
		var w: Array = cfg()["wrong"]
		return {"field": fid, "pos": [p.x, p.y], "marks": marks, "bad": rng.randi() % 3, "k": float(w[rng.randi() % w.size()]), "sec": 0.0, "shown": []}
	return {}


static var _names: Dictionary = {}


## 絵から、物の名前と絵の場所を引く
func _prop_info(tx: Texture2D) -> Dictionary:
	if _names.is_empty():
		for f in C.array("fields.json"):
			var def: Dictionary = GameData.get_field_def(String(f["id"]))
			for o in def.get("large_props", []) + def.get("border_props", []):
				if o.has("texture"):
					var t := CHUNK.TEX.tex_path(String(o["texture"]))
					if t != null:
						_names[t.get_instance_id()] = {"tex": String(o["texture"]), "name": String(cfg().get("prop_names", {}).get(String(o["texture"]).get_file().get_basename(), "置いてある物"))}
	return _names.get(tx.get_instance_id(), {})


# ---------------- 探す、掘る
func tick(delta: float, blocked: bool) -> void:
	near = {}
	var wp: Vector2 = main.get_player_world_pos()
	if not blocked and not hub.is_busy():
		for m in held():
			if String(m["field"]) == hub.field_id:
				m["sec"] = float(m["sec"]) + delta
			if near.is_empty() and wp.distance_to(pos_of(m)) <= float(cfg()["dig_px"]):
				near = m
	if not near.is_empty():
		_lit = true
		# ゆっくり暗く、明るく。点滅はさせない
		var base := 0.0 if hub.life.light_off else float(hub.SETTINGS.fetch("light"))
		main.player.visual.light_strength = base * (0.72 + 0.28 * cos(days.t * TAU / 2.6))
	elif _lit:
		_lit = false
		hub.apply_light()


func hint_ready(m: Dictionary) -> bool:
	return m["shown"].size() < 3 and float(m["sec"]) >= float(cfg()["hint_sec"]) * (m["shown"].size() + 1)


func hint(m: Dictionary) -> bool:
	if not hint_ready(m):
		return false
	m["shown"].append(m["shown"].size())
	hub.save("hint")
	return true


## 地図に出している目印の場所
func hint_points() -> Array:
	var out := []
	for m in held():
		for i in m["shown"]:
			var o: Array = m["marks"][int(i)]["off"]
			out.append(pos_of(m) + Vector2(float(o[0]), float(o[1])))
	return out


func dig(m: Dictionary) -> Dictionary:
	if not held().has(m) or main.get_player_world_pos().distance_to(pos_of(m)) > float(cfg()["dig_px"]) + 4.0:
		return {}
	held().erase(m)
	d["dug"] = int(d["dug"]) + 1
	var out := {"gear": hub.drop_gear("希少"), "button": BUTTONS.give_any(days.ps, int(cfg()["button_grade"]), 1), "dust": int(cfg()["dust"]), "treasure": {}}
	days.ps.dust += int(cfg()["dust"])
	days.ps.state_changed.emit()
	if int(d["dug"]) % int(cfg()["every"]) == 0:
		var left := treasures().filter(func(x: Dictionary) -> bool: return not d["got"].has(String(x["id"])))
		if left.size() > 0:
			var same := left.filter(func(x: Dictionary) -> bool: return String(x["field"]) == String(m["field"]))
			var x: Dictionary = same[0] if same.size() > 0 else left[randi() % left.size()]
			d["got"][String(x["id"])] = true
			out["treasure"] = x
	near = {}
	hub.apply_light()
	_lit = false
	hub.save("dig")
	return out


static func treasures() -> Array:
	return C.dict("treasure_maps.json")["treasures"]


# ---------------- 絵
## 地図の絵。真ん中の×が宝。遠い物は、向きを変えずに、紙の端へ寄せて描く
func paint(ci: CanvasItem, m: Dictionary, size: Vector2) -> void:
	var ink := Color("#5a3d2e")
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color("#ead9ae"))
	for i in range(1, 4):
		ci.draw_line(Vector2(size.x * i / 4.0, 0), Vector2(size.x * i / 4.0, size.y), Color("#cbb27c"), 2.0)
	ci.draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), ink, false, 3.0)
	var c := size * 0.5
	var lim := minf(size.x, size.y) * 0.5 - 40.0
	var k := lim / 900.0
	for i in range(m["marks"].size()):
		var mk: Dictionary = m["marks"][i]
		var off := Vector2(float(mk["off"][0]), float(mk["off"][1])) * k
		var far := off.length() > lim
		var q := c + off.limit_length(lim)
		ci.draw_dashed_line(c, q, Color(ink, 0.5), 2.0, 7.0)
		var h := clampf(float(mk["h"]) * 0.34, 34.0, 84.0) * (float(m["k"]) if int(m["bad"]) == i else 1.0)
		h = clampf(h, 20.0, 124.0)
		var tx := C.tex_path(String(mk["tex"]))
		if tx != null:
			ci.draw_texture_rect(tx, Rect2(q - Vector2(h, h) * 0.5, Vector2(h, h)), false, Color(1.0, 0.95, 0.85, 0.75 if far else 1.0))
		if far:
			ci.draw_string(ThemeDB.fallback_font, q + Vector2(-22, h * 0.5 + 13), "(遠い)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	for s in [-1.0, 1.0]:
		ci.draw_line(c + Vector2(-13, -13 * s), c + Vector2(13, 13 * s), Color("#b8323c"), 7.0)
	ci.draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 18, 22), "12時", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
