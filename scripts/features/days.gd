extends Node2D
## 段階11をまとめる所。評判、花壇、宝の地図、続柄の届け出、寝台の留守番。
## 時間は端末の時計で計る。時計が戻っていたら、進みを0として扱い、何も減らさない。

const C := preload("res://scripts/systems/content.gd")
const REP := preload("res://scripts/features/reputation.gd")
const GARDEN := preload("res://scripts/features/garden.gd")
const MAPS := preload("res://scripts/features/treasure.gd")
const TIES := preload("res://scripts/features/ties.gd")
const PAGES := preload("res://scripts/features/days_pages.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")

static var clock_shift: float = 0.0        # 確認用。時計を進めた、戻したことにする

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var rep: RefCounted
var garden: RefCounted
var maps: RefCounted
var ties: RefCounted
var pages: RefCounted
var t: float = 0.0
var btn: Button = null
var _sec: float = 0.0
var last_report: Dictionary = {}
var _news: Array[String] = []
var _news_t: float = 2.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	z_index = 5
	rep = REP.new(self)
	garden = GARDEN.new(self)
	maps = MAPS.new(self)
	ties = TIES.new(self)
	pages = PAGES.new(self)


func on() -> bool:
	return C.stage() >= 11


static func now() -> float:
	return Time.get_unix_time_from_system() + clock_shift


## 行ったことのあるフィールド
func fields() -> Array:
	var l: Array = hub.again.council.fields()
	return l if l.size() > 0 else ["parlor"]


## 画面ができた後に呼ぶ
func after_start(fresh: bool) -> void:
	btn = hub.PANEL.make_button("", func() -> void: ties.use(), 168, 52, true, Color("#e4a0b8"))
	hub.hud_extra.add_child(btn)
	btn.visible = false
	main.hud.blocking_controls.append(btn)
	if not on() or not hub.live:
		return
	garden.update()
	if fresh:
		ws.d["told"]["stage11"] = true
	settle()


func layout() -> void:
	if btn == null:
		return
	var a: Button = hub.hud_extra.action_btn
	btn.position = a.position + Vector2(0.0 if not hub.hud_extra.left_handed else 0.0, 66.0)


## 大事なお知らせを、1つずつ順番に出す
func tell(s: String) -> void:
	if not _news.has(s):
		_news.append(s)


func tick(delta: float, blocked: bool) -> void:
	t += delta
	_news_t -= delta
	if _news_t <= 0.0:
		_news_t = 0.5
		if not hub.dialogue.is_open() and not hub.panel.visible and not main.player.is_dead:
			if hub.live and not main.player.in_fight() and pages.greet():
				_news_t = 1.0
			elif _news.size() > 0:
				main.hud.show_banner(_news.pop_front(), 4.2)
				_news_t = 4.6
	if not on():
		return
	ties.tick(delta)
	maps.tick(delta, blocked)
	_sec -= delta
	if _sec <= 0.0:
		_sec = 0.5
		_half_second()
	queue_redraw()


func _half_second() -> void:
	garden.update()
	if hub.live:
		# 端末を閉じた、眠らせた時は、次に動いた時にまとめて数える
		if now() - float(ws.d["idle"]["at"]) > 120.0:
			settle()
		else:
			ws.d["idle"]["at"] = now()
	if btn != null:
		var show: bool = ties.who() != "" and not hub.in_town and not hub.life.rooms.active() and not main.player.is_dead and not hub.again.arena.running
		btn.visible = show
		if show:
			btn.disabled = ties.cool > 0.0
			btn.text = "%s %d" % [ties.skill_name(), int(ceil(ties.cool))] if ties.cool > 0.0 else ties.skill_name()
	if hub.deep.home.active():
		for it in hub.life.rooms.spec["items"]:
			if String(it.get("kind", "")) == "home_bed":
				it["caption"] = bed_text(int(String(it["key"]).trim_prefix("h_bed_"))).trim_prefix("あと")


func bed_text(i: int) -> String:
	var b: Dictionary = garden.bed(i)
	return "" if not b.has("id") else ("実りました" if garden.ripe(i) else GARDEN.time_text(float(b["left"])))


# ================ 寝台の留守番
static func idle_kills(sec: float) -> int:
	var d := C.dict("idle.json")
	var s := clampf(sec, 0.0, float(d["max_hours"]) * 3600.0)
	return int(floorf(s / 60.0 * float(d["kills_per_minute"]) * float(d["efficiency_pct"]) / 100.0 + 0.0001))


