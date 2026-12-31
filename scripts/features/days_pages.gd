extends RefCounted
## 段階11の画面。評判、花壇、宝の地図、続柄の届け出、留守番。

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const REP := preload("res://scripts/features/reputation.gd")
const GARDEN := preload("res://scripts/features/garden.gd")
const MAPS := preload("res://scripts/features/treasure.gd")
const TIES := preload("res://scripts/features/ties.gd")
const LIFE_PAGES := preload("res://scripts/features/life_pages.gd")
const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")
const PLAIN := Color("#fff6e0")

var days: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var panel: CanvasLayer
var _bed: int = 0
var _map: int = 0
var _mtab: int = 0


func _init(p_days: Node2D) -> void:
	days = p_days
	hub = days.hub
	main = hub.main
	ws = hub.ws
	ps = days.ps
	panel = hub.panel


static func _icon(r: HBoxContainer, tex: String, sz: float = 60.0) -> void:
	LIFE_PAGES._front_icon(r, C.tex(tex), false, sz)


# ================ 受付の「届け出」に足す行
func desk(p: CanvasLayer) -> void:
	if not days.on():
		return
	var tie: String = days.ties.who()
	_icon(p.row("続柄の届け出", "いまの届け出: %s(%s)" % [TIES.name_of(tie), ws.d["tie"]["kind"]] if tie != "" else "絆が5になった住人を1人、相棒か結婚で届け出られます。しなくても、すべて遊べます。", [["見る", ties]]), "ui_letter")
	_icon(p.row("6つの集まりの評判", "依頼、家具作り、売り買い、釣り、演奏、仕立てで上がります。余ったほこりの寄付も承ります。", [["見る", reputation]]), "ui_rep")
	var tk := int(ws.d["rep"]["tickets"])
	_icon(p.row("花壇の種%s" % ("  (%dつ選べます)" % tk if tk > 0 else ""), "種は、野で採集すると時々まじっています。どれかの評判が2段になると、ここでもお渡しします。", [["選ぶ", seed_desk]]), "ui_garden")
	var st: Dictionary = ws.d["idle"]
	var on := bool(hub.SETTINGS.fetch("idle"))
	p.row("寝台の留守番  %s" % ("入" if on else "切"), "アプリを閉じている間、寝台が少しだけ狩りをします。8時間分まで。もらえるのは経験値とほこりだけで、普通に狩る速さの3%%です。報告を受け取った回数 %d" % int(st["got"]), [["切る" if on else "入れる", func() -> void: hub.SETTINGS.store("idle", not on); p.refresh()]])


# ================ 評判
func reputation() -> void:
	panel.open("6つの集まりの評判", _reputation)


func _reputation(p: CanvasLayer) -> void:
	p.text("評判は上がるだけで、下がりません。1つを上げても、ほかは減りません。ほこり10の寄付で1点です。今のほこり %d" % int(ps.dust), 16, SUB)
	for g in REP.groups():
		var id := String(g["id"])
		var i := REP.info(id)
		var lv: int = days.rep.level(id)
		var sub := "上げ方: %s\n" % i["how"]
		if days.rep.line(id) != "":
			sub = "「%s」\n%s" % [days.rep.line(id), sub]
		sub += "次: %s" % _next(id, lv)
		var bs := [["寄付する", func() -> void: _donate(id), int(ps.dust) >= 10]]
		if days.rep.map_ready(id):
			bs.append(["地図をもらう", func() -> void:
				var s: String = days.rep.take_map(id)
				p.refresh()
				p.note(s)])
		if lv >= 5:
			bs.append(["部屋に入る", func() -> void:
				panel.close()
				if not days.rep.enter_room(id):
					main.hud.show_toast("今は、入れません", Color("#d8ccb4"), 2.0)])
		var r: HBoxContainer = p.row("%s  %d段  %d点(あと%d点)" % [g["name"], lv, days.rep.points(id), days.rep.to_next(id)], sub, bs, HEAD if lv >= 5 else PLAIN)
		_icon(r, String(i["decor_id"]))


static func _next(id: String, lv: int) -> String:
	var i := REP.info(id)
	return ["挨拶が変わる", "花壇の種を2つ選べる。百貨店の品が増える", "宝の地図を、毎回1枚もらえる", "飾り「%s」と、たすき" % i["decor"], "呼び名「%s」と、専用の部屋「%s」" % [i["title"], i["room"]], "1000点ごとに、等級3のボタン1個"][lv]


