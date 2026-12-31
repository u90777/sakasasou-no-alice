extends RefCounted
## 珍しい敵12種類と、フィールドの主12種類が、いつ、どこに出るか(段階8)。
## 主は決まった場所にいて、倒すと600秒後にまた出る。珍しい敵は、条件が合う間、240秒ごとに35%で出る。

const C := preload("res://scripts/systems/content.gd")
const BIG := preload("res://scripts/enemy/big_tricks.gd")

var deep: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var _rare_t: float = 0.0
var _look: float = 0.0
var now: Node2D = null          # 今出ている主
var _spots: Dictionary = {}


func _init(p_deep: Node2D) -> void:
	deep = p_deep
	hub = deep.hub
	main = hub.main
	ws = hub.ws
	_rare_t = float(GameData.get_spawn_setting("rare_try_every_seconds", 240)) * 0.5


static func cfg() -> Dictionary:
	return C.dict("config/stage8.json").get("big", {})


static func list(kind: String) -> Array:
	return cfg().get(kind, {}).keys()


static func enemy(id: String) -> Dictionary:
	return GameData.enemies_by_id.get(id, {})


## 主のいる場所
func spot(id: String) -> Vector2:
	if not _spots.has(id):
		var o: Array = cfg()["boss"][id]["spot"]
		_spots[id] = deep.place(String(enemy(id)["field"]), Vector2(float(o[0]), float(o[1])))
	return _spots[id]


func ready(id: String) -> bool:
	return float(ws.d["big_next"].get(id, 0.0)) <= float(ws.d["play_seconds"])


## 時間帯、天気、出来事の条件
func fits(id: String, c: Dictionary) -> bool:
	var e := enemy(id)
	if not e["times"].has(hub.part_name()) or not e["weathers"].has(hub.life.weather_name()):
		return false
	var need := String(c.get("need", ""))
	return need == "" or bool(hub.life.conditions().get(need, false))


func tick(delta: float, blocked: bool) -> void:
	if now != null and (not is_instance_valid(now) or not now.is_active() or not now.trk.has("big_kind")):
		now = null
	_look -= delta
	if _look > 0.0 or C.stage() < 8:
		return
	_look = 0.5
	if blocked or not main.spawner.extra_groups.is_empty():
		return
	var wp: Vector2 = main.get_player_world_pos()
	for id in list("boss"):
		if now == null and ready(id) and wp.distance_to(spot(id)) < float(cfg().get("near_px", 1300)) and String(enemy(id)["field"]) == hub.field_id and fits(id, cfg()["boss"][id]):
			now = summon(id, spot(id))
			if now != null:
				main.hud.show_banner("この場所の主「%s」がいます" % enemy(id)["name"], 4.0)
	_rare_t -= 0.5
	if _rare_t > 0.0:
		return
	var may := list("rare").filter(func(id: String) -> bool: return String(enemy(id)["field"]) == hub.field_id and fits(id, cfg()["rare"][id]) and _near(String(cfg()["rare"][id].get("near", "")), wp))
	if may.is_empty():
		_rare_t = 3.0
		return
	_rare_t = float(GameData.get_spawn_setting("rare_try_every_seconds", 240))
	if randf() * 100.0 < float(GameData.get_spawn_setting("rare_try_pct", 35)):
		show_rare(String(may[randi() % may.size()]))


func _near(kind: String, wp: Vector2) -> bool:
	if kind == "":
		return true
	return hub.objects.items.any(func(o: Dictionary) -> bool: return String(o["kind"]) == kind and wp.distance_to(o["pos"]) < 1100.0)


func show_rare(id: String) -> Node2D:
	for i in range(14):
		var p: Vector2 = main.get_player_world_pos() + Vector2.from_angle(randf() * TAU) * 400.0
		if not hub.is_reserved_world(p, 170.0):
			var e := summon(id, p)
			if e != null:
				AudioManager.play_sfx("bell_call", 0.0, -4.0)
				main.hud.show_banner("珍しい「%s」が、近くにいます" % enemy(id)["name"], 4.0)
			return e
	return null


func summon(id: String, wp: Vector2) -> Node2D:
	var d := enemy(id)
	var before: Array = main.spawner.get_active_enemies()
	var at: Vector2 = hub.to_global(wp)
	main.spawner.spawn_specific_group(d, at, 1, maxi(int(main.get_enemy_level_at_local_pos(at)), 1), String(d["field"]))
	for e in main.spawner.get_active_enemies():
		if not before.has(e):
			e.global_position = at
			BIG.begin(e, String(d["class"]))
			return e
	return null


## 倒した時のごほうび。素材は、いつもの仕組みで必ず落ちる
func on_defeated(e: Node2D, id: String, local_pos: Vector2) -> void:
	var kind := String(enemy(id).get("class", ""))
	if not kind in ["rare", "boss"] or id.begins_with("special"):
		return
	var rar := "希少"
	if kind == "boss":
		ws.d["big_next"][id] = float(ws.d["play_seconds"]) + float(GameData.get_spawn_setting("boss_respawn_seconds", 600))
		var pct: Dictionary = GameData.get_loot_setting("boss_rarity_pct", {"希少": 90, "伝説": 10})
		if randf() * 100.0 < float(pct.get("伝説", 10)):
			rar = "伝説"
		now = null
	var it: Dictionary = hub.QUESTS.LOOT.create_gear_item(int(main.player_state.level), String(enemy(id)["field"]), main.player_state, GameData, null, rar)
	deep.dress(it, "boss" if kind == "boss" else "rare")
	main.spawn_gear_drop_at(it, local_pos + Vector2(0, 40))
	var cr: Array = cfg()["coins_" + kind]
	var n := randi_range(int(cr[0]), int(cr[1]))
	deep.add_coins(n)
	hub.life.maybe_head("boss" if kind == "boss" else "event")
	deep.maybe_key(kind)
	AudioManager.play_sfx("quest_done", 0.0)
	main.hud.show_banner("「%s」を倒しました。お釣り+%d" % [enemy(id)["name"], n], 4.6)
	hub.save("big")


func hint_line(id: String, kind: String) -> String:
	var c: Dictionary = cfg()[kind][id]
	var t := String(c["hint"])
	if kind == "boss":
		if not ready(id):
			return "%s。あと%d分で、また出ます" % [t, int(ceil((float(ws.d["big_next"][id]) - float(ws.d["play_seconds"])) / 60.0))]
		t += "。%s" % hub.way_to(spot(id))
		if fits(id, c):
			t += "。今、出ています"
	elif fits(id, c):
		t += "。今、条件が合っています"
	return t


func tracker() -> Array:
	if now == null or not is_instance_valid(now):
		return []
	return ["主「%s」 体力%d%%" % [now.enemy_name, int(ceil(100.0 * float(now.current_hp) / float(maxi(1, now.max_hp))))]]
