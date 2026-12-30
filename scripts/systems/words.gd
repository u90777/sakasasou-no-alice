extends RefCounted
## 役所に売った言葉(段階8)。売ると、景色からその言葉の物が消える。いつでも同じ値段で買い戻せる。
## 合図、操作、敵の見た目、体力の表示は、どの言葉を売っても変わらない。

const C := preload("res://scripts/systems/content.gd")

var ws: RefCounted


func _init(p_ws: RefCounted) -> void:
	ws = p_ws


static func list() -> Array:
	return C.dict("words.json").get("words", [])


static func by_id(id: String) -> Dictionary:
	for w in list():
		if String(w["id"]) == id:
			return w
	return {}


func sold(id: String) -> bool:
	return ws.d["words_sold"].has(id)


func sell(id: String) -> bool:
	if sold(id) or by_id(id).is_empty():
		return false
	ws.d["words_sold"][id] = true
	ws.d["coins"] = int(ws.d["coins"]) + int(by_id(id)["price"])
	return true


func buy_back(id: String) -> bool:
	var c := int(by_id(id).get("price", 0))
	if not sold(id) or int(ws.d["coins"]) < c:
		return false
	ws.d["coins"] = int(ws.d["coins"]) - c
	ws.d["words_sold"].erase(id)
	return true


## お知らせや放送の文。「月曜日」を売っていると、日曜日が2回出る
func text(t: String) -> String:
	return t.replace("月曜", "日曜") if sold("word_07") else t


func resident_name(n: String) -> String:
	return "どなたか" if sold("word_05") else n


func price(n: int) -> String:
	return "　　" if sold("word_08") else "お釣り%d" % n
