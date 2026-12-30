extends CanvasLayer
## 会話の画面。画面を押すと次へ進む。選択肢は、どれを選んでもよい。開いている間、ゲームは止まる。
## 指の操作は _input で直接受け取る(指からマウスへの変換に頼らない)。
## 「次へ」のボタンと、端末の「戻る」でも進む。

signal finished

const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const C := preload("res://scripts/systems/content.gd")

var _root: Control
var _name: Label
var _text: Label
var _hint: Label
var _portrait: TextureRect
var _choices: HFlowContainer
var _lines: Array = []
var _i: int = 0
var _speaker: Array = ["", ""]
var _done: Callable
var _on_choice: Callable
var _waiting: bool = false
var _was_paused: bool = false
var _step_at: int = -100000           # 最後に進んだ時刻(1回の操作で2つ進まないため)
var _next_btn: Button

const TAP_GAP_MS := 180               # 続けて進めるまでの間
const CHOICE_GAP_MS := 350            # 選択肢が出てから選べるまでの間(連打で選ばせない)
const CHOICE_MARGIN := 14.0           # 選択肢は、少し外れて押しても選べる


func _ready() -> void:
	layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	_choices = HFlowContainer.new()      # 入り切らない時は、次の行へ送る
	_choices.add_theme_constant_override("h_separation", 14)
	_choices.add_theme_constant_override("v_separation", 10)
	v.add_child(_choices)
	_hint = PANEL.make_label("画面を押すと次へ", 14, Color("#a9a1b3"))
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	foot.add_child(_hint)
	_next_btn = PANEL.make_button("次へ ▶", advance, 170, 52, true, Color("#ffd34d"))
	foot.add_child(_next_btn)
	visible = false


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	# 離す操作は止めない(下のボタンが押されたままにならないように)
	if ev is InputEventScreenTouch and ev.pressed:
		get_viewport().set_input_as_handled()
		_press_at(ev.position)
	elif ev is InputEventMouseButton and ev.pressed:
		get_viewport().set_input_as_handled()
		# 指から作られたマウスの操作は、指の方で受け取る
		if ev.button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			_press_at(ev.position)


func _press_at(pos: Vector2) -> void:
	if not _waiting:
		advance()
		return
	for b in _choices.get_children():
		if (b as Button).get_global_rect().grow(CHOICE_MARGIN / 2.0).has_point(pos):
			b.pressed.emit()
			return
	_hint.add_theme_color_override("font_color", Color("#ffe7a8"))


## lines: 文字、または {"choices": [...], "replies": [[...], ...]}。選んだ番号の replies があれば、それを読んでから次へ進む。
## {"text", "name", "tex"} の文は、その文から話す人を替える。文字だけの文は、最初の人に戻る。
func open(speaker: String, tex: String, lines: Array, done: Callable = Callable(), on_choice: Callable = Callable()) -> void:
	if not visible:
		_was_paused = get_tree().paused
	_lines = lines
	_i = -1
	_done = done
	_on_choice = on_choice
	_speaker = [speaker, tex]
	_set_speaker(speaker, tex)
	visible = true
	get_tree().paused = true
	Engine.time_scale = 1.0
	DisplayServer.virtual_keyboard_hide()
	_next()
	SETTINGS.apply_font(_root)


func _set_speaker(speaker: String, tex: String) -> void:
	_name.text = speaker
	_portrait.texture = C.tex(tex) if tex != "" else null
	_portrait.visible = tex != ""


## 文の長さに合わせて、下の端にそろえる
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var card: PanelContainer = _root.get_node("Card")
	card.size.x = vp.x * 0.8
	for i in 2:
		card.size = Vector2(vp.x * 0.8, 210)
		card.position = Vector2(vp.x * 0.1, vp.y - card.size.y - 26.0)
		await get_tree().process_frame
		if not is_inside_tree():
			return


func is_open() -> bool:
	return visible


func advance() -> void:
	# 開いた直後や、1回の操作で、2つ進まない
	if not visible or _waiting or Time.get_ticks_msec() - _step_at < TAP_GAP_MS:
		return
	_next()


## 端末の「戻る」。文なら次へ、選択肢なら最後のもの(断る側)を選ぶ。
func back() -> void:
	if not _waiting:
		advance()
	elif _choices.get_child_count() > 0:
		(_choices.get_child(-1) as Button).pressed.emit()


func _choose(i: int) -> void:
	if not visible or not _waiting or Time.get_ticks_msec() - _step_at < CHOICE_GAP_MS:
		return
	_waiting = false
	var rs: Array = _lines[_i].get("replies", [])
	if i < rs.size():
		_lines = _lines.slice(0, _i + 1) + rs[i] + _lines.slice(_i + 1)
	if _on_choice.is_valid():
		_on_choice.call(i)
	if visible:
		_next()


func _next() -> void:
	_i += 1
	_step_at = Time.get_ticks_msec()
	for c in _choices.get_children():
		_choices.remove_child(c)
		c.queue_free()
	_waiting = false
	if _i >= _lines.size():
		close()
		return
	var l: Variant = _lines[_i]
	_hint.text = "画面を押すと次へ"
	_hint.add_theme_color_override("font_color", Color("#a9a1b3"))
	_next_btn.visible = true
	if l is Dictionary and l.has("text"):
		_set_speaker(String(l.get("name", "")), String(l.get("tex", "")))
		_text.text = String(l["text"])
	elif l is Dictionary:
		_waiting = true
		_hint.text = "▲ どれかを押すと次へ"
		_next_btn.visible = false
		var cs: Array = l["choices"]
		for i in range(cs.size()):
			_choices.add_child(PANEL.make_button(String(cs[i]), func() -> void: _choose(i), 210, 64))
		SETTINGS.apply_font(_choices)
	else:
		_set_speaker(_speaker[0], _speaker[1])
		_text.text = String(l)
	_fit()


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
