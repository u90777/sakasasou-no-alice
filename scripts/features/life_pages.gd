extends RefCounted
## 段階7の画面: 図鑑、アイテム作り、道具、ペット、着せ替え、写真、集めた物、役目の交換。

const C := preload("res://scripts/systems/content.gd")
const COL := preload("res://scripts/systems/collection.gd")
const BENCH := preload("res://scripts/systems/workbench.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")

const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")

var life: Node2D
var hub: Node2D
var ws: RefCounted
var ps: RefCounted
var panel: CanvasLayer
var _book: int = 0
var _pick: String = ""
var _make: int = 0
var _wear: int = 0
var _col: int = 0
var _photo: int = 0


func _init(p_life: Node2D) -> void:
	life = p_life
	hub = life.hub
	ws = hub.ws
	ps = life.ps
	panel = hub.panel


# ================ 図鑑
func book(tab: int = 0) -> void:
	_book = tab
	_pick = ""
	panel.open("図鑑", _build_book)


static func enemy_tex(id: String) -> String:
	if id == "special_01":
		return "golden_phone_1"   # 動く絵が2枚あるので、1枚目を使う
	return String(C.move(id).get("texture", {"parlor_01": "bathtub", "parlor_02": "phone_horse_run1", "seabed_01": "umbrella", "seabed_02": "clothespin_crab", "special_01": "golden_phone_1", "special_02": "judge_wig", "special_03": "en_special_03", "special_04": "back_figure"}.get(id, "lost_item")))


func _entries() -> Array:
	return COL.enemies() if _book == 0 else COL.all(["", "fish", "gather"][_book])


func _has(x: Dictionary) -> bool:
	var id := String(x["id"])
	return int(ws.d["kills"].get(id, 0)) > 0 if _book == 0 else ws.d[["", "fish", "gather"][_book]].has(id)


func _build_book(p: CanvasLayer) -> void:
	p.tabs(["敵", "魚", "採集物"], _book, func(i: int) -> void: _book = i; _pick = "")
	var list := _entries()
	var have := list.filter(_has).size()
	var kind: String = ["enemy", "fish", "gather"][_book]
	p.text("%d/%d種類   あと%d" % [have, list.size(), list.size() - have], 18, HEAD)
	for t in life.col.testimony(kind, have, list.size()):
		p.text("(書き足し)" + String(t), 16, SUB)
	if _pick != "":
		for x in list:
			if String(x["id"]) == _pick:
				_detail(p, x)
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	p.add(g)
	for x in list:
		g.add_child(_cell(x, _has(x)))


func _icon(x: Dictionary) -> Texture2D:
	return C.tex(enemy_tex(String(x["id"])) if _book == 0 else String(x["id"]))


func _cell(x: Dictionary, on: bool) -> Button:
	var id := String(x["id"])
	var b := PANEL.make_button("", func() -> void: _pick = id; panel.refresh(); panel._scroll.scroll_vertical = 0, 92, 92, true, Color("#ffd34d") if id == _pick else Color("#6d6478"))
	var t := TextureRect.new()
	t.texture = _icon(x)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_left = 8
	t.offset_top = 8
	t.offset_right = -8
	t.offset_bottom = -8
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = Color.WHITE if on else Color(0.42, 0.39, 0.5) * Color(0.25, 0.25, 0.3)
	b.add_child(t)
	return b