func _donate(id: String) -> void:
	panel.open("寄付", func(p: CanvasLayer) -> void:
		p.text("%sへ、余ったほこりを寄付します。10で1点。今のほこり %d" % [REP.data(id)["name"], int(ps.dust)], 18, HEAD)
		var bs := []
		for n in [100, 1000, int(ps.dust) / 10 * 10]:
			bs.append(["%d寄付する" % n, func() -> void:
				var k: int = n
				p.confirm("ほこり%dを寄付します。評判が%d点上がります。" % [k, k / 10], "寄付する", func() -> void:
					var got: int = days.rep.donate(id, k)
					AudioManager.play_sfx("quest_done", 0.0)
					p.refresh()
					p.note("%d点上がりました" % got)), int(ps.dust) >= n and n > 0])
		p.buttons(bs)
		p.buttons([["評判に戻る", reputation]]))


# ================ 花壇
func seed_desk() -> void:
	panel.open("花壇の種", func(p: CanvasLayer) -> void:
		var tk := int(ws.d["rep"]["tickets"])
		var open: bool = REP.groups().any(func(g: Dictionary) -> bool: return days.rep.level(String(g["id"])) >= 2)
		var cost := int(REP.cfg()["seed_dust"])
		p.text("無料で選べる数 %d。使い切った後は、ほこり%dで1つです。今のほこり %d" % [tk, cost, int(ps.dust)] if open else "どれかの集まりの評判が2段になると、ここで種を選べます。野で採集すると、5%で、その場所の種がまじっています。", 16, SUB)
		var f: Array = days.fields()
		for c in GARDEN.crops():
			var been := f.has(String(c["field"]))
			_icon(p.row("%s  持っている数 %d" % [c["name"], days.garden.seeds(String(c["id"]))], _crop_text(c) if been else "まだ行っていない場所の種です", [["もらう" if tk > 0 else "ほこり%d" % cost, func() -> void:
				if int(ws.d["rep"]["tickets"]) > 0:
					ws.d["rep"]["tickets"] = int(ws.d["rep"]["tickets"]) - 1
				else:
					ps.dust -= cost
					ps.state_changed.emit()
				days.garden.add_seed(String(c["id"]))
				hub.save("seed")
				p.refresh()
				p.note("「%s」をお渡しします" % c["name"]), open and been and (tk > 0 or int(ps.dust) >= cost)]]), String(c["id"])))


static func _crop_text(c: Dictionary) -> String:
	var a := PackedStringArray()
	for h in c["harvest"]:
		a.append("%s×%d" % [h["name"], int(h["count"])])
	var m := int(c["minutes"])
	return "%sで実る  %s、25%%で%s" % ["%d分" % m if m < 60 else ("%d時間" % (m / 60) if m % 60 == 0 else "%d時間%d分" % [m / 60, m % 60]), "、".join(a), c["rare"]["name"]]


## メニューから: 8台の様子を見る。植えるのは家で
func garden() -> void:
	panel.open("花壇", func(p: CanvasLayer) -> void:
		days.garden.update()
		p.text("自分の家の寝台8台に、種を植えます。アプリを閉じている間も育ちます。枯れません。実ったまま、いつまでも待ちます。", 16, SUB)
		for i in range(ws.d["garden"]["beds"].size()):
			var b: Dictionary = days.garden.bed(i)
			var c: Dictionary = GARDEN.crop(String(b.get("id", "")))
			_icon(p.row("%d台目  %s" % [i + 1, c.get("name", "空いています")], days.bed_text(i) if b.has("id") else "", [], HEAD if days.garden.ripe(i) else PLAIN), String(c.get("id", "planter")), 44.0)
		p.text("家は、受付の街の右側の「自分の家」です。花壇は、部屋の手前に並んでいます。", 16, SUB))


func bed(i: int) -> void:
	_bed = i
	if not days.on():
		hub.dialogue.open("花壇", "planter", ["(花壇が1つ、空いている)", "土はございます。種は、まだ話し合い中です。"])
		return
	if not ws.d["told"].has("first_seed"):
		ws.d["told"]["first_seed"] = true
		days.garden.add_seed("seed_parlor")
		hub.save("seed")
	panel.open("花壇", _build_bed)


