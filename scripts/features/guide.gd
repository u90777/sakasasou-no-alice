extends Node2D
## 道案内。本編と、受けている話や依頼の「何をするか」「どこか」を、1つの形にそろえて渡す。
## 選んだ1つを、画面の右上(hud_extra.gd)と、小さな地図と、行き先の上の印で知らせる。
##
## 行き先1つの形: {"key", "tag": 種類の札, "title", "what": すること, "how": 助言, "pos": 場所(無ければINF),
##  "area": 広い場所か, "here": もうその場所にいるか, "prog": 進み, "ready": 報告できるか}

const C := preload("res://scripts/systems/content.gd")
const COL := preload("res://scripts/systems/collection.gd")
const NONE := Vector2.INF
const MAIN := "main"
const OFF := "off"
const COURT_LEVEL := 18                 # このレベルになったら、法廷を案内する

var hub: Node2D
var main: Node
var ws: RefCounted
var goal: Dictionary = {}               # いま案内しているもの
var _t: float = 0.0
var _look_t: float = 0.0
var _field_spots: Dictionary = {}       # 場所のid → {"from": 調べた所, "pos": いちばん近い所}


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	z_index = 7


func tick(delta: float) -> void:
	_t += delta
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.4
		goal = current()
	queue_redraw()


# ================ 選ぶ
func chosen() -> String:
	return String(ws.d.get("guide", MAIN))


func choose(key: String) -> void:
	ws.d["guide"] = key
	goal = current()
	_look_t = 0.4
	hub.save("guide")


## 選んだものが終わっていたら、本編へ戻す
func current() -> Dictionary:
	var k := chosen()
	if k == OFF:
		return {}
	if k != MAIN:
		var g := of_key(k)
		if not g.is_empty():
			return g
		ws.d["guide"] = MAIN
	return main_goal()


func of_key(k: String) -> Dictionary:
	var at := k.find(":")
	var id := k.substr(at + 1)
	match k.substr(0, at):
		"side":
			var s := C.by_id("side_stories.json", id)
			return {} if s.is_empty() or hub.book.finished(s) else side_goal(s)
		"quest":
			return quest_goal(C.by_id("quests.json", id)) if hub.quests.is_active(id) else {}
		"daily":
			for o in ws.d["daily"]["active"]:
				if str(int(o["serial"])) == id:
					return daily_goal(o)
		"town":
			return {} if hub.town_id == id else _goal(k, "街", hub.TOWN.name_of(id), "窓口で依頼を受ける", "", hub.TOWN.spawn_point(id))
		"signs":
			return signs_goal()
		"tale":
			if ws.d["tales"]["on"] != id and hub.tales.started(id):
				hub.tales.turn_on(id)
			return hub.tales.goal_of(id)
	return {}


func _goal(key: String, tag: String, title: String, what: String, how: String = "", pos: Vector2 = NONE, prog: String = "", ready: bool = false) -> Dictionary:
	return {"key": key, "tag": tag, "title": title, "what": what, "how": how, "pos": pos, "area": false, "here": false, "prog": prog, "ready": ready}


# ================ 本編
func main_goal() -> Dictionary:
	var st: Dictionary = ws.d["story"]
	var desk := _station("reception")
	var g := func(what: String, how: String, pos: Vector2, prog: String = "") -> Dictionary: return _goal(MAIN, "本編", "本編", what, how, pos, prog)
	if not st.has("chapter1"):
		return g.call("受付の街で、受付係に話す", "", desk)
	var late: String = hub.fin.hint()
	if late != "":
		return g.call(late, "", _who_pos("beginner") if late.contains("初心者") else desk)
	var tale: Dictionary = hub.story.goal()
	if not tale.is_empty():
		return tale
	if not st.has("chapter2"):
		var n: int = ws.d["heard"].size()
		if n >= 8:
			return g.call("受付係に話す", "", desk)
		var pr := "%d/8" % n
		var who := _next_person()
		return g.call("受付の街の8人に、電話のことを聞く。次は「%s」" % hub.FOLK.display_name(who), "" if ws.d["met"].has(who) else "初めて会う人には、2回話しかけてください", _who_pos(who), pr)
	if not hub.book.stamp_scene().is_empty():
		return g.call("受付の街の、受付係に話す", "", desk)
	# 法廷は目安がレベル20なので、それまでは、先に遠くの街を案内する
	var need: int = hub.book.next_stamp_need()
	var tw := {} if need <= 0 else _nearest_town(hub.TOWN.list().filter(func(t: Dictionary) -> bool: return not ws.d["stamps"].has(String(t["id"]))))
	if not st.has("chapter3") and (tw.is_empty() or int(main.player_state.level) >= COURT_LEVEL):
		return g.call("浴室の法廷へ行き、「入廷する」を押す", "目安はレベル20です。装備を強くしてからが楽です。負けても、何も減りません", hub.COURT.gate_pos())
	if hub.life.signs_found() >= 12 and st.has("chapter3") and not st.has("chapter4"):
		return g.call("受付の街の、受付係に話す", "", desk)
	if not tw.is_empty():
		return g.call("遠くの街の窓口で、奥へ進む許可の判をもらう。近いのは「%s」" % tw["name"], "「ワープ」で、すぐ行けます", _station("reception", String(tw["id"])), "%d/%d" % [hub.book.stamp_count(), need])
	var last: String = hub.fin.last_hint()
	return {} if last == "" else g.call("アイロンの雪原の、真ん中にある扉を開ける", "6時のほうの、いちばん遠くです", hub.fin.KITCHEN.door_pos())


