extends RefCounted
## 職業(段階8)。剣士、魔法使い、弓使い。レベルは共通で、技の点は職業ごとに持つ。いつでも無料で変えられる。
## 技は skill_01〜skill_04 の4つの枠。段階10の上級職は ps.skill_swaps に、置き換える枠の技を入れるだけで済む。

const C := preload("res://scripts/systems/content.gd")
const SWORD := "swordsman"
const IDS := ["swordsman", "mage", "archer"]


static func data(id: String) -> Dictionary:
	for c in C.dict("classes.json").get("classes", []):
		if String(c["id"]) == id:
			return c
	return {}


static func cfg(id: String) -> Dictionary:
	return C.dict("config/stage8.json").get("job", {}).get(id, {})


## 枠の技 { name, mult, cooldown, effect }
static func skill(ps: RefCounted, sid: String) -> Dictionary:
	var base: Dictionary = GameData.skills_by_id.get(sid, {})
	if ps == null:
		return base
	if ps.skill_swaps.has(sid):
		return ps.skill_swaps[sid]
	if String(ps.job) == SWORD:
		return base
	var list: Array = data(String(ps.job)).get("skills", [])
	var i := int(sid.right(2)) - 1
	return list[i] if i < list.size() and list[i] is Dictionary else base


static func attack_range(ps: RefCounted, def: float) -> float:
	return def if ps == null or String(ps.job) == SWORD else float(data(String(ps.job)).get("attack_range", def))


static func icon(ps: RefCounted, sid: String) -> String:
	var pre := String(cfg(String(ps.job)).get("skill_icons", ""))
	return "" if pre == "" else pre + str(int(sid.right(2)))


## 技の樹の節の名前と説明。形は3つの職業で同じ
static func node(ps: RefCounted, id: int) -> Dictionary:
	var nd: Dictionary = GameData.skill_tree_nodes_by_id.get(id, {})
	if ps == null:
		return nd
	var over: Array = C.dict("config/stage8.json").get("job", {}).get("nodes", {}).get(String(ps.job), {}).get(str(id), [])
	if over.is_empty():
		return nd
	var out := nd.duplicate()
	out["name"] = over[0]
	out["rank_1"] = over[1]
	out["rank_2"] = over[2]
	return out


static func change(ps: RefCounted, id: String) -> bool:
	if not IDS.has(id) or String(ps.job) == id or C.stage() < 8:
		return false
	ps.job_trees[ps.job] = {"ranks": ps.skill_ranks.duplicate(), "branches": ps.skill_branches.duplicate()}
	ps.job = id
	var t: Dictionary = ps.job_trees.get(id, {})
	ps.skill_ranks = _ints(t.get("ranks", {}))
	ps.skill_branches = _ints(t.get("branches", {}))
	ps.equipment_changed.emit("skill_tree")
	ps.state_changed.emit()
	return true


static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[int(k)] = int(d[k])
	return out