func _build_bed(p: CanvasLayer) -> void:
	var g: RefCounted = days.garden
	g.update()
	p.text("%d台目" % (_bed + 1), 20, HEAD)
	var b: Dictionary = g.bed(_bed)
	if b.has("id"):
		var c := GARDEN.crop(String(b["id"]))
		var bs := []
		if g.ripe(_bed):
			bs.append(["収穫する", func() -> void: _harvest(p, [_bed])])
		else:
			bs.append(["水をやる", _water.bind(p), not bool(b["wet"])])
		_icon(p.row("%s  %s" % [c["name"], days.bed_text(_bed)], _crop_text(c) + ("" if g.ripe(_bed) else "\n" + ("水は、やりました" if bool(b["wet"]) else "水は、1回だけ。やらなくても育ちます")), bs, HEAD), String(c["id"]))
	else:
		p.text("植える種を選んでください。どれも、閉じている間も育ち、枯れません。", 16, SUB)
		var any := false
		for c in GARDEN.crops():
			var id := String(c["id"])
			if g.seeds(id) <= 0:
				continue
			any = true
			_icon(p.row("%s  ×%d" % [c["name"], g.seeds(id)], _crop_text(c), [["植える", _plant.bind(p, id)], ["空きに全部", _plant_all.bind(p, id), g.seeds(id) > 1]]), id)
		if not any:
			p.text("種がありません。野で採集すると、時々まじっています。受付の「届け出」でも、評判が2段になると選べます。")
	if g.ripe_count() > 1:
		p.buttons([["実った物を全部収穫する(%d台)" % g.ripe_count(), func() -> void: _harvest(p, range(ws.d["garden"]["beds"].size()))]])


func _water(p: CanvasLayer) -> void:
	if days.garden.water(_bed):
		AudioManager.play_sfx("drink", 0.0)
		hub.save("garden")
		p.refresh()
		p.note("残り時間が、2割短くなりました")


func _plant(p: CanvasLayer, id: String) -> void:
	if days.garden.plant(_bed, id):
		AudioManager.play_sfx("pickup", 0.0)
		hub.save("garden")
		p.refresh()
		p.note("毛布をかけました")


func _plant_all(p: CanvasLayer, id: String) -> void:
	var n := 0
	for k in range(ws.d["garden"]["beds"].size()):
		n += int(days.garden.plant(k, id))
	hub.save("garden")
	p.refresh()
	p.note("%d台に植えました" % n)


func _harvest(p: CanvasLayer, beds: Array) -> void:
	var sum := {}
	for i in beds:
		for x in days.garden.harvest(int(i)):
			sum[x[0]] = int(sum.get(x[0], 0)) + int(x[1])
	if sum.is_empty():
		return
	AudioManager.play_sfx("quest_done", 0.0)
	hub.life._check_recipes()
	hub.save("garden")
	var a := PackedStringArray()
	for k in sum.keys():
		a.append("%s+%d" % [k, sum[k]])
	p.refresh()
	p.note("収穫しました。%s。種も戻りました" % "、".join(a))


# ================ 宝の地図
func maps() -> void:
	panel.open("宝の地図", _maps)


