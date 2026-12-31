extends RefCounted
## 受付、倉庫、鏡、地図などの画面の中身。決まりは各 system に置き、ここでは並べて見せるだけにする。

const C := preload("res://scripts/systems/content.gd")
const CRAFT := preload("res://scripts/systems/craft_system.gd")
const LOOT := preload("res://scripts/systems/loot_roller.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const SETTINGS_PAGE := preload("res://scripts/ui/settings_page.gd")
const OBJECTS := preload("res://scripts/features/world_objects.gd")

const FMT := preload("res://scripts/systems/fmt.gd")
const HEAD := Color("#ffe7a8")
const SUB := Color("#cfc7bb")

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var panel: CanvasLayer
var _tab: int = 0
var _rec_tab: int = 0
var _sort: int = 0
var _query: String = ""
var _side: int = 0
var _fam_field: String = "parlor"
var _pick_uid: int = -1
var _pick_affix: int = 0
var _swap: int = -1


func _init(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	panel = hub.panel


# ================ 受付
var _qtab: int = 0


func reception(tab: int = 0) -> void:
	_tab = tab
	panel.open("受付" if hub.town_id in ["", hub.TOWN.MAIN_ID] else "%sの窓口" % hub.TOWN.name_of(hub.town_id), _build_reception)


func _build_reception(p: CanvasLayer) -> void:
	p.tabs(["依頼", "呼び戻し", "仕立て", "なじみ", "特別な素材", "切符と記録", "役目の交換", "届け出"].slice(0, 8 if C.stage() >= 10 else (7 if C.stage() >= 7 else 6)), _tab, func(i: int) -> void: _tab = i)
	match _tab:
		0:
			_quests(p)
		1:
			_call_back(p)
		2:
			_basting(p)
		3:
			_familiar(p)
		4:
			_special(p)
		5:
			_misc(p)
		6:
			hub.life.pages.swaps(p)
		7:
			hub.again.pages.desk(p)


func _quests(p: CanvasLayer) -> void:
	var q: RefCounted = hub.quests
	p.text("3件まで同時に受けられます(今 %d件)。報告は、どこからでもできます。何度でも受け直せます。" % q.active_count(), 16, SUB)
	var here: String = hub.town_id if hub.town_id != "" else hub.TOWN.MAIN_ID
	var rows: Array = C.array("quests.json").filter(func(r: Dictionary) -> bool: return String(r.get("town", hub.TOWN.MAIN_ID)) == here or q.is_active(String(r["id"])))
	for row in rows:
		var id := String(row["id"])
		var act: bool = q.is_active(id)
		var pr: int = q.progress(row)
		var title := "%s  %s ×%d" % [row["name"], row["target"], q.need(row)]
		var gg: Dictionary = hub.guide.quest_goal(row)
		var sub := "「%s」 銀貨 %d%s" % [row["client_line"], int(row["reward_dust"]), "  報告 %d回" % int(ws.d["quests_done"][id]) if ws.d["quests_done"].has(id) else ""]
		sub += "\n%s%s" % [gg["how"], "(%s)" % hub.guide.way_line(gg) if not bool(gg["ready"]) and hub.guide.way_line(gg) != "" else ""]
		if act:
			title += "  (%d/%d)" % [pr, q.need(row)]
			p.row(title, sub, [["報告する", func() -> void: hub.report_quest(id); p.refresh(), q.can_report(row)], ["やめる", func() -> void: q.abandon(id); p.refresh()]], Color("#ffd870"))
		else:
			p.row(title, sub, [["受ける", func() -> void: q.accept(id); p.refresh(), q.active_count() < int(C.cfg("quest_active_limit", 3))]])


## 依頼と物語の一覧(どこからでも開ける)。何をするか、どこでするかを並べ、選んだ1つを右上で案内する
func quest_list(tab: int = 0) -> void:
	_qtab = tab
	if panel.visible and panel.get("_builder") == _build_list:
		panel.refresh()
	else:
		panel.open("依頼と物語", _build_list)


func _build_list(p: CanvasLayer) -> void:
	p.tabs(["今すること", "話を聞ける人", "街の依頼"], _qtab, func(i: int) -> void: _qtab = i)
	match _qtab:
		0:
			_list_now(p)
		1:
			_list_people(p)
		2:
			_list_towns(p)


## 1件分: すること、進み、場所、ボタン
func _goal_row(p: CanvasLayer, g: Dictionary, extra: Array = []) -> void:
	var G: Node2D = hub.guide
	var key := String(g["key"])
	var on: bool = G.chosen() == key
	var a := PackedStringArray()
	if String(g["how"]) != "":
		a.append(String(g["how"]))
	var way: String = G.way_line(g)
	if way != "":
		a.append("場所: " + way)
	var short: Dictionary = G.shortcut(g)
	var bs := extra.duplicate()
	if not short.is_empty():
		a.append("「%s」へワープすると、残りは歩いて%s" % [short["name"], _walk_time(float(short["d"]))])
		bs.append(["近くへワープ", func() -> void: _go_near(short)])
	bs.append(["案内をやめる" if on else "案内する", func() -> void: _guide_to(p, G.OFF if on else key, g)])
	var head := String(g["title"]) + (" " + String(g["prog"]) if String(g["prog"]) != "" else "")
	p.row("%s%s\n%s" % ["▶ " if on else "", head, g["what"]] if String(g["title"]) != "本編" else "%s%s" % ["▶ " if on else "", String(g["what"]) + ("  " + String(g["prog"]) if String(g["prog"]) != "" else "")], "\n".join(a), bs, Color("#ffd870") if on or bool(g["ready"]) else Color("#fff6e0"))


func _walk_time(d: float) -> String:
	var sec := d / 180.0
	return "%d秒" % maxi(1, int(sec)) if sec < 60.0 else "%d分" % int(round(sec / 60.0))


func _guide_to(p: CanvasLayer, key: String, g: Dictionary) -> void:
	hub.guide.choose(key)
	p.refresh()
	p.note("右上の案内を消しました" if key == hub.guide.OFF else "右上で案内します: %s" % g["what"])


func _go_near(short: Dictionary) -> void:
	if hub.court.running or hub.life.rooms.active() or main.player.is_dead:
		panel.note("今は、扉を呼べません", false)
		return
	panel.close()
	if main.pause_menu.visible:
		main.pause_menu.close_pause()
	hub.warp_from_list(short["pos"])


func _list_now(p: CanvasLayer) -> void:
	p.text("「案内する」を押すと、画面の右上に、行き先の方角と時間が出ます。", 16, SUB)
	p.text("本編", 20, HEAD)
	var m: Dictionary = hub.guide.main_goal()
	if m.is_empty():
		p.text("本編で、今すぐ行く所はありません。好きに過ごして大丈夫です。", 17)
	else:
		_goal_row(p, m)
	var sg: Dictionary = hub.guide.signs_goal()
	if not sg.is_empty():
		_goal_row(p, sg)
	var tl: Array = hub.tales.open_list()
	if tl.size() > 0:
		p.text("住人の過去の話  %d件" % tl.size(), 20, HEAD)
	for c in tl:
		_goal_row(p, hub.tales.goal_of(String(c["id"])))
	var act: Array = hub.book.active()
	p.text("受けている話  %d件" % act.size(), 20, HEAD)
	if act.is_empty():
		p.text("ありません。上の「話を聞ける人」から探せます。", 16, SUB)
	for s in act:
		_goal_row(p, hub.guide.side_goal(s))
	var q: RefCounted = hub.quests
	p.text("受けている依頼  %d/%d件" % [q.active_count(), int(C.cfg("quest_active_limit", 3))], 20, HEAD)
	if q.active_count() == 0:
		p.text("ありません。上の「街の依頼」から探せます。", 16, SUB)
	for row in C.array("quests.json"):
		var id := String(row["id"])
		if q.is_active(id):
			var g: Dictionary = hub.guide.quest_goal(row)
			_goal_row(p, g, [["報告する", func() -> void: hub.report_quest(id); p.refresh()]] if bool(g["ready"]) else [])
	var ds: Array = ws.d["daily"]["active"]
	if ds.size() > 0:
		p.text("本日の依頼  %d件" % ds.size(), 20, HEAD)
	for i in range(ds.size()):
		var g2: Dictionary = hub.guide.daily_goal(ds[i])
		_goal_row(p, g2, [["報告する", func() -> void:
			var it: Dictionary = hub.report_daily(i)
			p.refresh()
			p.note("持ち物がいっぱいです。空けてから、もう一度押してください" if it.is_empty() else "%s を受け取りました" % it["name"], not it.is_empty())]] if bool(g2["ready"]) else [])


## まだ受けていない話。今のレベルに近いものから
func _list_people(p: CanvasLayer) -> void:
	if not ws.d["story"].has("chapter1"):
		p.text("先に、受付の街の受付係に話してください。", 17)
		return
	p.text("頭の上に「話」の札が出ている人です。話しかけて「話を聞く」を選ぶと、受けられます。期限はなく、いくつでも受けられます。", 16, SUB)
	var list: Array = hub.book.stories().filter(func(s: Dictionary) -> bool: return not hub.book.finished(s) and not hub.book.is_on(s) and String(hub.book.story_of(String(s["giver"])).get("id", "")) == String(s["id"]))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) < int(b["level"]))
	if list.is_empty():
		p.text("今、新しく聞ける話はありません。", 17)
	for s in list:
		var g: Dictionary = hub.guide.side_goal(s).duplicate()
		g["title"] = "「%s」  %s  目安 Lv.%d" % [s["title"], "つづき 第%d話" % (int(hub.book.state(String(s["id"]))["ep"]) + 1) if hub.book.started(String(s["id"])) else "はじめから", int(s["level"])]
		_goal_row(p, g)


