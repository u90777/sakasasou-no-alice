extends CanvasLayer
## 受付、倉庫、設定、地図などの画面を、同じ作りで出す共通の部品。
## 1画面 = 組み立て関数1つ。押した後は refresh() で作り直す。開いている間、ゲームは止まる。

signal closed

const SOFT := preload("res://scripts/systems/soft.gd")
const TOUCH_SCROLL := preload("res://scripts/ui/touch_scroll.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")

var pause_game: bool = true
var _title: Label
var _tabs: HBoxContainer
var _box: VBoxContainer
var _scroll: ScrollContainer
var _root: Control
var _card: PanelContainer
var _close_btn: Button
var _note: Label
var _builder: Callable
var _stack: Array = []
var _confirm: PanelContainer
var _was_paused: bool = false
var can_close: bool = true


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.07, 0.11, 0.8)
	_root.add_child(bg)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", SOFT.box("panel", 20))
	_root.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = make_label("", 24, Color("#ffe7a8"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_close_btn = make_button("閉じる", func() -> void: back(), 130, 50)
	head.add_child(_close_btn)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	v.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	TOUCH_SCROLL.attach(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 9)
	_scroll.add_child(_box)
	_note = make_label("", 16, Color("#c7f5d9"))
	v.add_child(_note)
	visible = false
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_card.position = Vector2(vp.x * 0.05 + 20, 22)
	_card.size = Vector2(vp.x * 0.9 - 40, vp.y - 44)


static func style(bg: Color, border: Color, margin: int = 10, w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(margin)
	return sb


static func make_label(text: String, size: int = 18, col: Color = Color("#f4f1ea")) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


static func make_button(text: String, cb: Callable, w: float = 150, h: float = 48, on: bool = true, accent: Color = Color("#e0bc72")) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not on
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color("#fff6e0"))
	b.add_theme_color_override("font_disabled_color", Color("#8d8798"))
	var face := "btn_on" if accent == Color("#ffd34d") else "btn"
	b.add_theme_stylebox_override("normal", SOFT.box(face, 7))
	b.add_theme_stylebox_override("hover", SOFT.box(face, 7, Color(1.1, 1.1, 1.1)))
	b.add_theme_stylebox_override("pressed", SOFT.box("btn_down", 7))
	b.add_theme_stylebox_override("disabled", SOFT.box("btn", 7, Color(0.62, 0.62, 0.68, 0.75)))
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		cb.call())
	return b


# ---------------- 開く・閉じる
func open(title: String, builder: Callable, closable: bool = true) -> void:
	if not visible:
		_was_paused = get_tree().paused
		_stack.clear()
		if pause_game:
			get_tree().paused = true
			Engine.time_scale = 1.0
	else:
		_stack.append([_title.text, _builder, can_close])
	_show(title, builder, closable)


func _show(title: String, builder: Callable, closable: bool) -> void:
	visible = true
	can_close = closable
	_title.text = title
	_builder = builder
	_note.text = ""
	_layout()
	refresh()
	_scroll.scroll_vertical = 0


func back() -> void:
	if not can_close:
		return
	if _stack.size() > 0:
		var p: Array = _stack.pop_back()
		_show(p[0], p[1], p[2])
	else:
		close()


func close() -> void:
	if not visible:
		return
	_stack.clear()
	can_close = true
	_drop_confirm()
	visible = false
	if pause_game:
		get_tree().paused = _was_paused
	closed.emit()


func is_open() -> bool:
	return visible


func refresh() -> void:
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_close_btn.visible = can_close
	_close_btn.text = "戻る" if _stack.size() > 0 else "閉じる"
	if _builder.is_valid():
		_builder.call(self)
	SETTINGS.apply_font(_root)


func note(text: String, good: bool = true) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", Color("#c7f5d9") if good else Color("#ffb3a8"))


# ---------------- 部品
func tabs(names: Array, current: int, cb: Callable) -> void:
	for i in range(names.size()):
		var b := make_button(String(names[i]), func() -> void:
			cb.call(i)
			_scroll.scroll_vertical = 0
			refresh(), 0, 46, true, Color("#ffd34d") if i == current else Color("#6d6478"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(b)


func text(t: String, size: int = 18, col: Color = Color("#f4f1ea")) -> Label:
	var l := make_label(t, size, col)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(l)
	return l


## buttons: [[文字, 押した時, 押せるか], ...]
func row(label: String, sub: String, buttons: Array = [], col: Color = Color("#fff6e0")) -> HBoxContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", style(Color("#272133"), Color("#574c66"), 9, 1))
	_box.add_child(pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	pc.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(make_label(label, 18, col))
	if sub != "":
		v.add_child(make_label(sub, 15, Color("#cfc7bb")))
	for b in buttons:
		var btn := make_button(String(b[0]), b[1], 138, 48, bool(b[2]) if b.size() > 2 else true)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(btn)
	return h


## 絵の大きいボタンを並べる。list: [[絵, 名前, 押した時, 右上の印], ...]
func tiles(head: String, list: Array) -> void:
	if head != "":
		text(head, 17, Color("#ffe7a8"))
	var g := GridContainer.new()
	g.columns = 8
	g.add_theme_constant_override("h_separation", 9)
	g.add_theme_constant_override("v_separation", 9)
	_box.add_child(g)
	for t in list:
		var b := make_button("", t[2], 124, 112, true, Color("#8d7650"))
		b.set_meta("tile", String(t[1]))
		var pic := TextureRect.new()
		pic.texture = GameData.load_texture("res://assets/placeholder/ui_%s.png" % t[0])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.position = Vector2(32, 9)
		pic.size = Vector2(60, 60)
		b.add_child(pic)
		var l := make_label(String(t[1]), 16, Color("#fff6e0"))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, 76)
		l.size = Vector2(124, 24)
		b.add_child(l)
		if t.size() > 3 and String(t[3]) != "":
			var n := make_label(String(t[3]), 15, Color("#ffffff"))
			n.autowrap_mode = TextServer.AUTOWRAP_OFF
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
			n.add_theme_stylebox_override("normal", style(Color("#c8505a"), Color("#1d1a26"), 4))
			n.position = Vector2(88, -4)
			b.add_child(n)
		g.add_child(b)


func buttons(list: Array) -> void:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10)
	f.add_theme_constant_override("v_separation", 8)
	_box.add_child(f)
	for b in list:
		f.add_child(make_button(String(b[0]), b[1], 150, 48, bool(b[2]) if b.size() > 2 else true, Color(String(b[3])) if b.size() > 3 else Color("#e0bc72")))


func slider(label: String, value: float, mn: float, mx: float, step: float, fmt: Callable, cb: Callable) -> void:
	var l := text("%s: %s" % [label, fmt.call(value)], 17)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 34)
	s.value_changed.connect(func(v: float) -> void:
		l.text = "%s: %s" % [label, fmt.call(v)]
		cb.call(v))
	_box.add_child(s)


func add(c: Control) -> void:
	_box.add_child(c)


func _drop_confirm() -> void:
	if _confirm != null and is_instance_valid(_confirm):
		_confirm.queue_free()
	_confirm = null


## 取り消せない操作の前に、内容をそのまま見せて確かめる。
func confirm(message: String, yes_text: String, cb: Callable) -> void:
	_drop_confirm()
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", style(Color("#2c2236"), Color("#ffd34d"), 24, 3))
	_root.add_child(_confirm)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	_confirm.add_child(v)
	var l := make_label(message, 19)
	l.custom_minimum_size = Vector2(560, 0)
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	h.add_child(make_button(yes_text, func() -> void:
		_drop_confirm()
		cb.call()
		if visible:
			refresh(), 200, 54))
	h.add_child(make_button("やめる", _drop_confirm, 160, 54))
	SETTINGS.apply_font(_confirm)
	_confirm.reset_size()
	_confirm.position = (get_viewport().get_visible_rect().size - _confirm.get_combined_minimum_size()) * 0.5