## まだ話を聞いていない人のうち、いちばん近い人
func _next_person() -> String:
	var wp: Vector2 = main.get_player_world_pos()
	var best := ""
	var bd := INF
	for p in hub.residents.people:
		var id := String(p["id"])
		if not ws.d["heard"].has(id):
			var dd := wp.distance_to(hub.residents.where(p))
			if dd < bd:
				bd = dd
				best = id
	return best


## 第4章につながる、置いていかれた物。急がない寄り道として、一覧に出す
func signs_goal() -> Dictionary:
	if C.stage() < 7 or not ws.d["story"].has("chapter1") or ws.d["story"].has("chapter4") or not hub.story.called() or hub.life.signs_found() >= 12:
		return {}
	var left: Array = []
	for x in C.array("lost_items.json"):
		var fid := String(x["field"])
		if bool(x.get("sign", false)) and not hub.life.sign_item(fid).is_empty() and (fid != "inside_out" or bool(ws.d["hidden_open"])):
			left.append(fid)
	var pr := "%d/12" % hub.life.signs_found()
	if left.is_empty():
		var far := []
		for s in main.layout.get_spheres():
			if not ws.d["spheres"].has("s%d" % int(s["sphere"])):
				far.append(s)
		var how := "10の場所を、どれも真ん中まで歩いてから探します" if not far.is_empty() else "地図の真ん中の暗い所で、夜に、明かりを消して、じっと立ちます"
		return _goal("signs", "寄り道", "置いていかれた物", "最後の1つは、まだ地図にない場所にあります", how, NONE, pr)
	var pick := String(left[0])
	var bd := INF
	var wp: Vector2 = main.get_player_world_pos()
	for fid in left:
		var dd := wp.distance_to(_field_pos(fid))
		if dd < bd:
			bd = dd
			pick = fid
	var g := _goal("signs", "寄り道", "置いていかれた物", "「%s」を歩き、立っている人のそばで待つ。残した物を拾う" % GameData.get_field_name(pick), "12個そろうと、受付係から話があります。すぐに会えない時は、時間をおいてください", NONE, pr)
	return _in_field(g, pick)