## 閉じていた時間の分を渡す。短い時は、次に足す
func settle() -> void:
	var st: Dictionary = ws.d["idle"]
	var gone := maxf(0.0, now() - float(st["at"])) if float(st["at"]) > 0.0 else 0.0
	st["at"] = now()
	if not bool(hub.SETTINGS.fetch("idle")) or not ws.d["story"].has("chapter1"):
		st["carry"] = 0.0
		return
	var sec := minf(gone + float(st["carry"]), float(C.dict("idle.json")["max_hours"]) * 3600.0)
	var n := idle_kills(sec)
	if n < int(C.dict("config/stage11.json")["idle"]["min_kills"]):
		st["carry"] = sec
		return
	st["carry"] = 0.0
	var dust := int(floorf(n * 0.33 + 0.0001))
	var xp := 0
	if int(ps.level) < int(ps.max_level):
		xp = int(ps.calc_kill_exp(int(ps.level))) * n
		ps.add_exp(xp)
	ps.dust += dust
	ps.state_changed.emit()
	st["got"] = int(st["got"]) + 1
	var ls: Array = C.dict("idle.json")["lines"]
	last_report = {"n": n, "dust": dust, "exp": xp, "line": String(ls[int(st["got"]) % ls.size()]).replace("{数}", str(n))}
	hub.save("idle")


# ================ hub からの知らせ
func on_enemy_defeated(e: Node2D) -> void:
	if not on() or (e != null and bool(e.called_back)):
		return
	maps.on_kill()
	ties.on_kill()


func guarding() -> bool:
	return ties.box_t > 0.0


func hurt_mult() -> float:
	return 1.0 - float(TIES.cfg()["meet_pct"]) / 100.0 if ties.meet_t > 0.0 else 1.0


func material_mult() -> int:
	return 2 if ties.rain_t > 0.0 else 1


func on_gather(field: String) -> void:
	if on():
		garden.on_gather(field)


func on_fish(fresh: bool) -> void:
	if on():
		rep.act("group_04", 2 if fresh else 1)
		maps.on_fish()


func on_story_done(giver: String) -> void:
	if on():
		rep.act("group_02")
		ties.add_bond(giver, int(TIES.cfg()["story_points"]))


# ================ 触れる物
func nearest(wp: Vector2) -> Dictionary:
	if not on() or maps.near.is_empty():
		return {}
	return {"key": "dig", "kind": "dig", "pos": MAPS.pos_of(maps.near) if wp.distance_to(MAPS.pos_of(maps.near)) > 1.0 else wp, "label": "ここを掘る"}


func interact(o: Dictionary) -> bool:
	match String(o.get("kind", "")):
		"dig":
			pages.dug(maps.dig(maps.near))
		"home_bed":
			pages.bed(int(String(o["key"]).trim_prefix("h_bed_")))
		"tie_who":
			hub.dialogue.open(TIES.name_of(ties.who()), "npc_" + ties.who(), [ties.say_now()])
		"tie_out":
			hub.deep.home.back_in()
		"tie_door":
			ties.enter_room()
		"tie_mail":
			pages.mail()
		"rep_host":
			var id := String(o["id"])
			var ls: Array = REP.data(id)["lines"]
			hub.dialogue.open(String(REP.data(id)["name"]), String(REP.info(id)["tex"]), [String(ls[4 if randi() % 2 == 0 else randi() % 5])])
		"rep_rest":
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			main.hud.show_toast("座りました。体力が全部戻りました", Color("#c7f5d9"), 2.2)
		_:
			return false
	return true


func talk_options(id: String) -> Array:
	return ["最近のことを聞く"] if on() and id == ties.who() else []


func talk_pick(what: String) -> bool:
	if what != "最近のことを聞く":
		return false
	hub.dialogue.open(TIES.name_of(ties.who()), "npc_" + ties.who(), [ties.say_now()])
	return true


func tracker_lines() -> Array:
	var out := []
	if on():
		for x in [[ties.box_t, "同じ箱"], [ties.rain_t, "牛の雨宿り 素材2倍"], [ties.meet_t, "臨時会議 敵の攻撃−30%"]]:
			if float(x[0]) > 0.0:
				out.append("%s のこり%d秒" % [x[1], int(ceil(float(x[0])))])
	return out


func _draw() -> void:
	if not on() or ws == null:
		return
	var p: Vector2 = main.get_player_world_pos()
	var ink := Color("#1d1a26")
	if not maps.near.is_empty() and not main.player.is_dead:
		# 掘れる所。色のある輪と、下向きの印
		var a := 0.5 + 0.25 * cos(t * TAU / 2.6)
		draw_set_transform(p + Vector2(0, 6), 0.0, Vector2(1, 0.45))
		draw_arc(Vector2.ZERO, 62.0, 0.0, TAU, 40, Color(1.0, 0.8, 0.3, a), 6.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var q := p + Vector2(0, -128 + sin(t * 2.4) * 3.0)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-17, -16), q + Vector2(17, -16), q + Vector2(0, 12)]), ink)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-11, -13), q + Vector2(11, -13), q + Vector2(0, 6)]), Color("#ffcf5a"))
	if ties.box_t > 0.0:
		var r := Rect2(p + Vector2(-62, -112), Vector2(124, 128))
		draw_rect(r, Color(0.61, 0.76, 0.85, 0.28))
		draw_rect(r, ink, false, 6.0)
		draw_rect(r, Color("#9cc3d8"), false, 3.0)
	if ties.show_t > 0.0 and ties.who() != "" and not ws.d["party"].has(ties.who()):
		PEOPLE.draw_person(self, ties.who(), p + Vector2(66, 6), -1.0, t, 5, 0.40, Color(1, 1, 1, clampf(ties.show_t, 0.0, 1.0)))
