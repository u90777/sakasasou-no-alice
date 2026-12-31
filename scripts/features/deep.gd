extends Node2D
## 段階8「終わりのない深さ」をまとめる所。深さ、22本の道、主と珍しい敵、迷宮、市場、家、札遊び、売った言葉、鍵、寝言、職業。
## 数値と文は data/config/stage8.json。

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const WORDS := preload("res://scripts/systems/words.gd")
const JOB := preload("res://scripts/systems/job.gd")
const KIT := preload("res://scripts/systems/kit.gd")
const PATHS := preload("res://scripts/features/paths.gd")
const BIGS := preload("res://scripts/features/big_ones.gd")
const MAZE := preload("res://scripts/features/maze.gd")
const HOME := preload("res://scripts/features/home.gd")
const PAGES := preload("res://scripts/features/deep_pages.gd")
const CARDS := preload("res://scripts/features/cards.gd")
const CHUNK := preload("res://scripts/world/world_chunk.gd")

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var words: RefCounted
var paths: Node2D
var bigs: RefCounted
var maze: RefCounted
var home: RefCounted
var pages: RefCounted
var cards: RefCounted
var last_skill: String = ""
var _slow: float = 0.0
var _music_k: float = 1.0
var _keyspots: Dictionary = {}


static func cfg(k: String) -> Dictionary:
	return C.dict("config/stage8.json").get(k, {})


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	words = WORDS.new(ws)
	paths = PATHS.new()
	hub.add_child(paths)
	hub.move_child(paths, 0)
	paths.setup(hub)
	bigs = BIGS.new(self)
	maze = MAZE.new(self)
	home = HOME.new(self)
	pages = PAGES.new(self)
	cards = CARDS.new()
	ps.depth = DEPTH.current(ws, ps)
	main.player.skill_used.connect(func(id: String) -> void: last_skill = id)
	apply_job()
	apply_words()


func tick(delta: float, blocked: bool) -> void:
	if ps.kit_news > 0 and not blocked:
		main.hud.show_toast("新しい技を%d種類覚えています。「型」のボタンで切り替えます。選び直しは「メニュー」の「技の入れ替え」" % ps.kit_news, Color("#ffe9b0"), 6.0)
		ps.kit_news = 0
	paths.tick(delta, blocked)
	bigs.tick(delta, blocked or hub.life.rooms.active())
	maze.tick(delta)
	home.tick(delta)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		apply_music()
		var d: int = DEPTH.current(ws, ps)
		if d != int(ps.depth):
			ps.depth = d
		if not maze.active() and ws.d["maze_bag"].size() > 0:
			maze.deliver()


# ---------------- 職業
func change_job(id: String) -> bool:
	if not JOB.change(ps, id):
		return false
	apply_job()
	hub.save("job")
	return true


func apply_job() -> void:
	main.player.visual.job = String(ps.job)
	main.player._dash_chain_remaining = 0
	main.player.reload_stats()
	KIT.data(ps)
	main.hud.set_job(ps)


## レベルが上がって覚えた技を知らせる
func learn_kit() -> void:
	var got: Array = KIT.learn(ps)
	if got.is_empty():
		return
	main.hud.set_job(ps)
	var names := PackedStringArray()
	for x in got:
		names.append("「%s」" % x["name"])
	main.hud.show_toast("新しい技%sを覚えました。「型」のボタンで切り替えて使えます" % "".join(names), Color("#ffe9b0"), 5.0)


## 技の枠を選び直す
func put_kit(set_no: int, slot: int, id: String) -> bool:
	main.player.stow_kit()
	var ok: bool = KIT.put(ps, set_no, slot, id)
	main.player.draw_kit()
	main.hud.set_job(ps)
	hub.save("kit")
	return ok


# ---------------- 深さ
func set_depth(d: int) -> void:
	ws.d["depth"] = clampi(d, 0, DEPTH.deepest(ws))
	ps.depth = DEPTH.current(ws, ps)
	if not hub.is_busy():
		main.spawner.clear_all()
	hub.save("depth")


func enemy_level_floor() -> int:
	return maxi(int(ps.GROWN), int(ps.level)) if int(ps.depth) > 0 else 0