func _detail(p: CanvasLayer, x: Dictionary) -> void:
	var on := _has(x)
	var id := String(x["id"])
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add(h)
	var t := TextureRect.new()
	t.texture = _icon(x)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(150, 150)
	t.modulate = Color.WHITE if on else Color(0.1, 0.1, 0.15)
	h.add_child(t)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(PANEL.make_label(String(x["name"]) if on else "？？？", 22, HEAD))
	var fid := String(x.get("field", ""))
	var place : String = GameData.get_field_name(fid) if GameData.field_defs.has(fid) else {"upstairs_sea": "民家の二階の海", "blank": "余白"}.get(fid, String(x.get("place", "いろいろな所")) if _book == 0 and String(x.get("place", "")) != "" else "いろいろな所")
	if fid == "inside_out" and not bool(ws.d["hidden_open"]) and not on:
		place = "地図に載らない所"
	if id == "special_04":
		v.add_child(PANEL.make_label(place, 17))
		if on:
			v.add_child(PANEL.make_label(String(x["feature"]), 17))
			v.add_child(PANEL.make_label(String(x["description"]), 18))
	elif _book == 0:
		var n := int(ws.d["kills"].get(id, 0))
		var when := COL.hint({"times": x.get("times", ["朝", "昼", "夕", "夜"]), "weathers": x.get("weathers", ["", "", "", "", ""])})
		v.add_child(PANEL.make_label("%s  出る時: %s" % [place, when], 17))
		if on:
			var f: Dictionary = ws.d["foes"].get(id, {"t": 0.0, "hit": 0, "lost": 0})
			v.add_child(PANEL.make_label("倒した数 %d   一番早い時間 %s   一番大きな一撃 %d   倒された回数 %d" % [n, "%.1f秒" % float(f["t"]) if float(f["t"]) > 0.0 else "まだ", int(f["hit"]), int(f["lost"])], 16, SUB))
			var ls: Array = preload("res://scripts/features/pages.gd").resume_lines(x, n)
			for l in ls:
				v.add_child(PANEL.make_label(String(l), 17))
			for a in preload("res://scripts/enemy/enemy_arts.gd").of(id):
				v.add_child(PANEL.make_label("芸「%s」 %s" % [a["name"], a["how"]], 16, SUB))
			if n >= 100 and String(x.get("material", "")) != "":
				v.add_child(PANEL.make_label("落とす物: %s" % x["material"], 17))
			var foods := _pet_of(String(x.get("material_id", "")))
			if foods != "":
				v.add_child(PANEL.make_label("「%s」の好物を落とします" % foods, 16, SUB))
	elif _book == 1:
		v.add_child(PANEL.make_label("%s、%s   %s   出る時: %s" % [place, life.spot_name(fid), x["rarity"], COL.hint(x)], 17))
		if on:
			var f: Dictionary = ws.d["fish"][id]
			v.add_child(PANEL.make_label(String(x["description"]), 18))
			v.add_child(PANEL.make_label("釣った数 %d   一番大きな大きさ %.1fcm" % [int(f["n"]), float(f["max"])], 16, SUB))
	else:
		v.add_child(PANEL.make_label("%s   %s   出る時: %s" % [place, x["rarity"], COL.hint(x)], 17))
		if on:
			var f: Dictionary = ws.d["gather"][id]
			v.add_child(PANEL.make_label(String(x["description"]), 18))
			v.add_child(PANEL.make_label("採った数 %d   持っている数 %d" % [int(f["n"]), int(f["have"])], 16, SUB))
			var use := PackedStringArray()
			for r in C.dict("recipes.json").get("recipes", []):
				for i in BENCH.parts(r):
					if String(i["id"]) == id and int(r["stage"]) <= C.stage():
						use.append(String(r["name"]))
			if use.size() > 0:
				v.add_child(PANEL.make_label("使い道: " + "、".join(use), 16, SUB))


func _pet_of(mat: String) -> String:
	var pf: Dictionary = GameData.balance.get("pet_food", {})
	for k in pf.keys():
		if pf[k].has(mat):
			return String(k)
	return ""


# ================ アイテム作り
func craft(tab: int = 0) -> void:
	_make = tab
	panel.open("アイテム作り", _build_craft)


func _build_craft(p: CanvasLayer) -> void:
	var cats := ["食べ物と餌", "道具", "家具"]
	p.tabs(cats, _make, func(i: int) -> void: _make = i)
	if bool(ws.d["half"]) and _make == 1:
		p.text("次に作る道具1個は、材料が半分です", 17, HEAD)
	if _make == 2:
		p.text("作った家具は、自分の家に置けます。ベッドの見た目は、作るとすぐに変えられます。", 16, SUB)
	var later := 0
	for r in BENCH.recipes():
		if BENCH.cat(r) != cats[_make]:
			continue
		var k: Array = life.bench.known(r)
		if not k[0]:
			later += 1
			p.row("？？？", String(k[1]), [], Color("#8d8798"))
			continue
		var id := String(r["id"])
		var ps2 := PackedStringArray()
		for i in BENCH.parts(r):
			ps2.append("%s %d/%d" % [i["name"], life.bench.have(String(i["id"])), life.bench.need(r, i)])
		var n: int = int(ws.d["furniture"].get(id, 0)) if _make == 2 else life.bench.count(id)
		p.row("%s  持っている数 %d" % [r["name"], n], "%s\n%s" % [r["effect"], "、".join(ps2)], [["作る", func() -> void:
			if life.bench.make(r):
				if BENCH.cat(r) == "家具" and hub.days.on():
					hub.days.rep.act("group_02")
				AudioManager.play_sfx("quest_done", 0.0)
				hub.save("craft")
				p.refresh()
				p.note("「%s」ができました" % r["name"]), life.bench.can_make(r)]])


