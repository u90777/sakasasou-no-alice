extends RefCounted
## 実績(段階9で24個、段階10で5個、段階11で9個)。ごほうびは、会の印だけ。強さは変わらない。

const C := preload("res://scripts/systems/content.gd")

var hub: Node2D
var ws: RefCounted
var ps: RefCounted


func _init(p_hub: Node2D) -> void:
	hub = p_hub
	ws = hub.ws
	ps = hub.main.player_state


static func list() -> Array:
	return C.array("achievements.json").filter(func(x: Dictionary) -> bool: return int(x["stage"]) <= C.stage())


func _group(id: String) -> Array:
	for g in hub.life.col.groups():
		if String(g["id"]) == id:
			return [int(g["have"]), int(g["total"])]
	return [0, 1]


## [今の数, 必要な数]
func progress(id: String) -> Array:
	var kills := int(hub.main.kill_count)
	match id:
		"ach_01": return [kills, 1]
		"ach_02": return [kills, 1000]
		"ach_03": return [kills, 10000]
		"ach_04": return [int(float(ws.d["walked"]) / 10800.0), 480]
		"ach_05": return [int(ws.d["marks9"].has("edge")), 1]
		"ach_06": return [int(ws.d["marks9"].has("blank")), 1]
		"ach_07": return [int(ws.d["judge_wins"]), 1]
		"ach_08": return [int(ws.d["judge_wins"]), 10]
		"ach_09": return [int(ws.d["marks9"].has("clean_judge")), 1]
		"ach_10": return _group("enemy")
		"ach_11": return _group("fish")
		"ach_12": return _group("gather")
		"ach_13": return _group("lost")
		"ach_14": return _group("notice")
		"ach_15": return [ws.d["keys_opened"].size(), C.array("keys.json").size()]
		"ach_16": return [ws.d["heads"].size() + 1, C.array("heads.json").size()]
		"ach_17": return [maxi(int(ps.depth), int(ws.d["marks9"].get("depth", 0))), 10]
		"ach_18": return [maxi(int(ps.depth), int(ws.d["marks9"].get("depth", 0))), 50]
		"ach_19": return [int(ws.d["stairs"]["quiet"]), 1]
		"ach_20": return [int(ws.d["laters"]), 1]
		"ach_21": return [int(ws.d["marks9"].has("answered")), 1]
		"ach_22": return [int(ws.d["walks"]), 1]
		"ach_23": return [int(ps.respecs), 10]
		"ach_24": return [ws.d["past_selves"].size(), 20]
		"ach_25": return [int(ps.rebirths), 1]
		"ach_26": return [int(ps.button_best), 6]
		"ach_27": return [ps.adv["tried"].size(), 6]
		"ach_28": return [int(ws.d["arena"]["first"]), 1]
		"ach_29": return [int(ws.d["council"]["won"]), 1]
		"ach_30": return [_reps(), 6]
		"ach_31": return [ws.d["garden"]["done"].size(), 12]
		"ach_32": return [ws.d["maps"]["got"].size(), 12]
		"ach_33": return [ws.d["rep"]["ins"].size(), 4]
		"ach_34": return [int(ws.d["tie"]["count"]), 1]
		"ach_35": return [int(ps.storage_slots), 500]
		"ach_36": return [int(ws.d["marks9"].has("mirror") or _changed()), 1]
		"ach_37": return [int(ws.d["daily"]["done"]), 30]
		"ach_38": return [int(ws.d["idle"]["got"]), 1]
	return [0, 1]


func _reps() -> int:
	var n := 0
	for g in hub.days.REP.groups():
		n += int(hub.days.rep.level(String(g["id"])) >= 5)
	return n


## 前の版で見た目を変えた人も数える
func _changed() -> bool:
	var a: Dictionary = ws.d["appearance"]
	return not a.is_empty() and a != hub.LOOK.default_look()


## まだ付いていない実績のうち、条件を満たした物に印を付けて返す
func due() -> Array:
	var out := []
	for x in list():
		var id := String(x["id"])
		if ws.d["ach"].has(id):
			continue
		var p := progress(id)
		if int(p[0]) >= int(p[1]):
			ws.d["ach"][id] = true
			out.append(x)
	return out