## 街ごとの依頼。受けるのは、その街の窓口
func _list_towns(p: CanvasLayer) -> void:
	p.text("依頼は、それぞれの街の窓口で受けます。同時に%d件まで。報告は、どこからでもできます。" % int(C.cfg("quest_active_limit", 3)), 16, SUB)
	var ids: Array = [hub.TOWN.MAIN_ID]
	for tw in hub.TOWN.list():
		ids.append(String(tw["id"]))
	for id in ids:
		var ls := PackedStringArray()
		for r in C.array("quests.json"):
			if String(r.get("town", hub.TOWN.MAIN_ID)) == id:
				ls.append("「%s」%s ×%d%s" % [r["name"], r["target"], int(r["count"]), "(受けています)" if hub.quests.is_active(String(r["id"])) else ""])
		var g: Dictionary = hub.guide._goal("town:" + id, "街", hub.TOWN.name_of(id), "、".join(ls), "", hub.TOWN.spawn_point(id))
		if hub.town_id == id:
			p.row("%s(今いる街)\n%s" % [g["title"], g["what"]], "", [["窓口を開く", func() -> void: _open_desk()]])
		else:
			_goal_row(p, g)


func _open_desk() -> void:
	if ws.d["story"].has("chapter1"):
		reception(0)
	else:
		panel.note("先に、受付係に話してください", false)


# ================ 呼び戻し
func call_back_list() -> Array:
	var out: Array = []
	for m in GameData.materials:
		var e: Dictionary = GameData.enemies_by_id.get(String(m.get("enemy", "")), {})
		if e.is_empty() or String(e["id"]) == "special_02" or int(e.get("stage", 99)) > C.stage():
			continue
		if String(e["class"]) == "main" or String(e["id"]) == "special_01":
			out.append([m, e])
	return out


func _call_back(p: CanvasLayer) -> void:
	p.text("素材を返すと、落とした敵が時間帯に関係なく出ます。呼び戻した敵は素材を落としません。群れを呼び戻すと、上質以上の装備が必ず1個出ます。街を出てから、近くに現れます。", 16, SUB)
	var any := false
	for pair in call_back_list():
		var m: Dictionary = pair[0]
		var e: Dictionary = pair[1]
		var have: int = ps.get_material_count(String(m["id"]))
		if have <= 0:
			continue
		any = true
		var need := int(C.num("call_back/main_need", 20)) if String(e["class"]) == "main" else int(C.num("call_back/rare_need", 3))
		var what := "群れ%d" % int(C.num("call_back/main_groups", 3)) if String(e["class"]) == "main" else "1体"
		p.row("%s ×%d → %sの%s" % [m["name"], need, e["name"], what], "今 %d個" % have, [["呼び戻す", func() -> void:
			p.confirm("「%s」を%d個返して、%sを呼び戻します。" % [m["name"], need, e["name"]], "呼び戻す", func() -> void:
				if hub.call_back(e, String(m["id"]), need):
					p.note("承りました。街の外で、お待ちしております")), have >= need]])
	if not any:
		p.text("返せる素材がありません。")


# ================ 仮縫い
func _basting(p: CanvasLayer) -> void:
	p.text("できているフィールドの装備を、素材で仕立てます。作った装備のレベルは、今のレベルです。", 16, SUB)
	for r in CRAFT.get_tailoring_recipes(GameData, C.stage()):
		var ings: Array = CRAFT.get_basting_ingredients(r)
		var parts := PackedStringArray()
		for i in ings:
			parts.append("%s %d/%d" % [i["name"], ps.get_material_count(String(i["id"])), int(i["count"])])
		var ok: bool = CRAFT.has_ingredients(ings, ps) and not ps.is_inventory_full()
		p.row("%s(%s)" % [r["name"], r.get("slot", "")], "%s  %s" % [GameData.get_field_name(String(r["field"])), "、".join(parts)], [["作る", func() -> void:
			p.confirm("「%s」を作ります。\n使う素材: %s" % [r["name"], "、".join(parts)], "作る", func() -> void:
				var res: Dictionary = CRAFT.craft_basting(String(r["id"]), ps, GameData)
				if bool(res.get("ok", false)):
					AudioManager.play_sfx("level_up", 0.02)
					hub.on_sewn()
					p.note("「%s」ができました。持ち物に入れました" % r["name"])
				else:
					p.note("作れませんでした", false)), ok]])


	_sewing(p)