# ================ 道具を使う
func tools() -> void:
	panel.open("道具と写真", func(p: CanvasLayer) -> void:
		p.buttons([["写真を撮る", func() -> void: life.take_photo(); photos(), true, "#ffd34d"], ["アイテム作り", func() -> void: craft()], ["図鑑", func() -> void: book()], ["ペット", func() -> void: pets()]])
		if ws.d["tools"].is_empty():
			p.text("使える道具はありません。採集物や、敵の素材から作れます。")
		for id in ws.d["tools"].keys():
			var r: Dictionary = BENCH.by_id(String(id))
			var on := "  (効いています)" if ws.d["buffs"].has(id) else ""
			p.row("%s ×%d%s" % [r["name"], life.bench.count(String(id)), on], String(r["effect"]), [["使う", func() -> void:
				if String(COL.cfg("effects/%s/do" % id, "")) == "to_any":
					_to_any(String(id))
					return
				var e: String = life.use_item(String(id))
				if panel.visible:
					p.refresh()
					p.note(e if e != "" else "「%s」を使いました" % r["name"], e == "")]]))


func _to_any(id: String) -> void:
	panel.open("古い住所", func(p: CanvasLayer) -> void:
		p.text("行ったことのある目印と扉です。飛ぶと、札が1枚なくなります。", 16, SUB)
		var list := []
		for k in ws.d["doors"].keys():
			list.append([String(ws.d["doors"][k]["name"]), ws.d["doors"][k]["pos"]])
		for k in life.main.chunk_manager.visited_landmarks.keys():
			var v: Vector2 = life.main.chunk_manager.visited_landmarks[k]
			list.append(["目印 %s" % GameData.get_field_name(hub.objects.field_at(v)), [v.x, v.y]])
		for x in list.slice(0, 80):
			var at := Vector2(float(x[1][0]), float(x[1][1]))
			p.row(String(x[0]), hub.way_to(at), [["飛ぶ", func() -> void:
				if hub.court.running or life.bench.count(id) <= 0:
					return
				ws.d["tools"][id] = life.bench.count(id) - 1
				if int(ws.d["tools"][id]) <= 0:
					ws.d["tools"].erase(id)
				panel.close()
				hub.warp(at + Vector2(0, 70))]]))


# ================ ペット
func pets() -> void:
	panel.open("ペット", func(p: CanvasLayer) -> void:
		p.text("好物の素材を5個あげると、付いてきます。素材を拾って、戦いも少し手伝います。いなくなることはありません。", 16, SUB)
		if String(ws.d["pet"]) != "":
			p.buttons([["今日は連れて行かない", func() -> void: ws.d["pet"] = ""; life.pet.set_pet(""); p.refresh()]])
		for x in C.array("pets.json"):
			var id := String(x["id"])
			var st: Dictionary = ws.d["pets"].get(id, {"fed": 0, "love": 0})
			var mine := int(st["fed"]) >= int(COL.num("pet/feed_need", 5))
			var bs := []
			var foods := PackedStringArray()
			var best := ""
			var bn := 0
			for m in GameData.balance.get("pet_food", {}).get(String(x["name"]), []):
				var n: int = ps.get_material_count(String(m))
				foods.append("%s %d" % [GameData.materials_by_id[m]["name"], n])
				if n > bn and not ps.is_material_favorite(String(m)):
					bn = n
					best = String(m)
			if mine and String(ws.d["pet"]) != id:
				bs.append(["連れて行く", func() -> void: ws.d["pet"] = id; life.pet.set_pet(id); hub.save("pet"); p.refresh()])
			var need := int(COL.num("pet/feed_need", 5))
			bs.append(["好物をあげる", func() -> void: _feed(p, x, best), bn >= need])
			var h: HBoxContainer = p.row("%s%s%s" % [x["name"], "  なつき度 %d/%d" % [mini(10, int(st["love"])), 10] if mine else "", "  (連れています)" if String(ws.d["pet"]) == id else ""], "%s\n「%s」\n好物(持っている数): %s" % [x["look"], x["line"], "、".join(foods)], bs, HEAD if String(ws.d["pet"]) == id else Color("#fff6e0"))
			_front_icon(h, C.tex(id)))


