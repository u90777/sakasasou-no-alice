extends RefCounted
## 段階9の画面。会、実績、競争、採用した働き手、祭り、素材の取り替え。

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")

var fin: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var panel: CanvasLayer
var _tab: int = 0
var _show_mat: String = "main"
var _edit: Dictionary = {}


func _init(p_fin: Node2D) -> void:
	fin = p_fin
	hub = fin.hub
	main = hub.main
	ws = hub.ws
	panel = hub.panel


# ================ 会
func guild(tab: int = 0) -> void:
	_tab = tab
	_edit = {}
	panel.open("会の旗", _guild)


func _guild(p: CanvasLayer) -> void:
	p.tabs(["会", "入っている人", "働き手", "実績"], _tab, func(i: int) -> void: _tab = i)
	match _tab:
		0:
			_main(p)
		1:
			_people(p)
		2:
			_hired(p)
		3:
			_achieve(p)


func _main(p: CanvasLayer) -> void:
	var g: Dictionary = fin.circle.guild()
	var cf: Dictionary = fin.circle.cfg("guild")
	var on: bool = fin.circle.founded()
	if _edit.is_empty():
		_edit = {"name": String(g["name"]) if on else "", "crest": String(g["crest"]), "color": int(g["color"])}
	p.text("旗を立てると、会ができます。サイドストーリーを終えた相手や、絆が2になった仲間が、会に入ってくれます。抜ける人はいません。名前と印は、いつでも無料で変えられます。", 16, SUB)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add(h)
	var pv := Control.new()
	pv.custom_minimum_size = Vector2(150, 170)
	pv.draw.connect(func() -> void:
		fin.draw_crest(pv, Vector2(75, 78), 120.0, Color(String(cf["colors"][int(_edit["color"])][1])), String(_edit["crest"])))
	h.add_child(pv)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var le := LineEdit.new()
	le.text = _edit["name"]
	le.placeholder_text = String(cf["default"])
	le.max_length = int(cf["max_chars"])
	le.custom_minimum_size = Vector2(300, 46)
	le.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	le.add_theme_font_size_override("font_size", 19)
	le.text_changed.connect(func(t: String) -> void: _edit["name"] = t)
	v.add_child(PANEL.make_label("会の名前(%d文字まで)" % int(cf["max_chars"]), 16, SUB))
	v.add_child(le)
	var cs := HFlowContainer.new()
	cs.add_theme_constant_override("h_separation", 8)
	v.add_child(cs)
	for i in range(cf["colors"].size()):
		cs.add_child(PANEL.make_button(String(cf["colors"][i][0]), func() -> void: _edit["color"] = i; p.refresh(), 74, 44, true, Color("#ffd34d") if i == int(_edit["color"]) else Color("#6d6478")))
	var crests: Array = fin.circle.crests()
	p.text("印  %d種類(実績が付くと増えます)" % crests.size(), 17, HEAD)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	p.add(f)
	for c in crests:
		var b := PANEL.make_button("", func() -> void: _edit["crest"] = String(c); p.refresh(), 66, 66, true, Color("#ffd34d") if String(c) == String(_edit["crest"]) else Color("#6d6478"))
		var t := TextureRect.new()
		t.texture = C.tex(String(c))
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.offset_left = 6
		t.offset_top = 6
		t.offset_right = -6
		t.offset_bottom = -6
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(t)
		f.add_child(b)
	p.buttons([["この名前と印にする" if on else "旗を立てる", func() -> void:
		fin.circle.found(String(_edit["name"]), String(_edit["crest"]), int(_edit["color"]))
		_edit = {}
		AudioManager.play_sfx("quest_done", 0.0)
		p.refresh()
		p.note("「%s」の旗を立てました" % g["name"]), true, "#ffd34d"]])
	if not on:
		return
	var n: int = fin.circle.members().size()
	var gf: Array = g["gifts"]
	p.row("差し入れ  %d個" % gf.size(), "会の人が、ときどき置いていきます(%d体片付けるごとに1つ、%d個まで。期限はありません)" % [int(cf["gift_every"]), int(cf["gift_max"])], [["受け取る", func() -> void:
		var ls: Array = fin.circle.take_gifts()
		p.refresh()
		p.note("\n".join(PackedStringArray(ls))), gf.size() > 0]])
	var can: bool = fin.circle.can_help()
	p.row("援軍を呼ぶ", "%d秒のあいだ、3人が一緒に戦います。時間帯が変わるたびに、1回呼べます。3人入ると使えます" % int(cf["help_sec"]), [["呼ぶ", func() -> void: panel.close(); fin.circle.call_help(), can]])
	for x in cf["perks"]:
		var ok := n >= int(x[0])
		p.row("%d人  %s" % [int(x[0]), x[1]], "効いています" if ok else "あと%d人" % (int(x[0]) - n), [], Color("#c7f5d9") if ok else Color("#fff6e0"))


func _people(p: CanvasLayer) -> void:
	var l: Array = fin.circle.roster()
	p.text("%d/%d人" % [fin.circle.members().size(), l.size()], 18, HEAD)
	for x in l:
		p.row(String(x[1]), "会に入っています" if bool(x[2]) else "入ってもらうには: %s" % x[3], [], Color("#c7f5d9") if bool(x[2]) else Color("#fff6e0"))


