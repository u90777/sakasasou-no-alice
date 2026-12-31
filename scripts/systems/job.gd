extends RefCounted
## 職業(段階8)。剣士、魔法使い、弓使い。レベルは共通で、技の点は職業ごとに持つ。いつでも無料で変えられる。
## 技は skill_01〜skill_04 の4つの枠。段階10の上級職は ps.skill_swaps に、置き換える枠の技を入れるだけで済む。

const C := preload("res://scripts/systems/content.gd")
const KIT := preload("res://scripts/systems/kit.gd")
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
	var k: Dictionary = KIT.current(ps, sid)
	if not k.is_empty():
		return k
	return own_skill(ps, sid)


## 入れ替える前の、職業の元の技
static func own_skill(ps: RefCounted, sid: String) -> Dictionary:
	var base: Dictionary = GameData.skills_by_id.get(sid, {})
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
	var k: Dictionary = KIT.current(ps, sid)
	return String(k["icon"]) if not k.is_empty() else own_icon(ps, sid)


static func own_icon(ps: RefCounted, sid: String) -> String:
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
	ps.job_trees[ps.job] = {"ranks": ps.skill_ranks.duplicate(), "branches": ps.skill_branches.duplicate(), "order": ps.tree_order.duplicate(), "advanced": ps.advanced}
	ps.job = id
	var t: Dictionary = ps.job_trees.get(id, {})
	ps.skill_ranks = _ints(t.get("ranks", {}))
	ps.skill_branches = _ints(t.get("branches", {}))
	ps.tree_order = t.get("order", []).map(func(x: Variant) -> int: return int(x))
	ps.advanced = String(t.get("advanced", ""))
	apply_advanced(ps)
	ps.REBIRTH.refill(ps)
	ps.equipment_changed.emit("skill_tree")
	ps.state_changed.emit()
	return true


static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[int(k)] = int(d[k])
	return out


# ---------------- 上級職(段階10)。技2つを置き換え、特性が1つ増える。いつでも無料で変えられる
static func advanced_list(base: String) -> Array:
	return C.dict("classes.json").get("advanced", {}).get("classes", []).filter(func(x: Dictionary) -> bool: return String(x["base"]) == base)


static func advanced(id: String) -> Dictionary:
	for x in C.dict("classes.json").get("advanced", {}).get("classes", []):
		if String(x["id"]) == id:
			return x
	return {}


const SKILL_01 := ["強斬り", "夕立", "時計の針"]


static func apply_advanced(ps: RefCounted) -> void:
	ps.skill_swaps.clear()
	var a := advanced(String(ps.advanced))
	if a.is_empty() or String(a["base"]) != String(ps.job) or C.stage() < 10:
		ps.advanced = ""
		return
	for s in a["skills"]:
		var x: Dictionary = s.duplicate()
		var o: Dictionary = C.dict("config/stage10.json").get("advanced", {}).get("skills", {}).get(String(s["name"]), {})
		x.merge(o, true)
		ps.skill_swaps["skill_01" if SKILL_01.has(String(s["replaces"])) else "skill_02"] = x


static func set_advanced(ps: RefCounted, id: String) -> bool:
	if id != "" and (not ps.adv["got"].has(ps.job) or String(advanced(id).get("base", "")) != String(ps.job)):
		return false
	ps.advanced = id
	if id != "":
		ps.adv["tried"][id] = true
	apply_advanced(ps)
	ps.equipment_changed.emit("job")
	ps.state_changed.emit()
	return true


static func title(ps: RefCounted) -> String:
	return String(advanced(String(ps.advanced)).get("name", data(String(ps.job)).get("name", "")))