func _maps(p: CanvasLayer) -> void:
	p.tabs(["持っている地図 %d/%d" % [days.maps.held().size(), int(MAPS.cfg()["max"])], "特別な宝 %d/12" % ws.d["maps"]["got"].size()], _mtab, func(i: int) -> void: _mtab = i)
	if _mtab == 1:
		p.text("地図を12枚掘るごとに、まだ持っていない宝が1つ、必ず入っています。掘った数 %d。宝は、家に飾れます。" % int(ws.d["maps"]["dug"]), 16, SUB)
		for x in MAPS.treasures():
			var got: bool = ws.d["maps"]["got"].has(String(x["id"]))
			LIFE_PAGES._front_icon(p.row(String(x["name"]) if got else "？？？", String(x["description"]) if got else GameData.get_field_name(String(x["field"])), []), C.tex(String(x["id"])), not got, 60.0)
		return
	var l: Array = days.maps.held()
	if l.is_empty():
		p.text("まだ、地図がありません。敵が時々落とします(0.3%。300体続けて出なければ、次は必ず)。釣りでも2%で見つかります。")
		return
	_map = clampi(_map, 0, l.size() - 1)
	if l.size() > 1:
		var bs := []
		for i in range(l.size()):
			bs.append(["%d %s" % [i + 1, GameData.get_field_name(String(l[i]["field"]))], func() -> void: _map = i; p.refresh(), true, "#ffd34d" if i == _map else "#6d6478"])
		p.buttons(bs)
	var m: Dictionary = l[_map]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add(h)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(440, 380)
	pic.draw.connect(func() -> void: days.maps.paint(pic, m, Vector2(440, 380)))
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 9)
	h.add_child(v)
	var at := MAPS.pos_of(m)
	var tw: String = hub.nearest_town(at)
	v.add_child(PANEL.make_label(GameData.get_field_name(String(m["field"])), 22, HEAD))
	v.add_child(PANEL.make_label("%sから見て、%d時のほう。歩いて%sくらい" % [hub.TOWN.name_of(tw), main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(at - hub.TOWN.spawn_point(tw)), hub.pages._walk_time(at.distance_to(hub.TOWN.spawn_point(tw)))], 17))
	v.add_child(PANEL.make_label("目印: %s" % "、".join(PackedStringArray(m["marks"].map(func(k: Dictionary) -> String: return String(k["name"])))), 17))
	v.add_child(PANEL.make_label("×が宝です。絵の上が12時のほう。並ぶ向きと、場所の名前は、必ず正しく描いてあります。大きさは、1つだけ間違っています。", 16, SUB))
	v.add_child(PANEL.make_label("宝のそばに来ると、頭の明かりがゆっくり暗くなったり明るくなったりして、「ここを掘る」が出ます。", 16, SUB))
	var need: float = float(MAPS.cfg()["hint_sec"]) * (m["shown"].size() + 1) - float(m["sec"])
	if m["shown"].size() < 3:
		v.add_child(PANEL.make_button("手がかりを地図に出す", func() -> void:
			if days.maps.hint(m):
				p.refresh()
				p.note("目印「%s」を、「地図」に水色の印で出しました" % m["marks"][int(m["shown"][-1])]["name"]), 260, 50, days.maps.hint_ready(m)))
		if need > 0.0:
			v.add_child(PANEL.make_label("この場所を、あと%d分探すと使えます" % int(ceil(need / 60.0)), 15, SUB))
	else:
		v.add_child(PANEL.make_label("目印は、3つとも「地図」に水色の印で出ています", 15, SUB))


func dug(r: Dictionary) -> void:
	if r.is_empty():
		return
	AudioManager.play_sfx("quest_done", 0.0)
	var t := "掘り出しました。【%s】%s、%s(等級%d)、ほこり+%d" % [r["gear"]["rarity"], r["gear"]["name"], "、".join(PackedStringArray(r["button"])), int(MAPS.cfg()["button_grade"]), int(r["dust"])]
	if not r["treasure"].is_empty():
		t += "\n特別な宝「%s」  %s" % [r["treasure"]["name"], r["treasure"]["description"]]
	main.hud.show_banner(t, 5.0)


# ================ 続柄
func ties() -> void:
	panel.open("続柄の届け出", _ties)


