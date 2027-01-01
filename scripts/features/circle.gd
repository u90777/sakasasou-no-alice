extends RefCounted
## 人のつながり(段階9)。会(ギルド)、十三番との競争、敵の転職、理由のない祭り、話を聞く道。

const C := preload("res://scripts/systems/content.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const TOWN := preload("res://scripts/features/town.gd")

var fin: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var walk: Dictionary = {}         # 話を聞く道 { pos, i, from, wait }
var race: Dictionary = {}         # { kind, goal, pos, speed, t, count, mine, his, need }
var helpers: Array = []           # 援軍 { id, pos, t }
var help_left: float = 0.0
var _scan: float = 0.0
var _t: float = 0.0


func _init(p_fin: Node2D) -> void:
	fin = p_fin
	hub = fin.hub
	main = hub.main
	ws = hub.ws


static func cfg(k: String) -> Dictionary:
	return C.dict("config/stage9.json").get(k, {})


func busy() -> bool:
	return not walk.is_empty() or not race.is_empty()


func tick(delta: float) -> void:
	_t += delta
	_tick_walk(delta)
	_tick_race(delta)
	_tick_help(delta)
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.2
		_look_for_resume()


## ワープした時、倒れた時
func cancel() -> void:
	if not walk.is_empty():
		_end_walk()
		main.hud.show_toast(String(cfg("walk")["stop"]), Color("#e7d2a8"), 3.4)
	if not race.is_empty():
		_end_race()
		main.hud.show_toast("競争をやめました。何も減っていません", Color("#e7d2a8"), 3.0)


# ================ 会
func guild() -> Dictionary:
	return ws.d["guild"]


func founded() -> bool:
	return bool(guild()["on"])


func found(nm: String, crest: String, color: int) -> void:
	var g := guild()
	var t := nm.strip_edges().substr(0, int(cfg("guild")["max_chars"]))
	g["name"] = t if t != "" else String(cfg("guild")["default"])
	g["crest"] = crest
	g["color"] = color
	g["on"] = true
	refresh_perks()
	hub.save("guild")


func color() -> Color:
	var l: Array = cfg("guild")["colors"]
	return Color(String(l[clampi(int(guild()["color"]), 0, l.size() - 1)][1]))


## 印: 最初から選べる4つと、実績1つにつき1つ
func crests() -> Array:
	var out := ["crest_a", "crest_b", "crest_c", "crest_d"]
	for x in fin.achieve.list():
		if ws.d["ach"].has(x["id"]):
			out.append("crest_" + String(x["id"]).trim_prefix("ach_"))
	return out


## 会に入ってくれる人。[id, 名前, 入っているか, 条件]
func roster() -> Array:
	var out := []
	for r in C.array("residents.json"):
		var id := String(r["id"])
		if id == "beginner":
			out.append([id, String(r["name"]), int(ws.d["walks"]) > 0, "話を聞く"])
			continue
		if id in ["nemu", "kado", "yoru"]:
			out.append([id, String(r["name"]), ws.bond_level(id) >= 2, "絆を2にする"])
			continue
		out.append([id, String(r["name"]), _heard(id), "サイドストーリーを1つ終える"])
	for tw in TOWN.list():
		for f in tw["folks"]:
			if not hub.book.story_of(String(f["id"])).is_empty():
				out.append([String(f["id"]), "%s(%s)" % [f["name"], tw["name"]], _heard(String(f["id"])), "サイドストーリーを1つ終える"])
	return out


func _heard(id: String) -> bool:
	for s in hub.book.stories():
		if String(s["giver"]) == id and hub.book.finished(s):
			return true
	return false


func members() -> Array:
	return roster().filter(func(x: Array) -> bool: return bool(x[2]))


func refresh_perks() -> void:
	var mods := {}
	if founded():
		var n := members().size()
		for x in cfg("guild")["perks"]:
			if n >= int(x[0]):
				for k in x[2].keys():
					mods[k] = float(mods.get(k, 0.0)) + float(x[2][k])
	if mods != main.player_state.temp_mods.get("guild", {}):
		hub.set_mod("guild", mods)


func on_kill() -> void:
	if founded() and members().size() > 0:
		var g := guild()
		g["kills"] = int(g["kills"]) + 1
		if int(g["kills"]) % int(cfg("guild")["gift_every"]) == 0 and g["gifts"].size() < int(cfg("guild")["gift_max"]):
			var m := members()
			var l: Array = cfg("guild")["gift_lines"]
			g["gifts"].append({"who": String(m[randi() % m.size()][1]).get_slice("(", 0), "what": ["mat", "coins", "ticket", "dust"][randi() % 4], "line": randi() % l.size()})
			main.hud.whisper("ギルドに、差し入れが届いています", Color("#ffe7a8"), 3.0)
	var h: int = ws.d["hired"].size()
	if h > 0:
		ws.d["hired_kills"] = int(ws.d["hired_kills"]) + 1
		if int(ws.d["hired_kills"]) >= int(cfg("hire")["pay_every"]):
			ws.d["hired_kills"] = 0
			var pay := mini(h, int(cfg("hire")["pay_max"]))
			hub.deep.add_coins(pay)
			main.hud.whisper("街の働き手から、金貨+%d" % pay, Color("#ffe7a8"), 2.6)


## 差し入れを受け取る。[文, ...]
func take_gifts() -> Array:
	var out := []
	for x in guild()["gifts"]:
		var got := ""
		match String(x["what"]):
			"mat":
				var es := C.main_enemies()
				var e: Dictionary = es[randi() % es.size()]
				main.player_state.add_material(String(e["material_id"]), 5)
				got = "%s 5個" % e["material"]
			"coins":
				hub.deep.add_coins(12)
				got = "金貨12"
			"ticket":
				ws.d["tickets"] = int(ws.d["tickets"]) + 1
				got = "縮尺の切符1枚"
			_:
				main.player_state.dust += 15
				main.player_state.state_changed.emit()
				got = "銀貨15"
		out.append("%s %s  %s" % [x["who"], cfg("guild")["gift_lines"][int(x["line"])], got])
	guild()["gifts"] = []
	hub.save("guild")
	return out


## 援軍。時間帯ごとに1回。
func can_help() -> bool:
	return founded() and members().size() >= int(cfg("guild")["perks"][0][0]) and int(guild()["help_part"]) != hub.part_serial() and not hub.in_town


func call_help() -> bool:
	if not can_help():
		return false
	guild()["help_part"] = hub.part_serial()
	help_left = float(cfg("guild")["help_sec"])
	helpers.clear()
	var may := members().filter(func(x: Array) -> bool: return not ws.d["party"].has(x[0]) and String(x[0]) != "beginner")
	may.shuffle()
	for x in may.slice(0, int(cfg("guild")["help_n"])):
		helpers.append({"id": x[0], "pos": main.get_player_world_pos() + Vector2(randf_range(-160, 160), randf_range(-60, 110)), "t": randf(), "hit": 0.0, "to": Vector2.ZERO})
	main.hud.show_banner("「%s」から、%d人が来ました" % [guild()["name"], helpers.size()], 3.4)
	return true


func _tick_help(delta: float) -> void:
	if help_left <= 0.0:
		return
	help_left -= delta
	if help_left <= 0.0 or hub.in_town or main.player.is_dead:
		help_left = 0.0
		helpers.clear()
		return
	var wp: Vector2 = main.get_player_world_pos()
	var foes: Array = main.get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(main.player.global_position) < 460.0 and (not e.has_method("fair_game") or e.fair_game()))
	for q in helpers:
		q["hit"] = maxf(0.0, float(q["hit"]) - delta)
		q["t"] = float(q["t"]) + delta
		var at: Vector2 = q["pos"]
		var tgt: Node2D = null
		for e in foes:
			if is_instance_valid(e) and (tgt == null or hub.to_local(e.global_position).distance_to(at) < hub.to_local(tgt.global_position).distance_to(at)):
				tgt = e
		var goal: Vector2 = hub.to_local(tgt.global_position) if tgt != null else wp + Vector2(-90, 40)
		if at.distance_to(goal) > 74.0:
			q["pos"] = at.move_toward(goal, 260.0 * delta) if at.distance_to(wp) < 900.0 else wp + Vector2(-60, 40)
		elif tgt != null and float(q["t"]) >= float(cfg("guild")["help_every_sec"]):
			q["t"] = 0.0
			q["hit"] = 0.2
			q["to"] = goal
			tgt.take_damage(maxi(1, int(round(main.player.attack_power * float(cfg("guild")["help_attack_pct"]) / 100.0))), (goal - at).normalized() * 60.0, false, false)


