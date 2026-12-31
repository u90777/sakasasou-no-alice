extends Control
## 段階4以降の画面表示。依頼の残り、時間帯、小さな地図、遠くの電話の印、話す・寝台・身ぶりのボタン。

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")

signal action_pressed
signal bed_pressed
signal map_pressed
signal guide_pressed
signal warp_pressed

const MAP_R := 62.0
const GUIDE_W := 344.0

var hub: Node2D
var main: Node
var tracker: Label
var tracker_panel: PanelContainer
var action_btn: Button
var bed_btn: Button
var warp_btn: Button
var map_area: Control
var guide_btn: Button                   # 右上の道案内。押すと、依頼と物語の一覧が開く
var guide_tag: Label
var guide_what: Label
var guide_way: Label
var guide_arrow: Control
var _guide_h: float = 0.0
var phone: Control
var danger: TextureRect                     # 体力が少ない時の、赤い縁
var _beat: float = 0.0
const DANGER_AT := 0.3
var _t: float = 0.0
var left_handed: bool = false


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_danger()
	tracker_panel = PanelContainer.new()
	tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_panel.add_theme_stylebox_override("panel", PANEL.SOFT.box("card", 9, Color(1, 1, 1, 0.86)))
	add_child(tracker_panel)
	tracker = PANEL.make_label("", 14)
	tracker.autowrap_mode = TextServer.AUTOWRAP_OFF
	tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_panel.add_child(tracker)
	action_btn = PANEL.make_button("", func() -> void: action_pressed.emit(), 230, 56, true, Color("#ffd34d"))
	add_child(action_btn)
	action_btn.visible = false
	# よく使う4つだけを、絵のボタンで並べる。ほかは「メニュー」の中
	var row: Control = main.hud._safe_container.get_node("TopRight")
	warp_btn = main.hud.icon_button("warp", "ワープ", func() -> void: warp_pressed.emit())
	row.add_child(warp_btn)
	bed_btn = main.hud.icon_button("bed", "ベッド", func() -> void: bed_pressed.emit())
	row.add_child(bed_btn)
	row.add_child(main.hud._pause_btn)
	map_area = Control.new()
	map_area.custom_minimum_size = Vector2(MAP_R * 2, MAP_R * 2)
	map_area.size = Vector2(MAP_R * 2, MAP_R * 2)
	map_area.draw.connect(_draw_map)
	map_area.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			map_pressed.emit())
	add_child(map_area)
	phone = Control.new()
	phone.size = Vector2(44, 44)
	phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone.draw.connect(_draw_phone)
	add_child(phone)
	_build_guide()
	main.hud.blocking_controls.append_array([action_btn, bed_btn, warp_btn, main.hud._bag_btn, main.hud._pause_btn, map_area, guide_btn])


func layout() -> void:
	var s: Vector2 = get_parent().size
	size = s
	tracker_panel.position = Vector2(4, 108)
	map_area.position = Vector2(s.x - MAP_R * 2 - 4, 2)
	# 道案内は、小さい地図の左どなり
	guide_btn.position = Vector2(map_area.position.x - GUIDE_W - 10, 2)
	phone.position = Vector2(map_area.position.x - 52 - (GUIDE_W + 8 if _guide_h > 0.0 else 0.0), 6)
	var hud: CanvasLayer = main.hud
	var ac: Vector2 = hud._attack_center - hud._safe_container.position
	action_btn.position = ac + Vector2(-232.0 * hud._k - 236.0 if not left_handed else 232.0 * hud._k, -146.0 * hud._k)


func _process(delta: float) -> void:
	_t += delta
	if hub == null:
		return
	_tick_danger(delta)
	map_area.queue_redraw()
	guide_arrow.queue_redraw()
	phone.queue_redraw()


