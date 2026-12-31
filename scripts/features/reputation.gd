extends RefCounted
## 6つの集まりの評判(段階11)。上がるだけで、下がらない。記録は ws.d["rep"]。

const C := preload("res://scripts/systems/content.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")

var days: Node2D
var hub: Node2D
var ws: RefCounted
var ps: RefCounted
var r: Dictionary


func _init(p_days: Node2D) -> void:
	days = p_days
	hub = days.hub
	ws = hub.ws
	ps = days.ps
	r = ws.d["rep"]


static func cfg() -> Dictionary:
	return C.dict("config/stage11.json").get("rep", {})


static func groups() -> Array:
	return C.dict("reputation.json").get("groups", [])


static func info(id: String) -> Dictionary:
	for g in cfg()["groups"]:
		if String(g["id"]) == id:
			return g
	return {}


static func data(id: String) -> Dictionary:
	for g in groups():
		if String(g["id"]) == id:
			return g
	return {}


func points(id: String) -> int:
	return int(r["pt"].get(id, 0))


static func level_of(p: int) -> int:
	var lv := 0
	for x in C.dict("reputation.json")["levels"]:
		if p >= int(x):
			lv += 1
	return lv


func level(id: String) -> int:
	return level_of(points(id))


## 次の段までの点。いちばん上なら、次のボタンまで
func to_next(id: String) -> int:
	var ls: Array = C.dict("reputation.json")["levels"]
	var lv := level(id)
	if lv < ls.size():
		return int(ls[lv]) - points(id)
	var st := int(cfg()["after_step"])
	return st - (points(id) - int(ls[-1])) % st


func line(id: String) -> String:
	var lv := level(id)
	return "" if lv <= 0 else String(data(id)["lines"][lv - 1])


## 対象のことをした回数だけ、点を足す
func act(id: String, times: int = 1) -> void:
	if C.stage() >= 11 and times > 0:
		add(id, int(cfg()["per_act"]) * times)


func add(id: String, n: int) -> void:
	var before := points(id)
	var lv := level_of(before)
	r["pt"][id] = before + n
	var now := level(id)
	var nm := String(data(id)["name"])
	for l in range(lv + 1, now + 1):
		if l == 2:
			r["tickets"] = int(r["tickets"]) + int(cfg()["seed_tickets"])
		days.tell("%sの評判が%d段になりました\n「%s」\n%s" % [nm, l, data(id)["lines"][l - 1], reward(id, l)])
	# 5段の後は、1000点ごとにボタン1個
	var top := int(C.dict("reputation.json")["levels"][-1])
	var due := maxi(0, (points(id) - top) / int(cfg()["after_step"]))
	while int(r["extra"].get(id, 0)) < due:
		r["extra"][id] = int(r["extra"].get(id, 0)) + 1
		var got: Array = BUTTONS.give_any(ps, int(cfg()["after_grade"]), 1)
		days.tell("%sから、お礼の飾りボタンが届きました\n%s(等級%d)" % [nm, "、".join(PackedStringArray(got)), int(cfg()["after_grade"])])


static func reward(id: String, l: int) -> String:
	var i := info(id)
	match l:
		1:
			return "挨拶が変わりました"
		2:
			return "畑の種を%dつ選べます(受付の「届け出」)。百貨店に、品が1つ増えました" % int(cfg()["seed_tickets"])
		3:
			return "宝の地図を、毎回1枚もらえます(前にもらった宝を掘り出した後)"
		4:
			return "飾り「%s」と、集まりのたすきをもらいました。家の「模様替え」と「着せ替え」にあります" % i["decor"]
		5:
			return "呼び名「%s」が付き、「%s」に入れるようになりました" % [i["title"], i["room"]]
	return ""


func donate(id: String, dust: int) -> int:
	var per := int(cfg()["dust_per_point"])
	var n := mini(dust, int(ps.dust)) / per
	if n <= 0:
		return 0
	ps.dust -= n * per
	ps.state_changed.emit()
	add(id, n)
	hub.save("donate")
	return n


