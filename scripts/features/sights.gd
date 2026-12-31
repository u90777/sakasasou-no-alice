extends Node2D
## 名所めぐり。景色の大きな名所に触ると、見渡す(a)、ひと休み(b)、宝を守る敵(c)のどれかが起きる。
## 種類ごとに名所帳へ残る。同じ場所は、1つの時間帯に1回。逃した物や、期限は無い。座標は世界の座標。

const C := preload("res://scripts/systems/content.gd")
const LIFE_PAGES := preload("res://scripts/features/life_pages.gd")
const SUB := Color("#cfc7bb")
const HIDDEN := "inside_out"

var hub: Node2D
var main: Node
var ws: RefCounted
var fight: Dictionary = {}          # 宝を守る敵 {key, pos, tex, left, wait}
var _near: Array = []               # 近くの名所 [{tex, key, pos(足元の真ん中), half, top}]
var _t: float = 0.0
var _clock: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws


static func cfg() -> Dictionary:
	return C.dict("config/sights.json")


## 絵の名前 sc_<エリア>_<a/b/c> から、[エリア, 種類]
static func parse(tex: String) -> Array:
	var s := tex.trim_prefix("sc_")
	return [s.left(s.length() - 2), s.right(1)]


static func info(tex: String) -> Dictionary:
	var a := parse(tex)
	return cfg().get("places", {}).get(a[0], {}).get(a[1], {})


func seen(tex: String) -> bool:
	return ws.d["sights"].has(tex)


func count(fid: String) -> int:
	var n := 0
	for k in ["a", "b", "c"]:
		n += int(seen("sc_%s_%s" % [fid, k]))
	return n


## 隠れたエリアの分は数えない
func all_seen() -> bool:
	return cfg()["places"].keys().all(func(f: String) -> bool: return f == HIDDEN or count(f) == 3)


# ================ 近くの名所
func _scan(wp: Vector2) -> void:
	_near.clear()
	if hub.in_town or hub.life.rooms.active() or hub.court.running or hub.again.arena.running:
		return
	var cm: Node2D = main.chunk_manager
	for coord in cm._active.keys():
		var c: Node2D = cm._active[coord]
		for pc in c._pieces:
			var tex := String(pc["tex"])
			if info(tex).is_empty():
				continue
			var at: Vector2 = c.position + main.world_origin + (Vector2(pc["node"].position) if bool(pc["flat"]) else Vector2(pc["pos"]))
			if wp.distance_to(at) < 1100.0:
				_near.append({"tex": tex, "key": "sight_%d_%d" % [coord.x, coord.y], "pos": at, "half": float(pc["h"]) * 0.26 if bool(pc["flat"]) else float(pc["half"]), "top": 60.0 if bool(pc["flat"]) else minf(230.0, float(pc["h"]) * 0.9)})


