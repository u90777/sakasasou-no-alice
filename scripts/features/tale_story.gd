extends "res://scripts/features/main_story.gd"
## 住人の過去の話(data/tales.json)。1人2話ずつと、全部見た後の1話。話しかけると始まり、本編と並べて進められる。
## 記録は ws.d["tales"] = {"on": いま進めている話, "done": {終わった話}, "st": {話: {"step", "got"}}}。途中で別の話に替えても、続きから戻れる。


func _ready_state() -> void:
	if not ws.d.has("tales"):
		ws.d["tales"] = {}
	var m: Dictionary = ws.d["tales"]
	var first := {"on": "", "done": {}, "st": {}}
	for k in first:
		if not m.has(k):
			m[k] = first[k]


static func all() -> Array:
	return C.dict("tales.json").get("tales", [])


static func by_id(id: String) -> Dictionary:
	for c in all():
		if String(c["id"]) == id:
			return c
	return {}


func chapters() -> Array:
	return all()


func at() -> int:
	return ws.d["tales"]["done"].size()


func on_id() -> String:
	return String(ws.d["tales"]["on"])


func state() -> Dictionary:
	return state_of(on_id())


func state_of(id: String) -> Dictionary:
	var st: Dictionary = ws.d["tales"]["st"]
	if id == "":
		return {"step": 0, "got": []}
	if not st.has(id):
		st[id] = {"step": 0, "got": []}
	return st[id]


func started(id: String) -> bool:
	return int(ws.d["tales"]["st"].get(id, {}).get("step", 0)) > 0


func done(id: String) -> bool:
	return ws.d["tales"]["done"].has(id)


func chapter() -> Dictionary:
	return by_id(on_id())


## 話しかけると始められるか
func ready_to(c: Dictionary) -> bool:
	if C.stage() < 9 or done(String(c["id"])) or hub.story.at() < int(c["after"]):
		return false
	var who := String(c["who"])
	if who != "receptionist" and not ws.d["heard"].has(who):
		return false
	var need := String(c.get("need", ""))
	return (need == "" or ws.d["story"].has(need)) and c.get("all", []).all(func(x: String) -> bool: return done(x))


## この人が次に話してくれる話。1話ずつ順に出る
func next_of(who: String) -> Dictionary:
	for c in all():
		if String(c["who"]) == who and not done(String(c["id"])):
			return c if ready_to(c) else {}
	return {}


## 一覧に出す、始められる話と、途中の話
func open_list() -> Array:
	return all().filter(func(c: Dictionary) -> bool: return started(String(c["id"])) and not done(String(c["id"])) or String(next_of(String(c["who"])).get("id", "")) == String(c["id"]))


func turn_on(id: String) -> void:
	if on_id() == id:
		return
	if not walking.is_empty():
		end_walk()
	_peace(false)
	held = 0.0
	_order = []
	_picked = []
	ws.d["tales"]["on"] = id
	hub.objects.rebuild()


func key() -> String:
	return "tale:" + on_id()


func tag() -> String:
	return "過去の話"


func heading(c: Dictionary) -> String:
	return "「%s」" % c["title"]


## 一覧の1行。まだ進めていない話は、始める人の所を指す
func goal_of(id: String) -> Dictionary:
	var c := by_id(id)
	if c.is_empty() or done(id):
		return {}
	if on_id() == id:
		return goal()
	var s: Dictionary = c["steps"][mini(int(state_of(id)["step"]) if started(id) else 0, c["steps"].size() - 1)]
	return hub.guide._goal("tale:" + id, tag(), heading(c), String(s["goal"]), "", hub.guide._who_pos(String(c["who"])) if not started(id) else NONE)


func talk(who: String) -> bool:
	if super.talk(who):
		return true
	var c := next_of(who)
	if c.is_empty() or String(c["id"]) == on_id():
		return false
	var id := String(c["id"])
	if started(id):
		# 途中だった話に、戻る
		turn_on(id)
		hub.guide.choose("tale:" + id)
		return super.talk(who)
	turn_on(id)
	hub.guide.choose("tale:" + id)
	return super.talk(who)


func mark(who: String, other: String) -> String:
	if kind() == "talk" and String(step()["who"]) == who:
		return "story"
	var c := next_of(who)
	return "story" if not c.is_empty() and not started(String(c["id"])) else other


func _finish(c: Dictionary) -> void:
	var id := String(c["id"])
	ws.d["tales"]["done"][id] = true
	ws.d["tales"]["st"].erase(id)
	ws.d["tales"]["on"] = ""
	flags()["done_" + id] = 1
	var ps: RefCounted = main.player_state
	var r: Dictionary = c["reward"]
	ps.dust += int(r["dust"])
	ws.d["tickets"] = int(ws.d["tickets"]) + int(r["ticket"])
	ps.add_exp(ps.calc_kill_exp(maxi(int(ps.level), int(c["level"]))) * 15)
	ps.state_changed.emit()
	AudioManager.play_sfx("quest_done", 0.0, -4.0)
	hub.guide.choose(hub.guide.MAIN)
	main.hud.show_banner("過去の話「%s」が終わりました(%d/%d)\n銀貨+%d、縮尺の切符+%d" % [c["title"], at(), all().size(), int(r["dust"]), int(r["ticket"])], 5.0)


func reread_list() -> Array:
	return all().filter(func(c: Dictionary) -> bool: return done(String(c["id"])))