# ---------------- 数えるきっかけ
func on_note(ins: int) -> void:
	r["ins"][str(ins)] = true
	var now := float(ws.d["play_seconds"])
	if now - float(r["played"]) >= float(cfg()["perform_every_sec"]) or float(r["played"]) <= 0.0:
		r["played"] = maxf(now, 0.01)
		act("group_05")


## ボタンを縫った。付けたり外したりでは増えないよう、その装備に縫った数の新記録だけを数える
func on_sewn(item: Dictionary) -> void:
	var n: int = item.get("sockets", []).size()
	if n > int(item.get("sewn_max", 0)):
		item["sewn_max"] = n
		act("group_06")


# ---------------- ごほうび
## 評判3段: 前の地図の宝を掘り出したら、次の1枚
func map_ready(id: String) -> bool:
	return level(id) >= 3 and not days.maps.held().any(func(m: Dictionary) -> bool: return String(m["src"]) == id)


func take_map(id: String) -> String:
	if not map_ready(id):
		return ""
	if days.maps.full():
		return "地図は10枚までです。先に、どれかを掘り出してください"
	var m: Dictionary = days.maps.give(id)
	hub.save("map")
	return "地図をお渡しします。場所は「%s」です" % GameData.get_field_name(String(m["field"])) if not m.is_empty() else ""


func decor() -> Array:
	var out := []
	for g in cfg()["groups"]:
		if level(String(g["id"])) >= 4:
			out.append(String(g["decor_id"]))
	return out


func goods() -> Array:
	return cfg()["goods"].filter(func(g: Dictionary) -> bool: return level(String(g["group"])) >= 2)


func buy(g: Dictionary) -> String:
	var c := int(g["coins"])
	if int(ws.d["coins"]) < c:
		return ""
	var got := ""
	match String(g["id"]):
		"card":
			ws.d["daily"]["cards"] = int(ws.d["daily"]["cards"]) + 1
			got = "本日の依頼の札、1枚です"
		"rare_gather":
			var l: Array = C.array("gathering.json").filter(func(x: Dictionary) -> bool: return String(x["rarity"]) != "普通" and days.fields().has(String(x["field"])))
			if l.is_empty():
				return ""
			var x: Dictionary = l[randi() % l.size()]
			hub.life.col.add_gather(x, 1, String(x["field"]))
			got = "「%s」です" % x["name"]
		"button1", "button2":
			var gr := int(String(g["id"]).right(1))
			got = "「%s」等級%dです" % ["、".join(PackedStringArray(BUTTONS.give_any(ps, gr, 1))), gr]
		"map":
			if days.maps.full():
				return "地図は10枚までです"
			days.maps.give("shop")
			got = "宝の地図、1枚です。「メニュー」の「宝の地図」で見られます"
		"seed":
			got = "「%s」です" % days.garden.give_random()
	if got != "":
		ws.d["coins"] = int(ws.d["coins"]) - c
		act("group_03")
		ps.state_changed.emit()
		hub.save("market")
	return got


## 5段の部屋
func enter_room(id: String) -> bool:
	if level(id) < 5 or hub.is_busy():
		return false
	var i := info(id)
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var col := Color(String(i["color"]))
	var props := []
	for k in range(i["props"].size()):
		props.append({"tex": String(i["props"][k]), "pos": p + Vector2(-330 + 660 * k, -130), "size": 150.0})
	props.append({"tex": String(i["decor_id"]), "pos": p + Vector2(-200, 90), "size": 110.0})
	props.append({"tex": "sofa", "pos": p + Vector2(210, 110), "size": 150.0})
	hub.life.rooms.enter({"title": "%s(%s)" % [i["room"], data(id)["name"]], "size": Vector2(1040, 640), "floor": "ground_parlor_day", "tint": Color.WHITE.lerp(col, 0.35), "wall": "#" + col.darkened(0.25).to_html(false), "props": props,
		"items": [{"key": "rep_host", "kind": "rep_host", "id": id, "pos": p + Vector2(0, -90), "tex": String(i["tex"]), "label": "話しかける", "size": 150.0, "caption": String(data(id)["name"])},
			{"key": "rep_rest", "kind": "rep_rest", "pos": p + Vector2(210, 130), "tex": "", "label": "ひと休みする", "size": 10.0}]})
	return true