static func _front_icon(h: HBoxContainer, tx: Texture2D, dark: bool = false, px: float = 72.0) -> void:
	var t := TextureRect.new()
	t.texture = tx
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	if dark:
		t.modulate = Color(0.1, 0.1, 0.15)
	h.add_child(t)
	h.move_child(t, 0)


func _feed(p: CanvasLayer, x: Dictionary, mat: String) -> void:
	var id := String(x["id"])
	var need := int(COL.num("pet/feed_need", 5))
	if mat == "" or not ps.consume_material(mat, need):
		return
	var st: Dictionary = ws.d["pets"].get(id, {"fed": 0, "love": 0})
	var first := int(st["fed"]) < need
	st["fed"] = int(st["fed"]) + need
	st["love"] = int(st["love"]) + 1
	ws.d["pets"][id] = st
	var t := "「%s」" % x["line"]
	if first:
		ws.d["pet"] = id
		life.pet.set_pet(id)
		t = "%sが、付いてくることになりました" % x["name"]
	elif int(st["love"]) > int(COL.num("pet/max_affection", 10)) and int(st["love"]) % 3 == 0:
		ps.dust += 10
		ps.state_changed.emit()
		t = "%sが、銀貨を10個くれました" % x["name"]
	hub.save("pet")
	p.refresh()
	p.note(t)


# ================ 着せ替え
func wear(tab: int = 0) -> void:
	_wear = tab
	panel.open("着せ替え", _build_wear)


func _build_wear(p: CanvasLayer) -> void:
	p.tabs(["頭", "武器の見た目", "防具の見た目", "飾りの見た目", "ベッド", "たすき"].slice(0, 6 if C.stage() >= 11 else 5), _wear, func(i: int) -> void: _wear = i)
	p.text("見た目だけが変わります。強さは変わりません。", 16, SUB)
	match _wear:
		0:
			var g := HFlowContainer.new()
			g.add_theme_constant_override("h_separation", 8)
			g.add_theme_constant_override("v_separation", 8)
			p.text("持っている頭 %d/%d  宝箱、出来事、主、集めたごほうびで増えます" % [ws.d["heads"].size() + 1, C.array("heads.json").size()], 17, HEAD)
			p.add(g)
			for x in C.array("heads.json"):
				var id := String(x["id"])
				var on: bool = id == "head_01" or ws.d["heads"].has(id)
				var cur: bool = String(ws.d["head"]) == id or (id == "head_01" and String(ws.d["head"]) == "")
				var b := PANEL.make_button("", func() -> void: life.set_head(id); p.refresh(), 128, 142, on, Color("#ffd34d") if cur else Color("#6d6478"))
				b.draw.connect(func() -> void:
					var tx := C.tex("hero_shade_round" if id == "head_01" else id)
					if tx != null:
						b.draw_texture_rect_region(tx, Rect2(16, 4, 96, 96), Rect2(38, 0, 180, 180), Color.WHITE if on else Color(0.08, 0.08, 0.12))
					b.draw_string(ThemeDB.fallback_font, Vector2(4, 124), String(x["name"]) if on else "？？？", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color("#fff6e0")))
				g.add_child(b)
		1, 2, 3:
			var slot: String = ["", "武器", "防具", "飾り"][_wear]
			p.text("一度でも手に入れた装備の見た目を使えます。分解した物も使えます。", 16, SUB)
			p.buttons([["いつもの姿", func() -> void: life.set_outfit(slot, {}); p.refresh()]])
			for k in ws.d["gear_log"].keys():
				var g: Dictionary = ws.d["gear_log"][k]
				if String(g.get("s", "")) != slot:
					continue
				var it := {"f": String(g.get("f", "parlor")), "n": String(k), "r": String(g["r"])}
				var cur2: bool = String(ws.d["outfit"].get(slot, {}).get("n", "")) == String(k)
				var h: HBoxContainer = p.row(String(k) + ("  (今の見た目)" if cur2 else ""), GameData.get_field_name(String(it["f"])), [["これにする", func() -> void: life.set_outfit(slot, it); p.refresh(), not cur2]])
				var c := Control.new()
				c.custom_minimum_size = Vector2(60, 60)
				c.draw.connect(func() -> void: LOOK.draw_piece(c, Vector2(30, 34), slot, it, 1.0))
				h.add_child(c)
				h.move_child(c, 0)
		4:
			var opts := [["", "走るベッド", "いつものベッド"]]
			for id in ["recipe_19", "recipe_20"]:
				if ws.d["furniture"].has(id):
					var r := BENCH.by_id(id)
					opts.append([id, String(r["name"]), "作ったベッドの飾り"])
			for o in opts:
				var cur3: bool = String(ws.d["outfit"].get("寝台", "")) == String(o[0])
				p.row(String(o[1]) + ("  (今の見た目)" if cur3 else ""), String(o[2]), [["これにする", func() -> void:
					if String(o[0]) == "":
						ws.d["outfit"].erase("寝台")
					else:
						ws.d["outfit"]["寝台"] = String(o[0])
					life.main.player.visual.set_look(life.look())
					p.refresh(), not cur3]])
			p.text("「たたまれた帆」と「貝の寝具」を作ると、ここに増えます。", 16, SUB)
		5:
			p.text("集まりの評判が4段になると、その集まりのたすきが増えます。", 16, SUB)
			var cur4 := String(ws.d["outfit"].get("たすき", {}).get("g", ""))
			p.buttons([["外す", func() -> void: life.set_outfit("たすき", {}); p.refresh(), cur4 != ""]])
			for g2 in hub.days.REP.groups():
				var gi := String(g2["id"])
				var i2: Dictionary = hub.days.REP.info(gi)
				var ok2: bool = hub.days.rep.level(gi) >= 4
				p.row("%sのたすき%s" % [g2["name"], "  (今の見た目)" if cur4 == gi else ""], "" if ok2 else "評判が、あと%d段で4段" % (4 - hub.days.rep.level(gi)), [["これにする", func() -> void: life.set_outfit("たすき", {"g": gi, "c": String(i2["color"])}); p.refresh(), ok2 and cur4 != gi]], Color(String(i2["color"])).lightened(0.35))


