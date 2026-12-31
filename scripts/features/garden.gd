extends RefCounted
## 花壇(段階11)。家の寝台8台に、種を1つずつ植える。閉じている間も育ち、枯れず、実ったまま待つ。
## 残り時間は秒で持ち、端末の時計が進んだ分だけ減らす。時計が戻っていたら、進みは0。記録は ws.d["garden"]。

const C := preload("res://scripts/systems/content.gd")

var days: Node2D
var hub: Node2D
var ws: RefCounted
var g: Dictionary


func _init(p_days: Node2D) -> void:
	days = p_days
	hub = days.hub
	ws = hub.ws
	g = ws.d["garden"]
	var n := int(C.dict("garden.json")["beds"])
	while g["beds"].size() < n:
		g["beds"].append({})


static func crops() -> Array:
	return C.dict("garden.json")["crops"]


static func crop(id: String) -> Dictionary:
	for c in crops():
		if String(c["id"]) == id:
			return c
	return {}


func seeds(id: String) -> int:
	return int(g["seeds"].get(id, 0))


func add_seed(id: String, n: int = 1) -> void:
	g["seeds"][id] = seeds(id) + n


func give_random() -> String:
	var l := crops().filter(func(c: Dictionary) -> bool: return days.fields().has(String(c["field"])))
	var c: Dictionary = l[randi() % l.size()] if l.size() > 0 else crops()[0]
	add_seed(String(c["id"]))
	return String(c["name"])


## 時計を合わせる。進んだ分だけ残りを減らす
func update() -> void:
	var now: float = days.now()
	var gone := maxf(0.0, now - float(g["at"])) if float(g["at"]) > 0.0 else 0.0
	g["at"] = now
	if gone <= 0.0:
		return
	for b in g["beds"]:
		if b.has("id"):
			b["left"] = maxf(0.0, float(b["left"]) - gone)


func bed(i: int) -> Dictionary:
	return g["beds"][i]


func ripe(i: int) -> bool:
	return bed(i).has("id") and float(bed(i)["left"]) <= 0.0


func ripe_count() -> int:
	var n := 0
	for i in range(g["beds"].size()):
		n += int(ripe(i))
	return n


func plant(i: int, id: String) -> bool:
	if not bed(i).is_empty() or seeds(id) <= 0:
		return false
	update()
	add_seed(id, -1)
	g["beds"][i] = {"id": id, "left": float(crop(id)["minutes"]) * 60.0, "wet": false}
	return true


## 水。残り時間が、1回だけ2割短くなる
func water(i: int) -> bool:
	var b := bed(i)
	if not b.has("id") or bool(b["wet"]) or ripe(i):
		return false
	update()
	b["wet"] = true
	b["left"] = float(b["left"]) * (1.0 - float(C.dict("config/stage11.json")["garden"]["water_pct"]) / 100.0)
	return true


## 収穫。[名前, 数] の一覧を返す。同じ種が1つ戻る
func harvest(i: int) -> Array:
	if not ripe(i):
		return []
	var c := crop(String(bed(i)["id"]))
	var out := []
	var l: Array = c["harvest"].duplicate()
	if randf() * 100.0 < float(c["rare"]["pct"]):
		l.append({"id": c["rare"]["id"], "name": c["rare"]["name"], "count": 1})
	for h in l:
		hub.life.col.add_gather(C.by_id("gathering.json", String(h["id"])), int(h["count"]), String(c["field"]))
		out.append([String(h["name"]), int(h["count"])])
	add_seed(String(c["id"]))
	g["done"][String(c["id"])] = int(g["done"].get(String(c["id"]), 0)) + 1
	g["beds"][i] = {}
	return out


## 野で採集した時、5%で、その場所の種
func on_gather(field: String) -> void:
	if randf() * 100.0 >= float(C.dict("config/stage11.json")["garden"]["seed_pct"]):
		return
	for c in crops():
		if String(c["field"]) == field:
			add_seed(String(c["id"]))
			days.tell("花壇の種「%s」が、まじっていました\n家の花壇に植えられます" % c["name"])


static func time_text(sec: float) -> String:
	var m := int(ceil(sec / 60.0))
	return "あと%d時間%d分" % [m / 60, m % 60] if m >= 60 else "あと%d分" % maxi(1, m)


# ---------------- 絵
func paint(ci: CanvasItem, p: Vector2, i: int, t: float) -> void:
	var b := bed(i)
	if not b.has("id"):
		return
	var ink := Color("#1d1a26")
	var c := crop(String(b["id"]))
	var k := 1.0 - float(b["left"]) / (float(c["minutes"]) * 60.0)
	var at := p + Vector2(0, -40)
	if ripe(i):
		var sw := sin(t * 1.6 + i) * 2.0
		for j in range(3):
			var tx := C.tex(String(c["harvest"][j]["id"]))
			if tx != null:
				ci.draw_texture_rect(tx, Rect2(at + Vector2(-44 + j * 24 + sw, -44 - (10 if j == 1 else 0)), Vector2(40, 40)), false)
		ci.draw_arc(at + Vector2(0, -22), 40.0, 0.0, TAU, 28, Color(1.0, 0.9, 0.5, 0.45 + 0.3 * sin(t * 2.0)), 3.0)
		return
	var h := lerpf(8.0, 46.0, clampf(k, 0.0, 1.0))
	for j in range(3):
		var q := at + Vector2(-20 + j * 20, 0)
		var tip := q + Vector2(sin(t * 1.3 + j + i) * 2.0, -h * (1.0 if j == 1 else 0.75))
		ci.draw_line(q, tip, ink, 6.0)
		ci.draw_line(q, tip, Color("#6fae6a"), 3.0)
		if k > 0.3:
			for s in [-1.0, 1.0]:
				var l := q.lerp(tip, 0.6)
				ci.draw_circle(l + Vector2(s * 7.0, -3), 5.5, ink)
				ci.draw_circle(l + Vector2(s * 7.0, -3), 3.8, Color("#8fd08a"))
		if k > 0.75:
			ci.draw_circle(tip, 6.5, ink)
			ci.draw_circle(tip, 4.5, Color(String(C.field_of(String(c["field"])).get("colors", {}).get("accent", "#e7c98a"))))
	if bool(b["wet"]):
		ci.draw_circle(p + Vector2(28, -26), 4.0, Color("#8fc4e8"))