# ================ サイドストーリー
func side_goal(s: Dictionary) -> Dictionary:
	var id := String(s["id"])
	var who := String(s["giver"])
	var nm: String = hub.FOLK.display_name(who)
	var town: String = hub.TOWN.name_of(hub.FOLK.town_of(who))
	var title := "「%s」" % s["title"]
	if not hub.book.is_on(s):
		var first: bool = not ws.d["met"].has(who) and hub.FOLK.town_of(who) == hub.TOWN.MAIN_ID
		return _goal("side:" + id, "話", title, "%sの「%s」に話しかけ、「話を聞く」を選ぶ" % [town, nm], "初めて会う人には、2回話しかけてください" if first else "", _who_pos(who))
	var e: Dictionary = hub.book.episode(s)
	var t: Dictionary = e["task"]
	title = "「%s」 第%d話" % [s["title"], int(hub.book.state(id)["ep"]) + 1]
	if hub.book.ready(s):
		return _goal("side:" + id, "話", title, "%sの「%s」に話して、知らせる" % [town, nm], "", _who_pos(who), "", true)
	var g := _goal("side:" + id, "話", title, String(t["text"]), "", NONE, "%d/%d" % [hub.book.progress(s), hub.book.need(s)])
	var home: String = String(s["town"]) if String(s["town"]) != "" else hub.TOWN.MAIN_ID
	match String(t["type"]):
		"kill":
			return _hunt(g, GameData.enemies_by_id.get(String(t["target"]), {}), "")
		"mat":
			return _hunt(g, _dropper(String(t["target"])), String(GameData.materials_by_id.get(String(t["target"]), {}).get("name", "")))
		"spot":
			g["pos"] = hub.BOOK.spot_pos(t)
			g["how"] = "着いたら「%s」を押します" % t["label"]
		"talk":
			g["pos"] = _who_pos(String(t["target"]))
			g["how"] = "%sにいます" % hub.TOWN.name_of(hub.FOLK.town_of(String(t["target"])))
		"gesture":
			g["pos"] = _who_pos(String(t["target"]))
			g["how"] = "そばに立ち、「メニュー」の「身ぶりと演奏」から「%s」を選びます" % _gesture_name(String(t["gesture"]))
		"part":
			var there: bool = hub.town_id == home
			g["pos"] = _station("bed", home) if there else hub.TOWN.spawn_point(home)
			g["how"] = "ベッドで「休む」を選ぶと、時間帯が1つ進みます。今は「%s」です" % hub.part_name()
		"visit":
			var seen: Array = hub.book.state(id)["seen"]
			var tw := _nearest_town(t["targets"].filter(func(k: String) -> bool: return not seen.has(k)).map(func(k: String) -> Dictionary: return hub.TOWN.by_id(k)))
			if not tw.is_empty():
				g["pos"] = hub.TOWN.spawn_point(String(tw["id"]))
				g["how"] = "次は「%s」。「ワープ」でも行けます" % tw["name"]
		"path":
			g["pos"] = _path_pos()
			g["how"] = "場所と場所の間にある、まっすぐな道です。入ると数えられます"
		"word":
			g["pos"] = _station("market")
			g["how"] = "受付の街の左端にある、百貨店の昇降機から入ります。買い戻しは、いつでも同じ値段です"
		"cards":
			g["pos"] = _station("market")
			g["how"] = "受付の街の左端にある、百貨店の昇降機から入ります"
		"maze":
			g["pos"] = _station("maze")
			g["how"] = "受付の街の左下にある、大きな引き出しから入ります"
	return g


# ================ 街の依頼と、本日のご用件
func quest_goal(q: Dictionary) -> Dictionary:
	if q.is_empty():
		return {}
	var id := String(q["id"])
	var ok: bool = hub.quests.can_report(q)
	var g := _goal("quest:" + id, "依頼", String(q["name"]), "", "", NONE, "%d/%d" % [hub.quests.progress(q), hub.quests.need(q)], ok)
	if ok:
		g["what"] = "そろいました。一覧の「報告する」を押す"
		g["how"] = "報告は、どこからでもできます"
		return g
	if String(q["type"]) == "素材":
		g["what"] = "「%s」を%d個集める" % [q["target"], hub.quests.need(q)]
		return _hunt(g, _dropper(String(C.material_by_name(String(q["target"])).get("id", ""))), String(q["target"]))
	g["what"] = "「%s」を%d体倒す" % [q["target"], hub.quests.need(q)]
	for e in GameData.enemies:
		if String(e["name"]) == String(q["target"]):
			return _hunt(g, e, "")
	return g


