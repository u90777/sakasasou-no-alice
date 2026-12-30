extends CanvasLayer
## 会話の画面。画面を押すと次へ進む。選択肢は、どれを選んでもよい。開いている間、ゲームは止まる。

signal finished

const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const C := preload("res://scripts/systems/content.gd")

var _root: Control
var _name: Label
var _text: Label
var _hint: Label
var _portrait: TextureRect
var _choices: HBoxContainer
var _lines: Array = []
var _i: int = 0
var _done: Callable
var _on_choice: Callable
var _waiting: bool = false
var _was_paused: bool = false
var _opened_at: int = 0


func _ready() -> void:
	layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) and not _waiting:
			advance())
	add_child(_root)
	var card := PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", PANEL.style(Color(0.11, 0.1, 0.15, 0.96), Color("#d9b77a"), 18))
	_root.add_child(card)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 18)
	card.add_child(h)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(130, 130)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_portrait)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	h.add_child(v)
	_name = PANEL.make_label("", 18, Color("#ffe7a8"))
	v.add_child(_name)
	_text = PANEL.make_label("", 23)
	_text.custom_minimum_size = Vector2(0, 68)
	v.add_child(_text)
	_choices = HBoxContainer.new()
	_choices.add_theme_constant_override("separation", 14)
	v.add_child(_choices)
	_hint = PANEL.make_label("画面を押すと次へ", 14, Color("#a9a1b3"))
	v.add_child(_hint)
	visible = false


## lines: 文字、または {"choices": [...]}。choices の後は、どれを選んでも次の文へ進む。
func open(speaker: String, tex: String, lines: Array, done: Callable = Callable(), on_choice: Callable = Callable()) -> void:
	if not visible:
		_was_paused = get_tree().paused
	_lines = lines
	_i = -1
	_done = done
	_on_choice = on_choice
	_name.text = speaker
	_portrait.texture = C.tex(tex) if tex != "" else null
	_portrait.visible = tex != ""
	visible = true
	get_tree().paused = true
	Engine.time_scale = 1.0
	_opened_at = Time.get_ticks_msec()
	_next()
	_fit()
	SETTINGS.apply_font(_root)


## 文の長さに合わせて、下の端にそろえる
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var card: PanelContainer = _root.get_node("Card")
	card.size.x = vp.x * 0.8
	for i in 2:
		card.size = Vector2(vp.x * 0.8, 210)
		card.position = Vector2(vp.x * 0.1, vp.y - card.size.y - 26.0)
		await get_tree().process_frame


func is_open() -> bool:
	return visible


func advance() -> void:
	# 開いた直後の指離しで1文飛ばさない
	if Time.get_ticks_msec() - _opened_at < 180:
		return
	_next()


func _next() -> void:
	_i += 1
	for c in _choices.get_children():
		_choices.remove_child(c)
		c.queue_free()
	_waiting = false
	if _i >= _lines.size():
		close()
		return
	var l: Variant = _lines[_i]
	_hint.visible = true
	if l is Dictionary:
		_waiting = true
		_hint.visible = false
		var cs: Array = l["choices"]
		for i in range(cs.size()):
			_choices.add_child(PANEL.make_button(String(cs[i]), func() -> void:
				if _on_choice.is_valid():
					_on_choice.call(i)
				if visible and _waiting:
					_next(), 190, 56))
		SETTINGS.apply_font(_choices)
	else:
		_text.text = String(l)


func close() -> void:
	if not visible:
		return
	visible = false
	_waiting = false
	get_tree().paused = _was_paused
	var d := _done
	_done = Callable()
	finished.emit()
	if d.is_valid():
		d.call()
