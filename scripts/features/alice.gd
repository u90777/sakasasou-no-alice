extends RefCounted
## 題名「逆さ葬のアリス」の意味に関わるもの: 始まりの場面、逆さの花畑、アリスの帳面(data/alice.json)。
## 返した物の種類の数だけ、花が咲く。花は枯れない。

const C := preload("res://scripts/systems/content.gd")
const FLOWER := preload("res://scripts/effects/flower.gd")
const PROLOGUE := preload("res://scripts/ui/prologue_ui.gd")
const BED := Vector2(330, 156)       # 花畑の大きさ
const COLS := 16

var hub: Node2D
var ws: RefCounted
var ui: CanvasLayer
var _list: Array = []                # 花になる敵のid(主な敵だけ)


func _init(p_hub: Node2D) -> void:
	hub = p_hub
	ws = hub.ws
	ui = PROLOGUE.new()
	hub.main.add_child(ui)
	for id in GameData.enemies_by_id.keys():
		if not String(id).begins_with("special"):
			_list.append(String(id))
	refresh()


static func cfg() -> Dictionary:
	return C.dict("alice.json")


func total() -> int:
	return _list.size()


func returned() -> int:
	return _list.filter(func(id: String) -> bool: return int(ws.d["kills"].get(id, 0)) > 0).size()


func pages() -> Array:
	return cfg().get("pages", [])


func is_open_page(p: Dictionary) -> bool:
	return returned() >= int(p["at"])


## まだ読んでいない、読めるページの数
func unread() -> int:
	return pages().filter(func(p: Dictionary) -> bool: return is_open_page(p) and not ws.d["story"].has("alice_%d" % int(p["at"]))).size()


## 読めるようになったページの数だけ、大技が早くたまる
func gauge_k() -> float:
	return 1.0 + float(cfg().get("gauge_bonus_pct", 5)) / 100.0 * float(pages().filter(is_open_page).size())


func refresh() -> void:
	hub.main.player.gauge_k = gauge_k()


# ================ 始まりの場面
func needs_prologue() -> bool:
	return not ws.d["story"].has("prologue")


func prologue(done: Callable = Callable()) -> void:
	ui.open(hub.life.look(), func() -> void:
		ws.d["story"]["prologue"] = true
		hub.save("story")
		if done.is_valid():
			done.call())


# ================ 花畑(街の絵の中から呼ぶ)
func draw_bed(ci: Node2D, at: Vector2, t: float) -> void:
	var r := Rect2(at + Vector2(-BED.x * 0.5, -BED.y), BED)
	ci.draw_rect(r, Color("#1b2446"))
	ci.draw_rect(Rect2(r.position, Vector2(BED.x, 12)), Color("#dbd4c3"))
	ci.draw_rect(r, Color("#1d1a26"), false, 4.0)
	var rows := int(ceil(float(total()) / float(COLS)))
	for i in range(total()):
		var got := int(ws.d["kills"].get(_list[i], 0)) > 0
		var row := i % rows
		var p := r.position + Vector2(18.0 + float(i / rows) * (BED.x - 36.0) / float(COLS - 1), 11.0 + float(row) * 21.0)
		if got:
			FLOWER.draw(ci, p + Vector2(sin(t * 1.1 + float(i)) * 0.8, 0), 0.62)
		else:
			ci.draw_line(p + Vector2(0, 8), p + Vector2(0, 14), Color("#4d5b86"), 2.5)


# ================ 帳面
func book() -> void:
	hub.panel.open("逆さ葬の帳面", func(p: CanvasLayer) -> void:
		for w in cfg().get("what", []):
			p.text(String(w[0]), 20, Color("#ffe7a8"))
			p.text(String(w[1]), 17)
		p.buttons([["始まりの場面を、もう一度見る", func() -> void:
			hub.panel.close()
			prologue(), true, "#e0bc72"]])
		var n := returned()
		p.text("返した物  %d / %d種類" % [n, total()], 20, Color("#ffe7a8"))
		p.text("種類が増えると、受付の街の花畑に花が咲き、下の話が読めます。話が1つ開くたびに、大技「逆さ葬」のたまる早さが%d%%上がります(今は+%d%%)。" % [int(cfg().get("gauge_bonus_pct", 5)), int(round((gauge_k() - 1.0) * 100.0))], 16, Color("#cfc7bb"))
		for x in pages():
			var key := "alice_%d" % int(x["at"])
			if is_open_page(x):
				p.row(String(x["title"]), "" if ws.d["story"].has(key) else "新しく読めます", [["読む", func() -> void:
					hub.panel.close()
					hub.dialogue.open("受付係", "receptionist", x["lines"], func() -> void:
						ws.d["story"][key] = true
						hub.save("story")
						book())]])
			else:
				p.row("?", "あと%d種類、返すと読めます" % (int(x["at"]) - n))
		p.text("場所ごとの数", 20, Color("#ffe7a8"))
		var by := {}
		for id in _list:
			var f: String = id.substr(0, id.rfind("_"))
			var a: Array = by.get(f, [0, 0])
			by[f] = [a[0] + int(int(ws.d["kills"].get(id, 0)) > 0), a[1] + 1]
		var parts := PackedStringArray()
		for f in by.keys():
			parts.append("%s %d/%d" % [GameData.fields_by_id.get(f, {}).get("name", f), by[f][0], by[f][1]])
		p.text("   ".join(parts), 16))
