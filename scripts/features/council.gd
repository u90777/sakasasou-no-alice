extends Node2D
## 献立会議(段階10)。朝食会、昼食会、夕食会が、見つけたフィールドを6区画ずつ取り合う。
## 区画は、地図の1マス(4096画素)ごとに、決まった順で1〜6番が並ぶ。色だけでなく布の柄でも見分けられる。
## 遊んでいない間は動かない。取られても、物は減らない。

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const RIVAL := preload("res://scripts/features/rival.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const COLORS := ["#fbf7ea", "#d9883a", "#2f3f73"]
const N := 6

var again: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var table: Dictionary = {}         # 守っている卓 { pos, hp, t, wave, key, owner, trio }
var trio: Array = []
var _here: Array = []              # 今いる区画 [フィールド, 番号]
var _t: float = 0.0
var _slow: float = 0.0
var _said: String = ""


static func data() -> Dictionary:
	return C.dict("factions.json")


static func cfg(k: String, def: float = 0.0) -> float:
	return float(C.dict("config/stage10.json").get("council", {}).get(k, def))


static func faction(i: int) -> Dictionary:
	return data()["factions"][i]


func setup(p_again: Node2D) -> void:
	again = p_again
	hub = again.hub
	main = hub.main
	ws = hub.ws


func st() -> Dictionary:
	return ws.d["council"]


func side() -> int:
	return int(st()["side"])


## 見つけたフィールドだけ。裏返しの街は、見つけるまで名前も数も出さない
func fields() -> Array:
	var seen := {}
	for v in ws.d["cells"].values():
		seen[String(v)] = true
	var out := []
	for f in C.array("fields.json"):
		var id := String(f["id"])
		if id == "inside_out":
			if bool(ws.d["hidden_open"]):
				out.append(id)
		elif seen.has(id) or ws.d["spheres"].has(id):
			out.append(id)
	return out


## 見つけたフィールドの区画を用意する。新しく見つけた分も、3つの会に同じ数ずつ分ける
func plots() -> Dictionary:
	var p: Dictionary = st()["plots"]
	for f in fields():
		if not p.has(f) or p[f].size() != N:
			var l := [0, 1, 2, 0, 1, 2]
			l.shuffle()
			p[f] = l
	return p


func counts() -> Array:
	var c := [0, 0, 0]
	for l in plots().values():
		for v in l:
			c[int(v)] += 1
	return c


func total() -> int:
	return plots().size() * N


func need() -> int:
	return int(ceil(float(total()) * 2.0 / 3.0))


static func plot_at(wp: Vector2) -> int:
	var cell := cfg("cell_px", 4096.0)
	return posmod(int(floorf(wp.x / cell)) + 2 * int(floorf(wp.y / cell)), N)


func owner_of(fid: String, i: int) -> int:
	var p: Dictionary = st()["plots"]
	return int(p[fid][i]) if p.has(fid) else -1


func join(i: int) -> void:
	_cancel()
	st()["side"] = i
	plots()
	hub.save("council")


## 自分の会の土地では、素材の量が増える
func bonus_here() -> float:
	if side() < 0 or _here.is_empty() or owner_of(_here[0], _here[1]) != side():
		return 0.0
	return cfg("bonus_pct", 10.0)


func open_field() -> bool:
	return not (hub.in_town or hub.court.running or hub.life.rooms.active() or not hub.events.active.is_empty() or hub.fin.busy())


# ---------------- 1コマごと
func tick(delta: float) -> void:
	_t += delta
	st()["t"] = float(st()["t"]) + delta
	if float(st()["t"]) >= cfg("move_min", 10.0) * 60.0:
		st()["t"] = float(st()["t"]) - cfg("move_min", 10.0) * 60.0
		move_once()
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.4
		var wp: Vector2 = main.get_player_world_pos()
		var ok: bool = not hub.in_town and not hub.life.rooms.active() and st()["plots"].has(hub.field_id)
		_here = [hub.field_id, plot_at(wp)] if ok else []
		visible = side() >= 0 or not table.is_empty()
		queue_redraw()
	if not table.is_empty():
		_guard(delta)


## 遊んでいる時間10分ごとに、どれか1つの会が、1区画だけ取る。土地のない会があれば、その会が動く
func move_once() -> Dictionary:
	var c := counts()
	if total() == 0:
		return {}
	var who := randi() % 3
	for i in range(3):
		if c[i] == 0:
			who = i
	var may := []
	for f in plots().keys():
		for i in range(N):
			var o := owner_of(f, i)
			if o != who and c[o] > 1 and not (not table.is_empty() and table["key"] == key(f, i)):
				may.append([f, i, o])
	if may.is_empty():
		return {}
	var x: Array = may[randi() % may.size()]
	st()["plots"][x[0]][x[1]] = who
	st()["kills"].erase(key(x[0], x[1]))
	if side() >= 0 and x[2] == side():
		main.hud.whisper("%sの区画が1つ、%sの布になりました" % [GameData.get_field_name(x[0]), faction(who)["name"]], Color("#e7d2a8"), 3.4)
	return {"by": who, "field": x[0], "plot": x[1], "from": x[2]}


static func key(f: String, i: int) -> String:
	return "%s:%d" % [f, i]


# ---------------- 取る
func on_kill() -> void:
	if side() < 0 or _here.is_empty() or not table.is_empty() or not open_field():
		return
	var o := owner_of(_here[0], _here[1])
	if o == side() or o < 0:
		return
	var k := key(_here[0], _here[1])
	st()["kills"][k] = mini(int(cfg("kills", 30.0)), int(st()["kills"].get(k, 0)) + 1)
	if int(st()["kills"][k]) >= int(cfg("kills", 30.0)):
		_open_table(k, o)


func _open_table(k: String, o: int) -> void:
	var at := _free_spot(main.get_player_world_pos())
	table = {"pos": at, "hp": cfg("table_hp", 100.0), "t": 0.0, "wave": 2.0, "key": k, "owner": o, "came": false}
	main.spawner.natural = false
	AudioManager.play_sfx("bell_call", 0.0)
	main.hud.show_banner("卓が出ました。%d秒守り、%sの3人組を倒すと、布が替わります" % [int(cfg("guard_sec", 60.0)), faction(o)["name"]], 5.0)


func _free_spot(at: Vector2) -> Vector2:
	var sp: PhysicsDirectSpaceState2D = main.get_world_2d().direct_space_state if main is Node2D else hub.get_world_2d().direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 95.0
	q.shape = sh
	q.collision_mask = 4
	for i in range(16):
		var p := at + Vector2.from_angle(float(i) * 2.4) * (130.0 + 14.0 * float(i))
		q.transform = Transform2D(0.0, hub.to_global(p))
		if sp.intersect_shape(q, 1).is_empty() and not hub.is_reserved_world(p, 120.0):
			return p
	return at + Vector2(0, 120)


func _guard(delta: float) -> void:
	var wp: Vector2 = main.get_player_world_pos()
	var tp: Vector2 = table["pos"]
	if wp.distance_to(tp) > cfg("leave_px", 1100.0) or main.player.is_dead or hub.life.rooms.active() or hub.in_town:
		_fail("卓から離れました" if not main.player.is_dead else "卓が片付けられました")
		return
	table["t"] = float(table["t"]) + delta
	table["wave"] = float(table["wave"]) - delta
	if float(table["wave"]) <= 0.0:
		table["wave"] = cfg("wave_sec", 9.0)
		var es: Array = GameData.get_stage1_enemies_for_field(String(table["key"]).get_slice(":", 0))
		if not es.is_empty() and main.spawner.get_active_enemies().size() < 26:
			main.spawner.queue_group(es[randi() % es.size()]["data"], int(cfg("wave", 4.0)), Callable(), 480.0)
	if not bool(table["came"]) and float(table["t"]) >= cfg("trio_at", 12.0):
		table["came"] = true
		_call_trio()
	var hurt := 0.0
	for e in main.spawner.get_active_enemies():
		if hub.to_local(e.global_position).distance_to(tp) < 90.0:
			hurt += 0.8
	for r in trio.duplicate():
		if not is_instance_valid(r) or not r.alive:
			trio.erase(r)
			continue
		r.step(delta)
		if r.position.distance_to(tp) < 125.0 and r.position.distance_to(wp) > 230.0:
			hurt += 2.4
	table["hp"] = float(table["hp"]) - hurt * delta
	queue_redraw()
	if float(table["hp"]) <= 0.0:
		_fail("卓が片付けられました")
	elif float(table["t"]) >= cfg("guard_sec", 60.0) and bool(table["came"]) and trio.is_empty():
		_take()


func _call_trio() -> void:
	var o := int(table["owner"])
	var lv: int = main.get_enemy_level_at_local_pos(main.player.global_position)
	var d := int(main.player_state.depth)
	var hp: float = maxf(40.0, 6000.0 * cfg("trio_hp_k", 0.14) * pow(minf(float(lv), 20.0) / 20.0, 1.6) * DEPTH.grown_hp(lv)) * DEPTH.hp_k(d) * main.get_enemy_hp_mult()
	var atk: float = maxf(4.0, 25.0 * cfg("trio_attack_k", 0.7) * minf(float(lv), 20.0) / 20.0 * DEPTH.grown_attack(lv)) * DEPTH.attack_k(d)
	var words := ["前菜係", "主菜係", "後片付け係"]
	for i in range(3):
		var r: Node2D = RIVAL.new()
		r.base = ["swordsman", "mage", "archer"][i]
		r.label = "%s %s" % [faction(o)["name"], words[i]]
		r.look = again.arena.look_of("trio%d%d" % [o, i])
		r.max_hp = DEPTH.big_int(hp)
		r.attack = DEPTH.big_int(atk)
		r.every = 2.2
		r.windup = 0.75
		r.sash = Color(COLORS[o])
		r.focus = table["pos"]
		add_child(r)
		r.position = Vector2(table["pos"]) + Vector2.from_angle(-PI * 0.5 + (float(i) - 1.0) * 0.7) * 330.0
		r.setup(hub)
		trio.append(r)
		r.down.connect(func(w: Node2D) -> void:
			hub.fx_ring(w.global_position, 90.0, Color("#ffe7a8"))
			w.queue_free())
	main.hud.show_banner("%sの3人組が来ました" % faction(o)["name"], 3.0)


func _clear_table() -> void:
	table = {}
	for r in trio:
		if is_instance_valid(r):
			r.queue_free()
	trio.clear()
	main.spawner.natural = true
	queue_redraw()


func _cancel() -> void:
	if not table.is_empty():
		_clear_table()


## 失敗しても、途中まで数えてある。あと少し倒すと、また卓が出る
func _fail(why: String) -> void:
	st()["kills"][table["key"]] = int(cfg("kills", 30.0)) - 10
	_clear_table()
	main.hud.show_toast("%s。あと10体倒すと、また卓が出ます" % why, Color("#e7d2a8"), 4.0)


func _take() -> void:
	var k := String(table["key"])
	var o := int(table["owner"])
	_clear_table()
	st()["kills"].erase(k)
	st()["plots"][k.get_slice(":", 0)][int(k.get_slice(":", 1))] = side()
	st()["taken"] = int(st()["taken"]) + 1
	AudioManager.play_sfx("quest_done", 0.0)
	main.hud.show_banner("布が、%sから%sに替わりました  %d/%d区画" % [faction(o)["name"], faction(side())["name"], counts()[side()], total()], 4.6)
	check_goal()
	hub.save("council")


func check_goal() -> bool:
	if side() < 0 or bool(st()["goal"]) or total() == 0 or counts()[side()] < need():
		return false
	st()["goal"] = true
	st()["won"] = int(st()["won"]) + 1
	st()["wares"][str(side())] = true
	var got: Array = BUTTONS.give_any(main.player_state, 4, 1)
	hub.life.say_later("献立決定。\n「%s」と、%sをお渡しします。食器は「自分の家」の模様替えで置けます" % [data()["tableware"][side()], got[0]])
	return true


## 「献立決定」の後だけ、選んで分け直せる
func share_again() -> void:
	_cancel()
	st()["plots"] = {}
	st()["kills"] = {}
	st()["goal"] = false
	plots()
	hub.save("council")


func line() -> String:
	if side() < 0:
		return ""
	if not table.is_empty():
		var rest := cfg("guard_sec", 60.0) - float(table["t"])
		return "卓を守る あと%d秒" % int(ceil(rest)) if rest > 0.0 else "3人組を倒す あと%d人" % trio.size()
	if _here.is_empty():
		return ""
	var o := owner_of(_here[0], _here[1])
	if o < 0 or o == side():
		return ""
	var n := int(st()["kills"].get(key(_here[0], _here[1]), 0))
	return "%sの区画 %d/%d体" % [faction(o)["name"], n, int(cfg("kills", 30.0))] if n > 0 else ""


# ---------------- 絵
## 布の柄。朝食は無地に縁、昼食は格子、夕食は濃い紺に星
static func draw_cloth(ci: CanvasItem, r: Rect2, i: int, a: float = 1.0) -> void:
	var ink := Color("#1d1a26", a)
	ci.draw_rect(r, Color(Color(COLORS[i]), a))
	match i:
		0:
			ci.draw_rect(r.grow(-r.size.y * 0.13), Color("#c9b98e", a), false, maxf(1.0, r.size.y * 0.04))
		1:
			for k in range(1, 5):
				ci.draw_line(r.position + Vector2(r.size.x * float(k) / 5.0, 0), r.position + Vector2(r.size.x * float(k) / 5.0, r.size.y), Color("#fbf7ea", a), maxf(1.0, r.size.x * 0.045))
			for k in range(1, 4):
				ci.draw_line(r.position + Vector2(0, r.size.y * float(k) / 4.0), r.position + Vector2(r.size.x, r.size.y * float(k) / 4.0), Color("#fbf7ea", a), maxf(1.0, r.size.y * 0.05))
		2:
			for k in range(7):
				ci.draw_circle(r.position + Vector2(r.size.x * fposmod(0.14 + float(k) * 0.381, 1.0), r.size.y * (0.16 + 0.68 * fposmod(float(k) * 0.57, 1.0))), maxf(1.0, r.size.y * 0.035), Color("#ffe7a8", a))
	ci.draw_rect(r, ink, false, maxf(1.0, r.size.y * 0.03))


func _draw() -> void:
	if not table.is_empty():
		_draw_table()
	if side() < 0 or hub.in_town or hub.life.rooms.active():
		return
	# 地面の布。1区画に4枚ずつ、決まった所に敷いてある
	var cell := cfg("cell_px", 4096.0)
	var wp: Vector2 = main.get_player_world_pos()
	for y in range(-1, 2):
		for x in range(-1, 2):
			var q := Vector2i(int(floorf(wp.x / cell)) + x, int(floorf(wp.y / cell)) + y)
			for k in range(4):
				var h: int = main.layout.hash_coords(q.x, q.y, 9300 + k)
				var p := (Vector2(q) + Vector2(0.15 + 0.7 * float(h % 97) / 97.0, 0.15 + 0.7 * float((h / 97) % 89) / 89.0)) * cell
				if p.distance_to(wp) > 1100.0 or hub.is_reserved_world(p, 160.0):
					continue
				var o := owner_of(String(main.layout.sample_field(p)["primary"]), plot_at(p))
				if o >= 0:
					draw_cloth(self, Rect2(p - Vector2(74, 42), Vector2(148, 84)), o, 0.92)


func _draw_table() -> void:
	var p: Vector2 = table["pos"]
	var ink := Color("#1d1a26")
	draw_arc(p, 125.0, 0.0, TAU, 40, Color("#ffd34d", 0.7), 4.0)
	draw_set_transform(p + Vector2(0, 10), 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 74.0, Color(0.1, 0.09, 0.14, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for s in [-52.0, 52.0]:
		draw_line(p + Vector2(s, -20), p + Vector2(s, 14), ink, 9.0)
	draw_cloth(self, Rect2(p + Vector2(-70, -58), Vector2(140, 52)), int(table["owner"]))
	for i in range(3):
		draw_circle(p + Vector2(-38 + i * 38, -34), 13.0, ink)
		draw_circle(p + Vector2(-38 + i * 38, -34), 10.5, Color("#fbf7ea"))
	var w := 150.0
	draw_rect(Rect2(p + Vector2(-w * 0.5, -92), Vector2(w, 12)), Color("#241f30"))
	draw_rect(Rect2(p + Vector2(-w * 0.5 + 2, -90), Vector2((w - 4.0) * clampf(float(table["hp"]) / cfg("table_hp", 100.0), 0.0, 1.0), 8)), Color("#8fd6a8"))
	PEOPLE.draw_label(self, p + Vector2(0, -112), line(), 16, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.8))
