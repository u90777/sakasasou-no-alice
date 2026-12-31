extends Node2D
## 段階10をまとめる所。ボタン、番号札の取り直し、昇格、柱の背比べ、献立会議。
## 強さの計算は systems/player_state.gd の compute_stats にまとめてある。

const C := preload("res://scripts/systems/content.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const REBIRTH := preload("res://scripts/systems/rebirth.gd")
const JOB := preload("res://scripts/systems/job.gd")
const ARENA := preload("res://scripts/features/arena.gd")
const COUNCIL := preload("res://scripts/features/council.gd")
const PAGES := preload("res://scripts/features/again_pages.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var arena: Node2D
var council: Node2D
var pages: RefCounted
var _t: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	council = COUNCIL.new()
	add_child(council)
	council.setup(self)
	arena = ARENA.new()
	add_child(arena)
	arena.setup(self)
	pages = PAGES.new(self)


func on() -> bool:
	return C.stage() >= 10


func tick(delta: float, _blocked: bool) -> void:
	_t += delta
	if not on():
		return
	arena.tick(delta)
	council.tick(delta)


func targets() -> Array:
	var out := []
	if arena.running and arena.foe != null and arena.foe.alive:
		out.append(arena.foe)
	for r in council.trio:
		if is_instance_valid(r) and r.alive:
			out.append(r)
	return out


func busy() -> bool:
	return arena.running or not council.table.is_empty()


func on_teleported() -> void:
	if arena.running and not hub.life.rooms.active():
		arena.drop()


func on_died() -> void:
	arena.drop()


func on_enemy_defeated(e: Node2D, id: String, local_pos: Vector2) -> void:
	if not on() or (e != null and bool(e.called_back)):
		return
	var kind := String(GameData.enemies_by_id.get(id, {}).get("class", ""))
	if not kind in ["boss", "rare"] or id.begins_with("special"):
		kind = ""
	var b := BUTTONS.roll(int(ps.depth), main.player.button_pct, kind)
	if not b.is_empty():
		BUTTONS.give(ps, b[0], b[1])
		main.spawn_word(local_pos + Vector2(0, -70), "ボタン", Color("#ffd34d"))
		AudioManager.play_sfx("pickup", 0.05)
		main.hud.whisper("%s(等級%d)を拾いました" % [BUTTONS.by_id(b[0])["name"], b[1]], Color("#ffe7a8"), 2.4)
		if not ws.d["told"].has("button"):
			ws.d["told"]["button"] = true
			hub.life.say_later("ボタンを拾いました。\n「メニュー」の「ボタン」で、装備の穴に縫い付けられます")
	council.on_kill()
	_count_quest()


# ---------------- 昇格の依頼
static func quest_need() -> int:
	return int(C.dict("config/stage10.json").get("advanced", {}).get("quest_kills", 200))


func quest_count() -> int:
	return mini(quest_need(), int(ps.adv["count"].get(ps.job, 0)))


func _count_quest() -> void:
	if int(ps.depth) < 1 or int(ps.level) < int(ps.max_level) or ps.adv["got"].has(ps.job):
		return
	var n := int(ps.adv["count"].get(ps.job, 0)) + 1
	ps.adv["count"][ps.job] = n
	if n == quest_need():
		AudioManager.play_sfx("quest_done", 0.0)
		main.hud.show_banner("「職務経歴」が書けました。受付の「届け出」で提出できます", 4.6)


func submit() -> bool:
	if ps.adv["got"].has(ps.job) or quest_count() < quest_need() or int(ps.level) < int(ps.max_level):
		return false
	ps.adv["got"][ps.job] = true
	hub.save("advanced")
	return true


func set_advanced(id: String) -> bool:
	if not JOB.set_advanced(ps, id):
		return false
	main.player.adv.clear()
	hub.deep.apply_job()
	hub.save("advanced")
	return true


# ---------------- 番号札の取り直し
## 控えを別に残し、1回の書き込みで終える。途中で終わっても、前か後のどちらかの正しい記録が残る
func rebirth() -> bool:
	if not REBIRTH.ready(ps, ws):
		return false
	if hub.live:
		hub.save("before")
		hub.SAVE.keep_as("slot_before_rebirth.json")
	REBIRTH.do(ps)
	ps.depth = hub.deep.DEPTH.current(ws, ps)
	main.spawner.clear_all()
	main.player.adv.clear()
	hub.deep.apply_job()
	main.player.reload_stats(true)
	hub._apply_phone()
	hub.save("rebirth")
	AudioManager.play_sfx("page_turn", 0.0)
	return true


# ---------------- 触れる物
func station(id: String) -> bool:
	match id:
		"arena":
			pages.arena()
		"council":
			pages.council()
		_:
			return false
	return true


func nearest(wp: Vector2) -> Dictionary:
	return arena.nearest(wp)


func interact(o: Dictionary) -> bool:
	if String(o.get("kind", "")) == "arena_out":
		arena.give_up()
		return true
	return false


func tracker_lines() -> Array:
	if not on():
		return []
	if arena.running:
		return ["背比べ 残り%d秒  回復 残り%d回" % [int(ceil(arena.left)), maxi(0, int(main.player.heals_left))]]
	var l: String = council.line()
	return [l] if l != "" else []


## 街の絵。初心者は柱の横で見ている
func draw_town(ci: Node2D) -> void:
	if not on():
		return
	PEOPLE.draw_person(ci, "beginner", Vector2(318, 432), -1.0, _t, 1, 0.34)
	for i in range(int(ws.d["arena"]["pillars"]) - 1):
		ci.draw_rect(Rect2(212, 262 - 16 * mini(i, 6), 56, 14), Color("#a8734a"))
		ci.draw_rect(Rect2(212, 262 - 16 * mini(i, 6), 56, 14), Color("#1d1a26"), false, 3.0)
	if council.side() >= 0:
		council.draw_cloth(ci, Rect2(-280, 372, 80, 40), council.side())
