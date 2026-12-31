extends RefCounted
## 技の入れ替え。4つの枠に入れる技を選び、2つの「型」を戦いの途中で切り替える。数値は data/config/kit.json。
## ps.kits = { 職業: { "on": 0か1, "sets": [[技1〜4], [技1〜4]] } }。空の文字は、職業の元の技。

const C := preload("res://scripts/systems/content.gd")


static func cfg() -> Dictionary:
	return C.dict("config/kit.json")


static func all() -> Array:
	return cfg().get("skills", [])


static func by_id(id: String) -> Dictionary:
	for x in all():
		if String(x["id"]) == id:
			return x
	return {}


static func slot_no(sid: String) -> int:
	return int(sid.right(1))


static func data(ps: RefCounted) -> Dictionary:
	var j := String(ps.job)
	if not ps.kits.has(j):
		var b: Array = ["", "", "", ""]
		for x in all():
			if known(ps, String(x["id"])) and b[int(x["slot"]) - 1] == "":
				b[int(x["slot"]) - 1] = String(x["id"])
		ps.kits[j] = {"on": 0, "sets": [["", "", "", ""], b]}
	return ps.kits[j]


## 覚えた技。レベルが下がっても(番号札の取り直し)、忘れない
static func known(ps: RefCounted, id: String) -> bool:
	return ps.kit_got.has(id)


static func in_slot(slot: int) -> Array:
	return all().filter(func(x: Dictionary) -> bool: return int(x["slot"]) == slot)


## 今の枠に入っている、入れ替えた技。元の技なら空
static func current(ps: RefCounted, sid: String) -> Dictionary:
	if ps == null or not ("kits" in ps) or not ps.kits.has(String(ps.job)):
		return {}
	var d: Dictionary = ps.kits[String(ps.job)]
	var id := String(d["sets"][int(d["on"])][slot_no(sid) - 1])
	return by_id(id) if id != "" and known(ps, id) else {}


## レベルで覚えた技を足す。新しく覚えた技を返す
static func learn(ps: RefCounted) -> Array:
	var out: Array = []
	for x in all():
		if int(ps.level) >= int(x["lv"]) and not known(ps, String(x["id"])):
			ps.kit_got[String(x["id"])] = true
			out.append(x)
	# 型2の空いた枠には、初めて覚えた技を入れておく。すぐに切り替えて試せる
	for x in out:
		var s: Array = data(ps)["sets"][1]
		if String(s[int(x["slot"]) - 1]) == "":
			s[int(x["slot"]) - 1] = String(x["id"])
	return out


static func put(ps: RefCounted, set_no: int, slot: int, id: String) -> bool:
	if id != "" and (not known(ps, id) or int(by_id(id).get("slot", 0)) != slot):
		return false
	data(ps)["sets"][set_no][slot - 1] = id
	return true


## 2つの型が違う時だけ、切り替えのボタンが出る
static func has_two(ps: RefCounted) -> bool:
	if ps == null or not ps.kits.has(String(ps.job)):
		return false
	var s: Array = ps.kits[String(ps.job)]["sets"]
	return s[0] != s[1]


static func on(ps: RefCounted) -> int:
	return int(data(ps)["on"])


## 待ち時間を覚えておく名前。同じ技なら、型を切り替えても待ち時間は同じ
static func cd_key(ps: RefCounted, set_no: int, slot: int) -> String:
	var id := String(data(ps)["sets"][set_no][slot - 1])
	return id if id != "" else "base%d" % slot


static func clean(d: Variant) -> Dictionary:
	var out := {}
	if not d is Dictionary:
		return out
	for j in d.keys():
		var x: Variant = d[j]
		if not (x is Dictionary and x.get("sets") is Array and x["sets"].size() == 2):
			continue
		var sets: Array = []
		for s in x["sets"]:
			var q: Array = ["", "", "", ""]
			for i in range(4):
				if s is Array and i < s.size() and int(by_id(String(s[i])).get("slot", 0)) == i + 1:
					q[i] = String(s[i])
			sets.append(q)
		out[String(j)] = {"on": clampi(int(x.get("on", 0)), 0, 1), "sets": sets}
	return out