# ================ 写真
const PLAIN := [["傘", "plain_umbrella"], ["電話", "plain_phone"], ["受話", "plain_phone"], ["留守", "plain_phone"], ["椅子", "plain_chair"], ["席", "plain_chair"], ["時計", "plain_clock"], ["浴槽", "plain_tub"], ["たらい", "plain_tub"], ["本", "plain_book"], ["頁", "plain_book"], ["辞", "plain_book"], ["しおり", "plain_book"], ["手紙", "plain_letter"], ["封筒", "plain_letter"], ["消印", "plain_letter"], ["切手", "plain_letter"], ["シャツ", "plain_shirt"], ["襟", "plain_shirt"], ["洗濯", "plain_shirt"], ["枕", "plain_pillow"], ["寝", "plain_pillow"], ["鍵", "plain_key"], ["アイロン", "plain_iron"], ["電球", "plain_lamp"], ["明かり", "plain_lamp"]]


static func plain_of(eid: String) -> String:
	var nm := String(GameData.enemies_by_id.get(eid, {}).get("name", ""))
	for x in PLAIN:
		if nm.contains(x[0]):
			return x[1]
	return ["plain_box", "plain_chair", "plain_cup", "plain_lamp"][absi(hash(eid)) % 4]


func photos() -> void:
	_photo = ws.d["photos"].size() - 1
	panel.open("写真", func(p: CanvasLayer) -> void:
		var a: Array = ws.d["photos"]
		p.text("写真には、すべてが普通の道具と人間に写ります。24枚まで残ります(今 %d枚)。" % a.size(), 16, SUB)
		if a.is_empty():
			p.text("まだ、写真はありません。")
			return
		_photo = clampi(_photo, 0, a.size() - 1)
		var ph: Dictionary = a[_photo]
		var c := Control.new()
		c.custom_minimum_size = Vector2(760, 400)
		c.draw.connect(func() -> void: draw_photo(c, ph))
		p.add(c)
		var place: String = hub.TOWN.name_of(String(ph["town"])) if String(ph["town"]) != "" else GameData.get_field_name(String(ph["field"]))
		p.text("%s、%s、%s" % [place, ph["part"], ph["weather"]], 18, HEAD)
		p.buttons([["◀ 前", func() -> void: _photo -= 1; p.refresh(), _photo > 0], ["次 ▶", func() -> void: _photo += 1; p.refresh(), _photo < a.size() - 1], ["この写真を消す", func() -> void:
			p.confirm("この写真を消します。元には戻せません。", "消す", func() -> void: a.remove_at(_photo))]]))