# ================ 体力が少ない時
## 画面の縁を赤くにじませる。点滅ではなく、息をするくらいのゆっくりした濃淡
func _build_danger() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0.75, 0.12, 0.2, 0.0), Color(0.75, 0.12, 0.2, 0.0), Color(0.75, 0.12, 0.2, 0.9)])
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.width = 128
	tx.height = 72
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 1.0)
	danger = TextureRect.new()
	danger.texture = tx
	danger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	danger.stretch_mode = TextureRect.STRETCH_SCALE
	danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	danger.modulate.a = 0.0
	danger.visible = false
	danger.top_level = true
	danger.z_index = -1
	add_child(danger)


func _tick_danger(delta: float) -> void:
	var pl: Node2D = main.player
	var k := float(pl.current_hp) / maxf(1.0, float(pl.max_hp))
	var low: bool = k < DANGER_AT and not pl.is_dead and pl.max_hp > 0
	var want := 0.0
	if low:
		want = lerpf(0.85, 0.5, k / DANGER_AT) + 0.12 * sin(_t * TAU / 1.6)
		_beat -= delta
		if _beat <= 0.0:
			_beat = 1.6
			AudioManager.play_sfx("heartbeat", 0.0, -5.0)
	else:
		_beat = 0.0
	danger.modulate.a = move_toward(danger.modulate.a, want, delta * 1.5)
	danger.visible = danger.modulate.a > 0.005
	if danger.visible:
		danger.position = Vector2.ZERO
		danger.size = get_viewport_rect().size


# ================ 右上の道案内
func _build_guide() -> void:
	guide_btn = PANEL.make_button("", func() -> void: guide_pressed.emit(), GUIDE_W, 60)
	for k in ["normal", "hover", "pressed"]:
		guide_btn.add_theme_stylebox_override(k, PANEL.SOFT.box("panel" if k != "pressed" else "btn_down", 8))
	guide_btn.visible = false
	add_child(guide_btn)
	guide_tag = PANEL.make_label("", 14, Color("#ffd870"))
	guide_what = PANEL.make_label("", 16, Color("#fff6e0"))
	guide_way = PANEL.make_label("", 15, Color("#c7f5d9"))
	guide_what.max_lines_visible = 2
	guide_what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	guide_tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	guide_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	guide_way.autowrap_mode = TextServer.AUTOWRAP_OFF
	for l in [guide_tag, guide_what, guide_way]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		guide_btn.add_child(l)
	guide_arrow = Control.new()
	guide_arrow.size = Vector2(24, 24)
	guide_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_arrow.draw.connect(_draw_arrow)
	guide_btn.add_child(guide_arrow)


func set_guide(g: Dictionary) -> void:
	guide_btn.visible = not g.is_empty()
	main.hud.guide_shown = guide_btn.visible
	var h := 0.0
	if not g.is_empty():
		var head := String(g["tag"]) if String(g["tag"]) == String(g["title"]) else "%s  %s" % [g["tag"], g["title"]]
		guide_tag.text = head + ("   " + String(g["prog"]) if String(g["prog"]) != "" else "")
		guide_what.text = String(g["what"])
		guide_way.text = hub.guide.way_line(g)
		var w := GUIDE_W - 20.0
		var y := 5.0
		# 文字の大きさの設定に合わせて広げる。下のボタンに重ならない大きさまで
		var k := minf(main.hud.SETTINGS_STORE.font_scale(), 1.25)
		for x in [[guide_tag, 14], [guide_what, 16], [guide_way, 15]]:
			x[0].add_theme_font_size_override("font_size", int(round(float(x[1]) * k)))
		guide_tag.position = Vector2(10, y)
		guide_tag.size = Vector2(w, 20 * k)
		y += 21.0 * k
		var f := guide_what.get_theme_font("font")
		var one := f.get_string_size(guide_what.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(16.0 * k))).x <= w
		guide_what.position = Vector2(10, y)
		guide_what.size = Vector2(w, (23.0 if one else 47.0) * k)
		y += guide_what.size.y + 1.0
		if guide_way.text != "":
			var off := 28.0 if hub.guide.has_arrow() else 0.0
			guide_arrow.position = Vector2(10, y)
			guide_way.position = Vector2(10 + off, y)
			guide_way.size = Vector2(w - off, 22 * k)
			y += 22.0 * k
		h = y + 6.0
		guide_btn.size = Vector2(GUIDE_W, h)
	if h != _guide_h:
		_guide_h = h
		layout()