## 本縫いと仕上げ。仕立てた装備を、同じまま育てる
func _sewing(p: CanvasLayer) -> void:
	var list: Array = []
	for s in ps.equipment.values():
		if s is Dictionary and not s.is_empty() and String(s.get("tailor_id", "")) != "":
			list.append(s)
	for it in ps.inventory:
		if String(it.get("tailor_id", "")) != "":
			list.append(it)
	if C.stage() < 7 or list.is_empty():
		return
	p.text("仕立てた装備を縫い進める", 20, HEAD)
	p.text("本縫いまで終えた装備は、同じフィールドの物を2つ、3つとそろえると、効果が働きます。", 16, SUB)
	for it in list:
		var uid := int(it["uid"])
		var st := CRAFT.next_step(it, GameData, C.stage())
		var done: String = ["仮縫い", "本縫い", "仕上げ"][clampi(int(it.get("tailor_step", 1)) - 1, 0, 2)]
		if st.is_empty():
			p.row("%s(%sまで済み)" % [it["name"], done], set_text(it), [], Color("#c7f5d9"))
			continue
		var parts := PackedStringArray()
		for i in st["ingredients"]:
			parts.append("%s %d/%d" % [i["name"], ps.get_material_count(String(i["id"])), int(i["count"])])
		p.row("%s → %s" % [it["name"], st["name"]], "%s\n%s\n%s" % [st["result"], "、".join(parts), set_text(it)], [["%sをする" % st["name"], func() -> void:
			p.confirm("「%s」の%sをします。必ず成功します。\n使う素材: %s" % [it["name"], st["name"], "、".join(parts)], "縫う", func() -> void:
				if bool(CRAFT.sew_next(uid, ps, GameData, C.stage())["ok"]):
					AudioManager.play_sfx("stitch", 0.0)
					hub.on_sewn()
					hub.save("sew")
					p.note("「%s」の%sが終わりました" % [it["name"], st["name"]])), CRAFT.has_ingredients(st["ingredients"], ps)]])


## そろえた時の効果
static func set_text(it: Dictionary) -> String:
	if it.has("odd_id"):
		var o: Dictionary = C.by_id("odd_gear.json", String(it["odd_id"]))
		return "かたよった装備  良い所: %s\n欠点: %s" % [o.get("strong", ""), o.get("weak", "")]
	if it.has("set_id"):
		var x: Dictionary = C.by_id("sets.json", String(it["set_id"]))
		return "「%s」 2つで %s / 3つで %s" % [x.get("name", ""), x.get("two_pieces", ""), x.get("three_pieces", "")]
	for s in GameData.tailoring_data.get("sets", []):
		if String(s.get("field", "")) == String(it.get("field_id", "")):
			return "「%s」 2つで %s / 3つで %s" % [s["name"], s["two_pieces"], s["three_pieces"]]
	return ""


# ================ なじみ
func _familiar(p: CanvasLayer) -> void:
	p.text("余った素材を預けると、そのフィールドの敵に強くなります。1段ごとにダメージ+%d%%、%d段まで。その先は、1段ごとに希少以上の装備を1個もらえます。" % [int(C.num("familiar/damage_pct_per_level", 1)), int(C.num("familiar/damage_max_level", 50))], 16, SUB)
	var bs := []
	for fid in GameData.get_active_field_ids():
		bs.append([GameData.get_field_name(fid), func() -> void: _fam_field = fid; p.refresh(), true, "#ffd34d" if fid == _fam_field else "#6d6478"])
	p.buttons(bs)
	var f: Dictionary = hub.familiar_of(_fam_field)
	p.text("%s  なじみ %d段(次まで %d/%d)  ダメージ+%d%%" % [GameData.get_field_name(_fam_field), int(f["level"]), int(f["points"]), hub.familiar_need(int(f["level"])), int(hub.familiar_pct(_fam_field))], 20, HEAD)
	var any := false
	for m in GameData.materials:
		var id := String(m["id"])
		var have: int = ps.get_material_count(id)
		if have <= 0 or not (String(m.get("field", "")) in [_fam_field, ""]):
			continue
		any = true
		var pt := int(m.get("points", 1))
		var fav: bool = ps.is_material_favorite(id)
		var go := func(n: int) -> void:
			p.confirm("「%s」%d個を預けます(%d点)。預けた素材は戻りません。" % [m["name"], n, n * pt], "預ける", func() -> void:
				var msg: String = hub.give_familiar(_fam_field, id, n)
				p.note(msg))
		p.row("%s  %d個(1個 %d点)%s" % [m["name"], have, pt, " ★お気に入り" if fav else ""], "", [["10個預ける", func() -> void: go.call(10), have >= 10], ["全部預ける", func() -> void: go.call(have), not fav]])
	if not any:
		p.text("このフィールドの素材を持っていません。")


# ================ 特別な素材
func _special(p: CanvasLayer) -> void:
	var a := int(C.num("special_materials/affix_need", 3))
	var b := int(C.num("special_materials/level_up_need", 2))
	p.text("金の着信履歴 %d個で、伝説装備の追加性能1つを、12種類から選んで付け直します。割れなかった殻 %d個で、伝説装備を今のレベルまで上げます。" % [a, b], 16, SUB)
	p.text("金の着信履歴 %d個  割れなかった殻 %d個" % [ps.get_material_count("mat_special_01"), ps.get_material_count("mat_special_02")], 18, HEAD)
	var list: Array = []
	for s in ps.equipment.values():
		if s is Dictionary and not s.is_empty() and String(s.get("rarity", "")) == "伝説":
			list.append(s)
	for it in ps.inventory:
		if String(it.get("rarity", "")) == "伝説":
			list.append(it)
	if list.is_empty():
		p.text("伝説の装備を持っていません。")
	for it in list:
		var uid := int(it["uid"])
		p.row("%s %s" % [it["name"], FMT.lv(it)], _affix_text(it), [
			["レベルを上げる", func() -> void: p.confirm("「%s」を Lv.%d%s に上げます。割れなかった殻を%d個使います。" % [it["name"], ps.level, " 難易度%d" % ps.depth if int(ps.depth) > 0 else "", b], "上げる", func() -> void:
				var r: Dictionary = CRAFT.raise_legendary_level(uid, ps, GameData, b)
				p.note("上げました" if bool(r["ok"]) else "できませんでした", bool(r["ok"]))), ps.get_material_count("mat_special_02") >= b and (int(it["level"]) < int(ps.level) or int(it.get("depth", 0)) < int(ps.depth))],
			["性能を選ぶ", func() -> void: _pick_uid = uid if _pick_uid != uid else -1; _pick_affix = 0; p.refresh(), ps.get_material_count("mat_special_01") >= a],
		], LOOT.get_rarity_color("伝説"))
		if _pick_uid == uid:
			var bs := []
			var affs: Array = it.get("affixes", [])
			for i in range(affs.size()):
				bs.append(["外す: %s" % affs[i].get("name", ""), func() -> void: _pick_affix = i; p.refresh(), true, "#ffd34d" if i == _pick_affix else "#6d6478"])
			p.buttons(bs)
			var cs := []
			for af in GameData.affixes:
				cs.append([String(af["name"]), func() -> void: p.confirm("「%s」の「%s」を、「%s」に付け直します。値は、通常の範囲から決まります。" % [it["name"], affs[_pick_affix].get("name", ""), af["name"]], "付け直す", func() -> void:
					var r: Dictionary = CRAFT.reroll_legendary_affix(uid, _pick_affix, String(af["stat"]), ps, GameData, a)
					p.note("付け直しました" if bool(r["ok"]) else "できませんでした", bool(r["ok"])))])
			p.buttons(cs)
	hub.fin.pages.trade(p)