func _ties(p: CanvasLayer) -> void:
	var T: RefCounted = days.ties
	var cur: String = T.who()
	p.text("絆が5になった住人を1人、相棒か結婚で届け出ます。どちらでも、強さも話の数も同じです。いつでも終えられて、絆も物も減りません。", 16, SUB)
	p.text("届け出ると: 家に相手の部屋ができる。一緒に狩りへ行ける。2人の技を1つ使える(待ち時間60秒)。30分遊ぶごとに、家に置き手紙が届く。", 16, SUB)
	for id in TIES.IDS:
		if not ws.d["met"].has(id):
			_icon(p.row("まだ会っていない人", "受付の街にいます", []), "ui_party")
			continue
		var lv: int = ws.bond_level(id)
		var x := TIES.data(id)
		var on: bool = cur == id
		var bs := []
		if on:
			var other := "結婚" if String(ws.d["tie"]["kind"]) == "相棒" else "相棒"
			bs.append(["%sに変える" % other, func() -> void: T.register(id, other); p.refresh(); p.note("「%s」で承りました" % other)])
			var inp: bool = ws.d["party"].has(id)
			bs.append(["狩りに誘う" if not inp else "仲間から外す", func() -> void: hub.set_party(id, not inp); hub.save("party"); p.refresh()])
			bs.append(["終える", func() -> void:
				p.confirm("%sとの届け出を終えます。絆も、思い出も、物も減りません。また届け出ることもできます。" % x["name"], "終える", func() -> void:
					T.finish()
					panel.close()
					hub.dialogue.open(String(x["name"]), "npc_" + id, [String(TIES.cfg()["bye"][id])]))])
		elif lv >= 5:
			for k in ["相棒", "結婚"]:
				bs.append(["%sで届け出る" % k, func() -> void:
					var ask := "%sを、%sとして届け出ます。いつでも終えられます。" % [x["name"], k]
					if cur != "":
						ask = "%sとの届け出を終えて、%s。絆は、どちらも減りません。" % [TIES.name_of(cur), ask.trim_suffix("。いつでも終えられます。")]
					p.confirm(ask, "届け出る", func() -> void:
						if T.register(id, k):
							panel.close()
							AudioManager.play_sfx("applause", 0.0)
							hub.dialogue.open(String(x["name"]), "npc_" + id, [String(x["promise"])], func() -> void:
								main.hud.show_banner("%sとの「%s」を承りました\n家に部屋ができました。野では「%s」が使えます" % [x["name"], k, T.skill_name()], 5.0)))])
		elif id in hub.PARTY_IDS:
			bs.append(["仲間の画面へ", func() -> void: hub.pages.party()])
		else:
			var g: bool = String(ws.d["tie"]["gift"]) == id
			bs.append(["お土産をやめる" if g else "お土産の相手にする", func() -> void: ws.d["tie"]["gift"] = "" if g else id; hub.save("tie"); p.refresh()])
		var sub := "2人の技「%s」" % String(x["joint_skill"])
		if not on and lv < 5:
			sub += "\n%s" % ("一緒に狩りに行くと、絆が深まります" if id in hub.PARTY_IDS else "話す(時間帯ごとに1回)、頼まれごとを終える、お土産の相手にして敵を倒す、で絆が深まります")
		var steps: Array = C.cfg("companion/bond_points", [0, 40, 140, 360, 800])
		_icon(p.row("%s  絆 %d/5%s" % [x["name"], lv, "  (%s)" % ws.d["tie"]["kind"] if on else (" (次まであと%d)" % (int(steps[lv]) - int(ws.d["bonds"][id])) if lv < 5 else "")], sub, bs, HEAD if on else PLAIN), "npc_" + id)


func mail() -> void:
	var l: Array = days.ties.read_letter()
	if l.is_empty():
		hub.dialogue.open("置き手紙", "home_letter", ["(今は、届いていない)"])
		return
	hub.dialogue.open("%sの置き手紙" % TIES.name_of(l[0]), "home_letter", ["「%s」" % l[1]], func() -> void:
		if ws.d["tie"]["mail"].size() > 0:
			mail()
		elif hub.deep.home.active():
			hub.deep.home._build())


# ================ お知らせ
## 留守番の報告と、新しく増えたことの案内。ほかの話が出ていない時に、1つずつ
func greet() -> bool:
	if not days.last_report.is_empty():
		var r: Dictionary = days.last_report
		days.last_report = {}
		hub.dialogue.open("受付係", "receptionist", [String(r["line"]), "お留守のあいだの分: ほこり+%d%s" % [int(r["dust"]), "、経験値+%d" % int(r["exp"]) if int(r["exp"]) > 0 else ""]])
		return true
	if days.on() and not ws.d["told"].has("stage11") and float(ws.d["play_seconds"]) > 600.0 and ws.d["story"].has("chapter1"):
		ws.d["told"]["stage11"] = true
		news()
		return true
	return false


func news() -> void:
	panel.open("新しく増えたこと", func(p: CanvasLayer) -> void:
		p.text("どれも、しなくても困りません。気になった物からどうぞ。あとから「メニュー」でいつでも開けます。", 17, SUB)
		var A: RefCounted = hub.again.pages
		for x in [
			["button", "ボタン", "敵が落とすボタンを、装備の穴に縫い付けて強くします", func() -> void: A.buttons()],
			["pillar", "柱の背比べ", "街の住人たちと、1対1で戦って順位を上げます", func() -> void: A.arena()],
			["menu10", "献立会議", "3つの会の1つに入り、野の土地を取り合います", func() -> void: A.council()],
			["rep", "評判、番号札の取り直し、上級職、続柄", "受付の「届け出」にまとまっています", func() -> void: hub.pages.reception(7)],
			["dig", "宝の地図", "敵や釣りで手に入る絵を頼りに、宝を掘ります", maps],
			["garden", "花壇と、寝台の留守番", "家で種を育てます。閉じている間も育ち、少しだけ経験値も入ります", garden]]:
			_icon(p.row(String(x[1]), String(x[2]), [["見る", x[3]]]), "ui_" + String(x[0])))