func on_enemy_defeated(e: Node2D, id: String, local_pos: Vector2) -> void:
	bigs.on_defeated(e, id, local_pos)
	if DEPTH.on_kill(ws, ps):
		AudioManager.play_sfx("level_up", 0.0)
		main.hud.show_banner("難易度%dへ、進めるようになりました\n「メニュー」の「難易度」で選べます" % DEPTH.deepest(ws), 5.0)
	home.on_kill()


func add_coins(n: int) -> void:
	ws.d["coins"] = int(ws.d["coins"]) + n


# ---------------- そろい、かたより
func dress(it: Dictionary, src: String) -> Dictionary:
	if C.stage() < 8 or String(it.get("rarity", "")) in ["伝説", "普通", "上質"]:
		return it
	var c := cfg("loot")
	if randf() * 100.0 < float(c.get("odd_from_%s_pct" % src, 0)):
		return make_odd(it)
	if randf() * 100.0 < float(c.get("set_from_%s_pct" % src, 0)):
		return make_set(it)
	return it


const ODD_SLOT := {"odd_01": "武器", "odd_02": "防具", "odd_03": "飾り", "odd_04": "武器", "odd_05": "飾り", "odd_06": "防具"}


static func make_odd(it: Dictionary, id: String = "") -> Dictionary:
	var may := C.array("odd_gear.json").filter(func(x: Dictionary) -> bool: return String(ODD_SLOT[x["id"]]) == String(it["slot"]) and (id == "" or id == String(x["id"])))
	if may.size() > 0:
		var x: Dictionary = may[randi() % may.size()]
		it["odd_id"] = String(x["id"])
		it["name"] = String(x["name"])
	return it


## 名前は「来客用の剣」のようになる
static func make_set(it: Dictionary, id: String = "") -> Dictionary:
	var l := C.array("sets.json")
	var x: Dictionary = l[randi() % l.size()] if id == "" else C.by_id("sets.json", id)
	it["set_id"] = String(x["id"])
	it["name"] = "%sの%s" % [x["name"], {"武器": "剣", "防具": "上着", "飾り": "留め具"}[String(it["slot"])]]
	return it


# ---------------- 場所
## フィールドの真ん中からのずれを、世界の座標に直す。街や別のフィールドに重なる時は、近くへずらす
func place(field: String, off: Vector2) -> Vector2:
	var c := Vector2.ZERO
	if field == "inside_out":
		c = main.layout.hidden_center
	elif field != "town":
		var a: Array = C.field_of(field).get("center_px", [0, 0])
		c = Vector2(float(a[0]), float(a[1]))
	var p := c + off
	if field == "town":
		return p
	for i in range(80):
		var ok: bool = field == "inside_out" or hub.objects.field_at(p) == field
		if ok and not hub.is_reserved_world(p, 260.0):
			return p
		p = c + off.rotated(float(i) * 0.7) * (1.0 + 0.02 * float(i))
	return c + off


# ---------------- 合わない鍵
static func key_cfg(id: String) -> Dictionary:
	return cfg("keys").get("holes", {}).get(id, {})


func keyhole(id: String) -> Vector2:
	if not _keyspots.has(id):
		var h := key_cfg(id)
		_keyspots[id] = place(String(h["where"]), Vector2(float(h["off"][0]), float(h["off"][1])))
	return _keyspots[id]


func maybe_key(src: String) -> void:
	if C.stage() >= 8 and randf() * 100.0 < float(cfg("keys").get("drop_pct", {}).get(src, 0)):
		new_key()


func new_key() -> Dictionary:
	var left := C.array("keys.json").filter(func(k: Dictionary) -> bool: return not ws.d["keys"].has(k["id"]))
	if left.is_empty():
		return {}
	var k: Dictionary = left[randi() % left.size()]
	ws.d["keys"][k["id"]] = true
	hub.life.say_later("鍵「%s」を拾いました\n合う所: %s" % [k["name"], k["opens"]])
	hub.objects.rebuild()
	if String(k["id"]) == "key_20":
		ws.d["keys_opened"]["key_20"] = true   # 百貨店の昇降機で、そのまま使える
	return k