static func _affix_text(it: Dictionary) -> String:
	var out := PackedStringArray()
	for a in it.get("affixes", []):
		out.append("%s +%s" % [a.get("name", ""), str(snappedf(float(a.get("value", 0)), 0.1)).trim_suffix(".0")])
	return "、".join(out)


# ================ 切符と記録
func _misc(p: CanvasLayer) -> void:
	var tk := int(ws.d["tickets"])
	var cost := int(C.num("ticket/dust", 10))
	p.row("縮尺の切符  %d枚" % tk, "使うと%d秒、体の大きさが変わります。大きい間は、触れた敵を踏みつぶせますが、攻撃も当たりやすくなります。小さい間は、当たりにくく、引き出しの中に入れます" % int(C.num("ticket/seconds", 60)), [
		["大きくなる", func() -> void: panel.close(); hub.use_ticket(true), tk > 0],
		["小さくなる", func() -> void: panel.close(); hub.use_ticket(false), tk > 0],
		["1枚 銀貨%d" % cost, func() -> void: hub.buy_ticket(); p.refresh(), ps.dust >= cost]])
	p.row("記録", "物語、敵図鑑、装備の記録、お知らせ、忘れ物", [["見る", func() -> void: records(0)]])
	p.row("演奏を街で流す", "録音 %d件。この端末の中だけに残っています" % ws.d["recordings"].size(), [["流す", func() -> void: panel.close(); hub.play_recording(ws.d["recordings"].size() - 1), ws.d["recordings"].size() > 0]])
	var pss: Array = ws.d["past_selves"]
	p.row("前の方  %d人" % pss.size(), "倒れるたびに、1人ずつ働き始めます(20人まで)", [["会う", func() -> void: past_selves(), pss.size() > 0]])


func past_selves() -> void:
	panel.open("受付で働いている、前の方", func(p: CanvasLayer) -> void:
		for s in ws.d["past_selves"]:
			var row := C.by_id("past_selves.json", String(s["id"]))
			p.row("%s  Lv.%d の時" % [row.get("name", ""), int(s["level"])], "「%s」" % row.get("text", "")))


func records(tab: int = 0) -> void:
	_rec_tab = tab
	panel.open("記録", _build_records)


func _build_records(p: CanvasLayer) -> void:
	p.tabs(["物語", "敵図鑑", "装備の記録", "お知らせ", "忘れ物"], _rec_tab, func(i: int) -> void: _rec_tab = i)
	match _rec_tab:
		0:
			_story(p)
		1:
			var steps: Array = C.cfg("records/resume_steps", [10, 100, 1000])
			var es: Array = C.main_enemies()
			for x in ["special_01", "special_02"] + (["special_03"] if C.stage() >= 9 else []):
				es.append(GameData.enemies_by_id[x])
			for e in es:
				var n := int(ws.d["kills"].get(String(e["id"]), 0))
				var ls := resume_lines(e, n)
				var next := ""
				for s in steps:
					if n < int(s):
						next = "次の1行まで あと%d体" % (int(s) - n)
						break
				p.row("%s  %d体" % [e["name"] if n > 0 else "？？？", n], "\n".join(PackedStringArray(ls + ([next] if next != "" else []))))
		2:
			p.text("分解しても、ここには残ります。", 16, SUB)
			var keys: Array = ws.d["gear_log"].keys()
			if keys.is_empty():
				p.text("まだ、装備を手に入れていません。")
			for k in keys:
				var g: Dictionary = ws.d["gear_log"][k]
				p.row("%s  %d個" % [k, int(g["n"])], "いちばん良い物: %s Lv.%d" % [g["r"], int(g["lv"])], [], LOOT.get_rarity_color(String(g["r"])))
		3:
			p.text("%d/%d枚" % [ws.d["notices"].size(), hub.notice_max()], 18, HEAD)
			for i in range(hub.notice_max()):
				var row: Dictionary = C.array("notices.json")[i]
				p.text(("・" + hub.deep.words.text(String(row["text"]))) if ws.d["notices"].has(row["id"]) else "・(まだ読んでいない)", 17, Color("#f4f1ea") if ws.d["notices"].has(row["id"]) else Color("#8d8798"))
		4:
			_lost(p)


# ================ 物語
## 受けている話を並べる(依頼の画面と、物語の画面で使う)
func _side_active(p: CanvasLayer) -> bool:
	var act: Array = hub.book.active()
	for s in act:
		var e: Dictionary = hub.book.episode(s)
		var who: String = hub.FOLK.display_name(String(s["giver"]))
		var town: String = hub.TOWN.name_of(hub.FOLK.town_of(String(s["giver"])))
		var sub := "%s(%d/%d)" % [e["task"]["text"], hub.book.progress(s), hub.book.need(s)]
		if hub.book.ready(s):
			sub = "%sの「%s」に話すと、続きが聞けます" % [town, who]
		p.row("物語「%s」 第%d話 %s" % [s["title"], int(hub.book.state(String(s["id"]))["ep"]) + 1, e["title"]], sub, [], Color("#ffd870"))
	return act.size() > 0


## 次に何をすると本編が進むか。まだ作られていない章のことは書かない。
func main_hint() -> String:
	return String(hub.guide.main_goal().get("what", ""))