# ================ 十三番との競争
func rival_level() -> int:
	return int(main.player_state.level) + 1


func hunt_need() -> int:
	return maxi(int(cfg("race")["hunt_min"]), int(cfg("race")["hunt_base"]) + int(ws.d["race"]["hunt"]) * int(cfg("race")["hunt_step"]))


func run_pct() -> int:
	return int(round((float(cfg("race")["run_speed"]) + float(cfg("race")["run_step"]) * float(ws.d["race"]["run"])) * 100.0))


func start_race(kind: String) -> void:
	hub.warp(Vector2(0, 640))
	main.spawner.clear_all()
	var wp: Vector2 = main.get_player_world_pos()
	race = {"kind": kind, "t": -3.0, "pos": wp + Vector2(90, 0), "goal": wp + Vector2(0, float(cfg("race")["run_px"])), "speed": float(main.player.move_speed) * float(run_pct()) / 100.0, "mine": 0, "need": hunt_need()}
	hub.residents.away["thirteen"] = true
	if kind == "run":
		main.spawner.paused = true
	main.hud.show_banner("6時のほうの旗まで、先に着いた方の勝ち\n十三番の速さは、あなたの歩く速さの%d%%です" % run_pct() if kind == "run" else "%d秒で、多く片付けた方の勝ち\n十三番は、%d体片付けます" % [int(cfg("race")["hunt_sec"]), hunt_need()], 3.0)


