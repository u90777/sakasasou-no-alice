extends Node2D
## 突発イベント4種類、館内放送15種類、金色の馬脚電話。放送は、言ったことを必ず起こす。

const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const C := preload("res://scripts/systems/content.gd")
const TARGET := preload("res://scripts/features/target.gd")
const VIS := preload("res://scripts/enemy/enemy_visual.gd")
const QUESTS := preload("res://scripts/systems/quest_system.gd")

var hub: Node2D
var main: Node
var targets: Array[Node2D] = []
var active: Dictionary = {}           # 進んでいる出来事 { id, name, left, need, got, ... }
var enabled: bool = true
var last_won: bool = false            # 前の出来事を、最後まで終えたか
var casts_done: Dictionary = {}       # 放送id -> 回数
var chair_hold: float = 0.0
var slow_left: float = 0.0
var shadow_left: float = 0.0
var quiet_left: float = 0.0
var speed_left: float = 0.0
var crit_left: float = 0.0
var golden: Node2D = null
var _cast_t: float = 90.0
var _event_t: float = 150.0
var _pending: Array[Dictionary] = []   # { t, cb }
var _last_cast: String = ""
var _last_event: String = ""
var _gold_t: float = 120.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	_cast_t = _range("broadcast_every_sec", 90.0)
	_event_t = _range("event_every_sec", 160.0)


func _range(key: String, def: float) -> float:
	var a: Array = C.cfg(key, [def, def])
	return randf_range(float(a[0]), float(a[1]))


func later(sec: float, cb: Callable) -> void:
	_pending.append({"t": sec, "cb": cb})


func tick(delta: float, blocked: bool) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i]["t"] = float(_pending[i]["t"]) - delta
		if float(_pending[i]["t"]) <= 0.0:
			var cb: Callable = _pending[i]["cb"]
			_pending.remove_at(i)
			cb.call()
	_tick_effects(delta)
	targets = targets.filter(func(t: Variant) -> bool: return is_instance_valid(t) and t.alive)
	if not active.is_empty():
		_tick_event(delta)
	if not enabled or blocked:
		return
	_cast_t -= delta
	if _cast_t <= 0.0:
		_cast_t = _range("broadcast_every_sec", 180.0)
		broadcast(pick_cast())
	if active.is_empty():
		_event_t -= delta
		if _event_t <= 0.0:
			_event_t = _range("event_every_sec", 360.0)
			var ids: Array = C.array("events.json").map(func(e: Dictionary) -> String: return String(e["id"]))
			ids.erase(_last_event)
			start_event(ids[randi() % ids.size()])
	# 金色の馬脚電話: 夜の応接間の野に、まれに出る
	if hub.part_name() == "夜" and hub.field_id == "parlor":
		_gold_t -= delta
		if _gold_t <= 0.0:
			_gold_t = float(GameData.get_spawn_setting("rare_try_every_seconds", 240))
			if randf() * 100.0 < float(GameData.get_spawn_setting("rare_try_pct", 35)):
				spawn_golden()


# ---------------- 放送
func pick_cast() -> String:
	var ids: Array = []
	for c in C.array("broadcasts.json"):
		var id := String(c["id"])
		if id == _last_cast:
			continue
		if id == "cast_13" and hub.objects.lost_remaining().is_empty():
			continue
		ids.append(id)
	return ids[randi() % ids.size()]


func broadcast(id: String) -> void:
	var row := C.by_id("broadcasts.json", id)
	if row.is_empty():
		return
	_last_cast = id
	casts_done[id] = int(casts_done.get(id, 0)) + 1
	if int(SETTINGS.fetch("notes")) == 1:
		AudioManager.play_sfx("broadcast", 0.0)
	main.hud.whisper("♪ 館内放送「%s」" % row["text"], Color("#e7d2a8"), 6.0)
	var wp: Vector2 = main.get_player_world_pos()
	match id:
		"cast_01":
			later(10.0, func() -> void: hub.summon_groups(2))
		"cast_02":
			hub.objects.add_temporary({"key": "stairs_%d" % randi(), "kind": "stairs", "pos": near_spot(wp, 260), "tex": "", "label": "階段を登って宝箱を開ける", "size": 120.0}, 180.0)
		"cast_03":
			hub.set_weather(int(hub.ws.d["weather"]) + 1)
		"cast_04":
			chair_hold = 30.0
		"cast_05":
			hub.advance_part()
		"cast_06":
			speed_left = 120.0
			hub.set_mod("cast_speed", {"move_speed_pct": 20})
		"cast_07":
			crit_left = 60.0
			hub.set_mod("cast_crit", {"crit_chance_pct": 10})
		"cast_08":
			hub.objects.add_temporary({"key": "cast_door_%d" % randi(), "kind": "cast_door", "pos": near_spot(wp, 260), "tex": "door", "label": "遠くの扉へ行く", "size": 140.0}, 120.0)
		"cast_09":
			slow_left = 60.0
		"cast_10":
			pass   # 何も起きない。必ず何も起きない
		"cast_11":
			main.player.skill_cooldowns["skill_04"] = 0.0
			main.player.skill_cooldown_changed.emit("skill_04", 0.0, float(main.player.skill_totals.get("skill_04", 1.0)))
		"cast_12":
			shadow_left = 60.0
			VIS.shadow_boost = true
		"cast_13":
			var left: Array = hub.objects.lost_remaining()
			if left.size() > 0:
				hub.objects.add_temporary({"key": "window_%d" % randi(), "kind": "stray_window", "pos": near_spot(wp, 260), "tex": "stray_window", "label": "窓のお忘れ物を受け取る", "size": 130.0, "item": left[randi() % left.size()]}, 180.0)
		"cast_14":
			quiet_left = 30.0
			hub.objects.glow = 30.0
			AudioManager.stop_bgm()
		"cast_15":
			spawn_golden()