func _story(p: CanvasLayer) -> void:
	p.text("本編", 20, HEAD)
	p.row("次に何をするか、どこへ行くか", "番号札の判 %d/%d" % [hub.book.stamp_count(), hub.TOWN.list().size()], [["一覧を開く", func() -> void: quest_list()]], Color("#ffd870"))
	var sj := C.dict("story.json")
	_story_tales(p)
	for x in C.dict("story_extra.json").get("chapters", []):
		var id := String(x["id"])
		if ws.d["story"].has(id):
			var src: Array = sj["listen_quest"]["lines"] if id == "listen" else sj.get({"chapter3": "court"}.get(id, id), [])
			if id == "kitchen":
				src = src.filter(func(l: Variant) -> bool: return l is String)
				for f in ws.d["said"].keys():
					src.append(String(sj["answer_lines"][f]))
				if bool(ws.d["answered"]):
					src.append("「%s」" % sj["answer_end"])
			if id in ["chapter4", "after"]:
				src = hub.story.script(src, "receptionist")
			var who: Array = {"chapter3": ["裁判長", "judge_wig"], "kitchen": ["", ""], "listen": ["初心者", "npc_beginner"]}.get(id, ["受付係", "receptionist"])
			p.row(String(x["title"]), "", [["読み返す", func() -> void: _reread(who[0], who[1], src)]])
	for x in C.dict("story_extra.json").get("stamps", []):
		if ws.d["scenes"].has(String(x["id"])):
			p.row("合間 " + String(x["title"]), "", [["読み返す", func() -> void: _reread("受付係", "receptionist", x["lines"])]])
	p.text("サイドストーリー  %d/%d" % [hub.book.finished_count(), hub.book.stories().size()], 20, HEAD)
	p.text("頭の上に「話」の札が出ている人に話しかけると、始まります。いくつでも同時に受けられ、期限はありません。", 16, SUB)
	_side_active(p)
	for s in hub.book.stories():
		var id := String(s["id"])
		var ep := int(hub.book.state(id)["ep"])
		var place: String = hub.TOWN.name_of(hub.FOLK.town_of(String(s["giver"])))
		var who: String = hub.FOLK.display_name(String(s["giver"]))
		var btn: Array = [["読み返す", func() -> void: _side_reread(s)]] if ep > 0 else []
		var title := "「%s」" % s["title"] if hub.book.started(id) else "(まだ聞いていない話)"
		p.row("%s  %s" % [title, "終わり" if hub.book.finished(s) else "%d/%d話" % [ep, s["episodes"].size()]], "%s、%s  目安 Lv.%d" % [place, who, int(s["level"])], btn, Color("#c7f5d9") if hub.book.finished(s) else Color("#fff6e0"))


func _side_reread(s: Dictionary) -> void:
	panel.open("「%s」" % s["title"], func(p: CanvasLayer) -> void:
		var ep := int(hub.book.state(String(s["id"]))["ep"])
		var g := String(s["giver"])
		for i in range(mini(ep, s["episodes"].size())):
			var e: Dictionary = s["episodes"][i]
			p.row("第%d話 %s" % [i + 1, e["title"]], "", [["読む", func() -> void: _reread(hub.FOLK.display_name(g), "npc_" + g, e["intro"] + e["done"])]])
		if hub.book.finished(s):
			p.text(String(s["end"]), 17, SUB))


## 本編と、住人の過去の話の、終わった分。せりふと、思い出の場面を見直せる
func _story_tales(p: CanvasLayer) -> void:
	_tale_rows(p, hub.story)
	p.text("住人の過去の話  %d/%d" % [hub.tales.at(), hub.tales.all().size()], 20, HEAD)
	p.text("本編が進むと、住人の頭の上に「!」が出ます。話しかけると始まります。期限はありません。", 16, SUB)
	_tale_rows(p, hub.tales)


func _tale_rows(p: CanvasLayer, src: Node2D) -> void:
	for c in src.reread_list():
		var m: Dictionary = src.memory_of(c)
		var btn: Array = [["読み返す", func() -> void:
			panel.close()
			hub.dialogue.open("", "", src.reread(c))]]
		if not m.is_empty():
			btn.append(["思い出を見る", func() -> void:
				panel.close()
				src.memory.play(String(m["pic"]), m["lines"])])
		p.row(src.heading(c), String(c["about"]), btn)


func _reread(who: String, tex: String, lines: Array) -> void:
	panel.close()
	hub.dialogue.open(who, tex, hub._script(lines))


static func resume_lines(e: Dictionary, n: int) -> Array:
	var steps: Array = C.cfg("records/resume_steps", [10, 100, 1000])
	var out: Array = []
	if n >= int(steps[0]):
		out.append("特技: %s" % e.get("feature", ""))
	if n >= int(steps[1]):
		out.append("自己紹介: %s" % e.get("description", ""))
	if n >= int(steps[2]):
		var m := C.dict("motives.json")
		out.append("志望動機: %s" % m.get("motives", {}).get(String(e["name"]), m.get("default", "")))
	return out


# ================ お忘れ物
func lost_counter() -> void:
	panel.open("忘れ物の窓口", _lost)


func _lost(p: CanvasLayer) -> void:
	var list := OBJECTS.lost_list()
	p.text("忘れ物 %d/%d  近くを通ると、鈴の音がして、光の輪が見えます。" % [ws.d["lost_done"].size(), list.size()], 17, SUB)
	for it in list:
		var id := String(it["id"])
		if ws.d["lost_done"].has(id):
			p.row(String(it["name"]), "%s、引き取られました" % it["taker"] if not String(it["taker"]).contains("引き取") else String(it["taker"]))
		elif ws.d["lost_carry"].has(id):
			p.row(String(it["name"]), "持っています", [["届ける", func() -> void:
				var t: String = hub.deliver_lost(id)
				p.refresh()
				p.note(t), hub.in_town]], Color("#ffd870"))
		else:
			p.row("(まだ見つかっていない)", GameData.get_field_name(String(it["field"])))


# ================ 本日のご用件
func daily() -> void:
	_swap = -1
	panel.open("本日の依頼", func(p: CanvasLayer) -> void:
		var dl: Dictionary = ws.d["daily"]
		p.text("札 %d枚。日付が変わるたびに3枚増えます。休んだ日の分も残り、期限はありません。" % int(dl["cards"]), 17, HEAD)
		p.text("ごほうび: 銀貨%d と、上質以上の装備1個" % int(C.num("daily/dust", 20)), 16, SUB)
		_daily_active(p)
		var act: Array = dl["active"]
		if _swap >= 0 and _swap < act.size():
			p.text("選び直す(無料。進みは最初からになります)", 18, HEAD)
			_daily_options(p, int(act[_swap]["serial"]), func(i: int) -> void: hub.quests.swap_daily(_swap, i); _swap = -1)
		elif int(dl["cards"]) > 0:
			if act.size() >= int(hub.quests.daily_limit()):
				p.text("同時に受けられるのは%d件までです。報告すると、次の札を選べます。" % hub.quests.daily_limit())
			else:
				p.text("次の札。3つから1つ選びます", 18, HEAD)
				_daily_options(p, int(dl["serial"]), func(i: int) -> void: hub.quests.accept_daily(i))
		else:
			p.text("札は、今はありません。"))


func _daily_options(p: CanvasLayer, serial: int, cb: Callable) -> void:
	var os: Array = hub.quests.offers(serial)
	for i in range(os.size()):
		p.row(String(os[i]["text"]), String(os[i]["type"]), [["これにする", func() -> void: cb.call(i); p.refresh()]])