func open_key(id: String) -> void:
	if ws.d["keys_opened"].has(id) or not ws.d["keys"].has(id):
		return
	var h := key_cfg(id)
	var nm := String(C.by_id("keys.json", id)["name"])
	hub.dialogue.open("", "", h["lines"], func() -> void:
		ws.d["keys_opened"][id] = true
		AudioManager.play_sfx("door_open", 0.0)
		main.hud.show_banner("「%s」が、合いました(%d/24)\n%s" % [nm, ws.d["keys_opened"].size(), _key_reward(String(h["reward"]))], 5.0)
		hub.objects.rebuild()
		hub.save("key"))


func _key_reward(r: String) -> String:
	match r:
		"chest", "gear", "legend":
			var it: Dictionary = hub.QUESTS.make_gear("伝説" if r == "legend" else "希少", ps, hub.field_id)
			if r == "gear":
				make_set(it)
			main.spawn_gear_drop_at(it, main.player.global_position + Vector2(0, 70))
			add_coins(20)
			return "%sの装備1個、金貨+20" % it["rarity"]
		"coins":
			add_coins(120)
			return "金貨+120"
		"ticket":
			ws.d["tickets"] = int(ws.d["tickets"]) + 3
			add_coins(20)
			return "縮尺の切符3枚、金貨+20"
		"rest":
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			ps.dust += 80
			ps.state_changed.emit()
			return "体力が全部戻りました。銀貨+80"
		"title":
			var t: Dictionary = hub.life.col.new_title()
			add_coins(30)
			return "金貨+30" + ("" if t.is_empty() else "、肩書き「%s」" % t["name"])
	return ""


# ---------------- 寝言の道案内
## 伝説装備の寝言。同じ装備で3回続けて聞くと、隠し場所の扉が見えるようになる
func on_murmur(line: String) -> String:
	if line == "" or C.stage() < 8 or hub.life.rooms.active():
		return line
	var t: Dictionary = ws.d["talk_spot"]
	var who := line.get_slice("「", 0)
	if not t.is_empty() and int(t["n"]) >= int(cfg("talk").get("need", 3)):
		return line
	if t.is_empty() or String(t["who"]) != who:
		var a: Array = cfg("talk").get("dist_px", [1600, 3200])
		for i in range(20):
			var p: Vector2 = main.get_player_world_pos() + Vector2.from_angle(randf() * TAU) * randf_range(float(a[0]), float(a[1]))
			if not hub.is_reserved_world(p, 200.0) and hub.objects.field_at(p) != "hole":
				ws.d["talk_spot"] = {"who": who, "n": 1, "x": p.x, "y": p.y}
				return line
		return line
	t["n"] = int(t["n"]) + 1
	var hr: int = main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(Vector2(float(t["x"]), float(t["y"])) - main.get_player_world_pos())
	if int(t["n"]) < int(cfg("talk").get("need", 3)):
		return "%s「…%d時のほう…そこに、しまった…」" % [who, hr]
	hub.objects.rebuild()
	hub.save("talk")
	return "%s「…起きてます。%d時のほうに、扉を出しておきました」" % [who, hr]


func _open_talk(o: Dictionary) -> void:
	ws.d["talk_spot"] = {}
	ws.d["talks_done"] = int(ws.d["talks_done"]) + 1
	hub.objects.rebuild()
	var p: Vector2 = hub.LIFE.ROOMS.POS
	hub.life.rooms.enter({"title": "寝言の隠し場所", "size": Vector2(900, 560), "floor": "ground_sleep_1", "wall": "#6f6796",
		"props": [{"tex": "giant_pillow", "pos": p + Vector2(-270, -110), "size": 170.0}, {"tex": "alarm_clock", "pos": p + Vector2(270, -110), "size": 120.0}],
		"items": [{"key": "c1", "kind": "room_chest", "pos": p + Vector2(0, -20), "tex": "treasure_chest", "label": "宝箱を開ける", "size": 130.0, "rarity": "希少"}, {"key": "c2", "kind": "deep_coins", "n": 40, "pos": p + Vector2(180, 40), "tex": "coin_dish", "label": "金貨をもらう", "size": 90.0}]})


