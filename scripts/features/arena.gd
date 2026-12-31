extends Node2D
## 柱の背比べ(段階10)。100人と1対1で競う。負けても何も失わず、順位も下がらない。1位になると柱を継ぎ足し、また100位から。
## 並びは ws.d["arena"]["order"]。0番目が1位。中身は、-1が主人公、名前のある人は住人の id、ほかは番号。

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const RIVAL := preload("res://scripts/features/rival.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const NAMED := {"十三番": "thirteen", "ミルク先輩": "milk", "モチ大臣": "mochi", "釣り糸さん": "line", "カド": "kado", "ねむ": "nemu", "ヨル": "yoru"}
const KINDS := [["swordsman", ""], ["mage", ""], ["archer", ""], ["swordsman", "adv_01"], ["mage", "adv_03"], ["archer", "adv_05"], ["swordsman", "adv_02"], ["mage", "adv_04"], ["archer", "adv_06"]]

var again: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var foe: Node2D = null
var running: bool = false
var left: float = 0.0
var rank_to: int = 0
var last: Dictionary = {}        # 直前の結果 { won, text }


static func data() -> Dictionary:
	return C.dict("arena.json")


static func cfg() -> Dictionary:
	return C.dict("config/stage10.json").get("arena", {})


func setup(p_again: Node2D) -> void:
	again = p_again
	hub = again.hub
	main = hub.main
	ws = hub.ws


func st() -> Dictionary:
	return ws.d["arena"]


# ---------------- 順位
func order() -> Array:
	if st()["order"].size() != 100:
		_new_order()
	return st()["order"]


func _new_order() -> void:
	var o := []
	o.resize(100)
	for nm in data()["named"].keys():
		if data()["named"][nm] is float or data()["named"][nm] is int:
			o[int(data()["named"][nm]) - 1] = NAMED[nm]
	o[99] = -1
	o[98] = NAMED["十三番"]
	var n := 0
	for i in range(100):
		if o[i] == null:
			o[i] = n
			n += 1
	st()["order"] = o


static func same(a: Variant, b: Variant) -> bool:
	return str(a).trim_suffix(".0") == str(b).trim_suffix(".0")


func _find(x: Variant) -> int:
	var o := order()
	for i in range(o.size()):
		if same(o[i], x):
			return i
	return -1


func rank() -> int:
	return _find(-1) + 1


func who_at(r: int) -> String:
	return str(order()[r - 1]).trim_suffix(".0")


func name_of(id: String) -> String:
	if not id.is_valid_int():
		return String(C.by_id("residents.json", id).get("name", id))
	if id == "-1":
		return String(ws.d["name"])
	var np: Dictionary = data()["name_parts"]
	return String(np["first"][int(id) % 10]) + String(np["last"][int(id) / 10])


static func kind_of(r: int) -> Array:
	return KINDS[r % KINDS.size()]


func depth_of(r: int) -> int:
	return int((100 - r) / 10) + 10 * (int(st()["pillars"]) - 1)


func hp_of(r: int) -> int:
	return DEPTH.big_int(float(data()["opponent"]["hp"]) * DEPTH.hp_k(depth_of(r)) * DEPTH.grown_hp(int(main.player_state.level)))


func attack_of(r: int) -> int:
	return DEPTH.big_int(float(data()["opponent"]["attack"]) * DEPTH.attack_k(depth_of(r)) * DEPTH.grown_attack(int(main.player_state.level)))


func can_challenge(r: int) -> bool:
	return r >= 1 and r < rank() and r >= rank() - int(data()["challenge_up_to_above"])


# ---------------- 試合
func start(r: int) -> bool:
	if running or not can_challenge(r):
		return false
	rank_to = r
	last = {}
	var a: Array = cfg()["half_px"]
	var half := Vector2(float(a[0]), float(a[1]))
	var at: Vector2 = hub.LIFE.ROOMS.POS
	hub.life.rooms.enter({"title": "闘技場  %d位に挑む" % r, "size": half * 2.0, "floor": "ground_iron_1", "wall": "#a8734a", "no_exit": true, "items": [],
		"props": [{"tex": "arena_pillar", "pos": at + Vector2(0, -half.y + 30.0), "size": 210.0}]})
	main.player.in_safe_zone = false
	hub.hazards.clear()
	if hub.days != null:   # 外で使った2人の技は、背比べに持ち込まない
		hub.days.ties.box_t = 0.0
		hub.days.ties.rain_t = 0.0
	foe = RIVAL.new()
	var id := who_at(r)
	var k := kind_of(r)
	foe.who = id if not id.is_valid_int() else ""
	foe.label = "%d位 %s" % [r, name_of(id)]
	foe.look = look_of(id)
	foe.base = k[0]
	foe.adv = k[1]
	foe.max_hp = hp_of(r)
	foe.attack = attack_of(r)
	foe.every = float(data()["opponent"]["attack_interval_s"])
	foe.windup = float(data()["opponent"]["windup_s"])
	foe.area = Rect2(at - half, half * 2.0).grow(-46.0).grow_individual(0, -40, 0, 0)
	add_child(foe)
	foe.position = at + Vector2(0, -130)
	foe.setup(hub)
	main.player.global_position = hub.to_global(at + Vector2(0, 150))
	var pl: Node2D = main.player
	pl.current_hp = pl.max_hp
	pl.hp_changed.emit(pl.current_hp, pl.max_hp)
	pl.heals_left = int(data().get("heals", cfg().get("heals", 3)))
	pl.spar = _lost
	left = float(data()["time_limit_s"])
	running = true
	_bench(true, at, half)
	foe.down.connect(func(_w: Node2D) -> void: finish(true))
	AudioManager.play_sfx("bell_call", 0.0)
	return true


static func look_of(id: String) -> Dictionary:
	var keep := randi()
	seed(hash("look" + id))
	var l := LOOK.random_look()
	seed(keep)
	return l


## 仲間とペットは、壁ぎわで見ている
func _bench(on: bool, at: Vector2 = Vector2.ZERO, half: Vector2 = Vector2.ZERO) -> void:
	var i := 0
	for c in hub.companions:
		c.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		if on:
			c.position = at + Vector2(-half.x + 50.0 + 74.0 * float(i), -half.y + 74.0)
		else:
			c.recall()
		i += 1


func _lost() -> void:
	finish(false)


func finish(won: bool) -> void:
	if not running:
		return
	var r := rank_to
	var nm := name_of(who_at(r))
	_stop()
	if won:
		win(r)
	else:
		last = {"won": false, "text": "%sの勝ちです。順位は%d位のままです。すぐに、また挑めます" % [nm, rank()]}
	hub.life.rooms.leave()
	hub.save("arena")
	again.pages.arena()


func _stop() -> void:
	running = false
	main.player.heals_left = -1
	main.player.spar = Callable()
	hub.hazards.clear()
	_bench(false)
	if foe != null:
		foe.queue_free()
		foe = null


func give_up() -> void:
	if running:
		finish(false)


## 途中でワープなどで外へ出た時。何も変わらない
func drop() -> void:
	if running:
		_stop()


func win(r: int) -> void:
	var o := order()
	var me := rank()
	var nm := name_of(who_at(r))
	var old: Variant = o[r - 1]
	o[r - 1] = -1
	o[me - 1] = old
	# 十三番は、いつも1つ上
	if r >= 2:
		var t := _find(NAMED["十三番"])
		var up: Variant = o[r - 2]
		o[r - 2] = o[t]
		o[t] = up
	st()["wins"] = int(st()["wins"]) + 1
	st()["best"] = mini(int(st()["best"]), r)
	var got := []
	for w in data()["rewards"]:
		var at := int(w["rank"])
		if rank() <= at and not st()["got"].has(str(at)):
			st()["got"][str(at)] = true
			var s: Array = {75: [2, 2], 50: [3, 1], 25: [3, 2], 10: [4, 1], 1: [4, 2]}[at]
			got.append_array(BUTTONS.give_any(main.player_state, s[0], s[1]))
	var t2 := "%sに勝ちました。%d位から%d位へ。" % [nm, me, r]
	if got.size() > 0:
		t2 += "\nもらった物: " + "、".join(PackedStringArray(got))
	if rank() == 1:
		st()["first"] = true
		st()["pillars"] = int(st()["pillars"]) + 1
		st()["got"] = {}
		_new_order()
		t2 += "\n柱の先に着きました。肩書き「柱の先」をお渡しします。柱を1本継ぎ足しましたので、また100位からです。"
	last = {"won": true, "text": t2}


func tick(delta: float) -> void:
	if not running:
		return
	if not hub.life.rooms.active():
		drop()
		return
	foe.step(delta)
	if not running:
		return
	left -= delta
	if left <= 0.0:
		var pl: Node2D = main.player
		finish(float(pl.current_hp) / float(pl.max_hp) > float(foe.hp) / float(foe.max_hp))


func nearest(wp: Vector2) -> Dictionary:
	if not running:
		return {}
	var a: Array = cfg()["half_px"]
	var ex: Vector2 = hub.LIFE.ROOMS.POS + Vector2(0, float(a[1]) - 36.0)
	return {"key": "arena_out", "kind": "arena_out", "pos": ex, "label": "この回をやめる"} if wp.distance_to(ex) < 70.0 else {}
