extends RefCounted
## 釣り、採集、図鑑、集める物の決まり。画面には触れない。

const C := preload("res://scripts/systems/content.gd")

const PLACES := {
	"満潮の放送中": "tide", "満潮の放送の後": "tide", "ページがめくれた直後": "page", "電話を3回無視した後": "ignored",
	"1分間、技を使わない": "quiet", "縫い目をほどいた直後": "seam", "、電話が切れた直後の木の下": "phone_cut", "朝、丘が寝返りを打った後": "hill",
	"ほかの59種類がそろうと釣れる": "all_fish",
}

var ws: RefCounted


func _init(p_ws: RefCounted) -> void:
	ws = p_ws


static func num(path: String, def: float = 0.0) -> float:
	return float(cfg(path, def))


static func cfg(path: String, def: Variant = null) -> Variant:
	var cur: Variant = C.dict("config/stage7.json")
	for k in path.split("/"):
		if cur is Dictionary and cur.has(k):
			cur = cur[k]
		else:
			return def
	return cur


static func file_of(kind: String) -> String:
	return "fish.json" if kind == "fish" else "gathering.json"


static func all(kind: String) -> Array:
	return C.array(file_of(kind)).filter(func(x: Dictionary) -> bool: return int(x.get("stage", 99)) <= C.stage())


# ---------------- 出る条件
static func fits(x: Dictionary, fid: String, part: String, weather: String, marks: Dictionary) -> bool:
	if String(x["field"]) != fid or not x["times"].has(part) or not x["weathers"].has(weather):
		return false
	var need := String(PLACES.get(String(x.get("place", "")), ""))
	return need == "" or bool(marks.get(need, false))


static func available(kind: String, fid: String, part: String, weather: String, marks: Dictionary) -> Array:
	return all(kind).filter(func(x: Dictionary) -> bool: return fits(x, fid, part, weather, marks))


## 図鑑に出す手がかり
static func hint(x: Dictionary, parts: Array = ["朝", "昼", "夕", "夜"]) -> String:
	var a := PackedStringArray()
	var place := String(x.get("place", "")).trim_prefix("、")
	if place != "":
		a.append(place)
	else:
		if x["times"].size() < parts.size():
			a.append("・".join(PackedStringArray(x["times"])))
		if x["weathers"].size() < 5:
			a.append("晴れの日は出ません" if not x["weathers"].has("晴れ") and x["weathers"].size() > 1 else "・".join(PackedStringArray(x["weathers"])))
	if a.is_empty():
		a.append("いつでも")
	return "、".join(a)


# ---------------- 釣る
func pick_fish(fid: String, part: String, weather: String, marks: Dictionary, bait: String = "") -> Dictionary:
	var list := available("fish", fid, part, weather, marks)
	if list.is_empty():
		return {}
	if bait != "":
		var better := list.filter(func(x: Dictionary) -> bool: return String(x["rarity"]) != "普通")
		if better.size() > 0:
			list = better
	var pity := int(ws.d["pity"].get("fish_" + fid, 0))
	var by := {}
	for x in list:
		var r := String(x["rarity"])
		if not by.has(r):
			by[r] = []
		by[r].append(x)
	var w := {}
	var total := 0.0
	for r in by.keys():
		var v := num("fish/weights/" + r, 10)
		if r != "普通":
			v += float(pity) * num("fish/pity_pct", 3)
		if r == "幻" and bait == "phantom":
			v *= num("fish/bait_phantom_mult", 8)
		w[r] = v
		total += v
	var t := randf() * total
	for r in w.keys():
		t -= float(w[r])
		if t <= 0.0:
			var fresh: Array = by[r].filter(func(x: Dictionary) -> bool: return not ws.d["fish"].has(x["id"]))
			var pool: Array = fresh if fresh.size() > 0 and randf() < 0.5 else by[r]
			return pool[randi() % pool.size()]
	return list[0]


func size_cm(x: Dictionary) -> float:
	var a: Array = x.get("size_cm", [10, 20])
	return snappedf(lerpf(float(a[0]), float(a[1]), pow(randf(), 1.6)), 0.1)


## 釣った記録。{new, best} を返す
func record_fish(x: Dictionary, cm: float, where: String) -> Dictionary:
	var id := String(x["id"])
	var cur: Dictionary = ws.d["fish"].get(id, {"n": 0, "max": 0.0, "at": where})
	var res := {"new": int(cur["n"]) == 0, "best": cm > float(cur["max"])}
	cur["n"] = int(cur["n"]) + 1
	cur["max"] = maxf(float(cur["max"]), cm)
	ws.d["fish"][id] = cur
	var k := "fish_" + String(x["field"])
	ws.d["pity"][k] = 0 if String(x["rarity"]) != "普通" else int(ws.d["pity"].get(k, 0)) + 1
	return res


