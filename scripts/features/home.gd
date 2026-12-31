extends RefCounted
## 自分の家(段階8)。玄関を入ると、外に出る。倉庫、魚の本棚、作った家具、植木鉢の場所8つ(段階11で使う)。
## 記録は ws.d["home"]。家具の置き場所は、部屋の真ん中からのずれで残す。

const C := preload("res://scripts/systems/content.gd")
const BENCH := preload("res://scripts/systems/workbench.gd")
const SIZE := Vector2(1240, 760)

var deep: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var h: Dictionary
var _shake: float = 0.0
var _fish_t: float = 0.0


func _init(p_deep: Node2D) -> void:
	deep = p_deep
	hub = deep.hub
	main = hub.main
	ws = hub.ws
	h = ws.d["home"]


func active() -> bool:
	return hub.life.rooms.active() and bool(hub.life.rooms.spec.get("home", false))


static func cfg() -> Dictionary:
	return C.dict("config/stage8.json").get("furniture", {})


func placed(id: String) -> bool:
	return h["items"].has(id)


func limit() -> int:
	return int(cfg().get("base", 20)) + (int(cfg().get("more", 10)) if placed("recipe_64") else 0)


## 作った家具のほかに飾れる物: 食器(段階10)、特別な宝と、集まりの飾り(段階11)
static func extra(id: String) -> Dictionary:
	if id.begins_with("treasure_"):
		for x in C.dict("treasure_maps.json")["treasures"]:
			if String(x["id"]) == id:
				return {"name": x["name"], "effect": x["description"], "say": x["description"]}
	return C.dict("config/stage11.json").get("extras", {}).get(id, {})


static func known(id: String) -> bool:
	return not BENCH.by_id(id).is_empty() or not extra(id).is_empty()


static func effect_of(id: String) -> String:
	return String(BENCH.by_id(id).get("effect", extra(id).get("effect", "")))


static func tex_of(id: String) -> String:
	if not id.begins_with("recipe_"):
		return id
	return String(cfg().get("tex", {}).get(id, "furn_" + id.trim_prefix("recipe_")))


func owned() -> Array:
	var out: Array = ws.d["furniture"].keys().filter(func(id: String) -> bool: return not BENCH.by_id(id).is_empty())
	if C.stage() >= 10:
		for k in ws.d["council"]["wares"].keys():
			var w := "ware_" + str(k).trim_prefix("ware_")
			if known(w):
				out.append(w)
	if C.stage() >= 11 and hub.days != null:
		out.append_array(hub.days.rep.decor())
		out.append_array(ws.d["maps"]["got"].keys())
	return out


# ---------------- 入る
func enter() -> void:
	_build(true)


## 相手の部屋から、家へ戻る
func back_in() -> void:
	_build()
	AudioManager.play_sfx("door_open", 0.02)
	main.player.global_position = hub.to_global(hub.LIFE.ROOMS.POS + Vector2(380, -90))


func _build(first: bool = false) -> void:
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var cols: Array = C.dict("config/stage8.json").get("home", {}).get("colors", ["#ffffff"])
	var items := []
	items.append({"key": "h_box", "kind": "home_box", "pos": p + Vector2(-500, -200), "tex": "drawer_wall", "label": "倉庫を開ける", "size": 130.0, "caption": "倉庫"})
	items.append({"key": "h_fish", "kind": "home_fish", "pos": p + Vector2(-340, -210), "tex": "fish_shelf", "label": "魚の本棚を見る", "size": 130.0, "caption": "魚の本棚"})
	items.append({"key": "h_plan", "kind": "home_plan", "pos": p + Vector2(-180, -210), "tex": "notice_paper", "label": "模様替えをする", "size": 90.0, "caption": "模様替え"})
	for i in range(8):
		items.append({"key": "h_bed_%d" % i, "kind": "home_bed", "pos": p + Vector2((-540 if i < 4 else -106) + 92 * i, 300), "tex": "planter", "label": "花壇を見る", "size": 74.0, "paint": func(ci: CanvasItem, q: Vector2) -> void: hub.days.garden.paint(ci, q, i, hub.days.t)})
	var tie := String(ws.d["tie"]["who"])
	if C.stage() >= 11 and tie != "":
		items.append({"key": "tie_door", "kind": "tie_door", "pos": p + Vector2(380, -190), "tex": "front_door", "label": "%sの部屋に入る" % hub.days.TIES.name_of(tie), "size": 130.0, "caption": "%sの部屋" % hub.days.TIES.name_of(tie)})
	if C.stage() >= 11 and (tie != "" or ws.d["tie"]["mail"].size() > 0):
		items.append({"key": "tie_mail", "kind": "tie_mail", "pos": p + Vector2(220, -200), "tex": "home_letter", "label": "置き手紙を読む", "size": 84.0, "caption": "置き手紙 %d通" % ws.d["tie"]["mail"].size()})
	for id in h["items"].keys():
		var a: Array = h["items"][id]
		if not known(id):
			continue
		items.append({"key": "f_" + id, "kind": "furn", "id": id, "pos": p + Vector2(float(a[0]), float(a[1])), "tex": tex_of(id), "label": "「%s」を見る" % name_of(id), "size": 130.0, "flip": id == "recipe_47"})
	var tint := Color(String(cols[int(h["floor"]) % cols.size()]))
	if bool(h["night"]) and placed("recipe_58"):
		tint = tint * Color(0.42, 0.42, 0.62)
	tint.a = 1.0
	var s := {"title": "自分の家(玄関を入ると、外に出ます)", "size": SIZE, "floor": "ground_parlor_day", "tint": tint, "wall": "#" + (Color("#8fb4cf") * Color(String(cols[int(h["wall"]) % cols.size()]))).to_html(false), "props": [], "items": items, "home": true}
	if first:
		hub.life.rooms.enter(s)
		_letter()
	else:
		hub.life.rooms.spec = s
		hub.life.rooms.queue_redraw()