func _tick_race(delta: float) -> void:
	if race.is_empty():
		return
	var was := float(race["t"])
	race["t"] = was + delta
	main.player.input_locked = float(race["t"]) < 0.0
	if was < 0.0:
		if float(race["t"]) >= 0.0:
			AudioManager.play_sfx("gavel", 0.0)
			main.hud.show_toast("始め", Color("#ffe7a8"), 1.2)
		return
	var wp: Vector2 = main.get_player_world_pos()
	if String(race["kind"]) == "run":
		hub.dismount()
		race["pos"] = Vector2(race["pos"]).move_toward(Vector2(race["goal"]) + Vector2(90, 0), float(race["speed"]) * delta)
		if wp.distance_to(race["goal"]) < 120.0 or wp.y >= Vector2(race["goal"]).y:
			_finish_race(true)
		elif Vector2(race["pos"]).distance_to(Vector2(race["goal"]) + Vector2(90, 0)) < 4.0:
			_finish_race(false)
	else:
		race["pos"] = wp + Vector2(330.0 * cos(_t * 0.5), 190.0 * sin(_t * 0.7))
		if float(race["t"]) >= float(cfg("race")["hunt_sec"]):
			_finish_race(int(race["mine"]) > int(race["need"]))


func on_race_kill() -> void:
	if not race.is_empty() and String(race["kind"]) == "hunt" and float(race["t"]) >= 0.0:
		race["mine"] = int(race["mine"]) + 1


func _end_race() -> void:
	main.player.input_locked = false
	if String(race.get("kind", "")) == "run":
		main.spawner.paused = false
	hub.residents.away.erase("thirteen")
	race = {}


func _finish_race(won: bool) -> void:
	var k := String(race["kind"])
	_end_race()
	var r: Dictionary = ws.d["race"]
	var got := ""
	if won:
		r["won"] = int(r["won"]) + 1
		r[k] = int(r[k]) + 1
		main.player_state.dust += int(cfg("race")["dust"])
		main.player_state.state_changed.emit()
		hub.deep.add_coins(int(cfg("race")["coins"]))
		got = "銀貨+%d、金貨+%d" % [int(cfg("race")["dust"]), int(cfg("race")["coins"])]
		if int(r["won"]) % int(cfg("race")["gear_every"]) == 1:
			hub.drop_gear("希少")
			got += "、希少以上の装備1個"
		AudioManager.play_sfx("quest_done", 0.0)
	else:
		r["lost"] = int(r["lost"]) + 1
		r[k] = int(r[k]) - 1        # 負けた後は、少しだけ遅くなる
	var ls: Array = cfg("race")["win" if won else "lose"]
	hub.dialogue.open("十三番 Lv.%d" % rival_level(), "npc_thirteen", [ls[randi() % ls.size()]], func() -> void:
		main.hud.show_banner("競争 %d勝%d敗\n%s" % [int(r["won"]), int(r["lost"]), got if won else "何も減っていません"], 4.0)
		hub.save("race"))