func _hired(p: CanvasLayer) -> void:
	var h: Dictionary = ws.d["hired"]
	p.text("弱った敵が、ときどき戦うのをやめて、履歴書を差し出します。採用すると、受付の街で働きます。%d体片付けるごとに、働き手1人につきお釣り1(最大%d)が届きます。" % [int(fin.circle.cfg("hire")["pay_every"]), int(fin.circle.cfg("hire")["pay_max"])], 16, SUB)
	p.text("採用 %d人" % h.size(), 18, HEAD)
	for id in h.keys():
		p.row(String(GameData.enemies_by_id[id]["name"]), fin.circle.job_of(String(id)))


func _achieve(p: CanvasLayer) -> void:
	var l: Array = fin.achieve.list()
	p.text("実績 %d/%d" % [ws.d["ach"].size(), l.size()], 20, HEAD)
	p.text("付くと、会の印が1つ増えます。強さは変わりません。", 16, SUB)
	for x in l:
		var on: bool = ws.d["ach"].has(x["id"])
		var pr: Array = fin.achieve.progress(String(x["id"]))
		p.row(("● " if on else "○ ") + String(x["name"]), "%s  %s" % [x["condition"], "付きました" if on else "%d/%d" % [mini(int(pr[0]), int(pr[1])), int(pr[1])]], [], Color("#c7f5d9") if on else Color("#fff6e0"))


func achievements() -> void:
	guild(3)


# ================ 競争
func race() -> void:
	panel.open("十三番と競う", func(p: CanvasLayer) -> void:
		var r: Dictionary = ws.d["race"]
		var cf: Dictionary = fin.circle.cfg("race")
		p.text("%s\n負けても、何も減りません。続けて勝つと少しずつ速くなり、負けると少し遅くなります。今までに %d勝%d敗" % [cf["ask"], int(r["won"]), int(r["lost"])], 17, SUB)
		p.row("上りの競走", "街の外から、6時のほうの旗まで。十三番の速さは、あなたの歩く速さの%d%%。寝台は使えません" % fin.circle.run_pct(), [["競う", func() -> void: panel.close(); fin.circle.start_race("run")]])
		p.row("片付けの競争", "%d秒で、敵を多く片付けた方の勝ち。十三番は%d体片付けます" % [int(cf["hunt_sec"]), fin.circle.hunt_need()], [["競う", func() -> void: panel.close(); fin.circle.start_race("hunt")]])
		p.text("勝つと、ほこり%dとお釣り%d。1勝目と、その後%d勝ごとに、希少以上の装備1個" % [int(cf["dust"]), int(cf["coins"]), int(cf["gear_every"])], 16, SUB))


# ================ 祭り
func fest() -> void:
	panel.open("祭り", func(p: CanvasLayer) -> void:
		var on: bool = fin.circle.fest_on()
		var l: Array = fin.circle.cfg("fest")["themes"]
		p.text(String(fin.circle.cfg("fest")["ask"]), 17, SUB)
		p.text("今は「%s」をしています" % fin.circle.theme()[0] if on else "今は、していません", 19, HEAD)
		var bs := []
		for i in range(l.size()):
			bs.append([String(l[i][0]), func() -> void: fin.circle.set_fest(true, i); p.refresh(), true, "#ffd34d" if on and int(ws.d["fest"]["theme"]) == i else "#6d6478"])
		p.buttons(bs)
		if on:
			p.buttons([["片付ける", func() -> void: fin.circle.set_fest(false); p.refresh()]])
		p.text("屋台で食べる、提灯を掛ける、輪に入って踊る、ができます。", 16, SUB))


# ================ 「これから入る中身」との取り替え(受付の「特別な素材」)
func trade(p: CanvasLayer) -> void:
	var have: int = main.player_state.get_material_count("mat_special_03")
	if C.stage() < 9 or (have <= 0 and int(ws.d["kills"].get("special_03", 0)) <= 0):
		return
	var cf: Dictionary = fin.circle.cfg("blank")
	p.text("これから入る中身  %d個" % have, 18, HEAD)
	p.text("%d個で好きな素材1個、珍しい敵や主の素材は%d個で1個と取り替えます。片付けたことのある相手の素材から選べます。" % [int(cf["trade_need"]), int(cf["trade_need_big"])], 16, SUB)
	var kinds := [["main", "主な敵"], ["normal", "ほかの敵"], ["big", "珍しい敵と主"]]
	p.buttons(kinds.map(func(k: Array) -> Array: return [k[1], func() -> void: _show_mat = String(k[0]); p.refresh(), true, "#ffd34d" if _show_mat == String(k[0]) else "#6d6478"]))
	var bs := []
	for m in fin.tradable():
		var c := String(m["class"])
		if (c if c in ["main", "normal"] else "big") != _show_mat:
			continue
		var need: int = fin.trade_need(m)
		bs.append(["%s(今 %d)" % [m["name"], main.player_state.get_material_count(String(m["id"]))], func() -> void:
			p.confirm("「これから入る中身」%d個を、「%s」1個と取り替えます。" % [need, m["name"]], "取り替える", func() -> void:
				p.note("取り替えました" if fin.trade(String(m["id"])) else "できませんでした")), have >= need])
	if bs.is_empty():
		p.text("まだ、ありません", 16, SUB)
	else:
		p.buttons(bs)