func near_spot(wp: Vector2, dist: float) -> Vector2:
	for i in range(16):
		var p := wp + Vector2.from_angle(randf() * TAU) * dist
		if not hub.is_reserved_world(p, 40.0):
			return p
	return wp + Vector2(0, dist)


func _tick_effects(delta: float) -> void:
	if chair_hold > 0.0:
		chair_hold -= delta
		for e in main.spawner.get_active_enemies():
			if bool(e.mv.get("chair", false)):
				e.hold_attack = 0.3
	slow_left = maxf(0.0, slow_left - delta)
	if shadow_left > 0.0:
		shadow_left -= delta
		if shadow_left <= 0.0:
			VIS.shadow_boost = false
	if quiet_left > 0.0:
		quiet_left -= delta
		if quiet_left <= 0.0:
			AudioManager.play_field_music(hub.field_id)
	if speed_left > 0.0:
		speed_left -= delta
		if speed_left <= 0.0:
			hub.set_mod("cast_speed", {})
	if crit_left > 0.0:
		crit_left -= delta
		if crit_left <= 0.0:
			hub.set_mod("cast_crit", {})


func enemy_speed_mult() -> float:
	return 0.5 if slow_left > 0.0 else 1.0


func spawn_golden() -> void:
	var data: Dictionary = GameData.enemies_by_id.get("special_01", {})
	if data.is_empty():
		return
	main.spawner.queue_group(data, 1, func(e: Node2D) -> void:
		e.life_left = C.num("golden_phone/seconds", 20)
		golden = e
		main.hud.show_banner("金色の電話が近くを走っています。%d秒以内に倒すと、良い装備が出ます" % int(e.life_left), 4.0), 360.0)


# ---------------- 出来事
func start_event(id: String) -> bool:
	var row := C.by_id("events.json", id)
	if row.is_empty() or not active.is_empty():
		return false
	_last_event = id
	var need: int = {"event_01": 30, "event_02": 10, "event_03": 3, "event_04": 8}.get(id, 1)
	active = {"id": id, "name": String(row["name"]), "left": float(row["seconds"]), "need": need, "got": 0, "tick": 0.0, "wave": 0, "alive": 0, "reward": String(row["reward"])}
	AudioManager.play_sfx("fifty_done", 0.0)
	main.hud.show_banner("挑戦「%s」 %s\nごほうび: %s" % [row["name"], row["what"], row["reward"]], 6.0)
	if id == "event_04":
		var wp: Vector2 = main.get_player_world_pos()
		active["house"] = wp + Vector2(-760, -120)
	return true


func tracker() -> String:
	if active.is_empty():
		return ""
	return "%s %d/%d のこり%d秒" % [active["name"], int(active["got"]), int(active["need"]), int(ceil(float(active["left"])))]


