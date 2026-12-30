extends RefCounted
## アイテム作りの決まり(data/recipes.json)。食べ物、餌、道具、家具。画面には触れない。

const C := preload("res://scripts/systems/content.gd")
const COL := preload("res://scripts/systems/collection.gd")

var ws: RefCounted
var ps: RefCounted
var col: RefCounted


func _init(p_ws: RefCounted, p_ps: RefCounted, p_col: RefCounted) -> void:
	ws = p_ws
	ps = p_ps
	col = p_col


static func recipes() -> Array:
	return C.dict("recipes.json").get("recipes", []).filter(func(r: Dictionary) -> bool: return int(r["stage"]) <= C.stage())


static func by_id(id: String) -> Dictionary:
	for r in C.dict("recipes.json").get("recipes", []):
		if String(r["id"]) == id:
			return r
	return {}


static func cat(r: Dictionary) -> String:
	return String(r.get("kind", r.get("category", "")))


static func parts(r: Dictionary) -> Array:
	return r.get("ingredients", r.get("materials", []))


# ---------------- 覚える条件
## [覚えたか, 手がかり]
func known(r: Dictionary) -> Array:
	match cat(r):
		"食べ物と餌":
			var i := int(String(r["id"]).trim_prefix("recipe_"))
			var need := i * 2
			return [ws.d["gather"].size() >= need, "採集物の図鑑が%d種類になると覚えます(今 %d)" % [need, ws.d["gather"].size()]]
		"道具":
			var eid := String(GameData.materials_by_id.get(String(parts(r)[0]["id"]), {}).get("enemy", ""))
			var n := int(ws.d["kills"].get(eid, 0))
			return [n >= 20, "「%s」を20体倒すと覚えます(今 %d)" % [GameData.enemies_by_id.get(eid, {}).get("name", "？"), n]]
	for p in parts(r):
		var e2 := String(GameData.materials_by_id.get(String(p["id"]), {}).get("enemy", ""))
		if e2 != "" and String(GameData.enemies_by_id[e2].get("class", "")) in ["rare", "boss"]:
			return [int(ws.d["kills"].get(e2, 0)) > 0, "「%s」を初めて倒すと覚えます" % GameData.enemies_by_id[e2]["name"]]
	for p in parts(r):
		if String(p["id"]).begins_with("gather_") and not ws.d["gather"].has(p["id"]):
			return [false, "材料にする採集物を、全部見つけると覚えます"]
	return [true, ""]


# ---------------- 材料
func have(id: String) -> int:
	return col.have(id) if id.begins_with("gather_") else ps.get_material_count(id)


func need(r: Dictionary, p: Dictionary) -> int:
	var n := int(p["count"])
	return int(ceil(float(n) * 0.5)) if cat(r) == "道具" and bool(ws.d["half"]) else n


func can_make(r: Dictionary) -> bool:
	if not known(r)[0]:
		return false
	if cat(r) in ["道具", "食べ物と餌"] and count(String(r["id"])) >= int(COL.num("tool_max", 10)):
		return false
	if cat(r) == "家具" and ws.d["furniture"].has(r["id"]) and int(ws.d["furniture"][r["id"]]) >= 9:
		return false
	for p in parts(r):
		if have(String(p["id"])) < need(r, p):
			return false
	return true


func count(id: String) -> int:
	return int(ws.d["tools"].get(id, 0))


func make(r: Dictionary) -> bool:
	if not can_make(r):
		return false
	for p in parts(r):
		var n := need(r, p)
		if String(p["id"]).begins_with("gather_"):
			var cur: Dictionary = ws.d["gather"][p["id"]]
			cur["have"] = int(cur["have"]) - n
		else:
			ps.consume_material(String(p["id"]), n)
	if cat(r) == "道具":
		ws.d["half"] = false
	if cat(r) == "家具":
		ws.bump("furniture", String(r["id"]))
	else:
		ws.bump("tools", String(r["id"]))
	return true