func daily_goal(o: Dictionary) -> Dictionary:
	var n := int(o["count"])
	var got: int = hub.quests.daily_progress(o)
	var g := _goal("daily:%d" % int(o["serial"]), "用件", String(o["text"]), "", "", NONE, "%d/%d%s" % [got, n, "秒" if String(o["type"]) == "遠出" else ""], got >= n)
	if got >= n:
		g["what"] = "済みました。一覧の「報告する」を押す"
		g["how"] = "報告は、どこからでもできます"
		return g
	var tg := String(o["target"])
	match String(o["type"]):
		"討伐":
			var e: Dictionary = GameData.enemies_by_id.get(tg, {})
			g["what"] = "「%s」を%d体倒す" % [e.get("name", ""), n]
			return _hunt(g, e, "")
		"素材":
			var nm := String(GameData.materials_by_id.get(tg, {}).get("name", ""))
			g["what"] = "「%s」を%d個集める" % [nm, n]
			return _hunt(g, _dropper(tg), nm)
		"会話":
			g["what"] = "受付の街の「%s」に話しかける" % hub.FOLK.display_name(tg)
			g["pos"] = _who_pos(tg)
		"身ぶり":
			g["what"] = "「%s」のそばで、身ぶり「%s」をする" % [hub.FOLK.display_name(tg), _gesture_name(String(o["extra"]))]
			g["how"] = "「メニュー」の「身ぶりと演奏」から選びます"
			g["pos"] = _who_pos(tg)
		"遠出":
			g["what"] = "「%s」で、%d秒過ごす" % [GameData.get_field_name(tg), n]
			g["how"] = "街の外にいる間だけ、数えます"
			return _in_field(g, tg)
		"採集":
			g["what"] = "「%s」で、光っている物を%d個採る" % [GameData.get_field_name(tg), n]
			return _in_field(g, tg)
		"釣り":
			g["what"] = "魚を%d匹釣る" % n
			g["how"] = "野にある丸い水の穴に近づき、「釣る」を押します"
		"散歩":
			g["what"] = "まだ見ていない目印を、%dつ見に行く" % n
			g["how"] = "画面の上の真ん中の矢印が、いちばん近い目印の方角です"
			var lm: Dictionary = main.layout.find_nearest_unvisited_landmark(main.get_player_world_pos(), main.chunk_manager.visited_landmarks)
			if not lm.is_empty():
				g["pos"] = Vector2(lm["world_pos"])
		"まとめて":
			g["what"] = "一度の攻撃で5体以上に当てる(%d回)" % n
			g["how"] = "敵を集めてから、回転斬りなどの広い技を使います"
		"弱点":
			g["what"] = "敵の弱点に%d回当てる" % n
			g["how"] = "弱点は、「メニュー」の「記録」の敵図鑑に載っています"
		"珍しさ":
			g["what"] = "上質以上の装備を%d個拾う" % n
			g["how"] = "敵を倒していると落ちます"
		_:
			g["what"] = String(o["text"])
	return g


# ================ 場所をさがす
## 敵を倒す、または素材を集める時の、場所と時間
func _hunt(g: Dictionary, e: Dictionary, mat: String) -> Dictionary:
	if e.is_empty():
		return g
	var id := String(e["id"])
	var fid := String(e["field"])
	var a := PackedStringArray()
	if mat != "":
		a.append("「%s」が落とします" % e["name"])
	if String(e["class"]) == "boss":
		a.append(hub.deep.bigs.hint_line(id, "boss"))
		g["how"] = "。".join(a)
		g["pos"] = hub.deep.bigs.spot(id)
		return g
	a.append("「%s」に、%sいます" % [GameData.get_field_name(fid), "いつでも" if e["times"].size() >= 4 else "・".join(PackedStringArray(e["times"])) + "だけ"])
	g["how"] = "。".join(a)
	return _in_field(g, fid)


func _dropper(mat_id: String) -> Dictionary:
	for e in GameData.enemies:
		if String(e.get("material_id", "")) == mat_id:
			return e
	return {}


func _in_field(g: Dictionary, fid: String) -> Dictionary:
	g["area"] = true
	g["here"] = not hub.in_town and _foes_at(main.get_player_world_pos()) == fid
	g["pos"] = _field_pos(fid)
	return g


## その場所に出る敵の、元の場所
func _foes_at(p: Vector2) -> String:
	if hub.TOWN.contains(p):
		return ""
	var s: Dictionary = main.layout.sample_field(p)
	var f := String(s.get("foes", ""))
	return f if f != "" else String(s.get("primary", ""))


## 今いる所からいちばん近い、その場所。少し歩くまでは調べ直さない
func _field_pos(fid: String) -> Vector2:
	var wp: Vector2 = main.get_player_world_pos()
	var had: Dictionary = _field_spots.get(fid, {})
	if not had.is_empty() and wp.distance_to(had["from"]) < 900.0:
		return had["pos"]
	var a: Array = C.field_of(fid).get("center_px", [0, 0])
	var best := Vector2(float(a[0]), float(a[1]))
	if fid == "inside_out":
		best = main.layout.hidden_center
	var top := wp.distance_to(best)
	var r := 700.0
	while r < minf(top, 60000.0):
		var hit := false
		for i in range(16):
			var p := wp + Vector2.from_angle(TAU * float(i) / 16.0) * r
			# 境目ぎりぎりではなく、少し中へ入った所を指す
			if _foes_at(p) == fid and _foes_at(p + (p - wp).normalized() * 500.0) == fid:
				best = p + (p - wp).normalized() * 300.0
				hit = true
				break
		if hit:
			break
		r *= 1.25
	if _foes_at(best) != fid:
		# 真ん中に街がある場所では、街の外の、こちら側を指す
		var base := (wp - best).angle() if wp.distance_to(best) > 1.0 else PI * 0.5
		for i in range(96):
			var q := best + Vector2.from_angle(base + TAU * float(i % 12) / 12.0) * (1300.0 + 500.0 * float(i / 12))
			if _foes_at(q) == fid:
				best = q
				break
	_field_spots[fid] = {"from": wp, "pos": best}
	return best