# ================ 敵の転職
func _look_for_resume() -> void:
	if hub.in_town or hub.is_busy():
		return
	for e in main.spawner.get_active_enemies():
		if e.outlined or e.trk.has("cv") or String(e.event_tag) != "" or float(e.current_hp) > float(e.max_hp) * float(cfg("hire")["hp_ratio"]):
			continue
		if not String(e.enemy_data.get("class", "")) in ["main", "normal"] or ws.d["hired"].has(e.enemy_id):
			continue
		e.trk["cv"] = true
		if randf() * 100.0 < float(cfg("hire")["chance_pct"]):
			offer(e)


## 履歴書を出した敵は、倒したのと同じに数える
func offer(e: Node2D) -> void:
	var eid := String(e.enemy_id)
	var at: Vector2 = hub.to_local(e.global_position)
	main._on_enemy_defeated_detail(e, eid, e.global_position)
	e.deactivate()
	hub.objects.add_temporary({"key": "cv_" + eid, "kind": "resume", "id": eid, "pos": at, "tex": hub.LIFE.PAGES.enemy_tex(eid), "label": "街で働いてもらう", "size": 96.0}, float(cfg("hire")["sec"]))
	AudioManager.play_sfx("page_turn", 0.0)
	main.hud.whisper("「%s」が、街で働きたいと言っています" % GameData.enemies_by_id[eid]["name"], Color("#ffe7a8"), 3.4)


func read_resume(o: Dictionary) -> void:
	var eid := String(o["id"])
	var e: Dictionary = GameData.enemies_by_id[eid]
	var pick := {"v": 1}
	var h := cfg("hire")
	hub.dialogue.open(String(e["name"]), String(o["tex"]), [String(h["ask"]), "特技: %s\n希望する仕事: %s" % [e["feature"], job_of(eid)], {"choices": [h["yes"], h["no"]]}], func() -> void:
		hub.objects.remove_temporary(String(o["key"]))
		if int(pick["v"]) == 0:
			ws.d["hired"][eid] = true
			AudioManager.play_sfx("quest_done", 0.0)
			main.hud.show_banner("「%s」を採用しました(%s)\n%s" % [e["name"], job_of(eid), h["join"]], 5.0)
			hub.save("hire")
		else:
			main.hud.show_toast(String(h["bye"]), Color("#d8ccb4"), 3.0), func(i: int) -> void: pick["v"] = i)


static func job_of(eid: String) -> String:
	var l: Array = cfg("hire")["jobs"]
	return String(l[absi(hash(eid)) % l.size()])


## 今の時間帯に、受付の街に出ている働き手 [[敵のid, 場所], ...]
func workers() -> Array:
	var ids: Array = ws.d["hired"].keys()
	var n := mini(ids.size(), int(cfg("hire")["shown"]))
	var out := []
	for i in range(n):
		var side := -1.0 if i % 2 == 0 else 1.0
		out.append([String(ids[(i + int(ws.d["part_count"]) * n) % ids.size()]), Vector2(side * 924.0, 150.0 + float(i / 2) * 78.0)])
	return out


# ================ 理由のない祭り
func fest_on() -> bool:
	return bool(ws.d["fest"]["on"])


func set_fest(on: bool, theme: int = -1) -> void:
	var f: Dictionary = ws.d["fest"]
	if on and not fest_on():
		f["n"] = int(f["n"]) + 1
		f["lamps"] = 6
		AudioManager.play_sfx("applause", 0.0, -8.0)
	f["on"] = on
	if theme >= 0:
		f["theme"] = theme
	hub.save("fest")


func theme() -> Array:
	var l: Array = cfg("fest")["themes"]
	return l[int(ws.d["fest"]["theme"]) % l.size()]


func stall(id: String) -> void:
	match id:
		"eat":
			var l: Array = cfg("fest")["eat"]
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			AudioManager.play_sfx("drink", 0.0)
			main.hud.show_toast("なにか焼き: %s" % l[randi() % l.size()], Color("#ffe7a8"), 3.0)
		"lamp":
			var f: Dictionary = ws.d["fest"]
			f["lamps"] = mini(40, int(f["lamps"]) + 1)
			AudioManager.play_sfx("bell_call", 0.0, -10.0)
			main.hud.show_toast("提灯を、一つ掛けました(%d)" % int(f["lamps"]), Color("#ffe7a8"), 2.4)
		"dance":
			hub.do_gesture(["gesture_05", "gesture_11", "gesture_01"][randi() % 3])
			hub._perform_left = 8.0