static func draw_photo(ci: Control, ph: Dictionary) -> void:
	var r := Rect2(0, 0, 640, 390)
	var im := Rect2(20, 20, 600, 330)
	ci.draw_rect(r, Color("#fbf7ea"))
	var part := String(ph["part"])
	var sky := Color({"朝": "#dfe6e4", "昼": "#cfe0ea", "夕": "#ecc9a4", "夜": "#3c4460"}.get(part, "#cfe0ea"))
	var ground := Color(String(GameData.get_field_def(String(ph["field"])).get("colors", {}).get("ground", "#b9b08f"))).lerp(Color("#a8a290"), 0.55)
	if part == "夜":
		ground = ground.darkened(0.45)
	ci.draw_rect(im, sky)
	ci.draw_rect(Rect2(20, 210, 600, 140), ground)
	ci.draw_line(Vector2(20, 210), Vector2(620, 210), ground.darkened(0.3), 3.0)
	# 普通の家並みと電柱
	for i in range(5):
		var hx := 40.0 + float(i) * 122.0 + float((int(ph["x"]) / 97 + i * 31) % 40)
		var hh := 46.0 + float((int(ph["y"]) / 53 + i * 17) % 34)
		if hx + 80 < 616:
			ci.draw_rect(Rect2(hx, 210 - hh, 76, hh), Color("#b8a793").lerp(sky, 0.4))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(hx - 6, 210 - hh), Vector2(hx + 38, 188 - hh), Vector2(hx + 82, 210 - hh)]), Color("#7d6a5e").lerp(sky, 0.35))
			ci.draw_rect(Rect2(hx + 14, 222 - hh, 16, 16), Color("#ffe7a8") if part in ["夕", "夜"] else Color("#8fa3ac"))
	var draw_at := func(name: String, x: float, y: float, s: float) -> void:
		var tx := C.tex(name)
		if tx != null:
			ci.draw_texture_rect(tx, Rect2(x - s * 0.5, y - s, s, s), false, Color(0.75, 0.78, 0.95) if part == "夜" else Color.WHITE)
	if bool(ph.get("back", false)):
		draw_at.call("plain_person_3", 560.0, 236.0, 62.0)
	for t in ph.get("things", []):
		draw_at.call(plain_of(String(t[0])), 320.0 + float(t[1]) * 250.0, 262.0 + float(absi(hash(str(t))) % 40), 74.0)
	draw_at.call("plain_person_1", 320.0, 330.0, 150.0)
	var i2 := 0
	for w in ph.get("who", []):
		draw_at.call("plain_person_2" if String(w) == "nemu" else "plain_person_4", 420.0 if i2 == 0 else 220.0, 334.0, 144.0)
		i2 += 1
	if String(ph.get("pet", "")) != "":
		draw_at.call({"pet_01": "plain_kettle", "pet_02": "plain_box", "pet_03": "plain_glove", "pet_04": "plain_umbrella", "pet_05": "plain_clock", "pet_06": "plain_frame"}.get(String(ph["pet"]), "plain_box"), 262.0, 338.0, 60.0)
	if String(ph["weather"]) == "下から降る雨":
		for k in range(40):
			var q := Vector2(26 + (k * 97) % 590, 26 + (k * 61) % 310)
			ci.draw_line(q, q + Vector2(-3, 14), Color(1, 1, 1, 0.45), 1.6)
	elif String(ph["weather"]) == "霧":
		ci.draw_rect(im, Color(1, 1, 1, 0.3))
	ci.draw_rect(im, Color("#1d1a26"), false, 3.0)


# ================ 集めた物
func collection(tab: int = 0) -> void:
	_col = tab
	panel.open("集めた物", _build_col)