## 正誤表の掛け軸があると、家具の名前が、1日1つだけ1字変わる
func name_of(id: String) -> String:
	var nm := String(BENCH.by_id(id).get("name", extra(id).get("name", "")))
	if not placed("recipe_51"):
		return nm
	var ks: Array = h["items"].keys()
	ks.sort()
	var day: int = hub.QUESTS.today()
	if String(ks[day % ks.size()]) != id or nm.length() < 2:
		return nm
	var i := (day / 3) % nm.length()
	return nm.substr(0, i) + String(["椅", "字", "机", "雲", "朝"][day % 5]) + nm.substr(i + 1)


func put_here(id: String) -> bool:
	if not active() or not owned().has(id) or (not placed(id) and h["items"].size() >= limit()):
		return false
	var q: Vector2 = main.get_player_world_pos() - hub.LIFE.ROOMS.POS
	h["items"][id] = [snappedf(q.x, 4.0), snappedf(q.y - 6.0, 4.0)]
	_build()
	return true


func take_in(id: String) -> void:
	h["items"].erase(id)
	if h["items"].size() > limit():   # すき間をしまった時、多い分だけ片付ける
		for k in h["items"].keys().slice(limit()):
			h["items"].erase(k)
	_build()


# ---------------- 触れる
func interact(o: Dictionary) -> bool:
	match String(o["kind"]):
		"home_box":
			hub.pages.storage()
		"home_fish":
			deep.pages.fish_shelf()
		"home_plan":
			deep.pages.home_plan()
		"furn":
			use(String(o["id"]))
		_:
			return false
	return true


func _say(id: String, lines: Array, done: Callable = Callable()) -> void:
	hub.dialogue.open(name_of(id), tex_of(id), lines, done)


func use(id: String) -> void:
	var day: int = hub.QUESTS.today()
	match id:
		"recipe_45":
			var ts := C.array("titles.json")
			var who: Dictionary = C.array("residents.json")[randi() % 8]
			_say(id, ["(屏風の向こうに、だれかがいらしている)", "「どうも。わたくし、%sの%sです」" % [ts[randi() % ts.size()]["name"], who["name"]]])
		"recipe_47":
			var first: bool = int(h.get("basin_day", -1)) != day
			h["basin_day"] = day
			if first:
				_shake = 1.2
			_say(id, ["(たらいが、落ちそうになった)", "…落ちなかった。本日の分は、これで終わりです。"] if first else ["(たらいは、天井に付いている。明日まで、落ちそうにもならない)"])
		"recipe_48":
			_say(id, ["(水のない水槽を、釣った魚が%d種類、泳いでいる)" % ws.d["fish"].size() if ws.d["fish"].size() > 0 else "(水はない。魚も、まだいない)"])
		"recipe_49":
			_say(id, ["(階段を上ると、同じ部屋の、別の角に出た)"], func() -> void:
				var q: Vector2 = hub.LIFE.ROOMS.POS + Vector2([-520, 520][randi() % 2], [-150, 200][randi() % 2])
				main.player.global_position = hub.to_global(q)
				AudioManager.play_sfx("door_open", 0.02))
		"recipe_52":
			hub.pages.records(3)
		"recipe_53":
			if int(h["lot_day"]) == day:
				_say(id, ["本日の抽選は、終了しました。明日も、必ず当たります。"])
				return
			h["lot_day"] = day
			var got := _lot()
			_say(id, ["おめでとうございます。当たりです。", "何がかは、申し上げられません。"], func() -> void: main.hud.show_toast(got, Color("#ffe7a8"), 3.0))
			hub.save("home")
		"recipe_54":
			var ks: Array = ws.d["heard"].keys()
			if ks.is_empty():
				_say(id, ["(どの受話器も、まだ何も覚えていない)"])
				return
			var r: Dictionary = C.by_id("residents.json", String(ks[randi() % ks.size()]))
			var ls: Array = r["lines"].filter(func(x: Dictionary) -> bool: return String(x["when"]) in ["初めて会う", "ふだん1", "ふだん2", "物語2章"])
			_say(id, ["(受話器の1本から、%sの声がする)" % r["name"], "「%s」" % ls[randi() % ls.size()]["text"]])
		"recipe_56":
			var out := ["所見"]
			for r in C.array("residents.json"):
				out.append("%s  異常なし" % r["name"])
			_say(id, ["\n".join(PackedStringArray(out.slice(0, 5))), "\n".join(PackedStringArray(out.slice(5)))])
		"recipe_58":
			h["night"] = not bool(h["night"])
			_build()
			main.hud.show_toast("部屋だけ、夜になりました" if h["night"] else "部屋に、いつもの明るさが戻りました", Color("#cfe6f2"), 2.4)
			hub.save("home")
		"recipe_59":
			deep.pages.savings()
		"recipe_60":
			_say(id, ["(前の自分から届いた手紙は、%d通)" % int(h["letters"]), "いちばん新しい手紙: 「%s」" % _letter_text() if int(h["letters"]) > 0 else "(まだ、何も届いていない。戦うと、そのうち届く)"])
		"recipe_66":
			deep.pages.home_door()
		"recipe_68":
			deep.pages.home_plan()
		_:
			var say: Array = cfg().get("say", {}).get(id, [String(extra(id).get("say", "(静かに、置いてある)"))])
			_say(id, say)