func _tick_event(delta: float) -> void:
	active["left"] = float(active["left"]) - delta
	active["tick"] = float(active["tick"]) - delta
	var wp: Vector2 = main.get_player_world_pos()
	match String(active["id"]):
		"event_01":
			if float(active["tick"]) <= 0.0 and targets.size() < 14:
				active["tick"] = 0.7
				var side := -1.0 if randf() < 0.5 else 1.0
				var t := _target("chair", "falling_chair", wp + Vector2(-side * 820.0, randf_range(-260, 260)), 1, Vector2(side * randf_range(120, 170), randf_range(-14, 14)), 13.0)
				t.size_px = 88.0
		"event_02":
			if float(active["tick"]) <= 0.0 and targets.size() < 6:
				active["tick"] = 1.4
				var p := wp + Vector2.from_angle(randf() * TAU) * randf_range(20.0, 300.0)
				hub.hazards.add_drop(p, 74.0, 1.3, int(main.player.max_hp * 0.1), 0, "event_plate", func(q: Vector2) -> void:
					if String(active.get("id", "")) == "event_02":
						_target("plate", "event_plate", q, 1, Vector2.ZERO, 40.0))
		"event_03":
			if int(active["alive"]) <= 0 and float(active["tick"]) <= 0.0:
				if int(active["wave"]) >= 3:
					active["got"] = 3
				else:
					_start_wave()
		"event_04":
			active["house"] = Vector2(active["house"]) + Vector2(46.0, sin(float(active["left"])) * 18.0) * delta
			if Vector2(active["house"]).distance_to(wp) > 900.0:
				active["house"] = wp + Vector2(-700, randf_range(-200, 200))
			if float(active["tick"]) <= 0.0:
				active["tick"] = 7.0
				hub.objects.add_temporary({"key": "parcel_%d" % randi(), "kind": "parcel", "pos": Vector2(active["house"]) + Vector2(0, 50), "tex": "event_parcel", "label": "荷物を拾う", "size": 80.0}, 26.0)
			for o in hub.objects.temporary.duplicate():
				if String(o["kind"]) != "parcel":
					continue
				if wp.distance_to(o["pos"]) < 70.0:
					hub.objects.remove_temporary(o["key"])
					active["got"] = int(active["got"]) + 1
					AudioManager.play_sfx("pickup", 0.03)
				else:
					for e in main.spawner.get_active_enemies():
						if hub.to_local(e.global_position).distance_to(o["pos"]) < 34.0:
							hub.objects.remove_temporary(o["key"])
							main.hud.whisper("荷物を1つ、敵に持っていかれました", Color("#d8ccb4"), 2.0)
							break
			queue_redraw()
	if active.is_empty():
		return
	if int(active["got"]) >= int(active["need"]):
		_finish(true)
	elif float(active["left"]) <= 0.0:
		_finish(false)


func _target(kind: String, tx: String, p: Vector2, hp: int, vel: Vector2, life: float) -> Node2D:
	var t := TARGET.new()
	t.setup(kind, tx, p, hp, vel, life)
	t.broken.connect(func(_n: Node2D) -> void:
		AudioManager.play_sfx("plate_break" if kind == "plate" else "hit", 0.12)
		if not active.is_empty():
			active["got"] = int(active["got"]) + 1)
	add_child(t)
	targets.append(t)
	return t


func _start_wave() -> void:
	active["wave"] = int(active["wave"]) + 1
	active["got"] = int(active["wave"]) - 1
	var data: Dictionary = hub.random_main_enemy()
	var n := mini(6, int(data.get("group", [5])[0]))
	active["alive"] = n
	active["tick"] = 2.0
	var count := [0]
	main.spawner.queue_group(data, n, func(e: Node2D) -> void:
		e.event_tag = "rollcall"
		count[0] += 1
		e._speech_text = "%d" % count[0], 420.0)


func on_enemy_defeated(enemy: Node2D) -> void:
	if String(enemy.event_tag) == "rollcall" and String(active.get("id", "")) == "event_03":
		active["alive"] = int(active["alive"]) - 1
		active["tick"] = 1.5


func _finish(won: bool) -> void:
	last_won = won
	var a := active
	active = {}
	for t in targets:
		if is_instance_valid(t):
			t.alive = false
			t.queue_free()
	targets.clear()
	for o in hub.objects.temporary.duplicate():
		if String(o["kind"]) == "parcel":
			hub.objects.remove_temporary(o["key"])
	queue_redraw()
	if not won:
		main.hud.whisper("%sは、通り過ぎました" % a["name"], Color("#e7d2a8"), 3.0)
		return
	AudioManager.play_sfx("quest_done", 0.0)
	hub.life.maybe_head("event")
	main.hud.show_banner("%sが終わりました。%s" % [a["name"], a["reward"]], 4.5)
	var ps: RefCounted = main.player_state
	match String(a["id"]):
		"event_01":
			ps.dust += 20
			hub.drop_gear("普通")
		"event_02":
			main.player.apply_external_heal(main.player.heal_skill_hp)
			hub.drop_gear("普通")
		"event_03":
			hub.drop_gear("希少")
		"event_04":
			var data: Dictionary = hub.random_main_enemy()
			ps.add_material(String(data["material_id"]), 20)
			main.hud.show_toast("素材 +20:%s" % data["material"], Color("#e7d2a8"), 3.0)
	ps.state_changed.emit()


func clear() -> void:
	if not active.is_empty():
		active["left"] = 0.0
		_finish(false)
	_pending.clear()


func _draw() -> void:
	if String(active.get("id", "")) == "event_04":
		var tx := C.tex("walking_house")
		var p: Vector2 = active["house"]
		if tx != null:
			draw_texture_rect(tx, Rect2(p + Vector2(-110, -210 - absf(sin(float(active["left"]) * 4.0)) * 8.0), Vector2(220, 220)), false)