## 行き先の方角を、いつも正しく指す矢印
func _draw_arrow() -> void:
	if not guide_btn.visible or not hub.guide.has_arrow():
		return
	var d: Vector2 = (Vector2(hub.guide.goal["pos"]) - main.get_player_world_pos()).normalized()
	var c := Vector2(12, 12)
	var n := d.orthogonal()
	guide_arrow.draw_colored_polygon(PackedVector2Array([c + d * 11.0, c - d * 8.0 + n * 8.0, c - d * 3.0, c - d * 8.0 - n * 8.0]), Color("#ffd34d"))


func set_action(label: String) -> void:
	action_btn.visible = label != ""
	if label != "":
		action_btn.text = label


func set_tracker(lines: Array) -> void:
	var t := "\n".join(PackedStringArray(lines))
	if t != tracker.text:
		tracker.text = t
		tracker_panel.reset_size()
	tracker_panel.visible = t != ""


## 遠くの電話。レベルが上がるほど、揺れも小さくなる。
func _draw_phone() -> void:
	var lv: float = hub.phone_level()
	if float(preload("res://scripts/systems/settings_store.gd").fetch("phone")) <= 0.0 and lv <= 0.0:
		return
	var ring := 1.0 if fmod(_t, 4.0) < 1.6 else 0.0
	phone.draw_set_transform(Vector2(22, 22), sin(_t * 22.0) * 0.28 * lv * ring, Vector2.ONE)
	var a := 0.35 + 0.55 * lv
	phone.draw_arc(Vector2(0, 6), 13.0, PI, TAU, 14, Color(0.11, 0.1, 0.15, a), 10.0)
	phone.draw_arc(Vector2(0, 6), 13.0, PI, TAU, 14, Color(0.91, 0.82, 0.62, a), 6.0)
	phone.draw_circle(Vector2(-13, 8), 6.0, Color(0.91, 0.82, 0.62, a))
	phone.draw_circle(Vector2(13, 8), 6.0, Color(0.91, 0.82, 0.62, a))
	phone.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_map() -> void:
	var c := Vector2(MAP_R, MAP_R)
	map_area.draw_circle(c, MAP_R, Color(0.11, 0.09, 0.15, 0.82))
	draw_cells(map_area, c, MAP_R - 4.0, main.get_player_world_pos(), 26000.0, 5.0)
	PANEL.SOFT.disc(map_area, c, MAP_R + 1.0, Color(0, 0, 0, 0))
	map_area.draw_string(ThemeDB.fallback_font, c + Vector2(-MAP_R + 6, MAP_R + 2), hub.part_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fff6e0"))


## 行った場所だけ絵が浮かぶ。range_px は、円の端までの世界の長さ。
func draw_cells(ci: Control, c: Vector2, r: float, center_world: Vector2, range_px: float, dot: float) -> void:
	var cell := C.num("map/cell_px", 4096)
	var k := r / range_px
	var cs := maxf(2.5, cell * k)
	var cells: Dictionary = hub.ws.d["cells"]
	var span := int(ceil(range_px / cell)) + 1
	var cc := Vector2i(int(floorf(center_world.x / cell)), int(floorf(center_world.y / cell)))
	if cells.size() < span * span * 4:
		for key in cells.keys():
			var a: PackedStringArray = String(key).split("_")
			_cell(ci, c, r, k, cs, Vector2i(int(a[0]), int(a[1])), String(cells[key]), center_world, cell)
	else:
		for y in range(-span, span + 1):
			for x in range(-span, span + 1):
				var q := cc + Vector2i(x, y)
				var key := "%d_%d" % [q.x, q.y]
				if cells.has(key):
					_cell(ci, c, r, k, cs, q, String(cells[key]), center_world, cell)
	for key in hub.ws.d["doors"].keys():
		var p: Array = hub.ws.d["doors"][key]["pos"]
		var q2 := c + (Vector2(float(p[0]), float(p[1])) - center_world) * k
		if q2.distance_to(c) < r - 3.0:
			ci.draw_rect(Rect2(q2 - Vector2(2.5, 4), Vector2(5, 8)), Color("#ffd34d"))
	for key in hub.ws.d["marks"].keys():
		if main.chunk_manager.visited_landmarks.has(key):
			continue
		var mp: Array = hub.ws.d["marks"][key]["pos"]
		var q4 := c + (Vector2(float(mp[0]), float(mp[1])) - center_world) * k
		if q4.distance_to(c) < r - 3.0:
			ci.draw_arc(q4, 4.0, 0.0, TAU, 10, Color("#ffe7a8"), 1.6)
	if hub.days != null and hub.days.on():
		for hp in hub.days.maps.hint_points():
			var q5 := c + (Vector2(hp) - center_world) * k
			if q5.distance_to(c) < r - 3.0:
				ci.draw_circle(q5, 5.0, Color("#1d1a26"))
				ci.draw_circle(q5, 3.6, Color("#7fd6ff"))
	if hub.guide != null and not hub.guide.goal.is_empty() and Vector2(hub.guide.goal["pos"]) != Vector2.INF and not hub.guide.indoors():
		# 案内中の行き先。範囲の外にある時は、縁に出す
		var gd: Vector2 = (Vector2(hub.guide.goal["pos"]) - center_world) * k
		var gp := c + gd.limit_length(r - 5.0)
		ci.draw_circle(gp, 6.0, Color("#1d1a26"))
		ci.draw_circle(gp, 4.5, Color("#ff9d3d"))
	for key in hub.companions_near():
		var q3: Vector2 = c + (Vector2(key) - center_world) * k
		if q3.distance_to(c) < r:
			ci.draw_circle(q3, 2.5, Color("#8fd6a8"))
	var home := c + (Vector2.ZERO - center_world) * k
	if home.distance_to(c) < r - 4.0:
		ci.draw_rect(Rect2(home - Vector2(5, 3), Vector2(10, 6)), Color("#fff6e0"))
	else:
		var dir := (home - c).normalized()
		ci.draw_colored_polygon(PackedVector2Array([c + dir * (r - 1), c + dir * (r - 9) + dir.orthogonal() * 5, c + dir * (r - 9) - dir.orthogonal() * 5]), Color("#fff6e0"))
	var f: Vector2 = main.player.facing
	ci.draw_circle(c + (main.get_player_world_pos() - center_world) * k, dot, Color("#1d1a26"))
	ci.draw_circle(c + (main.get_player_world_pos() - center_world) * k, dot - 1.5, Color("#ff9e44"))
	ci.draw_line(c + (main.get_player_world_pos() - center_world) * k, c + (main.get_player_world_pos() - center_world) * k + f * (dot + 5.0), Color("#ff9e44"), 2.0)


func _cell(ci: Control, c: Vector2, r: float, k: float, cs: float, q: Vector2i, fid: String, center_world: Vector2, cell: float) -> void:
	var p := c + ((Vector2(q) + Vector2(0.5, 0.5)) * cell - center_world) * k
	if p.distance_to(c) > r - cs * 0.6:
		return
	if fid == "hole":
		return   # 穴のまま
	var def := GameData.get_field_def(fid)
	var col := Color(String(def.get("colors", {}).get("ground", "#8fae72")))
	var cols := {"parlor": "#8fae72", "seabed": "#d9c69a", "ceiling": "#efe9dc", "valley": "#c9a878", "sleep": "#b8a7d6", "receiver": "#4f7f63", "ear": "#e0a798", "mail": "#93b0c4", "sewn": "#5f86c0", "desert": "#e2b85e"}
	if cols.has(fid):
		col = Color(String(cols[fid]))
	ci.draw_rect(Rect2(p - Vector2(cs, cs) * 0.52, Vector2(cs, cs) * 1.04), col)
