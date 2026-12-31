extends RefCounted
## 段階10の画面。ボタン、強さの内訳、番号札の取り直し、昇格、柱の背比べ、献立会議。

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const REBIRTH := preload("res://scripts/systems/rebirth.gd")
const JOB := preload("res://scripts/systems/job.gd")
const LOOT := preload("res://scripts/systems/loot_roller.gd")
const FMT := preload("res://scripts/systems/fmt.gd")
const LIFE_PAGES := preload("res://scripts/features/life_pages.gd")
const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")
const GRADE_COL := ["#cfc7bb", "#f4f1ea", "#a9d6b0", "#8fc4e8", "#d3a6e0", "#ffcf6a", "#ff9d7a"]

var again: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var panel: CanvasLayer
var _btab: int = 0
var _slot: String = "武器"
var _item: Dictionary = {}         # 着けていない装備に縫う時
var _want: String = "button_01"
var _grade: int = 1


func _init(p_again: Node2D) -> void:
	again = p_again
	hub = again.hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	panel = hub.panel


## ボタンの絵。色と、穴の数(等級)で見分ける
static func icon(id: String, g: int, sz: float = 52.0, dim: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var tx := C.tex(id)
		if tx != null:
			c.draw_texture_rect(tx, Rect2(0, 0, sz, sz), false, Color(1, 1, 1, 0.35 if dim else 1.0))
		if g > 0:
			c.draw_circle(Vector2(sz - 9, sz - 9), 10.0, Color("#1d1a26"))
			c.draw_circle(Vector2(sz - 9, sz - 9), 8.5, Color(GRADE_COL[g]))
			c.draw_string(ThemeDB.fallback_font, Vector2(sz - 13.5, sz - 3.5), str(g), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#1d1a26")))
	return c


static func _front(r: HBoxContainer, c: Control) -> void:
	r.add_child(c)
	r.move_child(c, 0)


# ================ ボタン
func buttons(tab: int = 0) -> void:
	_btab = tab
	_item = {}
	panel.open("飾りボタン", _build_buttons)


## 持ち物の画面から、その装備に縫う
func sew_on(item: Dictionary) -> void:
	_btab = 0
	_item = item
	panel.open("飾りボタン", _build_buttons)


func _build_buttons(p: CanvasLayer) -> void:
	p.tabs(["付ける", "まとめる", "持っている飾りボタン"], _btab, func(i: int) -> void: _btab = i)
	match _btab:
		0:
			_sew(p)
		1:
			_merge(p)
		2:
			_have(p)


func _sew(p: CanvasLayer) -> void:
	if _item.is_empty():
		var bs := []
		for s in ps.SLOTS:
			var it0: Variant = ps.equipment[s]
			var full := "" if not (it0 is Dictionary) else " %d/%d" % [BUTTONS.sewn(it0).size(), BUTTONS.holes(it0)]
			bs.append([s + full, func() -> void: _slot = s; p.refresh(), true, "#ffd34d" if s == _slot else "#6d6478"])
		p.buttons(bs)
	var v: Variant = _item if not _item.is_empty() else ps.equipment[_slot]
	if not (v is Dictionary) or v.is_empty():
		p.text("%sを着けていません。「持ち物」で着けると、ここで縫えます。" % _slot)
		return
	var it: Dictionary = v
	p.text("【%s】%s %s" % [it["rarity"], it["name"], FMT.lv(it)], 20, LOOT.get_rarity_color(String(it["rarity"])))
	var l := BUTTONS.sewn(it)
	for i in range(BUTTONS.holes(it)):
		if i < l.size():
			var id := String(l[i]["id"])
			_front(p.row(BUTTONS.line(id, int(l[i]["g"])), "付けてあります", [["外す", func() -> void:
				BUTTONS.unsew(ps, it, i)
				_after()
				p.refresh()]], HEAD), icon(id, int(l[i]["g"])))
		else:
			_front(p.row("空いている穴", "下から選ぶと、ここに留まります", [], Color("#8d8798")), icon("button_hole", 0))
	var any := false
	p.text("付けられる飾りボタン(強い順)。付け外しは何度でも無料で、何もなくなりません。同じ種類は、1つの装備に1個までです。", 16, SUB)
	for k in _keys():
		var s := BUTTONS.split(k)
		if not BUTTONS.fits(s[0], String(it["slot"])):
			continue
		any = true
		_front(p.row("%s  ×%d" % [BUTTONS.line(s[0], s[1]), int(ps.buttons[k])], "", [["縫う", func() -> void:
			if BUTTONS.sew(ps, it, s[0], s[1]):
				AudioManager.play_sfx("stitch", 0.03)
				hub.on_sewn(it)
				_after()
			p.refresh(), BUTTONS.can_sew(ps, it, s[0], s[1])]]), icon(s[0], s[1]))
	if not any:
		p.text("%sに付く飾りボタンが、まだありません。敵が時々落とします(%d%%)。珍しい敵と主は、必ず落とします。" % [it["slot"], int(BUTTONS.data()["drop_pct"])])


func _after() -> void:
	main.player.reload_stats()
	hub.save("button")


func _keys() -> Array:
	var ks: Array = ps.buttons.keys()
	ks.sort_custom(func(a: String, b: String) -> bool:
		var x := BUTTONS.split(a)
		var y := BUTTONS.split(b)
		return x[1] > y[1] if x[1] != y[1] else String(x[0]) < String(y[0]))
	return ks


func _merge(p: CanvasLayer) -> void:
	p.text("同じ等級の3個で、好きな種類の、1つ上の等級が1個できます。失敗しません。3個は、余っている種類から選びます。", 16, SUB)
	var gs := []
	for g in range(1, BUTTONS.max_grade()):
		gs.append(["等級%d  %d個" % [g, BUTTONS.count_grade(ps, g)], func() -> void: _grade = g; p.refresh(), true, "#ffd34d" if g == _grade else "#6d6478"])
	p.buttons(gs)
	p.text("作る物を選んでください(等級%d)" % (_grade + 1), 18, HEAD)
	for b in BUTTONS.list():
		var id := String(b["id"])
		var three := BUTTONS.pick_three(ps, _grade, id)
		_front(p.row(BUTTONS.line(id, _grade + 1), "付く所: %s" % b["slot"], [["作る", func() -> void:
			var use := PackedStringArray(three.map(func(k: String) -> String: return String(BUTTONS.by_id(BUTTONS.split(k)[0])["name"])))
			p.confirm("%s の3個を、「%s」等級%dにします。" % ["、".join(use), b["name"], _grade + 1], "作る", func() -> void:
				if BUTTONS.merge(ps, three, id):
					AudioManager.play_sfx("quest_done", 0.02)
					hub.save("button")
					p.refresh()
					p.note("「%s」等級%dができました" % [b["name"], _grade + 1])), not three.is_empty()]]), icon(id, _grade + 1))


func _have(p: CanvasLayer) -> void:
	p.text("持てる数に上限はありません。余った分は、ほどくと「銀貨」になります(等級1が2、1つ上がるごとに3倍)。銀貨 %d" % int(ps.dust), 16, SUB)
	if ps.buttons.is_empty():
		p.text("まだ、飾りボタンがありません。")
	for k in _keys():
		var s := BUTTONS.split(k)
		var n := int(ps.buttons[k])
		_front(p.row("%s  ×%d" % [BUTTONS.line(s[0], s[1]), n], "付く所: %s   ほどくと、1個で銀貨%d" % [BUTTONS.by_id(s[0])["slot"], BUTTONS.dust_of(s[1])], [["1個ほどく", func() -> void:
			BUTTONS.untie(ps, k, 1); hub.save("button"); p.refresh()], ["全部ほどく", func() -> void:
			p.confirm("「%s」等級%dを%d個ほどきます。銀貨+%d。" % [BUTTONS.by_id(s[0])["name"], s[1], n, BUTTONS.dust_of(s[1]) * n], "ほどく", func() -> void:
				BUTTONS.untie(ps, k, n); hub.save("button"); p.refresh())]], Color(GRADE_COL[s[1]])), icon(s[0], s[1]))


# ================ 強さの内訳
func breakdown() -> void:
	panel.open("強さの内訳", func(p: CanvasLayer) -> void:
		var s: Dictionary = ps.compute_stats(GameData)
		p.text("攻撃力 %s = %s(レベルと装備) × %s" % [FMT.num(round(float(s["attack"]))), FMT.num(round(float(s["flat_attack"]))), str(snappedf(1.0 + float(s["mods"]["attack_pct"]) / 100.0, 0.01))], 20, HEAD)
		p.text("最大HP %s = %s(レベルと装備) × %s" % [FMT.num(int(s["max_hp"])), FMT.num(round(float(s["flat_hp"]))), str(snappedf(1.0 + float(s["mods"]["max_hp_pct"]) / 100.0, 0.01))], 20, HEAD)
		p.text("同じ種類の%は、全部足してから、1回だけ掛けます。会心率は95%、受けるダメージの減りは65%、攻撃の間隔は0.15秒が限りです。", 16, SUB)
		for x in s["sources"]:
			var ts := PackedStringArray()
			for st in x[1].keys():
				if absf(float(x[1][st])) > 0.001:
					ts.append(BUTTONS.stat_text(String(st), float(x[1][st])))
			if ts.size() > 0:
				p.row(String(x[0]), "、".join(ts))
		if String(ps.advanced) != "":
			var a := JOB.advanced(String(ps.advanced))
			p.row("「%s」の特性" % a["name"], String(a["passive"]))
		var fam: float = hub.familiar_pct(hub.field_id)
		if fam > 0.0:
			p.row("なじみ", "今いる場所の敵へのダメージ +%d%%" % int(fam)))


# ================ 届け出(受付)
func desk(p: CanvasLayer) -> void:
	p.text("いつでも、何度でも、無料で承ります。" if hub.days.rep.line("group_01") == "" else "「%s」" % hub.days.rep.line("group_01"), 16, SUB)
	_desk10(p)
	hub.days.pages.desk(p)


func _desk10(p: CanvasLayer) -> void:
	var rd := REBIRTH.ready(ps, ws)
	p.row("転生と強化  %d回   強化の点 残り%d" % [int(ps.rebirths), REBIRTH.left(ps)], "強化の点は、レベル20を超えると4レベルごとに1点、転生すると3点もらえます。いつでも無料で振り直せます。\n転生は、レベル1から、もう一度始めます。装備や集めた物は残り、ずっと続く強化を3点もらえます。しなくても、すべて遊べます。\n%s" % ("今、転生できます" if rd else "転生の条件: レベル20以上で、難易度%dまで進んだことがある(今 Lv.%d、いちばん高い難易度 %d)" % [REBIRTH.need_depth(ps), int(ps.level), int(ws.d["depth_open"])]), [["見る", rebirth]], HEAD if rd else Color("#fff6e0"))
	var got: bool = ps.adv["got"].has(ps.job)
	var nm := String(JOB.data(String(ps.job))["name"])
	if got:
		p.row("昇格(%s)" % nm, "提出済みです。上級職は、いつでも無料で変えられます。", [["選ぶ", advanced]])
	else:
		var ok: bool = again.quest_count() >= again.quest_need() and int(ps.level) >= int(ps.GROWN)
		p.row("昇格の依頼「職務経歴」(%s)" % nm, "レベル20の%sで、難易度1以上の敵を%d体倒して、提出してください。技が2つ替わる「上級職」を選べます。\n今 %d/%d体" % [nm, again.quest_need(), again.quest_count(), again.quest_need()], [["提出する", func() -> void:
			if again.submit():
				advanced(), ok], ["難易度を選ぶ", func() -> void: hub.deep.pages.depth_page()]], HEAD if ok else Color("#fff6e0"))


func rebirth() -> void:
	panel.open("転生と強化", func(p: CanvasLayer) -> void:
		var d := REBIRTH.data()
		var ready := REBIRTH.ready(ps, ws)
		p.text("「%s」" % d["lines"][int(ps.rebirths) % 3], 18, HEAD)
		p.text("転生した回数 %d   強化の点 残り%d(全部で%d)" % [int(ps.rebirths), REBIRTH.left(ps), REBIRTH.points(ps)], 18)
		p.row("戻る物", "・" + "\n・".join(PackedStringArray(d["resets"])), [], Color("#ffb3a8"))
		p.row("残る物", "・" + "\n・".join(PackedStringArray(d["keeps"])), [], Color("#c7f5d9"))
		p.row("もらえる物", "強化の点 %d点。下の6つに、いつでも無料で振り直せます。" % int(d["points_per_rebirth"]), [["取り直す", func() -> void:
			p.confirm("レベルが%dから1に戻ります。前のレベルまでは、経験値が3倍入ります。装備、素材、集めた物は、そのまま残ります。強化の点を%d点もらえます。" % [int(ps.level), int(d["points_per_rebirth"])], "次へ進む", func() -> void:
				p.confirm("本当に、転生しますか。この操作は、元に戻せません。", "転生する", func() -> void:
					if again.rebirth():
						p.refresh()
						p.note("転生しました。強化の点を振ってください"))), ready]], HEAD)
		if not ready:
			p.text("転生できるのは、レベル20以上で、難易度%dまで進んだ後です(今 Lv.%d、いちばん高い難易度 %d)。" % [REBIRTH.need_depth(ps), int(ps.level), int(ws.d["depth_open"])], 16, SUB)
		p.text("強化", 18, HEAD)
		for b in REBIRTH.boosts():
			var id := String(b["id"])
			var v := int(ps.cores.get(id, 0))
			var mx := "" if b.get("max_points") == null else "/%d" % int(b["max_points"])
			p.row("%s  %d%s点   今 %s" % [b["name"], v, mx, BUTTONS.stat_text(String(b["stat"]), float(b["per_point_pct"]) * v)], "1点で %s" % BUTTONS.stat_text(String(b["stat"]), float(b["per_point_pct"])), [["減らす", func() -> void: _put(id, -1), v > 0], ["足す", func() -> void: _put(id, 1), REBIRTH.left(ps) > 0 and (b.get("max_points") == null or v < int(b["max_points"]))]]))


func _put(id: String, n: int) -> void:
	if REBIRTH.put(ps, id, n):
		main.player.reload_stats()
		hub.save("core")
	panel.refresh()


## 上級職を選ぶ
func advanced() -> void:
	panel.open("上級職", _advanced)


func _advanced(p: CanvasLayer) -> void:
	var nm := String(JOB.data(String(ps.job))["name"])
	p.text("%sの上級職は2つです。技が2つ替わり、特性が1つ増えます。技の樹の節と枝は、替わった技にもそのまま効きます。いつでも無料で変えられます。" % nm, 16, SUB)
	advanced_rows(p)


func advanced_rows(p: CanvasLayer) -> void:
	var got: bool = ps.adv["got"].has(ps.job)
	var nm := String(JOB.data(String(ps.job))["name"])
	if not got:
		p.text("レベル20の%sで、難易度1以上の敵を%d体倒し(今 %d体)、受付の「届け出」で「職務経歴」を出すと、選べます。" % [nm, again.quest_need(), again.quest_count()], 16, HEAD)
	for a in JOB.advanced_list(String(ps.job)):
		var id := String(a["id"])
		var cur: bool = String(ps.advanced) == id
		var ts := PackedStringArray(["戦い方: %s   特性: %s" % [a["style"], a["passive"]]])
		for s in a["skills"]:
			ts.append("・%s(%sの代わり、待ち時間%s秒) %s" % [s["name"], s["replaces"], str(s["cooldown"]).trim_suffix(".0"), s["effect"]])
		p.row("%s%s" % [a["name"], "(今の上級職)" if cur else ""], "\n".join(ts), [["これにする", func() -> void:
			again.set_advanced(id)
			p.refresh()
			p.note("「%s」になりました" % a["name"]), got and not cur]], HEAD if cur else Color("#fff6e0"))
	if String(ps.advanced) != "":
		p.buttons([["元の%sに戻す" % nm, func() -> void:
			again.set_advanced("")
			p.refresh()
			p.note("%sに戻りました" % nm)]])


# ================ 柱の背比べ
func arena() -> void:
	panel.open("闘技場", _arena)


func _arena(p: CanvasLayer) -> void:
	var a: Node2D = again.arena
	var r: int = a.rank()
	if not a.last.is_empty():
		p.text(String(a.last["text"]), 19, HEAD if bool(a.last["won"]) else Color("#f4f1ea"))
	p.text("今 %d位/100人   柱 %d本目   勝った数 %d" % [r, int(a.st()["pillars"]), int(a.st()["wins"])], 22, HEAD)
	p.text("「%s」" % C.dict("arena.json")["lines"][int(a.st()["wins"]) % 3], 16, SUB)
	p.text("勝つと、相手と順位が入れ替わります。負けても順位は下がらず、何も失わず、すぐにまた挑めます。1回は90秒まで。時間が来たら、残り体力の割合が多いほうの勝ちです。回復の技は3度まで。仲間とペットは、壁ぎわで見ています。", 16, SUB)
	var here: bool = hub.town_id == hub.TOWN.MAIN_ID
	if not here:
		p.text("挑むのは、受付の街の「闘技場の柱」の前でできます。", 17, HEAD)
	for q in range(maxi(1, r - 10), r):
		var k: Array = a.kind_of(q)
		var kn := String(JOB.advanced(k[1]).get("name", JOB.data(k[0])["name"]))
		var row: HBoxContainer = p.row("%d位  %s" % [q, a.name_of(a.who_at(q))], "%s   体力 %s  攻撃力 %s" % [kn, FMT.num(a.hp_of(q)), FMT.num(a.attack_of(q))], [["挑む", func() -> void:
			panel.close()
			a.start(q), here and not hub.is_busy()]])
		var id: String = a.who_at(q)
		if not id.is_valid_int():
			LIFE_PAGES._front_icon(row, C.tex("npc_" + id), false, 60.0)
		else:
			var c := Control.new()
			c.custom_minimum_size = Vector2(60, 66)
			c.draw.connect(func() -> void: hub.LOOK.draw(c, Vector2(30, 60), a.look_of(id), "idle", false, 0.24))
			_front(row, c)
	p.text("順位のごほうび(柱1本ごとに、もう一度もらえます)", 18, HEAD)
	for w in C.dict("arena.json")["rewards"]:
		var got: bool = a.st()["got"].has(str(int(w["rank"])))
		p.text("%s %d位: %s" % ["✓" if got else "・", int(w["rank"]), String(w["what"]).replace("(41個目。集める数には入れない)", "")], 16, SUB if got else Color("#f4f1ea"))


# ================ 献立会議
func council() -> void:
	panel.open("陣取り", _council)


func _council(p: CanvasLayer) -> void:
	var k: Node2D = again.council
	var d := C.dict("factions.json")
	k.plots()
	p.text("世界の献立を、朝食、昼食、夕食のどれにするかを、3つの会が土地で決めています。好きな会に入れて、いつでも無料で変えられます。入らなくてもかまいません。", 16, SUB)
	var cn: Array = k.counts()
	for i in range(3):
		var f: Dictionary = d["factions"][i]
		var on: bool = k.side() == i
		var row: HBoxContainer = p.row("%s  %d区画%s" % [f["name"], cn[i], "(入っています)" if on else ""], "「%s」\n目印は、%s" % [f["words"], f["cloth"]], [["抜ける" if on else "入る", func() -> void:
			k.join(-1 if on else i)
			p.refresh()]], HEAD if on else Color("#fff6e0"))
		var c := Control.new()
		c.custom_minimum_size = Vector2(76, 48)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		c.draw.connect(func() -> void: k.draw_cloth(c, Rect2(2, 2, 72, 44), i))
		_front(row, c)
	if k.side() >= 0:
		p.text("あと%d区画で「献立決定」です(見つけた%d区画の3分の2 = %d)" % [maxi(0, k.need() - cn[k.side()]), k.total(), k.need()] if not bool(k.st()["goal"]) else "「献立決定」しました。", 19, HEAD)
		p.text("ほかの会の布がある区画で、敵を30体倒すと卓が出ます。卓を60秒守り、3人組を倒すと、布が替わります。遊んでいる時間10分ごとに、どこかの1区画が動きます。遊んでいない間は、動きません。自分の会の土地では、素材が10%多くなります。", 16, SUB)
		if bool(k.st()["goal"]):
			p.buttons([["区画を分け直す", func() -> void:
				p.confirm("区画を、3つの会に同じ数ずつ分け直します。もらった物は残ります。分け直さずに、このまま遊ぶこともできます。", "分け直す", func() -> void:
					k.share_again()
					p.refresh()), true, "#ffd34d"]])
		_council_map(p, k)


func _council_map(p: CanvasLayer, k: Node2D) -> void:
	p.text("今いる所のまわり(1マスが1区画。黄色い枠が、今いる所)", 18, HEAD)
	var c := Control.new()
	c.custom_minimum_size = Vector2(700, 330)
	c.draw.connect(func() -> void:
		var cell: float = k.cfg("cell_px", 4096.0)
		var wp: Vector2 = main.get_player_world_pos()
		var q := Vector2i(int(floorf(wp.x / cell)), int(floorf(wp.y / cell)))
		for y in range(-3, 4):
			for x in range(-7, 8):
				var at := (Vector2(q.x + x, q.y + y) + Vector2(0.5, 0.5)) * cell
				var r := Rect2(Vector2(8.0 + float(x + 7) * 46.0, 4.0 + float(y + 3) * 46.0), Vector2(43, 43))
				var key := "%d_%d" % [q.x + x, q.y + y]
				var o: int = k.owner_of(String(main.layout.sample_field(at)["primary"]), k.plot_at(at)) if ws.d["cells"].has(key) or (absi(x) <= 1 and absi(y) <= 1) else -1
				if o >= 0:
					k.draw_cloth(c, r, o)
				else:
					c.draw_rect(r, Color("#2a2436"))
				if x == 0 and y == 0:
					c.draw_rect(r.grow(1), Color("#ffd34d"), false, 4.0))
	p.add(c)
	for f in k.plots().keys():
		var n := [0, 0, 0]
		for v in k.st()["plots"][f]:
			n[int(v)] += 1
		p.text("%s   朝食会 %d  昼食会 %d  夕食会 %d" % [GameData.get_field_name(f), n[0], n[1], n[2]], 16)