func _daily_active(p: CanvasLayer) -> bool:
	var act: Array = ws.d["daily"]["active"]
	for i in range(act.size()):
		var o: Dictionary = act[i]
		var pr: int = hub.quests.daily_progress(o)
		p.row("%s" % o["text"], "%s %d/%d%s" % [o["type"], pr, int(o["count"]), "秒" if String(o["type"]) == "遠出" else ""], [
			["報告する", func() -> void:
				var it: Dictionary = hub.report_daily(i)
				p.refresh()
				p.note("銀貨+%d、【%s】%s を受け取りました" % [int(C.num("daily/dust", 20)), it["rarity"], it["name"]] if not it.is_empty() else "お持ち物がいっぱいです。分解すると空きができます", not it.is_empty()), pr >= int(o["count"])],
			["選び直す", func() -> void: _swap = i if _swap != i else -1; daily_reopen()]], Color("#ffd870"))
	return act.size() > 0


func daily_reopen() -> void:
	panel.refresh()


# ================ 天気
func weather() -> void:
	panel.open("本日の天気を一杯", func(p: CanvasLayer) -> void:
		p.text("飲むと、15分だけ効果が付きます。効くのは1杯だけです。無料です。", 17, SUB)
		if String(ws.d["drink"]) != "":
			var cur := C.by_id("weathers.json", String(ws.d["drink"]))
			p.text("今の効果: %s(のこり %d分%02d秒)" % [cur["buff"], int(ws.d["drink_left"]) / 60, int(ws.d["drink_left"]) % 60], 18, HEAD)
		for w in C.array("weathers.json"):
			var id := String(w["id"])
			p.row("%s  %s" % [w["drink"], w["buff"]], String(w["look"]), [["飲む", func() -> void:
				hub.drink(id)
				p.refresh()
				p.note("%sを飲みました。%s" % [w["drink"], w["buff"]])]]))


# ================ 倉庫
func storage() -> void:
	panel.open("引き出しの間借り", _build_storage)


func _build_storage(p: CanvasLayer) -> void:
	p.tabs(["預けた装備 %d/%d" % [ps.storage.size(), ps.storage_slots], "持ち物 %d/60" % ps.inventory.size()], _side, func(i: int) -> void: _side = i)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 10)
	p.add(top)
	var le := LineEdit.new()
	le.placeholder_text = "名前や性能で探す"
	le.text = _query
	le.custom_minimum_size = Vector2(260, 46)
	le.add_theme_font_size_override("font_size", 17)
	le.text_submitted.connect(func(t: String) -> void: _query = t; p.refresh())
	top.add_child(le)
	top.add_child(PANEL.make_button("探す", func() -> void: _query = le.text; p.refresh(), 90, 46))
	var sorts := ["新しい順", "レベル順", "珍しさ順", "場所順"]
	top.add_child(PANEL.make_button("並べ方: %s" % sorts[_sort], func() -> void: _sort = (_sort + 1) % 4; p.refresh(), 200, 46))
	top.add_child(PANEL.make_button("伝説と★を預ける", func() -> void:
		var n: int = ps.deposit_precious()
		hub.save("storage")
		p.refresh()
		p.note("%d個を預けました" % n), 190, 46))
	var dl := C.dict("storage.json")
	var ex: Array = dl.get("expand_dust", [])
	var step := (int(ps.storage_slots) - int(dl.get("free_slots", 100))) / int(dl.get("expand_slots", 50))
	if step < ex.size():
		var cost := int(ex[step])
		top.add_child(PANEL.make_button("+50枠 銀貨%d" % cost, func() -> void:
			p.confirm("銀貨%dで、引き出しを50枠増やします。" % cost, "増やす", func() -> void: expand_storage()), 190, 46, ps.dust >= cost))
	var list: Array = (ps.storage if _side == 0 else ps.inventory).duplicate()
	if _query != "":
		list = list.filter(func(it: Dictionary) -> bool: return (String(it["name"]) + String(it["rarity"]) + String(it["slot"]) + _affix_text(it) + String(it.get("legendary_name", ""))).contains(_query))
	sort_items(list, _sort)
	if list.is_empty():
		p.text("ありません。")
	for it in list.slice(0, 120):
		var uid := int(it["uid"])
		var b := ["取り出す", func() -> void: ps.withdraw_gear(uid); hub.save("storage"); p.refresh(), not ps.is_inventory_full()] if _side == 0 else ["預ける", func() -> void: ps.deposit_gear(uid); hub.save("storage"); p.refresh(), ps.storage.size() < ps.storage_slots]
		p.row("%s【%s】%s  %s +%d" % ["★" if bool(it.get("is_favorite", false)) else "", it["rarity"], it["name"], FMT.lv(it), int(it.get("upgrade_level", 0))], "%s  %s" % [it["slot"], _affix_text(it)], [b], LOOT.get_rarity_color(String(it["rarity"])))
	if list.size() > 120:
		p.text("ほかに%d個あります。名前で探せます。" % (list.size() - 120), 15, SUB)


func expand_storage() -> bool:
	var dl := C.dict("storage.json")
	var ex: Array = dl.get("expand_dust", [])
	var step := (int(ps.storage_slots) - int(dl.get("free_slots", 100))) / int(dl.get("expand_slots", 50))
	if step >= ex.size() or ps.dust < int(ex[step]):
		return false
	ps.dust -= int(ex[step])
	ps.storage_slots += int(dl.get("expand_slots", 50))
	ps.state_changed.emit()
	return true


static func sort_items(list: Array, mode: int) -> void:
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match mode:
			1:
				if int(a.get("depth", 0)) != int(b.get("depth", 0)):
					return int(a.get("depth", 0)) > int(b.get("depth", 0))
				if int(a["level"]) != int(b["level"]):
					return int(a["level"]) > int(b["level"])
			2:
				var o := ["普通", "上質", "希少", "伝説"]
				if a["rarity"] != b["rarity"]:
					return o.find(a["rarity"]) > o.find(b["rarity"])
			3:
				if a["slot"] != b["slot"]:
					return String(a["slot"]) < String(b["slot"])
		return int(a["uid"]) > int(b["uid"]))


