extends RefCounted
## 番号札の取り直し(段階10)。戻るのは、レベルと、レベルでもらった技の点だけ。
## 強化は足し算で、いつでも無料で振り直せる。技の振り方は ps.plans に覚え、上がるたびに同じ順で入れ直す。

const C := preload("res://scripts/systems/content.gd")
const TREE := preload("res://scripts/systems/skill_tree_system.gd")


static func data() -> Dictionary:
	return C.dict("rebirth.json")


static func boosts() -> Array:
	return data().get("boosts", [])


## 次に取り直すのに要る深さ
static func need_depth(ps: RefCounted) -> int:
	return mini(15, 3 * (int(ps.rebirths) + 1))


static func ready(ps: RefCounted, ws: RefCounted) -> bool:
	return C.stage() >= 10 and int(ps.level) >= int(ps.GROWN) and int(ws.d["depth_open"]) >= need_depth(ps)


static func points(ps: RefCounted) -> int:
	return int(ps.rebirths) * int(data().get("points_per_rebirth", 3)) + level_points(ps)


## レベル20を超えてから、決まったレベルごとに1点。いちばん高く上がったレベルで数えるので、転生しても減らない
static func level_points(ps: RefCounted) -> int:
	return level_points_at(maxi(int(ps.best_level), int(ps.level)))


static func level_points_at(lv: int) -> int:
	return maxi(0, lv - 20) / int(data().get("levels_per_point", 4))


static func used(ps: RefCounted) -> int:
	var n := 0
	for v in ps.cores.values():
		n += int(v)
	return n


static func left(ps: RefCounted) -> int:
	return points(ps) - used(ps)


static func put(ps: RefCounted, id: String, n: int = 1) -> bool:
	for b in boosts():
		if String(b["id"]) != id:
			continue
		var v := int(ps.cores.get(id, 0)) + n
		if v < 0 or n > left(ps) or (b.get("max_points") != null and v > int(b["max_points"])):
			return false
		ps.cores[id] = v
		ps.equipment_changed.emit("cores")
		ps.state_changed.emit()
		return true
	return false


static func mods(ps: RefCounted) -> Dictionary:
	var out := {}
	for b in boosts():
		var v := int(ps.cores.get(String(b["id"]), 0))
		if v > 0:
			out[String(b["stat"])] = float(b["per_point_pct"]) * float(v)
	return out


## 取り直す。記録に書くのは呼んだ側で、書き込みは1回なので、途中で終わっても前か後のどちらかになる
static func do(ps: RefCounted) -> void:
	ps.plans[ps.job] = plan_of(ps.skill_ranks, ps.skill_branches, ps.tree_order)
	for j in ps.job_trees.keys():
		var t: Dictionary = ps.job_trees[j]
		var r := _ints(t.get("ranks", {}))
		if not r.is_empty():
			ps.plans[j] = plan_of(r, _ints(t.get("branches", {})), [])
	ps.job_trees.clear()
	ps.skill_ranks.clear()
	ps.skill_branches.clear()
	ps.tree_order.clear()
	ps.rebirths = int(ps.rebirths) + 1
	ps.level = 1
	ps.exp = 0
	refill(ps)
	ps.equipment_changed.emit("skill_tree")
	ps.state_changed.emit()


static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[int(k)] = int(d[k])
	return out


## 入れた順の一覧 [[節, 枝], …]。順の記録がない古い振り方は、つながる順に並べ直す
static func plan_of(ranks: Dictionary, branches: Dictionary, order: Array) -> Array:
	var have := {}
	for x in order:
		have[int(x)] = int(have.get(int(x), 0)) + 1
	var list: Array = order.duplicate()
	if have != ranks:
		list = []
		var got := {}
		var rest := ranks.duplicate()
		var go := true
		while go:
			go = false
			for id in range(1, 11):
				if int(rest.get(id, 0)) <= 0:
					continue
				if id == 1 or got.has(id) or TREE.get_neighbors(id, GameData).any(func(n: int) -> bool: return got.has(n)):
					got[id] = true
					rest[id] = int(rest[id]) - 1
					list.append(id)
					go = true
	return list.map(func(id: Variant) -> Array: return [int(id), int(branches.get(int(id), -1))])


## 覚えた順の続きを、残っている点の分だけ入れる。入れた数を返す
static func refill(ps: RefCounted) -> int:
	var plan: Array = ps.plans.get(ps.job, [])
	var n := 0
	while not plan.is_empty() and TREE.get_available_points(ps) > 0:
		var x: Array = plan[0]
		if not TREE.invest(int(x[0]), ps, GameData, int(x[1])):
			plan.clear()
			break
		plan.pop_front()
		n += 1
	if plan.is_empty():
		ps.plans.erase(ps.job)
	return n