func _build_col(p: CanvasLayer) -> void:
	p.tabs(["集まり具合", "肩書き", "途切れた放送", "隠し部屋"], _col, func(i: int) -> void: _col = i)
	match _col:
		0:
			p.text("4分の1、半分、全部で、ごほうびがあります。どれも見た目や便利な物で、強さは変わりません。残りが4分の1を切ると、近くで鈴が鳴ります。", 16, SUB)
			for g in life.col.groups():
				var have := int(g["have"])
				var total := int(g["total"])
				var t := COL.tier(have, total)
				var goal: int = [int(ceil(total / 4.0)), int(ceil(total / 2.0)), total, total][t]
				p.row("%s  %d/%d" % [g["name"], have, total], "全部そろいました" if t == 3 else "次のごほうびまで あと%d(%s)" % [goal - have, ["頭", "頭と、縮尺の切符3枚", "頭と、肩書き"][t]], [], Color("#c7f5d9") if t == 3 else Color("#fff6e0"))
		1:
			p.text("耳の森の大きな耳のそばで、耳打ちされます。名乗ると、街の人がその名で呼びます。", 16, SUB)
			p.text("肩書き %d/%d   今: %s" % [ws.d["titles"].size(), C.array("titles.json").size(), life.title_name() if life.title_name() != "" else "なし"], 18, HEAD)
			var bs := [["名乗らない", func() -> void: ws.d["title"] = ""; p.refresh()]]
			if bool(ws.d["arena"]["first"]):
				bs.append(["柱の先", func() -> void: ws.d["title"] = "title_pillar"; hub.save("title"); p.refresh(), true, "#ffd34d" if String(ws.d["title"]) == "title_pillar" else "#6d6478"])
			if hub.sights.all_seen():
				bs.append(["名所の係", func() -> void: ws.d["title"] = "title_sights"; hub.save("title"); p.refresh(), true, "#ffd34d" if String(ws.d["title"]) == "title_sights" else "#6d6478"])
			for g in hub.days.REP.groups():
				var gid := String(g["id"])
				if hub.days.rep.level(gid) >= 5:
					bs.append([String(hub.days.REP.info(gid)["title"]), func() -> void: ws.d["title"] = "title_" + gid; hub.save("title"); p.refresh(), true, "#ffd34d" if String(ws.d["title"]) == "title_" + gid else "#6d6478"])
			for x in C.array("titles.json"):
				if ws.d["titles"].has(x["id"]):
					bs.append([String(x["name"]), func() -> void: ws.d["title"] = String(x["id"]); hub.save("title"); p.refresh(), true, "#ffd34d" if String(ws.d["title"]) == String(x["id"]) else "#6d6478"])
			p.buttons(bs)
		2:
			p.text("音の聞こえるほうへ歩くと、1片ずつ聞けます。4片つながると、街で流す曲に選べます。", 16, SUB)
			if String(ws.d["tune"]) != "":
				p.buttons([["いつもの曲に戻す", func() -> void: ws.d["tune"] = ""; p.refresh()]])
			for x in C.array("radio_stories.json"):
				var id := String(x["id"])
				var n := int(ws.d["radio"].get(id, 0))
				var whole: bool = n >= x["parts"].size()
				var ls := PackedStringArray()
				for i in range(x["parts"].size()):
					ls.append(String(x["parts"][i]) if i < n else "……")
				var b := [["街で流す", func() -> void: ws.d["tune"] = id; life._tune_i = 0; p.refresh(), String(ws.d["tune"]) != id]] if whole else []
				p.row("%s %d/%d%s" % ["「%s」" % x["name"] if n > 0 else "(まだ聞いていない放送)", n, x["parts"].size(), "  (流しています)" if String(ws.d["tune"]) == id else ""], "\n".join(ls) if n > 0 else "", b)
		3:
			p.text("野にときどき立っている壁をめくると、裏に部屋があります。", 16, SUB)
			for n in COL.cfg("hidden_rooms", []):
				p.row(String(n) if ws.d["rooms_seen"].has(n) else "(まだ見つけていない部屋)", "")


# ================ 役目の交換
func swaps(p: CanvasLayer) -> void:
	p.text("2つの物の役目を入れ替えて、狩りに出ます。街でいつでも、元に戻せます。", 16, SUB)
	for s in COL.cfg("swaps", []):
		var id := String(s["id"])
		var on: bool = String(ws.d["swap"]) == id
		p.row("%s%s" % [s["name"], "  (交換中)" if on else ""], String(s["text"]), [["元に戻す" if on else "入れ替える", func() -> void: life.set_swap("" if on else id); p.refresh()]], Color("#ffd870") if on else Color("#fff6e0"))
