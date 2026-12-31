extends RefCounted
## ボタン(段階10)。装備の穴に縫い付ける。性能=等級1の値×等級。付け外しは無料で、何もなくならない。
## 持っているボタンは ps.buttons に「id:等級 -> 数」、付けた物は装備の sockets に {id, g} で入る。

const C := preload("res://scripts/systems/content.gd")


static func data() -> Dictionary:
	return C.dict("buttons.json")


static func list() -> Array:
	return data().get("buttons", [])


static func by_id(id: String) -> Dictionary:
	for b in list():
		if String(b["id"]) == id:
			return b
	return {}


static func max_grade() -> int:
	return int(data().get("grades", 6))


static func key(id: String, g: int) -> String:
	return "%s:%d" % [id, g]


static func split(k: String) -> Array:
	var p := k.split(":")
	return [p[0], int(p[1])]


## 珍しさから決めるので、前の版で拾った装備にも穴がある
static func holes(item: Dictionary) -> int:
	return int(data().get("holes", {}).get(String(item.get("rarity", "普通")), 1)) if C.stage() >= 10 else 0


static func sewn(item: Dictionary) -> Array:
	return item.get("sockets", []).filter(func(x: Variant) -> bool: return x is Dictionary and x.has("id"))


static func value(id: String, g: int) -> float:
	return float(by_id(id).get("grade_1", 0.0)) * float(g)


static func fits(id: String, slot: String) -> bool:
	return String(by_id(id).get("slot", "")).contains(slot)


static func mods(item: Dictionary) -> Dictionary:
	var out := {}
	for x in sewn(item):
		var st := String(by_id(String(x["id"])).get("stat", ""))
		out[st] = float(out.get(st, 0.0)) + value(String(x["id"]), int(x["g"]))
	return out


static func give(ps: RefCounted, id: String, g: int, n: int = 1) -> void:
	var k := key(id, g)
	ps.buttons[k] = int(ps.buttons.get(k, 0)) + n
	ps.button_best = maxi(int(ps.button_best), g)
	ps.state_changed.emit()


static func give_any(ps: RefCounted, g: int, n: int = 1) -> Array:
	var out := []
	for i in range(n):
		var b: Dictionary = list()[randi() % list().size()]
		give(ps, String(b["id"]), g)
		out.append("%s(等級%d)" % [b["name"], g])
	return out


static func count(ps: RefCounted, id: String, g: int) -> int:
	return int(ps.buttons.get(key(id, g), 0))


static func count_grade(ps: RefCounted, g: int) -> int:
	var n := 0
	for k in ps.buttons.keys():
		if int(split(k)[1]) == g:
			n += int(ps.buttons[k])
	return n


static func take(ps: RefCounted, k: String, n: int = 1) -> bool:
	var have := int(ps.buttons.get(k, 0))
	if have < n:
		return false
	if have == n:
		ps.buttons.erase(k)
	else:
		ps.buttons[k] = have - n
	return true


static func can_sew(ps: RefCounted, item: Dictionary, id: String, g: int) -> bool:
	return count(ps, id, g) > 0 and fits(id, String(item.get("slot", ""))) and sewn(item).size() < holes(item) \
		and not sewn(item).any(func(x: Dictionary) -> bool: return String(x["id"]) == id)


static func sew(ps: RefCounted, item: Dictionary, id: String, g: int) -> bool:
	if not can_sew(ps, item, id, g) or not take(ps, key(id, g)):
		return false
	var l := sewn(item)
	l.append({"id": id, "g": g})
	item["sockets"] = l
	_changed(ps, item)
	return true


static func unsew(ps: RefCounted, item: Dictionary, i: int) -> bool:
	var l := sewn(item)
	if i < 0 or i >= l.size():
		return false
	give(ps, String(l[i]["id"]), int(l[i]["g"]))
	l.remove_at(i)
	item["sockets"] = l
	_changed(ps, item)
	return true


## 分解する時と売る時に、先に全部外す。外した数を返す
static func strip(ps: RefCounted, item: Dictionary) -> int:
	var n := sewn(item).size()
	for x in sewn(item):
		give(ps, String(x["id"]), int(x["g"]))
	item["sockets"] = []
	return n