# ================ 鏡の前
func mirror(first: bool = false, done: Callable = Callable()) -> void:
	var st := {"look": ws.d["appearance"].duplicate() if not ws.d["appearance"].is_empty() else LOOK.default_look(), "name": String(ws.d["name"])}
	var finish := func(keep: bool) -> void:
		if keep:
			hub.set_look(st["look"], st["name"])
			if not first:
				ws.d["marks9"]["mirror"] = true
		panel.can_close = true
		panel.close()
		if done.is_valid():
			done.call()
	panel.open("鏡の前" if not first else "身支度", func(p: CanvasLayer) -> void:
		p.text("見た目だけが変わります。強さ、足の速さ、当たる範囲は、どれを選んでも同じです。" + ("後から、街の鏡でいつでも無料で変えられます。" if first else "何度でも無料です。"), 16, SUB)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 18)
		p.add(h)
		var pv := Control.new()
		pv.custom_minimum_size = Vector2(230, 330)
		pv.draw.connect(func() -> void:
			var at := Vector2(115, 290)
			pv.draw_rect(Rect2(0, 0, 230, 330), Color("#3a3246"))
			pv.draw_circle(at + Vector2(0, -180), 96.0, Color(LOOK.light_color(st["look"]), 0.28))
			pv.draw_line(at, at + Vector2(100, 36), LOOK.cord_color(st["look"]), 7.0)
			LOOK.draw(pv, at, st["look"], "idle", false, 1.15))
		h.add_child(pv)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		h.add_child(v)
		var nm := HBoxContainer.new()
		v.add_child(nm)
		var nl := PANEL.make_label("名前", 17)
		nl.custom_minimum_size = Vector2(110, 0)
		nm.add_child(nl)
		var le := LineEdit.new()
		le.text = st["name"]
		le.max_length = int(C.dict("character.json").get("name", {}).get("max_chars", 8))
		le.custom_minimum_size = Vector2(240, 44)
		le.add_theme_font_size_override("font_size", 18)
		le.text_changed.connect(func(t: String) -> void: st["name"] = t)
		nm.add_child(le)
		for key in LOOK.choices().keys():
			var opts: Array = LOOK.choices()[key]
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 8)
			v.add_child(r)
			var kl := PANEL.make_label(String(key), 17)
			kl.custom_minimum_size = Vector2(110, 0)
			r.add_child(kl)
			var val := PANEL.make_label(String(st["look"][key]), 18, HEAD)
			val.custom_minimum_size = Vector2(120, 0)
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var move := func(d: int) -> void:
				var i := opts.find(st["look"][key])
				st["look"][key] = opts[posmod(i + d, opts.size())]
				val.text = String(st["look"][key])
				pv.queue_redraw()
			r.add_child(PANEL.make_button("◀", func() -> void: move.call(-1), 58, 42))
			r.add_child(val)
			r.add_child(PANEL.make_button("▶", func() -> void: move.call(1), 58, 42))
		var bs := [["おまかせ", func() -> void: st["look"] = LOOK.random_look(); p.refresh()]]
		if first:
			bs.append(["そのまま始める", func() -> void: finish.call(false)])
			bs.append(["この姿で始める", func() -> void: finish.call(true), true, "#ffd34d"])
		else:
			bs.append(["この姿にする", func() -> void: finish.call(true), true, "#ffd34d"])
		p.buttons(bs), not first)


# ================ 扉と地図
func doors(from_key: String = "") -> void:
	panel.open("扉の行き先", func(p: CanvasLayer) -> void:
		p.text("遠くの街の扉は、最初から開いています。どの街でも、依頼を受けたり、休んだりできます。歩いて見つけた扉も、ここに増えます。", 16, SUB)
		if hub.town_id != hub.TOWN.MAIN_ID:
			p.row("受付の街", "出発点", [["行く", func() -> void: panel.close(); hub.warp_from_list(Vector2(0, 430))]], HEAD)
		var here: Vector2 = main.get_player_world_pos()
		if ws.d.has("warp_back"):
			var back: Vector2 = ws.vec("warp_back")
			if back.distance_to(here) > 600.0:
				p.row("さっきの場所へ戻る", _door_note(back), [["戻る", func() -> void: panel.close(); hub.warp_from_list(back)]], HEAD)
		var far: Array = []
		var found: Array = []
		for k in ws.d["doors"].keys():
			if k != from_key:
				(far if String(k).begins_with("door_s") else found).append(k)
		var nearer := func(a: String, b: String) -> bool: return _door_pos(a).length() < _door_pos(b).length()
		far.sort_custom(nearer)
		found.sort_custom(nearer)
		for list in [["遠くの街と場所", far], ["歩いて見つけた扉", found]]:
			if list[1].is_empty():
				continue
			p.text(String(list[0]), 18, HEAD)
			for k in list[1]:
				var pos := _door_pos(k)
				p.row(String(ws.d["doors"][k]["name"]), _door_note(pos), [["行く", func() -> void: panel.close(); hub.warp_from_list(pos + Vector2(0, 60)), pos.distance_to(here) > 200.0]]))


## 行き先の説明: 場所の名前、敵のレベル、街からの方角と時間
func _door_note(pos: Vector2) -> String:
	var fid: String = hub.objects.field_at(pos)
	var lvr: Vector2i = main.layout.get_enemy_level_range_at(pos)
	var lv := [lvr.x, lvr.y]
	var foes := String(main.layout.sample_field(pos).get("foes", ""))
	var t := "%s%s  敵 Lv.%d〜%d、街から%d時のほう、歩いて%d分" % [GameData.get_field_name(fid), "(敵は%s)" % GameData.get_field_name(foes) if foes != "" and foes != fid else "", int(lv[0]), int(lv[1]), main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(pos), int(round(pos.length() / 10800.0))]
	if int(lv[0]) > int(main.player_state.level) + int(C.num("door/warn_level_gap", 2)):
		t += "。今は、敵が強めです"
	return t


func _door_pos(k: String) -> Vector2:
	var a: Array = ws.d["doors"][k]["pos"]
	return Vector2(float(a[0]), float(a[1]))


func map() -> void:
	panel.open("地図", func(p: CanvasLayer) -> void:
		p.text("歩いた所だけ、色が浮かびます。白い印は街、黄色い印は見つけた扉、橙色の丸は案内中の行き先です。上が12時のほう。", 16, SUB)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 20)
		p.add(h)
		var c := Control.new()
		c.custom_minimum_size = Vector2(440, 440)
		c.draw.connect(func() -> void:
			c.draw_circle(Vector2(220, 220), 218.0, Color("#2a2434"))
			hub.hud_extra.draw_cells(c, Vector2(220, 220), 214.0, Vector2(0, 84000) if main.get_player_world_pos().length() < 190000.0 else main.get_player_world_pos(), 104000.0, 7.0)
			c.draw_arc(Vector2(220, 220), 218.0, 0.0, TAU, 60, Color("#d9b77a"), 3.0))
		h.add_child(c)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var wp: Vector2 = main.get_player_world_pos()
		v.add_child(PANEL.make_label("今いる所: %s" % GameData.get_field_name(hub.field_id), 18, HEAD))
		if hub.in_town:
			v.add_child(PANEL.make_label("%sの中です" % hub.TOWN.name_of(hub.town_id), 17))
		else:
			var tid: String = hub.nearest_town(wp)
			v.add_child(PANEL.make_label("いちばん近い街: %s  %s" % [hub.TOWN.name_of(tid), hub.way_to(hub.TOWN.spawn_point(tid))], 17))
			if tid != hub.TOWN.MAIN_ID:
				v.add_child(PANEL.make_label("受付の街: %s" % hub.way_to(Vector2.ZERO), 17))
		v.add_child(PANEL.make_label("行った場所", 18, HEAD))
		for fid in GameData.get_active_field_ids():
			if ws.d["spheres"].has(fid):
				var f := C.field_of(fid)
				var ce: Array = f.get("center_px", [0, 0])
				var cv := Vector2(float(ce[0]), float(ce[1]))
				v.add_child(PANEL.make_label("%s  Lv.%d〜%d%s" % [f["name"], int(f["level"][0]), int(f["level"][1]), "  %d時のほう" % main.WORLD_LAYOUT_SCRIPT.vector_to_clock_hour(cv) if cv.length() > 1.0 else ""], 16)))