func nearest(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := float(cfg()["reach_px"])
	for s in _near:
		if hub.objects.used(s["key"]) or String(fight.get("key", "")) == s["key"]:
			continue
		var p: Vector2 = s["pos"]
		p.x = clampf(wp.x, p.x - float(s["half"]), p.x + float(s["half"]))
		if wp.distance_to(p) < bd:
			bd = wp.distance_to(p)
			best = {"key": s["key"], "kind": "sight", "pos": p, "tex": s["tex"], "label": String(info(s["tex"])["act"])}
	return best


func interact(o: Dictionary) -> bool:
	if String(o.get("kind", "")) != "sight":
		return false
	var tex := String(o["tex"])
	match String(parse(tex)[1]):
		"a":
			var n := reveal(main.get_player_world_pos())
			hub.objects.mark_used(o["key"])
			AudioManager.play_sfx("page_turn", 0.0)
			_say(tex, "見渡しました。地図に、%dマス描き足しました" % n if n > 0 else "見渡しました。このあたりの地図は、もう描いてあります")
		"b":
			if main.player.in_fight():
				main.hud.show_toast("近くに敵がいる間は、休めません", Color("#ffb3a8"), 2.2)
				return true
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			main.player.gauge += float(cfg()["rest_gauge"])
			hub.objects.mark_used(o["key"])
			AudioManager.play_sfx("breath", 0.0)
			hub.do_gesture("sit")
			_say(tex, "ひと休みしました。体力が全部戻り、大技も少したまりました")
		_:
			_wake(o)
	return true


## 地図の、まわりのマスを描き足す。描き足した数を返す
func reveal(wp: Vector2) -> int:
	var cell := C.num("map/cell_px", 4096)
	var c := Vector2i(int(floorf(wp.x / cell)), int(floorf(wp.y / cell)))
	var hs: Dictionary = GameData.world_tree.get("hidden_sphere", {})
	var hc: Array = hs.get("center_px", [0, 120960])
	var r := int(cfg()["view_cells"])
	var n := 0
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var key := "%d_%d" % [c.x + x, c.y + y]
			var mid := (Vector2(c.x + x, c.y + y) + Vector2(0.5, 0.5)) * cell
			if ws.d["cells"].has(key) or Vector2(x, y).length() > float(r) + 0.3:
				continue
			var f: String = hub.objects.field_at(mid)
			if f == "" or f == "blank":
				continue
			var hole: bool = mid.distance_to(Vector2(float(hc[0]), float(hc[1]))) < float(hs.get("radius_px", 14040)) and not bool(ws.d["hidden_open"])
			ws.d["cells"][key] = "hole" if hole else f
			n += 1
	return n


# ================ 宝を守る敵
func _wake(o: Dictionary) -> void:
	if not fight.is_empty():
		main.hud.show_toast("先に、いま出てきた敵を片付けてください", Color("#ffb3a8"), 2.2)
		return
	var fid: String = parse(String(o["tex"]))[0]
	var es: Array = GameData.get_stage1_enemies_for_field(fid)
	if es.is_empty():
		es = GameData.get_stage1_enemies_for_field(String(hub.field_id))
	if es.is_empty():
		return
	var n := int(cfg()["guards"])
	var key := String(o["key"])
	fight = {"key": key, "pos": o["pos"], "tex": o["tex"], "left": n, "wait": 6.0}
	var first := [true]
	main.spawner.queue_group(es[randi() % es.size()]["data"], n, func(e: Node2D) -> void:
		e.trk["sight"] = key
		fight["wait"] = 0.0
		if first[0]:
			first[0] = false
			e.make_chief(), 330.0)
	AudioManager.play_sfx("creak", 0.0)
	main.hud.show_banner("%s。宝を守る敵です。%d体とも倒すと、宝箱が出ます" % [info(o["tex"])["name"], n], 3.2)


func on_enemy_defeated(e: Node2D) -> void:
	if fight.is_empty() or e == null or String(e.trk.get("sight", "")) != String(fight["key"]):
		return
	e.trk.erase("sight")
	fight["left"] = int(fight["left"]) - 1
	if int(fight["left"]) > 0:
		return
	var f := fight
	fight = {}
	hub.objects.mark_used(f["key"])
	hub.objects.add_chest(Vector2(f["pos"]) + Vector2(0, 40), 180.0)
	AudioManager.play_sfx("quest_done", 0.0)
	_say(String(f["tex"]), "全部倒しました。宝箱が出てきました")


## 離れるなどして、敵がいなくなったら、何も言わずに元へ戻す(また触れる)
func _tick_fight(delta: float) -> void:
	if fight.is_empty():
		return
	if float(fight["wait"]) > 0.0:
		fight["wait"] = float(fight["wait"]) - delta
		if float(fight["wait"]) <= 0.0:
			fight = {}
		return
	for e in main.spawner.get_active_enemies():
		if String(e.trk.get("sight", "")) == String(fight["key"]):
			return
	fight = {}


# ================ 名所帳へ残す
func _say(tex: String, what: String) -> void:
	if seen(tex):
		main.hud.show_toast(what, Color("#c7f5d9"), 2.6)
		return
	ws.d["sights"][tex] = true
	var fid: String = parse(tex)[0]
	var ps: RefCounted = main.player_state
	ps.dust += int(cfg()["first_dust"])
	var gift := "ほこり +%d" % int(cfg()["first_dust"])
	var es: Array = GameData.get_stage1_enemies_for_field(fid)
	if es.size() > 0:
		var m: Dictionary = GameData.materials_by_id.get(String(es[randi() % es.size()]["data"].get("material_id", "")), {})
		if not m.is_empty():
			ps.add_material(String(m["id"]), int(cfg()["first_mat"]))
			gift += "、%s +%d" % [m["name"], int(cfg()["first_mat"])]
	ps.state_changed.emit()
	AudioManager.play_sfx("landmark_found", 0.0)
	main.hud.show_banner("名所帳に「%s」を書きました (%d/3)\n%s" % [info(tex)["name"], count(fid), gift], 3.6)
	main.hud.show_toast(what, Color("#c7f5d9"), 3.0)
	if count(fid) == 3 and not ws.d["sight_areas"].has(fid):
		ws.d["sight_areas"][fid] = true
		hub.drop_gear(String(cfg()["area_gear"]))
		main.hud.show_banner("このエリアの名所が、3つそろいました。%sの装備を1つ、お渡しします" % cfg()["area_gear"], 4.0)
	hub.save("sight")


func book() -> void:
	hub.panel.open("名所帳", func(p: CanvasLayer) -> void:
		p.text("野にある大きな物のそばで「調べる」を押すと、ここに残ります。初めての名所では、ほこりと素材がもらえます。同じエリアの3つがそろうと、%sの装備を1つ。全部そろうと、肩書き「名所の係」を名乗れます。" % cfg()["area_gear"], 16, SUB)
		p.text("高い物に上る: まわりの地図が分かる   休む: 体力が全部戻り、大技がたまる   床の物: 敵が出て、全部倒すと宝箱", 16, Color("#ffe7a8"))
		for fid in cfg()["places"].keys():
			if fid == HIDDEN and count(fid) == 0:
				continue
			p.text("%s  %d/3" % [GameData.fields_by_id.get(fid, {}).get("name", GameData.get_field_def(fid).get("name", fid)), count(fid)], 20, Color("#c7f5d9") if count(fid) == 3 else Color("#ffe7a8"))
			for k in ["a", "b", "c"]:
				var tex := "sc_%s_%s" % [fid, k]
				if seen(tex):
					LIFE_PAGES._front_icon(p.row(String(info(tex)["name"]), String(info(tex)["text"])), C.tex(tex), false, 64.0)
				else:
					p.row("?", {"a": "高い物。上ると、遠くまで見渡せます", "b": "そばで、ひと休みできます", "c": "床に敷いてある物。下に、何かいます"}[k], [], SUB))


# ================ 毎コマ
func tick(delta: float) -> void:
	_clock += delta
	_tick_fight(delta)
	_t -= delta
	if _t <= 0.0:
		_t = 0.2
		_scan(main.get_player_world_pos())
	queue_redraw()


## まだ名所帳に無い物の上に、小さい旗を出す
func _draw() -> void:
	for s in _near:
		if seen(s["tex"]) or hub.objects.used(s["key"]):
			continue
		var p := Vector2.ZERO
		draw_set_transform(Vector2(s["pos"]) - Vector2(0, float(s["top"]) + 26.0 + sin(_clock * 2.2) * 5.0))
		var ink := Color("#1d1a26")
		draw_line(p + Vector2(0, 26), p + Vector2(0, -22), ink, 8.0)
		draw_line(p + Vector2(0, 25), p + Vector2(0, -21), Color("#fbf4e2"), 4.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -28), p + Vector2(40, -12), p + Vector2(0, 4)]), ink)
		draw_colored_polygon(PackedVector2Array([p + Vector2(4, -21), p + Vector2(30, -12), p + Vector2(4, -3)]), Color("#ffb347"))
		draw_set_transform(Vector2.ZERO)