# ---------------- 野に置く物
func fixed_objects(wp: Vector2) -> Array:
	var out := []
	if C.stage() < 8:
		return out
	for id in ws.d["keys"].keys():
		if ws.d["keys_opened"].has(id) or String(key_cfg(id).get("where", "market")) == "market":
			continue
		if keyhole(id).distance_to(wp) < 5000.0:
			var h := key_cfg(id)
			out.append({"key": "hole_" + id, "kind": "keyhole", "id": id, "pos": keyhole(id), "tex": h["tex"], "label": h["label"], "size": 150.0})
	for id in BIGS.list("boss"):
		if bigs.spot(id).distance_to(wp) < 5000.0:
			out.append({"key": "lair_" + id, "kind": "lair", "id": id, "pos": bigs.spot(id) + Vector2(0, -180), "tex": BIGS.cfg()["boss"][id]["tex"], "label": "立て札を読む", "size": 200.0})
	var t: Dictionary = ws.d["talk_spot"]
	if not t.is_empty() and int(t["n"]) >= int(cfg("talk").get("need", 3)):
		out.append({"key": "talk_door", "kind": "talk_door", "pos": Vector2(float(t["x"]), float(t["y"])), "tex": "sleepy_door", "label": "寝言の扉を開ける", "size": 150.0})
	return out


func interact(o: Dictionary) -> bool:
	match String(o["kind"]):
		"path_item":
			paths.interact(o)
		"keyhole":
			open_key(String(o["id"]))
		"talk_door":
			_open_talk(o)
		"lair":
			var id := String(o["id"])
			hub.dialogue.open("立て札", "notice_paper", ["この場所の主「%s」" % GameData.enemies_by_id[id]["name"], bigs.hint_line(id, "boss")])
		"deep_coins":
			o["gone"] = true
			add_coins(int(o["n"]))
			AudioManager.play_sfx("pickup", 0.0)
			main.hud.whisper("金貨+%d(今 %d)" % [int(o["n"]), int(ws.d["coins"])], Color("#ffe7a8"), 2.4)
		"market":
			pages.floor_page(int(o["floor"]))
		_:
			return maze.interact(o) or home.interact(o)
	return true


## 街の設備
func station(id: String) -> bool:
	match id:
		"market":
			pages.enter_market()
		"home":
			home.enter()
		"maze":
			maze.ask_enter()
		"job":
			pages.jobs()
		_:
			return false
	return true


# ---------------- 売った言葉
func apply_words() -> void:
	CHUNK.no_red = words.sold("word_01")
	CHUNK.no_furniture = words.sold("word_02")
	CHUNK.no_shadow = words.sold("word_03")
	CHUNK.no_slope = words.sold("word_09")
	CHUNK.no_slant = words.sold("word_06")
	hub.PEOPLE.nameless = words.sold("word_05")
	main.chunk_manager.redraw_all()
	hub.weather_layer.set_weather(hub.life.weather())
	apply_music()


## 音楽の言葉、道の静けさ、家の「静けさの棚」。設定の音量は変えない
func apply_music() -> void:
	var k := 1.0
	if words.sold("word_04"):
		k = 0.0
	elif paths.hush:
		k = 0.25
	k *= home.music_k()
	if hub.fin != null:
		k *= hub.fin.music_k()
	if is_equal_approx(k, 1.0) and is_equal_approx(_music_k, 1.0):
		return
	_music_k = k
	hub._apply_phone()


## 音量を付け直した後に、今の静けさを掛ける
func hush_music() -> void:
	if is_equal_approx(_music_k, 1.0):
		return
	for b in AudioManager._bgm_players:
		b.volume_db = maxf(-80.0, b.volume_db + linear_to_db(maxf(_music_k, 0.0001)))


func tracker_lines() -> Array:
	var out: Array = bigs.tracker()
	if int(ps.depth) > 0:
		out.append("難易度%d%s" % [int(ps.depth), "" if int(ps.depth) < DEPTH.deepest(ws) else "  次まで あと%d体" % (DEPTH.need() - int(ws.d["depth_kills"]))])
	var t: Dictionary = ws.d["talk_spot"]
	if not t.is_empty() and int(t["n"]) >= int(cfg("talk").get("need", 3)):
		out.append("寝言の扉 %s" % hub.way_to(Vector2(float(t["x"]), float(t["y"]))))
	out.append_array(maze.tracker())
	return out
