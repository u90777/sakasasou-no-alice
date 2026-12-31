extends RefCounted
## 続柄の届け出(段階11)。絆が5の住人7人から1人。相棒と結婚で、強さの差はない。いつでも終えられ、何も減らない。
## 記録は ws.d["tie"]。

const C := preload("res://scripts/systems/content.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const IDS := ["nemu", "kado", "yoru", "thirteen", "milk", "mochi", "line"]      # partners.json と同じ順

var days: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var d: Dictionary
var cool: float = 0.0                  # 2人の技の待ち時間
var box_t: float = 0.0
var rain_t: float = 0.0
var meet_t: float = 0.0
var show_t: float = 0.0                # 技を使った時、相手の姿が出る
var _pull: Array = []


func _init(p_days: Node2D) -> void:
	days = p_days
	hub = days.hub
	main = hub.main
	ws = hub.ws
	d = ws.d["tie"]
	for id in IDS:
		if not ws.d["bonds"].has(id):
			ws.d["bonds"][id] = 0


static func cfg() -> Dictionary:
	return C.dict("config/stage11.json").get("ties", {})


static func data(id: String) -> Dictionary:
	var i := IDS.find(id)
	return C.dict("partners.json")["partners"][i] if i >= 0 else {}


static func name_of(id: String) -> String:
	return String(data(id).get("name", ""))


func who() -> String:
	return String(d["who"])


func skill_name() -> String:
	return String(data(who()).get("joint_skill", "")).split(":")[0]


# ---------------- 届け出
func can(id: String) -> bool:
	return IDS.has(id) and ws.bond_level(id) >= 5


func register(id: String, kind: String) -> bool:
	if not can(id) or not kind in C.dict("partners.json")["kinds"]:
		return false
	if who() != "" and who() != id:
		finish()
	if who() != id:
		d["count"] = int(d["count"]) + 1
	d["who"] = id
	d["kind"] = kind
	d["ever"][id] = true
	hub.save("tie")
	return true


## 終える。絆も、思い出も、物も減らない
func finish() -> void:
	var id := who()
	if id == "":
		return
	d["who"] = ""
	d["kind"] = ""
	if ws.d["party"].has(id) and not id in hub.PARTY_IDS:
		hub.set_party(id, false)
	hub.save("tie")


# ---------------- 絆を深める
func add_bond(id: String, n: int) -> void:
	if C.stage() < 11 or not IDS.has(id):
		return
	var before: int = ws.bond_level(id)
	ws.d["bonds"][id] = int(ws.d["bonds"].get(id, 0)) + n
	if ws.bond_level(id) > before:
		AudioManager.play_sfx("quest_done", 0.0)
		if ws.bond_level(id) == 5:
			days.tell("%sとの絆が5になりました。\n受付の「届け出」で、相棒・結婚を届け出られます" % name_of(id))


## 話すと、時間帯ごとに1回、絆が深まる
func on_talk(id: String) -> void:
	if IDS.has(id) and int(d["talked"].get(id, -1)) != hub.part_serial():
		d["talked"][id] = hub.part_serial()
		add_bond(id, int(cfg()["talk_points"]))


## 狩りに来ない人にも、お土産を持って帰れる
func on_kill() -> void:
	var g := String(d["gift"])
	if g != "" and not ws.d["party"].has(g):
		add_bond(g, int(cfg()["gift_points"]))


# ---------------- 毎コマ
func tick(delta: float) -> void:
	cool = maxf(0.0, cool - delta)
	box_t = maxf(0.0, box_t - delta)
	rain_t = maxf(0.0, rain_t - delta)
	meet_t = maxf(0.0, meet_t - delta)
	show_t = maxf(0.0, show_t - delta)
	for i in range(_pull.size() - 1, -1, -1):
		var x: Array = _pull[i]
		x[2] = float(x[2]) + delta / 0.4
		if not is_instance_valid(x[0]) or not x[0].is_active():
			_pull.remove_at(i)
			continue
		x[0].global_position = Vector2(x[1]).lerp(main.player.global_position + Vector2(x[3]), minf(1.0, float(x[2])))
		if float(x[2]) >= 1.0:
			_pull.remove_at(i)
	if who() != "" and hub.live:
		d["t"] = float(d["t"]) + delta
		if float(d["t"]) >= float(cfg()["letter_sec"]):
			d["t"] = float(d["t"]) - float(cfg()["letter_sec"])
			d["mail"].append([who(), int(d["sent"])])
			d["sent"] = int(d["sent"]) + 1
			main.hud.whisper("家に、置き手紙が届きました", Color("#e7d2a8"), 3.0)


static func letter(i: int) -> String:
	var l: Array = C.dict("partners.json")["letters"]
	return String(l[i % l.size()])


func read_letter() -> Array:
	if d["mail"].is_empty():
		return []
	var m: Array = d["mail"].pop_front()
	d["read"] = int(d["read"]) + 1
	hub.save("letter")
	return [String(m[0]), letter(int(m[1]))]


# ---------------- 2人の技
func ready() -> bool:
	return who() != "" and cool <= 0.0 and not main.player.is_dead and not hub.in_town and not hub.again.arena.running


func use() -> bool:
	if not ready():
		return false
	var pl: CharacterBody2D = main.player
	var es: Array = main.get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(pl.global_position) < float(cfg()["pull_px"]))
	var col := Color("#ffe7a8")
	match who():
		"nemu":
			var k := float(cfg()["heal_pct"]) / 100.0
			pl.apply_external_heal(int(float(pl.max_hp) * k))
			for c in hub.companions:
				if not c.is_dead:
					c.hp = mini(c.max_hp, c.hp + int(float(c.max_hp) * k))
			col = Color("#d3c4f0")
		"kado":
			box_t = float(cfg()["box_sec"])
			col = Color("#9cc3d8")
		"yoru":
			if es.is_empty():
				return _none()
			es.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.max_hp > b.max_hp if a.max_hp != b.max_hp else a.global_position.distance_squared_to(pl.global_position) < b.global_position.distance_squared_to(pl.global_position))
			var e: Node2D = es[0]
			hub.fx_ring(e.global_position, 90.0, Color("#8f86b8"))
			e.take_damage(int(pl.attack_power * float(cfg()["strong_k"])), (e.global_position - pl.global_position).normalized() * 160.0, false, false)
			col = Color("#8f86b8")
		"thirteen":
			var l := es.filter(func(e: Node2D) -> bool: return e.global_position.distance_to(pl.global_position) <= float(cfg()["stop_px"]))
			if l.is_empty():
				return _none()
			for e in l:
				if e.has_method("apply_stun"):
					e.apply_stun(float(cfg()["stop_sec"]))
			col = Color("#e0b98a")
		"milk":
			rain_t = float(cfg()["rain_sec"])
			col = Color("#fbf7ea")
		"mochi":
			meet_t = float(cfg()["meet_sec"])
			col = Color("#e4848a")
		"line":
			var l2: Array = main.spawner.get_active_enemies().filter(func(e: Node2D) -> bool:
				var dd: float = e.global_position.distance_to(pl.global_position)
				return dd > 150.0 and dd < float(cfg()["pull_px"]) and not e.is_big())
			if l2.is_empty():
				return _none()
			l2.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(pl.global_position) > b.global_position.distance_squared_to(pl.global_position))
			l2 = l2.slice(0, int(cfg()["pull_n"]))
			for i in range(l2.size()):
				_pull.append([l2[i], l2[i].global_position, 0.0, Vector2.from_angle(TAU * i / l2.size()) * 95.0])
			col = Color("#8fc4e8")
	cool = float(cfg()["cooldown"])
	show_t = 1.2
	AudioManager.play_sfx("skill_spin", 0.0, -4.0)
	hub.fx_ring(pl.global_position, 220.0, col)
	main.spawn_word(pl.global_position + Vector2(0, -110), skill_name(), col)
	return true


