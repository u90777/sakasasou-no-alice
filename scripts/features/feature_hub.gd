extends Node2D
## 段階4〜6の遊びをまとめる所。街、住人、仲間、出来事、裁判、記録の保存をつなぐ。
## この下の座標は、すべて世界の座標(原点のずれは、この部品の位置で直す)。

const C := preload("res://scripts/systems/content.gd")
const WS := preload("res://scripts/systems/world_state.gd")
const SAVE := preload("res://scripts/systems/save_system.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const QUESTS := preload("res://scripts/systems/quest_system.gd")
const CHUNK := preload("res://scripts/world/world_chunk.gd")
const HAZARDS := preload("res://scripts/features/hazard_layer.gd")
const OBJECTS := preload("res://scripts/features/world_objects.gd")
const RULES := preload("res://scripts/features/field_rules.gd")
const TOWN := preload("res://scripts/features/town.gd")
const FOLK := preload("res://scripts/features/town_folk.gd")
const BOOK := preload("res://scripts/systems/story_book.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const COMPANION := preload("res://scripts/features/companion.gd")
const EVENTS := preload("res://scripts/features/event_director.gd")
const COURT := preload("res://scripts/features/court.gd")
const PAGES := preload("res://scripts/features/pages.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const ALICE := preload("res://scripts/features/alice.gd")
const DIALOGUE := preload("res://scripts/ui/dialogue_ui.gd")
const HUD_EXTRA := preload("res://scripts/ui/hud_extra.gd")
const EMOTE := preload("res://scripts/ui/emote_ui.gd")
const WEATHER := preload("res://scripts/ui/weather_layer.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const LIFE := preload("res://scripts/features/life.gd")
const DEEP := preload("res://scripts/features/deep.gd")
const FIN := preload("res://scripts/features/finale.gd")
const AGAIN := preload("res://scripts/features/again.gd")
const SIGHTS := preload("res://scripts/features/sights.gd")
const MUSIC := preload("res://scripts/features/music.gd")
const DAYS := preload("res://scripts/features/days.gd")
const GUIDE := preload("res://scripts/features/guide.gd")
const STORY := preload("res://scripts/features/main_story.gd")
const TALES := preload("res://scripts/features/tale_story.gd")
const BEST := preload("res://scripts/systems/best_gear.gd")
const PARTY_IDS := ["nemu", "kado", "yoru"]
const TOWN_SPAWN := Vector2(0, 60)

var main: Node
var ws: RefCounted
var quests: RefCounted
var pages: RefCounted
var story: Node2D                      # 本編
var tales: Node2D                      # 住人の過去の話
var guide: Node2D                      # 道案内。次に何をするか、どこへ行くか
var life: Node2D                        # 段階7: 釣り、採集、集める物、隠れた街
var deep: Node2D                        # 段階8: 深さ、道、主、迷宮、市場、家
var fin: Node2D                         # 段階9: 余白、台所、階段、会、祭り
var sights: Node2D                      # 名所めぐり
var music: RefCounted                   # エリア、街、強い敵の曲の切り替え
var days: Node2D                        # 段階11: 評判、花壇、宝の地図、続柄、留守番
var again: Node2D                       # 段階10: ボタン、番号札、昇格、背比べ、献立会議
var cushion: bool = false              # 温かい座布団に座っている
var book: RefCounted                   # サイドストーリーと、番号札の判
var hazards: Node2D
var objects: Node2D
var rules: Node
var town: Node2D
var residents: Node2D
var folk: Node2D
var events: Node2D
var court: Node2D
var companions: Array = []
var panel: CanvasLayer
var dialogue: CanvasLayer
var alice: RefCounted
var hud_extra: Control
var emote: PanelContainer
var weather_layer: CanvasLayer
var fx: Node2D

var in_town: bool = false
var town_id: String = ""               # 今いる街。街の外なら空
var field_id: String = "parlor"
var action: Dictionary = {}
var live: bool = false                 # 本編(記録を保存する)。自動テストでは false
var last_save_ok: bool = true
var load_message: String = ""
var ticket_left: float = 0.0
var mounted: bool = false

var _save_t: float = 60.0
var _slow_t: float = 0.0
var _badge_t: float = 0.0
var _second_t: float = 0.0
var _fade: float = 1.0
var _fade_from: Color = Color.WHITE
var _tint_t: float = 0.0
var _rings: Array[Dictionary] = []
var _stomp_t: float = 0.0
var _combat_t: float = 0.0
var _combo_t: float = 10.0
var _sit_t: float = 0.0
var _sit_shadow: bool = false
var _gesture_left: float = 0.0
var _playback: Array = []
var _play_t: float = 0.0
var _start_pos: Vector2 = Vector2.ZERO
var _used_skill: bool = false
var _tut_end: float = 14.0
var _perform_left: float = 0.0
var _was_town: String = ""
var _new_game: bool = false


# ================ 始まり
## 主人公の記録を読み込む。画面を組み立てる前に呼ぶ。
func prepare(p_main: Node) -> void:
	main = p_main
	SETTINGS.apply_weight()
	ws = WS.new()
	# 古い題名画面のまま自動更新を受けた時も、記録を残す(画面の無い自動テストだけは残さない)
	if SAVE.start_mode == "" and DisplayServer.get_name() != "headless":
		SAVE.start_mode = "continue" if SAVE.exists() else "new"
	live = SAVE.start_mode != ""
	if SETTINGS.values.is_empty():
		SETTINGS.load_all()
	if SAVE.start_mode == "continue":
		var r := SAVE.read()
		if not r["data"].is_empty():
			main.player_state.from_dict(r["data"]["player"])
			ws.from_dict(r["data"].get("world", {}))
			if String(r["source"]) == "backup" or bool(r["damaged"]):
				load_message = GameData.get_text("load_error", "記録を読み込めませんでした。前回の控えから再開します")
		else:
			load_message = "記録を読み込めませんでした。新しく始めます"
			_new_game = true
	elif SAVE.start_mode == "new":
		_new_game = true
	if int(ws.d["tickets"]) < 0:
		ws.d["tickets"] = int(C.num("ticket/start", 1))
	CHUNK.town_rects = TOWN.rects()
	CHUNK.keep_clear_world = COURT.POS
	CHUNK.clear_rects = [LIFE.ROOMS.area()]
	CHUNK.day_tint = _tint_of(int(ws.d["part"]))
	main.layout.night_flips = ws.d["night_flips"]


func start() -> void:
	quests = QUESTS.new(ws, main.player_state)
	book = BOOK.new(ws, main.player_state)
	quests.listener = _on_story_event
	panel = PANEL.new()
	main.add_child(panel)
	dialogue = DIALOGUE.new()
	main.add_child(dialogue)
	weather_layer = WEATHER.new()
	main.add_child(weather_layer)
	court = COURT.new()
	life = LIFE.new()
	town = TOWN.new()
	objects = OBJECTS.new()
	residents = PEOPLE.new()
	folk = FOLK.new()
	events = EVENTS.new()
	hazards = HAZARDS.new()
	hazards.main = main
	for n in [court, town, objects, residents, folk, events, hazards]:
		add_child(n)
	rules = RULES.new()
	add_child(rules)
	fx = Node2D.new()
	fx.z_index = 6
	fx.draw.connect(_draw_fx)
	add_child(fx)
	pages = PAGES.new(self)
	for n in [court, town, objects, residents, folk, events, rules]:
		n.setup(self)
	add_child(life)
	move_child(life, town.get_index())
	life.setup(self)
	deep = DEEP.new()
	add_child(deep)
	deep.setup(self)
	fin = FIN.new()
	add_child(fin)
	move_child(fin, hazards.get_index())
	fin.setup(self)
	again = AGAIN.new()
	add_child(again)
	move_child(again, hazards.get_index())
	again.setup(self)
	days = DAYS.new()
	add_child(days)
	move_child(days, hazards.get_index())
	days.setup(self)
	sights = SIGHTS.new()
	add_child(sights)
	move_child(sights, hazards.get_index())
	sights.setup(self)
	music = MUSIC.new(self)
	story = STORY.new()
	tales = TALES.new()
	add_child(story)
	add_child(tales)
	story.setup(self)
	tales.setup(self)
	guide = GUIDE.new()
	add_child(guide)
	guide.setup(self)
	weather_layer.set_weather(life.weather())
	hud_extra = HUD_EXTRA.new()
	main.hud._safe_container.add_child(hud_extra)
	hud_extra.setup(self)
	emote = EMOTE.new()
	main.hud._root.add_child(emote)
	emote.setup(self)
	main.hud.blocking_controls.append(emote)
	main.hud.laid_out.connect(_layout_hud)
	hud_extra.action_pressed.connect(func() -> void: interact(action))
	hud_extra.bed_pressed.connect(toggle_bed)
	hud_extra.guide_pressed.connect(func() -> void:
		if not (story if guide.chosen() == GUIDE.MAIN else tales).poke():
			pages.quest_list())
	hud_extra.map_pressed.connect(func() -> void: pages.map())
	hud_extra.warp_pressed.connect(open_warp)
	main.inventory_ui.buttons_requested.connect(func(it: Dictionary) -> void: again.pages.sew_on(it))
	main.hud.menu_pressed.connect(func() -> void: pages.menu())
	main.hud.context_pressed.connect(func() -> void: interact(action))
	main.hud.world_tapped.connect(_on_world_tap)
	main.player_state.inventory_changed.connect(func() -> void: _badge_t = 0.0)
	main.player_state.equipment_changed.connect(func(_s: String) -> void: _badge_t = 0.0)
	objects.open_far_doors()
	panel.closed.connect(func() -> void:
		main.hud.reset_inputs()
		apply_settings())

	var pl: CharacterBody2D = main.player
	pl.acted.connect(_on_acted)
	pl.skill_used.connect(func(id: String) -> void:
		_used_skill = true
		life.on_skill(id)
		rules.on_skill(field_id))
	pl.hit_landed.connect(func(weak: bool) -> void:
		if weak:
			quests.on_event("weak"))
	pl.multi_hit.connect(func(n: int) -> void:
		if n >= 5:
			quests.on_event("multi"))
	main.player_state.leveled_up.connect(func(_a: int, _b: int) -> void: _apply_phone())

	# 記録の場所から始める
	for k in ws.d["landmarks"].keys():
		var a: Array = ws.d["landmarks"][k]
		main.chunk_manager.visited_landmarks[k] = Vector2(float(a[0]), float(a[1]))
	main.kill_count = int(ws.d["total_kills"])
	main.set_respawn_world(ws.vec("respawn") if live else Vector2.ZERO)
	life.begin()
	if live:
		main.teleport_to_world_pos(ws.vec("pos"))
	sync_origin()
	_start_pos = main.get_player_world_pos()
	town_id = TOWN.at(main.get_player_world_pos())
	in_town = town_id != ""
	_was_town = town_id
	for id in ws.d["party"]:
		_add_companion(String(id))
	if live:
		quests.tick_date(QUESTS.today())
		if String(ws.d["drink"]) != "" and float(ws.d["drink_left"]) > 0.0:
			set_mod("drink", C.cfg("drink/buffs/" + String(ws.d["drink"]), {}))
		_quit_gift()
	apply_settings()
	_layout_hud()
	objects.rebuild()
	fin.after_start()
	days.after_start(_new_game)
	alice = ALICE.new(self)
	if load_message != "":
		main.hud.show_banner(load_message, 7.0)
	if live and _new_game:
		_begin_new.call_deferred()
	elif live and alice.needs_prologue():
		alice.prologue.call_deferred(func() -> void:   # 前の版から続けている人にも、一度だけ見せる
			if not ws.d["story"].has("chapter1") and town_id == TOWN.MAIN_ID:
				chapter1())
	elif live and not ws.d["story"].has("chapter1") and town_id == TOWN.MAIN_ID:
		chapter1.call_deferred()


func _begin_new() -> void:
	ws.set_vec("pos", TOWN_SPAWN)
	alice.prologue(func() -> void:
		pages.mirror(true, func() -> void:
			save("new")
			chapter1()))


func _layout_hud() -> void:
	hud_extra.left_handed = bool(SETTINGS.fetch("left_handed"))
	hud_extra.layout()
	if days != null:
		days.layout()


func apply_settings() -> void:
	var df := SETTINGS.difficulty()
	main.player.damage_taken_mult = float(df.get("damage_taken", 1.0)) if live else 1.0
	apply_light()
	main.shake_scale = float(SETTINGS.fetch("shake")) if live else 1.0
	if main.atmosphere_layer != null and "light" in main.atmosphere_layer:
		main.atmosphere_layer.light = float(SETTINGS.fetch("light"))
	if bool(SETTINGS.fetch("finish")) != main.finish_layer.on:
		main.finish_layer.set_on(bool(SETTINGS.fetch("finish")))
	main.hud._layout_controls()
	SETTINGS.apply_font(main.hud._root)
	_apply_phone()


func apply_light() -> void:
	main.player.visual.light_strength = 0.0 if life.light_off else float(SETTINGS.fetch("light"))


func enemy_hp_mult() -> float:
	return float(SETTINGS.difficulty().get("enemy_hp", 1.0)) if live else 1.0


func sync_origin() -> void:
	position = -main.world_origin


# ================ 保存
func save(_reason: String = "") -> bool:
	if not live:
		return true
	ws.set_vec("pos", COURT.gate_pos() + Vector2(0, 60) if court.running else (life.rooms.back_pos if life.rooms.active() else main.get_player_world_pos()))
	ws.set_vec("respawn", main.get_respawn_world_pos())
	var lm := {}
	for k in main.chunk_manager.visited_landmarks.keys():
		var v: Vector2 = main.chunk_manager.visited_landmarks[k]
		lm[k] = [v.x, v.y]
	ws.d["landmarks"] = lm
	ws.d["total_kills"] = main.kill_count
	var ok := SAVE.write({"player": main.player_state.to_dict(), "world": ws.to_dict()})
	if not ok and last_save_ok:
		main.hud.show_banner("記録を保存できませんでした。端末の空き容量をご確認ください", 5.0)
	last_save_ok = ok
	_save_t = C.num("save/autosave_seconds", 60)
	return ok


# ================ 時間帯と天気
func part_name() -> String:
	var ps: Array = C.cfg("day/parts", ["朝", "昼", "夕", "夜"])
	return String(ps[int(ws.d["part"]) % ps.size()])


func part_serial() -> int:
	return int(ws.d["part_count"])


func _tint_of(part: int) -> Color:
	var a: Array = C.cfg("day/tints", ["#ffffff"])
	return Color(String(a[part % a.size()]))


func weather_name() -> String:
	return life.weather_name() if life != null else "晴れ"


func advance_part(step: int = 1) -> void:
	_fade_from = CHUNK.day_tint
	_fade = 0.0
	ws.d["part"] = posmod(int(ws.d["part"]) + step, 4)
	ws.d["part_count"] = int(ws.d["part_count"]) + 1
	ws.d["part_time"] = 0.0
	residents.on_part_changed()
	objects.rebuild()


func set_weather(i: int) -> void:
	ws.d["weather"] = posmod(i, 5)
	weather_layer.set_weather(life.weather())
	objects.rebuild()


func set_mod(key: String, mods: Dictionary) -> void:
	var tm: Dictionary = main.player_state.temp_mods
	if mods.is_empty():
		tm.erase(key)
	else:
		tm[key] = mods
	main.player.reload_stats()


func drink(id: String) -> void:
	ws.d["drink"] = id
	ws.d["drink_left"] = C.num("drink/seconds", 900)
	AudioManager.play_sfx("drink", 0.0)
	set_mod("drink", C.cfg("drink/buffs/" + id, {}))
	weather_layer.set_weather(life.weather())
	objects.rebuild()


# ================ 場所の判定(main からも呼ばれる)
func is_reserved_world(p: Vector2, margin: float = 0.0) -> bool:
	for trk in CHUNK.town_rects:
		if trk.grow(margin).has_point(p):
			return true
	if LIFE.ROOMS.area().grow(margin).has_point(p):
		return true
	var r: Rect2 = court.rect().grow(200.0 + margin)
	return r.has_point(p)


func is_busy() -> bool:
	return court.running or life.rooms.active() or not events.active.is_empty() or (fin != null and fin.busy()) or (again != null and again.busy())


func random_main_enemy() -> Dictionary:
	var es: Array = GameData.get_stage1_enemies_for_field(field_id)
	if es.is_empty():
		return GameData.enemies_by_id["parlor_01"]
	return es[randi() % es.size()]["data"]


func summon_groups(n: int, fid: String = "") -> void:
	for i in range(n):
		var es: Array = GameData.get_stage1_enemies_for_field(fid if fid != "" else field_id)
		if es.is_empty():
			continue
		var e: Dictionary = es[randi() % es.size()]["data"]
		main.spawner.queue_group(e, int(e.get("group", [5])[0]), Callable(), 460.0)


func drop_gear(min_rarity: String, near: Vector2 = Vector2.INF) -> Dictionary:
	var it := QUESTS.make_gear(min_rarity, main.player_state, field_id)
	var at: Vector2 = main.player.global_position + Vector2(randf_range(-50, 50), 70) if near == Vector2.INF else near
	main.spawn_gear_drop_at(it, at)
	return it


# ================ 1コマごと
func _process(delta: float) -> void:
	if quests == null:
		return
	tick(delta)


func tick(delta: float) -> void:
	sync_origin()
	var pl: CharacterBody2D = main.player
	var wp: Vector2 = main.get_player_world_pos()
	ws.d["play_seconds"] = float(ws.d["play_seconds"]) + delta
	ws.d["session_seconds"] = float(ws.d["session_seconds"]) + delta
	_combat_t = maxf(0.0, _combat_t - delta)
	town_id = TOWN.at(wp)
	in_town = town_id != ""
	pl.in_safe_zone = in_town and live
	if town_id != _was_town:
		_was_town = town_id
		if in_town:
			_enter_town()
	if in_town and not pl.is_dead and pl.current_hp < pl.max_hp:
		_heal_quiet(float(pl.max_hp) * C.num("town/regen_pct_per_sec", 25) / 100.0 * delta)
	field_id = main._current_field_id if main._current_field_id != "" else field_id

	town.tick(delta)
	residents.tick(delta)
	folk.tick(delta)
	objects.tick(delta)
	court.tick(delta)
	life.tick(delta, in_town or court.running or pl.is_dead or not live)
	deep.tick(delta, in_town or court.running or pl.is_dead)
	fin.tick(delta, in_town or court.running or pl.is_dead)
	again.tick(delta, in_town or court.running or pl.is_dead)
	days.tick(delta, in_town or court.running or pl.is_dead)
	sights.tick(delta)
	music.tick(delta)
	if live or events.enabled:
		events.tick(delta, in_town or court.running or life.rooms.active() or pl.is_dead or not live or fin.busy() or again.busy() or field_id == "blank")
	rules.tick(delta, field_id, in_town or court.running or life.rooms.active() or not live)
	if live:
		story.tick(delta)
		tales.tick(delta)
		guide.tick(delta)
	weather_layer.wind = field_id == "sleep" and rules.is_exhaling()

	_tick_clock(delta)
	_tick_ticket(delta, wp)
	_tick_gesture(delta)
	_tick_playback(delta)
	_tick_callbacks()
	_tick_combo(delta)
	for i in range(_rings.size() - 1, -1, -1):
		_rings[i]["t"] = float(_rings[i]["t"]) + delta * 2.2
		if float(_rings[i]["t"]) >= 1.0:
			_rings.remove_at(i)
	fx.queue_redraw()

	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_t = 0.15
		_refresh_action(wp)
		_refresh_context()
		_badge_t -= 0.15
		if _badge_t <= 0.0:
			_badge_t = 3.0
			_refresh_badges()
		hud_extra.set_tracker(tracker_lines())
		hud_extra.set_guide(guide.goal)
	_second_t += delta
	if _second_t >= 1.0:
		_second_t -= 1.0
		_every_second(wp)
	_save_t -= delta
	if _save_t <= 0.0:
		save("auto")


func _heal_quiet(v: float) -> void:
	var pl: CharacterBody2D = main.player
	pl.set_meta("frac", float(pl.get_meta("frac", 0.0)) + v)
	var n := int(float(pl.get_meta("frac")))
	if n > 0:
		pl.set_meta("frac", float(pl.get_meta("frac")) - float(n))
		pl.current_hp = mini(pl.max_hp, pl.current_hp + n)
		pl.hp_changed.emit(pl.current_hp, pl.max_hp)


func _every_second(wp: Vector2) -> void:
	# 地図: 歩いた所を残す
	var cell := C.num("map/cell_px", 4096)
	var key := "%d_%d" % [int(floorf(wp.x / cell)), int(floorf(wp.y / cell))]
	if not ws.d["cells"].has(key):
		var hs: Dictionary = GameData.world_tree.get("hidden_sphere", {})
		var hc: Array = hs.get("center_px", [0, 120960])
		ws.d["cells"][key] = "hole" if wp.distance_to(Vector2(float(hc[0]), float(hc[1]))) < float(hs.get("radius_px", 14040)) else field_id
	var s: Dictionary = main.layout.nearest_sphere(wp)
	if not s.is_empty() and float(s["dist"]) < float(main.layout.sphere_core_radius_px):
		ws.d["spheres"][field_id] = true
		ws.d["spheres"]["s%d" % int(s["sphere"])] = true
	if live:
		var g: int = quests.tick_date(QUESTS.today())
		if g > 0:
			main.hud.whisper("本日の依頼の札が、%d枚増えました" % g, Color("#e7d2a8"), 4.0)
	if not in_town:
		quests.on_event("stay", field_id)
	else:
		_story_time()
	if String(ws.d["drink"]) != "":
		ws.d["drink_left"] = float(ws.d["drink_left"]) - 1.0
		if float(ws.d["drink_left"]) <= 0.0:
			ws.d["drink"] = ""
			set_mod("drink", {})
			weather_layer.set_weather(life.weather())
			objects.rebuild()
			main.hud.whisper("天気の効果が切れました", Color("#d8ccb4"), 2.6)
	_tutorial_tick(wp)


func _tick_clock(delta: float) -> void:
	if not life.flag("stop_time"):
		ws.d["part_time"] = float(ws.d["part_time"]) + delta
	if float(ws.d["part_time"]) >= float(GameData.get_world_setting("day_part_seconds", 300)) * (2.0 if String(ws.d["swap"]) == "swap_02" else 1.0):
		advance_part()
	if _fade < 1.0:
		_fade = minf(1.0, _fade + delta / C.num("day/fade_seconds", 6))
		_tint_t -= delta
		if _tint_t <= 0.0 or _fade >= 1.0:
			_tint_t = 0.2
			CHUNK.day_tint = _fade_from.lerp(_tint_of(int(ws.d["part"])), _fade)
			main.chunk_manager.redraw_all()


func _enter_town() -> void:
	dismount()
	main.set_respawn_world(TOWN.spawn_point(town_id))
	if town_id == TOWN.MAIN_ID:
		main.hud.whisper("受付の街", Color("#ffe7a8"), 2.4)
	else:
		main.hud.whisper(String(TOWN.by_id(town_id).get("arrive", "")), Color("#e7d2a8"), 4.0)
	quests.on_event("visit", town_id)
	save("town")
	if town_id == TOWN.MAIN_ID and live and not ws.d["story"].has("chapter1"):
		chapter1()


# ================ 仲間
func can_party(id: String) -> bool:
	return (id in PARTY_IDS and (id != "yoru" or C.stage() >= 9)) or (days != null and id != "" and id == String(ws.d["tie"]["who"]))


func set_party(id: String, join: bool) -> bool:
	if not can_party(id) and join:
		return false
	if join and not ws.d["party"].has(id):
		ws.d["party"].append(id)
		_add_companion(id)
	elif not join and ws.d["party"].has(id):
		ws.d["party"].erase(id)
		for c in companions.duplicate():
			if c.who == id:
				var p: Dictionary = residents.person(id)
				p["pos"] = c.position if town_id == TOWN.MAIN_ID else p["home"]
				companions.erase(c)
				c.queue_free()
	return true


func _add_companion(id: String) -> void:
	for c in companions:
		if c.who == id:
			return
	var c := COMPANION.new()
	c.name = "Companion_" + id
	add_child(c)
	move_child(c, hazards.get_index())
	c.setup(self, id)
	companions.append(c)


func companions_near() -> Array:
	return companions.map(func(c: Node2D) -> Vector2: return c.position)


func fx_ring(at: Vector2, r: float, col: Color) -> void:
	_rings.append({"p": to_local(at), "r": r, "c": col, "t": 0.0})


## 絆5の合体技。敵が近くにいる時だけ、時々出る。
func _tick_combo(delta: float) -> void:
	_combo_t -= delta
	if _combo_t > 0.0 or in_town:
		return
	_combo_t = 1.0
	var who: Node2D = null
	for c in companions:
		if ws.bond_level(c.who) >= 5 and not c.is_dead:
			who = c
	if who == null:
		return
	var r := C.num("companion/combo_radius", 230)
	var hit: Array = main.get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(main.player.global_position) <= r)
	if hit.size() < 3 and not (court.running and hit.size() > 0):
		return
	_combo_t = C.num("companion/combo_every_sec", 45)
	AudioManager.play_sfx("skill_spin", 0.0)
	fx_ring(main.player.global_position, r, Color("#ffe7a8"))
	fx_ring(main.player.global_position, r * 0.7, Color("#9cc3d8"))
	main.hud.whisper("合体技「%s」" % C.dict("config/town_people.json").get("combo_name", ""), Color("#ffe7a8"), 2.4)
	for e in hit:
		if is_instance_valid(e):
			e.take_damage(int(main.player.attack_power * C.num("companion/combo_mult", 3)), (e.global_position - main.player.global_position).normalized() * 200.0, false, false)


# ================ 倒した時、拾った時など(main から)
func on_enemy_defeated(enemy: Node2D, enemy_id: String, local_pos: Vector2) -> void:
	_combat_t = 5.0
	var n: int = ws.bump("kills", enemy_id)
	quests.on_event("kill", enemy_id)
	events.on_enemy_defeated(enemy)
	life.on_enemy_defeated(enemy, enemy_id)
	deep.on_enemy_defeated(enemy, enemy_id, local_pos)
	fin.on_enemy_defeated()
	again.on_enemy_defeated(enemy, enemy_id, local_pos)
	days.on_enemy_defeated(enemy)
	sights.on_enemy_defeated(enemy)
	for c in companions:
		var before: int = ws.bond_level(c.who)
		ws.d["bonds"][c.who] = int(ws.d["bonds"][c.who]) + 1
		if ws.bond_level(c.who) > before:
			AudioManager.play_sfx("quest_done", 0.0)
			main.hud.whisper("%sとの絆が %d になりました" % [c.display_name(), ws.bond_level(c.who)], Color("#e7d2a8"), 4.0)
	if n == 1:
		alice.refresh()
	for s in C.cfg("records/resume_steps", [10, 100, 1000]):
		if n == int(s):
			var e: Dictionary = GameData.enemies_by_id.get(enemy_id, {})
			main.hud.whisper("「%s」のことが、敵図鑑に書き加えられました" % e.get("name", ""), Color("#e7d2a8"), 3.4)
	if enemy_id == "special_01":
		drop_gear("希少", local_pos)
		main.hud.whisper(String(C.dict("config/town_people.json").get("golden_voice", "")), Color("#e7d2a8"), 5.0)
	if bool(enemy.called_back):
		for cb in ws.d["callbacks"]:
			if String(cb["e"]) == enemy_id and bool(cb["reward"]):
				cb["reward"] = false
				drop_gear("上質", local_pos)
				break


func log_gear(item: Dictionary) -> void:
	var g: Dictionary = ws.d["gear_log"]
	var k := String(item.get("name", ""))
	var o := ["普通", "上質", "希少", "伝説"]
	var cur: Dictionary = g.get(k, {"n": 0, "r": "普通", "lv": 0})
	cur["n"] = int(cur["n"]) + 1
	var better: int = o.find(String(item["rarity"])) - o.find(String(cur["r"]))
	if better > 0 or (better == 0 and int(item["level"]) > int(cur["lv"])):
		cur["r"] = String(item["rarity"])
		cur["lv"] = int(item["level"])
	cur["f"] = String(item.get("field_id", "parlor"))
	cur["s"] = String(item.get("slot", ""))
	g[k] = cur
	if o.find(String(item["rarity"])) >= 1:
		quests.on_event("gear")


func on_landmark() -> void:
	quests.on_event("landmark")


func on_player_died() -> void:
	dismount()
	cancel_gesture()
	_end_ticket()
	deep.maze.on_died()
	fin.on_died()
	again.on_died()
	life.on_player_died()
	events.clear()
	var ids: Array = C.array("past_selves.json")
	var a: Array = ws.d["past_selves"]
	a.append({"id": String(ids[a.size() % ids.size()]["id"]), "look": ws.d["appearance"].duplicate(), "level": int(main.player_state.level)})
	while a.size() > int(C.num("past_selves_max", 20)):
		a.pop_front()
	if court.running:
		main.set_respawn_world(COURT.gate_pos() + Vector2(0, 80))


func on_player_respawned() -> void:
	court.stop(false)
	for c in companions:
		c.recall()
	save("respawn")


func on_teleported() -> void:
	sync_origin()
	hazards.clear()
	if fin != null:
		fin.on_teleported()
	if again != null:
		again.on_teleported()
	objects.rebuild()
	rules._last_pos = main.get_player_world_pos()
	for c in companions:
		c.recall()


## ボタンを縫った、服を仕立てた(縫い物教室の評判)
func on_sewn(item: Dictionary = {}) -> void:
	if days.on():
		if item.is_empty():
			days.rep.act("group_06")
		else:
			days.rep.on_sewn(item)


func damage_mult_for(enemy: Node) -> float:
	var eid := String(enemy.get("enemy_id")) if enemy.get("enemy_id") != null else ""
	var fid := String(GameData.enemies_by_id.get(eid, {}).get("field", ""))
	return 1.0 + familiar_pct(fid) / 100.0


# ================ なじみ
func familiar_of(fid: String) -> Dictionary:
	return ws.d["familiar"].get(fid, {"level": 0, "points": 0})


func familiar_need(level: int) -> int:
	return int(C.num("familiar/base_points", 50)) * (level + 1)


func familiar_pct(fid: String) -> float:
	return minf(float(familiar_of(fid)["level"]), C.num("familiar/damage_max_level", 50)) * C.num("familiar/damage_pct_per_level", 1)


func give_familiar(fid: String, mat_id: String, n: int) -> String:
	var m: Dictionary = GameData.materials_by_id.get(mat_id, {})
	if m.is_empty() or not (String(m.get("field", "")) in [fid, ""]) or not main.player_state.consume_material(mat_id, n):
		return "預けられませんでした"
	var f: Dictionary = familiar_of(fid).duplicate()
	f["points"] = int(f["points"]) + n * int(m.get("points", 1))
	var ups := 0
	var gears := 0
	while int(f["points"]) >= familiar_need(int(f["level"])):
		if int(f["level"]) >= int(C.num("familiar/damage_max_level", 50)) and main.player_state.is_inventory_full():
			break   # 持ち物が空くまで、点のまま残す
		f["points"] = int(f["points"]) - familiar_need(int(f["level"]))
		f["level"] = int(f["level"]) + 1
		ups += 1
		if int(f["level"]) > int(C.num("familiar/damage_max_level", 50)):
			var it := QUESTS.make_gear("希少", main.player_state, fid)
			main.player_state.add_gear(it)
			log_gear(it)
			gears += 1
	ws.d["familiar"][fid] = f
	save("familiar")
	if gears > 0:
		return "なじみが%d段になりました。装備を%d個お渡しします" % [int(f["level"]), gears]
	return "なじみが%d段になりました" % int(f["level"]) if ups > 0 else "お預かりしました"


# ================ 呼び戻し
func call_back(e: Dictionary, mat_id: String, need: int) -> bool:
	if String(e["id"]) == "special_02" or not main.player_state.consume_material(mat_id, need):
		return false
	var main_enemy := String(e["class"]) == "main"
	ws.d["callbacks"].append({"e": String(e["id"]), "groups": int(C.num("call_back/main_groups", 3)) if main_enemy else 1, "reward": main_enemy})
	save("call_back")
	return true


func _tick_callbacks() -> void:
	var list: Array = ws.d["callbacks"]
	if list.is_empty() or in_town or court.running or not main.spawner.extra_groups.is_empty() or main.player.is_dead:
		return
	for i in range(list.size()):
		var cb: Dictionary = list[i]
		if int(cb["groups"]) <= 0:
			if not bool(cb["reward"]):
				list.remove_at(i)
				return
			# 群れが全部いなくなったのに1体も倒していなければ、もう1度だけ呼ぶ
			var alive := false
			for e in main.spawner.get_active_enemies():
				alive = alive or (bool(e.called_back) and e.enemy_id == String(cb["e"]))
			if not alive:
				cb["groups"] = 1
			continue
		cb["groups"] = int(cb["groups"]) - 1
		var data: Dictionary = GameData.enemies_by_id[String(cb["e"])]
		main.spawner.queue_group(data, int(data.get("group", [5])[0]), func(e: Node2D) -> void:
			e.called_back = true
			if String(e.enemy_id) == "special_01":
				e.life_left = C.num("golden_phone/seconds", 20), 520.0)
		main.hud.whisper("呼び戻した「%s」が近くにいます" % data["name"], Color("#e7d2a8"), 3.0)
		return


# ================ 報告
func report_quest(id: String) -> void:
	var dust: int = quests.report(id)
	if dust > 0:
		days.rep.act("group_01")
		AudioManager.play_sfx("quest_done", 0.0)
		panel.note("報告しました。銀貨+%d" % dust)
		main.hud.show_toast("報告しました。銀貨+%d" % dust, Color("#ffe7a8"), 2.6)
		save("quest")


func report_daily(i: int) -> Dictionary:
	var it: Dictionary = quests.report_daily(i, field_id)
	if not it.is_empty():
		log_gear(it)
		days.rep.act("group_01")
		AudioManager.play_sfx("quest_done", 0.0)
		save("daily")
	return it


func deliver_lost(id: String) -> String:
	if not ws.d["lost_carry"].has(id):
		return ""
	var it := C.by_id("lost_items.json", id)
	ws.d["lost_carry"].erase(id)
	ws.d["lost_done"][id] = true
	AudioManager.play_sfx("quest_done", 0.0)
	save("lost")
	return "「%s」は、%s" % [it["name"], it["taker"] if String(it["taker"]).contains("引き取") else String(it["taker"]) + "、引き取りました"]


# ================ 縮尺の切符
func buy_ticket() -> bool:
	var cost := int(C.num("ticket/dust", 10))
	if main.player_state.dust < cost:
		return false
	main.player_state.dust -= cost
	ws.d["tickets"] = int(ws.d["tickets"]) + 1
	main.player_state.state_changed.emit()
	return true


func use_ticket(big: bool) -> bool:
	if int(ws.d["tickets"]) <= 0:
		return false
	ws.d["tickets"] = int(ws.d["tickets"]) - 1
	ticket_left = C.num("ticket/seconds", 60)
	main.player.set_body_scale(C.num("ticket/big", 1.8) if big else C.num("ticket/small", 0.55))
	AudioManager.play_sfx("level_up", 0.0)
	main.hud.show_toast("体が%sなりました" % ("大きく" if big else "小さく"), Color("#ffe7a8"), 2.4)
	return true


func _end_ticket() -> void:
	if ticket_left > 0.0 or main.player.body_scale != 1.0:
		ticket_left = 0.0
		main.player.set_body_scale(1.0)


func _tick_ticket(delta: float, _wp: Vector2) -> void:
	if ticket_left <= 0.0:
		return
	ticket_left -= delta
	if ticket_left <= 0.0:
		_end_ticket()
		main.hud.whisper("体の大きさが戻りました", Color("#ffe7a8"), 2.0)
		return
	if main.player.body_scale > 1.0:
		_stomp_t -= delta
		if _stomp_t <= 0.0:
			_stomp_t = C.num("ticket/stomp_every_sec", 0.5)
			for e in main.get_active_enemies():
				if e.global_position.distance_to(main.player.global_position) <= 40.0 * main.player.body_scale:
					e.take_damage(maxi(1, int(main.player.attack_power * C.num("ticket/stomp_mult", 1.5))), Vector2.ZERO, false, false)


# ================ 寝台
func toggle_bed() -> void:
	if mounted:
		dismount()
	elif not main.player.is_dead and not court.running:
		cancel_gesture()
		mounted = true
		main.player.speed_mults["mount"] = float(GameData.balance.get("mount", {}).get("speed_multiplier", 2.5))
		main.player.visual.mounted = true
		main.hud.show_toast("走るベッドに横たわりました。戦うと起きます", Color("#ffe7a8"), 2.6)


func dismount() -> void:
	if not mounted:
		return
	mounted = false
	main.player.speed_mults.erase("mount")
	main.player.visual.mounted = false


# ================ 身ぶりと演奏
func _on_acted(kind: String) -> void:
	if kind != "move":
		dismount()
		if kind != "attack":
			_combat_t = 5.0
		if emote.visible and not in_town:
			emote.close()
	if emote.visible and kind == "hurt":
		emote.close()
	cancel_gesture()


func do_gesture(id: String) -> void:
	dismount()
	var v: Node2D = main.player.visual
	v.gesture_id = id
	v.gesture_time = 0.0
	main.player.input_locked = true
	_gesture_left = 9999.0 if id in ["gesture_03", "gesture_04"] else 3.2
	_sit_t = 0.0
	if id == "gesture_05":
		AudioManager.play_sfx("applause", 0.0, -8.0)
	residents.react_to_gesture(id, main.get_player_world_pos())
	folk.react_to_gesture(id, main.get_player_world_pos())


func cancel_gesture() -> void:
	_gesture_left = 0.0
	_perform_left = 0.0
	main.player.input_locked = false
	main.player.visual.gesture_id = ""
	cushion = false


func is_performing() -> bool:
	return _perform_left > 0.0


func playing_record() -> bool:
	return not _playback.is_empty()


func on_note() -> void:
	_perform_left = 4.0
	if days.on() and live:
		days.rep.on_note(int(emote.instrument))
	if field_id == "sleep":
		# 丘の上下が、曲に合う
		rules.breath = 0.5
	elif field_id == "ear" and live:
		rules.attract_ears()


func play_recording(i: int) -> void:
	var rs: Array = ws.d["recordings"]
	if i < 0 or i >= rs.size():
		return
	_playback = rs[i]["notes"].duplicate(true)
	_play_t = 0.0


func _tick_playback(delta: float) -> void:
	_perform_left = maxf(0.0, _perform_left - delta)
	if _playback.is_empty():
		return
	_play_t += delta
	while _playback.size() > 0 and float(_playback[0][0]) <= _play_t:
		var n: Array = _playback.pop_front()
		emote.play_note(int(n[2]), int(n[1]), false)
		_perform_left = 4.0


func _tick_gesture(delta: float) -> void:
	var gid: String = main.player.visual.gesture_id
	if gid == "":
		return
	_gesture_left -= delta
	if _gesture_left <= 0.0:
		cancel_gesture()
		return
	_sit_t += delta
	if gid == "sit" and cushion:
		_heal_quiet(float(main.player.max_hp) / 15.0 * delta)
	elif gid == "sit":
		_heal_quiet(float(main.player.max_hp) * C.num("field_rules/desert_sit_heal_pct_per_sec", 5) / 100.0 * delta)
		if _sit_t >= C.num("field_rules/desert_shadow_after_sec", 3) and not _sit_shadow:
			_sit_shadow = true
			main.hud.whisper("影が、席を譲りに来ました", Color("#d8ccb4"), 2.6)
			main.spawner.queue_group(GameData.enemies_by_id["desert_01"], 5, Callable(), 380.0)
	elif gid in ["gesture_03", "gesture_04"] and _combat_t <= 0.0:
		_heal_quiet(float(main.player.max_hp) * C.num("rest_gesture_heal_pct_per_sec", 2) / 100.0 * delta)


# ================ 触れる物
func _refresh_action(wp: Vector2) -> void:
	action = {}
	if main.player.is_dead:
		hud_extra.set_action("")
		return
	for src in [court.nearest(wp), life.rooms.nearest(wp), residents.nearest(wp), folk.nearest(wp), town.nearest(wp), fin.nearest(wp), again.nearest(wp), days.nearest(wp), sights.nearest(wp)]:
		if not src.is_empty():
			if action.is_empty() or wp.distance_to(src["pos"]) < wp.distance_to(action["pos"]):
				action = src
	if action.is_empty() and not court.running:
		action = objects.nearest(wp)
	if String(action.get("station", "")) == "storage" and main.player.body_scale < 1.0:
		action["label"] = "引き出しの中に入る"
	hud_extra.set_action(String(action.get("label", "")))


## そばに人や物があり、敵がいない時は、大きい攻撃ボタンで話したり調べたりできる
func _refresh_context() -> void:
	var t := ""
	if not action.is_empty() and not main.player.in_fight():
		match String(action.get("kind", "")):
			"talk", "folk":
				t = "話す"
			"door", "cast_door", "court_in", "court_out":
				t = "入る"
			_:
				t = "調べる"
	main.hud.set_context(t)


## 画面の中の、そばの人や物を直接押しても、話したり調べたりできる
func _on_world_tap(pos: Vector2) -> void:
	if action.is_empty() or main.player.is_dead or main.player.in_fight():
		return
	var at: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * pos - position
	if at.distance_to(Vector2(action["pos"]) + Vector2(0, -36)) < 110.0:
		interact(action)


func _refresh_badges() -> void:
	main.hud.set_badge(main.hud._bag_btn, "↑" if BEST.has_better(main.player_state) else "")
	var pts: int = main.SKILL_TREE_SYS_SCRIPT.get_available_points(main.player_state)
	main.hud.set_badge(main.hud._pause_btn, str(pts) if pts > 0 else "")


func interact(o: Dictionary) -> void:
	if o.is_empty() or main.player.is_dead:
		return
	main.hud.reset_inputs()
	dismount()
	cancel_gesture()
	var key := String(o.get("key", ""))
	if (tales if bool(o.get("tale", false)) else story).interact(o) or life.interact(o) or deep.interact(o) or fin.interact(o) or again.interact(o) or days.interact(o) or sights.interact(o):
		return
	match String(o["kind"]):
		"town":
			_station(String(o["station"]))
		"talk", "folk":
			talk(String(o["who"]))
		"story_spot":
			look_at_spot(o)
		"court_in":
			enter_court()
		"court_out":
			court.leave()
		"door":
			AudioManager.play_sfx("door_open", 0.02)
			pages.doors(key)
		"cast_door":
			var far: Array = objects._sphere_doors().filter(func(d: Dictionary) -> bool:
				return quests.reachable_fields().has(objects.field_at(Vector2(d["pos"]) - Vector2(0, 150))) and Vector2(d["pos"]).distance_to(o["pos"]) > 9000.0)
			objects.remove_temporary(key)
			warp(Vector2(far[randi() % far.size()]["pos"]) + Vector2(0, 60) if far.size() > 0 else TOWN_SPAWN)
		"lost", "stray_window":
			var it: Dictionary = o["item"]
			if not ws.d["lost_carry"].has(it["id"]) and not ws.d["lost_done"].has(it["id"]):
				ws.d["lost_carry"].append(it["id"])
			objects.remove_temporary(key)
			objects.rebuild()
			AudioManager.play_sfx("pickup", 0.0)
			_apply_phone()
			main.hud.whisper("忘れ物「%s」を拾いました。街の窓口へ届けられます" % it["name"], Color("#e7d2a8"), 4.0)
			save("lost")
		"notice":
			read_notice(key)
		"switch":
			flip_lights(o["pos"])
		"phone":
			answer_phone(o)
		"mailbox":
			var other: Dictionary = objects.other_mailbox(o)
			if other.is_empty():
				main.hud.show_toast("今は、配達先がありません", Color("#d8ccb4"), 2.4)
			else:
				AudioManager.play_sfx("page_turn", 0.0)
				warp(Vector2(other["pos"]) + Vector2(0, 70))
				main.hud.show_toast("配達されました", Color("#e7d2a8"), 2.4)
		"seam":
			if objects.used(key):
				main.hud.show_toast("もう、ほどけています", Color("#d8ccb4"), 2.0)
				return
			objects.mark_used(key)
			life.mark("seam")
			AudioManager.play_sfx("stitch", 0.0)
			if randf() < 0.5:
				objects.add_chest(Vector2(o["pos"]) + Vector2(0, 50))
				main.hud.show_toast("縫い目から、宝箱が出てきました", Color("#ffe7a8"), 2.6)
			else:
				summon_groups(1, "sewn")
				main.hud.show_toast("縫い目から、敵の群れが出てきました", Color("#ffb3a8"), 2.6)
		"seat":
			main.player.global_position = to_global(Vector2(o["pos"]) + Vector2(0, 4))
			do_gesture("sit")
			_gesture_left = 9999.0
			_sit_shadow = false
		"chest", "stairs":
			objects.remove_temporary(key)
			open_chest(o["pos"])


func open_chest(p: Vector2) -> void:
	AudioManager.play_sfx("door_open", 0.0)
	drop_gear("普通", to_global(p + Vector2(0, 40)))
	life.maybe_head("chest")
	var e := random_main_enemy()
	var m: Dictionary = GameData.materials_by_id.get(String(e.get("material_id", "")), {})
	if not m.is_empty():
		main.player_state.add_material(String(m["id"]), 3)
		main.hud.show_toast("宝箱: 装備1個と、%s +3" % m["name"], Color("#ffe7a8"), 3.0)


## どこからでも扉を呼び、行き先を選ぶ。裁判の間と、倒れている間は呼べない。
func open_warp() -> void:
	if court.running or life.rooms.active() or main.player.is_dead:
		main.hud.show_toast("今は、扉を呼べません", Color("#d8ccb4"), 2.4)
		return
	main.hud.reset_inputs()
	cancel_gesture()
	AudioManager.play_sfx("door_open", 0.02)
	pages.doors("")


## 行き先を選んで移動する。受付の街の外から移動したときは、戻れるように場所を覚える。
func warp_from_list(p: Vector2) -> void:
	dismount()
	if town_id != TOWN.MAIN_ID:
		ws.set_vec("warp_back", main.get_player_world_pos())
	warp(p)


func warp(p: Vector2) -> void:
	AudioManager.play_sfx("door_open", 0.02)
	main.teleport_to_world_pos(p)
	save("warp")


func notice_max() -> int:
	return C.array("notices.json").size() if C.stage() >= 7 else 20


func read_notice(key: String) -> void:
	var list: Array = C.array("notices.json").slice(0, notice_max())
	var id := String(ws.d["notice_spots"].get(key, ""))
	if id == "":
		# まだ読んでいない物から選ぶので、20枚を必ずそろえられる
		var left := list.filter(func(n: Dictionary) -> bool: return not ws.d["notices"].has(n["id"]))
		if left.is_empty():
			left = list
		id = String(left[absi(hash(key)) % left.size()]["id"])
		ws.d["notice_spots"][key] = id
		if live:
			days.rep.act("group_05")
	var fresh: bool = not ws.d["notices"].has(id)
	ws.d["notices"][id] = true
	AudioManager.play_sfx("page_turn", 0.0)
	dialogue.open("お知らせ", "notice_paper", [deep.words.text(String(C.by_id("notices.json", id)["text"]))], func() -> void:
		if fresh:
			main.hud.show_toast("お知らせ %d/%d" % [ws.d["notices"].size(), notice_max()], Color("#e7d2a8"), 2.4))


func flip_lights(p: Vector2) -> void:
	var k: String = main.WORLD_LAYOUT_SCRIPT.flip_zone_key(p)
	if ws.d["night_flips"].has(k):
		ws.d["night_flips"].erase(k)
	else:
		ws.d["night_flips"][k] = true
	AudioManager.play_sfx("ui_tap", 0.0)
	# 地面の境目は3x3の点で決まるので、縁がかかる区画も作り直す
	main.chunk_manager.rebuild_where(func(c: Vector2i) -> bool:
		for i in 9:
			if main.WORLD_LAYOUT_SCRIPT.flip_zone_key((Vector2(c) + Vector2(i % 3, i / 3) * 0.5) * 1024.0) == k:
				return true
		return false)
	main._update_field_and_compass(true)
	main.hud.show_toast("この一帯の、昼と夜が入れ替わりました", Color("#ffe7a8"), 3.0)


func answer_phone(o: Dictionary) -> void:
	var key := String(o["key"])
	if objects.used(key):
		main.hud.show_toast("今は、鳴っていません", Color("#d8ccb4"), 2.0)
		return
	var tp := C.dict("config/town_people.json")
	var pick := {"v": -1}
	dialogue.open("鳴っている電話", "phone_tree", ["電話が鳴っている。", {"choices": ["出る", "出ない"]}], func() -> void:
		if int(pick["v"]) != 0:
			life.ignore_call(key)
			return
		objects.mark_used(key)
		life.mark("phone_cut")
		var r := randf()
		if r < 0.4:
			dialogue.open("電話の声", "", tp.get("phone_enemy", ["…"]), func() -> void: summon_groups(1, "receiver"))
		elif r < 0.75:
			dialogue.open("電話の声", "", tp.get("phone_treasure", ["…"]), func() -> void: objects.add_chest(Vector2(o["pos"]) + Vector2(0, 70)))
		else:
			dialogue.open("電話の声", "", tp.get("phone_request", ["…"]), func() -> void:
				ws.d["daily"]["cards"] = int(ws.d["daily"]["cards"]) + 1
				main.hud.show_toast("本日の依頼の札が、1枚増えました", Color("#e7d2a8"), 3.0)),
		func(i: int) -> void: pick["v"] = i)


func _station(id: String) -> void:
	if deep.station(id) or fin.station(id) or again.station(id):
		return
	match id:
		"reception":
			if town_id != TOWN.MAIN_ID:
				talk_keeper()
			elif not ws.d["story"].has("chapter1"):
				chapter1()
			elif story.talk("receptionist"):
				pass
			elif ws.d["heard"].size() >= 8 and not ws.d["story"].has("chapter2"):
				dialogue.open("受付係", "receptionist", C.dict("story.json").get("chapter2", []), func() -> void:
					ws.d["story"]["chapter2"] = true
					save("story"))
			elif life.signs_found() >= 12 and ws.d["story"].has("chapter3") and not ws.d["story"].has("chapter4"):
				dialogue.open("受付係", "receptionist", story.script(C.dict("story.json").get("chapter4", []), "receptionist"), func() -> void:
					ws.d["story"]["chapter4"] = true
					save("story"))
			elif bool(ws.d["answered"]) and not ws.d["story"].has("after"):
				dialogue.open("受付係", "receptionist", story.script(C.dict("story.json").get("after", []), "receptionist"), func() -> void:
					ws.d["story"]["after"] = true
					save("story"))
			elif not book.stamp_scene().is_empty():
				_stamp_scene()
			elif tales.talk("receptionist"):
				pass
			else:
				pages.reception()
		"storage":
			if main.player.body_scale < 1.0:
				if objects.used("drawer"):
					main.hud.show_toast("この引き出しは、さっき見ました", Color("#d8ccb4"), 2.4)
				else:
					objects.mark_used("drawer")
					main.hud.show_toast("引き出しの中に、小さな宝箱がありました", Color("#ffe7a8"), 3.0)
					open_chest(main.get_player_world_pos())
			else:
				pages.storage()
		"lost":
			var g := _claim_gift()
			pages.lost_counter()
			if g != "":
				panel.note(g)
		"weather":
			pages.weather()
		"flowers":
			alice.book()
		"mirror":
			pages.mirror()
		"daily":
			pages.daily()
		"bed":
			panel.open("休む", func(p: CanvasLayer) -> void:
				p.text("今は「%s」です。休むと、時間帯が1つ進み、体力が全部戻ります。" % part_name())
				p.buttons([["休む", func() -> void:
					advance_part()
					main.player.current_hp = main.player.max_hp
					main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
					panel.close()
					main.hud.show_banner("%sになりました" % part_name(), 3.0)
					save("rest")]]))
		"door":
			pages.doors("")


func set_look(look: Dictionary, nm: String) -> void:
	ws.d["appearance"] = look.duplicate()
	var t := nm.strip_edges().substr(0, int(C.dict("character.json").get("name", {}).get("max_chars", 8)))
	ws.d["name"] = t if t != "" else "アリス"
	main.player.visual.set_look(life.look())
	save("look")


# ================ 話
func chapter1() -> void:
	if ws.d["story"].has("chapter1") or dialogue.is_open():
		return
	dialogue.open("受付係", "receptionist", C.dict("story.json").get("chapter1", []), func() -> void:
		ws.d["story"]["chapter1"] = true
		main.hud.whisper("番号札を受け取りました", Color("#ffe7a8"), 3.0)
		save("story"))


## 街の人と話す。だれかの話の届け先 → 報告 → いつもの一言(話があれば、聞くかどうかを選ぶ)
func talk(id: String) -> void:
	# 本編 → 受けている依頼の報告 → 過去の話 → いつもの一言
	if story.talk(id) or (book.mark_for(id) != "ready" and tales.talk(id)):
		return
	var local: bool = not folk.person(id).is_empty()
	var p: Dictionary = folk.person(id) if local else residents.person(id)
	p["quiet"] = 20.0
	p["say_t"] = 0.0
	var tex := "npc_" + id
	var nm := String(p["name"])
	var target: Dictionary = book.talk_target(id)
	if not target.is_empty():
		dialogue.open(nm, tex, _script(book.episode(target)["task"]["lines"]), func() -> void:
			quests.on_event("talk", id)
			save("side"))
		return
	quests.on_event("talk", id)
	if fin.talk_first(id):
		return
	var own: Dictionary = book.story_of(id)
	var met: bool = local or ws.d["met"].has(id)
	if met and not own.is_empty() and book.ready(own):
		_finish_episode(own, nm, tex)
		return
	if not local:
		days.ties.on_talk(id)
	var had: bool = ws.d["heard"].has(id)
	var lines: Array = [folk.next_line(p)] if local else residents.talk_lines(id)
	if not had and ws.d["heard"].has(id):
		save("story")
	if met and not own.is_empty():
		if book.is_on(own):
			lines = [String(book.episode(own)["wait"])]
		elif book.finished(own) and randi() % 2 == 0:
			lines = [String(own["end"])]
	if life.title_name() != "" and randi() % 4 == 0:
		var gs: Array = life.COL.cfg("greets", [])
		lines = [String(gs[randi() % gs.size()]) % [life.title_name(), ws.d["name"]]] + lines
	var opts: Array = []
	var can_join := can_party(id)
	if can_join and not ws.d["party"].has(id):
		opts.append("誘う")
	if met and not own.is_empty() and not book.is_on(own) and not book.finished(own):
		opts.append("話を聞く")
	opts.append_array(fin.talk_options(id))
	opts.append_array(days.talk_options(id))
	if opts.is_empty():
		dialogue.open(nm, tex, lines)
		return
	opts.append("また今度")
	var pick := {"v": opts.size() - 1}
	dialogue.open(nm, tex, lines + [{"choices": opts}], func() -> void:
		var what := String(opts[int(pick["v"])])
		if what == "誘う":
			set_party(id, true)
			dialogue.open(nm, tex, [String(C.dict("config/town_people.json").get("invite", {}).get(id, DAYS.TIES.cfg()["invite"].get(id, "")))])
			save("party")
		elif what == "話を聞く":
			_start_episode(own, nm, tex)
		else:
			if not days.talk_pick(what):
				fin.talk_pick(what),
		func(i: int) -> void: pick["v"] = i)


# ================ サイドストーリー
func _script(src: Array) -> Array:
	return BOOK.script_lines(src, FOLK.display_name)


func _start_episode(s: Dictionary, nm: String, tex: String) -> void:
	var e: Dictionary = book.episode(s)
	dialogue.open(nm, tex, _script(e["intro"]), func() -> void:
		book.accept(s)
		# 今いる街や、今の時間帯で済むものは、すぐに数える
		if town_id != "":
			quests.on_event("visit", town_id)
			_story_time()
		main.hud.show_banner("「%s」第%d話 %s\n%s" % [s["title"], int(book.state(String(s["id"]))["ep"]) + 1, e["title"], e["task"]["text"]], 6.0)
		main.hud.show_toast("「依頼と物語」で「案内する」を選ぶと、右上に行き先が出ます", Color("#ffe7a8"), 5.0)
		objects.rebuild()
		save("side"))


func _finish_episode(s: Dictionary, nm: String, tex: String) -> void:
	var e: Dictionary = book.episode(s)
	dialogue.open(nm, tex, _script(e["done"]), func() -> void:
		var rw: Dictionary = book.complete(s)
		if rw.is_empty():
			return
		var got := "銀貨+%d" % int(rw.get("dust", 0))
		if rw.has("gear"):
			drop_gear(String(rw["gear"]))
			got += "、%s以上の装備1個" % rw["gear"]
		if rw.has("ticket"):
			got += "、縮尺の切符1枚"
		if not FOLK.display_name(String(s["giver"])).is_empty() and residents.person(String(s["giver"])).size() > 0:
			days.on_story_done(String(s["giver"]))
		AudioManager.play_sfx("quest_done", 0.0)
		var head := "「%s」が終わりました" % s["title"] if book.finished(s) else "「%s」第%d話が終わりました" % [s["title"], int(book.state(String(s["id"]))["ep"])]
		main.hud.show_banner("%s\n%s" % [head, got], 5.0)
		save("side"))


## 倒した、着いた、話した、などを物語の本へ伝える
## 方角と、歩いてかかる時間
func way_to(p: Vector2) -> String:
	var d: Vector2 = p - main.get_player_world_pos()
	var sec := d.length() / 180.0
	return "%d時のほう、歩いて%s" % [main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(d), "%d秒" % maxi(1, int(sec)) if sec < 60.0 else "%d分" % int(round(sec / 60.0))]


func nearest_town(wp: Vector2) -> String:
	var best := TOWN.MAIN_ID
	var bd := wp.length()
	for tw in TOWN.list():
		var dd := wp.distance_to(TOWN.center(tw))
		if dd < bd:
			bd = dd
			best = String(tw["id"])
	return best


func _on_story_event(kind: String, key: String, n: int) -> void:
	if book == null:
		return
	for s in book.on_event(kind, key, n):
		if book.ready(s):
			AudioManager.play_sfx("quest_done", 0.0, -6.0)
			main.hud.show_toast("「%s」 %sに知らせましょう" % [s["title"], FOLK.display_name(String(s["giver"]))], Color("#ffe7a8"), 3.6)


## 「夜に、その街にいる」の話
func _story_time() -> void:
	for s in book.active():
		var home := String(s["town"]) if String(s["town"]) != "" else TOWN.MAIN_ID
		if String(book.episode(s)["task"]["type"]) == "part" and home == town_id and not book.ready(s):
			quests.on_event("part", part_name())


func look_at_spot(o: Dictionary) -> void:
	var s: Dictionary = o["story"]
	dialogue.open("", "", _script(book.episode(s)["task"]["lines"]), func() -> void:
		quests.on_event("spot", String(s["id"]))
		objects.rebuild()
		save("side"))


# ================ 遠くの街の窓口と、番号札の判
func talk_keeper() -> void:
	var tw: Dictionary = TOWN.by_id(town_id)
	var tex := "npc_" + String(tw["keeper"]["id"])
	var ls: Array = [] if not ws.d["story"].has("chapter1") else book.take_stamp(tw)
	if ls.is_empty():
		pages.reception()
		return
	dialogue.open(String(tw["keeper"]["name"]), tex, ls, func() -> void:
		AudioManager.play_sfx("stitch", 0.0)
		main.hud.show_banner("番号札に、%sの判をもらいました(%d/%d)" % [tw["name"], book.stamp_count(), TOWN.list().size()], 4.5)
		save("stamp"))


func _stamp_scene() -> void:
	var x: Dictionary = book.stamp_scene()
	dialogue.open("受付係", "receptionist", _script(x["lines"]), func() -> void:
		ws.d["scenes"][String(x["id"])] = true
		save("story"))


func enter_court() -> void:
	var ls: Array = C.dict("story.json").get("court", [])
	dialogue.open("裁判長", "judge_wig", [ls[0]] if ls.size() > 0 else ["…"], func() -> void:
		events.clear()
		court.start()
		if not court.finished.is_connected(_on_court_finished):
			court.finished.connect(_on_court_finished))


func _on_court_finished(won: bool) -> void:
	if not won:
		return
	var ps: RefCounted = main.player_state
	var sec: float = court.elapsed
	var pct: Dictionary = GameData.get_loot_setting("boss_rarity_pct", {"希少": 90, "伝説": 10})
	var rar := "伝説" if randf() * 100.0 < float(pct.get("伝説", 10)) else "希少"
	var lv := maxi(int(ps.level), int(GameData.balance.get("boss_judge", {}).get("level", 20)))
	var item := QUESTS.LOOT.create_gear_item(lv, "sewn", ps, GameData, null, rar)
	ws.d["judge_wins"] = int(ws.d["judge_wins"]) + 1
	fin.on_court_won()
	if float(ws.d["judge_best"]) <= 0.0 or sec < float(ws.d["judge_best"]):
		ws.d["judge_best"] = sec
	ws.bump("kills", "special_02")
	ps.add_material("mat_special_02", 1)
	ps.add_exp(ps.calc_kill_exp(lv) * 20)
	ws.d["tickets"] = int(ws.d["tickets"]) + 1
	var ls: Array = C.dict("story.json").get("court", [])
	var end: Array = ls.slice(4) if ls.size() > 5 else ls
	dialogue.open("小さな裁判長", "judge_egg", end, func() -> void:
		ws.d["story"]["court"] = true
		ws.d["story"]["chapter3"] = true
		AudioManager.play_sfx("applause", 0.0)
		main.spawn_gear_drop_at(item, main.player.global_position + Vector2(0, 80))
		life.maybe_head("boss")
		main.hud.show_banner("閉廷(%d分%02d秒)。割れなかった殻1個と、縮尺の切符1枚" % [int(sec) / 60, int(sec) % 60], 6.0)
		main.set_respawn_world(COURT.gate_pos() + Vector2(0, 80))
		save("court"))


## 前回5分以上遊んでいれば、覚えのないお忘れ物が1つ届く
func _quit_gift() -> void:
	if float(ws.d["session_seconds"]) >= C.num("quit_gift/min_minutes", 5) * 60.0:
		ws.d["gift"] = "1"
	ws.d["session_seconds"] = 0.0


func _claim_gift() -> String:
	if String(ws.d["gift"]) == "":
		return ""
	ws.d["gift"] = ""
	var n := int(C.num("quit_gift/dust", 5))
	main.player_state.dust += n
	main.player_state.state_changed.emit()
	save("gift")
	return String(C.dict("config/town_people.json").get("gift_note", "")).replace("{n}", str(n))


# ================ 案内
const TUTORIAL := [
	"画面の左下に指を置いて、動かすと歩けます",
	"受付の前に立つと、右下のボタンが「調べる」になります",
	"受付で、依頼を1件受けてみましょう",
	"街を出て「攻撃」しましょう。続けて斬ると、3回目が重い一撃です",
	"赤い印の敵は、普通の攻撃を受け止めます。「回避」してすぐ「攻撃」か、技を使いましょう",
	"右上の「持ち物」の「おすすめを着ける」で、強い装備に着替えられます",
	"遠くへ行く時は「ベッド」が便利です。困ったら、右上の「メニュー」へ",
]


func _tutorial_tick(wp: Vector2) -> void:
	var i := int(ws.d["tutorial"])
	if i >= TUTORIAL.size():
		return
	if i == 0 and int(main.player_state.level) >= 3:
		ws.d["tutorial"] = TUTORIAL.size()   # 前の版から続けている人には出さない
		return
	var eq := false
	for s in main.player_state.equipment.values():
		eq = eq or (s is Dictionary and not s.is_empty())
	var done := false
	match i:
		0:
			done = wp.distance_to(_start_pos) > 120.0
		1:
			done = ws.d["story"].has("chapter1") and (panel.visible or quests.active_count() > 0 or not in_town)
		2:
			done = quests.active_count() > 0 or main.kill_count >= 6
		3:
			done = main.kill_count >= 3
		4:
			done = _used_skill
		5:
			done = eq or main.kill_count >= 60
		6:
			_tut_end -= 1.0
			done = mounted or _tut_end <= 0.0
	if done:
		ws.d["tutorial"] = i + 1


func tracker_lines() -> Array:
	var out: Array = []
	if int(ws.d["tutorial"]) < TUTORIAL.size() and live:
		out.append("ご案内: " + TUTORIAL[int(ws.d["tutorial"])])
	var ev: String = events.tracker()
	if ev != "":
		out.append(ev)
	if rules.tide_left > 0.0:
		out.append("満潮 のこり%d秒" % int(ceil(rules.tide_left)))
	if ticket_left > 0.0:
		out.append("縮尺の切符 のこり%d秒" % int(ceil(ticket_left)))
	for s in book.active():
		var t: Dictionary = book.episode(s)["task"]
		if book.ready(s):
			out.append("「%s」 %sに話す" % [s["title"], FOLK.display_name(String(s["giver"]))])
		elif String(t["type"]) == "spot":
			out.append("「%s」 %s" % [s["title"], way_to(BOOK.spot_pos(t))])
		else:
			out.append("「%s」 %d/%d" % [s["title"], book.progress(s), book.need(s)])
	out.append_array(quests.tracker_lines())
	out.append_array(life.tracker_lines())
	out.append_array(deep.tracker_lines())
	out.append_array(fin.tracker_lines())
	out.append_array(again.tracker_lines())
	out.append_array(days.tracker_lines())
	var b := String(ws.d["drink"])
	if b != "":
		out.append("%s のこり%d分" % [C.by_id("weathers.json", b).get("buff", ""), int(ceil(float(ws.d["drink_left"]) / 60.0))])
	return out


# ================ 遠くの電話
func phone_level() -> float:
	var lv := float(main.player_state.level)
	var v := lerpf(C.num("phone/volume_at_lv1", 1.0), C.num("phone/volume_at_max", 0.12), clampf((lv - 1.0) / 19.0, 0.0, 1.0))
	v = minf(1.0, v + life.COL.num("back/phone_step", 0.03) * float(life.signs_found()))
	if fin != null:
		v = 1.7 if fin.kitchen.active() else maxf(v, fin.phone_near())   # 台所の中では、目の前で鳴っている
	return v


func _apply_phone() -> void:
	AudioManager._apply_volumes()
	if deep != null:
		deep.hush_music()
	var v := float(AudioManager.phone_volume)
	if AudioManager._phone_player != null and v > 0.001:
		AudioManager._phone_player.volume_db = linear_to_db(v * phone_level()) - 16.0


# ================ 身ぶりの絵、輪
func _draw_fx() -> void:
	for r in _rings:
		var k := float(r["t"])
		fx.draw_arc(r["p"], float(r["r"]) * (0.3 + 0.7 * k), 0.0, TAU, 48, Color(Color(r["c"]), 1.0 - k), 7.0)
	var v: Node2D = main.player.visual
	var g: String = v.gesture_id
	if g == "":
		return
	var p: Vector2 = main.get_player_world_pos()
	var t: float = v.gesture_time
	var ink := Color("#1d1a26")
	var cream := Color("#fbf7ea")
	match g:
		"gesture_01":
			var h := p + Vector2(34 + sin((t - 0.35) * 9.0) * 12.0, -66)
			fx.draw_circle(h, 11.0, cream)
			fx.draw_arc(h, 11.0, 0.0, TAU, 16, ink, 3.0)
		"gesture_02":
			fx.draw_colored_polygon(PackedVector2Array([p + Vector2(20, -50), p + Vector2(40, -40), p + Vector2(110, 26), p + Vector2(10, 26)]), Color(1.0, 0.92, 0.66, 0.4))
		"gesture_03":
			fx.draw_set_transform(p + Vector2(0, 12), 0.0, Vector2(1, 0.5))
			fx.draw_rect(Rect2(-26, -8, 52, 30), Color(0.1, 0.09, 0.14, 0.45))
			fx.draw_rect(Rect2(14, -60, 12, 56), Color(0.1, 0.09, 0.14, 0.45))
			fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"gesture_05":
			var w := absf(sin(t * 9.0)) * 10.0
			for s in [-1.0, 1.0]:
				fx.draw_circle(p + Vector2(s * (6.0 + w), -40), 8.0, cream)
				fx.draw_arc(p + Vector2(s * (6.0 + w), -40), 8.0, 0.0, TAU, 14, ink, 2.5)
				fx.draw_circle(p + Vector2(190 + s * (6.0 + w), -90), 5.0, Color(cream, 0.6))
		"gesture_07":
			var a := 0.0 if t > 1.2 else PI * 0.8
			fx.draw_line(p + Vector2(16, -44), p + Vector2(74, -52), ink, 9.0)
			fx.draw_line(p + Vector2(0, 8), p + Vector2(0, 8) + Vector2.from_angle(a) * 74.0 * Vector2(1, 0.5), Color(0.1, 0.09, 0.14, 0.5), 9.0)
		"gesture_09":
			var u := p + Vector2(0, -128)
			fx.draw_arc(u + Vector2(0, 26), 48.0, PI, TAU, 20, Color("#a8434b"), 12.0)
			fx.draw_line(u + Vector2(0, -20), u + Vector2(0, 80), ink, 3.0)
			for i in range(8):
				var y := fposmod(t * 90.0 + float(i) * 17.0, 90.0)
				fx.draw_line(u + Vector2(-36 + i * 10, 30 + y), u + Vector2(-36 + i * 10, 40 + y), Color("#8fc4e8"), 2.5)
		"gesture_10":
			fx.draw_rect(Rect2(p + Vector2(26, -56), Vector2(40, 25)), cream)
			fx.draw_rect(Rect2(p + Vector2(26, -56), Vector2(40, 25)), ink, false, 2.5)
		"gesture_11":
			var k2 := sin(clampf(t / 2.4, 0.0, 1.0) * PI)
			for i in range(14):
				var d := Vector2.from_angle(TAU * float(i) / 14.0)
				var q := p + d * Vector2(130.0 - 62.0 * k2, 70.0 - 30.0 * k2)
				fx.draw_line(q, q + Vector2(-d.x * 12.0 * k2, -20), Color("#6f9b55"), 4.0)