static func _changed(ps: RefCounted, item: Dictionary) -> void:
	ps.equipment_changed.emit(String(item.get("slot", "")))
	ps.inventory_changed.emit()
	ps.state_changed.emit()


## まとめる: 同じ等級の3個(keys)で、want の1つ上を1個。失敗しない
static func merge(ps: RefCounted, keys: Array, want: String) -> bool:
	if keys.size() != 3 or by_id(want).is_empty():
		return false
	var g := int(split(keys[0])[1])
	var need := {}
	for k in keys:
		if int(split(k)[1]) != g:
			return false
		need[k] = int(need.get(k, 0)) + 1
	if g >= max_grade():
		return false
	for k in need.keys():
		if int(ps.buttons.get(k, 0)) < int(need[k]):
			return false
	for k in need.keys():
		take(ps, k, int(need[k]))
	give(ps, want, g + 1)
	return true


## まとめる3個を、数の多い種類から選ぶ。欲しい種類は、なるべく残す
static func pick_three(ps: RefCounted, g: int, want: String) -> Array:
	var pool := []
	for k in ps.buttons.keys():
		var s := split(k)
		if int(s[1]) == g:
			pool.append([k, int(ps.buttons[k]) - (1 if String(s[0]) == want else 0)])
	pool.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var out := []
	for x in pool:
		while out.size() < 3 and int(x[1]) > 0:
			out.append(x[0])
			x[1] = int(x[1]) - 1
	if out.size() == 2 and count(ps, want, g) > 0:
		out.append(key(want, g))
	return out if out.size() == 3 else []


## ほどいた時のほこり。等級1が2、1つ上がるごとに3倍
static func dust_of(g: int) -> int:
	return int(2.0 * pow(3.0, float(g - 1)))


static func untie(ps: RefCounted, k: String, n: int) -> int:
	if not take(ps, k, n):
		return 0
	var d := dust_of(int(split(k)[1])) * n
	ps.dust += d
	ps.state_changed.emit()
	return d


static func grade_for(depth: int) -> int:
	if depth >= 10:
		return 2
	return 1 + randi() % 2 if depth >= 5 else 1


## 敵を倒した時。落ちるなら [id, 等級]
static func roll(depth: int, drop_pct_bonus: float, kind: String = "") -> Array:
	if C.stage() < 10:
		return []
	var g := 0
	if kind == "boss":
		g = 3
	elif kind == "rare":
		g = 2
	elif randf() * 100.0 < float(data().get("drop_pct", 4)) * (1.0 + drop_pct_bonus / 100.0):
		g = grade_for(depth)
	return [] if g == 0 else [String(list()[randi() % list().size()]["id"]), g]


static func line(id: String, g: int) -> String:
	var b := by_id(id)
	return "%s 等級%d  %s" % [b.get("name", ""), g, stat_text(String(b.get("stat", "")), value(id, g))]


const STAT_NAMES := {"attack_pct": "攻撃力", "crit_chance_pct": "会心率", "crit_damage_pct": "会心ダメージ", "attack_speed_pct": "攻撃の速さ", "skill_damage_pct": "技のダメージ", "cooldown_pct": "技の待ち時間", "max_hp_pct": "最大HP", "damage_reduce_pct": "受けるダメージ", "move_speed_pct": "歩く速さ", "heal_on_kill": "倒すと回復", "pickup_range_pct": "拾う範囲", "material_pct": "素材の量", "dust_pct": "銀貨の量", "exp_pct": "経験値", "button_drop_pct": "飾りボタンの出やすさ"}


static func stat_text(st: String, v: float) -> String:
	var minus: bool = st in ["cooldown_pct", "damage_reduce_pct"]
	var n := str(snappedf(absf(v), 0.1)).trim_suffix(".0")
	return "%s %s%s%s" % [STAT_NAMES.get(st, st), "-" if (v >= 0.0) == minus and v != 0.0 else "+", n, "" if st == "heal_on_kill" else "%"]