func _who_pos(id: String) -> Vector2:
	if id == "receptionist":
		return _station("reception")
	var p: Dictionary = hub.folk.person(id)
	if not p.is_empty():
		return p["pos"]
	p = hub.residents.person(id)
	return NONE if p.is_empty() else hub.residents.where(p)


func _station(id: String, town: String = "") -> Vector2:
	for s in hub.TOWN.stations_of(town if town != "" else hub.TOWN.MAIN_ID):
		if String(s["id"]) == id:
			return Vector2(float(s["pos"][0]), float(s["pos"][1]))
	return NONE


func _nearest_town(list: Array) -> Dictionary:
	var wp: Vector2 = main.get_player_world_pos()
	var best := {}
	var bd := INF
	for tw in list:
		var dd := wp.distance_to(hub.TOWN.center(tw))
		if dd < bd:
			bd = dd
			best = tw
	return best


func _path_pos() -> Vector2:
	var wp: Vector2 = main.get_player_world_pos()
	var best := NONE
	for q in main.layout._paths:
		var a: Vector2 = main.layout._center_of(int(q["spheres"][0]))
		var b: Vector2 = main.layout._center_of(int(q["spheres"][1]))
		var seen: Dictionary = main.layout.path_at((a + b) * 0.5)
		if seen.is_empty():
			continue
		var p := Geometry2D.get_closest_point_to_segment(wp, seen["a"], seen["b"])
		if best == NONE or wp.distance_to(p) < wp.distance_to(best):
			best = p
	return best


func _gesture_name(id: String) -> String:
	for g in C.dict("emotes.json").get("gestures", []):
		if String(g["id"]) == id:
			return String(g["name"])
	return ""


## ワープを使うと近くなる時の、行き先。使わないほうが早ければ空
func shortcut(g: Dictionary) -> Dictionary:
	if g.is_empty() or Vector2(g["pos"]) == NONE or bool(g["here"]) or indoors():
		return {}
	var to: Vector2 = g["pos"]
	var walk: float = main.get_player_world_pos().distance_to(to)
	var best := {"name": "受付の街", "pos": Vector2(0, 430), "d": to.length()}
	for k in ws.d["doors"].keys():
		var a: Array = ws.d["doors"][k]["pos"]
		var p := Vector2(float(a[0]), float(a[1])) + Vector2(0, 60)
		if p.distance_to(to) < float(best["d"]):
			best = {"name": String(ws.d["doors"][k]["name"]), "pos": p, "d": p.distance_to(to)}
	return best if walk > 5000.0 and float(best["d"]) < walk * 0.6 else {}


func indoors() -> bool:
	return hub.life.rooms.active() or hub.court.running


## 右上に出す、方角と時間の1行
func way_line(g: Dictionary) -> String:
	if indoors() or g.is_empty():
		return ""
	if bool(g["here"]):
		return "この辺りにいます" if not String(g["key"]) in ["signs"] else "この辺りです"
	if Vector2(g["pos"]) == NONE:
		return ""
	var d: float = main.get_player_world_pos().distance_to(g["pos"])
	return "すぐそこです" if d < 170.0 else hub.way_to(g["pos"])


func has_arrow() -> bool:
	return not goal.is_empty() and Vector2(goal["pos"]) != NONE and not bool(goal["here"]) and not indoors() and main.get_player_world_pos().distance_to(goal["pos"]) >= 170.0


# ================ 行き先の上の印
func _draw() -> void:
	if goal.is_empty() or bool(goal["area"]) or Vector2(goal["pos"]) == NONE or indoors():
		return
	var p: Vector2 = goal["pos"]
	if p.distance_to(main.get_player_world_pos()) > 1700.0:
		return
	var c := p + Vector2(0, -168.0 + sin(_t * 3.0) * 5.0)
	var tri := PackedVector2Array([c + Vector2(-16, -14), c + Vector2(16, -14), c + Vector2(0, 12)])
	draw_colored_polygon(tri, Color("#ffd34d"))
	tri.append(tri[0])
	draw_polyline(tri, Color("#1d1a26"), 3.0)