# ---------------- 採る
## 普通の採集地で、見つかりにくい物が混じる(続けて出ないほど、出やすくなる)
func pick_gather(base: Dictionary, part: String, weather: String, marks: Dictionary) -> Dictionary:
	if String(base["rarity"]) != "普通":
		return base
	var rare := available("gather", String(base["field"]), part, weather, marks).filter(func(x: Dictionary) -> bool: return String(x["rarity"]) != "普通")
	if rare.is_empty():
		return base
	var k := "gather_" + String(base["field"])
	var miss := int(ws.d["pity"].get(k, 0))
	if randf() * 100.0 < num("gather/rare_pct", 4) + float(miss) * num("gather/rare_pity_pct", 2):
		ws.d["pity"][k] = 0
		return rare[randi() % rare.size()]
	ws.d["pity"][k] = miss + 1
	return base


func add_gather(x: Dictionary, n: int, where: String) -> bool:
	var id := String(x["id"])
	var fresh: bool = not ws.d["gather"].has(id)
	var cur: Dictionary = ws.d["gather"].get(id, {"n": 0, "have": 0, "at": where})
	cur["n"] = int(cur["n"]) + n
	cur["have"] = int(cur["have"]) + n
	ws.d["gather"][id] = cur
	return fresh


func have(id: String) -> int:
	return int(ws.d["gather"].get(id, {}).get("have", 0))


# ---------------- 集める物の一覧
static func enemies() -> Array:
	return GameData.enemies.filter(func(e: Dictionary) -> bool: return int(e.get("stage", 99)) <= C.stage())


func groups() -> Array:
	var parts := 0
	for k in ws.d["radio"].keys():
		parts += int(ws.d["radio"][k])
	var seen := 0
	for e in enemies():
		if int(ws.d["kills"].get(String(e["id"]), 0)) > 0:
			seen += 1
	return [
		{"id": "enemy", "name": "敵の図鑑", "have": seen, "total": enemies().size()},
		{"id": "fish", "name": "魚の図鑑", "have": ws.d["fish"].size(), "total": all("fish").size()},
		{"id": "gather", "name": "採集物の図鑑", "have": ws.d["gather"].size(), "total": all("gather").size()},
		{"id": "lost", "name": "お忘れ物", "have": ws.d["lost_done"].size(), "total": C.array("lost_items.json").filter(func(x: Dictionary) -> bool: return int(x["stage"]) <= C.stage()).size()},
		{"id": "notice", "name": "お知らせ", "have": ws.d["notices"].size(), "total": C.array("notices.json").size()},
		{"id": "title", "name": "肩書き", "have": ws.d["titles"].size(), "total": C.array("titles.json").size()},
		{"id": "radio", "name": "途切れた放送", "have": parts, "total": 40},
		{"id": "head", "name": "頭", "have": ws.d["heads"].size() + 1, "total": C.array("heads.json").size()},
	]


static func tier(have_n: int, total: int) -> int:
	if have_n >= total:
		return 3
	return 2 if have_n * 2 >= total else (1 if have_n * 4 >= total else 0)


## 主人公の書き足し(埋まった割合で、1行ずつ増える)
func testimony(kind: String, have_n: int, total: int) -> Array:
	var ls: Array = C.dict("testimony.json").get(kind, [])
	return ls.slice(0, int(floor(4.0 * float(have_n) / float(maxi(1, total)))))


func nearly(kind: String) -> bool:
	for g in groups():
		if String(g["id"]) == kind:
			var left := int(g["total"]) - int(g["have"])
			return left > 0 and left * 4 <= int(g["total"])
	return false


## まだ受け取っていない区切りのごほうび [[集める物, 区切り 1〜3]]
func due() -> Array:
	var out := []
	for g in groups():
		var t := tier(int(g["have"]), int(g["total"]))
		for i in range(1, t + 1):
			if not ws.d["milestones"].has("%s_%d" % [g["id"], i]):
				out.append([g, i])
	return out


## まだ持っていない頭を1つ。すべてそろっていれば空
func new_head() -> Dictionary:
	var left := C.array("heads.json").filter(func(x: Dictionary) -> bool: return String(x["id"]) != "head_01" and not ws.d["heads"].has(x["id"]))
	if left.is_empty():
		return {}
	var x: Dictionary = left[randi() % left.size()]
	ws.d["heads"][String(x["id"])] = true
	return x


func new_title() -> Dictionary:
	var left := C.array("titles.json").filter(func(x: Dictionary) -> bool: return not ws.d["titles"].has(x["id"]))
	if left.is_empty():
		return {}
	var x: Dictionary = left[randi() % left.size()]
	ws.d["titles"][String(x["id"])] = true
	return x
