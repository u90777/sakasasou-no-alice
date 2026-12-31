extends Node
## フィールドごとの「ここだけの決まり」。数値は features.json の field_rules にある。

const C := preload("res://scripts/systems/content.gd")

var hub: Node2D
var main: Node
var tide_left: float = 0.0
var breath: float = 0.0                 # 寝息の丘の息の進み
var _drop_timer: float = 4.0
var _tide_timer: float = 0.0
var _walked: float = 0.0
var _last_pos: Vector2 = Vector2.ZERO
var _skills: Array[float] = []
var _ear_cd: float = 0.0
var _told: Dictionary = {}
var _time: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	_tide_timer = C.num("field_rules/seabed_tide_every_sec", 100) * 0.5
	_last_pos = main.get_player_world_pos()


func _tell(key: String, text: String) -> void:
	if not _told.has(key):
		_told[key] = true
		main.hud.whisper(text, Color("#e7d2a8"), 4.5)


func tick(delta: float, fid: String, blocked: bool) -> void:
	_time += delta
	var pl: CharacterBody2D = main.player
	var wp: Vector2 = main.get_player_world_pos()
	var moved := wp.distance_to(_last_pos)
	_last_pos = wp
	_ear_cd = maxf(0.0, _ear_cd - delta)

	if fid == "ceiling" and not blocked:
		_tell(fid, "濃くなった影の上に、家具が落ちます。敵にも当たります")
		_drop_timer -= delta
		if _drop_timer <= 0.0:
			var ev: Array = C.cfg("field_rules/ceiling_drop_every_sec", [5, 8])
			_drop_timer = randf_range(float(ev[0]), float(ev[1]))
			var p := wp + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 240.0)
			var tx: String = ["falling_chair", "drop_wardrobe", "upside_table"][randi() % 3]
			hub.hazards.add_drop(p, C.num("field_rules/ceiling_drop_radius", 78), C.num("field_rules/ceiling_drop_warn_sec", 1.3), int(pl.max_hp * C.num("field_rules/ceiling_drop_player_pct", 12) / 100.0), int(pl.attack_power * C.num("field_rules/ceiling_drop_enemy_mult", 6)), tx)

	if fid == "valley" and moved < 400.0:
		_walked += moved
		if _walked >= C.num("field_rules/valley_page_px", 4200):
			_walked = 0.0
			turn_page()

	# 満潮: 10秒間、岩や物を越えられる
	if tide_left > 0.0:
		tide_left -= delta
		if tide_left <= 0.0:
			pl.collision_mask = 4
			main.hud.whisper("潮が引きました", Color("#cfe6f2"), 2.0)
	elif fid == "seabed" and not blocked:
		_tide_timer -= delta
		if _tide_timer <= 0.0:
			_tide_timer = C.num("field_rules/seabed_tide_every_sec", 100)
			start_tide()

	# 寝息の丘: 息を吐く間は追い風
	var mults: Dictionary = pl.speed_mults
	if fid == "sleep":
		_tell(fid, "丘が息を吐く間は追い風です。風の線が流れる間、速く歩けます")
		breath = fposmod(breath + delta / C.num("field_rules/sleep_breath_sec", 9), 1.0)
		if is_exhaling():
			mults["breath"] = C.num("field_rules/sleep_tailwind_mult", 1.3)
		else:
			mults.erase("breath")
	else:
		mults.erase("breath")


func is_exhaling() -> bool:
	return breath >= 0.5


func start_tide() -> void:
	tide_left = C.num("field_rules/seabed_tide_sec", 10)
	main.player.collision_mask = 0
	AudioManager.play_sfx("broadcast", 0.0, -4.0)
	hub.life.mark("tide")
	main.hud.whisper("満潮です。10秒間、岩を越えられます", Color("#e7d2a8"), 4.0)


func turn_page() -> void:
	if _trick_near("block_pages"):
		return   # 栞の敵が、ページを押さえている
	hub.life.mark("page")
	var lay: RefCounted = main.layout
	lay.valley_page = (int(lay.valley_page) + 1) % maxi(1, int(C.num("field_rules/valley_pages", 3)))
	AudioManager.play_sfx("page_turn", 0.02)
	main.chunk_manager.rebuild_where(func(c: Vector2i) -> bool:
		return hub.objects.field_at(Vector2((float(c.x) + 0.5) * 1024.0, (float(c.y) + 0.5) * 1024.0)) == "valley")
	main.hud.whisper("ページがめくれました。道が変わります", Color("#e7d2a8"), 3.0)


## 耳の森: 技を続けて使うと耳が向き、群れが集まる
func on_skill(fid: String) -> void:
	if fid != "ear":
		return
	var win := C.num("field_rules/ear_window_sec", 9)
	_skills.append(_time)
	_skills = _skills.filter(func(t: float) -> bool: return _time - t <= win)
	if _skills.size() >= int(C.num("field_rules/ear_skill_count", 4)):
		_skills.clear()
		attract_ears()


func attract_ears() -> bool:
	if _ear_cd > 0.0 or hub.life.flag("quiet_ears") or _trick_near("quiet_ear"):
		return false
	_ear_cd = C.num("field_rules/ear_cooldown_sec", 20)
	main.hud.whisper("森の耳が、こちらを向きました。敵の群れが集まってきます", Color("#e7d2a8"), 3.6)
	hub.summon_groups(2, "ear")
	return true


## 決まりを止める敵が、近くにいるか
func _trick_near(flag: String) -> bool:
	for e in main.spawner.get_active_enemies():
		if bool(e.mv.get(flag, false)) and e.global_position.distance_to(main.player.global_position) < 620.0:
			return true
	return false