func _lot() -> String:
	match randi() % 4:
		0:
			deep.add_coins(12)
			return "お釣り+12"
		1:
			main.player_state.dust += 25
			main.player_state.state_changed.emit()
			return "ほこり+25"
		2:
			ws.d["tickets"] = int(ws.d["tickets"]) + 1
			return "縮尺の切符1枚"
	var x: Array = C.array("gathering.json").filter(func(g: Dictionary) -> bool: return String(g["rarity"]) == "普通")
	var g: Dictionary = x[randi() % x.size()]
	hub.life.col.add_gather(g, 2, "parlor")
	return "%s +2" % g["name"]


# ---------------- 手紙(戦いの記録。10回分の戦い = 50体ごとに1通)
func on_kill() -> void:
	if not placed("recipe_60"):
		return
	h["letter_kills"] = int(h["letter_kills"]) + 1
	if int(h["letter_kills"]) >= 50:
		h["letter_kills"] = 0
		h["letters"] = int(h["letters"]) + 1
		h["letter_new"] = true
		main.hud.whisper("家の郵便受けに、前の自分から1通届きました", Color("#e7d2a8"), 3.0)


func _letter_text() -> String:
	var ls := ["そちらは、もう夜ですか。こちらは、まだそちらです", "荷物は、置いてきた所にあります。重さは、持っていきました", "右の靴だけ、先に帰しました。よろしく", "あの角を曲がらなかったので、まだ曲がっていません", "返事は要りません。もう、受け取りました"]
	return ls[int(h["letters"]) % ls.size()]


func _letter() -> void:
	if bool(h.get("letter_new", false)) and placed("recipe_60"):
		h["letter_new"] = false
		main.player_state.dust += 15
		main.player_state.state_changed.emit()
		hub.life.say_later("手紙「%s」\nほこりが15、同封されていました" % _letter_text())


# ---------------- 毎コマ
func tick(delta: float) -> void:
	if not active():
		return
	if _shake > 0.0:
		_shake -= delta
		for it in hub.life.rooms.spec["items"]:
			if String(it.get("id", "")) == "recipe_47":
				it["rot"] = sin(_shake * 24.0) * 0.18 * clampf(_shake, 0.0, 1.0)


## 部屋の音楽。「静けさの棚」から遠いほど大きくなる
func music_k() -> float:
	if not active() or not placed("recipe_55"):
		return 1.0
	var a: Array = h["items"]["recipe_55"]
	var d: float = (main.get_player_world_pos() - Vector2(hub.LIFE.ROOMS.POS)).distance_to(Vector2(float(a[0]), float(a[1])))
	return clampf(d / 620.0, 0.04, 1.0)


## 玄関から出る時の行き先(大家の鍵束)
func door_pos() -> Vector2:
	var k := String(h["door"])
	if not placed("recipe_66") or k == "" or not ws.d["doors"].has(k):
		return Vector2.INF
	var a: Array = ws.d["doors"][k]["pos"]
	return Vector2(float(a[0]), float(a[1]) + 60.0)