# ================ メニュー
func menu() -> void:
	panel.open("メニュー", func(p: CanvasLayer) -> void:
		var st: int = C.stage()
		var L: RefCounted = hub.life.pages
		var D: RefCounted = hub.deep.pages
		var F: RefCounted = hub.fin.pages
		var pts: int = main.SKILL_TREE_SYS_SCRIPT.get_available_points(ps)
		var better: bool = hub.BEST.has_better(ps)
		var a := [
			["quest", "依頼と物語", func() -> void: quest_list()],
			["map", "地図", func() -> void: map()],
			["bag", "持ち物", _leave_to.bind(func() -> void: main._open_inventory("gear")), "↑" if better else ""],
			["tree", "技の樹", _leave_to.bind(func() -> void: main._open_skill_tree()), str(pts) if pts > 0 else ""],
			["kit", "技の入れ替え", func() -> void: D.kit()],
			["party", "仲間", func() -> void: party()],
			["sight", "名所帳", func() -> void: hub.sights.book()],
		]
		if st >= 7:
			a.append(["tool", "道具と写真", func() -> void: L.tools()])
		a.append(["flower", "逆さ葬", func() -> void: hub.alice.book(), str(hub.alice.unread()) if hub.alice.unread() > 0 else ""])
		if st >= 8:
			a.append(["job", "職業", func() -> void: D.jobs()])
		if st >= 10:
			a.append(["button", "飾りボタン", func() -> void: hub.again.pages.buttons()])
			a.append(["power", "強さの内訳", func() -> void: hub.again.pages.breakdown()])
		p.tiles("よく使う", a)
		var b := [["talk", "物語", func() -> void: records(0)], ["record", "記録", func() -> void: records(1)]]
		if st >= 7:
			b.append_array([
				["book", "図鑑", func() -> void: L.book()],
				["collect", "集めた物", func() -> void: L.collection()],
				["craft", "アイテム作り", func() -> void: L.craft()],
				["pet", "ペット", func() -> void: L.pets()],
				["wear", "着せ替え", func() -> void: L.wear()],
			])
		if st >= 8:
			b.append(["key", "拾った鍵", func() -> void: D.keys()])
		p.tiles("集める", b)
		var c := []
		if st >= 8:
			c.append_array([["depth", "難易度", func() -> void: D.depth_page()], ["boss", "主と珍しい敵", func() -> void: D.bigs()]])
		if st >= 9:
			c.append_array([["guild", "ギルド", func() -> void: F.guild()], ["ach", "実績", func() -> void: F.achievements()]])
		if st >= 10:
			c.append_array([["pillar", "闘技場", func() -> void: hub.again.pages.arena()], ["menu10", "陣取り", func() -> void: hub.again.pages.council()]])
		if st >= 11:
			var D11: RefCounted = hub.days.pages
			var rp: int = hub.days.garden.ripe_count()
			var mn: int = hub.days.maps.held().size()
			c.append_array([["rep", "評判", func() -> void: D11.reputation()], ["dig", "宝の地図", func() -> void: D11.maps(), str(mn) if mn > 0 else ""], ["garden", "畑", func() -> void: D11.garden(), str(rp) if rp > 0 else ""], ["letter", "相棒・結婚", func() -> void: D11.ties()]])
		c.append_array([
			["emote", "身ぶりと演奏", _leave_to.bind(func() -> void: hub.emote.open())],
			["prob", "確率", _leave_to.bind(func() -> void: main._open_inventory("probability"))],
			["settings", "設定", func() -> void: settings()],
			["leave", "更新と終了", _leave_to.bind(func() -> void: main._open_pause())],
		])
		p.tiles("挑む・そのほか", c))


## 画面を閉じてから、別の画面を開く
func _leave_to(open_it: Callable) -> void:
	panel.close()
	main.pause_menu.close_pause()
	open_it.call()


func party() -> void:
	panel.open("仲間と絆", func(p: CanvasLayer) -> void:
		p.text("一緒に敵を倒すと、絆が上がります。下がることはありません。仲間がいても、戦利品は減りません。", 16, SUB)
		var ids: Array = (hub.PARTY_IDS if C.stage() >= 9 else ["nemu", "kado"]).duplicate()
		var tie := String(ws.d["tie"]["who"])
		if tie != "" and not ids.has(tie):
			ids.append(tie)
		for id in ids:
			var nm := String(C.by_id("residents.json", id)["name"])
			var lv: int = ws.bond_level(id)
			var steps: Array = C.cfg("companion/bond_points", [0, 40, 140, 360, 800])
			var pt := int(ws.d["bonds"][id])
			var inp: bool = ws.d["party"].has(id)
			p.row("%s  絆 %d/5  (%s)" % [nm, lv, "次まで あと%d体" % (int(steps[lv]) - pt) if lv < 5 else "いちばん上です"], perks(id, lv), [["別れる" if inp else "誘う", func() -> void: hub.set_party(id, not inp); p.refresh()]]))


static func perks(id: String, lv: int) -> String:
	if not id in ["nemu", "kado", "yoru"]:
		return "相棒・結婚の相手。離れた所から、一緒に攻撃する。3回目の重い一撃に合わせて追い打ちする、絆5: 合体技"
	var a: Array = ["体力が60%を下回ると回復する"] if id == "nemu" else (["9秒ごとに、いちばん遠い敵の影を1.2秒縫い止める"] if id == "yoru" else ["10秒ごとに、敵を3体まで引き付ける"])
	a.append("絆2: 新しい会話" + ("" if lv >= 2 else "(まだ)"))
	a.append("絆3: ひもを付ける" + ("" if lv >= 3 else "(まだ)"))
	a.append(("絆4: 回復の待ち時間が6秒になる" if id == "nemu" else ("絆4: 縫い止めるのが6秒ごとになる" if id == "yoru" else "絆4: 引き付ける時間が1秒延びる")) + ("" if lv >= 4 else "(まだ)"))
	a.append("絆5: 合体技" + ("" if lv >= 5 else "(まだ)"))
	return "、".join(PackedStringArray(a))


func settings() -> void:
	panel.open("設定", func(p: CanvasLayer) -> void:
		SETTINGS_PAGE.build(p, hub.apply_settings, func(q: CanvasLayer) -> void:
			q.text("確認用", 20, HEAD)
			var on: bool = main.debug_overlay.visible
			q.row("検証ツール", "作る人のための道具です。ふだんは使いません", [["隠す" if on else "出す", func() -> void: main.debug_overlay.visible = not on; q.refresh()]])))