func _none() -> bool:
	main.hud.show_toast("近くに、敵がいません", Color("#d8ccb4"), 1.6)
	return false


# ---------------- 相手の部屋
func room_cfg(id: String) -> Dictionary:
	return cfg()["rooms"][id]


func enter_room() -> void:
	var id := who()
	if id == "":
		return
	var rc := room_cfg(id)
	var part := posmod(int(ws.d["part"]), 4)
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var props := []
	for x in rc["props"]:
		props.append({"tex": String(x[0]), "pos": p + Vector2(float(x[1]), float(x[2])), "size": float(x[3])})
	# 時間帯で、いる場所と、していることが変わる
	var at: Vector2 = p + [Vector2(-150, 20), Vector2(90, -40), Vector2(170, 90), Vector2(-60, 100)][part]
	var night := part == 3
	var tint := Color(String(rc["floor"])) * (Color(0.72, 0.72, 0.86) if night else Color.WHITE)
	tint.a = 1.0
	hub.life.rooms.enter({"title": "%sの部屋" % name_of(id), "size": Vector2(940, 600), "floor": "ground_parlor_day", "tint": tint, "wall": rc["wall"], "props": props, "no_exit": true, "tie": true,
		"items": [{"key": "tie_who", "kind": "tie_who", "pos": at, "tex": "", "label": "%sと話す" % name_of(id), "size": 100.0, "caption": "(%s)" % rc["do"][part],
				"paint": func(ci: CanvasItem, q: Vector2) -> void: PEOPLE.draw_person(ci, id, q, 1.0, days.t, 5, 0.42)},
			{"key": "tie_out", "kind": "tie_out", "pos": p + Vector2(0, 250), "tex": "", "label": "家に戻る", "size": 10.0, "caption": "家に戻る"}]})


func say_now() -> String:
	return String(room_cfg(who())["say"][posmod(int(ws.d["part"]), 4)])