# ================ 話を聞く道
func ask_walk(first: bool) -> void:
	var w := cfg("walk")
	var pick := {"v": 1}
	hub.dialogue.open("初心者", "npc_beginner", (w["ask"] if first else [w["ask"][1]]) + [{"choices": [w["yes"], w["no"]]}], func() -> void:
		if int(pick["v"]) == 0:
			begin_walk(), func(i: int) -> void: pick["v"] = i)


func begin_walk() -> void:
	var a: Array = cfg("walk")["from"]
	hub.warp(Vector2(float(a[0]), float(a[1])))
	main.spawner.clear_all()
	main.spawner.paused = true
	var wp: Vector2 = main.get_player_world_pos()
	walk = {"pos": wp + Vector2(70, 10), "i": 0, "from": wp.length() - 1100.0, "say": "", "say_t": 0.0, "face": 1.0}
	hub.residents.away["beginner"] = true
	main.hud.show_banner(String(cfg("walk")["go"]), 4.0)


func _end_walk() -> void:
	walk = {}
	hub.residents.away.erase("beginner")
	main.spawner.paused = false


func _tick_walk(delta: float) -> void:
	if walk.is_empty():
		return
	hub.dismount()
	var ls: Array = C.dict("story.json")["listen_quest"]["lines"]
	var wp: Vector2 = main.get_player_world_pos()
	var at: Vector2 = walk["pos"]
	walk["say_t"] = maxf(0.0, float(walk["say_t"]) - delta)
	# 並んで歩く。離れても、待っている
	var to := wp + Vector2(74, 12)
	if at.distance_to(wp) < float(cfg("walk")["wait_px"]) and at.distance_to(to) > 8.0:
		var v := (to - at).normalized() * minf(at.distance_to(to) * 4.0, float(main.player.move_speed) * 1.25)
		walk["pos"] = at + v * delta
		if absf(v.x) > 6.0:
			walk["face"] = signf(v.x)
	if hub.in_town and hub.town_id == TOWN.MAIN_ID:
		var rest := ls.slice(int(walk["i"]))
		_end_walk()
		var q: Dictionary = C.dict("story.json")["listen_quest"]
		if rest.is_empty():
			rest = [ls[-1]]
		hub.dialogue.open("初心者", "npc_beginner", rest + [{"choices": q["reply_choices"]}, String(q["after"])], func() -> void:
			ws.d["walks"] = int(ws.d["walks"]) + 1
			ws.d["story"]["listen"] = true
			AudioManager.play_sfx("quest_done", 0.0, -6.0)
			main.hud.show_banner("「%s」が終わりました" % q["name"], 4.0)
			hub.save("walk"))
		return
	var i := int(walk["i"])
	var gone := 1.0 - (wp.length() - 1100.0) / maxf(1.0, float(walk["from"]))
	if i < ls.size() - 1 and gone >= float(i) / float(ls.size() - 1) * 0.92 + 0.03 and float(walk["say_t"]) <= 0.0:
		walk["i"] = i + 1
		walk["say"] = String(ls[i])
		walk["say_t"] = float(cfg("walk")["line_sec"])


func tracker() -> Array:
	var out := []
	if not walk.is_empty():
		out.append("%s  街まで %s" % [C.dict("story.json")["listen_quest"]["name"], hub.way_to(Vector2.ZERO)])
	if not race.is_empty():
		if float(race["t"]) < 0.0:
			out.append("競争 あと%d" % int(ceil(-float(race["t"]))))
		elif String(race["kind"]) == "run":
			var wp: Vector2 = main.get_player_world_pos()
			out.append("旗まで あと%dm  十三番 あと%dm" % [int(wp.distance_to(race["goal"]) / 60.0), int(Vector2(race["pos"]).distance_to(race["goal"]) / 60.0)])
		else:
			var k := float(race["t"]) / float(cfg("race")["hunt_sec"])
			out.append("競争 あと%d秒  あなた %d体  十三番 %d体(終わりまでに %d体)" % [int(ceil(float(cfg("race")["hunt_sec"]) - float(race["t"]))), int(race["mine"]), int(floor(k * float(race["need"]))), int(race["need"])])
	if help_left > 0.0:
		out.append("援軍 のこり%d秒" % int(ceil(help_left)))
	return out
