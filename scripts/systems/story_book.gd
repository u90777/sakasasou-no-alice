extends RefCounted
## サイドストーリー(data/side_stories.json)と、番号札の判(data/story_extra.json)の決まり。画面には触れない。
## 記録は ws.d["side"][話のid] = {"ep": 何話目, "on": 受けているか, "got": 進み, "seen": [済んだ相手]}

const C := preload("res://scripts/systems/content.gd")

var ws: RefCounted
var ps: RefCounted


func _init(p_ws: RefCounted, p_ps: RefCounted) -> void:
	ws = p_ws
	ps = p_ps
	for k in ["side", "stamps", "scenes"]:
		if not ws.d.has(k):
			ws.d[k] = {}


# ================ サイドストーリー
func stories() -> Array:
	return C.array("side_stories.json").filter(func(s: Dictionary) -> bool: return int(s.get("stage", 99)) <= C.stage())


func state(id: String) -> Dictionary:
	if not ws.d["side"].has(id):
		return {"ep": 0, "on": false, "got": 0, "seen": []}
	return ws.d["side"][id]


func started(id: String) -> bool:
	return ws.d["side"].has(id)


func finished(s: Dictionary) -> bool:
	return int(state(String(s["id"]))["ep"]) >= s["episodes"].size()


func finished_count() -> int:
	return stories().filter(func(s: Dictionary) -> bool: return finished(s)).size()


func episode(s: Dictionary) -> Dictionary:
	var i := int(state(String(s["id"]))["ep"])
	return s["episodes"][i] if i < s["episodes"].size() else {}


func is_on(s: Dictionary) -> bool:
	return bool(state(String(s["id"]))["on"]) and not finished(s)


func active() -> Array:
	return stories().filter(func(s: Dictionary) -> bool: return is_on(s))


func need(s: Dictionary) -> int:
	return int(episode(s).get("task", {}).get("count", 1))


func progress(s: Dictionary) -> int:
	var t: Dictionary = episode(s).get("task", {})
	if String(t.get("type", "")) == "mat":
		return mini(need(s), ps.get_material_count(String(t["target"])))
	return mini(need(s), int(state(String(s["id"]))["got"]))


func ready(s: Dictionary) -> bool:
	return is_on(s) and progress(s) >= need(s)


## その相手から始まる話。2つ目以降は、前の話が終わってから
func story_of(giver: String) -> Dictionary:
	var last := {}
	for s in stories():
		if String(s["giver"]) == giver:
			last = s
			if not finished(s):
				return s
	return last


## 頭の上に出す印: "" なし / "offer" 話がある / "wait" 頼まれている / "ready" 報告できる
func mark_for(who: String) -> String:
	for s in active():
		var t: Dictionary = episode(s)["task"]
		if String(t["type"]) == "talk" and String(t["target"]) == who and not ready(s):
			return "ready"
	var own := story_of(who)
	if own.is_empty() or finished(own):
		return ""
	if ready(own):
		return "ready"
	return "wait" if is_on(own) else "offer"


## 話しかけた相手が、だれかの話の届け先なら、その話を返す
func talk_target(who: String) -> Dictionary:
	for s in active():
		var t: Dictionary = episode(s)["task"]
		if String(t["type"]) == "talk" and String(t["target"]) == who and not ready(s):
			return s
	return {}


func accept(s: Dictionary) -> bool:
	if is_on(s) or finished(s):
		return false
	var st := state(String(s["id"])).duplicate(true)
	st["on"] = true
	st["got"] = 0
	st["seen"] = []
	ws.d["side"][String(s["id"])] = st
	return true


## 1話を終える。ごほうびの内容を返す。
func complete(s: Dictionary) -> Dictionary:
	if not ready(s):
		return {}
	var e := episode(s)
	var t: Dictionary = e["task"]
	if String(t["type"]) == "mat" and not ps.consume_material(String(t["target"]), need(s)):
		return {}
	var st: Dictionary = ws.d["side"][String(s["id"])]
	st["ep"] = int(st["ep"]) + 1
	st["on"] = false
	st["got"] = 0
	st["seen"] = []
	var rw: Dictionary = e.get("reward", {})
	ps.dust += int(rw.get("dust", 0))
	ws.d["tickets"] = int(ws.d["tickets"]) + int(rw.get("ticket", 0))
	ps.state_changed.emit()
	return rw


## 出来事を受け取る。kind: kill / visit / talk / gesture / part / spot
func on_event(kind: String, key: String, n: int = 1) -> Array:
	var changed: Array = []
	for s in active():
		var t: Dictionary = episode(s)["task"]
		if String(t["type"]) != kind or ready(s):
			continue
		var st: Dictionary = ws.d["side"][String(s["id"])]
		var hit := false
		match kind:
			"visit":
				hit = t["targets"].has(key) and not st["seen"].has(key)
				if hit:
					st["seen"].append(key)
			"gesture":
				hit = "%s:%s" % [t["target"], t["gesture"]] == key
			"spot":
				hit = String(s["id"]) == key
			_:
				hit = String(t["target"]) in [key, "any"]
		if hit:
			st["got"] = mini(need(s), int(st["got"]) + n)
			changed.append(s)
	return changed


## 野で探す場所: 今見に行くもの
func spots() -> Array:
	var out: Array = []
	for s in active():
		var t: Dictionary = episode(s)["task"]
		if String(t["type"]) == "spot" and not ready(s):
			out.append({"story": s, "task": t, "pos": spot_pos(t)})
	return out


static func spot_pos(t: Dictionary) -> Vector2:
	var c: Array = C.field_of(String(t["field"])).get("center_px", [0, 0])
	return Vector2(float(c[0]) + float(t["offset"][0]), float(c[1]) + float(t["offset"][1]))


## 会話の台本を、画面へ渡す形にする。"@相手のid 文" は話す人を替え、"@- 文" は地の文。
static func script_lines(src: Array, names: Callable) -> Array:
	var out: Array = []
	for l in src:
		if l is Dictionary:
			var d: Dictionary = l.duplicate(true)
			var rs: Array = []
			for r in d.get("replies", []):
				rs.append(script_lines(r, names))
			d["replies"] = rs
			out.append(d)
		elif String(l).begins_with("@"):
			var sp := String(l).find(" ")
			var who := String(l).substr(1, sp - 1)
			var body := String(l).substr(sp + 1)
			out.append({"text": body, "name": "", "tex": ""} if who == "-" else {"text": body, "name": names.call(who), "tex": "npc_" + who})
		else:
			out.append(l)
	return out


# ================ 番号札の判
func stamp_count() -> int:
	return ws.d["stamps"].size()


## 窓口の人の最初の話。もう押してあれば空
func take_stamp(town: Dictionary) -> Array:
	var id := String(town["id"])
	if ws.d["stamps"].has(id):
		return []
	ws.d["stamps"][id] = true
	ps.dust += int(C.dict("story_extra.json").get("stamp_reward", {}).get("dust", 0))
	ps.state_changed.emit()
	return town["stamp"]


## 受付係に話しかけた時に出る、判の数の話。まだ聞いていない、いちばん早いもの
func stamp_scene() -> Dictionary:
	for x in C.dict("story_extra.json").get("stamps", []):
		if stamp_count() >= int(x["at"]) and not ws.d["scenes"].has(String(x["id"])):
			return x
	return {}


func next_stamp_need() -> int:
	for x in C.dict("story_extra.json").get("stamps", []):
		if not ws.d["scenes"].has(String(x["id"])):
			return int(x["at"])
	return 0
