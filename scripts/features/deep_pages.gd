extends RefCounted
## 段階8の画面。深さ、職業、主と珍しい敵、鍵、市場の売り場、言葉、札遊び、自分の家。

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const JOB := preload("res://scripts/systems/job.gd")
const KIT := preload("res://scripts/systems/kit.gd")
const WORDS := preload("res://scripts/systems/words.gd")
const CARDS := preload("res://scripts/features/cards.gd")
const BENCH := preload("res://scripts/systems/workbench.gd")
const LOOT := preload("res://scripts/systems/loot_roller.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const LIFE_PAGES := preload("res://scripts/features/life_pages.gd")
const FMT := preload("res://scripts/systems/fmt.gd")
const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")

var deep: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var panel: CanvasLayer
var _big: int = 0
var _kit: int = 0
var _sell: int = 0
var _floor: int = 0
var _peek: Dictionary = {}


func _init(p_deep: Node2D) -> void:
	deep = p_deep
	hub = deep.hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	panel = hub.panel


# ================ 深さ
func depth_page() -> void:
	panel.open("深さ", func(p: CanvasLayer) -> void:
		if not DEPTH.unlocked(ps):
			p.text("レベル%dになると、選べるようになります。敵も、手に入る装備も、1段ずつ強くなります。" % int(ps.max_level))
			return
		var cur: int = DEPTH.current(ws, ps)
		var deepest: int = DEPTH.deepest(ws)
		p.text("今の深さ %d   いちばん深い所 %d" % [cur, deepest], 22, HEAD)
		p.text("1段ごとに、敵の体力+%d%%、敵の攻撃力+%d%%、落ちる装備の性能+%d%%。どれも掛け算で増えます。いつでも下げられ、下げても、何も失いません。いちばん深い所で%d体倒すと、次の段が開きます。" % [int(DEPTH.cfg("enemy_hp_pct", 18)), int(DEPTH.cfg("enemy_attack_pct", 8)), int(DEPTH.cfg("gear_pct", 10)), DEPTH.need()], 16, SUB)
		p.text("次の段まで あと%d体" % (DEPTH.need() - int(ws.d["depth_kills"])), 17)
		p.buttons([["0に戻す", func() -> void: _set_depth(0), cur > 0], ["1段下げる", func() -> void: _set_depth(cur - 1), cur > 0], ["1段上げる", func() -> void: _set_depth(cur + 1), cur < deepest, "#ffd34d"], ["いちばん深くする", func() -> void: _set_depth(deepest), cur < deepest]])
		var lines := ["深さ%d: 敵の体力 ×%s、攻撃力 ×%s、装備 ×%s" % [cur, _x(DEPTH.hp_k(cur)), _x(DEPTH.attack_k(cur)), _x(DEPTH.gear_k(cur))]]
		if cur < deepest:
			lines.append("深さ%d: 敵の体力 ×%s、攻撃力 ×%s、装備 ×%s" % [cur + 1, _x(DEPTH.hp_k(cur + 1)), _x(DEPTH.attack_k(cur + 1)), _x(DEPTH.gear_k(cur + 1))])
		p.text("\n".join(PackedStringArray(lines)), 17)
		if cur > 0:
			p.text("深さが1以上の間は、どこの敵もレベル%dになります。" % int(ps.max_level), 16, SUB))


static func _x(v: float) -> String:
	return "%.2f" % v if v < 100.0 else FMT.num(v)


func _set_depth(d: int) -> void:
	deep.set_depth(d)
	panel.refresh()
	panel.note("深さを%dにしました" % int(ps.depth))


# ================ 職業
func jobs() -> void:
	panel.open("職業を選ぶ", func(p: CanvasLayer) -> void:
		p.text("いつでも無料で変えられます。レベルと装備はそのまま、技の樹の点は職業ごとに分かれています。武器は、見た目だけが傘や弓に変わります。", 16, SUB)
		for id in JOB.IDS:
			var c := JOB.data(id)
			var on: bool = String(ps.job) == id
			var names := PackedStringArray()
			for i in range(4):
				names.append(String(c["skills"][i]["name"]) if c["skills"][i] is Dictionary else String(c["skills"][i]))
			p.row("%s%s  届く距離 %d" % [c["name"], "(今の職業)" if on else "", int(c["attack_range"])], "%s\n技: %s" % [JOB.cfg(id).get("note", ""), "、".join(names)], [["この職業にする", func() -> void:
				deep.change_job(id)
				p.refresh()
				p.note("「%s」になりました。技の樹の点は、「メニュー」の「技の樹」で振れます" % c["name"]), not on]], HEAD if on else Color("#fff6e0"))
		if C.stage() >= 10:
			p.text("%sの上級職" % JOB.data(String(ps.job))["name"], 18, HEAD)
			hub.again.pages.advanced_rows(p)
		p.row("今の技", "", [["技を入れ替える", func() -> void: kit()]], HEAD)
		for sid in ["skill_01", "skill_02", "skill_03", "skill_04"]:
			var s := JOB.skill(ps, sid)
			p.row("%s  待ち時間%s秒" % [s["name"], str(s["cooldown"]).trim_suffix(".0")], String(s.get("effect", s.get("description", "")))))


# ================ 技の入れ替え
func kit(set_no: int = -1) -> void:
	_kit = KIT.on(ps) if set_no < 0 else set_no
	panel.open("技の入れ替え", _build_kit)


func _build_kit(p: CanvasLayer) -> void:
	p.tabs(["型1", "型2"], _kit, func(i: int) -> void: _kit = i)
	var c: Dictionary = KIT.cfg()
	p.text("2つの型を作っておき、戦いの途中で「型」のボタンで切り替えます。切り替えてから%s秒以内の最初の技は、%d%%強くなります。待ち時間は、しまっている間も進みます。" % [str(c["swap"]["bonus_sec"]), int(round(float(c["swap"]["bonus"]) * 100.0 - 100.0))], 16, SUB)
	for i in range(1, 5):
		var id := String(KIT.data(ps)["sets"][_kit][i - 1])
		var s := KIT.by_id(id) if id != "" else JOB.own_skill(ps, "skill_0%d" % i)
		var row: HBoxContainer = p.row("%s: %s  待ち時間%s秒" % [c["slots"][i - 1], s["name"], str(s["cooldown"]).trim_suffix(".0")], String(s.get("effect", s.get("description", ""))), [["替える", func() -> void: _pick_kit(i)]])
		LIFE_PAGES._front_icon(row, _kit_icon(id, i), false, 60.0)


func _kit_icon(id: String, slot: int) -> Texture2D:
	if id != "":
		return C.tex("kit_" + id)
	var own := JOB.own_icon(ps, "skill_0%d" % slot)
	return C.tex(own if own != "" else ["skill_1_strong", "skill_2_spin", "skill_3_dash", "skill_4_milk"][slot - 1])


func _pick_kit(slot: int) -> void:
	var set_no := _kit
	panel.open("型%dの「%s」を選ぶ" % [set_no + 1, KIT.cfg()["slots"][slot - 1]], func(p: CanvasLayer) -> void:
		var now := String(KIT.data(ps)["sets"][set_no][slot - 1])
		var list := [{"id": ""}]
		list.append_array(KIT.in_slot(slot))
		for x in list:
			var id := String(x["id"])
			var s: Dictionary = x if id != "" else JOB.own_skill(ps, "skill_0%d" % slot)
			var ok: bool = id == "" or KIT.known(ps, id)
			var row: HBoxContainer = p.row("%s%s  待ち時間%s秒" % [s["name"], "(今の技)" if id == now else ("(元の技)" if id == "" else ""), str(s["cooldown"]).trim_suffix(".0")], "%s%s" % [s.get("effect", s.get("description", "")), "\n向いている時: " + String(s["use"]) if id != "" else ""], [["選ぶ", func() -> void:
				deep.put_kit(set_no, slot, id)
				kit(set_no), id != now] if ok else ["Lv.%dで覚えます" % int(x["lv"]), func() -> void: pass, false]], HEAD if id == now else (Color("#fff6e0") if ok else Color("#8d8798")))
			LIFE_PAGES._front_icon(row, _kit_icon(id, slot), false, 60.0))


# ================ 主と珍しい敵
func bigs(tab: int = 0) -> void:
	_big = tab
	panel.open("主と珍しい敵", func(p: CanvasLayer) -> void:
		p.tabs(["フィールドの主", "珍しい敵"], _big, func(i: int) -> void: _big = i)
		var kind: String = ["boss", "rare"][_big]
		p.text("決まった場所に出ます。素材2個と、希少90%・伝説10%の装備が必ず落ちます。倒すと、10分後にまた出ます。" if _big == 0 else "条件が合う間、4分ごとに35%で出ます。攻撃せずに逃げ、しばらくすると帰ります。素材と、希少以上の装備が必ず落ちます。", 16, SUB)
		for id in deep.bigs.list(kind):
			var e: Dictionary = GameData.enemies_by_id[id]
			var n := int(ws.d["kills"].get(id, 0))
			if String(e["field"]) == "inside_out" and not bool(ws.d["hidden_open"]):
				p.row("？？？", "まだ、行けない所にいます", [], Color("#8d8798"))
				continue
			var bs := []
			if kind == "boss":
				bs = [["近くへワープ", func() -> void: panel.close(); main.pause_menu.close_pause(); hub.warp_from_list(deep.bigs.spot(id) + Vector2(0, 760)), not hub.is_busy()]]
			var row: HBoxContainer = p.row("%s(%s)  倒した数 %d" % [e["name"] if n > 0 else "？？？", GameData.get_field_name(String(e["field"])), n], "%s%s" % [deep.bigs.hint_line(id, kind), "\n" + String(e["behavior"]) if n > 0 else ""], bs)
			LIFE_PAGES._front_icon(row, C.tex("en_" + id), n <= 0, 64.0))


# ================ 鍵
func keys() -> void:
	panel.open("合わない鍵", func(p: CanvasLayer) -> void:
		p.text("%d/24本  合った鍵 %d本。主、珍しい敵、迷宮から見つかります。" % [ws.d["keys"].size(), ws.d["keys_opened"].size()], 18, HEAD)
		for k in C.array("keys.json"):
			var id := String(k["id"])
			if not ws.d["keys"].has(id):
				p.row("？？？", "まだ、見つけていません", [], Color("#8d8798"))
				continue
			var done: bool = ws.d["keys_opened"].has(id)
			var where: String = "もう、合いました" if done else ("百貨店の昇降機" if id == "key_20" else hub.way_to(deep.keyhole(id)))
			if not done and String(deep.key_cfg(id)["where"]) == "inside_out" and not bool(ws.d["hidden_open"]):
				where = "まだ、行けない所です"
			var r: HBoxContainer = p.row(String(k["name"]), "%s\n%s" % [k["opens"], where], [], HEAD if done else Color("#fff6e0"))
			LIFE_PAGES._front_icon(r, C.tex("odd_key"), false, 56.0))


# ================ 市場のない百貨店
func enter_market() -> void:
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var items := []
	var tx := ["buy_counter", "shop_shelf", "word_counter", "card_table", "cloud_case", "cloud_door"]
	var fl: Array = C.dict("config/stage8.json").get("market", {}).get("floors", [])
	for i in range(6 if ws.d["keys"].has("key_20") else 5):
		items.append({"key": "mk_%d" % i, "kind": "market", "floor": i, "pos": p + Vector2(-470 + 235 * (i % 5), -90) if i < 5 else p + Vector2(0, 90), "tex": tx[i], "label": "%sへ" % String(fl[i]).get_slice("  ", 1), "size": 150.0, "caption": String(fl[i]).get_slice("  ", 0)})
	hub.life.rooms.enter({"title": "市場のない百貨店(下へ行くほど、空に近づきます)", "size": Vector2(1220, 640), "floor": "ground_inside_1", "wall": "#6f8aa8", "tint": Color("#eef2ff"), "items": items,
		"props": [{"tex": "npc_milk", "pos": p + Vector2(-520, 150), "size": 130.0, "caption": "ミルク先輩(店長代理の代理)"}, {"tex": "indoor_lamp", "pos": p + Vector2(520, 150), "size": 150.0}]})


func price(n: int) -> String:
	return deep.words.price(n)


func floor_page(i: int) -> void:
	var fl: Array = C.dict("config/stage8.json").get("market", {}).get("floors", [])
	_floor = i
	panel.open(String(fl[i]), _build_floor)


func _build_floor(p: CanvasLayer) -> void:
	p.text("お釣り %d" % int(ws.d["coins"]), 20, HEAD)
	match _floor:
		0:
			_buy_back(p)
		1:
			_goods(p, "goods")
		2:
			_words(p)
		3:
			_cards(p)
		4:
			_goods(p, "cloud")
		5:
			_goods(p, "deep")


func _mk() -> Dictionary:
	return C.dict("config/stage8.json").get("market", {})


func _buy_back(p: CanvasLayer) -> void:
	p.tabs(["装備を売る", "素材を売る"], _sell, func(i: int) -> void: _sell = i)
	if _sell == 0:
		p.text("伝説の装備は、売り買いできません。★の付いた物と、着けている物は出ません。", 16, SUB)
		var pr: Dictionary = _mk()["gear_price"]
		var list: Array = ps.inventory.filter(func(x: Dictionary) -> bool: return String(x["rarity"]) != "伝説" and not bool(x.get("is_favorite", false)))
		if list.is_empty():
			p.text("売れる装備がありません。")
			return
		for r in ["普通", "上質", "希少"]:
			var g := list.filter(func(x: Dictionary) -> bool: return String(x["rarity"]) == r)
			if g.is_empty():
				continue
			var sum := int(pr[r]) * g.size()
			p.row("%sの装備 %d個" % [r, g.size()], "1個 %s" % price(int(pr[r])), [["全部売る", func() -> void:
				p.confirm("%sの装備%d個を売ります。お釣り+%d。売った装備は戻りません。" % [r, g.size(), sum], "売る", func() -> void:
					for x in g:
						sell_gear(int(x["uid"]))
					hub.save("market"); p.refresh(); p.note("お釣り+%d" % sum))]], LOOT.get_rarity_color(r))
		for x in list.slice(0, 60):
			var u := int(x["uid"])
			p.row("【%s】%s %s" % [x["rarity"], x["name"], FMT.lv(x)], hub.PAGES._affix_text(x), [["売る %s" % price(int(pr[x["rarity"]])), func() -> void:
				p.confirm("「%s」を売ります。お釣り+%d。" % [x["name"], int(pr[x["rarity"]])], "売る", func() -> void:
					sell_gear(u); hub.save("market"); p.refresh())]], LOOT.get_rarity_color(String(x["rarity"])))
		return
	p.text("お気に入りの素材は出ません。", 16, SUB)
	var mp: Dictionary = _mk()["mat_price"]
	var any := false
	for m in GameData.materials:
		var id := String(m["id"])
		var have: int = ps.get_material_count(id)
		if have <= 0 or ps.is_material_favorite(id):
			continue
		any = true
		var one := int(mp.get(String(m.get("class", "main")), 1))
		var n := mini(have, 10)
		p.row("%s  %d個" % [m["name"], have], "1個 %s" % price(one), [["%d個売る" % n, func() -> void: p.confirm("「%s」%d個を売ります。お釣り+%d。" % [m["name"], n, n * one], "売る", func() -> void:
			if ps.consume_material(id, n):
				deep.add_coins(n * one)
				if hub.days.on():
					hub.days.rep.act("group_03")
				hub.save("market")
			p.refresh())]])
	if not any:
		p.text("売れる素材がありません。")


func sell_gear(uid: int) -> int:
	for i in range(ps.inventory.size()):
		var x: Dictionary = ps.inventory[i]
		if int(x["uid"]) == uid:
			if String(x["rarity"]) == "伝説" or bool(x.get("is_favorite", false)):
				return 0
			ps.inventory.remove_at(i)
			ps.BUTTONS.strip(ps, x)
			var c := int(_mk()["gear_price"][x["rarity"]])
			deep.add_coins(c)
			if hub.days.on():
				hub.days.rep.act("group_03")
			ps.state_changed.emit()
			return c
	return 0


func _goods(p: CanvasLayer, key: String) -> void:
	if key == "cloud":
		p.text("地下五階は、もう雲の中です。床が見えないのは、仕様です。", 16, SUB)
	elif key == "deep":
		p.text("いちばん下の階です。窓の外に、街の底が見えます。", 16, SUB)
	else:
		p.text("お代は、お釣りで承ります。お釣りのお釣りは、ございません。", 16, SUB)
	if key == "goods" and hub.days.on():
		if hub.days.rep.line("group_03") != "":
			p.text("「%s」" % hub.days.rep.line("group_03"), 16, HEAD)
		for x in hub.days.rep.goods():
			var cc := int(x["coins"])
			p.row("%s  (%s)" % [x["name"], hub.days.REP.data(String(x["group"]))["name"]], price(cc), [["買う", func() -> void:
				p.confirm("「%s」を買います。お釣り%dを使います。" % [x["name"], cc], "買う", func() -> void:
					var s: String = hub.days.rep.buy(x)
					p.refresh()
					p.note(s if s != "" else "今は、お渡しできる物がありません", s != "")), int(ws.d["coins"]) >= cc]], HEAD)
	for g in _mk()[key]:
		var c := int(g[2])
		p.row(String(g[1]), price(c), [["買う", func() -> void:
			p.confirm("「%s」を買います。お釣り%dを使います。" % [g[1], c], "買う", func() -> void:
				var got := buy(String(g[0]), c)
				p.refresh()
				p.note(got if got != "" else "今は、お渡しできる物がありません", got != "")), int(ws.d["coins"]) >= c]])


## 買う。もらった物の説明を返す。渡せる物がなければ空で、お釣りも減らない
func buy(id: String, cost: int) -> String:
	if int(ws.d["coins"]) < cost:
		return ""
	var got := ""
	match id:
		"ticket":
			ws.d["tickets"] = int(ws.d["tickets"]) + 1
			got = "縮尺の切符、1枚です"
		"dust50":
			ps.dust += 50
			got = "ほこりを50、お包みしました"
		"recipe_mat":
			var l := C.array("gathering.json").filter(func(x: Dictionary) -> bool: return String(x["rarity"]) == "普通" and int(x.get("stage", 7)) <= C.stage())
			var x: Dictionary = l[randi() % l.size()]
			hub.life.col.add_gather(x, 3, "parlor")
			got = "袋の中は「%s」3個でした" % x["name"]
		"head":
			var h: Dictionary = hub.life.col.new_head()
			got = "" if h.is_empty() else "頭「%s」です" % h["name"]
		"key":
			var k: Dictionary = deep.new_key()
			got = "" if k.is_empty() else "「%s」です。合うかどうかは、存じません" % k["name"]
		"tool":
			var t: Array = BENCH.recipes().filter(func(r: Dictionary) -> bool: return BENCH.cat(r) == "道具" and hub.life.bench.known(r)[0])
			if t.size() > 0:
				var r: Dictionary = t[randi() % t.size()]
				ws.bump("tools", String(r["id"]))
				got = "「%s」です" % r["name"]
		"weather":
			hub.set_weather(int(ws.d["weather"]) + 1)
			ws.d["weather_t"] = 0.0
			got = "天気が「%s」になりました" % String(C.array("weathers.json")[int(ws.d["weather"])]["name"])
		"part":
			hub.advance_part()
			got = "%sになりました" % hub.part_name()
		"gear", "odd":
			if ps.is_inventory_full():
				return ""
			var it: Dictionary = LOOT.create_gear_item(int(ps.level), "ear", ps, GameData, null, "希少")
			if id == "odd":
				deep.make_odd(it)
			else:
				deep.make_set(it)
			ps.add_gear(it)
			hub.log_gear(it)
			got = "「%s」です" % it["name"]
		"photo":
			got = "何も写っていません。裏に、日付だけあります"
	if got != "":
		if hub.days.on():
			hub.days.rep.act("group_03")
		ws.d["coins"] = int(ws.d["coins"]) - cost
		ps.state_changed.emit()
		hub.save("market")
	return got


# ---------------- 言葉
func _words(p: CanvasLayer) -> void:
	p.text("言葉を売ると、景色からその言葉の物が消えます。同じ値段で、いつでも買い戻せます。敵、戦いの合図、操作のボタンは変わりません。", 16, SUB)
	for w in WORDS.list():
		var id := String(w["id"])
		var c := int(w["price"])
		var sold: bool = deep.words.sold(id)
		p.row("「%s」%s  %s" % [w["name"], "(売りました)" if sold else "", price(c)], String(w["what_disappears"]), [["買い戻す" if sold else "売る", func() -> void:
			p.confirm(("「%s」を、お釣り%dで買い戻します。" if sold else "「%s」を売ります。お釣り+%d。") % [w["name"], c], "買い戻す" if sold else "売る", func() -> void:
				if sold:
					deep.words.buy_back(id)
				else:
					deep.words.sell(id)
					hub.quests.on_event("word", id)
				deep.apply_words()
				hub.save("word")
				p.refresh()), not sold or int(ws.d["coins"]) >= c]], Color("#8d8798") if sold else Color("#fff6e0"))


# ================ 札遊び
func _cards(p: CanvasLayer) -> void:
	var g: RefCounted = deep.cards
	var rec: Dictionary = ws.d["cards"]
	p.text("勝ち %d  負け %d。何も賭けません。" % [int(rec["won"]), int(rec["lost"])], 16, SUB)
	var rl: Array = rec["rules"].keys()
	if g.hands[0].is_empty() and g.over < 0 and g.table[0] == null:
		for t in C.dict("card_game.json")["base_rules"]:
			p.text("・" + String(t), 17)
		_rules_text(p, rl)
		p.buttons([["始める", func() -> void: _peek = {}; g.start(rl); p.refresh(), true, "#ffd34d"], ["規則を全部片付ける", func() -> void: rec["rules"] = {}; hub.save("cards"); p.refresh(), rl.size() > 0]])
		return
	p.text("あなた %d - %d 相手   (%d回目 / 先に出すのは%s)" % [g.won[0], g.won[1], mini(5, g.turn + 1), "あなた" if g.lead == 0 else "相手"], 20, HEAD)
	if g.over >= 0:
		p.text("あなたの勝ちです" if g.over == 0 else "相手の勝ちです", 24, HEAD)
		for l in g.log_lines:
			p.text(l, 16)
		if not bool(rec.get("told", false)):
			rec["told"] = true
			rec["won" if g.over == 0 else "lost"] = int(rec["won" if g.over == 0 else "lost"]) + 1
			hub.quests.on_event("cards", "win" if g.over == 0 else "play")
			hub.save("cards")
		var left: Array = CARDS.all_rules().filter(func(r: Dictionary) -> bool: return not rl.has(r["id"]))
		if g.over == 0 and left.size() > 0:
			p.text("勝った人が、次の規則を1つ足します", 18, HEAD)
			var bs := []
			for r in left.slice(0, 10):
				bs.append([String(r["text"]), func() -> void: _add_rule(String(r["id"])); p.refresh()])
			p.buttons(bs)
			p.buttons([["足さずに終わる", func() -> void: _end_cards(); p.refresh()]])
		else:
			p.buttons([["終わる", func() -> void:
				if g.over == 1 and left.size() > 0:
					var r: Dictionary = left[randi() % left.size()]
					_add_rule(String(r["id"]))
					p.refresh()
					p.note("相手が規則を足しました「%s」" % r["text"])
				else:
					_end_cards()
					p.refresh(), true, "#ffd34d"]])
		return
	p.text("場", 18, HEAD)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	p.add(row)
	row.add_child(_card(g.table[0], "あなた"))
	row.add_child(_card(g.table[1], "相手", g.enemy_shown() == "裏のままの札"))
	if g.floor_card[0] != null:
		row.add_child(PANEL.make_label("床の札: %s / %s" % [CARDS.name_of(g.floor_card[0]), CARDS.name_of(g.floor_card[1])], 16))
	if not _peek.is_empty():
		row.add_child(PANEL.make_label("相手の札を見ました(見たことは、伝えました): %s" % CARDS.name_of(_peek), 16))
	if g.table[0] != null:
		p.buttons([["この札で決める", func() -> void: g.settle(); p.refresh(), true, "#ffd34d"], ["札を引っ込める(1回だけ)", func() -> void: g.undo(); p.refresh(), g.undo_left]])
	else:
		p.text("床に置く札を選んでください" if g.must_floor() else ("出す札を選んでください" + ("。この回は、小さい数が勝ちます" if g.small_next else "")), 18)
		var hand := HBoxContainer.new()
		hand.add_theme_constant_override("separation", 12)
		p.add(hand)
		for i in range(g.hands[0].size()):
			var b := PANEL.make_button("", func() -> void:
				if g.must_floor():
					g.put_floor(i)
				else:
					g.play(i)
				p.refresh(), 100, 140)
			var c := _card(g.hands[0][i], "")
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.position = Vector2(4, 4)
			b.add_child(c)
			hand.add_child(b)
		if g.has("rule_04") and not g.peeked:
			p.buttons([["相手の札を1枚見る", func() -> void: _peek = g.peek(); p.refresh()]])
	_rules_text(p, rl)


func _rules_text(p: CanvasLayer, rl: Array) -> void:
	if rl.size() > 0:
		var ts := PackedStringArray()
		for id in rl:
			ts.append("・" + CARDS.rule_text(String(id)))
		p.text("今の規則\n" + "\n".join(ts), 16, SUB)


func _add_rule(id: String) -> void:
	var out := {}
	for k in CARDS.add_rule(ws.d["cards"]["rules"].keys(), id):
		out[k] = true
	ws.d["cards"]["rules"] = out
	_end_cards()


func _end_cards() -> void:
	deep.cards.hands = [[], []]
	deep.cards.over = -1
	deep.cards.table = [null, null]
	ws.d["cards"].erase("told")
	hub.save("cards")


func _card(c: Variant, who: String, hidden: bool = false) -> Control:
	var x := Control.new()
	x.custom_minimum_size = Vector2(92, 132)
	x.draw.connect(func() -> void:
		var ink := Color("#1d1a26")
		var r := Rect2(0, 0, 92, 132)
		if c == null:
			x.draw_rect(r, Color("#3a3346"))
			x.draw_rect(r, Color("#8d8798"), false, 3.0)
		elif hidden:
			x.draw_rect(r, Color("#6f6796"))
			for i in range(5):
				x.draw_line(Vector2(10, 14 + i * 26), Vector2(82, 14 + i * 26), Color("#fbf7ea"), 3.0)
			x.draw_rect(r, ink, false, 4.0)
		else:
			var col: Color = [Color("#c8505a"), Color("#4f7fb8"), Color("#d9a93a")][int(c["c"])]
			x.draw_rect(r, Color("#fbf7ea"))
			x.draw_rect(Rect2(0, 0, 92, 26), col)
			x.draw_rect(Rect2(0, 106, 92, 26), col)
			x.draw_rect(r, ink, false, 4.0)
			var f := ThemeDB.fallback_font
			x.draw_string(f, Vector2(0, 84), str(int(c["n"])), HORIZONTAL_ALIGNMENT_CENTER, 92, 52, ink)
			x.draw_string(f, Vector2(0, 21), String(CARDS.COLORS[int(c["c"])]), HORIZONTAL_ALIGNMENT_CENTER, 92, 18, Color("#fbf7ea"))
		if who != "":
			x.draw_string(ThemeDB.fallback_font, Vector2(0, 126), who, HORIZONTAL_ALIGNMENT_CENTER, 92, 15, Color("#fbf7ea")))
	return x


# ================ 自分の家
func home_plan() -> void:
	var hm: RefCounted = deep.home
	panel.open("模様替え", func(p: CanvasLayer) -> void:
		p.text("置いた家具 %d/%d。「ここに置く」で、今立っている所に置きます。家具は「アイテム作り」で作れます。" % [hm.h["items"].size(), hm.limit()], 16, SUB)
		if hm.placed("recipe_68"):
			var cols: Array = C.dict("config/stage8.json")["home"]["colors"]
			for k in [["床の色", "floor"], ["壁の色", "wall"]]:
				var bs := []
				for i in range(cols.size()):
					bs.append(["%s%d" % [k[0], i + 1], func() -> void: hm.h[k[1]] = i; hm._build(); p.refresh(), true, cols[i]])
				p.buttons(bs)
		if hm.owned().is_empty():
			p.text("まだ、家具がありません。")
		for id in hm.owned():
			var on: bool = hm.placed(id)
			var r: HBoxContainer = p.row(hm.name_of(id) + ("  (置いてあります)" if on else ""), hm.effect_of(id), [["ここに置く", func() -> void:
				if hm.put_here(id):
					hub.save("home"); panel.close()
				else:
					p.note("もう、置く所がありません", false), on or hm.h["items"].size() < hm.limit()], ["しまう", func() -> void: hm.take_in(id); hub.save("home"); p.refresh(), on]])
			LIFE_PAGES._front_icon(r, C.tex(hm.tex_of(id)), false, 60.0))


func home_door() -> void:
	var hm: RefCounted = deep.home
	panel.open("玄関の行き先", func(p: CanvasLayer) -> void:
		p.text("家の玄関を出た時に、着く所を選びます。", 16, SUB)
		p.row("いつもの街", "家に入った所", [["選ぶ", func() -> void: hm.h["door"] = ""; p.refresh(), String(hm.h["door"]) != ""]])
		for k in ws.d["doors"].keys():
			p.row(String(ws.d["doors"][k]["name"]), "", [["選ぶ", func() -> void: hm.h["door"] = k; hub.save("home"); p.refresh(), String(hm.h["door"]) != k]]))


func savings() -> void:
	var hm: RefCounted = deep.home
	panel.open("一枚足りない貯金箱", func(p: CanvasLayer) -> void:
		var n := int(hm.h["savings"])
		p.text("数えると、%d枚ありました。" % maxi(0, n - 1), 20, HEAD)
		p.text("何度数えても、1枚少なく見えます。出す時は、入れた分が全部出ます。手持ちのお釣り %d" % int(ws.d["coins"]), 16, SUB)
		p.buttons([["10枚入れる", func() -> void: _save_coins(10); p.refresh(), int(ws.d["coins"]) >= 10], ["全部入れる", func() -> void: _save_coins(int(ws.d["coins"])); p.refresh(), int(ws.d["coins"]) > 0], ["全部出す", func() -> void: _save_coins(-n); p.refresh(), n > 0]]))


func _save_coins(n: int) -> void:
	ws.d["coins"] = int(ws.d["coins"]) - n
	deep.home.h["savings"] = int(deep.home.h["savings"]) + n
	hub.save("home")


func fish_shelf() -> void:
	panel.open("魚の本棚", func(p: CanvasLayer) -> void:
		p.text("釣った魚は、背表紙を外に向けて並びます。%d冊。" % ws.d["fish"].size(), 17, HEAD)
		var f := HFlowContainer.new()
		f.add_theme_constant_override("h_separation", 6)
		f.add_theme_constant_override("v_separation", 10)
		p.add(f)
		for x in C.array("fish.json"):
			if not ws.d["fish"].has(x["id"]):
				continue
			var t := TextureRect.new()
			t.texture = C.tex(String(x["id"]))
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.custom_minimum_size = Vector2(74, 74)
			t.tooltip_text = String(x["name"])
			f.add_child(t))
